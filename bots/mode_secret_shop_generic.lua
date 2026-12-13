--------------------------------------------------------------------------------
-- ImmortalAI: Secret Shop Fallback Mode (`mode_secret_shop_generic.lua`)
-- Only triggers when the bot can afford a Secret Shop component AND its courier
-- is dead (normally CourierManager fetches Secret Shop items automatically!).
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local CM = require(GetScriptDirectory() .. "/core/courier_manager")
local IB = require(GetScriptDirectory() .. "/core/item_builds")

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.45 then return C.DESIRE_NONE end

    -- Let courier handle Secret Shop whenever alive
    local courier = CM.GetBotCourier(bot)
    if courier and GetCourierState(courier) ~= COURIER_STATE_DEAD then
        return C.DESIRE_NONE
    end

    local nextVal = bot:GetNextItemPurchaseValue() or 0
    if nextVal <= 0 or bot:GetGold() < nextVal then
        return C.DESIRE_NONE
    end

    local targets = IB.GenerateTargetBuild(bot)
    local owned = IB.GetOwnedItemCounts(bot)
    for i = 1, #targets do
        local comp = IB.GetNextComponentForTarget(bot, targets[i], owned)
        if comp then
            if IsItemPurchasedFromSecretShop and IsItemPurchasedFromSecretShop(comp) then
                if bot:DistanceFromSecretShop() < 3200 then
                    return C.DESIRE_MODERATE + 0.05
                end
            end
            break
        end
    end

    return C.DESIRE_NONE
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end
    local team = bot:GetTeam()
    local shopLoc = GetShopLocation(team, SHOP_SECRET)
    if shopLoc then
        bot:Action_MoveToLocation(shopLoc)
    end
end
