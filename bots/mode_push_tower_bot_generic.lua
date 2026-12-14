local Push = require( GetScriptDirectory()..'/FunLib/aba_push')
local J    = require( GetScriptDirectory()..'/FunLib/jmz_func')
local okMS, MS = pcall(require, GetScriptDirectory()..'/ImmortalAI/macro_strategy')
if not okMS then MS = nil end
local okH, H = pcall(require, GetScriptDirectory()..'/ImmortalAI/helpers')
if not okH then H = nil end

local bot = GetBot()
local botName = bot:GetUnitName()
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end
if bot.PushLaneDesire == nil then bot.PushLaneDesire = {0, 0, 0} end

function GetDesire()
    local base = Push.GetPushDesire(bot, LANE_BOT)
    if MS and MS.AdjustPushDesire then
        local ok, adj = pcall(MS.AdjustPushDesire, bot, LANE_BOT, base, J.GetPosition(bot))
        if ok and type(adj) == "number" then base = adj end
    end
    if H and H.StickyDesire and base > 0 then
        local okS, stRes = pcall(H.StickyDesire, bot, "push", base, 2.5)
        if okS and type(stRes) == "number" then base = stRes end
    end
    bot.PushLaneDesire[LANE_BOT] = base
    return base
end
function Think() Push.PushThink(bot, LANE_BOT) end
