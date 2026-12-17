local bot = GetBot()
local botName = bot:GetUnitName()
if bot == nil or bot:IsInvulnerable() or not bot:IsHero() or not bot:IsAlive() or not string.find(botName, "hero") or bot:IsIllusion() then return end

if GAMEMODE_ARDM == nil then GAMEMODE_ARDM = 20 end
local Item = require( GetScriptDirectory()..'/FunLib/aba_item' )
local Role = require( GetScriptDirectory()..'/FunLib/aba_role' )
local J = require( GetScriptDirectory()..'/FunLib/jmz_func')
local Utils = require( GetScriptDirectory()..'/FunLib/utils')
local okImmortalItems, ImmortalItems = pcall(require, GetScriptDirectory()..'/ImmortalAI/adaptive_items')
if not okImmortalItems then ImmortalItems = nil end
local okImmortalBB, ImmortalBuyback = pcall(require, GetScriptDirectory()..'/ImmortalAI/buyback_logic')
if not okImmortalBB then ImmortalBuyback = nil end
local okRV, RecipeVerifier = pcall(require, GetScriptDirectory()..'/ImmortalAI/recipe_verifier')
if not okRV then RecipeVerifier = nil end
local okWardIntel, WardIntel = pcall(require, GetScriptDirectory()..'/ImmortalAI/ward_intel')
if not okWardIntel then WardIntel = nil end

local X = {}

if bot:IsInvulnerable()
	or not bot:IsHero()
	or bot:IsIllusion()
then
	return
end

local BotBuild = require( GetScriptDirectory() .. "/BotLib/" .. string.gsub( botName, "npc_dota_", "" ) )

if BotBuild == nil then return end

bot.purchaseListInReverseOrder = {}
bot.currBuyingItemInPurchaseList = nil
bot.currBuyingBasicItem = nil
bot.currBuyingBasicItemList = {}
bot.currBuyingBasicItemRefList = {}

-- track required counts of components to avoid overbuying and to allow re-buying only when missing
bot.currBuyingRequiredCounts = nil         -- map[item_name] = required_count for the current target item
bot._lastPurchaseAttempt = { name = nil, t = -999 }

bot.rebuildCount = 0
bot.SecretShop = false

local sPurchaseList = BotBuild['sBuyList']
local sItemSellList = BotBuild['sSellList']


if sPurchaseList == nil then
	print("[ERROR] Can't load purchase list for: " .. botName)
	print("Stack Trace:", debug.traceback())
	return
end

