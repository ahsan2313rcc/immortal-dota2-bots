--------------------------------------------------------------------------------
-- ImmortalAI: Dedicated Attack & Teamfight Mode (BOT_MODE_ATTACK)
-- Runs for ALL 128 heroes so bots decisively commit to winnable kills and
-- collapse together onto 5v5 teamfights in native BOT_MODE_ATTACK (which also
-- unlocks J.IsInTeamFight() and all 128 BotLib/hero_*.lua ultimates & combos!).
--------------------------------------------------------------------------------

local bot = GetBot()
local botName = bot:GetUnitName()
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end

local Utils = require(GetScriptDirectory() .. '/FunLib/utils')
local J     = require(GetScriptDirectory() .. '/FunLib/jmz_func')
local okCMM, CMM = pcall(require, GetScriptDirectory() .. '/ImmortalAI/combat_modes')
if not okCMM then CMM = nil end

local local_mode_attack_generic = nil
if Utils.BuggyHeroesDueToValveTooLazy[botName] then
	local_mode_attack_generic = dofile(GetScriptDirectory() .. '/FunLib/override_generic/mode_attack_generic')
end

local activePlan = nil

function OnStart()
	if local_mode_attack_generic and local_mode_attack_generic.OnStart then
		pcall(local_mode_attack_generic.OnStart)
	end
end

function OnEnd()
	activePlan = nil
	if local_mode_attack_generic and local_mode_attack_generic.OnEnd then
		pcall(local_mode_attack_generic.OnEnd)
	end
end

function GetDesire()
	if not bot:IsAlive() or bot:IsInvulnerable() or bot:IsIllusion() then
		activePlan = nil
		return BOT_MODE_DESIRE_NONE
	end

	activePlan = nil
	if CMM and CMM.EvaluateAttackOrTeamfight then
		local ok, desire, plan = pcall(CMM.EvaluateAttackOrTeamfight, bot, J.IsInLaningPhase(), J.GetPosition(bot))
		if ok and type(desire) == "number" and desire > 0 and plan then
			activePlan = plan
			if plan.target and J.IsValidHero(plan.target) then
				bot:SetTarget(plan.target)
			end
			return desire
		end
	end

	if local_mode_attack_generic and local_mode_attack_generic.GetDesire then
		return local_mode_attack_generic.GetDesire()
	end

	return BOT_MODE_DESIRE_NONE
end

function Think()
	if J.CanNotUseAction(bot) then return end

	if activePlan and CMM and CMM.ExecuteAttackOrTeamfight then
		local ok, handled = pcall(CMM.ExecuteAttackOrTeamfight, bot, activePlan)
		if ok and handled then return end
	end

	if local_mode_attack_generic and local_mode_attack_generic.Think then
		return local_mode_attack_generic.Think()
	end
end