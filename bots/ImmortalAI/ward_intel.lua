--------------------------------------------------------------------------------
-- ImmortalAI: Prior-Knowledge Warding & Dewarding Intelligence Engine
-- Strictly FoW-legal (zero cheats): deduces enemy vision from observable cues:
--   1. Enemy Inventory Ward-Drop Spy: tracks visible enemy obs/sentry charges;
--      when an enemy drops a ward charge, logs a high-confidence suspected ward!
--   2. Compromised-Cliff Memory: tracks our own Observer Wards; if an allied
--      Observer dies early (< 300s), marks that cliff COMPROMISED (avoid
--      re-feeding an Obs for 180s) and flags it as a HOT DEWARD target!
--   3. Habitual Enemy Ward Memory: remembers every spot where an enemy ward
--      was previously spotted/killed and sweeps those favorite cliffs again!
--   4. Immediate Visible Enemy Ward Destruction (Obs > Sentry priority).
--   5. Dynamic Game-State Scoring (Day/Night Roshan river pits, ahead vs behind).
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

local WI = {}

local teamIntel = {}

local OBS_LIFETIME       = 360.0
local EARLY_DEATH_CUTOFF = 300.0   -- Died with >60s remaining => enemy dewarded it!
local COMPROMISED_WINDOW = 180.0   -- Don't blindly re-plant Obs here for 3 min
local SUSPECTED_DURATION = 340.0   -- How long a deduced enemy Obs stays hot
local HABIT_RECHECK_GAP  = 210.0   -- Sweep habitual enemy cliffs every 3.5 min

-- Patch 7.42a High-Value Eye Cliffs & High-Ground Fight Vantage Spots
-- (Daytime Roshan = Top NW river pit; Nighttime Roshan = Bot SE river pit)
local OBJECTIVE_CLIFFS = {
    -- Top River / Daytime Roshan Overlooks
    { loc = Vector(-2400,  1431, 512), tag = "roshan_top", side = "neutral", cliff = true },
    { loc = Vector(-2606,  1702, 512), tag = "roshan_top", side = "neutral", cliff = true },
    { loc = Vector(-2108,  4265, 512), tag = "roshan_top", side = "dire",    cliff = true },
    { loc = Vector(-1679,  3542, 512), tag = "roshan_top", side = "dire",    cliff = true },
    -- Bottom River / Nighttime Roshan Overlooks
    { loc = Vector( 2770, -1522, 512), tag = "roshan_bot", side = "neutral", cliff = true },
    { loc = Vector( 2818, -3047, 512), tag = "roshan_bot", side = "radiant", cliff = true },
    { loc = Vector( 2033, -4917, 512), tag = "roshan_bot", side = "radiant", cliff = true },
    { loc = Vector( 1825, -3359, 512), tag = "roshan_bot", side = "radiant", cliff = true },
    -- Triangle & Main Jungle 360-degree Eye Cliffs (maximum vision coverage!)
    { loc = Vector(-4335, -1036, 655), tag = "tri_radiant", side = "radiant", cliff = true },
    { loc = Vector( 4613,   756, 655), tag = "tri_dire",    side = "dire",    cliff = true },
    { loc = Vector(-1289, -4351, 655), tag = "jng_radiant", side = "radiant", cliff = true },
    { loc = Vector( 1029,  3571, 655), tag = "jng_dire",    side = "dire",    cliff = true },
    -- Mid & River High-Ground Vision Pillars (early rune + mid skirmish control)
    { loc = Vector(-1615,  -122, 384), tag = "mid_river",   side = "radiant", cliff = false },
    { loc = Vector( 1142,  -458, 384), tag = "mid_river",   side = "dire",    cliff = false },
    { loc = Vector( -760,  2053, 512), tag = "mid_dire",    side = "dire",    cliff = true },
    { loc = Vector( 1067, -2554, 512), tag = "mid_radiant", side = "radiant", cliff = true },
    { loc = Vector( 2047,  -769, 512), tag = "mid_dire",    side = "dire",    cliff = true },
    { loc = Vector(-3323,  -200, 384), tag = "tri_radiant", side = "radiant", cliff = false },
    { loc = Vector( 3455,   966, 384), tag = "tri_dire",    side = "dire",    cliff = false },
    -- High-Ground Siege / Base-Approach Overlooks
    { loc = Vector(-4377, -3912, 384), tag = "hg_radiant",  side = "radiant", cliff = false },
    { loc = Vector( 4042,  3466, 384), tag = "hg_dire",     side = "dire",    cliff = false },
    { loc = Vector(-5916, -3090, 384), tag = "hg_radiant",  side = "radiant", cliff = false },
    { loc = Vector( 5499,  2687, 384), tag = "hg_dire",     side = "dire",    cliff = false },
    { loc = Vector( 2250,  4692, 384), tag = "hg_dire",     side = "dire",    cliff = false },
    { loc = Vector(-3128, -4717, 384), tag = "hg_radiant",  side = "radiant", cliff = false },
}

local ROSH_TOP_PIT = Vector(-2984,  2349, 128) -- Patch 7.42a Daytime Roshan Pit
local ROSH_BOT_PIT = Vector( 2980, -2816, 128) -- Patch 7.42a Nighttime Roshan Pit

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local function isDayTime()
    local t = math.max(0, getNow())
    return (math.floor(t / 300) % 2) == 0
end

