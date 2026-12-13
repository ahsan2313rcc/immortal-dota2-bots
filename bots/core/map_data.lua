--------------------------------------------------------------------------------
-- ImmortalAI: Patch 7.41 Map Geometry, Objectives, Ward Cliffs & Jungle Camps
-- Derives towers/runes/camps dynamically where API supports it and stores exact
-- Patch 7.38-7.41 coordinates for river Roshan, Tormentor, Wisdom Shrines,
-- Lotus Pools, Twin Gates, and high-ground Ward Cliffs.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local U = require(GetScriptDirectory() .. "/core/utils")

local M = {}

local function V(x, y, z)
    if Vector then
        return Vector(x, y, z)
    end
    return { x = x, y = y, z = z }
end

--------------------------------------------------------------------------------
-- Base & Fountain Coordinates
--------------------------------------------------------------------------------
M.RADIANT_FOUNTAIN = V(-7160, -6680, 384)
M.DIRE_FOUNTAIN    = V( 7030,  6450, 384)

function M.GetTeamFountain(team)
    if team == TEAM_RADIANT then
        return M.RADIANT_FOUNTAIN
    end
    return M.DIRE_FOUNTAIN
end

function M.GetEnemyFountain(team)
    if team == TEAM_RADIANT then
        return M.DIRE_FOUNTAIN
    end
    return M.RADIANT_FOUNTAIN
end

--------------------------------------------------------------------------------
-- Day / Night Cycle Helper
-- Dota 2 GetTimeOfDay(): 0.0 = midnight, 0.25 = dawn, 0.5 = noon, 0.75 = dusk
-- Daytime is [0.25, 0.75), Nighttime is < 0.25 or >= 0.75
--------------------------------------------------------------------------------
function M.IsDaytime()
    if GetTimeOfDay then
        local tod = GetTimeOfDay()
        return tod >= 0.25 and tod < 0.75
    end
    local t = DotaTime()
    if t < 0 then return true end
    return (math.floor(t / C.DAY_NIGHT_CYCLE) % 2) == 0
end

--------------------------------------------------------------------------------
-- Patch 7.41 Objective Coordinates
--------------------------------------------------------------------------------
-- Roshan River Pits (7.38+ Wandering Waters / 7.41):
-- Starts in Bottom Pit; Daytime = Bottom River Pit, Nighttime = Top River Pit
M.ROSHAN_PIT_BOT = V( 2650, -2100, 0)
M.ROSHAN_PIT_TOP = V(-2850,  2280, 0)

function M.GetRoshanLocation()
    if DotaTime() < 900 then
        return M.ROSHAN_PIT_BOT
    end
    if M.IsDaytime() then
        return M.ROSHAN_PIT_BOT
    end
    return M.ROSHAN_PIT_TOP
end

function M.GetRoshanWaitLocation(team)
    local pit = M.GetRoshanLocation()
    local fountain = M.GetTeamFountain(team)
    return U.PointTowards(pit, fountain, 650)
end

-- Tormentor Chasms (Patch 7.41: switched preference!
-- Daytime = South-East (Radiant side / Bottom Chasm),
-- Nighttime = North-West (Dire side / Top Chasm))
M.TORMENTOR_BOT = V( 7100, -7050, 128)
M.TORMENTOR_TOP = V(-7250,  6900, 128)

function M.GetTormentorLocation()
    if M.IsDaytime() then
        return M.TORMENTOR_BOT
    end
    return M.TORMENTOR_TOP
end

-- Shrines of Wisdom (7.38-7.41: offlane side jungles, activate every 7 min,
-- stand within 300 units for 3s uncontested)
M.WISDOM_SHRINE_RADIANT = V(-6200,  1100, 128)
M.WISDOM_SHRINE_DIRE    = V( 6150, -1150, 128)

function M.GetTeamWisdomShrine(team)
    if team == TEAM_RADIANT then
        return M.WISDOM_SHRINE_RADIANT
    end
    return M.WISDOM_SHRINE_DIRE
