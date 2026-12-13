--------------------------------------------------------------------------------
-- ImmortalAI: Deterministic Role Assignment & Enemy Lineup Threat Analyzer
-- Assigns Pos 1-5 uniquely per team, respects human players, supports chat
-- role swaps (!pos 1..5), and computes enemy threat flags for counter-buys.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local H = require(GetScriptDirectory() .. "/data/hero_db")
local M = require(GetScriptDirectory() .. "/core/map_data")

local R = {}

-- Per-team cached role map: roleMap[team][playerID] = 1..5
local roleCache = {}
local chatRoleOverrides = {}
local lastComputeTime = {}
local chatInstalled = false

local function ensureChatListener()
    if chatInstalled or not InstallChatCallback then return end
    chatInstalled = true
    InstallChatCallback(function(t)
        if not t or not t.string or not t.player_id then return end
        local msg = string.lower(t.string)
        local posStr = string.match(msg, "^!pos%s*([1-5])")
        if posStr then
            R.SetChatRoleOverride(t.player_id, tonumber(posStr))
        end
    end)
end

function R.SetChatRoleOverride(playerID, role)
    if role >= 1 and role <= 5 then
        chatRoleOverrides[playerID] = role
        lastComputeTime = {} -- force recompute
    end
end

-- Assigns optimal Pos 1..5 to a team's 5 players using greedy max-affinity matching
function R.ComputeTeamRoles(team)
    ensureChatListener()
    local now = GameTime and GameTime() or 0
    if roleCache[team] and lastComputeTime[team] and (now - lastComputeTime[team]) < 5.0 then
        return roleCache[team]
    end

    local players = GetTeamPlayers(team) or {}
    local assigned = {}
    local usedRoles = {}

    -- Step 1: Honor explicit chat overrides first
    for i = 1, #players do
        local pid = players[i]
        local ov = chatRoleOverrides[pid]
        if ov and not usedRoles[ov] then
            assigned[pid] = ov
            usedRoles[ov] = true
        end
    end

    -- Step 2: Score every unassigned (player, role) pair and match highest affinity
    local pairsList = {}
    for i = 1, #players do
        local pid = players[i]
        if not assigned[pid] then
            local heroName = GetSelectedHeroName(pid)
            for role = 1, 5 do
                if not usedRoles[role] then
                    local score = H.GetRoleScore(heroName, role)
                    -- Small tie-breaker favoring lobby slot order (Slot 1->Pos 1 ... Slot 5->Pos 5)
                    if i == role then
                        score = score + 6
                    end
                    -- Human players get slight preference for their hero's top role
                    if not IsPlayerBot(pid) then
                        score = score + 4
                    end
                    table.insert(pairsList, { pid = pid, role = role, score = score })
                end
            end
        end
    end

    table.sort(pairsList, function(a, b) return a.score > b.score end)

    for i = 1, #pairsList do
        local p = pairsList[i]
        if not assigned[p.pid] and not usedRoles[p.role] then
            assigned[p.pid] = p.role
            usedRoles[p.role] = true
        end
    end

    -- Fallback for any leftover player
    for i = 1, #players do
        local pid = players[i]
        if not assigned[pid] then
            for role = 1, 5 do
                if not usedRoles[role] then
                    assigned[pid] = role
                    usedRoles[role] = true
                    break
                end
            end
            if not assigned[pid] then
                assigned[pid] = math.min(5, i)
            end
        end
    end

    roleCache[team] = assigned
    lastComputeTime[team] = now
    return assigned
end

function R.GetBotRole(bot)
    if not bot then return C.ROLE_OFFLANE end
    local team = bot:GetTeam()
    local pid = bot:GetPlayerID()
    local roles = R.ComputeTeamRoles(team)
    return roles[pid] or C.ROLE_OFFLANE
end

function R.GetPlayerRole(team, pid)
    local roles = R.ComputeTeamRoles(team)
    return roles[pid] or C.ROLE_OFFLANE
end

function R.IsCore(bot)
    local role = R.GetBotRole(bot)
    return role <= C.ROLE_OFFLANE
end

function R.IsSupport(bot)
    local role = R.GetBotRole(bot)
    return role >= C.ROLE_ROAM
end

function R.GetRoleLane(team, role)
    if role == C.ROLE_MID then
        return LANE_MID
    elseif role == C.ROLE_CARRY or role == C.ROLE_SUPPORT then
        return M.GetSafeLane(team)
    else
        return M.GetOffLane(team)
    end
end

-- Returns 1-indexed lane assignment table { [1]..[5] } expected by Dota 2 Bot API
function R.BuildLaneAssignments(team)
    local players = GetTeamPlayers(team) or {}
    local roles = R.ComputeTeamRoles(team)
    local lanes = {}

    if GetGameMode and GetGameMode() == GAMEMODE_1V1MID then
        for i = 1, math.max(5, #players) do
            lanes[i] = LANE_MID
        end
        return lanes
    end

    for i = 1, #players do
        local pid = players[i]
        local role = roles[pid] or i
        lanes[i] = R.GetRoleLane(team, role)
    end
    return lanes
end

--------------------------------------------------------------------------------
-- Enemy Lineup Threat Scanner (Drives Adaptive Counter-Itemization)
--------------------------------------------------------------------------------
function R.AnalyzeEnemyThreats(myTeam)
    local enemyTeam = (myTeam == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local enemyPlayers = GetTeamPlayers(enemyTeam) or {}

    local profile = {
        invisCount    = 0,
        evasionCount  = 0,
        regenCount    = 0,
        passiveCount  = 0,
        magicCount    = 0,
        stunCount     = 0,
        mobileCount   = 0,
        illusionCount = 0,
        pusherCount   = 0,
    }

    for i = 1, #enemyPlayers do
        local heroName = GetSelectedHeroName(enemyPlayers[i])
        if heroName and heroName ~= "" then
            if H.HasTag(heroName, "invis")    then profile.invisCount    = profile.invisCount + 1 end
            if H.HasTag(heroName, "evasion")  then profile.evasionCount  = profile.evasionCount + 1 end
            if H.HasTag(heroName, "regen")    then profile.regenCount    = profile.regenCount + 1 end
            if H.HasTag(heroName, "passive")  then profile.passiveCount  = profile.passiveCount + 1 end
            if H.HasTag(heroName, "magic")    then profile.magicCount    = profile.magicCount + 1 end
            if H.HasTag(heroName, "stun")     then profile.stunCount     = profile.stunCount + 1 end
            if H.HasTag(heroName, "mobile")   then profile.mobileCount   = profile.mobileCount + 1 end
            if H.HasTag(heroName, "illusion") then profile.illusionCount = profile.illusionCount + 1 end
            if H.HasTag(heroName, "pusher")   then profile.pusherCount   = profile.pusherCount + 1 end
        end
    end

    -- Also check visible enemy heroes for purchased invis/evasion items (Shadow Blade / Glimmer / Butterfly)
    if GetUnitList then
        local enemyHeroes = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #enemyHeroes do
            local eh = enemyHeroes[i]
            if eh and eh:IsAlive() and not eh:IsIllusion() then
                if eh:FindItemSlot("item_invis_sword") >= 0
                    or eh:FindItemSlot("item_silver_edge") >= 0
                    or eh:FindItemSlot("item_glimmer_cape") >= 0 then
                    profile.invisCount = profile.invisCount + 1
                end
                if eh:FindItemSlot("item_butterfly") >= 0
                    or eh:FindItemSlot("item_radiance") >= 0 then
                    profile.evasionCount = profile.evasionCount + 1
                end
            end
        end
    end

    return profile
end

return R
