--------------------------------------------------------------------------------
-- OpenSF 1v1: Signature OpenAI Shadowraze Combo Engine, Adaptive Pump-Faking,
--             Anti-Raze Animation Dodging, Feast of Souls & Eul's-Requiem!
--
-- Key Upgrades:
--   1. Multi-Raze Kill Combo State Machine (C->X->Z / Z->X->C): actively closes
--      gap between Razes, pops Enchanted Mango mid-combo if short on mana, weaves
--      auto-attacks between Razes, and chains onto dead-center 250u aim points!
--   2. Adaptive OpenAI Pump-Faking:
--      - CS-Denial Pump-Fake whenever enemy SF steps up to last-hit our low-HP
--        ranged/melee creep (forces dodge -> free deny!)
--      - Mix-up adaptation: tracks if enemy dodged vs disrespected our fake;
--        if enemy disrespects, next Raze is REAL punishment!
--   3. Salve-Hunt Far Raze: chases forward to cancel enemy Healing Salve!
--   4. Anti-Raze / Anti-Requiem 0.033s Animation & Facing Sidestepping!
--   5. Anti-Whiff Cancel (0% wasted mana!) & Frame-Perfect Eul's->Requiem!
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local RC = {}

local state = {
    -- Tracks our own active Raze / Requiem windup for frame-tight anti-whiff & pump-faking!
    activeRazeIdx        = nil,
    activeRazeStart      = -99,
    activeRazeTarget     = nil,
    isIntentionalFake    = false,
    fakeCancelAt         = 0.28,
    fakeEnemyStartLoc    = nil,
    lastPumpFakeAt       = -99,
    enemyDisrespectCount = 0, -- increments if enemy stands still during our pump-fake -> punish with REAL Raze!
    -- Multi-Raze combo lock
    comboActiveUntil     = -99,
    lastRazeCastAt       = -99,
    -- Eul's -> Requiem combo lock
    eulsComboUntil       = -99,
    eulsTarget           = nil,
}

function RC.ResetForTest()
    state = {
        activeRazeIdx        = nil,
        activeRazeStart      = -99,
        activeRazeTarget     = nil,
        isIntentionalFake    = false,
        fakeCancelAt         = 0.28,
        fakeEnemyStartLoc    = nil,
        lastPumpFakeAt       = -99,
        enemyDisrespectCount = 0,
        comboActiveUntil     = -99,
        lastRazeCastAt       = -99,
        eulsComboUntil       = -99,
        eulsTarget           = nil,
    }
end

-- Check if a world location falls inside a Raze cast from `origin` with `facingDeg` and `razeIdx` (1..3)
function RC.IsInsideRaze(origin, facingDeg, razeIdx, testLoc, radiusPad)
    local dist = C.RAZE_DIST[razeIdx]
    if not dist or not origin or not testLoc then return false, nil end
    local center = M.PointAlongFacing(origin, facingDeg, dist)
    local hit = M.Dist2D(testLoc, center) <= (C.RAZE_RADIUS + (radiusPad or 0))
    return hit, center
end

