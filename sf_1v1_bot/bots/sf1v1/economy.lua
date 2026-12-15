--------------------------------------------------------------------------------
-- OpenSF 1v1: Strict-Rules Economy, Personal Courier Ferrying, Skill Leveling,
--             Power Treads Switching & Clutch Consumables (Faerie/Wand/Salve/Mango)
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local EC = {}

-- Pro 1v1 SF Strict Item Progression (NO Bottle, NO Raindrops, NO Soul Ring when STRICT_1V1_RULES=true!)
-- Max Lv1 damage (+10 dmg!) -> Stick -> 2x Wraith Band -> Boots -> Wand -> Power Treads -> Blight Stone
-- -> Dragon Lance (+150 range dominance!) -> Eul's (Requiem one-shot) -> Blink -> BKB!
local CORE_BUILD_STRICT = {
    -- Starting 590g: 2x Slippers (+6 Agi) + Circlet (+2 all) + Faerie (+2 dmg / +85 HP) + Tango!
    "item_faerie_fire",
    "item_slippers",
    "item_slippers",
    "item_circlet",
    "item_tango",
    -- Early 1v1 snowball: Magic Stick (charges from Raze wars!) -> Wraith Band #1 -> Wraith Band #2
    "item_magic_stick",
    "item_recipe_wraith_band",
    "item_circlet",
    "item_recipe_wraith_band",
    -- Boots of Speed (mandatory for Raze dodging + Triple-Raze chase!)
    "item_boots",
    -- Finish Magic Wand cleanly using recipe (frees slots, 20 max charges!)
    "item_branches",
    "item_branches",
    "item_recipe_magic_wand",
    -- Power Treads (INT/STR/AGI tread-switching!)
    "item_gloves",
    "item_boots_of_elves",
    -- Blight Stone (-2 armor melts enemy SF & Mid T1 tower!)
    "item_blight_stone",
    -- Dragon Lance (+150 attack range = uncontested harass & safe T1 tower chip!)
    "item_boots_of_elves",
    "item_boots_of_elves",
    "item_ogre_axe",
    -- Eul's Scepter (100-to-0 Requiem one-shot + dodge enemy Razes/Requiem!)
    "item_wind_lace",
    "item_void_stone",
    "item_staff_of_wizardry",
    "item_recipe_cyclone",
    -- Blink Dagger (instant Blink -> Eul's -> Requiem!)
    "item_blink",
    -- Black King Bar (unstoppable late-1v1 manfight!)
    "item_ogre_axe",
    "item_mithril_hammer",
    "item_recipe_black_king_bar",
}

local state = {
    buildIdx          = 1,
    lastCourierCmdAt  = -99,
    lastPurchaseAt    = -99,
    lastSalveBuyAt    = -99,
    lastMangoBuyAt    = -99,
    lastFaerieBuyAt   = -99,
    lastTreadSwitchAt = -99,
    treadMode         = "agi", -- "str"=0, "int"=1, "agi"=2 in Dota 2 Power Treads stat enum!
}

function EC.ResetForTest()
    state = {
        buildIdx          = 1,
        lastCourierCmdAt  = -99,
        lastPurchaseAt    = -99,
        lastSalveBuyAt    = -99,
        lastMangoBuyAt    = -99,
        lastFaerieBuyAt   = -99,
        lastTreadSwitchAt = -99,
        treadMode         = "agi",
    }
end

local function countItemOwned(bot, itemName)
    if not M.IsValid(bot) or not bot.GetItemInSlot then return 0 end
    local cnt = 0
    for sl = 0, 14 do -- main (0-5), backpack (6-8), stash (9-14)
        local it = bot:GetItemInSlot(sl)
        if it and it.GetName and it:GetName() == itemName then
            cnt = cnt + 1
        end
    end
    return cnt
end

local function countFreeMainSlots(bot)
    if not M.IsValid(bot) or not bot.GetItemInSlot then return 0 end
    local free = 0
    for sl = 0, 5 do
        if bot:GetItemInSlot(sl) == nil then free = free + 1 end
    end
    return free
end

--------------------------------------------------------------------------------
-- 1. Optimal 1v1 SF Skill Leveling (Necromastery -> Raze -> Raze -> Necro -> Raze -> Requiem)
--------------------------------------------------------------------------------
function EC.LevelUpAbilities(bot)
    if not M.IsValid(bot) then return false end
    local pts = (bot.GetAbilityPoints and bot:GetAbilityPoints()) or 0
    if pts <= 0 then return false end

    local lvl = (bot.GetLevel and bot:GetLevel()) or 1
    local spent = math.max(0, lvl - pts)
    local nextSkill = C.SKILL_ORDER[spent + 1]

    local function tryUpgrade(abName)
        if not abName or not bot.GetAbilityByName then return false end
        local ab = bot:GetAbilityByName(abName)
        if ab and (not ab.CanAbilityBeUpgraded or ab:CanAbilityBeUpgraded()) then
            bot:ActionImmediate_LevelAbility(abName)
            return true
        end
        return false
    end

    if tryUpgrade(nextSkill) then return true end
    -- Fallback scan through priority order
    for i = 1, #C.SKILL_ORDER do
        if tryUpgrade(C.SKILL_ORDER[i]) then return true end
    end
    return false
end

--------------------------------------------------------------------------------
-- 2. Dynamic 1v1 SF Item Purchasing (Relentless Salve, Mango & Faerie Ferrying + Core Build!)
--    Strictly obeys C.STRICT_1V1_RULES (never buys Bottle, Raindrops, or Soul Ring!)
--------------------------------------------------------------------------------
function EC.PurchaseThink(bot)
    if not M.IsValid(bot) then return false, nil end
    local now = M.Now()
    if (now - state.lastPurchaseAt) < 0.25 then return false, nil end
    state.lastPurchaseAt = now

    local gold = (bot.GetGold and bot:GetGold()) or 0

    -- A. Relentless OpenAI-Style Regen & Burst Consumables (after initial 590g starting items!)
    if state.buildIdx > 5 and now > 15 then
        local hpPct = M.HealthPct(bot)
        local mpPct = M.ManaPct(bot)

        -- 1. Healing Salve (110g): ALWAYS have a Salve ready when below 75% HP!
        if hpPct < 0.75 and countItemOwned(bot, "item_flask") == 0
            and (now - state.lastSalveBuyAt) >= 10.0 and gold >= 110 then
            bot:ActionImmediate_PurchaseItem("item_flask")
            state.lastSalveBuyAt = now
            return true, "buy_reactive_salve"
        end

        -- 2. Enchanted Mango (65g): ALWAYS keep 1-2 Mangoes ready for instant lethal Triple-Raze mana!
        if mpPct < 0.58 and countItemOwned(bot, "item_enchanted_mango") < 2
            and (now - state.lastMangoBuyAt) >= 11.0 and gold >= 65 then
            bot:ActionImmediate_PurchaseItem("item_enchanted_mango")
            state.lastMangoBuyAt = now
            return true, "buy_reactive_mango"
        end

        -- 3. Early Replacement Faerie Fire (65g): if we burned our starting Faerie Fire before 5:00 & have a slot!
        if now < 300 and countItemOwned(bot, "item_faerie_fire") == 0 and countFreeMainSlots(bot) >= 1
            and (now - state.lastFaerieBuyAt) >= 45.0 and gold >= 180 then
            bot:ActionImmediate_PurchaseItem("item_faerie_fire")
            state.lastFaerieBuyAt = now
            return true, "buy_extra_faerie_fire"
        end
    end

    -- B. Core Progression Build
    while state.buildIdx <= #CORE_BUILD_STRICT do
        local itemName = CORE_BUILD_STRICT[state.buildIdx]
        -- Hard rule guard: NEVER purchase banned 1v1 items under STRICT_1V1_RULES!
        if C.STRICT_1V1_RULES and (itemName == "item_bottle" or itemName == "item_infused_raindrop" or itemName == "item_soul_ring") then
            state.buildIdx = state.buildIdx + 1
        else
            local cost = (GetItemCost and GetItemCost(itemName)) or 100
            if gold >= cost then
                bot:ActionImmediate_PurchaseItem(itemName)
                state.buildIdx = state.buildIdx + 1
                return true, "buy_" .. itemName
            end
            break
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Personal Courier Automation (Relentless 1v1 Regen & Stat Ferrying!)
--------------------------------------------------------------------------------
function EC.ManageCourier(bot, enemy)
    if not M.IsValid(bot) or not GetCourier or not bot.ActionImmediate_Courier then return false, nil end
    local now = M.Now()
    if (now - state.lastCourierCmdAt) < 0.6 then return false, nil end

    local courier = GetCourier(0)
    if not M.IsValid(courier) then return false, nil end

    local cState = GetCourierState and GetCourierState(courier) or 0
    local cLoc = courier:GetLocation()

    -- Safety: Retreat courier immediately if enemy SF gets within 720u of it!
    if M.IsValidEnemy(enemy) and M.Dist2D(cLoc, enemy:GetLocation()) <= 720
        and cState ~= COURIER_STATE_AT_BASE and cState ~= COURIER_STATE_RETURNING_TO_BASE then
        state.lastCourierCmdAt = now
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_RETURN)
        return true, "courier_retreat_from_enemy"
    end

    local stashVal   = (bot.GetStashValue and bot:GetStashValue()) or 0
    local courierVal = (bot.GetCourierValue and bot:GetCourierValue()) or 0

    -- Dispatch courier whenever we have regen/items in stash (even a single 65g Mango or 110g Salve!)
    if stashVal >= 65 and (cState == COURIER_STATE_AT_BASE or cState == COURIER_STATE_IDLE) then
        state.lastCourierCmdAt = now
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS)
        if COURIER_ACTION_BURST and (M.HealthPct(bot) < 0.65 or stashVal >= 450) then
            bot:ActionImmediate_Courier(courier, COURIER_ACTION_BURST)
        end
        return true, "courier_deliver_items"
    elseif courierVal > 0 and cState == COURIER_STATE_IDLE then
        state.lastCourierCmdAt = now
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_TRANSFER_ITEMS)
        return true, "courier_resume_transfer"
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 4. Power Treads Stat Switching ("str" | "int" | "agi")
--------------------------------------------------------------------------------
function EC.SwitchTreads(bot, desiredStat)
    if not M.IsValid(bot) then return false end
    local pt = M.FindReadyItem(bot, "item_power_treads")
    if not pt or not pt.GetPowerTreadsStat then return false end
    local now = M.Now()
    if (now - state.lastTreadSwitchAt) < 0.15 then return false end

    -- Valve enum: ATTRIBUTE_STRENGTH=0, ATTRIBUTE_INTELLECT=1, ATTRIBUTE_AGILITY=2
    local wantEnum = (desiredStat == "str" and 0) or (desiredStat == "int" and 1) or 2
    local cur = pt:GetPowerTreadsStat()
    if cur ~= wantEnum then
        bot:Action_UseAbility(pt)
        state.lastTreadSwitchAt = now
        state.treadMode = desiredStat
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- 5. Clutch Survival & Tempo Consumable Usage (Faerie Fire, Wand, Mango, Salve, Tango, BKB)
--------------------------------------------------------------------------------
function EC.UseClutchItems(bot, enemy)
    if not M.IsValid(bot) then return false, nil end
    local hp     = bot:GetHealth() or 1
    local hpPct  = M.HealthPct(bot)
    local mpPct  = M.ManaPct(bot)
    local bLoc   = bot:GetLocation()
    local distE  = M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) or 9999
    local incBurst = M.EstimateIncomingBurst(bot, enemy)

    -- 5A. CLUTCH MAGIC WAND / STICK (on lethal incoming burst OR critical HP < 26% in combat!)
    local wand = M.FindReadyItem(bot, "item_magic_wand") or M.FindReadyItem(bot, "item_magic_stick")
    if wand then
        local charges = (wand.GetCurrentCharges and wand:GetCurrentCharges()) or 0
        if charges >= 3 and (incBurst >= hp * 0.85 or (hpPct < 0.28 and distE <= 950) or (charges >= 10 and hpPct < 0.55)) then
            EC.SwitchTreads(bot, "agi")
            bot:Action_UseAbility(wand)
            return true, "clutch_magic_wand"
        end
    end

    -- 5B. CLUTCH FAERIE FIRE (+85 instant HP bait on exact lethal frame!)
    local faerie = M.FindReadyItem(bot, "item_faerie_fire")
    if faerie and (incBurst >= hp * 0.90 or (hpPct < 0.20 and distE <= 950)) then
        bot:Action_UseAbility(faerie)
        return true, "clutch_faerie_fire_bait"
    end

    -- 5C. BKB against lethal enemy Raze/Requiem burst!
    local bkb = M.FindReadyItem(bot, "item_black_king_bar")
    if bkb and M.IsValidEnemy(enemy) and distE <= 950 and (incBurst >= hp * 0.55 or M.GetRazeStacks(bot) >= 2) then
        bot:Action_UseAbility(bkb)
        return true, "clutch_bkb"
    end

    -- 5D. ENCHANTED MANGO (+100 instant mana to finish a lethal Raze kill!)
    local mango = M.FindReadyItem(bot, "item_enchanted_mango")
    if mango and M.IsValidEnemy(enemy) and distE <= 900 then
        local curMp = bot:GetMana() or 0
        local rDmg = M.EstimateRazeDamage(bot, enemy, 0)
        if curMp < 90 and ((enemy:GetHealth() or 9999) <= rDmg * 1.6 or M.GetRazeStacks(enemy) >= 1) then
            bot:Action_UseAbility(mango)
            return true, "clutch_mango_for_lethal_raze"
        end
    end

    -- 5E. SAFE HEALING SALVE (Step outside 1020u Far-Raze reach first so enemy NEVER cancels it!)
    local salve = M.FindReadyItem(bot, "item_flask")
    if salve and hpPct < 0.58 and not (bot.HasModifier and bot:HasModifier("modifier_flask_healing")) then
        if distE >= 1020 and incBurst == 0 then
            EC.SwitchTreads(bot, "agi")
            bot:Action_UseAbilityOnEntity(salve, bot)
            return true, "safe_healing_salve"
        elseif hpPct < 0.38 then
            -- Step back safely out of enemy Far Raze range so we can Salve uncontested!
            bot:Action_MoveToLocation(C.SAFE_SALVE_SPOT[bot:GetTeam()])
            return true, "step_back_for_safe_salve"
        end
    end

    -- 5F. TANGO on closest safe mid tree when <82% HP and not already Tango-healing
    local tango = M.FindReadyItem(bot, "item_tango")
    if tango and hpPct < 0.82 and not (bot.HasModifier and bot:HasModifier("modifier_tango_heal")) then
        if bot.GetNearbyTrees then
            local trees = bot:GetNearbyTrees(950) or {}
            local bestTree, bestDist = nil, 99999
            for i = 1, #trees do
                local tLoc = GetTreeLocation and GetTreeLocation(trees[i]) or nil
                if tLoc and (not M.IsValidEnemy(enemy) or M.Dist2D(tLoc, enemy:GetLocation()) > 650) then
                    local d = M.Dist2D(bLoc, tLoc)
                    if d < bestDist then bestDist = d; bestTree = trees[i] end
                end
            end
            if bestTree then
                bot:Action_UseAbilityOnTree(tango, bestTree)
                return true, "use_tango_safe_tree"
            end
        end
    end

    -- 5G. Defensive Power Treads -> STR when low HP / taking burst, else AGI for last-hitting!
    if hpPct < 0.42 or incBurst > 120 then
        EC.SwitchTreads(bot, "str")
    else
        EC.SwitchTreads(bot, "agi")
    end

    return false, nil
end

return EC
