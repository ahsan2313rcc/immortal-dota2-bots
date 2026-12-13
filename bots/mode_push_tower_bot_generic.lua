local P = require(GetScriptDirectory() .. "/core/mode_push")
function GetDesire() return P.GetDesire(LANE_BOT) end
function Think() P.Think(LANE_BOT) end
