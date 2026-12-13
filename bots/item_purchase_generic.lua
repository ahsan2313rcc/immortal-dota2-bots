--------------------------------------------------------------------------------
-- ImmortalAI: Intelligent Shop Purchasing, Support Vision Economy & Slot Micro
-- Entry point loaded directly by Dota 2 (`item_purchase_generic.lua`).
-- Handles component buying, TP scroll upkeep, support wards/sentries/dust/smoke,
-- late-game buyback gold discipline, backpack swapping, and smart selling.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local R  = require(GetScriptDirectory() .. "/core/roles")
local TB = require(GetScriptDirectory() .. "/core/team_brain")
local IB = require(GetScriptDirectory() .. "/core/item_builds")

local botBuilds = {}
local lastShopThink = {}
local lastWardBuy = {}
local lastSmokeBuy = {}
local lastDustBuy = {}

local function getBuildForBot(bot)
    local pid = bot:GetPlayerID()
    if not botBuilds[pid] then
        botBuilds[pid] = {
            targets = IB.GenerateTargetBuild(bot),
            index = 1,
            lastRegenCheck = -999,
        }
    end
    return botBuilds[pid]
end

-- Returns an item's rough value for deciding main-slot vs backpack placement
local function getSlotValue(item)
    if not item then return -1 end
    local name = item:GetName()
    if name == "item_aegis" then return 99999 end
    if name == "item_gem" then return 8000 end
    if name == "item_ward_observer" or name == "item_ward_sentry" or name == "item_ward_dispenser" then
        return 1200
    end
    if name == "item_dust" or name == "item_smoke_of_deceit" then
        return 900
    end
    if string.find(name, "^item_recipe_") then
        return 10
    end
    return GetItemCost and (GetItemCost(name) or 100) or 100
end

-- Automatically promotes higher-value items out of backpack into main 6 slots
local function optimizeInventorySlots(bot)
    if not bot:IsAlive() then return end
    local lowestMainSlot, lowestMainVal = -1, 999999
    for s = C.SLOT_MAIN_FIRST, C.SLOT_MAIN_LAST do
        local it = bot:GetItemInSlot(s)
        local v = getSlotValue(it)
        if v < lowestMainVal then
            lowestMainVal = v
            lowestMainSlot = s
        end
    end

    local highestBpSlot, highestBpVal = -1, -1
    for s = C.SLOT_BACKPACK_FIRST, C.SLOT_BACKPACK_LAST do
        local it = bot:GetItemInSlot(s)
        if it then
            local v = getSlotValue(it)
            if v > highestBpVal then
                highestBpVal = v
                highestBpSlot = s
            end
        end
    end

    if highestBpSlot >= 0 and lowestMainSlot >= 0 and highestBpVal > (lowestMainVal + 150) then
        bot:ActionImmediate_SwapItems(lowestMainSlot, highestBpSlot)
    end
end

-- Sells lowest-value early-game junk when inventory is full and near fountain/shop
local function sellObsoleteItemIfFull(bot)
    if U.CountEmptyInventorySlots(bot) > 0 then return false end
    if bot:DistanceFromFountain() > 1400 then return false end

    for i = 1, #IB.ITEM_SELL_ORDER do
        local name = IB.ITEM_SELL_ORDER[i]
        local item, slot = U.FindAnyItem(bot, name)
        if item and slot >= C.SLOT_MAIN_FIRST and slot <= C.SLOT_BACKPACK_LAST then
            bot:ActionImmediate_SellItem(item)
            return true
        end
    end
    return false
end

