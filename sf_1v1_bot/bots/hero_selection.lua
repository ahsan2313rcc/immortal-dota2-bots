--------------------------------------------------------------------------------
-- OpenSF 1v1: Hero Selection & Mid-Lane Assignment (Standard 1v1 SF Mid)
-- Picks Shadow Fiend (npc_dota_hero_nevermore) for bot slots and assigns LANE_MID.
--------------------------------------------------------------------------------

function Think()
    local ids = GetTeamPlayers(GetTeam())
    if not ids then return end
    for _, id in pairs(ids) do
        if IsPlayerBot(id) then
            SelectHero(id, "npc_dota_hero_nevermore")
        end
    end
end

function UpdateLaneAssignments()
    local lanes = {}
    local ids = GetTeamPlayers(GetTeam())
    if ids then
        for _, id in pairs(ids) do
            lanes[id] = LANE_MID
        end
    end
    return lanes
end
