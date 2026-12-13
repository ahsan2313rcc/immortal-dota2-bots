--------------------------------------------------------------------------------
-- ImmortalAI: Native Dota 2 Team Commander Desires (`team_desires.lua`)
-- Feeds coordinated macro push, defend, farm, roam, and Roshan desires into
-- Valve's Team Commander API from our shared TeamBrain blackboard.
--------------------------------------------------------------------------------

local TB = require(GetScriptDirectory() .. "/core/team_brain")

function UpdatePushLaneDesires()
    local st = TB.GetState(GetTeam())
    return {
        st.pushDesires[LANE_TOP] or 0.1,
        st.pushDesires[LANE_MID] or 0.1,
        st.pushDesires[LANE_BOT] or 0.1,
    }
end

function UpdateDefendLaneDesires()
    local st = TB.GetState(GetTeam())
    return {
        st.defendDesires[LANE_TOP] or 0.0,
        st.defendDesires[LANE_MID] or 0.0,
        st.defendDesires[LANE_BOT] or 0.0,
    }
end

function UpdateFarmLaneDesires()
    local st = TB.GetState(GetTeam())
    return {
        st.farmDesires[LANE_TOP] or 0.25,
        st.farmDesires[LANE_MID] or 0.25,
        st.farmDesires[LANE_BOT] or 0.25,
    }
end

function UpdateRoamDesire()
    local st = TB.GetState(GetTeam())
    return st.roamDesire or 0.0, st.roamTarget
end

function UpdateRoshanDesire()
    local st = TB.GetState(GetTeam())
    return st.roshanDesire or 0.0
end
