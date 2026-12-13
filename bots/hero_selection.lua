--------------------------------------------------------------------------------
-- ImmortalAI: Hero Selection & Balanced Competitive Drafting
-- Entry point loaded directly by Dota 2 Bot Engine (`hero_selection.lua`).
-- Intentionally self-contained (depends ONLY on constants + hero_db, never on
-- map_data/utils/Vector) so HeroSelectionScriptScope always loads cleanly.
-- Supports All Pick, Captain's Mode, Turbo, and 1v1 Mid with stun/initiation/
-- scaling balance, retry fallback, and 1-indexed lane assignments.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local H = require(GetScriptDirectory() .. "/data/hero_db")

local BOT_NAMES_RADIANT = {
    "Immortal.Carry",
    "Immortal.Mid",
    "Immortal.Offlane",
    "Immortal.Roam",
    "Immortal.Support",
}

local BOT_NAMES_DIRE = {
    "Nemesis.Carry",
    "Nemesis.Mid",
    "Nemesis.Offlane",
    "Nemesis.Roam",
    "Nemesis.Support",
}

local firstThinkTime = nil
local thinkCalls = 0
local bannerPrinted = false
local pickAttempts = {}   -- [pid] = { lastHero = string, lastTime = number, callCount = number }
local failedHeroes = {}   -- [heroName] = true (heroes rejected by engine/mode)

local function getClock()
    if RealTime then
        return RealTime()
    end
    if GameTime then
        return GameTime()
    end
    return 0
end

local function isHeroAlreadyTaken(heroName, gameMode)
    if failedHeroes[heroName] then
        return true
    end
    -- Newest hero Bex & Bogg is not enabled in Captain's Mode yet
    if gameMode == GAMEMODE_CM and heroName == "npc_dota_hero_bex" then
        return true
    end
    local teams = { TEAM_RADIANT, TEAM_DIRE }
    for ti = 1, #teams do
        local players = GetTeamPlayers(teams[ti]) or {}
        for i = 1, #players do
            if GetSelectedHeroName(players[i]) == heroName then
                return true
            end
        end
    end
    if IsCMBannedHero and IsCMBannedHero(heroName) then
        return true
    end
    return false
end

local function countTeamStunsAndInit(team)
    local players = GetTeamPlayers(team) or {}
    local stuns, inits = 0, 0
    for i = 1, #players do
        local hn = GetSelectedHeroName(players[i])
        if hn and hn ~= "" then
            if H.HasTag(hn, "stun") then stuns = stuns + 1 end
            if H.HasTag(hn, "init") then inits = inits + 1 end
        end
    end
    return stuns, inits
end

local function pickBestHeroForRole(team, role, gameMode)
    local pool = H.IMMORTAL_DRAFT_POOL[role] or H.IMMORTAL_DRAFT_POOL[3]
    local stuns, inits = countTeamStunsAndInit(team)

    local candidates = {}
    for i = 1, #pool do
        local heroName = pool[i]
        if not isHeroAlreadyTaken(heroName, gameMode) then
            local jitter = RandomInt and RandomInt(0, 14) or 0
            local score = H.GetRoleScore(heroName, role) + jitter
            -- Guarantee Immortal-level draft balance: at least 3 stuns & 1 initiator
            if stuns < 3 and H.HasTag(heroName, "stun") then
                score = score + 18
            end
            if inits < 1 and (role == 3 or role == 4) and H.HasTag(heroName, "init") then
                score = score + 22
            end
            table.insert(candidates, { name = heroName, score = score })
        end
    end

    if #candidates > 0 then
        table.sort(candidates, function(a, b) return a.score > b.score end)
        return candidates[1].name
    end

    -- Fallback: scan entire hero database
    for heroName, _ in pairs(H.HEROES) do
        if not isHeroAlreadyTaken(heroName, gameMode) then
            return heroName
        end
    end
    return "npc_dota_hero_sven"
end

