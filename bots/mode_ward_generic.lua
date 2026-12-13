--------------------------------------------------------------------------------
-- ImmortalAI: High-Ground Vision & Dewarding Mode (`mode_ward_generic.lua`)
-- Places Observer Wards on optimal game-state cliffs (early river/mid, Roshan,
-- offensive jungle when ahead, defensive jungle when behind) and uses Sentries
-- to deward enemy vision.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local activeWardSpot = {}
local lastScan = {}

local function getWardItem(bot)
    local obs = U.FindActiveItem(bot, "item_ward_observer")
    if obs then return obs, "obs" end
    local disp = U.FindActiveItem(bot, "item_ward_dispenser")
    if disp then return disp, "disp" end
    local sen = U.FindActiveItem(bot, "item_ward_sentry")
    if sen then return sen, "sen" end
    return nil, nil
end

local function isSpotAlreadyWarded(spotLoc)
    local allyWards = (GetUnitList and UNIT_LIST_ALLIED_WARDS) and GetUnitList(UNIT_LIST_ALLIED_WARDS) or {}
    for i = 1, #allyWards do
        local w = allyWards[i]
        if U.IsValidUnit(w) and U.Dist2D(w:GetLocation(), spotLoc) < 1300 then
            return true
        end
    end
    return false
end

local function findVisibleEnemyWard(bot)
    local enemyWards = (GetUnitList and UNIT_LIST_ENEMY_WARDS) and GetUnitList(UNIT_LIST_ENEMY_WARDS) or {}
    local bLoc = bot:GetLocation()
    for i = 1, #enemyWards do
        local w = enemyWards[i]
        if U.IsValidEnemy(w) and U.Dist2D(bLoc, w:GetLocation()) < 1400 then
            return w
        end
    end
    return nil
end

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.45 then return C.DESIRE_NONE end

    -- Always deward an immediately visible enemy ward!
    local enemyWard = findVisibleEnemyWard(bot)
    if enemyWard then
        activeWardSpot[bot:GetPlayerID()] = { kind = "deward", unit = enemyWard }
        return C.DESIRE_MODERATE + 0.14
    end

    local wardItem, wardType = getWardItem(bot)
    if not wardItem then
        activeWardSpot[bot:GetPlayerID()] = nil
        return C.DESIRE_NONE
    end

    local pid = bot:GetPlayerID()
    local now = GameTime()
    if lastScan[pid] and (now - lastScan[pid]) < C.WARD_SCAN_INTERVAL and activeWardSpot[pid] then
        return C.DESIRE_MODERATE + 0.06
    end
    lastScan[pid] = now

    local team = bot:GetTeam()
    local st = TB.GetState(team)
    local bLoc = bot:GetLocation()
    local spots = M.GetBestWardSpots(team, st.isAhead)

    for i = 1, #spots do
        local s = spots[i]
        local dist = U.Dist2D(bLoc, s.loc)
        if dist < 3400 and not isSpotAlreadyWarded(s.loc) and TB.GetLocationDanger(team, s.loc) < 1.8 then
            activeWardSpot[pid] = { kind = "place", loc = s.loc, item = wardItem, wardType = wardType }
            return U.Clamp(0.62 - (dist / 9000.0), C.DESIRE_LOW, C.DESIRE_HIGH - 0.05)
        end
    end

    activeWardSpot[pid] = nil
    return C.DESIRE_NONE
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local task = activeWardSpot[bot:GetPlayerID()]
    if not task then return end

    if task.kind == "deward" then
        if U.IsValidEnemy(task.unit) then
            bot:Action_AttackUnit(task.unit, false)
        end
        return
    end

    local wardItem = getWardItem(bot)
    if not wardItem then return end

    local dist = U.Dist2D(bot:GetLocation(), task.loc)
    if dist <= 480 then
        bot:Action_UseAbilityOnLocation(wardItem, task.loc)
        activeWardSpot[bot:GetPlayerID()] = nil
    else
        bot:Action_MoveToLocation(task.loc)
    end
end
