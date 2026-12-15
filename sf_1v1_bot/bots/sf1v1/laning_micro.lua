--------------------------------------------------------------------------------
-- OpenSF 1v1: Frame-Perfect Last-Hitting, Denying, S-Key Attack Canceling,
--             Creep-Aggro Manipulation, High-Ground Positioning & Tower Siege
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local LM = {}

local state = {
    lastAggroPullAt   = -99,
    aggroPullUntil    = -99,
    swingTarget       = nil,
    swingStartAt      = -99,
    lastSwingCancelAt = -99,
}

function LM.ResetForTest()
    state = {
        lastAggroPullAt   = -99,
        aggroPullUntil    = -99,
        swingTarget       = nil,
        swingStartAt      = -99,
        lastSwingCancelAt = -99,
    }
end

local function isRangedCreep(c)
    if not M.IsValid(c) then return false end
    local name = (c.GetUnitName and c:GetUnitName()) or ""
    return string.find(name, "ranged") ~= nil or string.find(name, "siege") ~= nil
end

-- Predict a creep's HP after `dt` seconds by summing all enemy/ally creeps & towers hitting it!
function LM.PredictCreepHP(creep, dt, allCreeps, towers)
    if not M.IsValid(creep) then return 0 end
    local hp = creep:GetHealth() or 0
    if dt <= 0 then return hp end

    local incomingDps = 0
    local cTeam = creep:GetTeam()
    local cArmor = (creep.GetArmor and creep:GetArmor()) or 1
    local mult = M.ArmorMultiplier(cArmor)

    if allCreeps then
        for i = 1, #allCreeps do
            local u = allCreeps[i]
            if M.IsValid(u) and u:GetTeam() ~= cTeam then
                local tgt = u.GetAttackTarget and u:GetAttackTarget() or nil
                if tgt == creep then
                    local ad = (u.GetAttackDamage and u:GetAttackDamage()) or 21
                    local aps = (u.GetAttacksPerSecond and u:GetAttacksPerSecond()) or 1.0
                    incomingDps = incomingDps + ad * aps * mult
                end
            end
        end
    end

    if towers then
        for i = 1, #towers do
            local t = towers[i]
            if M.IsValid(t) and t:GetTeam() ~= cTeam then
                local tgt = t.GetAttackTarget and t:GetAttackTarget() or nil
                if tgt == creep then
                    local ad = (t.GetAttackDamage and t:GetAttackDamage()) or 90
                    local aps = (t.GetAttacksPerSecond and t:GetAttacksPerSecond()) or 1.1
                    incomingDps = incomingDps + ad * aps * mult
                end
            end
        end
    end

    return math.max(0, hp - incomingDps * dt), incomingDps
end

-- Helper: Is location inside enemy Mid T1 tower firing range (850u)?
local function isInsideEnemyTower(bot, loc, enemyT1)
    if not M.IsValid(enemyT1) then return false end
    return M.Dist2D(loc, enemyT1:GetLocation()) <= 850
end

-- Helper: Count allied lane creeps currently tanking inside enemy T1 range
local function countAllyCreepsUnderTower(allyCreeps, enemyT1)
    if not M.IsValid(enemyT1) then return 0 end
    local cnt = 0
    local tLoc = enemyT1:GetLocation()
    for i = 1, #allyCreeps do
        if M.IsValid(allyCreeps[i]) and M.Dist2D(allyCreeps[i]:GetLocation(), tLoc) <= 820 then
            cnt = cnt + 1
        end
    end
    return cnt
end

--------------------------------------------------------------------------------
-- 1. Tower Aggro Shedding: If enemy T1 targets SF, immediately A-click an allied creep!
--------------------------------------------------------------------------------
function LM.TryShedTowerAggro(bot, allyCreeps, enemyT1)
    if not M.IsValid(enemyT1) then return false, nil end
    local tTgt = enemyT1.GetAttackTarget and enemyT1:GetAttackTarget() or nil
    if tTgt ~= bot then return false, nil end

    local bLoc = bot:GetLocation()
    local bestCreep, bestHp = nil, 99999
    for i = 1, #allyCreeps do
        local c = allyCreeps[i]
        if M.IsValid(c) and M.Dist2D(c:GetLocation(), enemyT1:GetLocation()) <= 820
            and M.Dist2D(bLoc, c:GetLocation()) <= C.ATTACK_RANGE + 150 then
            local hp = c:GetHealth() or 9999
            if hp < bestHp then bestHp = hp; bestCreep = c end
        end
    end
    if bestCreep then
        bot:Action_AttackUnit(bestCreep, true)
        return true, "shed_tower_aggro"
    end
    -- No allied creep under tower -> step cleanly outside 860u tower radius!
    local safeLoc = M.PointTowards(bLoc, C.FOUNTAIN[bot:GetTeam()], 280)
    bot:Action_MoveToLocation(safeLoc)
    return true, "step_out_of_tower"
