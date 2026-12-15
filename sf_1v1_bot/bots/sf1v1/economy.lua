--------------------------------------------------------------------------------
-- OpenSF Master Economy: Adaptive 1v1 + 5v5 Early-to-Ultra-Late Itemization,
--   Reactive Counter-Items, Ward Buying, Slot Selling, Courier & Clutch Items
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local EC = {}

-- 1. Pro 1v1 SF Strict Build (NO Bottle, NO Raindrops, NO Soul Ring!)
--    Scales all the way to ultra-late game:
--    Starting 590g -> Stick -> 2x Wraith Band -> Boots -> Wand -> Treads -> Blight Stone
--    -> Dragon Lance -> Eul's -> Blink -> BKB -> Hurricane Pike -> Aghanim's Scepter
--    -> Arcane Blink -> Wind Waker -> Scythe of Vyse -> Refresher Orb -> Shard -> Moon Shard!
local CORE_BUILD_1V1_STRICT = {
    -- Starting 590g: Max Lv1 base damage (+10 dmg + 85 HP bait!)
    "item_faerie_fire",
    "item_slippers",
    "item_slippers",
    "item_circlet",
    "item_tango",
    -- Early 1v1 snowball
    "item_magic_stick",
    "item_recipe_wraith_band",
    "item_circlet",
    "item_recipe_wraith_band",
    "item_boots",
    "item_branches",
    "item_branches",
    "item_recipe_magic_wand",
    -- Power Treads + Blight Stone
    "item_gloves",
    "item_boots_of_elves",
    "item_blight_stone",
    -- Dragon Lance
    "item_boots_of_elves",
    "item_boots_of_elves",
    "item_ogre_axe",
    -- Eul's Scepter (Requiem 1-shot!)
    "item_wind_lace",
    "item_void_stone",
    "item_staff_of_wizardry",
    "item_recipe_cyclone",
    -- Blink Dagger
    "item_blink",
    -- Black King Bar
    "item_ogre_axe",
    "item_mithril_hammer",
    "item_recipe_black_king_bar",
    -- Late-Game Upgrade 1: Hurricane Pike (kiting + 4 unlimited-range shots!)
    "item_staff_of_wizardry",
    "item_fluffy_hat",
    "item_recipe_force_staff",
    "item_recipe_hurricane_pike",
    -- Late-Game Upgrade 2: Aghanim's Scepter (more Requiem lines + return heal!)
    "item_point_booster",
    "item_ogre_axe",
    "item_blade_of_alacrity",
    "item_staff_of_wizardry",
    -- Late-Game Upgrade 3: Arcane Blink (cuts Requiem cast point nearly in half!)
    "item_mystic_staff",
    "item_recipe_arcane_blink",
    -- Late-Game Upgrade 4: Wind Waker (mobile cyclone save + Requiem setup!)
    "item_mystic_staff",
    "item_recipe_wind_waker",
    -- Late-Game Upgrade 5: Scythe of Vyse (instant 0-cast-point Hex!)
    "item_mystic_staff",
    "item_ultimate_orb",
    "item_void_stone",
    -- Late-Game Upgrade 6: Refresher Orb (Double BKB + Double Requiem + Double Hex!)
    "item_cornucopia",
    "item_tiara_of_selemene",
    "item_recipe_refresher",
    -- Ultra-Late Consumables: Aghanim's Shard + Moon Shard!
    "item_aghanims_shard",
    "item_hyperstone",
    "item_hyperstone",
}

