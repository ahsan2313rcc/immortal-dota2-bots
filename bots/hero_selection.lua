--------------------------------------------------------------------------------
-- ImmortalAI: Hero Selection & Balanced Competitive Drafting
-- Entry point loaded directly by Dota 2 Bot Engine (`hero_selection.lua`).
-- Supports All Pick, Captain's Mode, Turbo, and 1v1 Mid with stun/initiation/
-- scaling balance and clean Immortal-style lane assignments.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local H = require(GetScriptDirectory() .. "/data/hero_db")
local R = require(GetScriptDirectory() .. "/core/roles")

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

local pickStaggerTimes = {}
local chatInstalled = false

-- Allow human players to override roles via chat during hero pick / pre-game
local function installChatListener()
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

local function isHeroAlreadyTaken(heroName)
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

local function pickBestHeroForRole(team, role)
    local pool = H.IMMORTAL_DRAFT_POOL[role] or H.IMMORTAL_DRAFT_POOL[3]
    local stuns, inits = countTeamStunsAndInit(team)

    local candidates = {}
    for i = 1, #pool do
        local heroName = pool[i]
        if not isHeroAlreadyTaken(heroName) then
            local score = H.GetRoleScore(heroName, role) + RandomInt(0, 14)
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

    -- Fallback: scan entire 126-hero database
    for heroName, _ in pairs(H.HEROES) do
        if not isHeroAlreadyTaken(heroName) then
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
            -- Find best unoccupied role for this already-picked hero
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

    -- Prefer lobby slot order if open (Slot 1 -> Pos 1, Slot 2 -> Pos 2, etc.)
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
    local pickState = GetHeroPickState()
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
            if not isHeroAlreadyTaken(b) then
                CMBanHero(b)
                return
            end
        end
    elseif IsInCMPickPhase and IsInCMPickPhase() then
        local role = determineNeededRoleForSlot(team, RandomInt(1, 5))
        local hero = pickBestHeroForRole(team, role)
        CMPickHero(hero)
    elseif pickState == HEROPICK_STATE_CM_PICK then
        local players = GetTeamPlayers(team) or {}
        for i = 1, #players do
            local pid = players[i]
            if IsPlayerBot(pid) and IsPlayerInHeroSelectionControl(pid)
                and GetSelectedHeroName(pid) == "" then
                for heroName, _ in pairs(H.HEROES) do
                    if IsCMPickedHero(team, heroName) and not isHeroAlreadyTaken(heroName) then
                        SelectHero(pid, heroName)
                        return
                    end
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Dota 2 Engine Callbacks
--------------------------------------------------------------------------------
function Think()
    installChatListener()
    local team = GetTeam()
    local gameMode = GetGameMode and GetGameMode() or GAMEMODE_AP

    if gameMode == GAMEMODE_CM then
        thinkCaptainsMode(team)
        return
    end

    local players = GetTeamPlayers(team) or {}
    local gt = GameTime()

    for i = 1, #players do
        local pid = players[i]
        if IsPlayerBot(pid) and IsPlayerInHeroSelectionControl(pid) then
            local current = GetSelectedHeroName(pid)
            if current == nil or current == "" then
                -- Stagger picks slightly (like real players, 1-6 seconds)
                if not pickStaggerTimes[pid] then
                    pickStaggerTimes[pid] = 1.0 + (i - 1) * 1.1
                end
                if gt >= pickStaggerTimes[pid] then
                    local role = (gameMode == GAMEMODE_1V1MID) and C.ROLE_MID
                        or determineNeededRoleForSlot(team, i)
                    local chosen = pickBestHeroForRole(team, role)
                    SelectHero(pid, chosen)
                    return
                end
            end
        end
    end
end

function UpdateLaneAssignments()
    return R.BuildLaneAssignments(GetTeam())
end

function GetBotNames()
    if GetTeam() == TEAM_RADIANT then
        return BOT_NAMES_RADIANT
    end
    return BOT_NAMES_DIRE
end
