--------------------------------------------------------------------------------
-- OpenSF Master: Smart 1v1 + 5v5 Hero Selection & Lane Assignment
--   - 1v1 Lobby (1 player): Picks Shadow Fiend (`npc_dota_hero_nevermore`) -> LANE_MID
--   - 5v5 Lobby (>1 player): Picks Shadow Fiend for Mid bot slot + balanced teammates!
--------------------------------------------------------------------------------

local FIVE_V_FIVE_ROSTER = {
    "npc_dota_hero_nevermore",        -- Slot 1 (Mid): OpenSF Master!
    "npc_dota_hero_sven",             -- Pos 1 Carry
    "npc_dota_hero_tidehunter",       -- Pos 3 Offlane Frontline (Ravage + Requiem synergy!)
    "npc_dota_hero_lion",             -- Pos 4 Disable Support
    "npc_dota_hero_crystal_maiden",   -- Pos 5 Aura Support (mana regen for SF Razes!)
}

local FIVE_V_FIVE_LANES_RAD = {
    LANE_MID, LANE_BOT, LANE_TOP, LANE_TOP, LANE_BOT,
}
local FIVE_V_FIVE_LANES_DIR = {
    LANE_MID, LANE_TOP, LANE_BOT, LANE_BOT, LANE_TOP,
}

function Think()
    local ids = GetTeamPlayers(GetTeam())
    if not ids then return end

    if #ids <= 1 then
        for _, id in pairs(ids) do
            if IsPlayerBot(id) then
                SelectHero(id, "npc_dota_hero_nevermore")
            end
        end
        return
    end

    -- 5v5 Multi-Hero Lobby: pick Shadow Fiend for the first bot slot, complementary heroes for the rest!
    local pickIdx = 1
    for _, id in pairs(ids) do
        if IsPlayerBot(id) then
            local hero = FIVE_V_FIVE_ROSTER[pickIdx] or "npc_dota_hero_nevermore"
            SelectHero(id, hero)
            pickIdx = pickIdx + 1
        end
    end
end

function UpdateLaneAssignments()
    local lanes = {}
    local team = GetTeam()
    local ids = GetTeamPlayers(team)
    if not ids then return lanes end

    if #ids <= 1 then
        for _, id in pairs(ids) do
            lanes[id] = LANE_MID
        end
        return lanes
    end

    local map = (team == TEAM_RADIANT) and FIVE_V_FIVE_LANES_RAD or FIVE_V_FIVE_LANES_DIR
    local idx = 1
    for _, id in pairs(ids) do
        lanes[id] = map[idx] or LANE_MID
        idx = idx + 1
    end
    return lanes
end