local function getActiveRoshPit()
    return isDayTime() and ROSH_TOP_PIT or ROSH_BOT_PIT
end

local function getMacroState(team)
    local ok, MS = pcall(require, GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
    if ok and MS and MS.GetState then
        local ok2, st = pcall(MS.GetState, team)
        if ok2 and st then return st end
    end
    return nil
end

local function getTeamState(team)
    local st = teamIntel[team]
    if not st then
        st = {
            lastUpdate       = -999,
            enemyWardCounts  = {},  -- [pid] = { obs = n, sen = n, loc = Vector, t = number }
            alliedObsTrack   = {},  -- [key] = { loc = Vector, firstSeen = t, lastSeen = t }
            compromisedSpots = {},  -- list of { loc = Vector, untilTime = t }
            suspectedWards   = {},  -- list of { loc = Vector, confidence = n, createdAt = t, expiresAt = t, kind = "obs"|"sen", reason = string }
            enemyWardHistory = {},  -- list of { loc = Vector, count = n, lastSeen = t, lastSwept = t }
        }
        teamIntel[team] = st
    end
    return st
end

function WI.ResetForTest()
    teamIntel = {}
end

local function locKey(loc)
    return tostring(math.floor(loc.x / 200)) .. ":" .. tostring(math.floor(loc.y / 200))
end

local function countUnitWards(unit)
    if not U.IsValidUnit(unit) then return 0, 0 end
    local obs, sen = 0, 0
    for slot = 0, 8 do
        local it = unit:GetItemInSlot(slot)
        if it then
            local name = it:GetName() or ""
            if name == "item_ward_observer" then
                obs = obs + math.max(1, it:GetCurrentCharges() or 1)
            elseif name == "item_ward_sentry" then
                sen = sen + math.max(1, it:GetCurrentCharges() or 1)
            elseif name == "item_ward_dispenser" then
                obs = obs + (it:GetCurrentCharges() or 0)
                if it.GetSecondaryCharges then
                    sen = sen + (it:GetSecondaryCharges() or 0)
                end
            end
        end
    end
    return obs, sen
end

local function addSuspectedWard(st, loc, confidence, kind, reason, now)
    for i = 1, #st.suspectedWards do
        local sw = st.suspectedWards[i]
        if U.Dist2D(sw.loc, loc) < 600 then
            sw.confidence = math.max(sw.confidence, confidence)
            sw.expiresAt  = math.max(sw.expiresAt, now + SUSPECTED_DURATION)
            sw.reason     = reason or sw.reason
            return
        end
    end
    table.insert(st.suspectedWards, {
        loc        = Vector(loc.x, loc.y, loc.z or 256),
        confidence = confidence,
        createdAt  = now,
        expiresAt  = now + SUSPECTED_DURATION,
        kind       = kind or "obs",
        reason     = reason or "deduced",
    })
end

local function markCompromised(st, loc, now)
    for i = 1, #st.compromisedSpots do
        if U.Dist2D(st.compromisedSpots[i].loc, loc) < 650 then
            st.compromisedSpots[i].untilTime = math.max(st.compromisedSpots[i].untilTime, now + COMPROMISED_WINDOW)
            return
        end
    end
    table.insert(st.compromisedSpots, {
        loc       = Vector(loc.x, loc.y, loc.z or 256),
        untilTime = now + COMPROMISED_WINDOW,
    })
end

local function recordEnemyWardHistory(st, loc, now)
    for i = 1, #st.enemyWardHistory do
        local h = st.enemyWardHistory[i]
        if U.Dist2D(h.loc, loc) < 700 then
            if (now - h.lastSeen) > 30 then
                h.count = h.count + 1
            end
            h.lastSeen = now
            return
        end
    end
    table.insert(st.enemyWardHistory, {
        loc       = Vector(loc.x, loc.y, loc.z or 256),
        count     = 1,
        lastSeen  = now,
        lastSwept = now,
    })
end

--------------------------------------------------------------------------------
-- Periodic Intelligence Update (Called safely from mode_ward_generic)
--------------------------------------------------------------------------------
function WI.Update(team)
    local now = getNow()
    local st = getTeamState(team)
    if now >= st.lastUpdate and (now - st.lastUpdate) < 0.45 then
        return st
    end
    st.lastUpdate = now

    -- 1. Enemy Inventory Ward-Drop Spy (FoW-legal: only inspects visible enemies!)
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #enemies do
            local eh = enemies[i]
            if U.IsValidEnemy(eh) and U.IsRealHero(eh) then
                local pid = eh:GetPlayerID()
                local obs, sen = countUnitWards(eh)
                local eLoc = eh:GetLocation()
                local prev = st.enemyWardCounts[pid]
                if prev and (now - prev.t) <= 6.0 and U.Dist2D(prev.loc, eLoc) < 1600 then
                    if obs < prev.obs then
                        local dropLoc = U.PointTowards(prev.loc, eLoc, U.Dist2D(prev.loc, eLoc) * 0.5)
                        for ci = 1, #OBJECTIVE_CLIFFS do
                            if U.Dist2D(dropLoc, OBJECTIVE_CLIFFS[ci].loc) <= 650 then
                                dropLoc = OBJECTIVE_CLIFFS[ci].loc
                                break
                            end
                        end
                        addSuspectedWard(st, dropLoc, 0.95, "obs", "enemy_obs_drop", now)
                        recordEnemyWardHistory(st, dropLoc, now)
                    end
                    if sen < prev.sen then
                        markCompromised(st, eLoc, now)
                        addSuspectedWard(st, eLoc, 0.72, "sen", "enemy_sentry_drop", now)
                    end
                end
                st.enemyWardCounts[pid] = { obs = obs, sen = sen, loc = eLoc, t = now }
            end
        end
    end

    -- 2. Track Allied Observer Wards -> Detect Early Enemy Dewards!
    local liveAllyKeys = {}
    if GetUnitList and UNIT_LIST_ALLIED_WARDS then
        local allyWards = GetUnitList(UNIT_LIST_ALLIED_WARDS) or {}
        for i = 1, #allyWards do
            local w = allyWards[i]
            if U.IsValidUnit(w) and string.find(w:GetUnitName() or "", "observer") then
                local wLoc = w:GetLocation()
                local k = locKey(wLoc)
                liveAllyKeys[k] = true
                if not st.alliedObsTrack[k] then
                    st.alliedObsTrack[k] = { loc = wLoc, firstSeen = now, lastSeen = now }
                else
                    st.alliedObsTrack[k].lastSeen = now
                end
            end
        end
    end

    for k, rec in pairs(st.alliedObsTrack) do
        if not liveAllyKeys[k] then
            local lived = rec.lastSeen - rec.firstSeen
            if lived >= 2.0 and lived < EARLY_DEATH_CUTOFF then
                markCompromised(st, rec.loc, now)
                addSuspectedWard(st, rec.loc, 0.88, "sen", "ally_obs_dewarded", now)
                recordEnemyWardHistory(st, rec.loc, now)
            end
            st.alliedObsTrack[k] = nil
        end
    end

    -- 3. Record any currently visible Enemy Wards into Habitual Enemy History
    if GetUnitList and UNIT_LIST_ENEMY_WARDS then
        local enemyWards = GetUnitList(UNIT_LIST_ENEMY_WARDS) or {}
        for i = 1, #enemyWards do
            local w = enemyWards[i]
            if U.IsValidEnemy(w) then
                recordEnemyWardHistory(st, w:GetLocation(), now)
            end
        end
    end

    -- 4. Prune expired compromised & suspected records
    for i = #st.compromisedSpots, 1, -1 do
        if now >= st.compromisedSpots[i].untilTime then
            table.remove(st.compromisedSpots, i)
        end
    end
    for i = #st.suspectedWards, 1, -1 do
        if now >= st.suspectedWards[i].expiresAt then
            table.remove(st.suspectedWards, i)
        end
    end

    return st
end

--------------------------------------------------------------------------------
-- Public Queries for mode_ward_generic.lua
--------------------------------------------------------------------------------

function WI.IsSpotCompromised(team, loc)
    local st = getTeamState(team)
    local now = getNow()
    for i = 1, #st.compromisedSpots do
        local c = st.compromisedSpots[i]
        if now < c.untilTime and U.Dist2D(c.loc, loc) < 700 then
            return true
        end
    end
    return false
end

function WI.MarkSwept(team, loc)
    local st = getTeamState(team)
    local now = getNow()
    for i = #st.suspectedWards, 1, -1 do
        if U.Dist2D(st.suspectedWards[i].loc, loc) < 850 then
            table.remove(st.suspectedWards, i)
        end
    end
    for i = #st.compromisedSpots, 1, -1 do
        if U.Dist2D(st.compromisedSpots[i].loc, loc) < 850 then
            table.remove(st.compromisedSpots, i)
        end
    end
    for i = 1, #st.enemyWardHistory do
        if U.Dist2D(st.enemyWardHistory[i].loc, loc) < 850 then
            st.enemyWardHistory[i].lastSwept = now
        end
    end
end

function WI.FindVisibleEnemyWard(bot, maxRange)
    maxRange = maxRange or 1350
    if not GetUnitList or not UNIT_LIST_ENEMY_WARDS then return nil end
    local wards = GetUnitList(UNIT_LIST_ENEMY_WARDS) or {}
    local bLoc = bot:GetLocation()
    local best, bestScore = nil, -9999
    for i = 1, #wards do
        local w = wards[i]
        if U.IsValidEnemy(w) then
            local d = U.Dist2D(bLoc, w:GetLocation())
            if d <= maxRange then
                local isObs = string.find(w:GetUnitName() or "", "observer") ~= nil
                local score = (isObs and 200 or 100) - d * 0.05
                if score > bestScore then
                    bestScore = score
                    best = w
                end
            end
        end
    end
    return best
end

--------------------------------------------------------------------------------
-- Vision Maximization Scorer: Elevation + 8-Ray Unobstructed Sightlines + Zero Overlap
-- Rewards 360-degree high-ground Eye Cliffs & open ridges; rejects low-ground river
-- dead-spots, map-edge waste, and overlapping vision next to allied towers/wards!
--------------------------------------------------------------------------------
function WI.EstimateVisionScore(team, loc, isKnownCliff)
    local score = 0

    -- 1. Elevation & 8-ray unobstructed sightline maximization
    if GetHeightLevel then
        local myH = GetHeightLevel(loc) or 3
        if myH >= 4 then
            score = score + 50 -- True elevated Eye Cliff / pillar -> maximum 360° vision!
        elseif myH == 3 then
            score = score + 22 -- Standard high ground
        elseif myH == 2 then
            score = score + 4  -- Mid/low ground
        else
            score = score - 30 -- River basin (blind uphill on both sides!)
        end

        -- Sample 8 compass directions at 450u & 900u to measure unobstructed sightline area
        local openRays = 0
        for k = 0, 7 do
            local ang = k * (math.pi / 4)
            local cx, cy = math.cos(ang), math.sin(ang)
            local hNear = GetHeightLevel(Vector(loc.x + cx * 450, loc.y + cy * 450, loc.z or 256)) or myH
            local hFar  = GetHeightLevel(Vector(loc.x + cx * 900, loc.y + cy * 900, loc.z or 256)) or myH
            if hNear <= myH then
                openRays = openRays + 0.5
                if hFar <= myH then
                    openRays = openRays + 0.5
                end
            end
        end
        -- openRays in [0..8]: 8 unobstructed rays = +32, <=3 rays = heavy blind-spot penalty!
        score = score + (openRays * 4.0)
        if openRays <= 3.5 then
            score = score - 25
        end
    elseif isKnownCliff then
        score = score + 45
    end

    -- 2. Map-edge waste penalty (half of the 1600u radius goes off the map!)
    if math.abs(loc.x) > 7300 or math.abs(loc.y) > 7300 then
        score = score - 32
    end

    -- 3. Anti-overlap with existing allied Observer Wards (maximize total map vision!)
    if GetUnitList and UNIT_LIST_ALLIED_WARDS then
        local allyWards = GetUnitList(UNIT_LIST_ALLIED_WARDS) or {}
        local minObsDist = 99999
        for i = 1, #allyWards do
            local w = allyWards[i]
            if U.IsValidUnit(w) and string.find(w:GetUnitName() or "", "observer") then
                local d = U.Dist2D(loc, w:GetLocation())
                if d < minObsDist then minObsDist = d end
            end
        end
        if minObsDist < 1900 then
            score = score - 95 -- Terrible overlap!
        elseif minObsDist < 2600 then
            score = score - 35
        elseif minObsDist >= 3000 then
            score = score + 18 -- Clean, non-overlapping map coverage!
        end
    end

    -- 4. Anti-overlap with alive friendly Towers (standing towers already grant huge vision!)
    if GetTower then
        local myTowers = {
            TOWER_TOP_1, TOWER_TOP_2, TOWER_TOP_3,
            TOWER_MID_1, TOWER_MID_2, TOWER_MID_3,
            TOWER_BOT_1, TOWER_BOT_2, TOWER_BOT_3,
        }
        for i = 1, #myTowers do
            local t = GetTower(team, myTowers[i])
            if U.IsValidUnit(t) then
                local dt = U.Dist2D(loc, t:GetLocation())
                if dt < 1050 then
                    score = score - 42 -- Redundant vision right on top of our standing tower!
                    break
                elseif dt < 1450 then
                    score = score - 14
                    break
                end
            end
        end
    end

    return score
end

--------------------------------------------------------------------------------
-- Next-Fight Zone Predictor: Where is the next decisive fight going to happen?
-- Returns: { loc = Vector, radius = number, reason = string, weight = number }
--------------------------------------------------------------------------------
function WI.PredictNextFightZone(team)
    local now = getNow()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local st = getMacroState(team)
    local roshPit = getActiveRoshPit()

    -- Helper: find frontline alive tower in a lane
    local function getFrontTower(tTeam, lane)
        if not GetTower then return nil, 0 end
        local ids = (lane == LANE_TOP and { TOWER_TOP_1, TOWER_TOP_2, TOWER_TOP_3 })
            or (lane == LANE_MID and { TOWER_MID_1, TOWER_MID_2, TOWER_MID_3 })
            or { TOWER_BOT_1, TOWER_BOT_2, TOWER_BOT_3 }
        for tier = 1, 3 do
            local t = GetTower(tTeam, ids[tier])
            if U.IsValidUnit(t) then return t, tier end
        end
        return nil, 0
    end

    -- 1. EARLY GAME (0:00 .. 12:00): Mid lane & Power Rune river skirmishes!
    if now < 720 then
        return {
            loc    = Vector(0, 0, 128),
            radius = 2200,
            reason = "early_mid_rune_control",
            weight = 1.0,
        }
    end

    -- 2. ACTIVE ROSHAN CONTEST (14:00+, Roshan alive or respawning soon, no Aegis yet, base safe!)
    local roshKill = (GetRoshanKillTime and GetRoshanKillTime()) or 0
    local roshRelevant = (roshKill == 0) or ((now - roshKill) >= 480)
    if now >= 840 and roshRelevant and (not st or (not st.hasAegis and st.posture ~= "DEFEND_BASE")) then
        local roshCalled = st and (st.postFightCall == "roshan" or (now >= 1080 and (st.enemyTowers <= 7 or st.allyTowers <= 7)))
        if roshCalled then
            return {
                loc    = roshPit,
                radius = 2400,
                reason = "roshan_fight_zone",
                weight = 1.35,
            }
        end
    end

    -- 3. OFFENSIVE SIEGE / PUSH FIGHT: Ward behind/flanking the enemy tower we are attacking next!
    if st and ((st.siegePush and st.siegePush.active) or st.postFightCall == "push" or st.posture == "DOMINATING") then
        local lane = (st.siegePush and st.siegePush.active and st.siegePush.lane) or st.rallyLane or LANE_MID
        local eTower = getFrontTower(enemyTeam, lane)
        if eTower then
            local tLoc = eTower:GetLocation()
            local eFountain = U.GetTeamFountain(enemyTeam)
            -- Shift 550u past the enemy tower toward enemy jungle/base so we see TP defenses & counter-initiations!
            local fightLoc = U.PointTowards(tLoc, eFountain, 550)
            return {
                loc    = fightLoc,
                radius = 2300,
                reason = "offensive_siege_fight",
                weight = 1.25,
            }
        end
    end

    -- 4. DEFENSIVE TOWER / BASE APPROACH FIGHT: Ward the approaches to our threatened towers!
    if st and (st.posture == "DEFEND_BASE" or st.posture == "BEHIND") then
        local bestTower, bestScore = nil, -1e9
        local enemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
        local lanes = { LANE_MID, LANE_TOP, LANE_BOT }
        for li = 1, 3 do
            local t, tier = getFrontTower(team, lanes[li])
            if t then
                local sc = (tier == 3 and 50 or (tier == 2 and 35 or 20))
                if lanes[li] == LANE_MID then sc = sc + 15 end
                for ei = 1, #enemies do
                    if U.IsValidEnemy(enemies[ei]) and U.Dist2D(enemies[ei]:GetLocation(), t:GetLocation()) < 3000 then
                        sc = sc + 40
                    end
                end
                if sc > bestScore then bestScore = sc; bestTower = t end
            end
        end
        if bestTower then
            local tLoc = bestTower:GetLocation()
            local eFountain = U.GetTeamFountain(enemyTeam)
            -- Shift 850u forward into enemy approach ramps / triangle so we spot smoke initiations early!
            local defLoc = U.PointTowards(tLoc, eFountain, 850)
            return {
                loc    = defLoc,
                radius = 2400,
                reason = "defensive_approach_fight",
                weight = 1.25,
            }
        end
    end

    -- 5. EVEN MID/LATE GAME: Contested Roshan / Mid-River Battlefront between both teams!
    local allies  = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    local enemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
    local ax, ay, ac = 0, 0, 0
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team then
            local l = a:GetLocation()
            ax, ay, ac = ax + l.x, ay + l.y, ac + 1
        end
    end
    local ex, ey, ec = 0, 0, 0
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local l = e:GetLocation()
            ex, ey, ec = ex + l.x, ey + l.y, ec + 1
        end
    end
    if ac > 0 and ec > 0 then
        local midLoc = Vector((ax / ac + ex / ec) * 0.5, (ay / ac + ey / ec) * 0.5, 128)
        return {
            loc    = midLoc,
            radius = 2500,
            reason = "live_battlefront",
            weight = 1.05,
        }
    end

    -- Fallback: Active 7.42 Roshan Pit (central mid/river battleground)
    return {
        loc    = roshPit,
        radius = 2500,
        reason = "roshan_river_control",
        weight = 1.0,
    }
end

-- Check if a candidate location is reachable within 500u Observer cast range
local function isWardLocReachable(loc)
    if not IsLocationPassable then return true end
    if IsLocationPassable(loc) then return true end
    -- Elevated Eye Cliffs are impassable pillars, so verify adjacent walkable ground within 360u!
    local offsets = { {340, 0}, {-340, 0}, {0, 340}, {0, -340}, {250, 250}, {-250, -250} }
    for i = 1, #offsets do
        if IsLocationPassable(Vector(loc.x + offsets[i][1], loc.y + offsets[i][2], loc.z or 256)) then
            return true
        end
    end
    return false
end
WI.IsWardLocReachable = isWardLocReachable

-- Select the BEST Observer spot maximizing (1) Vision Area/Elevation + (2) Next-Fight Relevance
-- + (3) Prior-Knowledge Safety (never re-feeds compromised cliffs)!
function WI.ChooseBestObserverSpot(bot, availableSpots, allowGlobalCliffs)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local now = getNow()
    local activeRoshLoc = getActiveRoshPit()
    local fightZone = WI.PredictNextFightZone(team)
    local st = getTeamState(team)

    local allyWards  = (GetUnitList and UNIT_LIST_ALLIED_WARDS and GetUnitList(UNIT_LIST_ALLIED_WARDS)) or {}
    local enemyWards = (GetUnitList and UNIT_LIST_ENEMY_WARDS and GetUnitList(UNIT_LIST_ENEMY_WARDS)) or {}

    local function hasNearbyAllyObsOrEnemySentry(loc)
        for i = 1, #allyWards do
            local w = allyWards[i]
            if U.IsValidUnit(w) and string.find(w:GetUnitName() or "", "observer")
            and U.Dist2D(loc, w:GetLocation()) < 2200 then
                return true
            end
        end
        for i = 1, #enemyWards do
            local w = enemyWards[i]
            if U.IsValidEnemy(w) and string.find(w:GetUnitName() or "", "sentry")
            and U.Dist2D(loc, w:GetLocation()) < 1100 then
                return true
            end
        end
        return false
    end

    -- Build candidate list (tagging known Eye Cliffs; optionally merging curated 7.42 Eye Cliffs)
    local candidates = {}
    if availableSpots then
        for i = 1, #availableSpots do
            local s = availableSpots[i]
            if s and s.location then
                local isCliff = false
                for ci = 1, #OBJECTIVE_CLIFFS do
                    if OBJECTIVE_CLIFFS[ci].cliff and U.Dist2D(s.location, OBJECTIVE_CLIFFS[ci].loc) < 280 then
                        isCliff = true
                        break
                    end
                end
                table.insert(candidates, { spot = s, cliff = isCliff })
            end
        end
    end
    if allowGlobalCliffs and now >= 0 then
        for ci = 1, #OBJECTIVE_CLIFFS do
            local c = OBJECTIVE_CLIFFS[ci]
            local dup = false
            for j = 1, #candidates do
                if U.Dist2D(candidates[j].spot.location, c.loc) < 280 then
                    candidates[j].cliff = candidates[j].cliff or c.cliff
                    dup = true
                    break
                end
            end
            if (not dup) and isWardLocReachable(c.loc) and not hasNearbyAllyObsOrEnemySentry(c.loc) then
                table.insert(candidates, {
                    spot  = { location = c.loc, plant_time_obs = 0, plant_time_sentry = 0, tag = c.tag },
                    cliff = c.cliff,
                })
            end
        end
    end

    if #candidates == 0 then return nil end

    local bestSpot, bestScore = nil, -99999
    for i = 1, #candidates do
        local entry = candidates[i]
        local spot = entry.spot
        local loc = spot.location
        local dBot = U.Dist2D(bLoc, loc)

        -- A. Vision Maximization Score (elevation, 8-ray unobstructed sightlines, anti-overlap, anti-edge)
        local score = WI.EstimateVisionScore(team, loc, entry.cliff)

        -- B. Next-Fight Zone Relevance (ward WHERE the next fight will happen!)
        if fightZone and fightZone.loc then
            local dFight = U.Dist2D(loc, fightZone.loc)
            if dFight <= fightZone.radius then
                -- Sweet spot: 450..1600u overlooking the fight/objective (sees flankers + approaches!)
                local prox = 1.0 - math.max(0.0, (dFight - 500.0)) / math.max(1.0, fightZone.radius)
                score = score + (prox * 90.0 * (fightZone.weight or 1.0))
            elseif dFight <= fightZone.radius + 1400 then
                score = score + 18.0
            elseif dFight > 4400 and now >= 720 then
                score = score - 35.0 -- Don't waste wards in dead corners far from the action!
            end
        end

        -- C. Active 7.42 Roshan Pit secondary bonus (14:00+, Day=Top / Night=Bot)
        if now >= 840 and U.Dist2D(loc, activeRoshLoc) < 1650 then
            score = score + 28
        end

        -- D. Prior-Knowledge Deward Safety (avoid compromised cliffs; love freshly swept cliffs!)
        if WI.IsSpotCompromised(team, loc) then
            score = score - 75
        end
        for h = 1, #st.enemyWardHistory do
            local hist = st.enemyWardHistory[h]
            if U.Dist2D(hist.loc, loc) < 600 and (now - hist.lastSwept) < 45 then
                score = score + 22
            end
        end

        -- E. Gentle distance cost (so supports willingly walk for a GREAT cliff fight ward
        --    instead of dumping a bad low-ground ward right next to them!)
        score = score - math.min(34.0, dBot / 135.0)

        -- F. Safety bias when support is injured
        local isMySide = (team == TEAM_RADIANT) and ((loc.x + loc.y) < 0) or ((loc.x + loc.y) > 0)
        if U.GetHealthPct(bot) < 0.55 and isMySide then
            score = score + 15
        end

        if score > bestScore then
            bestScore = score
            bestSpot = spot
        end
    end
    return bestSpot
end

-- Returns highest-priority prior-knowledge Sentry deward target { location, reason, priority }
function WI.GetPriorKnowledgeDewardSpot(bot, maxRange)
    maxRange = maxRange or 3200
    local team = bot:GetTeam()
    local st = getTeamState(team)
    local bLoc = bot:GetLocation()
    local now = getNow()

    local best, bestScore = nil, -9999

    -- Priority 1: Active Suspected Enemy Wards (deduced from enemy inventory drops or early ally Obs death!)
    for i = 1, #st.suspectedWards do
        local sw = st.suspectedWards[i]
        local d = U.Dist2D(bLoc, sw.loc)
        if d <= maxRange then
            local score = (sw.confidence * 140) - (d / 35.0)
            if sw.reason == "enemy_obs_drop" then score = score + 45 end
            if sw.reason == "ally_obs_dewarded" then score = score + 30 end
            if score > bestScore then
                bestScore = score
                best = { location = sw.loc, reason = sw.reason, priority = score }
            end
        end
    end

    -- Priority 2: Habitual Enemy Ward Cliffs not swept in the last 3.5 minutes
    for i = 1, #st.enemyWardHistory do
        local h = st.enemyWardHistory[i]
        if (now - h.lastSwept) >= HABIT_RECHECK_GAP then
            local d = U.Dist2D(bLoc, h.loc)
            if d <= maxRange then
                local score = 75 + math.min(35, h.count * 12) - (d / 40.0)
                if score > bestScore then
                    bestScore = score
                    best = { location = h.loc, reason = "habitual_enemy_cliff", priority = score }
                end
            end
        end
    end

    return best
end

-- Exposed for testing / debugging
function WI.GetState(team)
    return getTeamState(team)
end

--------------------------------------------------------------------------------
-- 9. Charge-Accurate Ward Slot Finder (Main 0..5 + Backpack 6..8)
--    Fixes the two major OHA bugs:
--      a) `item_ward_dispenser` has Observer charges in GetCurrentCharges() and
--         Sentry charges in GetSecondaryCharges() — never treat a 0-Obs dispenser
--         as having an Observer Ward (or 0-Sentry dispenser as having a Sentry)!
--      b) Scans slots 0..8 so wards temporarily placed in Backpack are detected
--         and immediately swapped into Main slots when planting!
--------------------------------------------------------------------------------
function WI.FindWardItems(bot)
    if not bot or not bot.GetItemInSlot then
        return nil, -1, nil, -1
    end
    local obsItem, obsSlot = nil, -1
    local sentryItem, sentrySlot = nil, -1

    for slot = 0, 8 do
        local hItem = bot:GetItemInSlot(slot)
        if hItem ~= nil and hItem.GetName then
            local sName = hItem:GetName()
            local primaryCharges = (hItem.GetCurrentCharges and hItem:GetCurrentCharges()) or 1
            local secondaryCharges = (hItem.GetSecondaryCharges and hItem:GetSecondaryCharges()) or 0

            if sName == "item_ward_observer" then
                if primaryCharges > 0 and obsItem == nil then
                    obsItem, obsSlot = hItem, slot
                end
            elseif sName == "item_ward_sentry" then
                if primaryCharges > 0 and sentryItem == nil then
                    sentryItem, sentrySlot = hItem, slot
                end
            elseif sName == "item_ward_dispenser" then
                if primaryCharges > 0 and obsItem == nil then
                    obsItem, obsSlot = hItem, slot
                end
                if secondaryCharges > 0 and sentryItem == nil then
                    sentryItem, sentrySlot = hItem, slot
                end
            end
        end
    end

    return obsItem, obsSlot, sentryItem, sentrySlot
