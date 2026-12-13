--------------------------------------------------------------------------------
-- ImmortalAI: Dynamic Role-Based & Adaptive Counter-Itemization Engine
-- Builds complete Patch 7.41 item progressions for all 126+ heroes, injects
-- counter-items against enemy threats, and resolves recipes dynamically via
-- Dota 2's native `GetItemComponents()`.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local H  = require(GetScriptDirectory() .. "/data/hero_db")
local R  = require(GetScriptDirectory() .. "/core/roles")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local IB = {}

-- Item priority value for slot management (higher = keep in main 6 slots)
IB.ITEM_SELL_ORDER = {
    "item_tango",
    "item_flask",
    "item_clarity",
    "item_faerie_fire",
    "item_enchanted_mango",
    "item_branches",
    "item_blood_grenade",
    "item_quelling_blade",
    "item_magic_stick",
    "item_wraith_band",
    "item_bracer",
    "item_null_talisman",
    "item_orb_of_corrosion",
    "item_falcon_blade",
    "item_bottle",
    "item_magic_wand",
    "item_urn_of_shadows",
    "item_soul_ring",
}

-- Core Archetype Item Builds (high-level target items; components resolved via API)
IB.ARCHETYPE_BUILDS = {
    agi_carry = {
        "item_tango",
        "item_quelling_blade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_wraith_band",
        "item_power_treads",
        "item_maelstrom",
        "item_manta",
        "item_black_king_bar",
        "item_mjollnir",
        "item_butterfly",
        "item_abyssal_blade",
        "item_satanic",
    },
    str_carry = {
        "item_tango",
        "item_quelling_blade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_bracer",
        "item_power_treads",
        "item_echo_sabre",
        "item_black_king_bar",
        "item_harpoon",
        "item_assault",
        "item_satanic",
        "item_abyssal_blade",
    },
    ranged_carry = {
        "item_tango",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_wraith_band",
        "item_power_treads",
        "item_dragon_lance",
        "item_manta",
        "item_hurricane_pike",
        "item_black_king_bar",
        "item_greater_crit",
        "item_butterfly",
        "item_satanic",
    },
    spell_mid = {
        "item_tango",
        "item_branches",
        "item_branches",
        "item_faerie_fire",
        "item_bottle",
        "item_magic_wand",
        "item_boots",
        "item_kaya",
        "item_travel_boots",
        "item_black_king_bar",
        "item_kaya_and_sange",
        "item_shivas_guard",
        "item_octarine_core",
        "item_sheepstick",
    },
    tempo_mid = {
        "item_tango",
        "item_branches",
        "item_branches",
        "item_faerie_fire",
        "item_bottle",
        "item_magic_wand",
        "item_power_treads",
        "item_witch_blade",
        "item_black_king_bar",
        "item_kaya_and_sange",
        "item_devastator",
        "item_shivas_guard",
        "item_sheepstick",
    },
    blink_offlane = {
        "item_tango",
        "item_quelling_blade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_bracer",
        "item_phase_boots",
        "item_blink",
        "item_blade_mail",
        "item_black_king_bar",
        "item_shivas_guard",
        "item_overwhelming_blink",
        "item_heart",
    },
    aura_offlane = {
        "item_tango",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_bracer",
        "item_arcane_boots",
        "item_mekansm",
        "item_pipe",
        "item_guardian_greaves",
        "item_crimson_guard",
        "item_lotus_orb",
        "item_shivas_guard",
    },
    brawler_offlane = {
        "item_tango",
        "item_quelling_blade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_bracer",
        "item_phase_boots",
        "item_vanguard",
        "item_sange_and_yasha",
        "item_black_king_bar",
        "item_shivas_guard",
        "item_assault",
        "item_heart",
    },
    roam_support = {
        "item_tango",
        "item_blood_grenade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_tranquil_boots",
        "item_urn_of_shadows",
        "item_force_staff",
        "item_spirit_vessel",
        "item_glimmer_cape",
        "item_blink",
        "item_boots_of_bearing",
        "item_sheepstick",
    },
    save_support = {
        "item_tango",
        "item_blood_grenade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_arcane_boots",
        "item_glimmer_cape",
        "item_force_staff",
        "item_solar_crest",
        "item_aether_lens",
        "item_aeon_disk",
        "item_guardian_greaves",
    },
    nuker_support = {
        "item_tango",
        "item_blood_grenade",
        "item_branches",
        "item_branches",
        "item_magic_wand",
        "item_arcane_boots",
        "item_aether_lens",
        "item_glimmer_cape",
        "item_force_staff",
        "item_blink",
        "item_aghanims_shard",
        "item_sheepstick",
    },
}