local function determineNeededRoleForSlot(team, slotIndex)
    local players = GetTeamPlayers(team) or {}
    local takenRoles = {}
    for i = 1, #players do
        local hn = GetSelectedHeroName(players[i])
        if hn and hn ~= "" then
            local bestRole, bestScore = 1, -1
            for r = 1, 5 do
                if not takenRoles[r] then
                    local s = H.GetRoleScore(hn, r)
                    if s > bestScore then
                        bestScore = s
                        bestRole = r
                    end
                end
            end
            takenRoles[bestRole] = true
        end
    end

    if not takenRoles[slotIndex] then
        return slotIndex
    end
    for r = 1, 5 do
        if not takenRoles[r] then
            return r
        end
    end
    return slotIndex
end

--------------------------------------------------------------------------------
-- Captain's Mode Support
--------------------------------------------------------------------------------
local CM_PRIORITY_BANS = {
    "npc_dota_hero_tinker",
    "npc_dota_hero_broodmother",
    "npc_dota_hero_meepo",
    "npc_dota_hero_huskar",
    "npc_dota_hero_arc_warden",
    "npc_dota_hero_enigma",
    "npc_dota_hero_faceless_void",
    "npc_dota_hero_medusa",
    "npc_dota_hero_morphling",
    "npc_dota_hero_slark",
}

local function thinkCaptainsMode(team)
    local pickState = GetHeroPickState and GetHeroPickState() or nil
    if pickState == HEROPICK_STATE_CM_CAPTAINPICK then
        local players = GetTeamPlayers(team) or {}
        for i = 1, #players do
            if IsPlayerBot(players[i]) then
                SetCMCaptain(players[i])
                return
            end
        end
    elseif IsInCMBanPhase and IsInCMBanPhase() then
        for i = 1, #CM_PRIORITY_BANS do
            local b = CM_PRIORITY_BANS[i]
            if not isHeroAlreadyTaken(b, GAMEMODE_CM) then
                CMBanHero(b)
                return
            end
        end
    elseif IsInCMPickPhase and IsInCMPickPhase() then
        local role = determineNeededRoleForSlot(team, RandomInt and RandomInt(1, 5) or 1)
        local hero = pickBestHeroForRole(team, role, GAMEMODE_CM)
        CMPickHero(hero)
    elseif pickState == HEROPICK_STATE_CM_PICK then
        local players = GetTeamPlayers(team) or {}
        for i = 1, #players do
            local pid = players[i]
            local current = GetSelectedHeroName(pid)
            if IsPlayerBot(pid) and (current == nil or current == "") then
                for heroName, _ in pairs(H.HEROES) do
                    if IsCMPickedHero(team, heroName) and not isHeroAlreadyTaken(heroName, GAMEMODE_CM) then
                        SelectHero(pid, heroName)
                        return
                    end
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Role-to-Lane Helper (Self-contained for 1-indexed UpdateLaneAssignments)
--------------------------------------------------------------------------------
local function getRoleLane(team, role)
    if role == C.ROLE_MID then
        return LANE_MID
    elseif role == C.ROLE_CARRY or role == C.ROLE_SUPPORT then
        return (team == TEAM_RADIANT) and LANE_BOT or LANE_TOP
    else
        return (team == TEAM_RADIANT) and LANE_TOP or LANE_BOT
    end
end

local function computeSlotRoles(team, players)
    local assigned = {}   -- [slotIndex] = role 1..5
    local usedRoles = {}
    local pairsList = {}

    for i = 1, #players do
        local pid = players[i]
        local heroName = GetSelectedHeroName(pid)
        for role = 1, 5 do
            local score = H.GetRoleScore(heroName, role)
            if i == role then
                score = score + 6
            end
            if IsPlayerBot and not IsPlayerBot(pid) then
                score = score + 4
            end
            table.insert(pairsList, { slot = i, role = role, score = score })
        end
    end

    table.sort(pairsList, function(a, b) return a.score > b.score end)

    for k = 1, #pairsList do
        local p = pairsList[k]
        if not assigned[p.slot] and not usedRoles[p.role] then
            assigned[p.slot] = p.role
            usedRoles[p.role] = true
        end
    end

    for i = 1, #players do
        if not assigned[i] then
            for role = 1, 5 do
                if not usedRoles[role] then
                    assigned[i] = role
                    usedRoles[role] = true
                    break
                end
            end
            if not assigned[i] then
                assigned[i] = math.min(5, i)
            end
        end
    end

    return assigned