end

function M.GetEnemyWisdomShrine(team)
    if team == TEAM_RADIANT then
        return M.WISDOM_SHRINE_DIRE
    end
    return M.WISDOM_SHRINE_RADIANT
end

-- Lotus Pools (7.38-7.41: near sidelanes, every 3 min, stand uncontested)
M.LOTUS_POOL_TOP = V(-7450,  4650, 128)
M.LOTUS_POOL_BOT = V( 7450, -4650, 128)

function M.GetLaneLotusPool(lane)
    if lane == LANE_TOP then return M.LOTUS_POOL_TOP end
    if lane == LANE_BOT then return M.LOTUS_POOL_BOT end
    return nil
end

-- Twin Gates (top-left & bottom-right outer corners)
M.TWIN_GATE_TOP = V(-7850,  7450, 128)
M.TWIN_GATE_BOT = V( 7850, -7450, 128)

--------------------------------------------------------------------------------
-- Runes (Dynamic via API with 7.41 fallback coordinates)
--------------------------------------------------------------------------------
M.POWER_RUNE_TOP = V(-1640,  1112, 0)
M.POWER_RUNE_BOT = V( 1180, -1220, 0)

function M.GetAllRuneSpots()
    local spots = {
        { id = RUNE_POWERUP_1, isPower = true  },
        { id = RUNE_POWERUP_2, isPower = true  },
        { id = RUNE_BOUNTY_1,  isPower = false },
        { id = RUNE_BOUNTY_2,  isPower = false },
    }
    -- Some engine versions still define RUNE_BOUNTY_3/4
    if RUNE_BOUNTY_3 then table.insert(spots, { id = RUNE_BOUNTY_3, isPower = false }) end
    if RUNE_BOUNTY_4 then table.insert(spots, { id = RUNE_BOUNTY_4, isPower = false }) end

    local result = {}
    for i = 1, #spots do
        local sp = spots[i]
        if sp.id ~= nil and GetRuneSpawnLocation then
            local loc = GetRuneSpawnLocation(sp.id)
            if loc and (loc.x ~= 0 or loc.y ~= 0) then
                table.insert(result, {
                    id = sp.id,
                    isPower = sp.isPower,
                    location = loc,
                })
            end
        end
    end
    return result
end

--------------------------------------------------------------------------------
-- High-Value Immortal Ward Cliffs & Vision Spots
--------------------------------------------------------------------------------
M.WARD_SPOTS = {
    -- River / Mid vision (Early & Mid Game)
    { loc = V(-1560,  1560, 256), tag = "river",   side = "neutral", priority = 90 },
    { loc = V( 1620, -1580, 256), tag = "river",   side = "neutral", priority = 90 },
    { loc = V( -520,   620, 256), tag = "mid",     side = "neutral", priority = 85 },
    { loc = V(  580,  -620, 256), tag = "mid",     side = "neutral", priority = 85 },

    -- Roshan Control Wards
    { loc = V(-2050,  2950, 256), tag = "roshan",  side = "neutral", priority = 95 },
    { loc = V( 2250, -2950, 256), tag = "roshan",  side = "neutral", priority = 95 },

    -- Radiant Jungle Cliffs (Defensive for Radiant / Aggressive for Dire)
    { loc = V(-4350, -1050, 256), tag = "jungle",  side = "radiant", priority = 88 },
    { loc = V(-1050, -3450, 256), tag = "jungle",  side = "radiant", priority = 92 },
    { loc = V( 2550, -4550, 256), tag = "jungle",  side = "radiant", priority = 80 },
    { loc = V(-5150,  1950, 256), tag = "offlane", side = "radiant", priority = 82 },

    -- Dire Jungle Cliffs (Defensive for Dire / Aggressive for Radiant)
    { loc = V( 4350,  1050, 256), tag = "jungle",  side = "dire",    priority = 88 },
    { loc = V( 1050,  3450, 256), tag = "jungle",  side = "dire",    priority = 92 },
    { loc = V(-2550,  4550, 256), tag = "jungle",  side = "dire",    priority = 80 },
    { loc = V( 5150, -1950, 256), tag = "offlane", side = "dire",    priority = 82 },

    -- Highground Siege / Defense Vision
    { loc = V(-3450, -3100, 256), tag = "base",    side = "radiant", priority = 78 },
    { loc = V( 3450,  3100, 256), tag = "base",    side = "dire",    priority = 78 },
}