end

--------------------------------------------------------------------------------
-- 2. OpenAI S-Key Attack-Animation Canceling (Fake-Swinging / Exact CS Timing)
--    If we started winding up on a creep that WON'T die on impact yet, cancel
--    right before projectile release so we instantly re-time the exact kill frame!
--------------------------------------------------------------------------------
function LM.TryAttackAnimationCancel(bot, allCreeps, towers)
    local now = M.Now()
    if not M.IsValid(state.swingTarget) then
        state.swingTarget = nil
        return false, nil
    end

    local ap = M.GetEffectiveAttackPoint(bot)
    local elapsed = now - state.swingStartAt
    if elapsed > ap + 0.12 then
        -- Swing already released or stale
        state.swingTarget = nil
        return false, nil
    end

    -- Check right before projectile launch (65%..92% of attack point!)
    if elapsed >= ap * 0.62 and elapsed <= ap * 0.94 and (now - state.lastSwingCancelAt) >= 0.16 then
        local target = state.swingTarget
        local remainToImpact = math.max(0.05, (ap - elapsed) + M.UnitDist(bot, target) / C.PROJECTILE_SPEED)
        local predHp = LM.PredictCreepHP(target, remainToImpact, allCreeps, towers)
        local myDmg = M.EstimateAutoDamage(bot, target)
        -- Still too much HP to secure CS/Deny? Cancel the windup (S-key!) and hold!
        if predHp > myDmg * 1.05 and predHp <= myDmg * 2.10 then
            if bot.Action_ClearActions then
                bot:Action_ClearActions(true)
            end
            state.lastSwingCancelAt = now
            state.swingTarget = nil
            return true, "s_key_attack_cancel_hold"
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Creep-Aggro Manipulation (Pulling Enemy Melees onto Our High Ground!)
--------------------------------------------------------------------------------
function LM.TryCreepAggroPull(bot, enemy, enemyCreeps, allyCreeps, enemyT1)
    if not M.IsValidEnemy(enemy) or not enemyCreeps or #enemyCreeps == 0 then return false, nil end
    local now = M.Now()
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()

    -- Step 2 of Aggro Pull: immediately walk back toward our high ground so creeps follow!
    if now < state.aggroPullUntil then
        local backLoc = M.PointTowards(bLoc, C.HIGH_GROUND_ANCHOR[team], 320)
        bot:Action_MoveToLocation(backLoc)
        return true, "creep_aggro_pull_back"
    end

    if (now - state.lastAggroPullAt) < C.AGGRO_COOLDOWN then return false, nil end

    -- Pull aggro when wave is pushed forward into river or enemy high ground (we want it on OUR hill!)
    local myZ = (GetHeightLevel and GetHeightLevel(bLoc)) or (bLoc.z or 128)
    local hgZ = (GetHeightLevel and GetHeightLevel(C.HIGH_GROUND_ANCHOR[team])) or (C.HIGH_GROUND_ANCHOR[team].z or 128)
    local inRiverOrLow = (myZ < hgZ) or (M.Dist2D(bLoc, C.HIGH_GROUND_ANCHOR[team]) > 550)
    if not inRiverOrLow then return false, nil end

    -- Must have at least 1 enemy melee creep within 500u aggro radius AND no immediate lethal CS!
    local closeMelee = 0
    local myDmg = M.EstimateAutoDamage(bot, enemyCreeps[1])
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if M.IsValid(c) then
            if (c:GetHealth() or 9999) <= myDmg * 1.35 then
                return false, nil -- Don't pull aggro right as a creep is about to die!
            end
            if (not isRangedCreep(c)) and M.Dist2D(bLoc, c:GetLocation()) <= C.AGGRO_RADIUS - 25 then
                closeMelee = closeMelee + 1
            end
        end
    end
    if closeMelee == 0 then return false, nil end

    -- Issue global right-click aggro command on enemy SF, then immediately pull back next tick!
    state.lastAggroPullAt = now
    state.aggroPullUntil  = now + 0.55
    bot:Action_AttackUnit(enemy, true)
    return true, "creep_aggro_pull_trigger"
end