-- Iconic Hero-Specific Immortal Build Overrides
IB.HERO_OVERRIDES = {
    npc_dota_hero_antimage = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_power_treads", "item_bfury", "item_manta",
        "item_abyssal_blade", "item_butterfly", "item_skadi", "item_satanic",
    },
    npc_dota_hero_phantom_assassin = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_power_treads", "item_bfury", "item_desolator",
        "item_black_king_bar", "item_abyssal_blade", "item_satanic", "item_nullifier",
    },
    npc_dota_hero_juggernaut = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_phase_boots", "item_maelstrom", "item_manta",
        "item_mjollnir", "item_butterfly", "item_abyssal_blade", "item_skadi",
    },
    npc_dota_hero_sven = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_power_treads", "item_echo_sabre", "item_blink",
        "item_black_king_bar", "item_harpoon", "item_greater_crit", "item_satanic",
    },
    npc_dota_hero_axe = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_phase_boots", "item_blink", "item_blade_mail",
        "item_black_king_bar", "item_shivas_guard", "item_heart", "item_overwhelming_blink",
    },
    npc_dota_hero_lina = {
        "item_tango", "item_branches", "item_branches", "item_faerie_fire",
        "item_bottle", "item_magic_wand", "item_boots", "item_maelstrom",
        "item_travel_boots", "item_black_king_bar", "item_gleipnir", "item_greater_crit",
        "item_satanic",
    },
    npc_dota_hero_nevermore = {
        "item_tango", "item_branches", "item_branches", "item_faerie_fire",
        "item_bottle", "item_magic_wand", "item_power_treads", "item_dragon_lance",
        "item_black_king_bar", "item_hurricane_pike", "item_greater_crit", "item_satanic",
    },
    npc_dota_hero_lion = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_tranquil_boots", "item_blink", "item_aether_lens",
        "item_glimmer_cape", "item_force_staff", "item_aghanims_shard", "item_sheepstick",
    },
    npc_dota_hero_crystal_maiden = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_tranquil_boots", "item_glimmer_cape", "item_force_staff",
        "item_blink", "item_black_king_bar", "item_aghanims_shard", "item_sheepstick",
    },
    npc_dota_hero_shadow_shaman = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_blink", "item_aether_lens",
        "item_glimmer_cape", "item_aghanims_shard", "item_ultimate_scepter", "item_refresher",
    },
    npc_dota_hero_tidehunter = {
        "item_tango", "item_branches", "item_branches", "item_magic_wand",
        "item_arcane_boots", "item_blink", "item_pipe", "item_shivas_guard",
        "item_guardian_greaves", "item_refresher", "item_octarine_core",
    },
    npc_dota_hero_earthshaker = {
        "item_tango", "item_branches", "item_branches", "item_magic_wand",
        "item_arcane_boots", "item_blink", "item_ultimate_scepter", "item_black_king_bar",
        "item_octarine_core", "item_refresher",
    },
    npc_dota_hero_bex = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_blink", "item_force_staff",
        "item_glimmer_cape", "item_aghanims_shard", "item_ultimate_scepter",
        "item_shivas_guard", "item_octarine_core",
    },
    npc_dota_hero_magnataur = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_blink", "item_force_staff",
        "item_black_king_bar", "item_refresher", "item_shivas_guard",
    },
    npc_dota_hero_enigma = {
        "item_tango", "item_branches", "item_branches", "item_magic_wand",
        "item_arcane_boots", "item_blink", "item_black_king_bar", "item_refresher",
        "item_octarine_core", "item_shivas_guard",
    },
    npc_dota_hero_mars = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_phase_boots", "item_blink", "item_black_king_bar",
        "item_cyclone", "item_shivas_guard", "item_refresher",
    },
    npc_dota_hero_sand_king = {
        "item_tango", "item_branches", "item_branches", "item_magic_wand",
        "item_arcane_boots", "item_blink", "item_cyclone", "item_black_king_bar",
        "item_shivas_guard", "item_ultimate_scepter", "item_wind_waker",
    },
    npc_dota_hero_legion_commander = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_phase_boots", "item_blade_mail", "item_blink",
        "item_black_king_bar", "item_aghanims_shard", "item_assault", "item_nullifier",
    },
    npc_dota_hero_faceless_void = {
        "item_tango", "item_quelling_blade", "item_branches", "item_branches",
        "item_magic_wand", "item_power_treads", "item_mask_of_madness", "item_maelstrom",
        "item_black_king_bar", "item_mjollnir", "item_butterfly", "item_skadi",
    },
    npc_dota_hero_puck = {
        "item_tango", "item_branches", "item_branches", "item_faerie_fire",
        "item_bottle", "item_magic_wand", "item_power_treads", "item_witch_blade",
        "item_blink", "item_cyclone", "item_ultimate_scepter", "item_devastator",
        "item_sheepstick",
    },
    npc_dota_hero_leshrac = {
        "item_tango", "item_branches", "item_branches", "item_faerie_fire",
        "item_bottle", "item_magic_wand", "item_arcane_boots", "item_cyclone",
        "item_kaya_and_sange", "item_black_king_bar", "item_shivas_guard", "item_wind_waker",
    },
    npc_dota_hero_skywrath_mage = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_rod_of_atos", "item_force_staff",
        "item_glimmer_cape", "item_ultimate_scepter", "item_sheepstick",
    },
    npc_dota_hero_jakiro = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_cyclone", "item_force_staff",
        "item_glimmer_cape", "item_ultimate_scepter", "item_octarine_core",
    },
    npc_dota_hero_witch_doctor = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_glimmer_cape", "item_aghanims_shard",
        "item_ultimate_scepter", "item_black_king_bar", "item_aeon_disk",
    },
    npc_dota_hero_disruptor = {
        "item_tango", "item_blood_grenade", "item_branches", "item_branches",
        "item_magic_wand", "item_arcane_boots", "item_glimmer_cape", "item_force_staff",
        "item_ultimate_scepter", "item_blink", "item_octarine_core",
    },
}