function M.GetBestWardSpots(team, isAhead)
    local mySide = (team == TEAM_RADIANT) and "radiant" or "dire"
    local enemySide = (team == TEAM_RADIANT) and "dire" or "radiant"
    local dt = DotaTime()
    local scored = {}

    for i = 1, #M.WARD_SPOTS do
        local w = M.WARD_SPOTS[i]
        local score = w.priority
        if dt < 600 then
            if w.tag == "river" or w.tag == "mid" or w.tag == "offlane" then
                score = score + 20
            elseif w.tag == "base" then
                score = score - 40
            end
        else
            if w.tag == "roshan" then
                score = score + 15
            end
            if isAhead then
                if w.side == enemySide then score = score + 22 end
                if w.side == mySide then score = score - 12 end
            else
                if w.side == mySide then score = score + 22 end
                if w.side == enemySide then score = score - 15 end
            end
        end
        table.insert(scored, { loc = w.loc, tag = w.tag, score = score })
    end

    table.sort(scored, function(a, b) return a.score > b.score end)
    return scored
end

--------------------------------------------------------------------------------
-- Dynamic Neutral Camp Discovery & Stack Pull Vectors
--------------------------------------------------------------------------------
local cachedCamps = nil

function M.GetNeutralCamps()
    if cachedCamps ~= nil then
        return cachedCamps
    end
    cachedCamps = {}
    local spawners = GetNeutralSpawners and GetNeutralSpawners() or nil
    if spawners and #spawners > 0 then
        for i = 1, #spawners do
            local sp = spawners[i]
            if sp and sp.location then
                -- Determine camp tier & side heuristically from API fields and position
                local loc = sp.location
                local isRadiantSide = (loc.x + loc.y) < 0
                -- Pull vector points away from center of map / towards open space
                local pullDir = U.Direction2D(Vector(0, 0, 0), loc)
                local pullTarget = Vector(loc.x + pullDir.x * 750, loc.y + pullDir.y * 750, loc.z or 128)
                table.insert(cachedCamps, {
                    id = i,
                    location = loc,
                    type = sp.type or "medium",
                    isRadiant = isRadiantSide,
                    pullTarget = pullTarget,
                    lastCleared = -999,
                })
            end
        end
    else
        -- Clean fallback camps if GetNeutralSpawners returns empty in test mode
        local fallback = {
            { Vector(-3100, -4550, 128), true,  "small"   },
            { Vector(-1850, -4200, 128), true,  "medium"  },
            { Vector( -450, -3250, 128), true,  "large"   },
            { Vector(-3650, -1450, 128), true,  "ancient" },
            { Vector(-4650,  -350, 128), true,  "large"   },
            { Vector( 3100,  4550, 128), false, "small"   },
            { Vector( 1850,  4200, 128), false, "medium"  },
            { Vector(  450,  3250, 128), false, "large"   },
            { Vector( 3650,  1450, 128), false, "ancient" },
            { Vector( 4650,   350, 128), false, "large"   },
        }
        for i = 1, #fallback do
            local f = fallback[i]
            local dir = U.Direction2D(Vector(0, 0, 0), f[1])
            table.insert(cachedCamps, {
                id = i,
                location = f[1],
                isRadiant = f[2],
                type = f[3],
                pullTarget = Vector(f[1].x + dir.x * 700, f[1].y + dir.y * 700, 128),
                lastCleared = -999,
            })
        end
    end
    return cachedCamps
end