-- Maintain TP scrolls, support Observer/Sentry wards, Dust vs invis, Smoke
local function tryBuyUtilityConsumables(bot)
    local pid = bot:GetPlayerID()
    local role = R.GetBotRole(bot)
    local dt = DotaTime()
    local gold = bot:GetGold()

    -- 1. Always carry at least 1 TP scroll after 1:30 (unless owning Boots of Travel)
    if dt > 90
        and not U.HasItemAnywhere(bot, "item_travel_boots")
        and not U.HasItemAnywhere(bot, "item_travel_boots_2") then
        local tp = bot:GetItemInSlot(C.SLOT_TP)
        local charges = tp and (tp:GetCurrentCharges() or 0) or 0
        if charges < 1 and not U.HasItemAnywhere(bot, "item_tpscroll") and gold >= 100 then
            bot:ActionImmediate_PurchaseItem("item_tpscroll")
            return true
        end
    end

    -- 2. Observer Wards (FREE! Pos 5 and Pos 4 prioritize; any hero helps if stock >= 2)
    local obsStock = GetItemStockCount and GetItemStockCount("item_ward_observer") or 0
    if obsStock > 0 and U.CountEmptyInventorySlots(bot) >= 1 then
        local wantsObs = (role == C.ROLE_SUPPORT)
            or (role == C.ROLE_ROAM and dt > 120)
            or (obsStock >= 3 and dt > 600)
        if wantsObs and (dt - (lastWardBuy[pid] or -999)) > 15 then
            bot:ActionImmediate_PurchaseItem("item_ward_observer")
            lastWardBuy[pid] = dt
            return true
        end
    end

    -- 3. Support-only utility buys (Sentry Wards, Dust vs invis, Smoke of Deceit)
    if R.IsSupport(bot) and U.CountEmptyInventorySlots(bot) >= 1 then
        local threats = TB.GetEnemyThreats(bot:GetTeam())

        -- Dust of Appearance against invisible enemies
        if threats.invisCount >= 1 and dt > 240
            and not U.HasItemInInventory(bot, "item_dust")
            and gold >= 80 and (dt - (lastDustBuy[pid] or -999)) > 45 then
            bot:ActionImmediate_PurchaseItem("item_dust")
            lastDustBuy[pid] = dt
            return true
        end

        -- Sentry Wards for dewarding & invis detection
        local sentryStock = GetItemStockCount and GetItemStockCount("item_ward_sentry") or 0
        local wantsSentry = (threats.invisCount >= 1 and dt > 180) or (dt > 420 and role == C.ROLE_SUPPORT)
        if wantsSentry and sentryStock > 0 and gold >= 50
            and not U.HasItemInInventory(bot, "item_ward_sentry")
            and (dt - (lastWardBuy[pid] or -999)) > 35 then
            bot:ActionImmediate_PurchaseItem("item_ward_sentry")
            lastWardBuy[pid] = dt
            return true
        end

        -- Smoke of Deceit for Immortal-style coordinated ganks (mid-game)
        local smokeStock = GetItemStockCount and GetItemStockCount("item_smoke_of_deceit") or 0
        if dt > 480 and smokeStock >= 2 and gold >= 50
            and not U.HasItemInInventory(bot, "item_smoke_of_deceit")
            and (dt - (lastSmokeBuy[pid] or -999)) > 120 then
            bot:ActionImmediate_PurchaseItem("item_smoke_of_deceit")
            lastSmokeBuy[pid] = dt
            return true
        end
    end

    -- 4. Emergency lane regen (buy 1 extra Tango if low HP in early laning & out of regen)
    if dt > 60 and dt < 420 and U.GetHealthPct(bot) < 0.55 and gold >= 90
        and not U.HasItemAnywhere(bot, "item_tango")
        and not U.HasItemAnywhere(bot, "item_flask")
        and U.CountEmptyInventorySlots(bot) >= 1 then
        local state = getBuildForBot(bot)
        if (dt - state.lastRegenCheck) > 75 then
            state.lastRegenCheck = dt
            bot:ActionImmediate_PurchaseItem("item_tango")
            return true
        end
    end

    return false
end

--------------------------------------------------------------------------------
-- Dota 2 Engine Callback: ItemPurchaseThink
--------------------------------------------------------------------------------
function ItemPurchaseThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end

    local pid = bot:GetPlayerID()
    local now = GameTime()
    if lastShopThink[pid] and (now - lastShopThink[pid]) < C.SHOP_THINK_INTERVAL then
        return
    end
    lastShopThink[pid] = now

    -- Keep best items in main 6 slots & clear junk when full
    optimizeInventorySlots(bot)
    sellObsoleteItemIfFull(bot)

    -- Buy essential consumables/wards/TPs first
    if tryBuyUtilityConsumables(bot) then
        return
    end

    local buildState = getBuildForBot(bot)
    local targets = buildState.targets
    if not targets or buildState.index > #targets then
        bot:SetNextItemPurchaseValue(0)
        return
    end

    -- Advance past completed target items (handles consumables already used after laning too)
    local dt = DotaTime()
    local ownedCounts = IB.GetOwnedItemCounts(bot)
    local nextComponent = nil

    while buildState.index <= #targets do
        local targetItem = targets[buildState.index]
        -- Skip early consumables once we're past laning phase
        if dt > 360 and (targetItem == "item_tango" or targetItem == "item_faerie_fire"
            or targetItem == "item_branches" or targetItem == "item_blood_grenade") then
            buildState.index = buildState.index + 1
        elseif targetItem == "item_aghanims_shard" and dt < 900 then
            -- Aghanim's Shard unlocks at 15:00
            buildState.index = buildState.index + 1
        else
            local comp = IB.GetNextComponentForTarget(bot, targetItem, ownedCounts)
            if comp == nil then
                buildState.index = buildState.index + 1
            else
                nextComponent = comp
                break
            end
        end
    end

    if not nextComponent then
        bot:SetNextItemPurchaseValue(0)
        return
    end

    local cost = GetItemCost(nextComponent) or 0
    bot:SetNextItemPurchaseValue(cost)

    if cost <= 0 or bot:GetGold() < cost then
        return
    end

    -- Late-game Buyback Discipline (past 32 min, cores save buyback gold when alive!)
    if dt > 1920 and bot:IsAlive() and R.IsCore(bot) and bot:HasBuyback() then
        local bbCost = bot:GetBuybackCost() or 0
        if (bot:GetGold() - cost) < bbCost and cost < 2000 then
            return
        end
    end

    -- Secret shop check: if item requires secret shop, courier or hero must be at secret shop
    if IsItemPurchasedFromSecretShop and IsItemPurchasedFromSecretShop(nextComponent) then
        if bot:DistanceFromSecretShop() > 0 then
            -- Let CourierManager or secret_shop mode handle secret shop pickup!
            return
        end
    end

    local result = bot:ActionImmediate_PurchaseItem(nextComponent)
    if result == PURCHASE_ITEM_SUCCESS then
        -- If it was a one-time consumable target (tango/faerie/grenade), advance immediately
        local currentTarget = targets[buildState.index]
        if nextComponent == currentTarget and (
            currentTarget == "item_tango"
            or currentTarget == "item_faerie_fire"
            or currentTarget == "item_blood_grenade"
            or currentTarget == "item_aghanims_shard"
        ) then
            buildState.index = buildState.index + 1
        end
    end
end
