local bot = GetBot()
local botName = bot:GetUnitName();
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end

local J = require( GetScriptDirectory()..'/FunLib/jmz_func' )
local Customize = require( GetScriptDirectory()..'/Customize/general' )
local okImmortalObj, ImmortalObj = pcall(require, GetScriptDirectory()..'/ImmortalAI/farming_and_objectives')
if not okImmortalObj then ImmortalObj = nil end

local killTime = 0.0
local shouldKillRoshan = false
local DoingRoshanMessage = DotaTime()

-- local rTwinGate = nil
-- local dTwinGate = nil
-- local rTwinGateLoc = Vector(5888, -7168, 256)
-- local dTwinGateLoc = Vector(6144, 7552, 256)

local sinceRoshAliveTime = 0
local roshTimeFlag = false
local initDPSFlag = false

local Roshan = nil
local fEmptyPitSeenSince = 0
local fEmptyPitUntil = -999
local fAggroSwapUntil = -999

local function refreshRoshanHandle()
	if Roshan ~= nil then
		if (not J.Utils.IsValidUnit(Roshan)) or (not Roshan:IsAlive()) then
			Roshan = nil
		end
	end
	if Roshan == nil then
		local nCreeps = bot:GetNearbyNeutralCreeps(1500) or {}
		for _, creepOrRoshan in pairs(nCreeps) do
			if J.Utils.IsValidUnit(creepOrRoshan) and creepOrRoshan:GetUnitName() == "npc_dota_roshan" then
				Roshan = creepOrRoshan
				fEmptyPitSeenSince = 0
				fEmptyPitUntil = -999
				break
			end
		end
	end
	return Roshan
end

local function findBestAegisCarrier(pitLoc)
	local bestHero = nil
	local bestPos = 99
	for _, h in pairs(GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}) do
		if J.IsValidHero(h) and h:IsAlive() and not h:IsIllusion()
		and GetUnitToLocationDistance(h, pitLoc) <= 1400
		and not J.HasItem(h, 'item_aegis')
		and (J.Utils.CountBackpackEmptySpace(h) > 0 or J.Item.GetEmptyInventoryAmount(h) > 0) then
			local pos = J.GetPosition(h)
			if pos < bestPos then
				bestPos = pos
				bestHero = h
			end
		end
	end
	return bestHero
end

function GetDesire()
	local res, hardVeto = GetDesireHelper()
	if (not hardVeto) and ImmortalObj and ImmortalObj.EvaluateRoshanDesire and J.IsRoshanAlive() then
		local okR, adj = pcall(ImmortalObj.EvaluateRoshanDesire, bot, res)
		if okR and type(adj) == "number" then res = adj end
	end
	if res > 0.6 then J.ModeAnnounce(bot, 'say_roshan', 30) end
	return res
end

