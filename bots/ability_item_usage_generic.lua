--------------------------------------------------------------------------------
-- ImmortalAI: Ability, Item, Level-Up, Courier & Buyback Entry Point
-- Loaded directly by Dota 2 Bot Engine (`ability_item_usage_generic.lua`).
--------------------------------------------------------------------------------

local AE = require(GetScriptDirectory() .. "/core/ability_engine")
local IU = require(GetScriptDirectory() .. "/core/item_usage")
local SB = require(GetScriptDirectory() .. "/core/skill_builds")
local CM = require(GetScriptDirectory() .. "/core/courier_manager")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

function AbilityUsageThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end

    -- TeamBrain Glyph check (cheap & throttled)
    TB.TrySmartGlyph(bot)

    -- 1. Clutch survival/defensive reactions fire first
    if IU.ThinkDefensive(bot) then
        return
    end
    -- 2. Multi-step hero ability + item combos (Blink->RP, Atos->Seal->Flare, Eul's->LSA, Bex combos!)
    if AE.ThinkHeroCombo(bot) then
        return
    end
    -- 3. Generic offensive & utility active items
    if IU.Think(bot) then
        return
    end
    -- 4. Introspective generic abilities (for all 128 heroes)
    AE.ThinkGeneric(bot)
end

function ItemUsageThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end
    IU.Think(bot)
end

function AbilityLevelUpThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end
    SB.Think(bot)
end

function CourierUsageThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end
    CM.Think(bot)
end

function BuybackUsageThink()
    local bot = GetBot()
    if not bot or bot:IsIllusion() then return end
    if TB.ShouldBuyback(bot) then
        bot:ActionImmediate_Buyback()
    end
end
