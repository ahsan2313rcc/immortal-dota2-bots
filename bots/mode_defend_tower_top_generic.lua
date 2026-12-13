local D = require(GetScriptDirectory() .. "/core/mode_defend")
function GetDesire() return D.GetDesire(LANE_TOP) end
function Think() D.Think(LANE_TOP) end