local function copyList(src)
    local dst = {}
    for i = 1, #src do dst[i] = src[i] end
    return dst
end

local function listContains(list, item)
    for i = 1, #list do
        if list[i] == item then return true end
    end
    return false
end

local function replaceOrAppend(list, candidatesToReplace, newItem)
    if listContains(list, newItem) then return end
    for i = 1, #list do
        for j = 1, #candidatesToReplace do
            if list[i] == candidatesToReplace[j] then
                list[i] = newItem
                return
            end
        end
    end
    table.insert(list, newItem)
end

--------------------------------------------------------------------------------
-- Build Generator with Adaptive Counter-Itemization
--------------------------------------------------------------------------------
function IB.GenerateTargetBuild(bot)
    local heroName = bot:GetUnitName()
    local role = R.GetBotRole(bot)
    local threats = TB.GetEnemyThreats(bot:GetTeam())

    local base
    if IB.HERO_OVERRIDES[heroName] then
        base = copyList(IB.HERO_OVERRIDES[heroName])
    else
        local arch = H.GetBuildArchetype(heroName)
        -- If a normally-core hero ended up in Pos 4/5 (or vice versa), adapt archetype!
        if role == C.ROLE_SUPPORT and arch ~= "save_support" and arch ~= "nuker_support" and arch ~= "roam_support" then
            arch = "save_support"
        elseif role == C.ROLE_ROAM and (arch == "agi_carry" or arch == "str_carry" or arch == "ranged_carry") then
            arch = "roam_support"
        elseif role == C.ROLE_CARRY and (arch == "save_support" or arch == "nuker_support") then
            arch = H.GetHeroData(heroName).ranged and "ranged_carry" or "agi_carry"
        end
        base = copyList(IB.ARCHETYPE_BUILDS[arch] or IB.ARCHETYPE_BUILDS.brawler_offlane)
    end

    -- Apply Immortal Adaptive Counter-Itemization!
    if role == C.ROLE_CARRY or role == C.ROLE_MID then
        if threats.evasionCount >= 1 then
            replaceOrAppend(base, { "item_butterfly", "item_greater_crit", "item_desolator" }, "item_monkey_king_bar")
        end
        if threats.passiveCount >= 2 then
            replaceOrAppend(base, { "item_butterfly", "item_satanic" }, "item_silver_edge")
        end
        if threats.regenCount >= 2 then
            replaceOrAppend(base, { "item_butterfly", "item_abyssal_blade" }, "item_skadi")
        end
        if threats.mobileCount >= 2 and role == C.ROLE_MID then
            replaceOrAppend(base, { "item_kaya_and_sange", "item_devastator" }, "item_orchid")
        end
    elseif role == C.ROLE_OFFLANE then
        if threats.magicCount >= 3 then
            replaceOrAppend(base, { "item_crimson_guard", "item_blade_mail", "item_vanguard" }, "item_pipe")
        end
        if threats.regenCount >= 2 then
            replaceOrAppend(base, { "item_assault", "item_heart" }, "item_shivas_guard")
        end
    else
        -- Pos 4/5 Supports adapt defensive/utility counter-items
        if threats.regenCount >= 2 and role == C.ROLE_ROAM then
            replaceOrAppend(base, { "item_aether_lens", "item_solar_crest" }, "item_spirit_vessel")
        end
        if threats.magicCount >= 3 then
            replaceOrAppend(base, { "item_solar_crest" }, "item_glimmer_cape")
        end
        if threats.mobileCount >= 2 then
            replaceOrAppend(base, { "item_aeon_disk" }, "item_rod_of_atos")
        end
    end

    return base