for i = 1, #sPurchaseList
 do
	bot.purchaseListInReverseOrder[i] = sPurchaseList[#sPurchaseList - i + 1]
end

if RecipeVerifier and RecipeVerifier.SanitizePurchaseQueue then
	pcall(RecipeVerifier.SanitizePurchaseQueue, bot, Item)
	pcall(RecipeVerifier.GetQuickBuyPreview, bot, 4, Item)
end

bot.sell_time = -90
local check_time = -90

bot.countInvCheck = 0

bot.lastItemToBuy = nil
bot.bPurchaseFromSecret = false
bot.hasBuyShard = true
local itemCost = 0
local courier = nil
local t3AlreadyDamaged = false
local t3Check = -90

bot.lastInvCheck = -90
bot.fullInvCheck = -90
bot.switchTime = 0
bot.hasBuyClarity = false
local lastBootsCheck = -90
local buyBootsStatus = false
local buyRD = false

local buyWardTime = -999

local buyBookTime = 0

local initSmoke = false

local currentTime, botLevel, botGold, botWorth, botMode, botHP, botCourierValue, botStashValue, botDistanceFromFountain

-- utilities for counting/need detection
local function _countOwnedEverywhere(unit, itemName)
	local count = 0
	for slot = 0, 14 do
		local it = unit:GetItemInSlot(slot)
		if it ~= nil and it:GetName() == itemName then count = count + 1 end
	end
	-- we cannot reliably inspect courier bags here; use conservative logic elsewhere.
	return count
end

local function _buildRequiredCounts(list)
	local m = {}
	for _, n in ipairs(list) do
		m[n] = (m[n] or 0) + 1
	end
	return m
end

-- Items that should never be re-bought in ARDM after hero swap
-- (early game consumables / cheap items that waste gold mid-late game)
local tARDMNeverRebuy = {
	item_tango = true, item_double_tango = true, item_clarity = true,
	item_faerie_fire = true, item_enchanted_mango = true, item_flask = true,
	item_blood_grenade = true, item_branches = true, item_double_branches = true,
	item_quelling_blade = true, item_magic_stick = true,
	item_magic_wand = true, item_recipe_magic_wand = true,
	item_infused_raindrop = true, item_orb_of_venom = true,
	item_blight_stone = true, item_orb_of_frost = true,
	item_gauntlets = true, item_slippers = true, item_mantle = true,
	item_circlet = true, item_ring_of_protection = true,
	item_bracer = true, item_wraith_band = true, item_null_talisman = true,
	item_soul_ring = true,
}

local function _stillNeeds(itemName)
	-- Don't buy a second pair of basic boots if we already have upgraded boots.
	-- BUT allow buying item_boots when it's a COMPONENT of the current build target
	-- (e.g., building power_treads needs item_boots as a component — don't skip it).
	if itemName == 'item_boots' then
		local currentTarget = bot.currBuyingItemInPurchaseList
		-- Only skip if we have upgraded boots AND the current target is NOT a boots upgrade
		-- (i.e., we're not building treads/arcane/tranquil/phase from basic boots)
		local tBootsUpgrades = {
			item_power_treads = true, item_phase_boots = true,
			item_arcane_boots = true, item_tranquil_boots = true,
			item_travel_boots = true, item_travel_boots_2 = true,
			item_guardian_greaves = true, item_boots_of_bearing = true,
		}
		if Item.HasBootsInMainSolt(bot) and not tBootsUpgrades[currentTarget] then
			return false
		end
	end
	-- In ARDM after laning phase, skip early game items that shouldn't be re-bought
	if GetGameMode() == GAMEMODE_ARDM and DotaTime() > 2 * 60 and tARDMNeverRebuy[itemName] then
		return false
	end
	if not bot.currBuyingRequiredCounts then return true end
	local required = bot.currBuyingRequiredCounts[itemName]
	if not required then return true end
	local have = _countOwnedEverywhere(bot, itemName)
	return have < required
end

local function _popIfNoLongerNeeded()
	while #bot.currBuyingBasicItemList > 0 do
		local name = bot.currBuyingBasicItemList[#bot.currBuyingBasicItemList]
		if _stillNeeds(name) then
			return name
		else
			-- drop this component from the queue; already satisfied (owned/picked earlier)
			bot.currBuyingBasicItemList[#bot.currBuyingBasicItemList] = nil
		end
	end
	return nil
end

local function _antiSpamPurchase(name)
	local t = DotaTime()
	if bot._lastPurchaseAttempt.name == name and t - bot._lastPurchaseAttempt.t < 0.4 then
		return true -- skip this frame
	end
	bot._lastPurchaseAttempt.name, bot._lastPurchaseAttempt.t = name, t
	return false
end

local function HasSufficientTp()
	local tCharges = Item.GetItemCharges( bot, 'item_tpscroll' )
	return tCharges >= 2
		or (tCharges >= 1 and Item.HasItem( bot, 'item_travel_boots' ))
		or (tCharges >= 1 and Item.HasItem( bot, 'item_travel_boots_2' ))
end

local function ClearCurrBuyingBasicItemList()
	-- NOTE: despite its name, this function was used as "pop last component";
	-- keep behavior to avoid regressions.
	bot.countInvCheck = 0
	bot.currBuyingBasicItem = nil
	bot.currBuyingBasicItemList[#bot.currBuyingBasicItemList] = nil
end

-- safe pop entire state when finishing/abandoning a composite item
local function _resetCurrentTarget()
	bot.countInvCheck = 0
	bot.currBuyingItemInPurchaseList = nil
	bot.currBuyingBasicItem = nil
	bot.currBuyingBasicItemList = {}
	bot.currBuyingBasicItemRefList = {}
	bot.currBuyingRequiredCounts = nil
end

local function GeneralPurchase()

	if bot.lastItemToBuy ~= bot.currBuyingBasicItem
	then
		bot.lastItemToBuy = bot.currBuyingBasicItem
		bot:SetNextItemPurchaseValue( GetItemCost( bot.currBuyingBasicItem ) )
		bot.bPurchaseFromSecret = IsItemPurchasedFromSecretShop( bot.currBuyingBasicItem )
		itemCost = GetItemCost( bot.currBuyingBasicItem )
	end

	if bot.currBuyingBasicItem == "item_infused_raindrop"
		or bot.currBuyingBasicItem == "item_tome_of_knowledge"
	then
		if GetItemStockCount( bot.currBuyingBasicItem ) <= 0
		then
			ClearCurrBuyingBasicItemList()
			return
		end
	end

	-- if current last component is already satisfied (picked up or bought earlier), skip it
	local neededHead = _popIfNoLongerNeeded()
	if not neededHead then return end -- nothing left; higher-level loop will progress/retarget
	bot.currBuyingBasicItem = neededHead
	if _antiSpamPurchase(bot.currBuyingBasicItem) then return end

	local cost = itemCost

	if bot.lastItemToBuy == 'item_boots'
		and bot.currBuyingItemInPurchaseList == 'item_travel_boots'
		and Item.HasBootsInMainSolt( bot )
	then
		cost = GetItemCost( 'item_travel_boots' )
	end

	if bot:GetLevel() >= 18
		and t3AlreadyDamaged == false
		and DotaTime() > t3Check + 1.0
	then

		for i = 2, 8, 3
		do
			local tower = GetTower( GetTeam(), i )
			if tower == nil or tower:GetHealth() / tower:GetMaxHealth() < 0.3
			then
				t3AlreadyDamaged = true
				break
			end
		end


		for i = 1, 7, 3
		do
			local tower = GetTower( GetTeam(), i )
			if tower ~= nil
				and tower:IsAlive()
			then
				t3AlreadyDamaged = false
				break
			end
		end


		for i = 9, 10, 1
		do
			local tower = GetTower( GetTeam(), i )
			if tower == nil
				or tower:GetHealth() / tower:GetMaxHealth() < 0.9
			then
				t3AlreadyDamaged = true
				break
			end
		end


		if DotaTime() >= 54 * 60 then t3AlreadyDamaged = true end

		t3Check = DotaTime()

	elseif t3AlreadyDamaged == true
			and bot:GetBuybackCooldown() <= 10
	then
		cost = itemCost + bot:GetBuybackCost() + bot:GetNetWorth() / 40 - 300
	end

	-- ImmortalAI Coordinated Buyback Reserve (cores past 35:00 or exposed HG)
	if ImmortalBuyback and ImmortalBuyback.GetBuybackReserve and not Role.IsPvNMode() then
		local okBB, bbRes = pcall(ImmortalBuyback.GetBuybackReserve, bot, J.GetPosition(bot))
		if okBB and type(bbRes) == "number" and bbRes > 0 then
			cost = math.max(cost, itemCost + bbRes)
		end
	end

	--如果只剩下一个小配件则不留
	if #bot.currBuyingBasicItemList == 1
		or Role.IsPvNMode()
	then
		cost = itemCost
	end

	--从第12分钟起存钱买魔晶
	if not bot.hasBuyShard
		and DotaTime() > 12 * 60
	then
		local shardCDTime = 15 * 60 - DotaTime()
		if shardCDTime < 0
		then
			cost = cost + 1400
		else
			cost = cost + 1400 * ( 1 - shardCDTime / 300 )
		end
	end

	--开始购买魔晶
	if bot.currBuyingBasicItem == "item_aghanims_shard"
	then
		bot.hasBuyShard = false
		ClearCurrBuyingBasicItemList()
		return
	end

	--达到金钱需要时购物
	if bot:GetGold() >= cost
		and bot:GetItemInSlot( 14 ) == nil
	then

		if courier == nil
		then
			courier = bot.theCourier
		end

		--当信使购买神秘商店物品后
		if bot.SecretShop
			and courier ~= nil
			and courier:DistanceFromSecretShop() == 0
		then
			local res = courier:ActionImmediate_PurchaseItem(bot.currBuyingBasicItem)
			if res == PURCHASE_ITEM_SUCCESS then
				ClearCurrBuyingBasicItemList()
				bot.SecretShop = false
				return
			elseif res == PURCHASE_ITEM_OUT_OF_STOCK
				or res == PURCHASE_ITEM_INVALID_ITEM_NAME
				or res == PURCHASE_ITEM_DISALLOWED_ITEM
				or GetItemStockCount(bot.currBuyingBasicItem) == 0
			then
				-- Truly out of stock or removed/disallowed in this patch -> skip safely
				ClearCurrBuyingBasicItemList()
				bot.SecretShop = false
				return
			end
		end


		--决定是否在神秘购物
		if bot.bPurchaseFromSecret
			and bot:DistanceFromSecretShop() > 0
		then
			bot.SecretShop = true
		else
			if Utils.CountBackpackEmptySpace(bot) > 0 -- has empty slot
			or bot:DistanceFromSecretShop() > 700
			then
				local res = bot:ActionImmediate_PurchaseItem( bot.currBuyingBasicItem )
				if res == PURCHASE_ITEM_SUCCESS
				then
					ClearCurrBuyingBasicItemList()
					bot.SecretShop = false
					return
				elseif res == PURCHASE_ITEM_NOT_AT_SECRET_SHOP then
					-- Patch moved this component to Secret Shop! Dispatch courier cleanly.
					bot.bPurchaseFromSecret = true
					bot.SecretShop = true
					return
				elseif res == PURCHASE_ITEM_OUT_OF_STOCK
					or res == PURCHASE_ITEM_INVALID_ITEM_NAME
					or res == PURCHASE_ITEM_DISALLOWED_ITEM
					or GetItemStockCount(bot.currBuyingBasicItem) == 0
				then
					-- Truly out of stock (== 0, NOT -1 unlimited!) or invalid in current patch
					ClearCurrBuyingBasicItemList()
					bot.SecretShop = false
					return
				elseif res == PURCHASE_ITEM_INVENTORY_FULL then
					-- Do NOT drop component! Dispatch courier to clear stash if possible.
					if courier ~= nil and GetCourierState(courier) == COURIER_STATE_AT_BASE then
						bot:ActionImmediate_Courier(courier, COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS)
					end
				end
			end
		end
	else
		bot.SecretShop = false
	end
end

--加速模式购物逻辑
local function TurboModeGeneralPurchase()

	-- ensure the current head is still needed (dedupe)
	local neededHead = _popIfNoLongerNeeded()
	if not neededHead then return end
	bot.currBuyingBasicItem = neededHead
	if _antiSpamPurchase(bot.currBuyingBasicItem) then return end

	if bot.lastItemToBuy ~= bot.currBuyingBasicItem
	then
		bot.lastItemToBuy = bot.currBuyingBasicItem
		bot:SetNextItemPurchaseValue( GetItemCost( bot.currBuyingBasicItem ) )
		itemCost = GetItemCost( bot.currBuyingBasicItem )
		bot.lastItemToBuy = bot.currBuyingBasicItem
	end

	if bot.currBuyingBasicItem == "item_infused_raindrop"
		or bot.currBuyingBasicItem == "item_tome_of_knowledge"
	then
		if GetItemStockCount( bot.currBuyingBasicItem ) <= 0
		then
			ClearCurrBuyingBasicItemList()
			return
		end
	end

	local cost = itemCost

	if bot.lastItemToBuy == 'item_boots'
		and bot.currBuyingItemInPurchaseList == 'item_travel_boots'
		and Item.HasBootsInMainSolt( bot )
	then
		cost = GetItemCost( 'item_travel_boots' )
	end
	

	if not bot.hasBuyShard
		and DotaTime() > 8 * 60
	then
		local shardCDTime = 10 * 60 - DotaTime()
		if shardCDTime < 0
		then
			cost = cost + 1400
		else
			cost = cost + 1400 * ( 1 - shardCDTime / 180 )
		end
	end

	if bot.currBuyingBasicItem == "item_aghanims_shard"
	then
		bot.hasBuyShard = false
		ClearCurrBuyingBasicItemList()
		return
	end

	if bot:GetGold() >= cost
		and bot:GetItemInSlot( 14 ) == nil
	then
		local res = bot:ActionImmediate_PurchaseItem( bot.currBuyingBasicItem )
		if res == PURCHASE_ITEM_SUCCESS
		then
			ClearCurrBuyingBasicItemList()
			return
		elseif res == PURCHASE_ITEM_OUT_OF_STOCK
			or res == PURCHASE_ITEM_INVALID_ITEM_NAME
			or res == PURCHASE_ITEM_DISALLOWED_ITEM
			or GetItemStockCount(bot.currBuyingBasicItem) == 0
		then
			-- Truly out of stock or removed/invalid in current patch
			ClearCurrBuyingBasicItemList()
		end
	end
end

function ItemPurchaseThink()
	currentTime = DotaTime()

	-- ARDM: detect stale hero instance and rebuild purchase list on hero swap
	local isStale, freshBot, freshName = J.IsStaleARDMHero(bot, botName)
	if isStale then return end
	if freshName ~= botName then
		if not freshBot:IsAlive() then return end
		print("[ARDM] Item purchase: hero changed from "..botName.." to "..freshName)
		bot = freshBot
		botName = freshName

		-- Load new hero's item build
		local heroFile = string.gsub(botName, "npc_dota_", "")
		local ok, newBuild = pcall(dofile, GetScriptDirectory().."/BotLib/"..heroFile)
		if ok and newBuild ~= nil and newBuild['sBuyList'] ~= nil then
			BotBuild = newBuild
			sPurchaseList = newBuild['sBuyList']
			sItemSellList = newBuild['sSellList']
		else
			sPurchaseList = {}
			sItemSellList = {}
		end

		-- Rebuild purchase list, skipping owned items, duplicate boots, early items
		local bHasBoots = Item.HasBuyBoots(bot)
			or Item.HasItem(bot, 'item_guardian_greaves')
			or Item.HasItem(bot, 'item_travel_boots')
			or Item.HasItem(bot, 'item_travel_boots_2')
			or Item.HasItem(bot, 'item_boots_of_bearing')
		local tSkipBoots = {
			item_boots = true, item_phase_boots = true, item_power_treads = true,
			item_tranquil_boots = true, item_arcane_boots = true,
			-- greaves/bearing/travel are intentional upgrades, don't skip
		}

		bot.purchaseListInReverseOrder = {}
		local idx = 0
		for i = #sPurchaseList, 1, -1 do
			local itemName = sPurchaseList[i]
			local bSkip = false
			if Item.IsItemInHero(itemName) then
				bSkip = true
			elseif GetGameMode() == GAMEMODE_ARDM and DotaTime() > 2 * 60 and tARDMNeverRebuy[itemName] then
				bSkip = true
			elseif bHasBoots and tSkipBoots[itemName] then
				bSkip = true
			end
			if not bSkip then
				idx = idx + 1
				bot.purchaseListInReverseOrder[idx] = itemName
			end
		end

		-- Build set of all items/components needed by new build
		local tNewBuildNeeds = {}
		for _, itemName in ipairs(sPurchaseList) do
			tNewBuildNeeds[itemName] = true
			if Item[itemName] ~= nil then
				for _, comp in pairs(Item[itemName]) do
					tNewBuildNeeds[comp] = true
				end
			end
		end

		local tNeverSell = {
			item_aegis = true, item_rapier = true, item_gem = true,
			item_cheese = true, item_refresher_shard = true,
			item_moon_shard = true, item_tpscroll = true,
			item_famango = true, item_great_famango = true, item_greater_famango = true,
		}

		-- Collect sellable items sorted by cost (cheapest first)
		local tSellable = {}
		for slot = 0, 14 do
			local item = bot:GetItemInSlot(slot)
			if item ~= nil then
				local name = item:GetName()
				if not tNeverSell[name]
				and not tNewBuildNeeds[name]
				and not string.find(name, 'token')
				then
					table.insert(tSellable, { slot = slot, name = name, cost = GetItemCost(name) })
				end
			end
		end
		table.sort(tSellable, function(a, b) return a.cost < b.cost end)

		-- Phase 1: sell recipes and cheap items (< 1000g) not in new build
		local MIN_FREE_SLOTS = 3
		for _, entry in ipairs(tSellable) do
			local item = bot:GetItemInSlot(entry.slot)
			if item ~= nil then
				if string.find(entry.name, 'recipe') or entry.cost < 1000 then
					bot:ActionImmediate_SellItem(item)
					print("[ARDM] Sold: "..entry.name.." (cost: "..entry.cost..")")
				end
			end
		end

		-- Phase 2: sell more if inventory still too full
		local nUsedSlots = 0
		for slot = 0, 8 do
			if bot:GetItemInSlot(slot) ~= nil then nUsedSlots = nUsedSlots + 1 end
		end
		local nFreeSlots = 9 - nUsedSlots
		if nFreeSlots < MIN_FREE_SLOTS then
			for _, entry in ipairs(tSellable) do
				if nFreeSlots >= MIN_FREE_SLOTS then break end
				local item = bot:GetItemInSlot(entry.slot)
				if item ~= nil then
					bot:ActionImmediate_SellItem(item)
					print("[ARDM] Sold (full inv): "..entry.name.." (cost: "..entry.cost..")")
					nFreeSlots = nFreeSlots + 1
				end
			end
		end

		-- Reset purchase state machine
		bot.currBuyingItemInPurchaseList = nil
		bot.currBuyingBasicItem = nil
		bot.currBuyingBasicItemList = {}
		bot.currBuyingBasicItemRefList = {}
		bot.currBuyingRequiredCounts = nil
		bot.rebuildCount = 0
		bot.countInvCheck = 0
	end

	-- Detect position swap from !pos command: rebuild purchase list for new role
	if bot.needPurchaseRebuild then
		bot.needPurchaseRebuild = nil
		local nNewPos = J.GetPosition(bot)
		print("[PosSwap] Item purchase rebuild for "..botName.." -> pos"..nNewPos)

		-- Reload BotBuild to get new role's item list
		local heroFile = string.gsub(botName, "npc_dota_", "")
		local ok, newBuild = pcall(dofile, GetScriptDirectory().."/BotLib/"..heroFile)
		if ok and newBuild ~= nil and newBuild['sBuyList'] ~= nil then
			BotBuild = newBuild
			sPurchaseList = newBuild['sBuyList']
			sItemSellList = newBuild['sSellList']
		end

		-- Rebuild purchase list, skipping:
		-- 1. Items the bot already owns (final item in inventory)
		-- 2. Items whose ALL components the bot already has (final item effectively built)
		-- 3. Duplicate boots if bot already has boots
		if sPurchaseList then
			local bHasBoots = Item.HasBuyBoots(bot)
				or Item.HasItem(bot, 'item_guardian_greaves')
				or Item.HasItem(bot, 'item_travel_boots')
				or Item.HasItem(bot, 'item_travel_boots_2')
				or Item.HasItem(bot, 'item_boots_of_bearing')
			local tSkipBoots = {
				item_boots = true, item_phase_boots = true, item_power_treads = true,
				item_tranquil_boots = true, item_arcane_boots = true,
				-- greaves/bearing/travel are intentional upgrades, don't skip
			}

			bot.purchaseListInReverseOrder = {}
			local idx = 0
			for i = #sPurchaseList, 1, -1 do
				local itemName = sPurchaseList[i]
				local bSkip = false

				-- Already own it
				if Item.IsItemInHero(itemName) then
					bSkip = true
				-- Duplicate boots
				elseif bHasBoots and tSkipBoots[itemName] then
					bSkip = true
				-- Early game items past laning (same as ARDM)
				elseif DotaTime() > 10 * 60 and tARDMNeverRebuy[itemName] then
					bSkip = true
				end

				if not bSkip then
					idx = idx + 1
					bot.purchaseListInReverseOrder[idx] = itemName
				end
			end
		end

		-- Reset purchase state machine
		bot.currBuyingItemInPurchaseList = nil
		bot.currBuyingBasicItem = nil
		bot.currBuyingBasicItemList = {}
		bot.currBuyingBasicItemRefList = {}
		bot.currBuyingRequiredCounts = nil
		bot.rebuildCount = 0
		bot.countInvCheck = 0
		print("[PosSwap] Purchase list rebuilt with "..#bot.purchaseListInReverseOrder.." items")
	end

	if bot.lastItemPurchaseFrameProcessTime == nil then bot.lastItemPurchaseFrameProcessTime = currentTime end
	if currentTime > 30 and (currentTime - bot.lastItemPurchaseFrameProcessTime < 1) then return end
	bot.lastItemPurchaseFrameProcessTime = currentTime

	if ( GetGameState() ~= GAME_STATE_PRE_GAME and GetGameState() ~= GAME_STATE_GAME_IN_PROGRESS )
	then return	end

	if bot:IsIllusion()
	or bot:HasModifier( 'modifier_arc_warden_tempest_double' )
	or (currentTime > 0 and J.IsMeepoClone(bot))
	or bot:HasModifier('modifier_dazzle_nothl_projection_soul_debuff')
	then
		bot.purchaseListInReverseOrder = {}
		return
	end

	botLevel = bot:GetLevel()
	botGold = bot:GetGold()
	botWorth = bot:GetNetWorth()
	botMode = bot:GetActiveMode()
	botHP	= J.GetHP(bot)
	botCourierValue = bot:GetCourierValue()
	botStashValue = bot:GetStashValue()
	botDistanceFromFountain = bot:DistanceFromFountain()

	-- try to recover own dropped items (generic, not only for bear)
	local dropped = GetDroppedItemList()
	for _, d in pairs(dropped) do
		if d ~= nil and d.owner == bot and d.item ~= nil and not string.find(d.item:GetName(), 'token') then
			local dist = GetUnitToLocationDistance(bot, d.location)
			if dist > 200 and dist < 1000 then
				bot:Action_MoveToLocation(d.location)
			elseif dist <= 100 then
				bot:Action_PickUpItem(d.item)
				return
			end
		end
	end

	if bot == Utils.GetLoneDruid(bot).hero then
		local bear = Utils.GetLoneDruid(bot).bear
		if bear ~= nil then
			local hEnemyList = J.GetNearbyHeroes(bot, 1000, true, BOT_MODE_NONE)
			if #hEnemyList >= 1 then return end
			
			if not bear:IsAlive() or bear:IsChanneling() or bear:IsUsingAbility() or Utils.CountBackpackEmptySpace(bear) <= 0 then return end
			if bear:HasModifier('modifier_item_ultimate_scepter_consumed') then return end

			local bearNetworth = Item.GetItemTotalWorthInSlots(bear)
			if GetUnitToUnitDistance(bot, bear) < 400 then
				for i = 0, 9
				do
					local item = bot:GetItemInSlot( i )
					if item ~= nil
					then
						local itemName = item:GetName()
						if Utils.HasValue(Item['tEarlyConsumableItem'], itemName)
						or Utils.HasValue(Item['item_ultimate_scepter'], itemName)
						or (string.find(itemName, 'boot') and bearNetworth > 600)
						or itemName == 'item_tpscroll' and Item.HasItem(bear, 'item_tpscroll')
						then
							-- do nothing, keep it.
						elseif Utils.CountBackpackEmptySpace(bear) >= 1 then
							bot:Action_DropItem(item, bear:GetLocation())
						end
					end
				end
			end
		end
	end
	if Utils.IsBear(bot) and bot:IsAlive() then
		local dropItemList = GetDroppedItemList()
		for _, tDropItem in pairs( dropItemList )
		do
			if tDropItem.owner == Utils.GetLoneDruid(bot).hero and not string.find(tDropItem.item:GetName(), 'token')
			and not (string.find(tDropItem.item:GetName(), 'boot') and Item.HasItemWithName(bot, 'boot')) then
				local distance = GetUnitToLocationDistance(bot, tDropItem.location)
				if distance > 200 and distance < 1000 and tDropItem.owner == bot
				then
					bot:Action_MoveToLocation(tDropItem.location)
				elseif distance <= 100 then
					bot:Action_PickUpItem(tDropItem.item)
					return
				end
			end
		end
	end

	--更新队伍里是否有辅助的定位
	if Role['supportExist'] == nil then Role.UpdateSupportStatus( bot ) end

	--更新敌方是否有隐身英雄或道具的状态
	if Role['invisEnemyExist'] == false then Role.UpdateInvisEnemyStatus( bot ) end

	--更新是否出鞋的状态
	if buyBootsStatus == false
		and currentTime > lastBootsCheck + 2.0
	then
		buyBootsStatus = Item.HasBuyBoots( bot )
		lastBootsCheck = currentTime
	end

	--买小净化 (only for supports / mana-hungry casters past 3:00, max once every 90s — never drain core scaling gold!)
	if J.GetPosition(bot) >= 4
	and currentTime > 180
	and J.GetMP(bot) < 0.22
	and botDistanceFromFountain > 2200
	and botCourierValue == 0
	and currentTime > (bot._lastClarityBuyAt or -999) + 90.0
	and GetItemStockCount('item_clarity') >= 1
	and Item.GetItemCharges(bot, 'item_clarity') <= 0
	and botGold >= GetItemCost( "item_clarity" )
	then
		bot.hasBuyClarity = true
		bot._lastClarityBuyAt = currentTime
		bot:ActionImmediate_PurchaseItem( "item_clarity" )
	end

	-- Proactive invis threat check (innate invis heroes + EnemyIntel observed Shadow Blade / Silver Edge / Glimmer Cape)
	local hasInvisThreat = (Role['invisEnemyExist'] == true)
		or (WardIntel ~= nil and WardIntel.HasInvisEnemyThreat ~= nil and WardIntel.HasInvisEnemyThreat(bot) == true)
	if hasInvisThreat then
		Role['invisEnemyExist'] = true
	end

	local botPos = J.GetPosition(bot)
	local hasAnyFreeSlot = (Item.GetEmptyInventoryAmount(bot) >= 1 or Item.GetEmptyBackpackAmount(bot) >= 1)

	-- Pro Dust of Appearance buying: Pos 4, Pos 5 (up to 2), and Pos 3 (up to 1, Lv6+) whenever invis threat exists!
	if hasInvisThreat
		and hasAnyFreeSlot
		and botGold >= GetItemCost("item_dust")
		and currentTime > (bot._lastDustBuyAt or -999) + 6.0
		and ((botPos >= 4 and botLevel >= 3 and Item.GetItemCharges(bot, "item_dust") < 2)
			or (botPos == 3 and botLevel >= 6 and Item.GetItemCharges(bot, "item_dust") < 1))
	then
		local res = bot:ActionImmediate_PurchaseItem("item_dust")
		if res == PURCHASE_ITEM_SUCCESS then
			bot._lastDustBuyAt = currentTime
		end
	end

	-- ImmortalAI Pro Lane Sustain Itemization (Zero Small-Item Bloat!):
	-- 1) Build-path sustain parts from the hero's own next 3 items (zero wasted gold!)
	-- 2) Strictly capped max 1 off-build matchup item & max 2 extra consumables total
	if (J.IsInLaningPhase() or (DotaTime() < 9 * 60 and botLevel <= 7))
		and bot:IsAlive()
		and botDistanceFromFountain > 1800
		and not bot:HasModifier('modifier_elixer_healing')
		and not bot:HasModifier('modifier_filler_heal')
		and not bot:HasModifier('modifier_flask_healing')
		and not bot:HasModifier('modifier_fountain_aura_buff')
		and not bot:HasModifier('modifier_juggernaut_healing_ward_heal')
		and not bot:HasModifier('modifier_warlock_shadow_word')
		and (bot._lastLaneRegenBuyAt == nil or (DotaTime() - bot._lastLaneRegenBuyAt) >= 24.0)
	then
		local hasSlot = Item.GetEmptyInventoryAmount(bot) >= 1 or Item.GetEmptyBackpackAmount(bot) >= 1
		if hasSlot and ImmortalItems and ImmortalItems.EvaluateProLaneSustain then
			local okLS, sustainPick = pcall(ImmortalItems.EvaluateProLaneSustain, bot, botPos, Item)
			if okLS and sustainPick and sustainPick.item then
				if sustainPick.isSecret and bot:DistanceFromSecretShop() > 0 then
					-- Queue Secret Shop sustain component (e.g. Ring of Health) on top of active list so courier fetches it!
					local alreadyTop = bot.currBuyingBasicItem == sustainPick.item
						or (bot.currBuyingBasicItemList and bot.currBuyingBasicItemList[#bot.currBuyingBasicItemList] == sustainPick.item)
					if not alreadyTop and bot.currBuyingBasicItemList then
						bot.currBuyingBasicItemList[#bot.currBuyingBasicItemList + 1] = sustainPick.item
						bot.currBuyingBasicItem = sustainPick.item
						bot._lastLaneRegenBuyAt = DotaTime()
					end
				else
					local res = bot:ActionImmediate_PurchaseItem(sustainPick.item)
					if res == PURCHASE_ITEM_SUCCESS then
						bot._lastLaneRegenBuyAt = DotaTime()
						if sustainPick.isConsumable then
							bot._immortalExtraConsumables = (bot._immortalExtraConsumables or 0) + 1
						elseif not sustainPick.isBuildPath then
							bot._immortalOffBuildLaneBuys = (bot._immortalOffBuildLaneBuys or 0) + 1
						end
					end
				end
			end
		end
	end

	-- Pro Observer & Sentry Ward Purchasing (both Pos 4 and Pos 5 keep wards off stock >= 1!)
	if (botPos == 4 or botPos == 5)
		and hasAnyFreeSlot
		and currentTime > (bot._lastWardBuyAt or -999) + 3.5
	then
		-- Count accurate Observer & Sentry charges including item_ward_dispenser
		local myObsCharges = Item.GetItemCharges(bot, 'item_ward_observer')
		local mySentryCharges = Item.GetItemCharges(bot, 'item_ward_sentry')
		local dispSlot = bot:FindItemSlot('item_ward_dispenser')
		if dispSlot >= 0 and dispSlot <= 14 then
			local dispItem = bot:GetItemInSlot(dispSlot)
			if dispItem ~= nil then
				if dispItem.GetCurrentCharges then myObsCharges = myObsCharges + dispItem:GetCurrentCharges() end
				if dispItem.GetSecondaryCharges then mySentryCharges = mySentryCharges + dispItem:GetSecondaryCharges() end
			end
		end

		-- Observer Wards (free! Never leave Observers capped in shop!)
		local obsStock = GetItemStockCount('item_ward_observer')
		local obsCap = (botPos == 5) and 2 or 1
		if obsStock >= 1 and myObsCharges < obsCap then
			local shouldBuyObs = (botPos == 5) or (obsStock >= 2) or (currentTime > 60)
			if shouldBuyObs then
				local res = bot:ActionImmediate_PurchaseItem('item_ward_observer')
				if res == PURCHASE_ITEM_SUCCESS then
					bot._lastWardBuyAt = currentTime
				end
			end
		end

		-- Sentry Wards (for dewarding + invis enemies — start earlier at 1:30 vs invis, 3:00 normally!)
		local sentryStock = GetItemStockCount('item_ward_sentry')
		local sentryStartTime = hasInvisThreat and 90 or 180
		local sentryCap = hasInvisThreat and 3 or 2
		if currentTime >= sentryStartTime
			and sentryStock >= 1
			and mySentryCharges < sentryCap
			and botGold >= GetItemCost('item_ward_sentry')
			and currentTime > (bot._lastWardBuyAt or -999) + 3.5
		then
			local res = bot:ActionImmediate_PurchaseItem('item_ward_sentry')
			if res == PURCHASE_ITEM_SUCCESS then
				bot._lastWardBuyAt = currentTime
			end
		end
	end

	-- Pro Smoke of Deceit Purchasing (Pos 5 & Pos 4, stock >= 1, team-deduped, works all game!)
	if (botPos == 5 or botPos == 4)
		and hasAnyFreeSlot
		and GetItemStockCount('item_smoke_of_deceit') >= 1
		and botGold >= GetItemCost('item_smoke_of_deceit')
		and Item.GetItemCharges(bot, 'item_smoke_of_deceit') == 0
		and currentTime > (bot._lastSmokeBuyAt or -999) + 12.0
	then
		local teamHasSmoke = false
		for _, allyHero in pairs(GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}) do
			if J.IsValidHero(allyHero)
				and J.IsNotSelf(bot, allyHero)
				and J.HasItem(allyHero, 'item_smoke_of_deceit')
			then
				teamHasSmoke = true
				break
			end
		end

		if not teamHasSmoke then
			if currentTime < 0 and not initSmoke and botPos == 5 then
				local res = bot:ActionImmediate_PurchaseItem('item_smoke_of_deceit')
				if res == PURCHASE_ITEM_SUCCESS then
					initSmoke = true
					bot._lastSmokeBuyAt = currentTime
				end
			elseif currentTime >= 7 * 60 and (botPos == 5 or GetItemStockCount('item_smoke_of_deceit') >= 2) then
				local res = bot:ActionImmediate_PurchaseItem('item_smoke_of_deceit')
				if res == PURCHASE_ITEM_SUCCESS then
					bot._lastSmokeBuyAt = currentTime
				end
			end
		end
	end

	-- Blood Grenade
	if J.IsInLaningPhase()
	and (J.GetPosition(bot) == 4 or J.GetPosition(bot) == 5)
	and GetItemStockCount('item_blood_grenade') > 0
	and botLevel < 5
	and botGold >= GetItemCost('item_blood_grenade')
	and Item.GetEmptyInventoryAmount(bot) >= 3
	and Item.GetItemCharges(bot, 'item_blood_grenade') == 0
	and botStashValue > 0
	then
		bot:ActionImmediate_PurchaseItem('item_blood_grenade')
	end

	--为自己购买魔晶
	if not bot.hasBuyShard
		and GetItemStockCount( "item_aghanims_shard" ) > 0
		and botGold >= 1400
	then
		bot.hasBuyShard = true
		bot:ActionImmediate_PurchaseItem( "item_aghanims_shard" )
	end

	--防止非辅助购买魂泪
	if buyRD == false
		and currentTime < 0
	then
		buyRD = true
	end

	--死前如果会损失金钱则购买额外TP
	local tpCost = GetItemCost( "item_tpscroll" )
	if botGold >= tpCost
		and bot:IsAlive()
		and botGold < ( tpCost + botWorth / 40 )
		and botHP < 0.08
		and botHP >= 1
		and bot:WasRecentlyDamagedByAnyHero( 3.1 )
		and not HasSufficientTp()
		and Item.GetItemCharges( bot, 'item_tpscroll' ) <= 2
	then
		bot:ActionImmediate_PurchaseItem( "item_tpscroll" )
	end
	
	--正常买备用tp
	if currentTime > 4 * 60
		and botCourierValue <= 100
		and botGold >= tpCost
		and not HasSufficientTp()
		and botName ~= "npc_dota_hero_meepo" -- don't let meepo buy tp
		and botName ~= "npc_dota_hero_lone_druid_bear"
	then
		local tCharges = Item.GetItemCharges( bot, 'item_tpscroll' )
		if bot:HasModifier("modifier_teleporting") then tCharges = tCharges - 1 end
		if tCharges <= 0 or ( botLevel >= 18 and tCharges <= 1 )
		then
			if botGold >= tpCost * 2 and currentTime > 25 * 60 then
				bot:ActionImmediate_PurchaseItem( "item_tpscroll" )
			end
			bot:ActionImmediate_PurchaseItem( "item_tpscroll" )
		end
	end

	-- --辅助死前如果会损失金钱则购买粉
	if botGold >= GetItemCost( "item_dust" )
		and bot:IsAlive()
		and botLevel > 6
		and J.GetPosition(bot) >= 4
		and botGold < ( GetItemCost( "item_dust" )  + botWorth / 40 )
		and botHP < 0.06
		and bot:WasRecentlyDamagedByAnyHero( 3.1 )
		and Item.GetItemCharges( bot, 'item_dust' ) <= 1
		and Utils.CountBackpackEmptySpace(bot) >= 2
	then
		bot:ActionImmediate_PurchaseItem( "item_dust" )
	end

	--交换魂泪的位置避免过早被破坏
	if currentTime > 180
		and currentTime < 1800
		and bot.switchTime < currentTime - 5.6
	then
		local raindrop = bot:FindItemSlot( "item_infused_raindrop" )
		local raindropCharge = Item.GetItemCharges( bot, "item_infused_raindrop" )
		local nEnemyHeroes = J.GetNearbyHeroes(bot, 1600, true, BOT_MODE_NONE )
		if ( raindrop >= 0 and raindrop <= 5 )
			and ( nEnemyHeroes[1] ~= nil
				or botMode == BOT_MODE_ROSHAN
				or bot:WasRecentlyDamagedByAnyHero( 3.1 ) )
			and ( raindropCharge == 1 or raindropCharge >= 7 )
		then
			bot.switchTime = currentTime
			bot:ActionImmediate_SwapItems( raindrop, 6 )
		end
	end

	-- Pro Utility Slot Management (Fixes Ward / Dust / Smoke backpack Catch-22 deadlock!):
	-- Keep active Wards, Dust (vs invis), and Smoke in Main slots (0..5) whenever an empty slot
	-- or cheaper non-core filler (< 450g) exists in Main, so bots can ACTUALLY plant wards and pop Dust/Smoke!
	if currentTime > (bot._lastWardSwapTime or 0) + 2.5 then
		local promoteList = { 'item_ward_observer', 'item_ward_sentry', 'item_ward_dispenser', 'item_smoke_of_deceit' }
		if hasInvisThreat then
			promoteList[#promoteList + 1] = 'item_dust'
		end
		local keepInMain = {
			item_ward_observer = true, item_ward_sentry = true, item_ward_dispenser = true,
			item_dust = true, item_smoke_of_deceit = true,
		}
		for _, utilName in ipairs(promoteList) do
			local bpSlot = bot:FindItemSlot(utilName)
			if bpSlot >= 6 and bpSlot <= 8 then
				local targetMain = nil
				local lowestCost = 450
				for mainSlot = 0, 5 do
					local mItem = bot:GetItemInSlot(mainSlot)
					if mItem == nil then
						targetMain = mainSlot
						break
					else
						local mName = mItem:GetName()
						if not keepInMain[mName] then
							local c = GetItemCost(mName) or 9999
							if c < lowestCost then
								lowestCost = c
								targetMain = mainSlot
							end
						end
					end
				end
				if targetMain ~= nil then
					bot:ActionImmediate_SwapItems(bpSlot, targetMain)
					bot._lastWardSwapTime = currentTime
					break
				end
			end
		end
	end

	if ( GetGameMode() ~= 23 and botLevel > 6 and currentTime > bot.fullInvCheck + 1.0
		and (botDistanceFromFountain <= 200 or bot:DistanceFromSecretShop() <= 200 ))
		or ( GetGameMode() == 23 and botLevel > 9 and currentTime > bot.fullInvCheck + 1.0 )
	then
		local emptySlot = Item.GetEmptyInventoryAmount( bot )
		local slotToSell = nil

		local preEmpty = 2
		if botLevel <= 17 then preEmpty = 1 end
		if emptySlot <= preEmpty - 1
		then
			for i = 1, #Item['tEarlyItem']
			do
				local itemName = Item['tEarlyItem'][i]
				local itemSlot = bot:FindItemSlot( itemName )
				if itemSlot >= 0 and itemSlot <= 8
				then
					slotToSell = itemSlot
					break
				end
			end
		end


		if botWorth > 10000
			and bot:GetItemInSlot( 6 ) ~= nil
			and bot:GetItemInSlot( 7 ) ~= nil
		then
			local wand = bot:FindItemSlot( "item_magic_wand" )
			local assitItem = bot:FindItemSlot( "item_infused_raindrop" )
			if assitItem < 0 then assitItem = bot:FindItemSlot( "item_bracer" ) end
			if assitItem < 0 then assitItem = bot:FindItemSlot( "item_null_talisman" ) end
			if assitItem < 0 then assitItem = bot:FindItemSlot( "item_wraith_band" ) end
			if assitItem >= 0
				and wand >= 6
				and wand <= 8
			then
				slotToSell = assitItem
			end
		end

		if slotToSell ~= nil
		then
			bot:ActionImmediate_SellItem( bot:GetItemInSlot( slotToSell ) )
		end

		bot.fullInvCheck = currentTime
	end

	--出售过渡装备
	local countEmptyBackpack = Utils.CountBackpackEmptySpace(bot)
	if currentTime > bot.sell_time + 0.5
		and countEmptyBackpack <= 1
		and ( botDistanceFromFountain <= 100 or bot:DistanceFromSecretShop() <= 100 )
	then
		bot.sell_time = currentTime

		-- default list
		SetPairedItems(Item.sSellList)
		-- specific list
		SetPairedItems(sItemSellList)

		-- Pro mid-game slot cleanup: sell temporary lane mitigation items (Ring of Protection / Ring of Regen / Raindrop)
		-- once slots fill past 16:00, ONLY if they are not required by any remaining queued item!
		if currentTime > 16 * 60 then
			local tempLaneItems = { "item_ring_of_protection", "item_ring_of_regen", "item_infused_raindrop" }
			for _, tmpName in ipairs(tempLaneItems) do
				local tSlot = bot:FindItemSlot(tmpName)
				if tSlot >= 0 and tSlot <= 8 then
					local stillNeededForBuild = false
					if RecipeVerifier and RecipeVerifier.ExpandFullBasicRecipe and bot.purchaseListInReverseOrder then
						for qi = #bot.purchaseListInReverseOrder, math.max(1, #bot.purchaseListInReverseOrder - 3), -1 do
							local leaves = RecipeVerifier.ExpandFullBasicRecipe(bot.purchaseListInReverseOrder[qi], Item)
							for li = 1, #leaves do
								if leaves[li] == tmpName then stillNeededForBuild = true; break end
							end
							if stillNeededForBuild then break end
						end
					end
					if not stillNeededForBuild then
						bot:ActionImmediate_SellItem(bot:GetItemInSlot(tSlot))
					end
				end
			end
		end

		if botWorth > 23000 then
			if Item.HasItem( bot, "item_hand_of_midas" ) then
				bot:ActionImmediate_SellItem(bot:GetItemInSlot(bot:FindItemSlot('item_hand_of_midas')))
			end
		end

		if (currentTime > 18 * 60 or botWorth > 20000)
			and ( Item.HasItem( bot, "item_travel_boots" ) or Item.HasItem( bot, "item_travel_boots_2" ) )
		then
			for i = 1, #Item['tEarlyBoots']
			do
				local bootsSlot = bot:FindItemSlot( Item['tEarlyBoots'][i] )
				if bootsSlot >= 0
				then
					bot:ActionImmediate_SellItem( bot:GetItemInSlot( bootsSlot ) )
				end
			end
		end
	end

	if Item.HasItem(bot, 'item_mask_of_madness')
	and Item.HasItem(bot, 'item_satanic')
	then
		bot:ActionImmediate_SellItem(bot:GetItemInSlot(bot:FindItemSlot('item_mask_of_madness')))
	end

	-- Cores drop normal/great lotuses after 30min to free up slots for real items.
	-- Greater lotus (item_greater_famango) is kept by everyone — too valuable to drop.
	if currentTime > 30 * 60 and J.IsCore(bot) then
		local tDropLotus = { 'item_famango', 'item_great_famango' }
		for _, lotusName in ipairs(tDropLotus) do
			local slot = bot:FindItemSlot(lotusName)
			if slot >= 0 then
				bot:Action_DropItem(bot:GetItemInSlot(slot), bot:GetLocation())
				print("[Item] Core "..botName.." dropped "..lotusName.." (past 30min)")
			end
		end
	end

	-- ImmortalAI Matchup-Adaptive Counter Itemization (MKB, Silver Edge, Vessel, Pipe, Crimson, Nullifier, BKB, Lotus, Linken's, Gem)
	if ImmortalItems and ImmortalItems.AdaptPurchaseList then
		pcall(ImmortalItems.AdaptPurchaseList, bot, J.GetPosition(bot))
	end

	-- Proactively sanitize queue against removed/renamed patch items (runs every 8s or right after adaptation)
	if RecipeVerifier and RecipeVerifier.SanitizePurchaseQueue
		and (currentTime - (bot._lastQueueSanitizeAt or -999)) >= 8.0
	then
		bot._lastQueueSanitizeAt = currentTime
		pcall(RecipeVerifier.SanitizePurchaseQueue, bot, Item)
	end

	if #bot.purchaseListInReverseOrder == 0 then
		_resetCurrentTarget()
		bot:SetNextItemPurchaseValue( 0 )
		return
	end

	-- Helper: determine whether to post Quickbuy plan in team chat (human ally) or all chat (spectator bot-vs-bot)
	local function _announceQuickBuyPlan()
		if not (RecipeVerifier and RecipeVerifier.FormatQuickBuyPlan) then return end
		local hasHumanAlly, hasAnyHuman = false, false
		for _, pid in pairs(GetTeamPlayers(GetTeam()) or {}) do
			if not IsPlayerBot(pid) then hasHumanAlly = true; hasAnyHuman = true; break end
		end
		if not hasAnyHuman then
			for _, pid in pairs(GetTeamPlayers(GetOpposingTeam()) or {}) do
				if not IsPlayerBot(pid) then hasAnyHuman = true; break end
			end
		end
		-- Team chat if a human is on our team; All chat if spectating a pure bot-vs-bot match!
		if hasHumanAlly or (not hasAnyHuman) then
			local okF, planStr = pcall(RecipeVerifier.FormatQuickBuyPlan, bot, 4, Item)
			if okF and type(planStr) == "string" and planStr ~= "" then
				local bAllChat = not hasHumanAlly
				bot:ActionImmediate_Chat("[Pos" .. tostring(J.GetPosition(bot)) .. "] " .. planStr, bAllChat)
			end
		end
	end

	-- Keep Quickbuy next-4 planned items fresh & synced to native spectator next-item gold indicator
	if RecipeVerifier and RecipeVerifier.GetQuickBuyPreview
		and (currentTime - (bot._lastQuickBuySyncAt or -999)) >= 3.0
	then
		bot._lastQuickBuySyncAt = currentTime
		local okQB, qbList = pcall(RecipeVerifier.GetQuickBuyPreview, bot, 4, Item)
		if okQB and type(qbList) == "table" and qbList[1] then
			if qbList[1].remainingCost > 0 then
				bot:SetNextItemPurchaseValue(qbList[1].remainingCost)
			end
			-- Staggered opening Quickbuy plan (once per hero at 6..24s after horn)
			local slotOffset = (bot:GetPlayerID() % 5) * 2.5 + (GetTeam() == TEAM_DIRE and 1.25 or 0.0)
			if not bot._immortalAnnouncedOpeningQB and currentTime > 6 + slotOffset and currentTime < 40 then
				bot._immortalAnnouncedOpeningQB = true
				_announceQuickBuyPlan()
			end
		end
	end

	-- Periodic Item Completion Checker & Self-Healer (unlocks combine-locks, clears 9/9 full-inv deadlocks,
	-- dispatches stashed parts in slots 9..14, and heals Dota 2 backpack auto-combine glitches!)
	if RecipeVerifier and RecipeVerifier.AuditAndHealIncompleteItems
		and bot.currBuyingItemInPurchaseList ~= nil
		and (currentTime - (bot._lastHealAuditAt or -999)) >= 1.8
	then
		bot._lastHealAuditAt = currentTime
		pcall(RecipeVerifier.AuditAndHealIncompleteItems, bot, Item, bot.theCourier)
	end

	-- Only skip raw boots of speed when we already have ANY boots.
	-- All upgraded boots (treads, phase, arcane, tranquil, greaves, travel,
	-- bearing) are intentional build items and must NEVER be skipped.
	local tRawBootsOnly = {
		item_boots = true,
	}

	if bot.currBuyingItemInPurchaseList == nil
	and #bot.currBuyingBasicItemList == 0
	then
		-- Sanitize any newly-promoted items before picking target
		if RecipeVerifier and RecipeVerifier.SanitizePurchaseQueue then
			pcall(RecipeVerifier.SanitizePurchaseQueue, bot, Item)
		end

		-- Orphaned half-built item recovery: if bot already owns >=2 parts (>=450g) of a queued
		-- incomplete item, promote it to top so the hero finishes what it started!
		if RecipeVerifier and RecipeVerifier.FindOrphanedIncompleteTarget then
			local okOrph, orphIdx = pcall(RecipeVerifier.FindOrphanedIncompleteTarget, bot, Item)
			if okOrph and type(orphIdx) == "number" and orphIdx >= 1 and orphIdx < #bot.purchaseListInReverseOrder then
				local promoted = table.remove(bot.purchaseListInReverseOrder, orphIdx)
				bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder + 1] = promoted
			end
		end

		-- Skip duplicate basic boots AND any items removed/invalid in the current Dota 2 patch
		while #bot.purchaseListInReverseOrder > 0 do
			local nextItem = bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder]
			if tRawBootsOnly[nextItem] and (Item.HasBuyBoots(bot)
				or Item.HasItem(bot, 'item_guardian_greaves')
				or Item.HasItem(bot, 'item_travel_boots')
				or Item.HasItem(bot, 'item_travel_boots_2')
				or Item.HasItem(bot, 'item_boots_of_bearing'))
			then
				print("[Purchase] Skipping "..nextItem.." — already have boots")
				bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder] = nil
			elseif RecipeVerifier and not RecipeVerifier.IsItemValidInCurrentPatch(nextItem, Item) then
				local rep = RecipeVerifier.ResolveValidItemOrReplacement and RecipeVerifier.ResolveValidItemOrReplacement(nextItem, Item)
				if rep then
					bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder] = rep
					break
				else
					print("[Purchase] Skipping "..tostring(nextItem).." — not valid in current patch")
					bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder] = nil
				end
			else
				break
			end
		end
		if #bot.purchaseListInReverseOrder == 0 then
			_resetCurrentTarget()
			bot:SetNextItemPurchaseValue(0)
			return
		end

		bot.currBuyingItemInPurchaseList = bot.purchaseListInReverseOrder[#bot.purchaseListInReverseOrder]
		local basicItemTable, exactReqCounts
		if RecipeVerifier and RecipeVerifier.ComputeMissingBasicComponents then
			basicItemTable, exactReqCounts = RecipeVerifier.ComputeMissingBasicComponents(bot.currBuyingItemInPurchaseList, bot, Item)
		else
			basicItemTable = Item.GetBasicItems( { bot.currBuyingItemInPurchaseList } )
			exactReqCounts = _buildRequiredCounts(basicItemTable)
		end
		-- original behavior: reverse-half interleave to spread purchases
		for i = 1, math.ceil( #basicItemTable / 2 )
		do
			bot.currBuyingBasicItemList[i] = basicItemTable[#basicItemTable-i+1]
			bot.currBuyingBasicItemList[#basicItemTable-i+1] = basicItemTable[i]
		end
		bot.currBuyingBasicItemRefList = Utils.Deepcopy(bot.currBuyingBasicItemList)
		-- exact leaf target counts from live patch recipe (handles 2x Gauntlets for Soul Ring, etc.)
		bot.currBuyingRequiredCounts = exactReqCounts or _buildRequiredCounts(bot.currBuyingBasicItemRefList)
		-- proactively drop already-satisfied components to avoid overbuying
		_popIfNoLongerNeeded()
		-- Refresh Quickbuy preview immediately upon selecting new target
		if RecipeVerifier and RecipeVerifier.GetQuickBuyPreview then
			pcall(RecipeVerifier.GetQuickBuyPreview, bot, 4, Item)
		end
	end

	-- Helper: safely remove a specific item from purchaseListInReverseOrder (even if counter-items were inserted above it!)
	local function _removeFromPurchaseQueue(targetName)
		local rev = bot.purchaseListInReverseOrder
		if not rev or #rev == 0 then return end
		if rev[#rev] == targetName then
			rev[#rev] = nil
			return
		end
		for idx = #rev, 1, -1 do
			if rev[idx] == targetName then
				table.remove(rev, idx)
				return
			end
		end
		-- Fallback: pop top
		rev[#rev] = nil
	end

	-- Anti-stash deadlock across ALL stash slots 9..14 (not just slot 14!):
	if botStashValue > 0 and bot.theCourier ~= nil and GetCourierState(bot.theCourier) == COURIER_STATE_AT_BASE then
		bot:ActionImmediate_Courier(bot.theCourier, COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS)
	end

	if #bot.currBuyingBasicItemList == 0
	then
		local currTarget = bot.currBuyingItemInPurchaseList
		local realTarget = (RecipeVerifier and RecipeVerifier.ResolveRealItemName(currTarget)) or currTarget
		local isDone = currTarget == nil
			or Item.IsItemInHero( currTarget )
			or (realTarget ~= currTarget and Item.IsItemInHero( realTarget ))
			or currTarget == "item_aghanims_shard"
			or (
				bot == Utils.GetLoneDruid(bot).hero
				and Utils.GetLoneDruid(bot).bear ~= nil
				and Item.GetItemTotalWorthInSlots(Utils.GetLoneDruid(bot).bear) < 28000
				and Item.IsItemInTargetHero(currTarget, Utils.GetLoneDruid(bot).bear)
			)

		-- Fast anti-deadlock timeout (never tick down while courier is actively flying components to hero!)
		local maxWaitTicks = (GetGameMode() == GAMEMODE_ARDM) and 10 or 18
		if isDone or (bot.countInvCheck >= maxWaitTicks and botCourierValue == 0) then
			local completedBigItem = isDone and realTarget and (GetItemCost(realTarget) or 0) >= 2000
			bot.countInvCheck = 0
			bot.rebuildCount = 0
			_removeFromPurchaseQueue(currTarget)
			_resetCurrentTarget()
			-- Announce updated next-4 Quickbuy plan cleanly when completing a major core item (>= 2000g)
			if completedBigItem then
				_announceQuickBuyPlan()
			end
		elseif currentTime > bot.lastInvCheck + 1.0 then
			bot.lastInvCheck = currentTime
			-- Always run completion healer before deciding an item is missing or stuck!
			local healAct = "none"
			if RecipeVerifier and RecipeVerifier.AuditAndHealIncompleteItems then
				local okH, act = pcall(RecipeVerifier.AuditAndHealIncompleteItems, bot, Item, bot.theCourier)
				if okH and type(act) == "string" then healAct = act end
			end
			if healAct == "completed" then
				bot.countInvCheck = maxWaitTicks
			elseif healAct == "unlocked_combine" or healAct == "freed_slot" or healAct == "swapped_to_combine" or healAct == "dispatched_courier" or healAct == "refreshed_recipe" then
				-- Give the game engine 1 tick to process the combine / courier action!
				bot.lastInvCheck = currentTime
			else
				local isOutfit = currTarget and string.find(currTarget, "_outfit") ~= nil
				if isOutfit then
					-- Outfits are early bundles; once their basic list is empty, advance cleanly after a brief 4s check!
					bot.countInvCheck = bot.countInvCheck + 4
				elseif botCourierValue > 0 then
					-- Courier is actively delivering components! Do NOT abandon the item while courier is in flight.
					bot.lastInvCheck = currentTime
				elseif bot.rebuildCount < 2 and botName ~= "npc_dota_hero_lone_druid" then
					bot.rebuildCount = bot.rebuildCount + 1
					-- Live patch-proof verification: re-query Valve's GetItemComponents() & exact owned inventory!
					if RecipeVerifier and RecipeVerifier.VerifyItemCompletion then
						local diag = RecipeVerifier.VerifyItemCompletion(currTarget, bot, bot.currBuyingBasicItemRefList, Item)
						if not diag.valid or diag.completed then
							bot.countInvCheck = maxWaitTicks
						elseif diag.missing and #diag.missing > 0 then
							bot.currBuyingBasicItemList = diag.missing
							bot.currBuyingRequiredCounts = diag.reqCounts
							_popIfNoLongerNeeded()
						else
							bot.countInvCheck = bot.countInvCheck + 2
						end
					else
						local refList = bot.currBuyingBasicItemRefList or {}
						local neededMap = _buildRequiredCounts(refList)
						local missingList = {}
						for compName, reqCnt in pairs(neededMap) do
							local ownedCnt = _countOwnedEverywhere(bot, compName)
							for _ = ownedCnt + 1, reqCnt do
								missingList[#missingList + 1] = compName
							end
						end
						if #missingList > 0 then
							bot.currBuyingBasicItemList = missingList
							bot.currBuyingRequiredCounts = neededMap
							_popIfNoLongerNeeded()
						else
							bot.countInvCheck = bot.countInvCheck + 2
						end
					end
				else
					-- Always advance anti-deadlock counter so a stuck item NEVER freezes purchasing forever!
					bot.countInvCheck = bot.countInvCheck + 2
				end
			end
		end
	elseif #bot.currBuyingBasicItemList > 0
	then
		bot.countInvCheck = 0
		if bot.currBuyingBasicItem == nil
		then
			bot.currBuyingBasicItem = _popIfNoLongerNeeded()
		else
			if GetGameMode() == 23
			then
				TurboModeGeneralPurchase()
			else
				GeneralPurchase()
			end
		end
	end

end

function SetPairedItems(itemList)
	for i = 2 , #itemList, 2
	do
		local nNewSlot = bot:FindItemSlot( itemList[i - 1] )
		local nOldSlot = bot:FindItemSlot( itemList[i] )
		if nNewSlot >= 0 and nOldSlot >= 0
		then
			bot:ActionImmediate_SellItem( bot:GetItemInSlot( nOldSlot ) )
		end
	end
end

function IsThereHealingInStash(unit)
	local amount = 0

	for i = 9, 14
	do
		local item = unit:GetItemInSlot(i)
		if item ~= nil
		then
			if string.find(item:GetName(), 'item_flask')
			or string.find(item:GetName(), 'item_tango')
			or string.find(item:GetName(), 'item_bottle')
			then
				amount = amount + 1
			end
		end
	end

	return amount > 0
end

X.ItemPurchaseThink = ItemPurchaseThink

return X