function GetDesireHelper()
	if bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then
		return BOT_MODE_DESIRE_NONE, true
	end

	local roshLoc = J.GetCurrentRoshanLocation()
	refreshRoshanHandle()

	-- If we just verified the pit is empty, don't stand around inside an empty cave!
	if DotaTime() < fEmptyPitUntil and Roshan == nil then
		return BOT_MODE_DESIRE_NONE, true
	end

	-- Keep Aegis/Cheese pickup inside the pit right after Roshan dies!
	if GetUnitToLocationDistance(bot, roshLoc) <= 1200 and GetDroppedItemList then
		for _, d in pairs(GetDroppedItemList() or {}) do
			if d and d.item and (d.item:GetName() == 'item_aegis' or d.item:GetName() == 'item_cheese' or d.item:GetName() == 'item_refresher_shard')
			and GetUnitToLocationDistance(bot, d.location) <= 1000 then
				local carrier = findBestAegisCarrier(roshLoc)
				if carrier == bot then
					return 0.96, true
				end
			end
		end
	end

	-- 如果在打高地 就别撤退去干别的
	if J.Utils.IsTeamPushingSecondTierOrHighGround(bot) then
		return BOT_MODE_DESIRE_NONE, true
	end

	if J.GetEnemiesAroundAncient(bot, 3200) > 0 or J.GetHP(GetAncient(bot:GetTeam())) < 0.8 then
		return BOT_MODE_DESIRE_NONE, true
	end

	local nTeamFightLocation = J.GetTeamFightLocation(bot)
	if nTeamFightLocation ~= nil
	and GetUnitToLocationDistance(bot, roshLoc) < 1600
	and GetUnitToLocationDistance(bot, nTeamFightLocation) < 2000 then
		return BOT_MODE_DESIRE_NONE, true
	end

	local lEnemyHeroesAroundLoc = J.GetLastSeenEnemiesNearLoc(bot:GetLocation(), 1200)
	local nAlliesNearPit = J.GetAlliesNearLoc(roshLoc, 1100)
	if #lEnemyHeroesAroundLoc >= 2 then
		-- Only keep hitting Roshan if Roshan is almost dead (<22%) AND we clearly outnumber them!
		if not (J.Utils.IsValidUnit(Roshan) and (Roshan:GetHealth() / math.max(1, Roshan:GetMaxHealth())) < 0.22 and #nAlliesNearPit >= #lEnemyHeroesAroundLoc + 2) then
			return BOT_MODE_DESIRE_NONE, true
		end
	end

	-- If Roshan is already below 50% HP and uncontested, finish him cleanly (fixed fraction 0.5 -> 0.0!)
	if J.Utils.IsValidUnit(Roshan) then
		local roshHP = Roshan:GetHealth() / math.max(1, Roshan:GetMaxHealth())
		if roshHP < 0.55 and #lEnemyHeroesAroundLoc == 0 then
			return RemapValClamped(roshHP, 0.55, 0.0, 0.84, 0.96), true
		end
	end

	local aliveAlly = J.GetNumOfAliveHeroes(false)
	local aliveEnemy = J.GetNumOfAliveHeroes(true)
	local hasSameOrMoreHero = aliveAlly >= aliveEnemy

	if not hasSameOrMoreHero then
		return BOT_MODE_DESIRE_NONE, true
	end

	local nCoreWithNoEmptySlot = 0
	local aliveHeroesList = {}
	for _, h in pairs(GetUnitList(UNIT_LIST_ALLIED_HEROES)) do
		if h:IsAlive() then
			if J.Utils.CountBackpackEmptySpace(h) <= 0 and J.IsCore(h) then
				nCoreWithNoEmptySlot = nCoreWithNoEmptySlot + 1
			end
			if nCoreWithNoEmptySlot >= 2 then
				return BOT_MODE_DESIRE_NONE, true
			end
			table.insert(aliveHeroesList, h)
		end
	end

	shouldKillRoshan = J.IsRoshanAlive()

	if shouldKillRoshan and not roshTimeFlag then
		sinceRoshAliveTime = DotaTime()
		roshTimeFlag = true
	elseif not shouldKillRoshan then
		sinceRoshAliveTime = 0
		roshTimeFlag = false
		return BOT_MODE_DESIRE_NONE, true
	end

	if J.HasEnoughDPSForRoshan(aliveHeroesList) then
		initDPSFlag = true
	end

	if J.IsRoshanCloseToChangingSides() then
		local botTarget = J.GetProperTarget(bot)
		if J.IsRoshan(botTarget) then
			return RemapValClamped(J.GetHP(botTarget), 1, 0, BOT_ACTION_DESIRE_NONE, BOT_ACTION_DESIRE_VERYHIGH), true
		end
		if not J.IsValid(botTarget) or not J.IsRoshan(botTarget) then
			return BOT_MODE_DESIRE_NONE, true
		end
	end

	local nEnemyHeroes = J.GetEnemiesNearLoc(bot:GetLocation(), 1300)
	if nEnemyHeroes ~= nil and #nEnemyHeroes > 0 then
		if not (J.Utils.IsValidUnit(Roshan) and (Roshan:GetHealth() / math.max(1, Roshan:GetMaxHealth())) < 0.25 and #nAlliesNearPit >= #nEnemyHeroes + 2) then
			return BOT_MODE_DESIRE_NONE, true
		end
	end

	if shouldKillRoshan and initDPSFlag then
		local human, humanPing = J.GetHumanPing()
		if human ~= nil and DotaTime() > 5.0 then
			if humanPing ~= nil
			and humanPing.normal_ping
			and GetUnitToLocationDistance(human, roshLoc) < 4500
			and J.GetDistance(humanPing.location, roshLoc) < 600
			and DotaTime() < humanPing.time + 5.0 then
				return 0.95, false
			end
		end

		local mul = RemapValClamped(DotaTime(), sinceRoshAliveTime, sinceRoshAliveTime + (2.5 * 60), 1, 2)
		local nRoshanDesire = (GetRoshanDesire() * mul)

		if hasSameOrMoreHero or (not hasSameOrMoreHero and J.HasEnoughDPSForRoshan(aliveHeroesList)) then
			return Clamp(nRoshanDesire, 0, 0.92), false
		end
	end

	return BOT_MODE_DESIRE_NONE, false
end

function Think()
	if J.CanNotUseAction(bot) then return end

	local roshLoc = J.GetCurrentRoshanLocation()
	local distToPit = GetUnitToLocationDistance(bot, roshLoc)

	-- 1. Priority Aegis / Cheese / Refresher Shard pickup by the designated Pos 1/2/3 core!
	if distToPit <= 1200 and GetDroppedItemList then
		for _, d in pairs(GetDroppedItemList() or {}) do
			if d and d.item and (d.item:GetName() == 'item_aegis' or d.item:GetName() == 'item_cheese' or d.item:GetName() == 'item_refresher_shard')
			and GetUnitToLocationDistance(bot, d.location) <= 1000 then
				local carrier = findBestAegisCarrier(roshLoc)
				if carrier == bot then
					bot:Action_PickUpItem(d.item)
					return
				end
			end
		end
	end

	refreshRoshanHandle()

	local rLoc = (Roshan ~= nil) and Roshan:GetLocation() or roshLoc
	local distToRosh = (Roshan ~= nil) and GetUnitToUnitDistance(bot, Roshan) or distToPit
	local now = DotaTime()

	-- 2. Pro Team Roshan Coordinator (runs BEFORE walking inside pit so lone heroes stage outside!)
	if ImmortalObj and ImmortalObj.EvaluateTeamRoshanPlan then
		local okRP, rPlan = pcall(ImmortalObj.EvaluateTeamRoshanPlan, bot, Roshan, roshLoc, J.GetPosition(bot))
		if okRP and rPlan and rPlan.action then
			if rPlan.action == "abort_low_hp" and rPlan.loc then
				bot:Action_MoveToLocation(rPlan.loc)
				return
			elseif rPlan.action == "pass_aggro" and rPlan.loc then
				fAggroSwapUntil = now + 2.2
				bot:Action_MoveToLocation(rPlan.loc)
				return
			elseif rPlan.action == "stage_wait_team" and rPlan.loc then
				-- Stage safely outside pit entrance until team squad (>=3 heroes or solo slayer) arrives!
				if GetUnitToLocationDistance(bot, rPlan.loc) > 180 then
					bot:Action_MoveToLocation(rPlan.loc)
				end
				return
			elseif rPlan.action == "reposition_ranged" and rPlan.loc then
				bot:Action_MoveToLocation(rPlan.loc)
				return
			end
		end
	end

	-- 3. Move decisively INTO the active Patch 7.42 Roshan pit once squad is assembled!
	if Roshan == nil then
		if distToPit > 320 then
			fEmptyPitSeenSince = 0
			bot:Action_MoveToLocation(roshLoc)
			return
		end
		-- We are inside the pit and have vision, yet no Roshan is here!
		if IsLocationVisible and IsLocationVisible(roshLoc) then
			if fEmptyPitSeenSince == 0 then
				fEmptyPitSeenSince = DotaTime()
			elseif (DotaTime() - fEmptyPitSeenSince) >= 1.8 then
				fEmptyPitUntil = DotaTime() + 35.0
				fEmptyPitSeenSince = 0
			end
		end
		bot:Action_MoveToLocation(roshLoc)
		return
	end

	-- Keep aggro-swap exit active cleanly toward pit entrance (never into back cave wall!)
	if now < fAggroSwapUntil and J.GetHP(bot) < 0.46 then
		local mapCenter = Vector(0, 0, 128)
		local dx = mapCenter.x - rLoc.x
		local dy = mapCenter.y - rLoc.y
		local len = math.sqrt(dx * dx + dy * dy)
		local ux, uy = 1, 0
		if len >= 1 then ux, uy = dx / len, dy / len end
		local stepLoc = Vector(rLoc.x + ux * 520, rLoc.y + uy * 520, rLoc.z)
		bot:Action_MoveToLocation(stepLoc)
		return
	end

	-- Ensure ranged heroes step INSIDE the pit (<= 380u from pit center) before attacking!
	if distToPit > 380 then
		bot:Action_MoveToLocation(roshLoc)
		return
	end

	-- 4. Continuous zero-jitter attack on Roshan!
	if Roshan ~= nil then
		if distToRosh > math.max(250, (bot:GetAttackRange() or 150) + 60) then
			bot:Action_MoveToLocation(rLoc)
		else
			bot:Action_AttackUnit(Roshan, true)
		end
	else
		bot:Action_MoveToLocation(roshLoc)
	end
end
