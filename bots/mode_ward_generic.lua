if GetBot():IsInvulnerable() or not GetBot():IsHero() or not string.find(GetBot():GetUnitName(), "hero") or  GetBot():IsIllusion() then
	return
end

local X = {}

local bot = GetBot()
local J = require(GetScriptDirectory()..'/FunLib/jmz_func')
local W = require(GetScriptDirectory() ..'/FunLib/aba_ward_utility')
local Customize = require(GetScriptDirectory()..'/Customize/general')
Customize.ThinkLess = Customize.Enable and Customize.ThinkLess or 1
local okWardIntel, WardIntel = pcall(require, GetScriptDirectory()..'/ImmortalAI/ward_intel')
if not okWardIntel then WardIntel = nil end

local nObserverWardCastRange = 500
local nSentryWardCastRange = 500

local ObserverWard = nil
local SentryWard = nil

local hTargetSpot = nil
local hTargetEnemyWard = nil
local bPriorDeward = false
local fLastWardPlantTime = -math.huge

function GetDesire()
	-- Keep team-wide ward intelligence fresh from all bots (even cores spot enemy ward drops!)
	if WardIntel and WardIntel.Update then
		pcall(WardIntel.Update, bot:GetTeam())
	end

	-- Any hero (including cores!) should quickly kill a free visible enemy Observer right next to them
	if WardIntel and WardIntel.FindVisibleEnemyWard and X.IsSuitableToWard() then
		local okW, visWard = pcall(WardIntel.FindVisibleEnemyWard, bot, J.GetPosition(bot) <= 3 and 700 or 1350)
		if okW and visWard ~= nil and not X.IsEnemyCloserToWardLocation(visWard:GetLocation()) then
			hTargetEnemyWard = visWard
			hTargetSpot = nil
			return RemapValClamped(J.GetHP(bot) * BOT_MODE_DESIRE_VERYHIGH, 0, 1, BOT_MODE_DESIRE_NONE, BOT_MODE_DESIRE_VERYHIGH)
		end
	end
	hTargetEnemyWard = nil

	if J.GetPosition(bot) <= 3 then return BOT_MODE_DESIRE_NONE end
	local res = GetDesireHelper()
	return RemapValClamped(J.GetHP(bot) * res, 0, 1, BOT_MODE_DESIRE_NONE, res)
