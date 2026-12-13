--------------------------------------------------------------------------------
-- ImmortalAI: Minion, Illusion & Summon Micro Controller (`bot_generic.lua`)
-- NOTE: We intentionally define ONLY `MinionThink(hMinionUnit)` here (and NOT
-- `Think()`) so Dota 2's native mode arbitration runs all `mode_*_generic.lua`
-- files while every illusion, summon, Treant, Forge Spirit, Eidolon, Spirit
-- Bear, and Healing Ward gets crisp Immortal-level micro!
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/core/utils")
local M = require(GetScriptDirectory() .. "/core/map_data")

local function isHealingWard(unit)
    local name = unit:GetUnitName() or ""
    return string.find(name, "healing_ward") ~= nil
end

local function isImmobileWard(unit)
    local name = unit:GetUnitName() or ""
    return string.find(name, "observer_ward") ~= nil
        or string.find(name, "sentry_ward") ~= nil
        or string.find(name, "tombstone") ~= nil
        or string.find(name, "nether_ward") ~= nil
        or string.find(name, "phoenix_sun") ~= nil
end

function MinionThink(hMinionUnit)
    if not U.IsValidUnit(hMinionUnit) then return end
    if isImmobileWard(hMinionUnit) then return end

    local bot = GetBot()
    if not bot then return end

    -- 1. Juggernaut Healing Ward: follow injured allies safely behind the fight!
    if isHealingWard(hMinionUnit) then
        local allies = hMinionUnit:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}
        local bestAlly, lowestHP = bot, U.GetHealthPct(bot)
        for i = 1, #allies do
            if U.IsRealHero(allies[i]) and U.GetHealthPct(allies[i]) < lowestHP then
                lowestHP = U.GetHealthPct(allies[i])
                bestAlly = allies[i]
            end
        end
        if U.IsValidUnit(bestAlly) then
            local safeFollow = U.PointTowards(bestAlly:GetLocation(), M.GetTeamFountain(bot:GetTeam()), 160)
            hMinionUnit:Action_MoveToLocation(safeFollow)
        end
        return
    end

    -- 2. Combat & Farming Micro for Illusions / Summons / Spirit Bear / Serpent Wards
    local ownerTarget = bot:GetTarget() or bot:GetAttackTarget()
    if U.IsValidEnemy(ownerTarget) and GetUnitToUnitDistance(hMinionUnit, ownerTarget) < 1600 then
        hMinionUnit:Action_AttackUnit(ownerTarget, false)
        return
    end

    local enemies = hMinionUnit:GetNearbyHeroes(1100, true, BOT_MODE_NONE) or {}
    for i = 1, #enemies do
        if U.IsValidEnemy(enemies[i]) and U.IsRealHero(enemies[i]) and not U.IsInvulnerableOrProtected(enemies[i]) then
            hMinionUnit:Action_AttackUnit(enemies[i], false)
            return
        end
    end

    if GetUnitList and UNIT_LIST_ENEMY_BUILDINGS then
        local mLoc = hMinionUnit:GetLocation()
        local buildings = GetUnitList(UNIT_LIST_ENEMY_BUILDINGS) or {}
        for i = 1, #buildings do
            local b = buildings[i]
            if U.IsValidUnit(b) and b:IsTower() and U.Dist2D(mLoc, b:GetLocation()) < 900 then
                hMinionUnit:Action_AttackUnit(b, false)
                return
            end
        end
    end

    local creeps = hMinionUnit:GetNearbyCreeps(1100, true) or {}
    if #creeps > 0 and U.IsValidEnemy(creeps[1]) then
        hMinionUnit:Action_AttackUnit(creeps[1], false)
        return
    end

    -- Escort hero or push down assigned lane
    if U.IsValidUnit(bot) and GetUnitToUnitDistance(hMinionUnit, bot) > 450 then
        hMinionUnit:Action_AttackMove(bot:GetLocation())
    else
        local lane = bot:GetAssignedLane()
        if not lane or lane == LANE_NONE or lane == 0 then
            lane = LANE_MID
        end
        local front = M.GetSafeLaneFront(bot:GetTeam(), lane, 0)
        if front then
            hMinionUnit:Action_AttackMove(front)
        end
    end
end
