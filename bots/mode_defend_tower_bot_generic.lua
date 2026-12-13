local D = require(GetScriptDirectory() .. "/core/mode_defend")
function GetDesire() return D.GetDesire(LANE_BOT) end
function Think() D.Think(LANE_BOT) end