end
function GetDesireHelper()
    if not X.IsSuitableToWard() then
        return BOT_MODE_DESIRE_NONE
    end

	-- 如果在打高地 就别撤退去干别的
	if J.Utils.IsTeamPushingSecondTierOrHighGround(bot) then
		return BOT_MODE_DESIRE_NONE
	end
	local enemiesAtAncient = J.Utils.CountEnemyHeroesNear(GetAncient(GetTeam()):GetLocation(), 3200)
    if enemiesAtAncient >= 1 then
        return BOT_MODE_DESIRE_NONE
    end

	ObserverWard = nil
	SentryWard = nil
	bPriorDeward = false

    for i = 0, 5 do
        local hItem = bot:GetItemInSlot(i)
        if hItem then
            local sItemName = hItem:GetName()
            if sItemName == 'item_ward_observer' or sItemName == 'item_ward_dispenser' then
                ObserverWard = hItem
				break
            end
        end
    end

	for i = 0, 5 do
        local hItem = bot:GetItemInSlot(i)
        if hItem then
            local sItemName = hItem:GetName()
            if sItemName == 'item_ward_sentry' or sItemName == 'item_ward_dispenser' then
                SentryWard = hItem
				break
            end
        end
    end

	-- Priority 1: Prior-Knowledge Sentry Deward (enemy ward-drop spy / early ally Obs death / habitual cliff)
	if J.CanCastAbility(SentryWard) and WardIntel and WardIntel.GetPriorKnowledgeDewardSpot then
		local okD, dewardSpot = pcall(WardIntel.GetPriorKnowledgeDewardSpot, bot, 2000)
		if okD and dewardSpot and dewardSpot.location
		and (not X.IsEnemyCloserToWardLocation(dewardSpot.location) or J.IsRealInvisible(bot))
		and not W.IsOtherWardClose(dewardSpot.location, 'npc_dota_sentry_wards', 850, true, false)
		and DotaTime() > fLastWardPlantTime + 1.0 then
			hTargetSpot = dewardSpot
			bPriorDeward = true
			return BOT_MODE_DESIRE_HIGH
		end
	end

	-- Priority 2: Smart Observer Ward Placement (maximizes vision elevation/sightlines & next-fight relevance!)
	if J.CanCastAbility(ObserverWard) then
		local now = DotaTime()
		local keepLocked = hTargetSpot ~= nil and hTargetSpot.location ~= nil
			and (not bPriorDeward)
			and now < (bot._immortalWardLockUntil or -999)
			and (not X.IsEnemyCloserToWardLocation(hTargetSpot.location) or J.IsRealInvisible(bot))
			and not W.IsOtherWardClose(hTargetSpot.location, 'npc_dota_observer_wards', 2200, true, false)
			and not W.IsThereEnemySentry(hTargetSpot.location, 1100)

		if not keepLocked then
			local hAvailabeObserverWardSpots = W.GetAvailabeObserverWardSpots(bot)
			if WardIntel and WardIntel.ChooseBestObserverSpot then
				local okS, smartSpot = pcall(WardIntel.ChooseBestObserverSpot, bot, hAvailabeObserverWardSpots, true)
				hTargetSpot = (okS and smartSpot) or W.GetClosestObserverWardSpot(bot, hAvailabeObserverWardSpots)
			else
				hTargetSpot = W.GetClosestObserverWardSpot(bot, hAvailabeObserverWardSpots)
			end
			if hTargetSpot and hTargetSpot.location then
				bot._immortalWardLockUntil = now + 8.0
			end
		end

		if hTargetSpot and hTargetSpot.location and (not X.IsEnemyCloserToWardLocation(hTargetSpot.location) or J.IsRealInvisible(bot)) then
			if now < 0 and now > (J.IsModeTurbo() and -45 or -60) then
				return BOT_MODE_DESIRE_ABSOLUTE
			end

			if now > fLastWardPlantTime + 1.0 then
				if GetUnitToLocationDistance(bot, hTargetSpot.location) <= 4200 then
					return BOT_MODE_DESIRE_VERYHIGH
				end
			end
		end
	end

    -- Priority 3: Standard OHA Sentry Ward spots
    if J.CanCastAbility(SentryWard) then
        local hPossibleSentryWardSpots = W.GetPossibleSentryWardSpots(bot)
        hTargetSpot = W.GetClosestSentryWardSpot(bot, hPossibleSentryWardSpots)
		if hTargetSpot and (not X.IsEnemyCloserToWardLocation(hTargetSpot.location) or J.IsRealInvisible(bot)) then
			if DotaTime() > fLastWardPlantTime + 1.0 then
				if GetUnitToLocationDistance(bot, hTargetSpot.location) <= 3200 then
					return BOT_MODE_DESIRE_VERYHIGH
				end
			end
		end
    end

	return BOT_MODE_DESIRE_NONE
end