-- 2. 5v5 Physical / Hybrid Carry Build (Standard Immortal 5v5 Right-Click + BKB + Satanic Monster!)
local CORE_BUILD_5V5_CARRY = {
    -- Starting 590g
    "item_faerie_fire",
    "item_slippers",
    "item_slippers",
    "item_circlet",
    "item_tango",
    -- 5v5 Mid Sustain & Early Tempo: Bottle -> Stick -> Wraith Band -> Boots -> Wand -> Treads
    "item_bottle",
    "item_magic_stick",
    "item_recipe_wraith_band",
    "item_boots",
    "item_branches",
    "item_branches",
    "item_recipe_magic_wand",
    "item_gloves",
    "item_boots_of_elves",
    -- Mid-Game Core: Dragon Lance -> Manta Style (dispel + DPS!) -> Black King Bar!
    "item_boots_of_elves",
    "item_boots_of_elves",
    "item_ogre_axe",
    "item_blade_of_alacrity",
    "item_boots_of_elves",
    "item_recipe_yasha",
    "item_ultimate_orb",
    "item_recipe_manta",
    "item_ogre_axe",
    "item_mithril_hammer",
    "item_recipe_black_king_bar",
    -- Late-Game Core: Hurricane Pike -> Daedalus -> Satanic -> Butterfly -> Swift Blink!
    "item_staff_of_wizardry",
    "item_fluffy_hat",
    "item_recipe_force_staff",
    "item_recipe_hurricane_pike",
    "item_broadsword",
    "item_blades_of_attack",
    "item_recipe_lesser_crit",
    "item_demon_edge",
    "item_recipe_greater_crit",
    "item_morbid_mask",
    "item_claymore",
    "item_reaver",
    "item_eagle",
    "item_talisman_of_evasion",
    "item_quarterstaff",
    "item_blink",
    "item_eagle",
    "item_recipe_swift_blink",
    -- Ultra-Late Consumables: Aghanim's Shard + Aghanim's Scepter + Moon Shard!
    "item_aghanims_shard",
    "item_point_booster",
    "item_ogre_axe",
    "item_blade_of_alacrity",
    "item_staff_of_wizardry",
    "item_hyperstone",
    "item_hyperstone",
}

-- 3. 5v5 Magic Nuker / Blink-Eul's-Requiem-Refresher Build (vs squishy caster/burst teams!)
local CORE_BUILD_5V5_MAGIC = {
    "item_faerie_fire",
    "item_slippers",
    "item_slippers",
    "item_circlet",
    "item_tango",
    "item_bottle",
    "item_magic_stick",
    "item_boots",
    "item_branches",
    "item_branches",
    "item_recipe_magic_wand",
    "item_gloves",
    "item_boots_of_elves",
    -- Eul's -> Blink -> BKB -> Aghanim's Scepter -> Arcane Blink -> Wind Waker -> Hex -> Refresher!
    "item_wind_lace",
    "item_void_stone",
    "item_staff_of_wizardry",
    "item_recipe_cyclone",
    "item_blink",
    "item_ogre_axe",
    "item_mithril_hammer",
    "item_recipe_black_king_bar",
    "item_point_booster",
    "item_ogre_axe",
    "item_blade_of_alacrity",
    "item_staff_of_wizardry",
    "item_mystic_staff",
    "item_recipe_arcane_blink",
    "item_mystic_staff",
    "item_recipe_wind_waker",
    "item_mystic_staff",
    "item_ultimate_orb",
    "item_void_stone",
    "item_cornucopia",
    "item_tiara_of_selemene",
    "item_recipe_refresher",
    "item_aghanims_shard",
    "item_hyperstone",
    "item_hyperstone",
}

-- Reactive Counter-Item Component Recipes (dynamically injected into 5v5 builds!)
local COUNTER_RECIPES = {
    silver_edge = {
        "item_shadow_amulet", "item_blitz_knuckles", "item_broadsword",
        "item_broadsword", "item_blades_of_attack", "item_recipe_lesser_crit",
        "item_recipe_silver_edge",
    },
    mkb = {
        "item_demon_edge", "item_javelin", "item_blitz_knuckles", "item_recipe_monkey_king_bar",
    },
    linkens = {
        "item_ultimate_orb", "item_cornucopia", "item_recipe_sphere",
    },
    bloodthorn = {
        "item_oblivion_staff", "item_oblivion_staff", "item_recipe_orchid",
        "item_mage_slayer", "item_recipe_bloodthorn",
    },
}