end

--------------------------------------------------------------------------------
-- Dota 2 Engine Callbacks
--------------------------------------------------------------------------------
function Think()
    local now = getClock()
    thinkCalls = thinkCalls + 1
    if firstThinkTime == nil then
        firstThinkTime = now
    end
    if not bannerPrinted then
        bannerPrinted = true
        if print then
            print("[ImmortalAI] Loaded " .. tostring(C.VERSION) .. " (team=" .. tostring(GetTeam()) .. ")")
        end
    end

    local team = GetTeam()
    local gameMode = GetGameMode and GetGameMode() or GAMEMODE_AP

    if gameMode == GAMEMODE_CM then
        thinkCaptainsMode(team)
        return
    end

    local players = GetTeamPlayers(team) or {}
    local elapsed = now - firstThinkTime

    for i = 1, #players do
        local pid = players[i]
        if IsPlayerBot(pid) then
            local current = GetSelectedHeroName(pid)
            if current == nil or current == "" then
                -- Anchor stagger relative to firstThinkTime OR frame count (works even if GameTime() < 0 or frozen)
                local stagger = (i - 1) * 0.6
                if elapsed >= stagger or thinkCalls >= (i - 1) * 15 + 1 then
                    local attempt = pickAttempts[pid]
                    if attempt then
                        -- Wait 1.2s (or 35 ticks) for SelectHero to register; if still empty, blacklist & retry
                        if (now - attempt.lastTime) < 1.2 and (thinkCalls - attempt.callCount) < 35 then
                            -- Still waiting for engine confirmation
                        else
                            if attempt.lastHero then
                                failedHeroes[attempt.lastHero] = true
                            end
                            local role = (gameMode == GAMEMODE_1V1MID) and C.ROLE_MID
                                or determineNeededRoleForSlot(team, i)
                            local chosen = pickBestHeroForRole(team, role, gameMode)
                            pickAttempts[pid] = { lastHero = chosen, lastTime = now, callCount = thinkCalls }
                            SelectHero(pid, chosen)
                            return
                        end
                    else
                        local role = (gameMode == GAMEMODE_1V1MID) and C.ROLE_MID
                            or determineNeededRoleForSlot(team, i)
                        local chosen = pickBestHeroForRole(team, role, gameMode)
                        pickAttempts[pid] = { lastHero = chosen, lastTime = now, callCount = thinkCalls }
                        SelectHero(pid, chosen)
                        return
                    end
                end
            end
        end
    end
end

-- Dota 2 Bot API expects a 1-indexed table: { [1] = lane, ..., [5] = lane }
function UpdateLaneAssignments()
    local team = GetTeam()
    local players = GetTeamPlayers(team) or {}
    local lanes = {}

    if GetGameMode and GetGameMode() == GAMEMODE_1V1MID then
        for i = 1, math.max(5, #players) do
            lanes[i] = LANE_MID
        end
        return lanes
    end

    if #players == 0 then
        -- Safe default 1-indexed assignment before players populate
        return {
            [1] = getRoleLane(team, C.ROLE_CARRY),
            [2] = getRoleLane(team, C.ROLE_MID),
            [3] = getRoleLane(team, C.ROLE_OFFLANE),
            [4] = getRoleLane(team, C.ROLE_ROAM),
            [5] = getRoleLane(team, C.ROLE_SUPPORT),
        }
    end

    local slotRoles = computeSlotRoles(team, players)
    for i = 1, #players do
        lanes[i] = getRoleLane(team, slotRoles[i] or i)
    end
    return lanes
end

function GetBotNames()
    if GetTeam() == TEAM_RADIANT then
        return BOT_NAMES_RADIANT
    end
    return BOT_NAMES_DIRE
end