function Think()
	if J.CanNotUseAction(bot) then return end
	if J.Utils.IsBotThinkingMeaningfulAction(bot, Customize.ThinkLess, "ward") then return end

	-- Immediately attack & destroy any visible enemy ward!
	if hTargetEnemyWard ~= nil and J.IsValid(hTargetEnemyWard) then
		bot:Action_AttackUnit(hTargetEnemyWard, true)
		return
	end

	if hTargetSpot then
		-- If prior-knowledge deward was chosen, prioritize planting Sentry first!
		if bPriorDeward and SentryWard and J.CanCastAbility(SentryWard) then
			if GetUnitToLocationDistance(bot, hTargetSpot.location) <= nSentryWardCastRange then
				if SentryWard:GetName() == 'item_ward_sentry' then
					bot:Action_UseAbilityOnLocation(SentryWard, hTargetSpot.location)
				else
					if SentryWard:GetToggleState() == true then
						bot:Action_UseAbilityOnEntity(SentryWard, bot)
						return
					else
						bot:Action_UseAbilityOnLocation(SentryWard, hTargetSpot.location)
					end
				end
				fLastWardPlantTime = DotaTime()
				if WardIntel and WardIntel.MarkSwept then
					pcall(WardIntel.MarkSwept, bot:GetTeam(), hTargetSpot.location)
				end
				bPriorDeward = false
				return
			else
				bot:Action_MoveToLocation(hTargetSpot.location)
				return
			end
		end

		if ObserverWard and J.CanCastAbility(ObserverWard) then
			if GetUnitToLocationDistance(bot, hTargetSpot.location) <= nObserverWardCastRange then
				if ObserverWard:GetName() == 'item_ward_observer' then
					bot:Action_UseAbilityOnLocation(ObserverWard, hTargetSpot.location)
				else
					if ObserverWard:GetToggleState() == false then
						bot:Action_UseAbilityOnEntity(ObserverWard, bot)
						return
					else
						bot:Action_UseAbilityOnLocation(ObserverWard, hTargetSpot.location)
					end
				end

				fLastWardPlantTime = DotaTime()
				hTargetSpot.plant_time_obs = DotaTime()
				bot._immortalWardLockUntil = -999
				return
			else
				bot:Action_MoveToLocation(hTargetSpot.location)
				return
			end
		end

		if SentryWard and J.CanCastAbility(SentryWard) then
			if GetUnitToLocationDistance(bot, hTargetSpot.location) <= nSentryWardCastRange then
				local fLength = 0
				if W.IsOtherWardClose(hTargetSpot.location, 'npc_dota_observer_wards', 300, true, false) then
					fLength = 30
				end

				if SentryWard:GetName() == 'item_ward_sentry' then
					bot:Action_UseAbilityOnLocation(SentryWard, hTargetSpot.location + RandomVector(fLength))
				else
					if SentryWard:GetToggleState() == true then
						bot:Action_UseAbilityOnEntity(SentryWard, bot)
						return
					else
						bot:Action_UseAbilityOnLocation(SentryWard, hTargetSpot.location + RandomVector(fLength))
					end
				end

				fLastWardPlantTime = DotaTime()
				hTargetSpot.plant_time_sentry = DotaTime()
				if WardIntel and WardIntel.MarkSwept then
					pcall(WardIntel.MarkSwept, bot:GetTeam(), hTargetSpot.location)
				end
				return
			else
				bot:Action_MoveToLocation(hTargetSpot.location)
				return
			end
		end
	end
end

function X.IsSuitableToWard()
	local nEnemyHeroes = bot:GetNearbyHeroes(1200, true, BOT_MODE_NONE)

	local botActiveMode = bot:GetActiveMode()
    local botActiveModeDesire = bot:GetActiveModeDesire()

	if (J.IsRetreating(bot) and botActiveModeDesire > 0.75)
	or (botActiveMode == BOT_MODE_RUNE and DotaTime() > 0)
	or (botActiveMode == BOT_MODE_DEFEND_ALLY)
	or (nEnemyHeroes ~= nil and #nEnemyHeroes >= 1 and X.IsIBecameTheTarget(nEnemyHeroes))
    or J.IsDefending(bot)
	or J.IsGoingOnSomeone(bot)
	or bot:WasRecentlyDamagedByAnyHero(5.0)
	then
		return false
	end

	return true
end

function X.IsIBecameTheTarget(unitList)
	for _, unit in pairs(unitList) do
		if J.IsValid(unit)
        and not J.IsSuspiciousIllusion(unit)
		and unit:GetAttackTarget() == bot
		then
			return true
		end
	end

	return false
end

function X.IsEnemyCloserToWardLocation(vLocation)
	for _, id in pairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local info = GetHeroLastSeenInfo(id)
			if info ~= nil then
				local dInfo = info[1]
				if  dInfo ~= nil
				and dInfo.time_since_seen < 3.0
				and J.GetDistance(dInfo.location, vLocation) < GetUnitToLocationDistance(bot, vLocation)
				then
					local nAllyHeroes = J.GetAlliesNearLoc(vLocation, 1200)
					local nEnemyHeroes = J.GetEnemiesNearLoc(vLocation, 1200)
					if #nEnemyHeroes > #nAllyHeroes then
						return true
					end
				end
			end
		end
	end

	return false
end