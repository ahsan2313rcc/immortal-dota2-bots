--------------------------------------------------------------------------------
-- ImmortalAI: Hero Selection & Balanced Competitive Drafting
-- Entry point loaded directly by Dota 2 Bot Engine (`hero_selection.lua`).
-- Battle-tested against OpenHyperAI & Valve VScript rules:
--   * Cross-platform package.path + GetScriptDirectory shim (Windows/Mac/Linux)
--   * Respects IsPlayerInHeroSelectionControl(pid) so ban phase never blacklists
--   * Only calls IsCMBannedHero in Captain's Mode / Reverse CM
--   * Uses pairs(GetTeamPlayers(...)) + 1-indexed UpdateLaneAssignments [1..5]
--   * Supports All Pick, Ranked All Pick, Turbo, Mid Only, 1v1 Mid, Captain's Mode
--------------------------------------------------------------------------------

if GetScriptDirectory == nil then
    GetScriptDirectory = function() return "bots" end
end
if package and package.path then
    local sp = GetScriptDirectory()
    if sp and not string.find(package.path, sp, 1, true) then
        package.path = package.path .. ";" .. sp .. "/?.lua;" .. sp .. "/?/init.lua"
    end
end

if GAMEMODE_MO     == nil then GAMEMODE_MO     = 11 end
if GAMEMODE_1V1MID == nil then GAMEMODE_1V1MID = 21 end
if GAMEMODE_TURBO  == nil then GAMEMODE_TURBO  = 23 end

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

local controlStartTime = nil
local controlTicks = 0
local bannerPrinted = false
local pickAttempts = {}   -- [pid] = { lastHero = string, lastTime = number, tick = number }
local failedHeroes = {}   -- [heroName] = true
local failedCount = 0

local function getClock()
    if GameTime then
        return GameTime()
    end
    return 0
end

local function isCMMode(gameMode)
    return gameMode == GAMEMODE_CM
        or (GAMEMODE_REVERSE_CM and gameMode == GAMEMODE_REVERSE_CM)
end

local function isHeroAlreadyTaken(heroName, gameMode)
    if failedHeroes[heroName] then
        return true
    end
    -- Newest hero Bex & Bogg is not enabled in Captain's Mode yet
    if isCMMode(gameMode) and heroName == "npc_dota_hero_bex" then
        return true
    end
    local teams = { TEAM_RADIANT, TEAM_DIRE }
    for ti = 1, #teams do
        local players = GetTeamPlayers(teams[ti]) or {}
        for _, pid in pairs(players) do
            if GetSelectedHeroName(pid) == heroName then
                return true
            end
        end
    end
    -- IMPORTANT: Only query IsCMBannedHero in Captain's Mode (Valve engine safety)
    if isCMMode(gameMode) and IsCMBannedHero and IsCMBannedHero(heroName) then
        return true
    end
    return false
end

local function countTeamStunsAndInit(team)
    local players = GetTeamPlayers(team) or {}
    local stuns, inits = 0, 0
    for _, pid in pairs(players) do
        local hn = GetSelectedHeroName(pid)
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

    -- Fallback: scan entire 128-hero database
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
    for _, pid in pairs(players) do
        local hn = GetSelectedHeroName(pid)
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

    if slotIndex >= 1 and slotIndex <= 5 and not takenRoles[slotIndex] then
        return slotIndex
    end
    for r = 1, 5 do
        if not takenRoles[r] then
            return r
        end
    end
    return math.max(1, math.min(5, slotIndex))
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

local function thinkCaptainsMode(team, gameMode)
    local pickState = GetHeroPickState and GetHeroPickState() or nil
    if pickState == HEROPICK_STATE_CM_CAPTAINPICK then
        local players = GetTeamPlayers(team) or {}
        for _, pid in pairs(players) do
            if IsPlayerBot(pid) then
                SetCMCaptain(pid)
                return
            end
        end
    elseif IsInCMBanPhase and IsInCMBanPhase() then
        for i = 1, #CM_PRIORITY_BANS do
            local b = CM_PRIORITY_BANS[i]
            if not isHeroAlreadyTaken(b, gameMode) then
                CMBanHero(b)
                return
            end
        end
    elseif IsInCMPickPhase and IsInCMPickPhase() then
        local role = determineNeededRoleForSlot(team, RandomInt and RandomInt(1, 5) or 1)
        local hero = pickBestHeroForRole(team, role, gameMode)
        CMPickHero(hero)
    elseif pickState == HEROPICK_STATE_CM_PICK then
        local players = GetTeamPlayers(team) or {}
        for _, pid in pairs(players) do
            local current = GetSelectedHeroName(pid)
            local inControl = (not IsPlayerInHeroSelectionControl) or IsPlayerInHeroSelectionControl(pid)
            if IsPlayerBot(pid) and inControl and (current == nil or current == "") then
                for heroName, _ in pairs(H.HEROES) do
                    if IsCMPickedHero and IsCMPickedHero(team, heroName)
                        and not isHeroAlreadyTaken(heroName, gameMode) then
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
    local slotList = {}
    for _, pid in pairs(players) do
        table.insert(slotList, pid)
    end

    local assigned = {}   -- [slotIndex] = role 1..5
    local usedRoles = {}
    local pairsList = {}

    for i = 1, #slotList do
        local pid = slotList[i]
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

    for i = 1, #slotList do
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

    return assigned, #slotList