end

--------------------------------------------------------------------------------
-- 10. Proactive Invisibility Threat Detection & Pro Dust-of-Appearance Logic
--     Detects BOTH innate invis heroes AND mid-game Glimmer / Shadow Blade /
--     Silver Edge / Shadow Amulet buyers (legally observed via GetItemInSlot/EnemyIntel),
--     and pops Dust cleanly without OHA's broken `#trees < 5` or 0.3s window bugs!
--------------------------------------------------------------------------------
local INNATE_INVIS_HEROES = {
    npc_dota_hero_riki              = true,
    npc_dota_hero_bounty_hunter     = true,
    npc_dota_hero_clinkz            = true,
    npc_dota_hero_weaver            = true,
    npc_dota_hero_nyx_assassin      = true,
    npc_dota_hero_mirana            = true,
    npc_dota_hero_sand_king         = true,
    npc_dota_hero_invoker           = true,
    npc_dota_hero_treant            = true,
    npc_dota_hero_templar_assassin  = true,
    npc_dota_hero_hoodwink          = true,
    npc_dota_hero_broodmother       = true,
}

local INVIS_ITEMS = {
    item_glimmer_cape  = true,
    item_invis_sword   = true,
    item_silver_edge   = true,
    item_shadow_amulet = true,
}

local ACTIVE_INVIS_MODIFIERS = {
    "modifier_invisible",
    "modifier_item_glimmer_cape_fade",
    "modifier_item_invisibility_edge_windwalk",
    "modifier_item_silver_edge_windwalk",
    "modifier_item_shadow_amulet_fade",
    "modifier_weaver_shukuchi",
    "modifier_clinkz_wind_walk",
    "modifier_bounty_hunter_wind_walk",
    "modifier_nyx_assassin_vendetta",
    "modifier_riki_permanent_invisibility",
    "modifier_mirana_moonlight_shadow",
    "modifier_invoker_ghost_walk_self",
    "modifier_sandking_sand_storm_invis",
    "modifier_templar_assassin_meld",
    "modifier_treant_natures_guise_invis",
}

