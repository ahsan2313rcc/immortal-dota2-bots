local P = require(GetScriptDirectory() .. "/core/mode_push")
function GetDesire() return P.GetDesire(LANE_MID) end
function Think() P.Think(LANE_MID) end
