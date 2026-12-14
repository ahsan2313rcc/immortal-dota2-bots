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

-- Patch 7.41-7.42 High-Value Roshan / River / Jungle Ward Cliffs
local OBJECTIVE_CLIFFS = {
    { loc = Vector( 2250, -2950, 256), tag = "roshan_bot", side = "neutral", base = 95 },
    { loc = Vector(-2050,  2950, 256), tag = "roshan_top", side = "neutral", base = 95 },
    { loc = Vector(-1560,  1560, 256), tag = "river",      side = "neutral", base = 85 },
    { loc = Vector( 1620, -1580, 256), tag = "river",      side = "neutral", base = 85 },
    { loc = Vector(-4350, -1050, 256), tag = "jungle",     side = "radiant", base = 84 },
    { loc = Vector(-1050, -3450, 256), tag = "jungle",     side = "radiant", base = 88 },
    { loc = Vector( 4350,  1050, 256), tag = "jungle",     side = "dire",    base = 84 },
    { loc = Vector( 1050,  3450, 256), tag = "jungle",     side = "dire",    base = 88 },
}

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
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
    if (now - st.lastUpdate) < 0.45 then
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
                    -- Enemy dropped an Observer Ward right here!
                    if obs < prev.obs then
                        local dropLoc = U.PointTowards(prev.loc, eLoc, U.Dist2D(prev.loc, eLoc) * 0.5)
                        -- Snap to nearest cliff if within cast range (600u)
                        for ci = 1, #OBJECTIVE_CLIFFS do
                            if U.Dist2D(dropLoc, OBJECTIVE_CLIFFS[ci].loc) <= 650 then
                                dropLoc = OBJECTIVE_CLIFFS[ci].loc
                                break
                            end
                        end
                        addSuspectedWard(st, dropLoc, 0.95, "obs", "enemy_obs_drop", now)
                        recordEnemyWardHistory(st, dropLoc, now)
                    end
                    -- Enemy dropped a Sentry Ward right here -> area is compromised!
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
                -- Our Observer was killed early! Enemy has True Sight / likely warded here!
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

-- Returns true if an allied Obs died early or enemy sentry was dropped near loc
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

-- Mark a suspected/compromised spot as swept once our bot plants a Sentry there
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

-- Find highest-priority visible enemy ward within range (Observers first!)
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

-- Select the BEST Observer spot from OHA's available spots using prior knowledge:
-- avoids compromised cliffs, prioritizes active Roshan pit & uncontested high-value cliffs!
function WI.ChooseBestObserverSpot(bot, availableSpots)
    if not availableSpots or #availableSpots == 0 then return nil end
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local now = getNow()
    local isDay = (GetTimeOfDay and (GetTimeOfDay() >= 0.25 and GetTimeOfDay() < 0.75)) or true
    local activeRoshLoc = isDay and Vector(2250, -2950, 256) or Vector(-2050, 2950, 256)

    -- Estimate map control from alive T1/T2 towers
    local mySide = (team == TEAM_RADIANT) and "radiant" or "dire"
    local bestSpot, bestScore = nil, -99999

    for i = 1, #availableSpots do
        local spot = availableSpots[i]
        if spot and spot.location then
            local loc = spot.location
            local d = U.Dist2D(bLoc, loc)
            local score = 100 - (d / 45.0)

            -- Massive penalty for recently dewarded / enemy-sentry-compromised cliffs!
            if WI.IsSpotCompromised(team, loc) then
                score = score - 65
            end

            -- After 16 min, prioritize active Roshan River Pit vision (Day=Bot, Night=Top)
            if now >= 960 and U.Dist2D(loc, activeRoshLoc) < 1200 then
                score = score + 38
            end

            -- Bonus if an enemy ward was previously caught near here & we already swept it
            local st = getTeamState(team)
            for h = 1, #st.enemyWardHistory do
                local hist = st.enemyWardHistory[h]
                if U.Dist2D(hist.loc, loc) < 600 and (now - hist.lastSwept) < 45 then
                    score = score + 18 -- Safe freshly-dewarded cliff!
                end
            end

            -- Slight preference for mid/river vision in first 12 min
            if now < 720 and math.abs(loc.x) < 2500 and math.abs(loc.y) < 2500 then
                score = score + 16
            end

            -- Slight preference for defensive side when low HP or early behind
            local isMySide = (mySide == "radiant") and ((loc.x + loc.y) < 0) or ((loc.x + loc.y) > 0)
            if U.GetHealthPct(bot) < 0.60 and isMySide then
                score = score + 12
            end

            if score > bestScore then
                bestScore = score
                bestSpot = spot
            end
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

return WI