local function unitHasInvisItem(unit)
    if not unit then return false end
    if unit.FindItemSlot then
        for itName, _ in pairs(INVIS_ITEMS) do
            local ok, slot = pcall(unit.FindItemSlot, unit, itName)
            if ok and type(slot) == "number" and slot >= 0 and slot <= 8 then
                return true
            end
        end
    elseif unit.GetItemInSlot then
        for slot = 0, 8 do
            local it = unit:GetItemInSlot(slot)
            if it ~= nil and it.GetName and INVIS_ITEMS[it:GetName()] then
                return true
            end
        end
    end
    return false
end

local function unitHasActiveInvisModifier(unit)
    if not unit or not unit.HasModifier then return false end
    for i = 1, #ACTIVE_INVIS_MODIFIERS do
        if unit:HasModifier(ACTIVE_INVIS_MODIFIERS[i]) then
            return true
        end
    end
    return false
end

local function isAlreadyRevealed(unit)
    if not unit or not unit.HasModifier then return false end
    return unit:HasModifier("modifier_item_dustofappearance")
        or unit:HasModifier("modifier_bounty_hunter_track")
        or unit:HasModifier("modifier_slardar_amplify_damage")
        or unit:HasModifier("modifier_truesight")
end

-- Returns true if the enemy team has an innate invis hero OR any legally observed
-- enemy carries Shadow Blade / Silver Edge / Glimmer Cape / Shadow Amulet.
function WI.HasInvisEnemyThreat(bot)
    if not bot then return false end
    local oppTeam = (GetOpposingTeam and GetOpposingTeam()) or (bot:GetTeam() == TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT)
    if GetTeamPlayers and GetSelectedHeroName then
        local pids = GetTeamPlayers(oppTeam) or {}
        for i = 1, #pids do
            local hName = GetSelectedHeroName(pids[i])
            if hName and INNATE_INVIS_HEROES[hName] then
                return true
            end
        end
    end

    -- Check EnemyIntel (tracks legally observed enemy items across the whole team!)
    local okEI, EnemyIntel = pcall(require, GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
    if okEI and EnemyIntel and EnemyIntel.GetAllEnemyRecords then
        local okR, recs = pcall(EnemyIntel.GetAllEnemyRecords, bot:GetTeam())
        if okR and type(recs) == "table" then
            for _, rec in pairs(recs) do
                if rec and type(rec.knownItems) == "table" then
                    for itName, _ in pairs(INVIS_ITEMS) do
                        if rec.knownItems[itName] then
                            return true
                        end
                    end
                end
            end
        end
    end

    -- Also check currently visible nearby enemies directly
    local enemies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE)) or {}
    for i = 1, #enemies do
        local e = enemies[i]
        if e ~= nil and e.IsAlive and e:IsAlive() and unitHasInvisItem(e) then
            return true
        end
    end

    return false
