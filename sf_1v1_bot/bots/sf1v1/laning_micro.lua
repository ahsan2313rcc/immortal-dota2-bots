--------------------------------------------------------------------------------
-- OpenSF 1v1: Frame-Perfect Last-Hitting, Denying, Close-Range Projectile Speed,
--             Safe S-Key Prep Cancel, Creep-Aggro Pull & Aggressive Lane Pressure
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local LM = {}

local state = {
    lastAggroPullAt   = -99,
    aggroPullUntil    = -99,
    swingTarget       = nil,
    swingStartAt      = -99,
    swingIsPrep       = false, -- NEVER cancel real lasthit/deny swings; ONLY cancel prep swings!
    lastSwingCancelAt = -99,
}

function LM.ResetForTest()
    state = {
        lastAggroPullAt   = -99,
        aggroPullUntil    = -99,
        swingTarget       = nil,
        swingStartAt      = -99,
        swingIsPrep       = false,
        lastSwingCancelAt = -99,
    }
end

local function isRangedCreep(c)
    if not M.IsValid(c) then return false end
    local name = (c.GetUnitName and c:GetUnitName()) or ""
    return string.find(name, "ranged") ~= nil or string.find(name, "siege") ~= nil
end

-- Predict a creep's HP after `dt` seconds using:
--   1. In-flight tracking projectiles currently heading to this creep
--   2. Opposing creeps & towers targeting this creep
--   3. Proximity fallback for opposing melee creeps (<165u) whose GetAttackTarget flickers nil between swings!
function LM.PredictCreepHP(creep, dt, allCreeps, towers)
    if not M.IsValid(creep) then return 0, 0 end
    local hp = creep:GetHealth() or 0
    if dt <= 0 then return hp, 0 end

    local incomingDps = 0
    local projDmg = 0
    local cTeam  = creep:GetTeam()
    local cLoc   = creep:GetLocation()
    local cArmor = (creep.GetArmor and creep:GetArmor()) or 1
    local mult   = M.ArmorMultiplier(cArmor)

    -- 1. In-flight projectiles heading to this creep right now!
    if creep.GetIncomingTrackingProjectiles then
        local projs = creep:GetIncomingTrackingProjectiles() or {}
        for i = 1, #projs do
            local p = projs[i]
            if p and p.location then
                local pDist = M.Dist2D(cLoc, p.location)
                local arriveT = pDist / 900.0
                if arriveT <= dt + 0.08 then
                    if p.caster and M.IsValid(p.caster) then
                        local ad = (p.caster.GetAttackDamage and p.caster:GetAttackDamage()) or 24
                        projDmg = projDmg + ad * mult
                    else
                        projDmg = projDmg + 24 * mult
                    end
                end
            end
        end
    end

    -- 2. Opposing creeps attacking this creep (+ melee proximity fallback when GetAttackTarget is nil!)
    if allCreeps then
        for i = 1, #allCreeps do
            local u = allCreeps[i]
            if M.IsValid(u) and u:GetTeam() ~= cTeam then
                local tgt = u.GetAttackTarget and u:GetAttackTarget() or nil
                local ad  = (u.GetAttackDamage and u:GetAttackDamage()) or 21
                local aps = (u.GetAttacksPerSecond and u:GetAttacksPerSecond()) or 1.0
                if tgt == creep then
                    incomingDps = incomingDps + ad * aps * mult
                elseif tgt == nil and (not isRangedCreep(u)) and M.Dist2D(u:GetLocation(), cLoc) <= 165 then
                    -- Melee creep standing right next to this creep during backswing -> partial DPS credit!
                    incomingDps = incomingDps + ad * aps * mult * 0.55
                end
            end
        end
    end

    -- 3. Towers targeting this creep!
    if towers then
        for i = 1, #towers do
            local t = towers[i]
            if M.IsValid(t) and t:GetTeam() ~= cTeam then
                local tgt = t.GetAttackTarget and t:GetAttackTarget() or nil
                if tgt == creep then
                    local ad  = (t.GetAttackDamage and t:GetAttackDamage()) or 90
                    local aps = (t.GetAttacksPerSecond and t:GetAttacksPerSecond()) or 1.1
                    incomingDps = incomingDps + ad * aps * mult
                end
            end
        end
    end

    return math.max(0, hp - projDmg - incomingDps * dt), incomingDps + (projDmg / math.max(0.15, dt))
end

