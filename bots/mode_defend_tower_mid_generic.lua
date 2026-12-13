local D = require(GetScriptDirectory() .. "/core/mode_defend")
function GetDesire() return D.GetDesire(LANE_MID) end
function Think() D.Think(LANE_MID) end