end

--------------------------------------------------------------------------------
-- Recursive Native Recipe Resolver (100% Patch-Proof via GetItemComponents!)
--------------------------------------------------------------------------------
function IB.ExpandItemToComponents(itemName, depth)
    depth = depth or 0
    if depth > 5 or not itemName then
        return { itemName }
    end
    local comps = GetItemComponents and GetItemComponents(itemName) or nil
    if not comps or #comps == 0 then
        return { itemName }
    end
    -- Dota 2 GetItemComponents returns a table of recipe variants: {{comp1, comp2, ...}}
    local recipe = comps[1]
    if type(recipe) ~= "table" or #recipe == 0 then
        return { itemName }
    end
    local flat = {}
    for i = 1, #recipe do
        local sub = IB.ExpandItemToComponents(recipe[i], depth + 1)
        for j = 1, #sub do
            table.insert(flat, sub[j])
        end
    end
    return flat
end

-- Counts how many copies of each item the bot currently owns (main + backpack + stash)
function IB.GetOwnedItemCounts(bot)
    local counts = {}
    for slot = 0, 14 do
        local item = bot:GetItemInSlot(slot)
        if item then
            local name = item:GetName()
            counts[name] = (counts[name] or 0) + 1
        end
    end
    return counts
end

-- Computes the exact next raw component to purchase for the current target item
function IB.GetNextComponentForTarget(bot, targetItem, ownedCounts)
    if (ownedCounts[targetItem] or 0) > 0 then
        ownedCounts[targetItem] = ownedCounts[targetItem] - 1
        return nil -- Already completed this target!
    end

    local comps = GetItemComponents and GetItemComponents(targetItem) or nil
    if not comps or #comps == 0 or type(comps[1]) ~= "table" or #comps[1] == 0 then
        return targetItem
    end

    local recipe = comps[1]
    -- Recursively find first missing sub-component (non-recipes before recipes!)
    local recipeItem = nil
    for i = 1, #recipe do
        local part = recipe[i]
        if string.find(part, "^item_recipe_") then
            recipeItem = part
        else
            local missing = IB.GetNextComponentForTarget(bot, part, ownedCounts)
            if missing then
                return missing
            end
        end
    end

    -- All non-recipe pieces owned: buy the recipe last!
    if recipeItem then
        if (ownedCounts[recipeItem] or 0) > 0 then
            ownedCounts[recipeItem] = ownedCounts[recipeItem] - 1
            return nil
        end
        return recipeItem
    end

    return nil
end

return IB