end

--------------------------------------------------------------------------------
-- Dota 2 Engine Callbacks
--------------------------------------------------------------------------------
function Think()
    local team = GetTeam()
    if not bannerPrinted then
        bannerPrinted = true
        if print then
            print("[ImmortalAI] Loaded " .. tostring(C.VERSION) .. " (team=" .. tostring(team) .. ")")
        end
    end

    local gameMode = GetGameMode and GetGameMode() or GAMEMODE_AP
    if isCMMode(gameMode) then
        thinkCaptainsMode(team, gameMode)
        return
    end

    local now = getClock()
    local players = GetTeamPlayers(team) or {}

    -- Check if any unpicked bot actually has Hero Selection Control right now.
    -- In All Pick / Turbo, Think() fires during the Banning Phase BEFORE bots get control!
    local anyInControl = false
    for _, pid in pairs(players) do
        if IsPlayerBot(pid) then
            local current = GetSelectedHeroName(pid)
            if current == nil or current == "" then
                local inControl = (not IsPlayerInHeroSelectionControl) or IsPlayerInHeroSelectionControl(pid)
                if inControl then
                    anyInControl = true
                    break
                end
            end
        end
    end

    if not anyInControl then
        return
    end

    -- Anchor stagger timer to the exact moment Hero Selection Control begins
    if controlStartTime == nil then
        controlStartTime = now
    end
    controlTicks = controlTicks + 1
    local elapsed = now - controlStartTime

    local slotIdx = 0
    for _, pid in pairs(players) do
        slotIdx = slotIdx + 1
        if IsPlayerBot(pid) then
            local current = GetSelectedHeroName(pid)
            local inControl = (not IsPlayerInHeroSelectionControl) or IsPlayerInHeroSelectionControl(pid)
            if inControl and (current == nil or current == "") then
                -- Stagger picks cleanly (0.5s apart) with frame-counter fallback if clock is paused
                local stagger = (slotIdx - 1) * 0.5
                if elapsed >= stagger or controlTicks >= (slotIdx - 1) * 15 + 1 then
                    local attempt = pickAttempts[pid]
                    if attempt then
                        -- Wait 1.5s (or 45 control ticks) before blacklisting a rejected hero
                        if (now - attempt.lastTime) < 1.5 and (controlTicks - attempt.tick) < 45 then
                            -- Still waiting for engine confirmation
                        else
                            if attempt.lastHero and not failedHeroes[attempt.lastHero] then
                                failedHeroes[attempt.lastHero] = true
                                failedCount = failedCount + 1
                                if failedCount > 25 then
                                    failedHeroes = {}
                                    failedCount = 0
                                end
                            end
                            local role = (gameMode == GAMEMODE_1V1MID or gameMode == GAMEMODE_MO) and C.ROLE_MID
                                or determineNeededRoleForSlot(team, slotIdx)
                            local chosen = pickBestHeroForRole(team, role, gameMode)
                            pickAttempts[pid] = { lastHero = chosen, lastTime = now, tick = controlTicks }
                            SelectHero(pid, chosen)
                            return
                        end
                    else
                        local role = (gameMode == GAMEMODE_1V1MID or gameMode == GAMEMODE_MO) and C.ROLE_MID
                            or determineNeededRoleForSlot(team, slotIdx)
                        local chosen = pickBestHeroForRole(team, role, gameMode)
                        pickAttempts[pid] = { lastHero = chosen, lastTime = now, tick = controlTicks }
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
    local gameMode = GetGameMode and GetGameMode() or GAMEMODE_AP

    if gameMode == GAMEMODE_1V1MID or gameMode == GAMEMODE_MO then
        return {
            [1] = LANE_MID,
            [2] = LANE_MID,
            [3] = LANE_MID,
            [4] = LANE_MID,
            [5] = LANE_MID,
        }
    end

    local players = GetTeamPlayers(team) or {}
    local slotRoles, count = computeSlotRoles(team, players)
    if count == 0 then
        return {
            [1] = getRoleLane(team, C.ROLE_CARRY),
            [2] = getRoleLane(team, C.ROLE_MID),
            [3] = getRoleLane(team, C.ROLE_OFFLANE),
            [4] = getRoleLane(team, C.ROLE_ROAM),
            [5] = getRoleLane(team, C.ROLE_SUPPORT),
        }
    end

    local lanes = {}
    for i = 1, count do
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