local function isInsideEnemyTower(loc, enemyT1)
    if not M.IsValid(enemyT1) then return false end
    return M.Dist2D(loc, enemyT1:GetLocation()) <= 850
end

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
    local safeLoc = M.PointTowards(bLoc, C.FOUNTAIN[bot:GetTeam()], 280)
    bot:Action_MoveToLocation(safeLoc)
    return true, "step_out_of_tower"
end

--------------------------------------------------------------------------------
-- 2. Safe S-Key Prep Cancel (ONLY cancels `prep` swings when creep still has
--    >1.25x damage HP; NEVER cancels a real committed lasthit or deny swing!)
--------------------------------------------------------------------------------
function LM.TryAttackAnimationCancel(bot, allCreeps, towers)
    local now = M.Now()
    if not M.IsValid(state.swingTarget) then
        state.swingTarget = nil
        state.swingIsPrep = false
        return false, nil
    end

    local ap = M.GetEffectiveAttackPoint(bot)
    local elapsed = now - state.swingStartAt
    if elapsed > ap + 0.10 then
        state.swingTarget = nil
        state.swingIsPrep = false
        return false, nil
    end

    -- NEVER cancel a real committed lasthit or deny! Only cancel prep swings!
    if not state.swingIsPrep then
        return false, nil
    end

    if elapsed >= ap * 0.62 and elapsed <= ap * 0.94 and (now - state.lastSwingCancelAt) >= 0.16 then
        local target = state.swingTarget
        local remainToImpact = math.max(0.05, (ap - elapsed) + M.UnitDist(bot, target) / C.PROJECTILE_SPEED)
        local predHp = LM.PredictCreepHP(target, remainToImpact, allCreeps, towers)
        local myDmg  = M.EstimateAutoDamage(bot, target)
        -- If creep dropped into kill range during windup -> LET THE SWING LAND!
        -- Only cancel if creep STILL has > 1.25x our damage HP!
        if predHp > myDmg * 1.25 and predHp <= myDmg * 2.20 then
            if bot.Action_ClearActions then
                bot:Action_ClearActions(true)
            end
            state.lastSwingCancelAt = now
            state.swingTarget = nil
            state.swingIsPrep = false
            return true, "s_key_attack_cancel_hold"
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Creep-Aggro Pull (Only when NO creep is < 220 HP and wave is on enemy hill!)
--------------------------------------------------------------------------------
function LM.TryCreepAggroPull(bot, enemy, enemyCreeps, allyCreeps)
    if not M.IsValidEnemy(enemy) or not enemyCreeps or #enemyCreeps == 0 then return false, nil end
    local now = M.Now()
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()

    if now < state.aggroPullUntil then
        local backLoc = M.PointTowards(bLoc, C.HIGH_GROUND_ANCHOR[team], 300)
        bot:Action_MoveToLocation(backLoc)
        return true, "creep_aggro_pull_back"
    end

    if (now - state.lastAggroPullAt) < C.AGGRO_COOLDOWN then return false, nil end

    -- Only pull when wave is actually deep toward enemy side (far from our high ground!)
    if M.Dist2D(bLoc, C.HIGH_GROUND_ANCHOR[team]) < 650 then return false, nil end

    -- Never pull aggro if ANY enemy or allied creep is low (< 220 HP) -> CS/Deny FIRST!
    for i = 1, #enemyCreeps do
        if M.IsValid(enemyCreeps[i]) and (enemyCreeps[i]:GetHealth() or 9999) <= 220 then
            return false, nil
        end
    end
    for i = 1, #allyCreeps do
        if M.IsValid(allyCreeps[i]) and (allyCreeps[i]:GetHealth() or 9999) <= 200 then
            return false, nil
        end
    end

    local closeMelee = 0
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if M.IsValid(c) and (not isRangedCreep(c)) and M.Dist2D(bLoc, c:GetLocation()) <= C.AGGRO_RADIUS - 30 then
            closeMelee = closeMelee + 1
        end
    end
    if closeMelee == 0 then return false, nil end

    state.lastAggroPullAt = now
    state.aggroPullUntil  = now + 0.45
    bot:Action_AttackUnit(enemy, true)
    return true, "creep_aggro_pull_trigger"
end

