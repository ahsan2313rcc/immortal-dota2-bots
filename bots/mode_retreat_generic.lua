--------------------------------------------------------------------------------
-- ImmortalAI: Tactical Retreat, Juking & Fountain Recovery (`mode_retreat_generic.lua`)
-- Retreats decisively when outnumbered or low HP, dodges linear projectiles and
-- AoE danger zones, channels safe TP scrolls home, and heals cleanly in fountain.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local U = require(GetScriptDirectory() .. "/core/utils")
local M = require(GetScriptDirectory() .. "/core/map_data")

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end

    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)
    local fountainDist = bot:DistanceFromFountain()

    -- Stay inside fountain briefly until topped off
    if fountainDist < 900 and (hpPct < 0.88 or (mpPct < 0.75 and bot:GetMaxMana() > 100)) then
        return C.DESIRE_HIGH + 0.08
    end

    local fight = U.EvaluateLocalFight(bot, 1300)
    local recentlyDamaged = bot:WasRecentlyDamagedByAnyHero(2.5)
    local towerThreat = bot:TimeSinceDamagedByTower() < 1.5

    local desire = C.DESIRE_NONE

    -- 1. Critical HP retreat
    if hpPct < 0.24 then
        desire = C.DESIRE_VERYHIGH + 0.04
    elseif hpPct < 0.36 and (fight.enemyCount >= 1 or recentlyDamaged) then
        desire = C.DESIRE_HIGH + 0.12
    elseif hpPct < 0.48 and fight.enemyCount >= 2 and fight.ratio < 0.90 then
        desire = C.DESIRE_HIGH + 0.06
    end

    -- 2. Severely outnumbered in enemy presence (even at high HP!)
    if fight.enemyCount >= 2 and fight.ratio < C.RETREAT_POWER_RATIO then
        desire = math.max(desire, C.DESIRE_HIGH + 0.08)
    elseif fight.enemyCount >= 1 and fight.ratio < 0.55 then
        desire = math.max(desire, C.DESIRE_HIGH + 0.10)
    end

    -- 3. Taking solo enemy tower damage without creeps
    if towerThreat then
        local allyCreeps = bot:GetNearbyLaneCreeps(900, false) or {}
        if #allyCreeps == 0 then
            desire = math.max(desire, C.DESIRE_VERYHIGH)
        end
    end

    -- 4. Low HP/Mana recovery trip (out of regen, not laning with salve/tango)
    if hpPct < 0.30 and fight.enemyCount == 0
        and not bot:HasModifier("modifier_tango_heal")
        and not bot:HasModifier("modifier_flask_healing")
        and not bot:HasModifier("modifier_bottle_regeneration") then
        desire = math.max(desire, C.DESIRE_MODERATE + 0.18)
    end

    return U.Clamp(desire, C.DESIRE_NONE, C.DESIRE_ABSOLUTE)
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local fountain = M.GetTeamFountain(team)

    -- 1. Dodge incoming linear skillshots first
    local linThreat = U.FindLinearProjectileThreat(bot)
    if linThreat and linThreat.dodgeLoc then
        bot:Action_MoveToLocation(linThreat.dodgeLoc)
        return
    end

    -- 2. Step out of AoE danger zones
    local inDanger, zone = U.IsLocationInDangerZone(bLoc)
    if inDanger and zone then
        local safeDir = U.PointAwayFrom(bLoc, zone.location, zone.radius + 260)
        bot:Action_MoveToLocation(safeDir)
        return
    end

    -- 3. Safe TP home when far from base, low HP, and no stunning enemy in range
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    if bot:DistanceFromFountain() > 4800 and U.GetHealthPct(bot) < 0.32 then
        local canBeInterrupted = false
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and GetUnitToUnitDistance(bot, enemies[i]) < 950 then
                canBeInterrupted = true
                break
            end
        end
        if not canBeInterrupted then
            local tp = U.GetTPScroll(bot)
            if tp then
                bot:Action_UseAbilityOnLocation(tp, fountain)
                return
            end
        end
    end

    -- 4. Blend vector toward allied tower/fountain with repulsion away from visible threats
    local targetSafe = fountain
    local closestTower, towerDist = M.GetClosestAlliedStructure(team, bLoc)
    if U.IsValidUnit(closestTower) and towerDist < bot:DistanceFromFountain() and U.GetHealthPct(bot) > 0.35 then
        targetSafe = closestTower:GetLocation()
    end

    local moveDir = U.Direction2D(bLoc, targetSafe)
    local rx, ry = moveDir.x * 1.4, moveDir.y * 1.4

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) then
            local away = U.Direction2D(e:GetLocation(), bLoc)
            local d = math.max(150, U.Dist2D(bLoc, e:GetLocation()))
            local weight = 600.0 / d
            rx = rx + away.x * weight
            ry = ry + away.y * weight
        end
    end

    local len = math.sqrt(rx * rx + ry * ry)
    if len < 0.01 then
        bot:Action_MoveToLocation(fountain)
    else
        local dest = Vector(bLoc.x + (rx / len) * 600, bLoc.y + (ry / len) * 600, bLoc.z or 0)
        bot:Action_MoveToLocation(dest)
    end
end