-- Safe-lane small pull camp for Pos 5 pulling when wave pushes out
function M.GetSafeLanePullCamp(team)
    local camps = M.GetNeutralCamps()
    local ideal = (team == TEAM_RADIANT) and Vector(3050, -4650, 128) or Vector(-3050, 4650, 128)
    local best, bestDist = nil, 99999
    for i = 1, #camps do
        local d = U.Dist2D(camps[i].location, ideal)
        if d < bestDist then
            bestDist = d
            best = camps[i]
        end
    end
    return best
end

--------------------------------------------------------------------------------
-- Lane & Tower Helpers
--------------------------------------------------------------------------------
function M.GetSafeLane(team)
    return (team == TEAM_RADIANT) and LANE_BOT or LANE_TOP
end

function M.GetOffLane(team)
    return (team == TEAM_RADIANT) and LANE_TOP or LANE_BOT
end

function M.GetSafeLaneFront(team, lane, delta)
    local validLane = lane
    if not validLane or validLane == LANE_NONE or validLane == 0 then
        validLane = LANE_MID
    end
    if GetLaneFrontLocation then
        local loc = GetLaneFrontLocation(team, validLane, delta or 0)
        if loc and (loc.x ~= nil and loc.y ~= nil) then
            return loc
        end
    end
    local tower = M.GetFrontTower(team, validLane)
    if U.IsValidUnit(tower) then
        return tower:GetLocation()
    end
    return V(0, 0, 128)
end

function M.GetLaneTowers(team, lane)
    if not GetTower then return {} end
    if lane == LANE_TOP then
        return {
            GetTower(team, TOWER_TOP_1),
            GetTower(team, TOWER_TOP_2),
            GetTower(team, TOWER_TOP_3),
        }
    elseif lane == LANE_MID then
        return {
            GetTower(team, TOWER_MID_1),
            GetTower(team, TOWER_MID_2),
            GetTower(team, TOWER_MID_3),
        }
    else
        return {
            GetTower(team, TOWER_BOT_1),
            GetTower(team, TOWER_BOT_2),
            GetTower(team, TOWER_BOT_3),
        }
    end
end

function M.GetFrontTower(team, lane)
    local towers = M.GetLaneTowers(team, lane)
    for i = 1, #towers do
        if U.IsValidUnit(towers[i]) then
            return towers[i], i
        end
    end
    return (GetAncient and GetAncient(team) or nil), 4
end

function M.GetLaneBarracks(team, lane)
    if not GetBarracks then return {} end
    if lane == LANE_TOP then
        return { GetBarracks(team, BARRACKS_TOP_MELEE), GetBarracks(team, BARRACKS_TOP_RANGED) }
    elseif lane == LANE_MID then
        return { GetBarracks(team, BARRACKS_MID_MELEE), GetBarracks(team, BARRACKS_MID_RANGED) }
    else
        return { GetBarracks(team, BARRACKS_BOT_MELEE), GetBarracks(team, BARRACKS_BOT_RANGED) }
    end
end

-- Returns closest alive allied structure (tower or ancient) for TP/retreat safety
function M.GetClosestAlliedStructure(team, loc)
    local allTowers = {
        TOWER_TOP_1, TOWER_TOP_2, TOWER_TOP_3,
        TOWER_MID_1, TOWER_MID_2, TOWER_MID_3,
        TOWER_BOT_1, TOWER_BOT_2, TOWER_BOT_3,
        TOWER_BASE_1, TOWER_BASE_2,
    }
    local best = GetAncient and GetAncient(team) or nil
    local bestDist = U.IsValidUnit(best) and U.Dist2D(loc, best:GetLocation()) or 99999
    if GetTower then
        for i = 1, #allTowers do
            local t = GetTower(team, allTowers[i])
            if U.IsValidUnit(t) then
                local d = U.Dist2D(loc, t:GetLocation())
                if d < bestDist then
                    bestDist = d
                    best = t
                end
            end
        end
    end
    return best, bestDist
end

return M