--------------------------------------------------------------------------------
-- 4. URGENT LAST-HIT, DENY & CLOSE-RANGE CS CONTEST (Runs BEFORE Pump-Fakes!)
--    Guarantees SF ALWAYS contests every last-hit & deny with fast close-range
--    projectiles (~270u = 0.22s flight time!) and NEVER cancels a real CS swing!
--------------------------------------------------------------------------------
function LM.ExecuteUrgentCSAndDeny(bot, enemy)
    if not M.IsValid(bot) then return false, nil end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local bLoc = bot:GetLocation()
    local now  = M.Now()
    local souls = M.GetSouls(bot)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or C.ATTACK_RANGE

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

    -- A. Shed Enemy Tower Aggro Immediately!
    local shed, shedTag = LM.TryShedTowerAggro(bot, allyCreeps, enemyT1)
    if shed then return true, shedTag end

    -- B. Safe S-Key Cancel (ONLY for `prep` swings!)
    local canceled, cancelTag = LM.TryAttackAnimationCancel(bot, allCreeps, towers)
    if canceled then return true, cancelTag end

    -- C. Break Enemy SF's Healing Salve with instant auto-attack!
    if M.IsValidEnemy(enemy) and enemy.HasModifier and enemy:HasModifier("modifier_flask_healing") then
        local dE = M.UnitDist(bot, enemy)
        if dE <= atkRange + 150 and (not isInsideEnemyTower(enemy:GetLocation(), enemyT1) or countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2) then
            bot:Action_AttackUnit(enemy, true)
            return true, "break_enemy_salve_auto"
        end
    end

    -- D. Score ALL Contested Last-Hits & Denies!
    local bestCreep, bestScore, bestKind, bestIsPrep = nil, -9999, nil, false
    local closeContestCreep, closeContestHp = nil, 9999

    -- D1. Enemy Creeps (Last-Hits!)
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if M.IsValid(c) and (not c.IsInvulnerable or not c:IsInvulnerable()) then
            local cLoc = c:GetLocation()
            local dist = M.Dist2D(bLoc, cLoc)
            local safePos = (not isInsideEnemyTower(cLoc, enemyT1))
                or (countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2)
            if safePos and dist <= atkRange + 360 then
                local dmg    = M.EstimateAutoDamage(bot, c)
                local tHit   = M.TimeToHit(bot, c) + math.max(0, dist - atkRange) / 315.0
                local predHp, incDps = LM.PredictCreepHP(c, tHit, allCreeps, towers)
                local curHp  = c:GetHealth() or 9999
                local ranged = isRangedCreep(c)

                -- Track upcoming contested creep (< 230 HP) so we step closer (~270u) for faster projectile!
                if curHp <= 230 and curHp < closeContestHp then
                    closeContestHp = curHp
                    closeContestCreep = c
                end

                -- Generous real-kill trigger (predHp <= dmg * 1.06 OR curHp <= dmg * 1.02) -> NEVER miss CS!
                if predHp <= dmg * 1.06 or curHp <= dmg * 1.02 then
                    local sc = 240 + (ranged and 95 or 0) + (souls < 16 and 45 or 0) - (predHp / math.max(1, dmg)) * 25 - dist * 0.03
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "lasthit"; bestIsPrep = false
                    end
                elseif predHp <= dmg * 1.48 and dist <= atkRange + 40 and incDps > 14 then
                    local sc = 115 + (ranged and 55 or 0) - dist * 0.02
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "lasthit_prep"; bestIsPrep = true
                    end
                end
            end
        end
    end

    -- D2. Allied Creeps (Denies! Ranged Deny + Low-HP Melee Deny!)
    for i = 1, #allyCreeps do
        local c = allyCreeps[i]
        if M.IsValid(c) and M.HealthPct(c) < 0.50 then
            local cLoc = c:GetLocation()
            local dist = M.Dist2D(bLoc, cLoc)
            if dist <= atkRange + 320 then
                local dmg    = M.EstimateAutoDamage(bot, c)
                local tHit   = M.TimeToHit(bot, c) + math.max(0, dist - atkRange) / 315.0
                local predHp, incDps = LM.PredictCreepHP(c, tHit, allCreeps, towers)
                local curHp  = c:GetHealth() or 9999
                local ranged = isRangedCreep(c)

                if curHp <= 210 and curHp < closeContestHp then
                    closeContestHp = curHp
                    closeContestCreep = c
                end

                if predHp <= dmg * 1.06 or curHp <= dmg * 1.02 then
                    -- Ranged creep deny outranks melee last-hit (denies 50% XP + gives +2 Souls!)
                    local sc = 215 + (ranged and 125 or 0) + (souls < 16 and 40 or 0) - dist * 0.03
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "deny"; bestIsPrep = false
                    end
                elseif predHp <= dmg * 1.45 and dist <= atkRange + 40 and incDps > 14 and ranged then
                    local sc = 110 - dist * 0.02
                    if sc > bestScore then
                        bestScore = sc; bestCreep = c; bestKind = "deny_prep"; bestIsPrep = true
                    end
                end
            end
        end
    end

    if bestCreep then
        local dist = M.UnitDist(bot, bestCreep)
        if dist > atkRange + 15 then
            local stepLoc = M.PointTowards(bestCreep:GetLocation(), C.HIGH_GROUND_ANCHOR[team], math.min(atkRange - 45, 340))
            bot:Action_MoveToLocation(stepLoc)
            return true, bestKind .. "_position"
        end
        -- If we are ALREADY mid-swing on this exact real CS/Deny target, DO NOT reset the swing!
        local curTgt = bot.GetAttackTarget and bot:GetAttackTarget() or nil
        if (not bestIsPrep) and curTgt == bestCreep and state.swingTarget == bestCreep
            and (now - state.swingStartAt) < M.GetEffectiveAttackPoint(bot) then
            return true, bestKind .. "_commit"
        end
        state.swingTarget  = bestCreep
        state.swingStartAt = now
        state.swingIsPrep  = bestIsPrep
        bot:Action_AttackUnit(bestCreep, true)
        return true, bestKind
    end

    -- E. CLOSE-RANGE CS CONTEST PRE-POSITIONING:
    -- When a creep is about to enter kill range (<230 HP) and we're standing >340u away,
    -- step closer (~275u) so our attack projectile arrives 0.15s faster than the enemy SF's!
    if closeContestCreep and M.HealthPct(bot) >= 0.35 then
        local cLoc = closeContestCreep:GetLocation()
        local dC = M.Dist2D(bLoc, cLoc)
        if dC > 340 and (not isInsideEnemyTower(cLoc, enemyT1) or countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2) then
            local closeSpot = M.PointTowards(cLoc, C.MID_T1[team], 275)
            if not isInsideEnemyTower(closeSpot, enemyT1) then
                bot:Action_MoveToLocation(closeSpot)
                return true, "step_close_for_fast_cs_projectile"
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 5. Full Laning Micro: Urgent CS/Deny -> Aggro Pull -> T1 Siege -> Harass -> Forward Stance
--------------------------------------------------------------------------------
function LM.Execute(bot, enemy)
    if not M.IsValid(bot) then return false, nil end

    -- Always run Urgent CS/Deny & Tower Aggro Shed first (safe if called standalone in tests!)
    local didCS, csTag = LM.ExecuteUrgentCSAndDeny(bot, enemy)
    if didCS then return true, csTag end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local bLoc = bot:GetLocation()
    local now  = M.Now()
    local souls = M.GetSouls(bot)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or C.ATTACK_RANGE

    local enemyCreeps = bot:GetNearbyLaneCreeps(1300, true) or {}
    local allyCreeps  = bot:GetNearbyLaneCreeps(1300, false) or {}
    local enemyT1 = M.GetMidT1(enemyTeam)

    -- PRIORITY 5: Creep-Aggro Pull (only when no low-HP creeps are being contested!)
    local pulled, pullTag = LM.TryCreepAggroPull(bot, enemy, enemyCreeps, allyCreeps)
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
            and (not M.IsValidEnemy(enemy) or M.UnitDist(bot, enemy) > 650 or enemyHpPct < 0.40 or hasLaneAdvantage)
        if safeToSiege and distT1 <= atkRange + 360 and myHpPct >= 0.38 then
            bot:Action_AttackUnit(enemyT1, true)
            return true, "siege_enemy_t1_win_condition"
        end
    end

    -- PRIORITY 6b: Push empty wave cleanly when enemy SF is dead or out of lane (>1000u)!
    if #enemyCreeps >= 1 and (not M.IsValidEnemy(enemy) or M.UnitDist(bot, enemy) > 1000) then
        local pushTarget, bestHp = nil, 99999
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if M.IsValid(c) and M.UnitDist(bot, c) <= atkRange + 150
                and (not isInsideEnemyTower(c:GetLocation(), enemyT1) or countAllyCreepsUnderTower(allyCreeps, enemyT1) >= 2) then
                local hp = c:GetHealth() or 9999
                if hp < bestHp then bestHp = hp; pushTarget = c end
            end
        end
        if pushTarget then
            bot:Action_AttackUnit(pushTarget, true)
            return true, "push_empty_lane_wave"
        end
    end

    -- PRIORITY 7: Relentless Lane Pressure, CS-Window Punishment & Aggressive Orb-Walking!
    if M.IsValidEnemy(enemy) and myHpPct >= 0.28 then
        local dE = M.UnitDist(bot, enemy)
        local eLoc = enemy:GetLocation()
        local enemyUnderTower = isInsideEnemyTower(eLoc, enemyT1) and countAllyCreepsUnderTower(allyCreeps, enemyT1) < 2
        local closeEnemyCreeps = 0
        for i = 1, #enemyCreeps do
            if M.IsValid(enemyCreeps[i]) and M.Dist2D(bLoc, enemyCreeps[i]:GetLocation()) <= C.AGGRO_RADIUS then
                closeEnemyCreeps = closeEnemyCreeps + 1
            end
        end

        local eAtkTgt = enemy.GetAttackTarget and enemy:GetAttackTarget() or nil
        local enemySwingingAtCreep = (eAtkTgt ~= nil and eAtkTgt ~= bot)
        local safeAggro = (closeEnemyCreeps <= 1)
            or ((now - state.lastAggroPullAt) < C.AGGRO_COOLDOWN)
            or (souls >= 10)
            or (enemySwingingAtCreep and closeEnemyCreeps <= 2)
            or (hasLaneAdvantage and closeEnemyCreeps <= 2)

        if (not enemyUnderTower) and safeAggro then
            if dE <= atkRange + 90 then
                local lastAtk = (bot.GetLastAttackTime and bot:GetLastAttackTime()) or 0
                local ap  = M.GetEffectiveAttackPoint(bot)
                local spa = (bot.GetSecondsPerAttack and bot:GetSecondsPerAttack()) or 0.95
                local since = now - lastAtk
                if lastAtk > 0 and since > ap + 0.03 and since < spa * 0.80 then
                    local rStacks = M.GetRazeStacks(enemy)
                    if (rStacks >= 1 or hasLaneAdvantage) and myHpPct >= 0.42 and dE > 340 then
                        bot:Action_MoveToLocation(M.PointTowards(bLoc, eLoc, 155))
                        return true, "orbwalk_press_advantage"
                    elseif dE < 390 and not hasLaneAdvantage then
                        bot:Action_MoveToLocation(M.PointTowards(bLoc, C.HIGH_GROUND_ANCHOR[team], 150))
                        return true, "orbwalk_kite_highground"
                    end
                end
                bot:Action_AttackUnit(enemy, false)
                return true, enemySwingingAtCreep and "harass_punish_enemy_cs" or "harass_enemy_sf"
            elseif hasLaneAdvantage and dE <= atkRange + 240 and myHpPct >= 0.48 then
                bot:Action_MoveToLocation(M.PointTowards(bLoc, eLoc, 180))
                return true, "zone_pressure_step_forward"
            end
        end
    end

    -- PRIORITY 8: Tight Optimal Mid-Lane Stance (310u default / 260u when ahead -> fast projectile CS dominance!)
    local anchorLoc = C.HIGH_GROUND_ANCHOR[team]
    local tetherDist = hasLaneAdvantage and 260 or 320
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
            if isInsideEnemyTower(tether, enemyT1) and countAllyCreepsUnderTower(allyCreeps, enemyT1) < 2 then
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
            anchorLoc = M.PointTowards(leadA:GetLocation(), C.MID_T1[team], hasLaneAdvantage and 220 or 280)
        end
    end

    if M.IsValidEnemy(enemy) and M.GetRazeStacks(bot) >= 2 and myHpPct < 0.65 then
        local safeBack = M.PointTowards(enemy:GetLocation(), C.MID_T1[team], 980)
        bot:Action_MoveToLocation(safeBack)
        return true, "respect_enemy_raze_stacks"
    end

    if M.Dist2D(bLoc, anchorLoc) > 55 then
        bot:Action_MoveToLocation(anchorLoc)
        return true, hasLaneAdvantage and "mid_lane_forward_pressure" or "mid_lane_tether"
    end

    return false, nil
end

return LM