-- Return all Raze indices covering `dist`, sorted by how dead-center `dist` is (hardest to dodge first!)
local function bestRazeIndicesForDist(dist, margin)
    margin = margin or 22
    local matches = {}
    for idx = 1, 3 do
        local off = math.abs(dist - C.RAZE_DIST[idx])
        if off <= (C.RAZE_RADIUS - margin) then
            matches[#matches + 1] = { idx = idx, off = off }
        end
    end
    table.sort(matches, function(a, b) return a.off < b.off end)
    local out = {}
    for i = 1, #matches do out[i] = matches[i].idx end
    return out
end

local function isInsideEnemyTower(bot, loc)
    local enemyTeam = (bot:GetTeam() == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local enemyT1 = M.GetMidT1(enemyTeam)
    if not M.IsValid(enemyT1) then return false end
    return M.Dist2D(loc, enemyT1:GetLocation()) <= 850
end

local function getReadyRazeCountAndList(bot)
    local razes = {
        [1] = M.GetReadyAbility(bot, C.RAZE_NAMES[1]),
        [2] = M.GetReadyAbility(bot, C.RAZE_NAMES[2]),
        [3] = M.GetReadyAbility(bot, C.RAZE_NAMES[3]),
    }
    local cnt = (razes[1] and 1 or 0) + (razes[2] and 1 or 0) + (razes[3] and 1 or 0)
    return cnt, razes
end

local function getEffectiveMana(bot)
    local mp = (bot.GetMana and bot:GetMana()) or 0
    if M.FindReadyItem(bot, "item_enchanted_mango") then mp = mp + 100 end
    local wand = M.FindReadyItem(bot, "item_magic_wand") or M.FindReadyItem(bot, "item_magic_stick")
    if wand and wand.GetCurrentCharges then
        mp = mp + (wand:GetCurrentCharges() or 0) * 15
    end
    return mp
end

--------------------------------------------------------------------------------
-- 1. ANTI-RAZE ANIMATION & FACING DODGER (OpenAI's Signature Defensive Reflex!)
--------------------------------------------------------------------------------
function RC.TryDodgeEnemyRazeOrRequiem(bot, enemy)
    if not M.IsValid(bot) or not M.IsValidEnemy(enemy) then return false, nil end
    if not enemy.GetCurrentActiveAbility then return false, nil end

    local curAb = enemy:GetCurrentActiveAbility()
    if not curAb or not curAb.GetName then return false, nil end
    local abName = curAb:GetName() or ""
    local bLoc = bot:GetLocation()
    local eLoc = enemy:GetLocation()
    local team = bot:GetTeam()

    -- A. Enemy winding up Requiem of Souls!
    if abName == "nevermore_requiem" then
        local d = M.Dist2D(bLoc, eLoc)
        if d <= 750 then
            local euls = M.FindReadyItem(bot, "item_cyclone")
            if euls and d <= 575 then
                bot:Action_UseAbilityOnEntity(euls, enemy)
                return true, "euls_interrupt_enemy_requiem"
            end
            local away = M.PointTowards(eLoc, bLoc, d + 450)
            bot:Action_MoveToLocation(away)
            return true, "dodge_enemy_requiem"
        end
    end

    -- B. Enemy winding up Shadowraze Z/X/C!
    local eRazeIdx = nil
    for idx = 1, 3 do
        if abName == C.RAZE_NAMES[idx] then eRazeIdx = idx; break end
    end
    if not eRazeIdx then return false, nil end

    local eFacing = (enemy.GetFacing and enemy:GetFacing()) or 0
    local inDanger, razeCenter = RC.IsInsideRaze(eLoc, eFacing, eRazeIdx, bLoc, 35)
    if not inDanger or not razeCenter then return false, nil end

    local rad = eFacing * (math.pi / 180.0)
    local fx, fy = math.cos(rad), math.sin(rad)
    local px, py = -fy, fx
    local ownT1 = C.MID_T1[team]
    local enemyT1 = C.MID_T1[(team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT]

    local candidates = {
        Vector(razeCenter.x + px * 320, razeCenter.y + py * 320, bLoc.z or 128),
        Vector(razeCenter.x - px * 320, razeCenter.y - py * 320, bLoc.z or 128),
        M.PointTowards(razeCenter, ownT1, 330),
    }
    if M.Dist2D(bLoc, razeCenter) >= 20 then
        candidates[#candidates + 1] = M.PointTowards(razeCenter, bLoc, 330)
    end

    local bestExit, bestCost = nil, 999999
    for i = 1, #candidates do
        local pt = candidates[i]
        local moveDist = M.Dist2D(bLoc, pt)
        local toOwnT1 = M.Dist2D(pt, ownT1) * 0.08
        local towerPen = (M.Dist2D(pt, enemyT1) <= 850) and 600 or 0
        local cost = moveDist + toOwnT1 + towerPen
        if cost < bestCost then
            bestCost = cost
            bestExit = pt
        end
    end

    if bestExit then
        bot:Action_MoveToLocation(bestExit)
        return true, "sidestep_enemy_raze_" .. tostring(eRazeIdx)
    end
    return false, nil
end

--------------------------------------------------------------------------------
-- 2. ANTI-WHIFF & ADAPTIVE OPENAI RAZE PUMP-FAKE CANCELER (0% Wasted Mana!)
--------------------------------------------------------------------------------
function RC.TryAntiWhiffOrPumpFakeCancel(bot, enemy, enemyCreeps)
    if not M.IsValid(bot) then return false, nil end
    local now = M.Now()
    local curAb = bot.GetCurrentActiveAbility and bot:GetCurrentActiveAbility() or nil
    local abName = (curAb and curAb.GetName and curAb:GetName()) or ""

    -- Check Requiem anti-whiff!
    if abName == "nevermore_requiem" then
        if M.IsValidEnemy(enemy) then
            local d = M.UnitDist(bot, enemy)
            local cylRem = M.GetModifierRemaining(enemy, "modifier_eul_cyclone")
            if cylRem <= 0 and d > 420 then
                if bot.Action_ClearActions then bot:Action_ClearActions(true) end
                return true, "cancel_whiffed_requiem"
            end
        end
        return true, "casting_requiem"
    end

    -- Check active Shadowraze windup!
    local castingIdx = nil
    for idx = 1, 3 do
        if abName == C.RAZE_NAMES[idx] then castingIdx = idx; break end
    end
    if not castingIdx and state.activeRazeIdx and (now - state.activeRazeStart) <= 0.50 then
        castingIdx = state.activeRazeIdx
    end

    if not castingIdx then
        state.activeRazeIdx = nil
        state.isIntentionalFake = false
        return false, nil
    end

    local elapsed = now - state.activeRazeStart
    -- A. Intentional OpenAI Pump-Fake: cancel cleanly at varied 0.24-0.36s window & learn enemy reaction!
    if state.isIntentionalFake and elapsed >= (state.fakeCancelAt or 0.28) then
        if bot.Action_ClearActions then bot:Action_ClearActions(true) end
        -- Adaptive learning: did the enemy respect our fake (sidestep >= 70u) or stand still?
        if M.IsValidEnemy(enemy) and state.fakeEnemyStartLoc then
            local moved = M.Dist2D(enemy:GetLocation(), state.fakeEnemyStartLoc)
            if moved < 70 then
                state.enemyDisrespectCount = state.enemyDisrespectCount + 1
            else
                state.enemyDisrespectCount = 0
            end
        end
        state.activeRazeIdx = nil
        state.isIntentionalFake = false
        state.fakeEnemyStartLoc = nil
        state.lastPumpFakeAt = now
        return true, "raze_pump_fake_cancel"
    end

    -- B. Live Anti-Whiff Check during real Raze castpoint (0.12s .. 0.49s):
    if elapsed >= 0.12 and elapsed <= 0.49 then
        local bLoc = bot:GetLocation()
        local myFacing = (bot.GetFacing and bot:GetFacing()) or 0
        local razeCenter = M.PointAlongFacing(bLoc, myFacing, C.RAZE_DIST[castingIdx])
        local remCast = math.max(0.05, C.RAZE_CAST_POINT - elapsed)

        local hitsEnemy = false
        if M.IsValidEnemy(enemy) then
            local ePred = M.PredictLocation(enemy, remCast * 0.85, 90) or enemy:GetLocation()
            if M.Dist2D(ePred, razeCenter) <= C.RAZE_RADIUS then
                hitsEnemy = true
            end
        end

        local killsCreep = false
        if enemyCreeps then
            for i = 1, #enemyCreeps do
                local c = enemyCreeps[i]
                if M.IsValid(c) and M.Dist2D(c:GetLocation(), razeCenter) <= C.RAZE_RADIUS then
                    if (c:GetHealth() or 9999) <= M.EstimateRazeDamage(bot, c, 0) then
                        killsCreep = true
                        break
                    end
                end
            end
        end

        if (not hitsEnemy) and (not killsCreep) then
            if bot.Action_ClearActions then bot:Action_ClearActions(true) end
            state.activeRazeIdx = nil
            state.isIntentionalFake = false
            return true, "raze_anti_whiff_cancel"
        end
    end

    if elapsed < C.RAZE_CAST_POINT then
        return true, "raze_windup_locked"
    end

    state.activeRazeIdx = nil
    return false, nil
end

--------------------------------------------------------------------------------
-- 3. FRAME-PERFECT EUL'S -> REQUIEM OF SOULS ONE-SHOT COMBO (Level 6+)
--------------------------------------------------------------------------------
function RC.TryEulsRequiemCombo(bot, enemy, treadSwitchFn)
    if not M.IsValid(bot) or not M.IsValidEnemy(enemy) then return false, nil end
    local req = M.GetReadyAbility(bot, "nevermore_requiem")
    if not req then return false, nil end

    local souls = M.GetSouls(bot)
    local bLoc  = bot:GetLocation()
    local eLoc  = enemy:GetLocation()
    local dist  = M.Dist2D(bLoc, eLoc)

    if enemy.HasModifier and enemy:HasModifier("modifier_eul_cyclone") then
        local rem = M.GetModifierRemaining(enemy, "modifier_eul_cyclone")
        if dist > 65 then
            bot:Action_MoveToLocation(eLoc)
            return true, "euls_requiem_walk_under"
        elseif rem <= C.REQUIEM_CAST_POINT + 0.08 then
            if treadSwitchFn then treadSwitchFn(bot, "int") end
            bot:Action_UseAbility(req)
            return true, "euls_requiem_frame_perfect_cast"
        else
            bot:Action_MoveToLocation(eLoc)
            return true, "euls_requiem_hold_timing"
        end
    end

    local euls = M.FindReadyItem(bot, "item_cyclone")
    local blink = M.FindReadyItem(bot, "item_blink")
    if euls and souls >= 12 and (bot:GetMana() or 0) >= 320 and not (enemy.IsMagicImmune and enemy:IsMagicImmune()) then
        if dist <= 575 then
            bot:Action_UseAbilityOnEntity(euls, enemy)
            state.eulsTarget = enemy
            state.eulsComboUntil = M.Now() + 3.0
            return true, "euls_requiem_initiate"
        elseif blink and dist > 575 and dist <= 1180 and M.HealthPct(bot) >= 0.55 then
            bot:Action_UseAbilityOnLocation(blink, M.PointTowards(eLoc, bLoc, 150))
            return true, "blink_for_euls_requiem"
        end
    end

    if dist <= 210 and souls >= 12 and M.HealthPct(enemy) <= 0.72 and M.HealthPct(bot) >= 0.30 then
        local enemyHasEuls = enemy.FindItemSlot and enemy:FindItemSlot("item_cyclone") >= 0
        if not enemyHasEuls then
            if treadSwitchFn then treadSwitchFn(bot, "int") end
            bot:Action_UseAbility(req)
            return true, "point_blank_requiem"
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 4. MULTI-RAZE KILL COMBO ENGINE + ADAPTIVE OPENAI PUMP-FAKING + FEAST OF SOULS
--    urgentOnly = true  -> ONLY fires lethal kills, Salve cancels, or 2+ stack lethal bursts
--                          (lets immediate CS/Deny win before non-urgent pump-fakes/harass!)
--    urgentOnly = false -> full Razes, Double-Value CS+Hero, Multi-Raze chase & CS-denial pump-fakes
--------------------------------------------------------------------------------
function RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, treadSwitchFn, allyCreeps, urgentOnly)
    if not M.IsValid(bot) then return false, nil end
    local now  = M.Now()
    local bLoc = bot:GetLocation()

    -- A. Feast of Souls (Patch 7.36+ `nevermore_frenzy`): pop on lethal all-in or Raze-combo pressure!
    if not urgentOnly then
        local frenzy = M.GetReadyAbility(bot, "nevermore_frenzy")
        if frenzy and M.IsValidEnemy(enemy) and M.GetSouls(bot) >= 8 then
            local dE = M.UnitDist(bot, enemy)
            if dE <= C.ATTACK_RANGE + 160 and (M.GetRazeStacks(enemy) >= 1 or M.HealthPct(enemy) < 0.65) then
                bot:Action_UseAbility(frenzy)
                return true, "feast_of_souls_allin"
            end
        end
    end

    local readyCnt, razes = getReadyRazeCountAndList(bot)
    if readyCnt == 0 then return false, nil end

    local bestIdx, bestAimLoc, bestScore, bestReason, isFake = nil, nil, 0, nil, false

    -- 4A. Hero-Targeted Shadowraze + Multi-Raze Combo Evaluation!
    if M.IsValidEnemy(enemy) and not (enemy.IsInvulnerable and enemy:IsInvulnerable())
        and not (enemy.IsMagicImmune and enemy:IsMagicImmune()) then
        local eLoc   = enemy:GetLocation()
        -- Tight conservative lead (0.28s, clamped <= 115u) so enemy jukes NEVER throw Raze sideways!
        local ePred  = M.PredictLocation(enemy, 0.28, 115) or eLoc
        local distE  = M.Dist2D(bLoc, ePred)
        local rDmg   = M.EstimateRazeDamage(bot, enemy, 0)
        local comboDmg = M.EstimateMultiRazeDamage(bot, enemy, readyCnt) + M.EstimateAutoDamage(bot, enemy) * 1.4
        local eHp    = enemy:GetHealth() or 9999
        local myHp   = M.HealthPct(bot)
        local stacks = M.GetRazeStacks(enemy)
        local isSalving = enemy.HasModifier and enemy:HasModifier("modifier_flask_healing")
        local effMp  = getEffectiveMana(bot)
        local lethalCombo = (eHp <= comboDmg) and (effMp >= 80 * math.min(readyCnt, 2)) and (myHp >= 0.25)

        -- Auto-pop Enchanted Mango mid-combo if we need mana for a lethal / stacked Raze!
        if (lethalCombo or stacks >= 1 or isSalving) and (bot:GetMana() or 0) < 90 then
            local mango = M.FindReadyItem(bot, "item_enchanted_mango")
            if mango and distE <= 950 then
                bot:Action_UseAbility(mango)
                return true, "raze_combo_mango_mana"
            end
        end

        -- Check if enemy SF is actively stepping up to last-hit ONE of OUR low-HP creeps!
        local enemyContestingOurCreep = false
        if (not urgentOnly) and allyCreeps then
            for ai = 1, #allyCreeps do
                local ac = allyCreeps[ai]
                if M.IsValid(ac) and (ac:GetHealth() or 9999) <= 155 and M.Dist2D(eLoc, ac:GetLocation()) <= 560 then
                    enemyContestingOurCreep = true
                    break
                end
            end
        end

        local matches = bestRazeIndicesForDist(distE, 25)

        for mi = 1, #matches do
            local idx = matches[mi]
            if razes[idx] then
                local aimDeg = M.DesiredFacingDeg(bLoc, ePred)
                local center = M.PointAlongFacing(bLoc, aimDeg, C.RAZE_DIST[idx])
                local creepKills, rangedKill = 0, false
                if enemyCreeps then
                    for ci = 1, #enemyCreeps do
                        local c = enemyCreeps[ci]
                        if M.IsValid(c) and M.Dist2D(c:GetLocation(), center) <= C.RAZE_RADIUS then
                            if (c:GetHealth() or 9999) <= M.EstimateRazeDamage(bot, c, 0) then
                                creepKills = creepKills + 1
                                local cn = (c.GetUnitName and c:GetUnitName()) or ""
                                if string.find(cn, "ranged") then rangedKill = true end
                            end
                        end
                    end
                end

                local score = 0
                local reason = "raze_harass"
                local centerOff = math.abs(distE - C.RAZE_DIST[idx])
                local centerBonus = math.max(0, 20 - centerOff * 0.1)

                if eHp <= rDmg then
                    score = 320 + centerBonus; reason = "raze_lethal_kill"
                elseif isSalving then
                    score = 240 + centerBonus; reason = "raze_cancel_enemy_salve"
                elseif stacks >= 2 then
                    score = 230 + creepKills * 30 + centerBonus; reason = "raze_triple_stack_burst"
                elseif lethalCombo and readyCnt >= 2 then
                    score = 215 + creepKills * 25 + centerBonus; reason = "raze_lethal_combo_chain"
                elseif (not urgentOnly) then
                    if stacks == 1 then
                        score = 175 + creepKills * 35 + centerBonus; reason = "raze_double_stack_escalate"
                    elseif creepKills >= 1 then
                        score = 160 + (rangedKill and 45 or 20) + creepKills * 25 + centerBonus
                        reason = "raze_double_value_cs_and_hero"
                    elseif enemyContestingOurCreep and state.enemyDisrespectCount >= 1 and M.ManaPct(bot) >= 0.35 then
                        score = 148 + centerBonus; reason = "raze_punish_disrespect_on_cs"
                    elseif M.ManaPct(bot) >= 0.48 and centerOff <= 155 then
                        score = 102 + centerBonus; reason = "raze_sweetspot_harass"
                    end

                    -- ADAPTIVE OPENAI PUMP-FAKE (ONLY when NO immediate CS/Deny is waiting!)
                    local fakeCd = enemyContestingOurCreep and 2.6 or 4.0
                    if score == 0 and state.enemyDisrespectCount == 0
                        and (now - state.lastPumpFakeAt) >= fakeCd
                        and M.ManaPct(bot) >= 0.25 and distE >= 220 and distE <= 880 then
                        if enemyContestingOurCreep then
                            score = 88; reason = "raze_cs_denial_pump_fake"; isFake = true
                        elseif idx == 2 or idx == 3 then
                            score = 68; reason = "raze_zoning_pump_fake"; isFake = true
                        end
                    end
                end

                if score > bestScore then
                    bestScore  = score
                    bestIdx    = idx
                    bestAimLoc = ePred
                    bestReason = reason
                end
            end
        end

        -- 4A-2. ACTIVE MULTI-RAZE CHASE / GAP-CLOSE BETWEEN RAZES (C -> Step -> X -> Step -> Z!)
        if (not urgentOnly) and bestScore < 130 and myHp >= 0.32 and (not isInsideEnemyTower(bot, eLoc) or eHp <= rDmg) then
            local wantComboChase = (stacks >= 1 and readyCnt >= 1 and effMp >= 80)
                or (lethalCombo and readyCnt >= 2)
                or (isSalving and razes[3] ~= nil and distE <= 1080)

            if wantComboChase and distE <= 1080 then
                local targetRazeDist, minDelta = nil, 99999
                for idx = 1, 3 do
                    if razes[idx] then
                        local delta = math.abs(distE - C.RAZE_DIST[idx])
                        if delta < minDelta then minDelta = delta; targetRazeDist = C.RAZE_DIST[idx] end
                    end
                end
                if targetRazeDist then
                    local lastAtk = (bot.GetLastAttackTime and bot:GetLastAttackTime()) or 0
                    local spa = (bot.GetSecondsPerAttack and bot:GetSecondsPerAttack()) or 0.95
                    if distE <= C.ATTACK_RANGE and (now - lastAtk) >= spa * 0.92 and not isSalving then
                        bot:Action_AttackUnit(enemy, false)
                        return true, "raze_combo_weave_auto"
                    end

                    local stepLoc
                    if distE > targetRazeDist then
                        stepLoc = M.PointTowards(bLoc, ePred, math.min(260, distE - targetRazeDist + 60))
                    else
                        stepLoc = M.PointTowards(ePred, bLoc, targetRazeDist)
                    end
                    state.comboActiveUntil = now + 2.2
                    bot:Action_MoveToLocation(stepLoc)
                    return true, isSalving and "raze_chase_cancel_salve" or "raze_combo_step_in"
                end
            end
        end
    end

    -- 4B. Pure Wave-Clear / Ranged-Creep Secure Raze (only when not urgentOnly & mana healthy!)
    if (not urgentOnly) and bestScore < 130 and enemyCreeps and #enemyCreeps >= 1 and M.ManaPct(bot) >= 0.40 then
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if M.IsValid(c) then
                local cLoc = c:GetLocation()
                local distC = M.Dist2D(bLoc, cLoc)
                local cRazeDmg = M.EstimateRazeDamage(bot, c, 0)
                if (c:GetHealth() or 9999) <= cRazeDmg then
                    local matches = bestRazeIndicesForDist(distC, 25)
                    for mi = 1, #matches do
                        local idx = matches[mi]
                        if razes[idx] then
                            local aimDeg = M.DesiredFacingDeg(bLoc, cLoc)
                            local center = M.PointAlongFacing(bLoc, aimDeg, C.RAZE_DIST[idx])
                            local kills, rangedKill = 0, false
                            for j = 1, #enemyCreeps do
                                local o = enemyCreeps[j]
                                if M.IsValid(o) and M.Dist2D(o:GetLocation(), center) <= C.RAZE_RADIUS
                                    and (o:GetHealth() or 9999) <= cRazeDmg then
                                    kills = kills + 1
                                    if string.find((o.GetUnitName and o:GetUnitName()) or "", "ranged") then
                                        rangedKill = true
                                    end
                                end
                            end
                            local sc = 0
                            if kills >= 2 then sc = 128 + kills * 20
                            elseif rangedKill and distC > 460 then sc = 118 end
                            if sc > bestScore then
                                bestScore  = sc
                                bestIdx    = idx
                                bestAimLoc = cLoc
                                bestReason = kills >= 2 and "raze_multi_cs" or "raze_secure_ranged_cs"
                                isFake     = false
                            end
                        end
                    end
                end
            end
        end
    end

    if not bestIdx or not bestAimLoc or bestScore < 60 then
        return false, nil
    end

    -- STRICT TURN-BEFORE-CAST DISCIPLINE (ZERO RANDOM-DIRECTION RAZES!):
    -- Uses Valve's native Action_MoveDirectly (ignores creep pathfinding detours!)
    -- and strict 7.5-degree native IsFacingLocation alignment before firing!
    if not M.IsFacingPoint(bot, bestAimLoc, 7.5) then
        local turnStep = M.PointTowards(bLoc, bestAimLoc, 75)
        if bot.Action_MoveDirectly then
            bot:Action_MoveDirectly(turnStep)
        else
            bot:Action_MoveToLocation(turnStep)
        end
        return true, "raze_turn_to_face_" .. tostring(bestIdx)
    end

    -- Final safety sanity check: verify projected Raze circle STRICTLY covers bestAimLoc (true 250u radius)!
    local myFacing = (bot.GetFacing and bot:GetFacing()) or M.DesiredFacingDeg(bLoc, bestAimLoc)
    local willHit = RC.IsInsideRaze(bLoc, myFacing, bestIdx, bestAimLoc, 0)
    if not willHit then
        local turnStep = M.PointTowards(bLoc, bestAimLoc, 75)
        if bot.Action_MoveDirectly then
            bot:Action_MoveDirectly(turnStep)
        else
            bot:Action_MoveToLocation(turnStep)
        end
        return true, "raze_turn_to_face_" .. tostring(bestIdx)
    end

    state.activeRazeIdx     = bestIdx
    state.activeRazeStart   = now
    state.activeRazeTarget  = enemy
    state.isIntentionalFake = isFake
    if isFake then
        state.fakeCancelAt = 0.25 + ((math.floor(now * 10) % 4) * 0.03)
        state.fakeEnemyStartLoc = M.IsValidEnemy(enemy) and enemy:GetLocation() or nil
    else
        state.lastRazeCastAt = now
        state.enemyDisrespectCount = 0
        if bestReason == "raze_double_stack_escalate" or bestReason == "raze_lethal_combo_chain" then
            state.comboActiveUntil = now + 2.5
        end
    end

    -- Atomic cast (NEVER overwrite with a conflicting same-tick Action_UseAbility(treads)!)
    bot:Action_UseAbility(razes[bestIdx])
    return true, bestReason
end

return RC
