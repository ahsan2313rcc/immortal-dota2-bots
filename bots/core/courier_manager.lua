--------------------------------------------------------------------------------
-- ImmortalAI: Safe Courier Micro & Secret Shop Delivery Manager
-- Manages personal courier delivery, Secret Shop component purchasing,
-- threat avoidance (retreating courier when enemies are close), and Speed Burst.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local IB = require(GetScriptDirectory() .. "/core/item_builds")

local CM = {}

local lastCourierAction = {}

-- Returns the bot's personal courier (Dota 2 assigns 1 courier per player)
function CM.GetBotCourier(bot)
    local num = GetNumCouriers and GetNumCouriers() or 0
    if num <= 0 then return nil end
    local pid = bot:GetPlayerID()
    -- Player slots 0..4 (Radiant) or 5..9 (Dire) map to courier index 0..4
    for i = 0, num - 1 do
        local c = GetCourier(i)
        if c and c:GetPlayerID() == pid then
            return c
        end
    end
    return GetCourier(0)
end

local function isCourierInDanger(courier)
    if not U.IsValidUnit(courier) then return false end
    local cLoc = courier:GetLocation()
    if GetUnitList then
        local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #enemies do
            local eh = enemies[i]
            if U.IsValidEnemy(eh) and U.Dist2D(cLoc, eh:GetLocation()) < 850 then
                return true
            end
        end
        if UNIT_LIST_ENEMY_BUILDINGS then
            local buildings = GetUnitList(UNIT_LIST_ENEMY_BUILDINGS) or {}
            for i = 1, #buildings do
                local b = buildings[i]
                if U.IsValidUnit(b) and b:IsTower() and U.Dist2D(cLoc, b:GetLocation()) < 900 then
                    return true
                end
            end
        end
    end
    return false
end

local function needsSecretShopPurchase(bot)
    local nextVal = bot:GetNextItemPurchaseValue() or 0
    if nextVal <= 0 or bot:GetGold() < nextVal then
        return false, nil
    end
    local targets = IB.GenerateTargetBuild(bot)
    local owned = IB.GetOwnedItemCounts(bot)
    for i = 1, #targets do
        local comp = IB.GetNextComponentForTarget(bot, targets[i], owned)
        if comp then
            if IsItemPurchasedFromSecretShop and IsItemPurchasedFromSecretShop(comp) then
                if bot:GetGold() >= (GetItemCost(comp) or 99999) then
                    return true, comp
                end
            end
            return false, comp
        end
    end
    return false, nil
end

function CM.Think(bot)
    if not bot or bot:IsIllusion() then return end
    local pid = bot:GetPlayerID()
    local now = GameTime()
    if lastCourierAction[pid] and (now - lastCourierAction[pid]) < 0.75 then
        return
    end
    lastCourierAction[pid] = now

    local courier = CM.GetBotCourier(bot)
    if not courier or not U.IsValidUnit(courier) then return end

    local state = GetCourierState(courier)
    if state == COURIER_STATE_DEAD then return end

    -- 1. Emergency Courier Escape: NEVER feed the courier!
    if isCourierInDanger(courier) then
        if COURIER_ACTION_BURST then
            bot:ActionImmediate_Courier(courier, COURIER_ACTION_BURST)
        end
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_RETURN)
        return
    end

    -- 2. Secret Shop Automation via Courier
    local wantSecret, secretItem = needsSecretShopPurchase(bot)
    if wantSecret and secretItem then
        if courier:DistanceFromSecretShop() == 0 then
            bot:ActionImmediate_PurchaseItem(secretItem)
            bot:ActionImmediate_Courier(courier, COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS)
            return
        elseif state == COURIER_STATE_AT_BASE or state == COURIER_STATE_IDLE then
            bot:ActionImmediate_Courier(courier, COURIER_ACTION_SECRET_SHOP)
            return
        end
    end

    -- 3. Deliver items from stash / courier when bot is alive and out of fountain
    local stashVal = bot:GetStashValue() or 0
    local courierVal = bot:GetCourierValue() or 0
    local botSafe = bot:IsAlive() and bot:DistanceFromFountain() > 1400
    local nearEnemies = bot:GetNearbyHeroes(900, true, BOT_MODE_NONE) or {}

    if (stashVal > 0 or courierVal > 0) and botSafe then
        -- Don't fly courier right into a 3v1 enemy dive unless carrying a game-saving item
        if #nearEnemies >= 2 and courierVal < 2500 and stashVal < 2500 then
            if state == COURIER_STATE_DELIVERING_ITEMS then
                bot:ActionImmediate_Courier(courier, COURIER_ACTION_RETURN)
            end
            return
        end

        if state == COURIER_STATE_AT_BASE or state == COURIER_STATE_IDLE then
            if stashVal > 0 then
                bot:ActionImmediate_Courier(courier, COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS)
            elseif courierVal > 0 then
                bot:ActionImmediate_Courier(courier, COURIER_ACTION_TRANSFER_ITEMS)
            end
            return
        elseif state == COURIER_STATE_DELIVERING_ITEMS then
            -- Use Speed Burst when carrying meaningful items
            if (courierVal >= 600 or stashVal >= 600) and COURIER_ACTION_BURST then
                bot:ActionImmediate_Courier(courier, COURIER_ACTION_BURST)
            end
            return
        end
    end

    -- 4. Return idle courier safely to base
    if state == COURIER_STATE_IDLE and courier:DistanceFromFountain() > 1200 then
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_RETURN)
    end
end

return CM