-- Early-game filler items eligible for auto-selling when 6-slotted for late-game upgrades!
local SELL_PRIORITY = {
    "item_tango",
    "item_branches",
    "item_faerie_fire",
    "item_enchanted_mango",
    "item_blight_stone",
    "item_slippers",
    "item_circlet",
    "item_wraith_band",
    "item_magic_stick",
    "item_bottle",
    "item_magic_wand",
}

local state = {
    activeBuild       = nil,
    archetype         = "1v1_strict",
    buildIdx          = 1,
    injectedCounters  = {},
    lastCourierCmdAt  = -99,
    lastPurchaseAt    = -99,
    lastSalveBuyAt    = -99,
    lastMangoBuyAt    = -99,
    lastFaerieBuyAt   = -99,
    lastObsBuyAt      = -99,
    lastSenBuyAt      = -99,
    lastDustBuyAt     = -99,
    lastTpBuyAt       = -99,
    lastTreadSwitchAt = -99,
    treadMode         = "agi",
}

function EC.ResetForTest()
    state = {
        activeBuild       = nil,
        archetype         = "1v1_strict",
        buildIdx          = 1,
        injectedCounters  = {},
        lastCourierCmdAt  = -99,
        lastPurchaseAt    = -99,
        lastSalveBuyAt    = -99,
        lastMangoBuyAt    = -99,
        lastFaerieBuyAt   = -99,
        lastObsBuyAt      = -99,
        lastSenBuyAt      = -99,
        lastDustBuyAt     = -99,
        lastTpBuyAt       = -99,
        lastTreadSwitchAt = -99,
        treadMode         = "agi",
    }
end

local function cloneList(src)
    local out = {}
    for i = 1, #src do out[i] = src[i] end
    return out
end

local function countItemOwned(bot, itemName)
    if not M.IsValid(bot) or not bot.GetItemInSlot then return 0 end
    local cnt = 0
    for sl = 0, 14 do
        local it = bot:GetItemInSlot(sl)
        if it and it.GetName and it:GetName() == itemName then
            cnt = cnt + 1
        end
    end
    return cnt
end

local function countFreeSlots(bot, maxSlot)
    if not M.IsValid(bot) or not bot.GetItemInSlot then return 0 end
    local free = 0
    for sl = 0, (maxSlot or 5) do
        if bot:GetItemInSlot(sl) == nil then free = free + 1 end
    end
    return free
end

-- Select optimal build archetype once (1v1 strict vs 5v5 physical carry vs 5v5 magic nuker)
function EC.EnsureActiveBuild(bot, isMultiHero, enemies)
    if state.activeBuild then
        -- If mode transitioned to 5v5 before first mid-game purchase, switch cleanly!
        if isMultiHero and state.archetype == "1v1_strict" and state.buildIdx <= 6 then
            state.activeBuild = nil
        else
            return state.activeBuild
        end
    end

    if not isMultiHero then
        state.archetype = "1v1_strict"
        state.activeBuild = cloneList(CORE_BUILD_1V1_STRICT)
        return state.activeBuild
    end

    -- 5v5 Archetype Heuristic:
    -- Prefer Magic Blink-Requiem build if enemy lineup has <= 1 heavy tank/passive hero AND >= 2 squishy casters;
    -- otherwise Physical/Hybrid Carry (Dragon Lance -> Manta -> BKB -> Pike -> Daedalus -> Satanic -> Butterfly)!
    local tankCnt, squishyCnt = 0, 0
    if enemies then
        for i = 1, #enemies do
            local e = enemies[i]
            if e and (not e.IsNull or not e:IsNull()) then
                local nm = (e.GetUnitName and e:GetUnitName()) or ""
                if C.PASSIVE_BREAK_HEROES[nm] or C.MELEE_DIVER_HEROES[nm] then
                    tankCnt = tankCnt + 1
                else
                    squishyCnt = squishyCnt + 1
                end
            end
        end
    end

    if tankCnt == 0 and squishyCnt >= 3 then
        state.archetype = "5v5_magic_nuker"
        state.activeBuild = cloneList(CORE_BUILD_5V5_MAGIC)
    else
        state.archetype = "5v5_hybrid_carry"
        state.activeBuild = cloneList(CORE_BUILD_5V5_CARRY)
    end
    return state.activeBuild
