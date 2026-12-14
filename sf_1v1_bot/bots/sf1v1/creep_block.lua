--------------------------------------------------------------------------------
-- OpenSF 1v1: OpenAI-Style Mid-Lane Creep Blocker (Wave 1 Equilibrium Control)
--
-- Pre-positions at our T3/T2 ramp before 0:00, intercepts the leading mid lane
-- creep along the mid-lane axis toward the enemy T1, weaves tightly in front of
-- whichever melee creep tries to pass, and releases right before our T1 tower
-- range so the wave settles on OUR high-ground hill (25% uphill miss for enemy!).
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local CB = {}

local blockDone = false

function CB.ResetForTest()
    blockDone = false
end

-- Returns (handled: bool, tag: string|nil)
function CB.Execute(bot)
    if blockDone or not M.IsValid(bot) then return false, nil end

    local now = M.Now()
    -- Only block the initial wave (pre-game staging until ~0:24 when waves meet!)
    if now > 26.0 then
        blockDone = true
        return false, nil
    end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local bLoc = bot:GetLocation()
    local ownT1Loc = C.MID_T1[team]
    local enemyT1Loc = C.MID_T1[enemyTeam]
    local startLoc = C.BLOCK_START[team]

    -- Stop blocking immediately if enemy creeps or enemy hero are already in sight!
    local eCreeps = bot:GetNearbyLaneCreeps(1100, true) or {}
    local eHeroes = bot:GetNearbyHeroes(1100, true, BOT_MODE_NONE) or {}
    if #eCreeps > 0 or #eHeroes > 0 then
        blockDone = true
        return false, nil
    end

    -- Before 0:00 horn (or while creeps haven't reached staging spot), pre-position cleanly!
    local allyCreeps = bot:GetNearbyLaneCreeps(1200, false) or {}
    if now < 0.0 or #allyCreeps == 0 then
        if M.Dist2D(bLoc, startLoc) > 60 then
            bot:Action_MoveToLocation(startLoc)
            return true, "creep_block_stage"
        end
        -- Face toward enemy mid lane ready to block at 0:00!
        bot:Action_MoveToLocation(M.PointTowards(startLoc, enemyT1Loc, 35))
        return true, "creep_block_wait"
    end

    -- Find the LEADING melee creep (closest to enemy T1!) — prioritize melee over ranged
    -- so the ranged creep stays behind melee creeps, OR let ranged go slightly only if needed!
    local leadCreep = nil
    local bestDistToEnemy = 999999
    for i = 1, #allyCreeps do
        local c = allyCreeps[i]
        if M.IsValid(c) then
            local name = (c.GetUnitName and c:GetUnitName()) or ""
            local isRanged = string.find(name, "ranged") ~= nil
            local d = M.Dist2D(c:GetLocation(), enemyT1Loc)
            -- Slight penalty to ranged creep so we always body-block the front melee wave!
            local scoreDist = d + (isRanged and 180 or 0)
            if scoreDist < bestDistToEnemy then
                bestDistToEnemy = scoreDist
                leadCreep = c
            end
        end
    end

    if not leadCreep then
        return false, nil
    end

    local cLoc = leadCreep:GetLocation()
    local distLeadToOwnT1 = M.Dist2D(cLoc, ownT1Loc)
    local distLeadToEnemyT1 = M.Dist2D(cLoc, enemyT1Loc)
    local distOwnT1ToEnemyT1 = M.Dist2D(ownT1Loc, enemyT1Loc)

    -- Release block once lead creep reaches our T1 high-ground threshold so tower NEVER hits enemy creeps!
    if distLeadToEnemyT1 <= (distOwnT1ToEnemyT1 - C.BLOCK_STOP_DIST_TO_T1) or distLeadToOwnT1 <= C.BLOCK_STOP_DIST_TO_T1 then
        blockDone = true
        return false, nil
    end

    -- Compute tight intercept point directly in front of the lead creep's predicted heading!
    local cPred = M.PredictLocation(leadCreep, 0.22) or cLoc
    local blockSpot = M.PointTowards(cPred, enemyT1Loc, 92)
    local distBotToLead = M.Dist2D(bLoc, cLoc)

    -- If we are ALREADY squarely in front of the lead creep (65..120u ahead), brief stop-tap!
    local botCloserToEnemy = M.Dist2D(bLoc, enemyT1Loc) < distLeadToEnemyT1
    if botCloserToEnemy and distBotToLead >= 65 and distBotToLead <= 115
        and M.Dist2D(bLoc, blockSpot) <= 45 then
        -- Micro-zig-zag stop forces the creep AI to re-path around SF, shaving massive speed!
        if bot.Action_ClearActions then
            bot:Action_ClearActions(true)
        end
        bot:Action_MoveToLocation(M.PointTowards(bLoc, enemyT1Loc, 22))
        return true, "creep_block_body_stop"
    end

    bot:Action_MoveToLocation(blockSpot)
    return true, "creep_block_intercept"
end

return CB