--------------------------------------------------------------------------------
-- 4. Core 1v1 Laning Micro Decision Engine:
--    CS > Deny > Salve Cancel > Aggro Pull > Safe Harass > Tower Siege > High-Ground Tether
--------------------------------------------------------------------------------
function LM.Execute(bot, enemy)
    if not M.IsValid(bot) then return false, nil end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local bLoc = bot:GetLocation()
    local now = M.Now()
    local souls = M.GetSouls(bot)

    local enemyCreeps = bot:GetNearbyLaneCreeps(1300, true) or {}
    local allyCreeps  = bot:GetNearbyLaneCreeps(1300, false) or {}
    local allCreeps   = {}
    for i = 1, #enemyCreeps do allCreeps[#allCreeps + 1] = enemyCreeps[i] end
    for i = 1, #allyCreeps  do allCreeps[#allCreeps + 1]  = allyCreeps[i] end

    local ownT1   = M.GetMidT1(team)
    local enemyT1 = M.GetMidT1(enemyTeam)
    local towers  = {}
    if ownT1   then towers[#towers + 1] = ownT1 end
    if enemyT1 then towers[#towers + 1] = enemyT1 end

    -- PRIORITY 1: Shed Enemy Tower Aggro Immediately!
    local shed, shedTag = LM.TryShedTowerAggro(bot, allyCreeps, enemyT1)
    if shed then return true, shedTag end

    -- PRIORITY 2: S-Key Attack-Animation Cancel (prevents hitting creeps too early!)
    local canceled, cancelTag = LM.TryAttackAnimationCancel(bot, allCreeps, towers)
    if canceled then return true, cancelTag end

    -- PRIORITY 3: Break Enemy SF's Healing Salve immediately with auto-attack!
    if M.IsValidEnemy(enemy) and enemy.HasModifier and enemy:HasModifier("modifier_flask_healing") then
        local dE = M.UnitDist(bot, enemy)
        if dE <= C.ATTACK_RANGE + 140 and (not isInsideEnemyTower(bot, enemy:GetLocation(), enemyT1) or countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2) then
            bot:Action_AttackUnit(enemy, true)
            return true, "break_enemy_salve_auto"
        end
    end

    -- PRIORITY 4: Score ALL Last-Hits & Denies with Exact Projectile-Impact Math!
    -- Early game (<14 souls): every CS & Deny = +2 permanent damage snowball!
    local bestCreep, bestScore, bestKind, bestNeedPrep = nil, -9999, nil, false
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or C.ATTACK_RANGE
    local enemyNear = M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) <= 950

    -- 4A. Evaluate Enemy Creeps (Last-Hits + S-Key Prep)
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if M.IsValid(c) and (not c.IsInvulnerable or not c:IsInvulnerable()) then
            local cLoc = c:GetLocation()
            local dist = M.Dist2D(bLoc, cLoc)
            -- Don't walk straight under enemy T1 with 0 allied creeps tanking!
            local safePos = (not isInsideEnemyTower(bot, cLoc, enemyT1))
                or (countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2)
            if safePos and dist <= atkRange + 360 then
                local dmg = M.EstimateAutoDamage(bot, c)
                local tHit = M.TimeToHit(bot, c) + math.max(0, dist - atkRange) / 310.0
                local predHp, incDps = LM.PredictCreepHP(c, tHit, allCreeps, towers)
                local curHp = c:GetHealth() or 9999
                local ranged = isRangedCreep(c)

                if predHp <= dmg then
                    -- EXACT KILL WINDOW!
                    local sc = 220 + (ranged and 85 or 0) + (souls < 14 and 40 or 0) - (predHp / math.max(1, dmg)) * 30 - dist * 0.04
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "lasthit"; bestNeedPrep = false
                    end
                elseif predHp <= dmg * 1.48 and dist <= atkRange + 60 and incDps > 15 then
                    -- S-KEY PRE-SWING WINDOW (wind up early, cancel if not lethal yet!)
                    local sc = 110 + (ranged and 50 or 0) - dist * 0.03
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "lasthit_prep"; bestNeedPrep = true
                    end
                elseif (not enemyNear) and curHp > dmg * 2.2 and dist <= atkRange + 120 and #enemyCreeps >= 2 then
                    -- Enemy SF is dead/gone -> push wave into enemy T1 to chip the tower!
                    local sc = 45 + (ranged and 20 or 0) - dist * 0.02
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "push_wave"; bestNeedPrep = false
                    end
                end
            end
        end
    end

    -- 4B. Evaluate Allied Creeps (Denies! Denying Ranged Creep = HUGE 1v1 SF win lever!)
    for i = 1, #allyCreeps do
        local c = allyCreeps[i]
        if M.IsValid(c) and M.HealthPct(c) < 0.50 then
            local cLoc = c:GetLocation()
            local dist = M.Dist2D(bLoc, cLoc)
            if dist <= atkRange + 280 then
                local dmg = M.EstimateAutoDamage(bot, c)
                local tHit = M.TimeToHit(bot, c) + math.max(0, dist - atkRange) / 310.0
                local predHp, incDps = LM.PredictCreepHP(c, tHit, allCreeps, towers)
                local ranged = isRangedCreep(c)

                if predHp <= dmg then
                    -- Ranged creep deny outranks melee last-hit when contested (steals 50% XP + gives +2 souls!)
                    local sc = 195 + (ranged and 115 or 0) + (souls < 14 and 35 or 0) - dist * 0.04
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "deny"; bestNeedPrep = false
                    end
                elseif predHp <= dmg * 1.45 and dist <= atkRange + 50 and incDps > 15 and ranged then
                    local sc = 105 - dist * 0.03
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "deny_prep"; bestNeedPrep = true
                    end
                end
            end
        end
    end

    if bestCreep then
        local dist = M.UnitDist(bot, bestCreep)
        if dist > atkRange + 20 then
            -- Step just into max attack range (from our side of the creep!) to secure CS/Deny
            local stepLoc = M.PointTowards(bestCreep:GetLocation(), C.HIGH_GROUND_ANCHOR[team], atkRange - 35)
            bot:Action_MoveToLocation(stepLoc)
            return true, bestKind .. "_position"
        end
        if bestKind == "lasthit" or bestKind == "deny" or bestNeedPrep then
            state.swingTarget  = bestCreep
            state.swingStartAt = now
        end
        bot:Action_AttackUnit(bestCreep, true)
        return true, bestKind
    end

    -- PRIORITY 5: Creep-Aggro Pull to drag wave onto OUR high ground!
    local pulled, pullTag = LM.TryCreepAggroPull(bot, enemy, enemyCreeps, allyCreeps, enemyT1)
    if pulled then return true, pullTag end

    local myHpPct = M.HealthPct(bot)
    local enemySouls = M.IsValidEnemy(enemy) and M.GetSouls(enemy) or 0
    local enemyHpPct = M.IsValidEnemy(enemy) and M.HealthPct(enemy) or 1.0
    local myLvl = (bot.GetLevel and bot:GetLevel()) or 1
    local eLvl  = (M.IsValidEnemy(enemy) and enemy.GetLevel and enemy:GetLevel()) or myLvl
    local hasLaneAdvantage = M.IsValidEnemy(enemy) and myHpPct >= 0.40 and (
        (souls >= enemySouls + 3)
        or (myHpPct >= enemyHpPct + 0.15)
        or (myLvl > eLvl)
        or (M.GetRazeStacks(enemy) >= 1)
    )

    -- PRIORITY 6: Chip Enemy Mid T1 Tower (WIN CONDITION: destroying T1 wins the 1v1!)
    if M.IsValid(enemyT1) and (not enemyT1.IsInvulnerable or not enemyT1:IsInvulnerable()) then
        local creepsTanking = countAllyCreepsUnderTower(allyCreeps, enemyT1)
        local distT1 = M.UnitDist(bot, enemyT1)
        local safeToSiege = creepsTanking >= 2
            and (not M.IsValidEnemy(enemy) or M.UnitDist(bot, enemy) > 680 or enemyHpPct < 0.40 or hasLaneAdvantage)
        if safeToSiege and distT1 <= atkRange + 360 and myHpPct >= 0.38 then
            bot:Action_AttackUnit(enemyT1, true)
            return true, "siege_enemy_t1_win_condition"
        end
    end

    -- PRIORITY 7: Relentless Lane Pressure, CS-Window Punishment & Aggressive Orb-Walking!
    if M.IsValidEnemy(enemy) and myHpPct >= 0.28 then
        local dE = M.UnitDist(bot, enemy)
        local eLoc = enemy:GetLocation()
        local enemyUnderTower = isInsideEnemyTower(bot, eLoc, enemyT1) and countAllyCreepsUnderTower(allyCreeps, enemyT1) < 2
        local closeEnemyCreeps = 0
        for i = 1, #enemyCreeps do
            if M.IsValid(enemyCreeps[i]) and M.Dist2D(bLoc, enemyCreeps[i]:GetLocation()) <= C.AGGRO_RADIUS then
                closeEnemyCreeps = closeEnemyCreeps + 1
            end
        end

        -- Detect free CS-window punish: enemy SF is swinging at a creep (cannot trade back!)
        local eAtkTgt = enemy.GetAttackTarget and enemy:GetAttackTarget() or nil
        local enemySwingingAtCreep = (eAtkTgt ~= nil and eAtkTgt ~= bot)
        local safeAggro = (closeEnemyCreeps <= 1)
            or ((now - state.lastAggroPullAt) < C.AGGRO_COOLDOWN)
            or (souls >= 12)
            or (enemySwingingAtCreep and closeEnemyCreeps <= 2)
            or (hasLaneAdvantage and closeEnemyCreeps <= 2)

        if (not enemyUnderTower) and safeAggro then
            if dE <= atkRange + 90 then
                -- Orb-walk backswing step: press forward when dominating/stacked, kite back if enemy closer!
                local lastAtk = (bot.GetLastAttackTime and bot:GetLastAttackTime()) or 0
                local ap = M.GetEffectiveAttackPoint(bot)
                local spa = (bot.GetSecondsPerAttack and bot:GetSecondsPerAttack()) or 0.95
                local since = now - lastAtk
                if lastAtk > 0 and since > ap + 0.03 and since < spa * 0.80 then
                    local rStacks = M.GetRazeStacks(enemy)
                    if (rStacks >= 1 or hasLaneAdvantage) and myHpPct >= 0.42 and dE > 340 then
                        bot:Action_MoveToLocation(M.PointTowards(bLoc, eLoc, 155))
                        return true, "orbwalk_press_advantage"
                    elseif dE < 410 and not hasLaneAdvantage then
                        bot:Action_MoveToLocation(M.PointTowards(bLoc, C.HIGH_GROUND_ANCHOR[team], 150))
                        return true, "orbwalk_kite_highground"
                    end
                end
                bot:Action_AttackUnit(enemy, false)
                return true, enemySwingingAtCreep and "harass_punish_enemy_cs" or "harass_enemy_sf"
            elseif hasLaneAdvantage and dE <= atkRange + 240 and myHpPct >= 0.48 then
                -- Proactively step up to zone & bully enemy SF off the wave when we have Soul/HP/Level lead!
                bot:Action_MoveToLocation(M.PointTowards(bLoc, eLoc, 180))
                return true, "zone_pressure_step_forward"
            end
        end
    end

    -- PRIORITY 8: Optimal Mid-Lane Positioning (Aggressive Forward Stance when Ahead, High Ground Tether otherwise!)
    local anchorLoc = C.HIGH_GROUND_ANCHOR[team]
    local tetherDist = hasLaneAdvantage and 300 or 420
    if #enemyCreeps > 0 then
        local closestC, bestD = nil, 99999
        for i = 1, #enemyCreeps do
            if M.IsValid(enemyCreeps[i]) then
                local d = M.Dist2D(enemyCreeps[i]:GetLocation(), C.MID_T1[team])
                if d < bestD then bestD = d; closestC = enemyCreeps[i] end
            end
        end
        if closestC then
            local tether = M.PointTowards(closestC:GetLocation(), C.MID_T1[team], tetherDist)
            if isInsideEnemyTower(bot, tether, enemyT1) and countAllyCreepsUnderTower(allyCreeps, enemyT1) < 2 then
                tether = M.PointTowards(enemyT1:GetLocation(), C.MID_T1[team], 890)
            end
            anchorLoc = tether
        end
    elseif #allyCreeps > 0 then
        local leadA, bestD = nil, 99999
        for i = 1, #allyCreeps do
            if M.IsValid(allyCreeps[i]) then
                local d = M.Dist2D(allyCreeps[i]:GetLocation(), C.MID_T1[enemyTeam])
                if d < bestD then bestD = d; leadA = allyCreeps[i] end
            end
        end
        if leadA then
            anchorLoc = M.PointTowards(leadA:GetLocation(), C.MID_T1[team], hasLaneAdvantage and 240 or 320)
        end
    end

    -- If enemy SF has a deadly Raze stack on US, back off slightly outside Med/Far Raze range!
    if M.IsValidEnemy(enemy) and M.GetRazeStacks(bot) >= 2 and myHpPct < 0.65 then
        local safeBack = M.PointTowards(enemy:GetLocation(), C.MID_T1[team], 980)
        bot:Action_MoveToLocation(safeBack)
        return true, "respect_enemy_raze_stacks"
    end

    if M.Dist2D(bLoc, anchorLoc) > 60 then
        bot:Action_MoveToLocation(anchorLoc)
        return true, hasLaneAdvantage and "mid_lane_forward_pressure" or "mid_lane_tether"
    end

    return false, nil
end

return LM