end

-- Pro Dust trigger (1050 radius; tree-agnostic; handles active fades + vanished enemies)
function WI.ShouldPopDust(bot)
    if not bot or not bot.IsAlive or not bot:IsAlive() then return false, "dead" end
    local DUST_RADIUS = 980

    -- 1. Standing inside Sand King Sand Storm
    if bot.HasModifier and (
        bot:HasModifier("modifier_sandking_sand_storm_slow")
        or bot:HasModifier("modifier_sandking_sand_storm_slow_aura_thinker")
    ) then
        return true, "sand_storm"
    end

    local visEnemies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(DUST_RADIUS, true, BOT_MODE_NONE)) or {}

    -- 2. Radiance burn from invisible nearby enemy
    if #visEnemies == 0 and bot.HasModifier and bot:HasModifier("modifier_item_radiance_debuff") then
        return true, "invis_radiance"
    end

    -- 3. Visible enemy hero within 980u actively fading/invisible OR invis-capable hero <68% HP in combat!
    local bLoc = bot:GetLocation()
    for i = 1, #visEnemies do
        local e = visEnemies[i]
        if e ~= nil and e.IsAlive and e:IsAlive() and not isAlreadyRevealed(e) then
            local d = U.Dist2D(bLoc, e:GetLocation())
            if d <= DUST_RADIUS then
                if unitHasActiveInvisModifier(e) then
                    return true, "active_invis_modifier"
                end
                local eName = (e.GetUnitName and e:GetUnitName()) or ""
                local canGoInvis = INNATE_INVIS_HEROES[eName] or unitHasInvisItem(e)
                if canGoInvis then
                    local eMax = (e.GetMaxHealth and e:GetMaxHealth()) or 1
                    local eHpPct = (e.GetHealth and e:GetHealth() / math.max(1, eMax)) or 1.0
                    local fighting = (bot.GetTarget and bot:GetTarget() == e)
                        or (bot.WasRecentlyDamagedByAnyHero and bot:WasRecentlyDamagedByAnyHero(3.5))
                        or eHpPct < 0.68
                    if fighting and eHpPct < 0.78 then
                        return true, "preemptive_invis_threat"
                    end
                end
            end
        end
    end

    -- 4. Alive enemy hero vanished right near us (0.10s..2.50s ago, within 980u) — NO tree restriction!
    local oppTeam = (GetOpposingTeam and GetOpposingTeam()) or (bot:GetTeam() == TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT)
    if GetTeamPlayers and GetHeroLastSeenInfo and IsHeroAlive then
        local pids = GetTeamPlayers(oppTeam) or {}
        local okEI, EnemyIntel = pcall(require, GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
        for i = 1, #pids do
            local pid = pids[i]
            if IsHeroAlive(pid) then
                local info = GetHeroLastSeenInfo(pid)
                local dInfo = info and info[1]
                if dInfo and dInfo.location and dInfo.time_since_seen
                    and dInfo.time_since_seen >= 0.10 and dInfo.time_since_seen <= 2.50
                then
                    local d = U.Dist2D(bLoc, dInfo.location)
                    if d <= DUST_RADIUS then
                        local hName = (GetSelectedHeroName and GetSelectedHeroName(pid)) or ""
                        local isInvisCapable = INNATE_INVIS_HEROES[hName] == true
                        if not isInvisCapable and okEI and EnemyIntel and EnemyIntel.GetAllEnemyRecords then
                            local okR, recs = pcall(EnemyIntel.GetAllEnemyRecords, bot:GetTeam())
                            local rec = okR and recs and recs[pid]
                            if rec and rec.knownItems then
                                for itName, _ in pairs(INVIS_ITEMS) do
                                    if rec.knownItems[itName] then isInvisCapable = true; break end
                                end
                            end
                        end
                        local damagedByThem = bot.WasRecentlyDamagedByPlayer and bot:WasRecentlyDamagedByPlayer(pid, 2.5)
                        if isInvisCapable or damagedByThem then
                            return true, "vanished_invis_enemy"
                        end
                    end
                end
            end
        end
    end

    return false, "no_target"
end

return WI

