local Defend = require( GetScriptDirectory()..'/FunLib/aba_defend')
local J      = require( GetScriptDirectory()..'/FunLib/jmz_func')
local okTD, TD = pcall(require, GetScriptDirectory()..'/ImmortalAI/tower_defense')
if not okTD then TD = nil end

local bot = GetBot()
local botName = bot:GetUnitName()

if bot:IsInvulnerable() or not bot:IsHero() or not string.find(botName, "hero") or bot:IsIllusion() then
	return
end

local lastPlan = nil

function GetDesire()
	local base = Defend.GetDefendDesire(bot, LANE_BOT)
	if TD and TD.EvaluateDefense then
		local ok, adj, plan = pcall(TD.EvaluateDefense, bot, LANE_BOT, base, J.GetPosition(bot))
		if ok and type(adj) == "number" then
			lastPlan = plan
			return adj
		end
	end
	lastPlan = nil
	return base
end

function Think()
	if bot:IsCastingAbility() or bot:IsUsingAbility() or bot:IsChanneling() then return end
	if lastPlan and TD and TD.ExecuteDefense then
		local ok, handled = pcall(TD.ExecuteDefense, bot, LANE_BOT, lastPlan)
		if ok and handled then return end
	end
	Defend.DefendThink(bot, LANE_BOT)
end