end

-- Dynamically inject reactive counter-items into the 5v5 queue based on enemy heroes & items!
function EC.InjectReactiveCounters(bot, isMultiHero, enemies)
    if not isMultiHero or not enemies or #enemies == 0 or not state.activeBuild then return end
    if state.buildIdx < 14 then return end -- Finish early boots/wand/treads before injecting big counters!

    local needSilverEdge, needMkb, needLinkens = false, false, false
    for i = 1, #enemies do
        local e = enemies[i]
        if e and (not e.IsNull or not e:IsNull()) then
            local nm = (e.GetUnitName and e:GetUnitName()) or ""
            if C.PASSIVE_BREAK_HEROES[nm] then needSilverEdge = true end
            if C.EVASION_HEROES[nm] or (e.FindItemSlot and e:FindItemSlot("item_butterfly") >= 0) then
                needMkb = true
            end
            if C.LINKEN_THREAT_HEROES[nm] then needLinkens = true end
        end
    end

    local function inject(key, recipe)
        if state.injectedCounters[key] then return end
        state.injectedCounters[key] = true
        -- Insert right after current position (or after BKB if before BKB!)
        local insertPos = math.min(#state.activeBuild + 1, math.max(state.buildIdx, 25))
        for j = #recipe, 1, -1 do
            table.insert(state.activeBuild, insertPos, recipe[j])
        end
    end

    if needSilverEdge then inject("silver_edge", COUNTER_RECIPES.silver_edge) end
    if needLinkens    then inject("linkens",     COUNTER_RECIPES.linkens) end
    if needMkb        then inject("mkb",         COUNTER_RECIPES.mkb) end
end

-- Late-game auto-selling of early fillers when inventory+backpack is full
function EC.TryMakeSlotForUpgrade(bot, nextItemCost)
    if not M.IsValid(bot) or not bot.ActionImmediate_SellItem then return false end
    if (nextItemCost or 0) < 450 then return false end
    if countFreeSlots(bot, 8) >= 1 then return false end -- Still have at least 1 free main/backpack slot

    for i = 1, #SELL_PRIORITY do
        local name = SELL_PRIORITY[i]
        local it = M.FindItem(bot, name, true)
        if it then
            bot:ActionImmediate_SellItem(it)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 1. Full Lv1..25 Skill & Talent Leveling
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
    for i = 1, #C.SKILL_ORDER do
        if tryUpgrade(C.SKILL_ORDER[i]) then return true end
    end
    return false
end

--------------------------------------------------------------------------------
-- 2. Dynamic Item Purchasing (1v1 Strict + 5v5 Adaptive Late-Game + Wards!)
--------------------------------------------------------------------------------
function EC.PurchaseThink(bot, isMultiHero, enemies)
    if not M.IsValid(bot) then return false, nil end
    local now = M.Now()
    if (now - state.lastPurchaseAt) < 0.25 then return false, nil end
    state.lastPurchaseAt = now

    if isMultiHero == nil then isMultiHero = M.IsMultiHeroMode(bot) end
    local build = EC.EnsureActiveBuild(bot, isMultiHero, enemies)
    EC.InjectReactiveCounters(bot, isMultiHero, enemies)

    local gold = (bot.GetGold and bot:GetGold()) or 0

    -- A. Post-Starting Consumables, Free Observer Wards & Anti-Invis Detection
    if state.buildIdx > 5 and now > 5 then
        local hpPct = M.HealthPct(bot)
        local mpPct = M.ManaPct(bot)

        -- 1. Free Observer Ward (0g!): 1v1 mid uphill vision OR 5v5 vision control!
        local wantObs = (isMultiHero or C.ALLOW_1V1_MID_WARD)
            and countItemOwned(bot, "item_ward_observer") == 0
            and countItemOwned(bot, "item_ward_dispenser") == 0
            and countFreeSlots(bot, 8) >= 1
            and (now - state.lastObsBuyAt) >= 150.0
        if wantObs then
            local stock = (GetItemStockCount and GetItemStockCount("item_ward_observer")) or 1
            if stock > 0 then
                bot:ActionImmediate_PurchaseItem("item_ward_observer")
                state.lastObsBuyAt = now
                return true, "buy_observer_ward"
            end
        end

        -- 2. 5v5 Anti-Invis Dust & Sentry Dewarding!
        if isMultiHero then
            local hasInvis = M.HasInvisThreat(enemies)
            if hasInvis and countItemOwned(bot, "item_dust") == 0 and countFreeSlots(bot, 8) >= 1
                and (now - state.lastDustBuyAt) >= 35.0 and gold >= 80 then
                bot:ActionImmediate_PurchaseItem("item_dust")
                state.lastDustBuyAt = now
                return true, "buy_anti_invis_dust"
            end
            if (hasInvis or now > 360) and countItemOwned(bot, "item_ward_sentry") == 0
                and countItemOwned(bot, "item_ward_dispenser") == 0
                and countFreeSlots(bot, 8) >= 1 and (now - state.lastSenBuyAt) >= 180.0 and gold >= 50 then
                bot:ActionImmediate_PurchaseItem("item_ward_sentry")
                state.lastSenBuyAt = now
                return true, "buy_sentry_ward"
            end
            -- Keep a TP Scroll in 5v5 unless carrying Boots of Travel
            if now > 180 and countItemOwned(bot, "item_tpscroll") == 0
                and countItemOwned(bot, "item_travel_boots") == 0
                and countItemOwned(bot, "item_travel_boots_2") == 0
                and (now - state.lastTpBuyAt) >= 40.0 and gold >= 100 then
                bot:ActionImmediate_PurchaseItem("item_tpscroll")
                state.lastTpBuyAt = now
                return true, "buy_tp_scroll"
            end
        end

        -- 3. Healing Salve (110g): Early-mid lane sustain when <75% HP!
        if now < 900 and hpPct < 0.75 and countItemOwned(bot, "item_flask") == 0
            and (now - state.lastSalveBuyAt) >= 10.0 and gold >= 110 then
            bot:ActionImmediate_PurchaseItem("item_flask")
            state.lastSalveBuyAt = now
            return true, "buy_reactive_salve"
        end

        -- 4. Enchanted Mango (65g): Instant lethal Raze mana in lane!
        if now < 900 and mpPct < 0.58 and countItemOwned(bot, "item_enchanted_mango") < 2
            and (now - state.lastMangoBuyAt) >= 11.0 and gold >= 65 then
            bot:ActionImmediate_PurchaseItem("item_enchanted_mango")
            state.lastMangoBuyAt = now
            return true, "buy_reactive_mango"
        end

        -- 5. Early Replacement Faerie Fire (65g)
        if now < 300 and countItemOwned(bot, "item_faerie_fire") == 0 and countFreeSlots(bot, 5) >= 1
            and (now - state.lastFaerieBuyAt) >= 45.0 and gold >= 180 then
            bot:ActionImmediate_PurchaseItem("item_faerie_fire")
            state.lastFaerieBuyAt = now
            return true, "buy_extra_faerie_fire"
        end
    end

    -- B. Core + Late-Game + Injected Counter Progression Build
    while state.buildIdx <= #build do
        local itemName = build[state.buildIdx]
        -- Hard rule guard: NEVER purchase banned 1v1 items in 1v1 mode under STRICT_1V1_RULES!
        if (not isMultiHero) and C.STRICT_1V1_RULES
            and (itemName == "item_bottle" or itemName == "item_infused_raindrop" or itemName == "item_soul_ring") then
            state.buildIdx = state.buildIdx + 1
        elseif itemName == "item_aghanims_shard" and now < 900 then
            -- Aghanim's Shard unlocks at 15:00 in Dota 2!
            break
        else
            local cost = (GetItemCost and GetItemCost(itemName)) or 100
            if gold >= cost then
                -- Free a slot automatically if 6-slotted + full backpack!
                EC.TryMakeSlotForUpgrade(bot, cost)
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
-- 3. Personal Courier Automation (Relentless Regen, Wards & Late-Game Ferrying!)
--------------------------------------------------------------------------------
function EC.ManageCourier(bot, enemy)
    if not M.IsValid(bot) or not GetCourier or not bot.ActionImmediate_Courier then return false, nil end
    local now = M.Now()
    if (now - state.lastCourierCmdAt) < 0.6 then return false, nil end

    local courier = GetCourier(0)
    if not M.IsValid(courier) then return false, nil end

    local cState = GetCourierState and GetCourierState(courier) or 0
    local cLoc = courier:GetLocation()

    -- Safety: Retreat courier immediately if an enemy hero gets within 720u of it!
    if M.IsValidEnemy(enemy) and M.Dist2D(cLoc, enemy:GetLocation()) <= 720
        and cState ~= COURIER_STATE_AT_BASE and cState ~= COURIER_STATE_RETURNING_TO_BASE then
        state.lastCourierCmdAt = now
        bot:ActionImmediate_Courier(courier, COURIER_ACTION_RETURN)
        return true, "courier_retreat_from_enemy"
    end

    local stashVal   = (bot.GetStashValue and bot:GetStashValue()) or 0
    local courierVal = (bot.GetCourierValue and bot:GetCourierValue()) or 0
    local hasFreeWardInStash = false
    if bot.GetItemInSlot then
        for sl = 9, 14 do
            local it = bot:GetItemInSlot(sl)
            if it and it.GetName and (it:GetName() == "item_ward_observer" or it:GetName() == "item_ward_sentry") then
                hasFreeWardInStash = true
                break
            end
        end
    end

    if (stashVal >= 65 or hasFreeWardInStash) and (cState == COURIER_STATE_AT_BASE or cState == COURIER_STATE_IDLE) then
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
-- 5. Clutch Survival & Tempo Consumable Usage (Faerie, Wand, Bottle, Mango, Salve, Tango, BKB)
--------------------------------------------------------------------------------
function EC.UseClutchItems(bot, enemy)
    if not M.IsValid(bot) then return false, nil end
    local hp     = bot:GetHealth() or 1
    local hpPct  = M.HealthPct(bot)
    local mpPct  = M.ManaPct(bot)
    local bLoc   = bot:GetLocation()
    local distE  = M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) or 9999
    local incBurst = M.EstimateIncomingBurst(bot, enemy)

    -- 5A. CLUTCH MAGIC WAND / STICK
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

    -- 5E. BOTTLE (5v5 Mode): sip safely when missing HP/MP and not actively taking burst!
    local bottle = M.FindReadyItem(bot, "item_bottle")
    if bottle and not (bot.HasModifier and bot:HasModifier("modifier_bottle_regeneration")) then
        local charges = (bottle.GetCurrentCharges and bottle:GetCurrentCharges()) or 0
        if charges > 0 and incBurst == 0 and (hpPct < 0.72 or mpPct < 0.55) and distE >= 550 then
            bot:Action_UseAbility(bottle)
            return true, "use_bottle_sustain"
        end
    end

    -- 5F. SAFE HEALING SALVE (Step outside 1020u Far-Raze reach first!)
    local salve = M.FindReadyItem(bot, "item_flask")
    if salve and hpPct < 0.58 and not (bot.HasModifier and bot:HasModifier("modifier_flask_healing")) then
        if distE >= 1020 and incBurst == 0 then
            EC.SwitchTreads(bot, "agi")
            bot:Action_UseAbilityOnEntity(salve, bot)
            return true, "safe_healing_salve"
        elseif hpPct < 0.38 then
            bot:Action_MoveToLocation(C.SAFE_SALVE_SPOT[bot:GetTeam()])
            return true, "step_back_for_safe_salve"
        end
    end

    -- 5G. TANGO on closest safe tree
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

    -- 5H. Power Treads -> STR when low HP / taking burst, else AGI!
    if hpPct < 0.42 or incBurst > 120 then
        EC.SwitchTreads(bot, "str")
    else
        EC.SwitchTreads(bot, "agi")
    end

    return false, nil
end

function EC.GetArchetype()
    return state.archetype
end

return EC
