local P = require(GetScriptDirectory() .. "/core/mode_push")
function GetDesire() return P.GetDesire(LANE_TOP) end
function Think() P.Think(LANE_TOP) end
