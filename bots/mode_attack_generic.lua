--------------------------------------------------------------------------------
-- ImmortalAI: Coordinated Combat & Orb-Walking Attack Mode (`mode_attack_generic.lua`)
-- Uses TeamBrain focus-fire target calling, evaluates local fight power ratios
-- before committing, orb-walks between attack cooldowns, and avoids tower dives.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local currentTarget = {}

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.22 then return C.DESIRE_NONE end

    local target, score = TB.SelectBestTarget(bot, 1450)
    if not U.IsValidEnemy(target) then
        currentTarget[bot:GetPlayerID()] = nil
        return C.DESIRE_NONE
    end

    local fight = U.EvaluateLocalFight(bot, 1350)
    local tHpPct = U.GetHealthPct(target)
    local dist = GetUnitToUnitDistance(bot, target)
    local underEnemyTower = U.IsUnderEnemyTower(bot, target:GetLocation())

    -- Never suicide dive into enemy tower early game unless guaranteed kill & safe!
    if underEnemyTower and DotaTime() < 780 then
        local allyCreeps = bot:GetNearbyLaneCreeps(900, false) or {}
        if #allyCreeps < 2 and (tHpPct > 0.20 or U.GetHealthPct(bot) < 0.65) then
            return C.DESIRE_NONE
        end
    end

    -- Don't commit if severely outmatched unless target is an instant kill
    if fight.ratio < 0.78 and target:GetHealth() > 260 then
        return C.DESIRE_NONE
    end

    currentTarget[bot:GetPlayerID()] = target
    bot:SetTarget(target)

    local desire = C.DESIRE_MODERATE
    if fight.ratio >= C.FIGHT_COMMIT_RATIO then
        desire = desire + 0.24
    elseif fight.ratio >= 0.92 then
        desire = desire + 0.14
    end

    if tHpPct < 0.35 or U.IsDisabled(target) or U.IsChannelingPrioritySpell(target) then
        desire = desire + 0.16
    end

    -- Slight distance decay so bots don't chase across the whole map during laning
    if DotaTime() < 600 and dist > 950 then
        desire = desire - 0.25
    end

    return U.Clamp(desire, C.DESIRE_NONE, C.DESIRE_VERYHIGH)
end

function OnEnd()
    local bot = GetBot()
    if bot then
        currentTarget[bot:GetPlayerID()] = nil
    end
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local pid = bot:GetPlayerID()
    local target = currentTarget[pid]
    if not U.IsValidEnemy(target) or U.IsInvulnerableOrProtected(target) then
        target = TB.SelectBestTarget(bot, 1450)
        currentTarget[pid] = target
    end
    if not U.IsValidEnemy(target) then return end

    bot:SetTarget(target)

    -- Sidestep lethal linear projectiles even while fighting!
    local linThreat = U.FindLinearProjectileThreat(bot)
    if linThreat and linThreat.dodgeLoc then
        bot:Action_MoveToLocation(linThreat.dodgeLoc)
        return
    end

    -- Drop tower aggro onto allied creep if tanking tower during dive
    local enemyTowers = bot:GetNearbyTowers(1000, true) or {}
    if #enemyTowers > 0 and bot:TimeSinceDamagedByTower() < 1.5 and U.GetHealthPct(bot) < 0.70 then
        local allyCreeps = bot:GetNearbyLaneCreeps(900, false) or {}
        for i = 1, #allyCreeps do
            if U.IsValidUnit(allyCreeps[i])
                and U.Dist2D(allyCreeps[i]:GetLocation(), enemyTowers[1]:GetLocation()) < C.TOWER_ATTACK_RANGE then
                bot:Action_AttackUnit(allyCreeps[i], true)
                return
            end
        end
    end

    local dist = GetUnitToUnitDistance(bot, target)
    local atkRange = bot:GetAttackRange() or 150
    local now = GameTime()
    local lastAtk = bot:GetLastAttackTime() or 0
    local spa = bot:GetSecondsPerAttack() or 1.0
    local atkPoint = bot:GetAttackPoint() or 0.35

    -- Immortal Orb-Walking / Stutter-Stepping:
    -- During attack cooldown (after projectile/swing has launched), step forward
    -- toward the target's extrapolated path (or kite back if ranged vs melee)!
    local timeSinceAtk = now - lastAtk
    if timeSinceAtk > (atkPoint + 0.05) and timeSinceAtk < (spa - 0.12) and not bot:IsDisarmed() then
        local leadLoc = target:GetExtrapolatedLocation(0.35)
        if U.IsRanged(bot) and not U.IsRanged(target) and dist < (atkRange * 0.58) then
            -- Kite melee enemy backward toward our team!
            local kiteLoc = U.PointAwayFrom(bot:GetLocation(), target:GetLocation(), 240)
            bot:Action_MoveToLocation(kiteLoc)
            return
        elseif dist > (atkRange * 0.75) then
            -- Chase forward between swings
            bot:Action_MoveToLocation(leadLoc)
            return
        end
    end

    if target:IsAttackImmune() or bot:IsDisarmed() then
        -- Hover near target until ethereal/disarm expires
        local hover = U.PointTowards(target:GetLocation(), M.GetTeamFountain(bot:GetTeam()), math.min(atkRange, 350))
        bot:Action_MoveToLocation(hover)
        return
    end

    bot:Action_AttackUnit(target, false)
end
