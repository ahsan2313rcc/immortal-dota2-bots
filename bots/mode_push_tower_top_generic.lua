local Push = require( GetScriptDirectory()..'/FunLib/aba_push')
local okMS, MS = pcall(require, GetScriptDirectory()..'/ImmortalAI/macro_strategy')
if not okMS then MS = nil end

local bot = GetBot()
local botName = bot:GetUnitName()
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end
if bot.PushLaneDesire == nil then bot.PushLaneDesire = {0, 0, 0} end

function GetDesire()
    local base = Push.GetPushDesire(bot, LANE_TOP)
    if MS and MS.AdjustPushDesire then
        local ok, adj = pcall(MS.AdjustPushDesire, bot, LANE_TOP, base)
        if ok and type(adj) == "number" then base = adj end
    end
    bot.PushLaneDesire[LANE_TOP] = base
    return base
end
function Think() Push.PushThink(bot, LANE_TOP) end
