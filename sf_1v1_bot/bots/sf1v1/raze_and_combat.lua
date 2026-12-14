--------------------------------------------------------------------------------
-- OpenSF 1v1: Signature OpenAI Shadowraze Mastery, Anti-Raze Animation Dodging,
--             Anti-Whiff / Raze Pump-Faking, Feast of Souls & Eul's-Requiem!
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local RC = {}

local state = {
    -- Tracks our own active Raze / Requiem windup for frame-tight anti-whiff & pump-faking!
    activeRazeIdx    = nil,
    activeRazeStart  = -99,
    activeRazeTarget = nil,
    isIntentionalFake = false,
    lastPumpFakeAt   = -99,
    -- Facing turn-before-cast target
    turnTargetLoc    = nil,
    turnForRazeIdx   = nil,
    turnExpiresAt    = -99,
    -- Eul's -> Requiem combo lock
    eulsComboUntil   = -99,
    eulsTarget       = nil,
}

function RC.ResetForTest()
    state = {
        activeRazeIdx     = nil,
        activeRazeStart   = -99,
        activeRazeTarget  = nil,
        isIntentionalFake = false,
        lastPumpFakeAt    = -99,
        turnTargetLoc     = nil,
        turnForRazeIdx    = nil,
        turnExpiresAt     = -99,
        eulsComboUntil    = -99,
        eulsTarget        = nil,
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

-- Check which Raze index (1=Near 200, 2=Med 450, 3=Far 700) best covers `dist`
local function bestRazeIndicesForDist(dist)
    local matches = {}
    for idx = 1, 3 do
        local centerDist = C.RAZE_DIST[idx]
        if math.abs(dist - centerDist) <= (C.RAZE_RADIUS - 22) then
            matches[#matches + 1] = idx
        end
    end
    return matches
end

--------------------------------------------------------------------------------
-- 1. ANTI-RAZE ANIMATION & FACING DODGER (OpenAI's Signature Defensive Reflex!)
--    Watches enemy SF's active ability windup every 0.033s, projects the exact
--    250u Raze circle along enemy's facing ray, and sidesteps cleanly out!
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
            -- If we have Eul's ready, Cyclone the enemy (cancels/delays!) OR self-Eul's right before impact!
            local euls = M.FindReadyItem(bot, "item_cyclone")
            if euls and d <= 575 then
                bot:Action_UseAbilityOnEntity(euls, enemy)
                return true, "euls_interrupt_enemy_requiem"
            end
            -- Otherwise run straight away from Requiem epicenter!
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

    -- Compute shortest safe exit outside the 250u Raze circle (+75u margin = 325u from center!)
    -- Test 4 candidate exits (perpendicular left/right, radially away, toward our tower)
    -- and pick the one closest to our current spot that is safest (out of enemy tower & toward our side!)
    local rad = eFacing * (math.pi / 180.0)
    local fx, fy = math.cos(rad), math.sin(rad)
    local px, py = -fy, fx -- perpendicular to enemy's facing ray!
    local ownT1 = C.MID_T1[team]
    local enemyT1 = C.MID_T1[(team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT]

    local candidates = {
        Vector(razeCenter.x + px * 320, razeCenter.y + py * 320, bLoc.z or 128),
        Vector(razeCenter.x - px * 320, razeCenter.y - py * 320, bLoc.z or 128),
        M.PointTowards(razeCenter, ownT1, 330),
    }
    -- Also allow stepping straight radially away from Raze center!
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
-- 2. ANTI-WHIFF & OPENAI RAZE PUMP-FAKE CANCELER (0% Wasted Mana!)
--    While SF is winding up a Raze (0.55s) or Requiem (1.67s), checks every
--    0.033s if the enemy walked out of our projected circle — if so (or if this
--    was an intentional pump-fake), immediately cancels via Action_ClearActions!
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
            -- Don't cancel if enemy is Cycloned right above us!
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
    -- A. Intentional OpenAI Pump-Fake: cancel cleanly at 0.28s-0.44s!
    if state.isIntentionalFake and elapsed >= 0.26 then
        if bot.Action_ClearActions then bot:Action_ClearActions(true) end
        state.activeRazeIdx = nil
        state.isIntentionalFake = false
        state.lastPumpFakeAt = now
        return true, "raze_pump_fake_cancel"
    end

    -- B. Live Anti-Whiff Check during castpoint (0.14s .. 0.48s):
    if elapsed >= 0.12 and elapsed <= 0.49 then
        local bLoc = bot:GetLocation()
        local myFacing = (bot.GetFacing and bot:GetFacing()) or 0
        local razeCenter = M.PointAlongFacing(bLoc, myFacing, C.RAZE_DIST[castingIdx])
        local remCast = math.max(0.05, C.RAZE_CAST_POINT - elapsed)

        local hitsEnemy = false
        if M.IsValidEnemy(enemy) then
            local ePred = M.PredictLocation(enemy, remCast * 0.85) or enemy:GetLocation()
            if M.Dist2D(ePred, razeCenter) <= C.RAZE_RADIUS + 10 then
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

        -- Neither enemy hero nor a creep last-hit will land -> CANCEL IMMEDIATELY (save 80-90 mana!)
        if (not hitsEnemy) and (not killsCreep) then
            if bot.Action_ClearActions then bot:Action_ClearActions(true) end
            state.activeRazeIdx = nil
            state.isIntentionalFake = false
            return true, "raze_anti_whiff_cancel"
        end
    end

    -- Still cleanly winding up a guaranteed hit -> don't overwrite the cast!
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

    -- Step 2 & 3: Enemy is ALREADY Cycloned -> walk directly underneath -> fire Requiem at 1.72s remaining!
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
            -- Wait directly under enemy for exact 1.67s timing!
            bot:Action_MoveToLocation(eLoc)
            return true, "euls_requiem_hold_timing"
        end
    end

    -- Step 1: Initiate Eul's -> Requiem One-Shot when souls >= 12 and enemy in 575u Eul's range!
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

    -- Close-range lethal Requiem without Eul's (if enemy walks right on top of us <= 210u!)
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
-- 4. FACING-FIRST SHADOWRAZE MASTERY (Double-Value CS+Harass, Triple-Raze Lethal,
--    Salve Cancel & OpenAI Zoning Pump-Fakes)
--------------------------------------------------------------------------------
function RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, treadSwitchFn)
    if not M.IsValid(bot) then return false, nil end
    local now  = M.Now()
    local bLoc = bot:GetLocation()

    -- A. Feast of Souls (Patch 7.36+ `nevermore_frenzy`): pop on lethal all-in or rich soul trade!
    local frenzy = M.GetReadyAbility(bot, "nevermore_frenzy")
    if frenzy and M.IsValidEnemy(enemy) and M.GetSouls(bot) >= 10 then
        local dE = M.UnitDist(bot, enemy)
        if dE <= C.ATTACK_RANGE + 140 and (M.GetRazeStacks(enemy) >= 1 or M.HealthPct(enemy) < 0.60) then
            bot:Action_UseAbility(frenzy)
            return true, "feast_of_souls_allin"
        end
    end

    -- Check ready Razes (Z=1, X=2, C=3)
    local razes = {
        [1] = M.GetReadyAbility(bot, C.RAZE_NAMES[1]),
        [2] = M.GetReadyAbility(bot, C.RAZE_NAMES[2]),
        [3] = M.GetReadyAbility(bot, C.RAZE_NAMES[3]),
    }
    if not (razes[1] or razes[2] or razes[3]) then return false, nil end

    -- Score every ready Raze against (1) Enemy SF + Double-Value Creeps, (2) Pure Creep Wave CS
    local bestIdx, bestAimLoc, bestScore, bestReason, isFake = nil, nil, 0, nil, false

    -- 4A. Hero-Targeted Raze Evaluation (with velocity prediction!)
    if M.IsValidEnemy(enemy) and not (enemy.IsInvulnerable and enemy:IsInvulnerable())
        and not (enemy.IsMagicImmune and enemy:IsMagicImmune()) then
        local ePred = M.PredictLocation(enemy, C.RAZE_CAST_POINT * 0.78) or enemy:GetLocation()
        local distE = M.Dist2D(bLoc, ePred)
        local rDmg  = M.EstimateRazeDamage(bot, enemy, 0)
        local eHp   = enemy:GetHealth() or 9999
        local stacks = M.GetRazeStacks(enemy)
        local isSalving = enemy.HasModifier and enemy:HasModifier("modifier_flask_healing")
        local matches = bestRazeIndicesForDist(distE)

        for mi = 1, #matches do
            local idx = matches[mi]
            if razes[idx] then
                -- Count how many enemy lane creeps ALSO die in this exact Raze (Double-Value!)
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
                if eHp <= rDmg then
                    score = 300; reason = "raze_lethal_kill"
                elseif isSalving then
                    score = 220; reason = "raze_cancel_enemy_salve"
                elseif stacks >= 2 then
                    score = 210 + creepKills * 35; reason = "raze_triple_stack_burst"
                elseif stacks == 1 then
                    score = 155 + creepKills * 40; reason = "raze_double_stack_escalate"
                elseif creepKills >= 1 then
                    -- OpenAI's Bread-and-Butter: Double-Value Raze (secures CS + hits enemy SF!)
                    score = 150 + (rangedKill and 45 or 20) + creepKills * 25
                    reason = "raze_double_value_cs_and_hero"
                elseif M.ManaPct(bot) >= 0.55 and math.abs(distE - C.RAZE_DIST[idx]) <= 155 then
                    -- Clean solo harass Raze when enemy walks into sweet-spot & mana is healthy!
                    score = 92; reason = "raze_sweetspot_harass"
                end

                -- Deliberate OpenAI Zoning Pump-Fake when low-medium mana & enemy at outer edge!
                if score == 0 and (now - state.lastPumpFakeAt) >= 4.2
                    and M.ManaPct(bot) >= 0.30 and distE >= 460 and distE <= 880
                    and (idx == 2 or idx == 3) then
                    score = 65; reason = "raze_zoning_pump_fake"; isFake = true
                end

                if score > bestScore then
                    bestScore  = score
                    bestIdx    = idx
                    bestAimLoc = ePred
                    bestReason = reason
                end
            end
        end
    end

    -- 4B. Pure Wave-Clear / Ranged-Creep Secure Raze (only if no higher hero Raze & mana healthy!)
    if bestScore < 130 and enemyCreeps and #enemyCreeps >= 1 and M.ManaPct(bot) >= 0.40 then
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if M.IsValid(c) then
                local cLoc = c:GetLocation()
                local distC = M.Dist2D(bLoc, cLoc)
                local cRazeDmg = M.EstimateRazeDamage(bot, c, 0)
                if (c:GetHealth() or 9999) <= cRazeDmg then
                    local matches = bestRazeIndicesForDist(distC)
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
                            -- Secure contested ranged creep (if >500u or enemy nearby!) OR >=2 simultaneous CS!
                            local sc = 0
                            if kills >= 2 then sc = 125 + kills * 20
                            elseif rangedKill and distC > 480 then sc = 115 end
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

    -- TURN-BEFORE-CAST DISCIPLINE: Never fire Raze while facing sideways!
    if not M.IsFacingPoint(bot, bestAimLoc, 14.0) then
        local turnStep = M.PointTowards(bLoc, bestAimLoc, 45)
        state.turnTargetLoc  = bestAimLoc
        state.turnForRazeIdx = bestIdx
        state.turnExpiresAt  = now + 0.35
        bot:Action_MoveToLocation(turnStep)
        return true, "raze_turn_to_face_" .. tostring(bestIdx)
    end

    -- Switch Power Treads to INT before casting Raze (if not a pump-fake)!
    if (not isFake) and treadSwitchFn then
        treadSwitchFn(bot, "int")
    end

    state.activeRazeIdx     = bestIdx
    state.activeRazeStart   = now
    state.activeRazeTarget  = enemy
    state.isIntentionalFake = isFake
    bot:Action_UseAbility(razes[bestIdx])
    return true, bestReason
end

return RC
