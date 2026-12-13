--------------------------------------------------------------------------------
-- ImmortalAI: Efficient Core Jungle & Lane Wave Farming Mode (`mode_farm_generic.lua`)
-- Optimizes GPM via safe lane-wave shoving + camp-to-camp neutral chaining,
-- auto-stacking camps at :53-:55, and respecting missing-enemy danger maps!
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local R  = require(GetScriptDirectory() .. "/core/roles")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local currentFarmTarget = {} -- [pid] = { kind="lane"|"camp", loc=Vector, camp=campObj }

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end

    local dt = DotaTime()
    if dt < 360 then return C.DESIRE_NONE end -- Focus on lane before 6 min

    local role = R.GetBotRole(bot)
    local hpPct = U.GetHealthPct(bot)
    if hpPct < 0.35 then return C.DESIRE_VERYLOW end

    -- Don't prioritize farming if enemies are right next to us
    local nearEnemies = bot:GetNearbyHeroes(1100, true, BOT_MODE_NONE) or {}
    if #nearEnemies >= 1 then
        return C.DESIRE_LOW
    end

    -- Pos 1 & Pos 2 farm heavily in mid-game; Pos 3 moderate; Pos 4/5 low
    if role == C.ROLE_CARRY then
        return (dt < 1600) and 0.62 or 0.48
    elseif role == C.ROLE_MID then
        return (dt < 1300) and 0.56 or 0.42
    elseif role == C.ROLE_OFFLANE then
        return (dt < 1200) and 0.46 or 0.34
    else
        return 0.24
    end
end

local function selectBestFarmSpot(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local lvl = bot:GetLevel() or 1
    local isRadiant = (team == TEAM_RADIANT)
    local dt = DotaTime()

    local best = nil
    local bestScore = -99999

    -- 1. Evaluate safe lane waves (highest Gold + XP per second!)
    local lanes = { LANE_TOP, LANE_MID, LANE_BOT }
    for i = 1, #lanes do
        local lane = lanes[i]
        local frontAmt = GetLaneFrontAmount(team, lane, true) or 0.5
        if frontAmt <= 0.62 then
            local loc = GetLaneFrontLocation(team, lane, -150)
            local danger = TB.GetLocationDanger(team, loc)
            local dist = U.Dist2D(bLoc, loc)
            local score = 150 - dist * 0.025 - danger * 55
            -- Avoid stealing a lane already farmed by a higher-priority core
            for m = 1, 5 do
                local ally = GetTeamMember(m)
                if ally and ally ~= bot and U.IsValidUnit(ally)
                    and R.GetBotRole(ally) < R.GetBotRole(bot)
                    and U.Dist2D(ally:GetLocation(), loc) < 1200 then
                    score = score - 95
                end
            end
            if score > bestScore then
                bestScore = score
                best = { kind = "lane", loc = loc, lane = lane }
            end
        end
    end

    -- 2. Evaluate Neutral Camps (avoid ancients before level 9 or low HP)
    local camps = M.GetNeutralCamps()
    for i = 1, #camps do
        local camp = camps[i]
        -- Refresh camp cleared timer on minute marks (:00)
        local lastMinute = math.floor(dt / 60) * 60
        local recentlyCleared = (camp.lastCleared >= lastMinute)
        local canClearAncient = (lvl >= 10 and U.GetHealthPct(bot) > 0.65)
        if not recentlyCleared and (camp.type ~= "ancient" or canClearAncient) then
            local dist = U.Dist2D(bLoc, camp.location)
            local danger = TB.GetLocationDanger(team, camp.location)
            local score = 115 - dist * 0.032 - danger * 60
            -- Strongly favor our own side of the map unless we are way ahead
            if camp.isRadiant == isRadiant then
                score = score + 38
            end
            if camp.type == "ancient" and canClearAncient then
                score = score + 35
            end
            if score > bestScore then
                bestScore = score
                best = { kind = "camp", loc = camp.location, camp = camp }
            end
        end
    end

    return best
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local pid = bot:GetPlayerID()
    local bLoc = bot:GetLocation()
    local dt = DotaTime()

    -- 1. If lane creeps are already right here, last-hit/clear them cleanly!
    local laneCreeps = bot:GetNearbyLaneCreeps(1100, true) or {}
    if #laneCreeps > 0 then
        local bestCreep, lowestHP = nil, 99999
        for i = 1, #laneCreeps do
            local c = laneCreeps[i]
            if U.IsValidEnemy(c) and c:GetHealth() < lowestHP then
                lowestHP = c:GetHealth()
                bestCreep = c
            end
        end
        if bestCreep then
            bot:Action_AttackUnit(bestCreep, false)
            return
        end
    end

    -- 2. If neutral creeps are already here, stack at :53-:55 or clear highest-HP/lowest-HP efficiently!
    local neutrals = bot:GetNearbyNeutralCreeps(850) or {}
    if #neutrals > 0 then
        local sec = dt % 60
        local targetObj = currentFarmTarget[pid]
        -- Auto-stack if we're at :53-:56 and camp still has >350 total HP
        if sec >= 53 and sec <= 56 and targetObj and targetObj.camp then
            local totalHP = 0
            for i = 1, #neutrals do
                if U.IsValidUnit(neutrals[i]) then totalHP = totalHP + neutrals[i]:GetHealth() end
            end
            if totalHP > 380 then
                if bot:TimeSinceDamagedByCreep() > 2.0 then
                    bot:Action_AttackUnit(neutrals[1], true)
                else
                    bot:Action_MoveToLocation(targetObj.camp.pullTarget)
                end
                return
            end
        end

        local bestNeutral, lowestHP = nil, 99999
        for i = 1, #neutrals do
            local n = neutrals[i]
            if U.IsValidEnemy(n) and n:GetHealth() < lowestHP then
                lowestHP = n:GetHealth()
                bestNeutral = n
            end
        end
        if bestNeutral then
            bot:Action_AttackUnit(bestNeutral, false)
            return
        end
    end

    -- 3. Mark current camp cleared if we arrived and it is empty
    local cur = currentFarmTarget[pid]
    if cur and cur.kind == "camp" and cur.camp and U.Dist2D(bLoc, cur.loc) < 350 and #neutrals == 0 then
        cur.camp.lastCleared = dt
        currentFarmTarget[pid] = nil
        cur = nil
    end

    -- 4. Pick best next farm spot and move there
    if not cur or (cur.kind == "lane" and U.Dist2D(bLoc, cur.loc) < 350 and #laneCreeps == 0) then
        cur = selectBestFarmSpot(bot)
        currentFarmTarget[pid] = cur
    end

    if cur and cur.loc then
        bot:Action_MoveToLocation(cur.loc)
    end
end
