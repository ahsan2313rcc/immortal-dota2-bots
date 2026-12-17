--------------------------------------------------------------------------------
-- ImmortalAI: Competitive Drafting Engine (Synergy, Counters & Lane Strength)
-- Upgrades OpenHyperAI's hero_selection.lua with 6 Immortal-level dimensions:
--   1. Statistical + Curated Hard Counter-Picking (Dotabuff + aba_matchups +
--      archetype counters vs Illusions, High-Regen, Mobility, Channelers, Bex)
--   2. Team Synergy & Wombo-Combo Pairing (aligned with ImmortalAI/hero_combos)
--   3. Sidelane Partner Chemistry & Mid 1v1 Lane Strength (Melee+Ranged balance,
--      Babysitter+Greedy protection, Kill-Lane setups, Anti-Bully Mid matchups)
--   4. Macro Team Completeness (Stuns >= 3, Frontline/Initiation, Tower Push,
--      Physical/Magic balance, Greedy-Core cap, 5-Melee/5-Ranged prevention)
--   5. Additive Role-Fit & Weak-Hero Scoring (fixes negative-multiplier bug)
--   6. Immortal Pick Order (Pos 5 -> Pos 4 -> Pos 3 -> Pos 1 -> Pos 2)
--------------------------------------------------------------------------------

local DE = {}

local function setFromList(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

--------------------------------------------------------------------------------
-- 1. Hero Trait & Lane Strength Profiles (Covers all 128 Heroes incl. Bex & Bogg)
--------------------------------------------------------------------------------
local STRONG_LANERS = setFromList({
    -- Dominant Mids & Sidelane Bullies
    "npc_dota_hero_huskar", "npc_dota_hero_viper", "npc_dota_hero_razor",
    "npc_dota_hero_obsidian_destroyer", "npc_dota_hero_queenofpain", "npc_dota_hero_lina",
    "npc_dota_hero_nevermore", "npc_dota_hero_necrophos", "npc_dota_hero_batrider",
    "npc_dota_hero_broodmother", "npc_dota_hero_lone_druid", "npc_dota_hero_monkey_king",
    "npc_dota_hero_sniper", "npc_dota_hero_death_prophet", "npc_dota_hero_leshrac",
    "npc_dota_hero_kunkka", "npc_dota_hero_dragon_knight", "npc_dota_hero_templar_assassin",
    "npc_dota_hero_shredder", "npc_dota_hero_primal_beast", "npc_dota_hero_dawnbreaker",
    -- Dominant Sidelane Supports & Offlaners
    "npc_dota_hero_undying", "npc_dota_hero_jakiro", "npc_dota_hero_venomancer",
    "npc_dota_hero_lich", "npc_dota_hero_crystal_maiden", "npc_dota_hero_ogre_magi",
    "npc_dota_hero_treant", "npc_dota_hero_bane", "npc_dota_hero_enchantress",
    "npc_dota_hero_warlock", "npc_dota_hero_dazzle", "npc_dota_hero_oracle",
    "npc_dota_hero_snapfire", "npc_dota_hero_hoodwink", "npc_dota_hero_skywrath_mage",
    "npc_dota_hero_witch_doctor", "npc_dota_hero_shadow_shaman", "npc_dota_hero_lion",
    "npc_dota_hero_abaddon", "npc_dota_hero_clockwerk", "npc_dota_hero_tusk",
    "npc_dota_hero_marci", "npc_dota_hero_centaur", "npc_dota_hero_axe",
    "npc_dota_hero_mars", "npc_dota_hero_slardar", "npc_dota_hero_legion_commander",
    "npc_dota_hero_tidehunter", "npc_dota_hero_abyssal_underlord", "npc_dota_hero_bristleback",
    "npc_dota_hero_ursa", "npc_dota_hero_juggernaut", "npc_dota_hero_chaos_knight",
    "npc_dota_hero_lifestealer", "npc_dota_hero_gyrocopter", "npc_dota_hero_weaver",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_kez", "npc_dota_hero_largo",
    "npc_dota_hero_bex",
})

local GREEDY_WEAK_LANERS = setFromList({
    "npc_dota_hero_spectre", "npc_dota_hero_antimage", "npc_dota_hero_medusa",
    "npc_dota_hero_phantom_lancer", "npc_dota_hero_morphling", "npc_dota_hero_terrorblade",
    "npc_dota_hero_faceless_void", "npc_dota_hero_slark", "npc_dota_hero_phantom_assassin",
    "npc_dota_hero_alchemist", "npc_dota_hero_naga_siren", "npc_dota_hero_drow_ranger",
    "npc_dota_hero_arc_warden", "npc_dota_hero_riki", "npc_dota_hero_troll_warlord",
    "npc_dota_hero_luna", "npc_dota_hero_sven", "npc_dota_hero_muerta",
    "npc_dota_hero_pudge", "npc_dota_hero_rubick", "npc_dota_hero_nyx_assassin",
    "npc_dota_hero_bounty_hunter", "npc_dota_hero_earth_spirit", "npc_dota_hero_invoker",
    "npc_dota_hero_storm_spirit", "npc_dota_hero_tinker", "npc_dota_hero_meepo",
})

local BABYSIT_SUPPORTS = setFromList({
    "npc_dota_hero_undying", "npc_dota_hero_jakiro", "npc_dota_hero_warlock",
    "npc_dota_hero_lich", "npc_dota_hero_crystal_maiden", "npc_dota_hero_oracle",
    "npc_dota_hero_dazzle", "npc_dota_hero_ogre_magi", "npc_dota_hero_treant",
    "npc_dota_hero_bane", "npc_dota_hero_abaddon", "npc_dota_hero_omniknight",
    "npc_dota_hero_enchantress", "npc_dota_hero_snapfire", "npc_dota_hero_venomancer",
    "npc_dota_hero_witch_doctor", "npc_dota_hero_disruptor", "npc_dota_hero_silencer",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_shadow_demon", "npc_dota_hero_largo",
    "npc_dota_hero_bex", "npc_dota_hero_ringmaster",
})

local KILL_LANE_CORES = setFromList({
    "npc_dota_hero_juggernaut", "npc_dota_hero_ursa", "npc_dota_hero_slark",
    "npc_dota_hero_chaos_knight", "npc_dota_hero_monkey_king", "npc_dota_hero_sven",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_gyrocopter", "npc_dota_hero_razor",
    "npc_dota_hero_viper", "npc_dota_hero_bloodseeker", "npc_dota_hero_weaver",
    "npc_dota_hero_axe", "npc_dota_hero_mars", "npc_dota_hero_slardar",
    "npc_dota_hero_centaur", "npc_dota_hero_legion_commander", "npc_dota_hero_primal_beast",
    "npc_dota_hero_dawnbreaker", "npc_dota_hero_sand_king", "npc_dota_hero_shredder",
    "npc_dota_hero_night_stalker", "npc_dota_hero_kez",
})

local KILL_LANE_SUPPORTS = setFromList({
    "npc_dota_hero_crystal_maiden", "npc_dota_hero_shadow_shaman", "npc_dota_hero_lion",
    "npc_dota_hero_venomancer", "npc_dota_hero_jakiro", "npc_dota_hero_skywrath_mage",
    "npc_dota_hero_grimstroke", "npc_dota_hero_vengefulspirit", "npc_dota_hero_snapfire",
    "npc_dota_hero_marci", "npc_dota_hero_clockwerk", "npc_dota_hero_tusk",
    "npc_dota_hero_witch_doctor", "npc_dota_hero_hoodwink", "npc_dota_hero_tiny",
    "npc_dota_hero_dark_willow", "npc_dota_hero_earthshaker", "npc_dota_hero_bex",
})

local MELEE_LANE_BULLY_SUPPS = setFromList({
    "npc_dota_hero_undying", "npc_dota_hero_ogre_magi", "npc_dota_hero_treant",
    "npc_dota_hero_clockwerk", "npc_dota_hero_tusk", "npc_dota_hero_abaddon",
    "npc_dota_hero_marci", "npc_dota_hero_spirit_breaker", "npc_dota_hero_largo",
})

local SUSTAIN_HEROES = setFromList({
    "npc_dota_hero_warlock", "npc_dota_hero_oracle", "npc_dota_hero_dazzle",
    "npc_dota_hero_abaddon", "npc_dota_hero_omniknight", "npc_dota_hero_treant",
    "npc_dota_hero_witch_doctor", "npc_dota_hero_undying", "npc_dota_hero_enchantress",
    "npc_dota_hero_chen", "npc_dota_hero_wisp", "npc_dota_hero_phoenix",
    "npc_dota_hero_pugna", "npc_dota_hero_largo", "npc_dota_hero_necrophos",
    "npc_dota_hero_juggernaut", "npc_dota_hero_lifestealer", "npc_dota_hero_dawnbreaker",
})

local POKE_HARASS_HEROES = setFromList({
    "npc_dota_hero_venomancer", "npc_dota_hero_viper", "npc_dota_hero_necrophos",
    "npc_dota_hero_undying", "npc_dota_hero_jakiro", "npc_dota_hero_skywrath_mage",
    "npc_dota_hero_zuus", "npc_dota_hero_hoodwink", "npc_dota_hero_snapfire",
    "npc_dota_hero_sniper", "npc_dota_hero_silencer", "npc_dota_hero_queenofpain",
    "npc_dota_hero_lina", "npc_dota_hero_bex",
})

local MID_DOMINATORS = setFromList({
    "npc_dota_hero_huskar", "npc_dota_hero_viper", "npc_dota_hero_obsidian_destroyer",
    "npc_dota_hero_razor", "npc_dota_hero_queenofpain", "npc_dota_hero_lina",
    "npc_dota_hero_nevermore", "npc_dota_hero_sniper", "npc_dota_hero_necrophos",
    "npc_dota_hero_batrider", "npc_dota_hero_broodmother", "npc_dota_hero_lone_druid",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_leshrac", "npc_dota_hero_kunkka",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_death_prophet", "npc_dota_hero_monkey_king",
})

local SAFE_WAVECLEAR_MIDS = setFromList({
    "npc_dota_hero_lina", "npc_dota_hero_puck", "npc_dota_hero_queenofpain",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_kunkka", "npc_dota_hero_death_prophet",
    "npc_dota_hero_leshrac", "npc_dota_hero_zuus", "npc_dota_hero_sniper",
    "npc_dota_hero_nevermore", "npc_dota_hero_ember_spirit", "npc_dota_hero_void_spirit",
    "npc_dota_hero_storm_spirit", "npc_dota_hero_tiny", "npc_dota_hero_viper",
    "npc_dota_hero_razor", "npc_dota_hero_necrophos", "npc_dota_hero_earthshaker",
})

--------------------------------------------------------------------------------
-- 2. Archetype Counter Matrix (Enemy Threat -> Our Best Counter Heroes)
--------------------------------------------------------------------------------
local THREAT_ILLUSIONS = setFromList({
    "npc_dota_hero_phantom_lancer", "npc_dota_hero_naga_siren", "npc_dota_hero_terrorblade",
    "npc_dota_hero_chaos_knight", "npc_dota_hero_meepo", "npc_dota_hero_broodmother",
    "npc_dota_hero_lycan", "npc_dota_hero_chen", "npc_dota_hero_visage",
    "npc_dota_hero_enigma", "npc_dota_hero_furion",
})
local COUNTER_ILLUSIONS = setFromList({
    "npc_dota_hero_earthshaker", "npc_dota_hero_sven", "npc_dota_hero_leshrac",
    "npc_dota_hero_ember_spirit", "npc_dota_hero_axe", "npc_dota_hero_sand_king",
    "npc_dota_hero_abyssal_underlord", "npc_dota_hero_lina", "npc_dota_hero_jakiro",
    "npc_dota_hero_gyrocopter", "npc_dota_hero_luna", "npc_dota_hero_medusa",
    "npc_dota_hero_magnataur", "npc_dota_hero_tidehunter", "npc_dota_hero_grimstroke",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_kunkka", "npc_dota_hero_lion",
    "npc_dota_hero_dazzle", "npc_dota_hero_elder_titan", "npc_dota_hero_pangolier",
    "npc_dota_hero_shredder", "npc_dota_hero_pugna", "npc_dota_hero_necrophos",
    "npc_dota_hero_bex",
})

local THREAT_REGEN = setFromList({
    "npc_dota_hero_huskar", "npc_dota_hero_necrophos", "npc_dota_hero_alchemist",
    "npc_dota_hero_morphling", "npc_dota_hero_shredder", "npc_dota_hero_bristleback",
    "npc_dota_hero_slark", "npc_dota_hero_abaddon", "npc_dota_hero_oracle",
    "npc_dota_hero_dazzle", "npc_dota_hero_lifestealer", "npc_dota_hero_pudge",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_wisp", "npc_dota_hero_largo",
})
local COUNTER_REGEN = setFromList({
    "npc_dota_hero_ancient_apparition", "npc_dota_hero_viper", "npc_dota_hero_necrophos",
    "npc_dota_hero_doom_bringer", "npc_dota_hero_shadow_demon", "npc_dota_hero_axe",
    "npc_dota_hero_lina", "npc_dota_hero_lion", "npc_dota_hero_legion_commander",
    "npc_dota_hero_ursa", "npc_dota_hero_lifestealer", "npc_dota_hero_enigma",
    "npc_dota_hero_slark", "npc_dota_hero_shredder", "npc_dota_hero_venomancer",
    "npc_dota_hero_slardar", "npc_dota_hero_hoodwink",
})

local THREAT_MOBILE = setFromList({
    "npc_dota_hero_storm_spirit", "npc_dota_hero_ember_spirit", "npc_dota_hero_void_spirit",
    "npc_dota_hero_puck", "npc_dota_hero_queenofpain", "npc_dota_hero_weaver",
    "npc_dota_hero_antimage", "npc_dota_hero_slark", "npc_dota_hero_tinker",
    "npc_dota_hero_morphling", "npc_dota_hero_pangolier", "npc_dota_hero_kez",
    "npc_dota_hero_faceless_void", "npc_dota_hero_riki",
})
local COUNTER_MOBILE = setFromList({
    "npc_dota_hero_lion", "npc_dota_hero_shadow_shaman", "npc_dota_hero_puck",
    "npc_dota_hero_disruptor", "npc_dota_hero_skywrath_mage", "npc_dota_hero_silencer",
    "npc_dota_hero_doom_bringer", "npc_dota_hero_legion_commander", "npc_dota_hero_axe",
    "npc_dota_hero_faceless_void", "npc_dota_hero_night_stalker", "npc_dota_hero_bloodseeker",
    "npc_dota_hero_slark", "npc_dota_hero_earth_spirit", "npc_dota_hero_riki",
    "npc_dota_hero_grimstroke", "npc_dota_hero_bane", "npc_dota_hero_death_prophet",
    "npc_dota_hero_drow_ranger", "npc_dota_hero_crystal_maiden", "npc_dota_hero_bex",
})

local THREAT_CHANNEL = setFromList({
    "npc_dota_hero_enigma", "npc_dota_hero_crystal_maiden", "npc_dota_hero_witch_doctor",
    "npc_dota_hero_bane", "npc_dota_hero_pudge", "npc_dota_hero_shadow_shaman",
    "npc_dota_hero_sand_king", "npc_dota_hero_pugna", "npc_dota_hero_warlock",
    "npc_dota_hero_tinker", "npc_dota_hero_bex",
})
local COUNTER_CHANNEL = setFromList({
    "npc_dota_hero_silencer", "npc_dota_hero_rubick", "npc_dota_hero_vengefulspirit",
    "npc_dota_hero_clockwerk", "npc_dota_hero_earthshaker", "npc_dota_hero_nyx_assassin",
    "npc_dota_hero_disruptor", "npc_dota_hero_magnataur", "npc_dota_hero_warlock",
    "npc_dota_hero_sniper", "npc_dota_hero_beastmaster", "npc_dota_hero_bane",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_tidehunter", "npc_dota_hero_pudge",
})

local COUNTER_BEX = setFromList({
    "npc_dota_hero_abaddon", "npc_dota_hero_oracle", "npc_dota_hero_legion_commander",
    "npc_dota_hero_slark", "npc_dota_hero_lifestealer", "npc_dota_hero_juggernaut",
    "npc_dota_hero_tidehunter", "npc_dota_hero_omniknight", "npc_dota_hero_silencer",
    "npc_dota_hero_rubick",
})

local RELIABLE_STUNS = setFromList({
    "npc_dota_hero_lion", "npc_dota_hero_shadow_shaman", "npc_dota_hero_sven",
    "npc_dota_hero_chaos_knight", "npc_dota_hero_wraith_king", "npc_dota_hero_skeleton_king",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_tiny", "npc_dota_hero_centaur",
    "npc_dota_hero_slardar", "npc_dota_hero_sand_king", "npc_dota_hero_axe",
    "npc_dota_hero_legion_commander", "npc_dota_hero_earthshaker", "npc_dota_hero_tidehunter",
    "npc_dota_hero_magnataur", "npc_dota_hero_mars", "npc_dota_hero_enigma",
    "npc_dota_hero_faceless_void", "npc_dota_hero_vengefulspirit", "npc_dota_hero_bane",
    "npc_dota_hero_ogre_magi", "npc_dota_hero_crystal_maiden", "npc_dota_hero_jakiro",
    "npc_dota_hero_lina", "npc_dota_hero_leshrac", "npc_dota_hero_witch_doctor",
    "npc_dota_hero_rubick", "npc_dota_hero_nyx_assassin", "npc_dota_hero_clockwerk",
    "npc_dota_hero_tusk", "npc_dota_hero_spirit_breaker", "npc_dota_hero_primal_beast",
    "npc_dota_hero_dawnbreaker", "npc_dota_hero_beastmaster", "npc_dota_hero_doom_bringer",
    "npc_dota_hero_storm_spirit", "npc_dota_hero_puck", "npc_dota_hero_disruptor",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_snapfire", "npc_dota_hero_hoodwink",
    "npc_dota_hero_marci", "npc_dota_hero_bex", "npc_dota_hero_largo",
})

local HARD_INITIATORS = setFromList({
    "npc_dota_hero_axe", "npc_dota_hero_centaur", "npc_dota_hero_tidehunter",
    "npc_dota_hero_magnataur", "npc_dota_hero_mars", "npc_dota_hero_earthshaker",
    "npc_dota_hero_sand_king", "npc_dota_hero_slardar", "npc_dota_hero_enigma",
    "npc_dota_hero_legion_commander", "npc_dota_hero_faceless_void", "npc_dota_hero_primal_beast",
    "npc_dota_hero_clockwerk", "npc_dota_hero_spirit_breaker", "npc_dota_hero_puck",
    "npc_dota_hero_batrider", "npc_dota_hero_beastmaster", "npc_dota_hero_night_stalker",
    "npc_dota_hero_dawnbreaker", "npc_dota_hero_tiny", "npc_dota_hero_tusk",
    "npc_dota_hero_bex",
})

local TOWER_PUSHERS = setFromList({
    "npc_dota_hero_luna", "npc_dota_hero_terrorblade", "npc_dota_hero_drow_ranger",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_death_prophet", "npc_dota_hero_leshrac",
    "npc_dota_hero_pugna", "npc_dota_hero_shadow_shaman", "npc_dota_hero_jakiro",
    "npc_dota_hero_lone_druid", "npc_dota_hero_lycan", "npc_dota_hero_beastmaster",
    "npc_dota_hero_broodmother", "npc_dota_hero_furion", "npc_dota_hero_visage",
    "npc_dota_hero_tiny", "npc_dota_hero_sniper", "npc_dota_hero_clinkz",
    "npc_dota_hero_troll_warlord", "npc_dota_hero_juggernaut", "npc_dota_hero_sven",
    "npc_dota_hero_chaos_knight", "npc_dota_hero_morphling", "npc_dota_hero_medusa",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_lina", "npc_dota_hero_chen",
    "npc_dota_hero_windrunner", "npc_dota_hero_weaver", "npc_dota_hero_razor",
})

local MAGIC_HEAVY = setFromList({
    "npc_dota_hero_zuus", "npc_dota_hero_leshrac", "npc_dota_hero_lina",
    "npc_dota_hero_skywrath_mage", "npc_dota_hero_invoker", "npc_dota_hero_storm_spirit",
    "npc_dota_hero_puck", "npc_dota_hero_queenofpain", "npc_dota_hero_necrophos",
    "npc_dota_hero_pugna", "npc_dota_hero_jakiro", "npc_dota_hero_crystal_maiden",
    "npc_dota_hero_lion", "npc_dota_hero_lich", "npc_dota_hero_venomancer",
    "npc_dota_hero_ancient_apparition", "npc_dota_hero_phoenix", "npc_dota_hero_disruptor",
    "npc_dota_hero_sand_king", "npc_dota_hero_shredder", "npc_dota_hero_tinker",
    "npc_dota_hero_earthshaker", "npc_dota_hero_bex",
})

local PHYSICAL_HEAVY = setFromList({
    "npc_dota_hero_sven", "npc_dota_hero_phantom_assassin", "npc_dota_hero_juggernaut",
    "npc_dota_hero_drow_ranger", "npc_dota_hero_sniper", "npc_dota_hero_ursa",
    "npc_dota_hero_troll_warlord", "npc_dota_hero_terrorblade", "npc_dota_hero_medusa",
    "npc_dota_hero_luna", "npc_dota_hero_templar_assassin", "npc_dota_hero_slark",
    "npc_dota_hero_lifestealer", "npc_dota_hero_chaos_knight", "npc_dota_hero_faceless_void",
    "npc_dota_hero_antimage", "npc_dota_hero_morphling", "npc_dota_hero_weaver",
    "npc_dota_hero_clinkz", "npc_dota_hero_monkey_king", "npc_dota_hero_slardar",
    "npc_dota_hero_legion_commander", "npc_dota_hero_phantom_lancer", "npc_dota_hero_kez",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_gyrocopter", "npc_dota_hero_dragon_knight",
})

--------------------------------------------------------------------------------
-- 3. Curated Immortal Wombo-Combo & Synergy Pairs (Aligned with hero_combos.lua)
--------------------------------------------------------------------------------
local WOMBO_SETUP = setFromList({
    "npc_dota_hero_magnataur", "npc_dota_hero_enigma", "npc_dota_hero_tidehunter",
    "npc_dota_hero_axe", "npc_dota_hero_mars", "npc_dota_hero_earthshaker",
    "npc_dota_hero_dark_seer", "npc_dota_hero_sand_king", "npc_dota_hero_puck",
    "npc_dota_hero_centaur", "npc_dota_hero_bex",
})

local WOMBO_FOLLOWUP = setFromList({
    "npc_dota_hero_lina", "npc_dota_hero_leshrac", "npc_dota_hero_invoker",
    "npc_dota_hero_jakiro", "npc_dota_hero_crystal_maiden", "npc_dota_hero_witch_doctor",
    "npc_dota_hero_skywrath_mage", "npc_dota_hero_disruptor", "npc_dota_hero_phoenix",
    "npc_dota_hero_nevermore", "npc_dota_hero_gyrocopter", "npc_dota_hero_sven",
    "npc_dota_hero_snapfire", "npc_dota_hero_lich", "npc_dota_hero_ancient_apparition",
    "npc_dota_hero_enigma", "npc_dota_hero_earthshaker", "npc_dota_hero_bex",
})

local CHRONO_PARTNERS = setFromList({
    "npc_dota_hero_invoker", "npc_dota_hero_skywrath_mage", "npc_dota_hero_witch_doctor",
    "npc_dota_hero_jakiro", "npc_dota_hero_lich", "npc_dota_hero_snapfire",
    "npc_dota_hero_lina", "npc_dota_hero_phoenix", "npc_dota_hero_disruptor",
    "npc_dota_hero_ancient_apparition", "npc_dota_hero_sniper", "npc_dota_hero_drow_ranger",
    "npc_dota_hero_zuus", "npc_dota_hero_bex",
})

local BEX_GRASP_CARRIERS = setFromList({
    "npc_dota_hero_axe", "npc_dota_hero_centaur", "npc_dota_hero_magnataur",
    "npc_dota_hero_mars", "npc_dota_hero_tidehunter", "npc_dota_hero_sand_king",
    "npc_dota_hero_slardar", "npc_dota_hero_primal_beast", "npc_dota_hero_spirit_breaker",
    "npc_dota_hero_clockwerk", "npc_dota_hero_sven", "npc_dota_hero_ursa",
    "npc_dota_hero_dawnbreaker", "npc_dota_hero_legion_commander",
})

local DUEL_FOLLOWUPS = setFromList({
    "npc_dota_hero_skywrath_mage", "npc_dota_hero_invoker", "npc_dota_hero_ancient_apparition",
    "npc_dota_hero_snapfire", "npc_dota_hero_zuus", "npc_dota_hero_dawnbreaker",
    "npc_dota_hero_lion", "npc_dota_hero_shadow_shaman", "npc_dota_hero_oracle",
    "npc_dota_hero_pugna", "npc_dota_hero_lina",
})

local EMPOWER_CARRIES = setFromList({
    "npc_dota_hero_sven", "npc_dota_hero_phantom_assassin", "npc_dota_hero_juggernaut",
    "npc_dota_hero_faceless_void", "npc_dota_hero_troll_warlord", "npc_dota_hero_ursa",
    "npc_dota_hero_antimage", "npc_dota_hero_chaos_knight", "npc_dota_hero_lifestealer",
    "npc_dota_hero_monkey_king", "npc_dota_hero_kez",
})

local SAVE_SUPPS = setFromList({
    "npc_dota_hero_oracle", "npc_dota_hero_abaddon", "npc_dota_hero_dazzle",
    "npc_dota_hero_wisp", "npc_dota_hero_omniknight", "npc_dota_hero_shadow_demon",
    "npc_dota_hero_largo", "npc_dota_hero_ringmaster",
})

local ALLIN_CARRIES = setFromList({
    "npc_dota_hero_huskar", "npc_dota_hero_phantom_assassin", "npc_dota_hero_sven",
    "npc_dota_hero_ursa", "npc_dota_hero_troll_warlord", "npc_dota_hero_gyrocopter",
    "npc_dota_hero_leshrac", "npc_dota_hero_morphling", "npc_dota_hero_alchemist",
    "npc_dota_hero_terrorblade", "npc_dota_hero_slark", "npc_dota_hero_kez",
})

local MINUS_ARMOR_SQUAD = setFromList({
    "npc_dota_hero_slardar", "npc_dota_hero_vengefulspirit", "npc_dota_hero_dazzle",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_weaver", "npc_dota_hero_tidehunter",
    "npc_dota_hero_snapfire", "npc_dota_hero_shadow_fiend", "npc_dota_hero_nevermore",
    "npc_dota_hero_elder_titan", "npc_dota_hero_drow_ranger",
})

local RANGED_HEROES_EXTRA = setFromList({
    "npc_dota_hero_bex", "npc_dota_hero_ringmaster", "npc_dota_hero_muerta",
    "npc_dota_hero_hoodwink", "npc_dota_hero_snapfire", "npc_dota_hero_dark_willow",
    "npc_dota_hero_grimstroke",
})

--------------------------------------------------------------------------------
-- Internal Helpers
--------------------------------------------------------------------------------
local function isRangedHero(heroName, Role)
    if RANGED_HEROES_EXTRA[heroName] then return true end
    if Role and Role.IsRanged then
        return Role.IsRanged(heroName)
    end
    return false
end

local function isMeleeHero(heroName, Role)
    return not isRangedHero(heroName, Role)
end

local function isDurableHero(heroName, Role)
    if HARD_INITIATORS[heroName] then return true end
    if Role and Role.IsDurable then
        return Role.IsDurable(heroName)
    end
    return false
end

local function signedSqrt(x)
    if x >= 0 then return math.sqrt(x) end
    return -math.sqrt(-x)
end

-- Determine which position (1..5) is our direct lane partner
-- Safe Lane: Pos 1 <-> Pos 5 | Offlane: Pos 3 <-> Pos 4 | Mid: solo
local function getLanePartnerPos(posIndex)
    if posIndex == 1 then return 5 end
    if posIndex == 5 then return 1 end
    if posIndex == 3 then return 4 end
    if posIndex == 4 then return 3 end
    return nil
end

-- Estimate an enemy hero's most likely role (1..5) from HeroPositionMap
local function estimateHeroPrimaryPos(heroName, HeroPositionMap)
    local weights = HeroPositionMap and HeroPositionMap[heroName]
    if not weights then return nil end
    local bestPos, bestW = 1, -1
    for p = 1, 5 do
        if (weights[p] or 0) > bestW then
            bestW = weights[p] or 0
            bestPos = p
        end
    end
    return bestPos
end

-- Check if enemyPos directly lanes against our posIndex
-- Our Safe (1,5) lanes vs Enemy Offlane (3,4)
-- Our Offlane (3,4) lanes vs Enemy Safe (1,5)
-- Our Mid (2) lanes vs Enemy Mid (2)
local function isDirectLaneOpponent(ourPos, enemyPos)
    if not ourPos or not enemyPos then return false end
    if ourPos == 2 and enemyPos == 2 then return true end
    if (ourPos == 1 or ourPos == 5) and (enemyPos == 3 or enemyPos == 4) then return true end
    if (ourPos == 3 or ourPos == 4) and (enemyPos == 1 or enemyPos == 5) then return true end
    return false
end

--------------------------------------------------------------------------------
-- Public API: Immortal Pick-Order Slot Offset
-- Drafts Supports FIRST -> Offlane -> Carry -> Mid LAST for max counter-picks!
--------------------------------------------------------------------------------
local ROLE_PICK_ORDER = {
    [5] = 0, -- Hard Support opens draft
    [4] = 1, -- Soft Support picks 2nd
    [3] = 2, -- Offlane picks 3rd
    [1] = 3, -- Safe-lane Carry picks 4th (sees enemy offlane!)
    [2] = 4, -- Mid picks LAST (sees enemy mid & full draft!)
}

function DE.GetPickOrderIndex(role)
    return ROLE_PICK_ORDER[role] or 2
end

--------------------------------------------------------------------------------
-- Public API: Score a Candidate Hero Across All 6 Immortal Dimensions
-- Params (ctx):
--   cand            : string (e.g. "npc_dota_hero_mars")
--   posIndex        : number 1..5 (our slot's assigned role)
--   allyEntries     : list of { name = string, pos = number|nil } already picked on our team
--   enemyNames      : list of string already picked on enemy team
--   matchups        : FretBots/matchups_data table
--   HeroMatchups    : FunLib/aba_matchups module (optional)
--   HeroPositionMap : FunLib/aba_hero_pos_weights table
--   Role            : FunLib/aba_role module
--   isWeak          : boolean
--   weakPenalty     : number (0..1)
--------------------------------------------------------------------------------
function DE.ScoreCandidate(ctx)
    local cand            = ctx.cand
    local posIndex        = ctx.posIndex or 3
    local allyEntries     = ctx.allyEntries or {}
    local enemyNames      = ctx.enemyNames or {}
    local matchups        = ctx.matchups or {}
    local HeroMatchups    = ctx.HeroMatchups
    local HeroPositionMap = ctx.HeroPositionMap or {}
    local Role            = ctx.Role
    local isWeak          = ctx.isWeak or false
    local OHA_WEAK_OR_BUGGY = {
        npc_dota_hero_chen = 5.5, npc_dota_hero_visage = 4.5, npc_dota_hero_tinker = 5.0,
        npc_dota_hero_lone_druid = 5.5, npc_dota_hero_wisp = 5.5,
        npc_dota_hero_elder_titan = 4.0, npc_dota_hero_dark_willow = 3.5, npc_dota_hero_hoodwink = 3.5,
        npc_dota_hero_muerta = 3.5, npc_dota_hero_marci = 3.5, npc_dota_hero_primal_beast = 3.5,
        npc_dota_hero_keeper_of_the_light = 3.5, npc_dota_hero_phoenix = 3.5,
        npc_dota_hero_pangolier = 3.5, npc_dota_hero_tusk = 3.0,
    }
    local weakPenalty     = ctx.weakPenalty or 1.0

    local breakdown = {
        counter = 0,
        synergy = 0,
        lane    = 0,
        comp    = 0,
        roleFit = 0,
        weak    = -(OHA_WEAK_OR_BUGGY[cand] or 0),
    }

    local candRanged = isRangedHero(cand, Role)
    local candMelee  = not candRanged

    ----------------------------------------------------------------------------
    -- 1. COUNTER-PICKING (Statistical + Curated + Archetype Threat Counters)
    ----------------------------------------------------------------------------
    local enemyLaneOpponents = {}
    local enemyPokeCount = 0
    local enemyIlluCount, enemyRegenCount, enemyMobCount, enemyChanCount = 0, 0, 0, 0
    local enemyHasBex = false

    for i = 1, #enemyNames do
        local e = enemyNames[i]
        local ePos = estimateHeroPrimaryPos(e, HeroPositionMap)
        local directLane = isDirectLaneOpponent(posIndex, ePos)
        if directLane then
            table.insert(enemyLaneOpponents, { name = e, pos = ePos })
        end

        -- 1A. Statistical Dotabuff matchup matrix (weighted 1.4x vs direct lane opponent!)
        local adv = nil
        if matchups[cand] and matchups[cand][e] ~= nil then
            adv = -1 * matchups[cand][e] -- positive means cand beats e
        elseif matchups[e] and matchups[e][cand] ~= nil then
            adv = matchups[e][cand]
        end
        if adv ~= nil then
            local laneMult = directLane and (posIndex == 2 and 1.65 or 1.35) or 1.0
            breakdown.counter = breakdown.counter + signedSqrt(adv) * 1.45 * laneMult
        end

        -- 1B. Curated hard-counter lists (aba_matchups.lua — previously unused for enemies!)
        if HeroMatchups and HeroMatchups.IsCounter then
            if HeroMatchups.IsCounter(cand, e) then
                breakdown.counter = breakdown.counter + (directLane and 3.8 or 3.0)
            end
            if HeroMatchups.IsCounter(e, cand) then
                breakdown.counter = breakdown.counter - (directLane and 4.0 or 3.2)
            end
        end

        -- Track enemy threats
        if THREAT_ILLUSIONS[e] then enemyIlluCount  = enemyIlluCount  + 1 end
        if THREAT_REGEN[e]     then enemyRegenCount = enemyRegenCount + 1 end
        if THREAT_MOBILE[e]    then enemyMobCount   = enemyMobCount   + 1 end
        if THREAT_CHANNEL[e]   then enemyChanCount  = enemyChanCount  + 1 end
        if POKE_HARASS_HEROES[e] and directLane then enemyPokeCount = enemyPokeCount + 1 end
        if e == "npc_dota_hero_bex" then enemyHasBex = true end
    end

    -- 1C. Tactical Archetype Counter Bonuses
    if enemyIlluCount > 0 and COUNTER_ILLUSIONS[cand] then
        breakdown.counter = breakdown.counter + math.min(5.0, 2.8 * enemyIlluCount)
    end
    if enemyRegenCount > 0 and COUNTER_REGEN[cand] then
        breakdown.counter = breakdown.counter + math.min(5.2, 2.8 * enemyRegenCount)
    end
    if enemyMobCount > 0 and COUNTER_MOBILE[cand] then
        breakdown.counter = breakdown.counter + math.min(5.0, 2.5 * enemyMobCount)
    end
    if enemyChanCount > 0 and COUNTER_CHANNEL[cand] then
        breakdown.counter = breakdown.counter + math.min(3.6, 1.8 * enemyChanCount)
    end
    if enemyHasBex and COUNTER_BEX[cand] then
        breakdown.counter = breakdown.counter + 2.8
    end

    ----------------------------------------------------------------------------
    -- 2. TEAM SYNERGY & WOMBO-COMBO PAIRING
    ----------------------------------------------------------------------------
    local allyStuns, allyInits, allyPushers = 0, 0, 0
    local allyMelee, allyRanged = 0, 0
    local allyMagic, allyPhys = 0, 0
    local allyGreedy = 0
    local lanePartner = nil
    local partnerPos = getLanePartnerPos(posIndex)

    for i = 1, #allyEntries do
        local ally = allyEntries[i].name
        local aPos = allyEntries[i].pos
        if ally and ally ~= "" and ally ~= cand then
            if partnerPos and aPos == partnerPos then
                lanePartner = ally
            end

            -- Count macro team stats
            if RELIABLE_STUNS[ally] then allyStuns = allyStuns + 1 end
            if HARD_INITIATORS[ally] or isDurableHero(ally, Role) then allyInits = allyInits + 1 end
            if TOWER_PUSHERS[ally] then allyPushers = allyPushers + 1 end
            if isMeleeHero(ally, Role) then allyMelee = allyMelee + 1 else allyRanged = allyRanged + 1 end
            if MAGIC_HEAVY[ally] then allyMagic = allyMagic + 1 end
            if PHYSICAL_HEAVY[ally] then allyPhys = allyPhys + 1 end
            if GREEDY_WEAK_LANERS[ally] and (aPos == 1 or aPos == 2 or aPos == 3) then
                allyGreedy = allyGreedy + 1
            end

            -- 2A. Bidirectional curated synergy database
            if HeroMatchups then
                local synA = HeroMatchups.IsSynergy and HeroMatchups.IsSynergy(cand, ally)
                local synB = HeroMatchups.IsSynergy and HeroMatchups.IsSynergy(ally, cand)
                if synA or synB then
                    breakdown.synergy = breakdown.synergy + ((synA and synB) and 2.8 or 2.0)
                end
                if HeroMatchups.IsCounter and HeroMatchups.IsCounter(ally, cand) then
                    breakdown.synergy = breakdown.synergy - 0.8
                end
            end

            -- 2B. Curated Immortal Wombo-Combo Synergies (matches hero_combos.lua!)
            if (WOMBO_SETUP[cand] and WOMBO_FOLLOWUP[ally]) or (WOMBO_FOLLOWUP[cand] and WOMBO_SETUP[ally]) then
                breakdown.synergy = breakdown.synergy + 2.4
            end
            -- Bex & Bogg Eldritch Grasp dive-initiator synergy
            if (cand == "npc_dota_hero_bex" and BEX_GRASP_CARRIERS[ally])
                or (ally == "npc_dota_hero_bex" and BEX_GRASP_CARRIERS[cand]) then
                breakdown.synergy = breakdown.synergy + 3.4
            end
            -- Faceless Void Chronosphere synergy & anti-melee-grief
            if (cand == "npc_dota_hero_faceless_void" and CHRONO_PARTNERS[ally])
                or (ally == "npc_dota_hero_faceless_void" and CHRONO_PARTNERS[cand]) then
                breakdown.synergy = breakdown.synergy + 3.0
            end
            if (cand == "npc_dota_hero_faceless_void" and isMeleeHero(ally, Role) and (aPos == 2 or aPos == 3))
                or (ally == "npc_dota_hero_faceless_void" and candMelee and (posIndex == 2 or posIndex == 3)) then
                breakdown.synergy = breakdown.synergy - 1.6
            end
            -- Magnus Empower + Melee Carry synergy
            if (cand == "npc_dota_hero_magnataur" and EMPOWER_CARRIES[ally])
                or (ally == "npc_dota_hero_magnataur" and EMPOWER_CARRIES[cand]) then
                breakdown.synergy = breakdown.synergy + 3.2
            end
            -- Legion Commander Duel + Global/Burst follow-up
            if (cand == "npc_dota_hero_legion_commander" and DUEL_FOLLOWUPS[ally])
                or (ally == "npc_dota_hero_legion_commander" and DUEL_FOLLOWUPS[cand]) then
                breakdown.synergy = breakdown.synergy + 3.0
            end
            -- Save Supports + All-in Hyper-Carries
            if (SAVE_SUPPS[cand] and ALLIN_CARRIES[ally])
                or (SAVE_SUPPS[ally] and ALLIN_CARRIES[cand]) then
                breakdown.synergy = breakdown.synergy + 2.6
            end
            -- Minus-Armor Physical Melt Squad
            if MINUS_ARMOR_SQUAD[cand] and MINUS_ARMOR_SQUAD[ally] then
                breakdown.synergy = breakdown.synergy + 1.8
            end
            -- Drow Ranger Precision Aura + Ranged Allies / Frontline Tank
            if cand == "npc_dota_hero_drow_ranger" then
                if isRangedHero(ally, Role) then breakdown.synergy = breakdown.synergy + 1.4 end
                if isDurableHero(ally, Role) and isMeleeHero(ally, Role) then breakdown.synergy = breakdown.synergy + 1.6 end
            elseif ally == "npc_dota_hero_drow_ranger" then
                if candRanged and (posIndex == 2 or posIndex == 4 or posIndex == 5) then
                    breakdown.synergy = breakdown.synergy + 1.4
                elseif isDurableHero(cand, Role) and candMelee and posIndex == 3 then
                    breakdown.synergy = breakdown.synergy + 2.2
                end
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 3. LANE STRENGTH & LANE PARTNER CHEMISTRY
    ----------------------------------------------------------------------------
    -- 3A. Inherent Lane Power (balanced so strong laners help without locking out scaling carries!)
    if STRONG_LANERS[cand] then
        local w = (posIndex == 1) and 0.6 or 1.2
        breakdown.lane = breakdown.lane + w
    elseif GREEDY_WEAK_LANERS[cand] then
        local w = (posIndex == 1) and 0.3 or 1.1
        breakdown.lane = breakdown.lane - w
    end

    -- 3B. Sidelane Duo Chemistry (Safe Lane 1+5, Offlane 3+4)
    if lanePartner then
        local partnerRanged = isRangedHero(lanePartner, Role)
        local partnerMelee  = not partnerRanged

        -- Gold-standard 1 Melee + 1 Ranged sidelane balance!
        if (candMelee and partnerRanged) or (candRanged and partnerMelee) then
            breakdown.lane = breakdown.lane + 2.6
        elseif candMelee and partnerMelee then
            -- Double-melee sidelane is weak unless one is a true melee lane bully
            if MELEE_LANE_BULLY_SUPPS[cand] or MELEE_LANE_BULLY_SUPPS[lanePartner] then
                breakdown.lane = breakdown.lane - 0.5
            else
                breakdown.lane = breakdown.lane - 2.4
            end
        else
            -- Double-ranged sidelane: decent poke if one has stun/slow, risky if zero CC
            if RELIABLE_STUNS[cand] or RELIABLE_STUNS[lanePartner] then
                breakdown.lane = breakdown.lane + 0.5
            else
                breakdown.lane = breakdown.lane - 1.1
            end
        end

        -- Protect greedy carries with strong babysitters; avoid double-greedy lane!
        if GREEDY_WEAK_LANERS[lanePartner] then
            if BABYSIT_SUPPORTS[cand] or STRONG_LANERS[cand] then
                breakdown.lane = breakdown.lane + 2.6
            elseif GREEDY_WEAK_LANERS[cand] then
                breakdown.lane = breakdown.lane - 3.2
            end
        elseif GREEDY_WEAK_LANERS[cand] then
            if BABYSIT_SUPPORTS[lanePartner] or STRONG_LANERS[lanePartner] then
                breakdown.lane = breakdown.lane + 1.5
            else
                breakdown.lane = breakdown.lane - 2.0
            end
        end

        -- Kill-Lane Synergy (Aggressive Core + Setup Stun/Slow Support)
        if (KILL_LANE_CORES[cand] and KILL_LANE_SUPPORTS[lanePartner])
            or (KILL_LANE_SUPPORTS[cand] and KILL_LANE_CORES[lanePartner]) then
            breakdown.lane = breakdown.lane + 2.2
        end

        -- Ensure sidelane duo has at least 1 stun/root!
        if (not RELIABLE_STUNS[lanePartner]) and RELIABLE_STUNS[cand] then
            breakdown.lane = breakdown.lane + 1.2
        end
    end

    -- 3C. Sustain vs Enemy Poke Sidelane
    if enemyPokeCount > 0 and SUSTAIN_HEROES[cand] then
        breakdown.lane = breakdown.lane + 1.8
    end

    -- 3D. Mid 1v1 Matchup Protection (Pos 2)
    if posIndex == 2 then
        for i = 1, #enemyLaneOpponents do
            local eMid = enemyLaneOpponents[i].name
            if MID_DOMINATORS[eMid] then
                if SAFE_WAVECLEAR_MIDS[cand] or STRONG_LANERS[cand] then
                    breakdown.lane = breakdown.lane + 2.0
                elseif GREEDY_WEAK_LANERS[cand] then
                    breakdown.lane = breakdown.lane - 2.6
                end
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 4. MACRO TEAM COMPOSITION COMPLETENESS (Guided, not stat-stick dominated!)
    ----------------------------------------------------------------------------
    local pickedCount = #allyEntries
    local lateDraftMult = (pickedCount >= 3) and 1.25 or 1.0

    -- 4A. Reliable Stun / Hard Lockdown Quota (Immortal target: >= 3 stuns)
    if RELIABLE_STUNS[cand] then
        if allyStuns == 0 then
            breakdown.comp = breakdown.comp + 1.8 * lateDraftMult
        elseif allyStuns == 1 then
            breakdown.comp = breakdown.comp + 1.3 * lateDraftMult
        elseif allyStuns == 2 then
            breakdown.comp = breakdown.comp + 0.7
        end
    elseif pickedCount >= 3 and allyStuns < 2 then
        breakdown.comp = breakdown.comp - 1.8
    end

    -- 4B. Frontline / Teamfight Initiation Quota (crucial on Pos 3 & Pos 4)
    if (HARD_INITIATORS[cand] or isDurableHero(cand, Role)) and allyInits == 0 then
        local initBonus = (posIndex == 3 or posIndex == 4) and 2.0 or 1.0
        breakdown.comp = breakdown.comp + initBonus * lateDraftMult
    elseif pickedCount >= 3 and allyInits == 0 and posIndex == 3 then
        breakdown.comp = breakdown.comp - 2.0
    end

    -- 4C. Tower / Objective Pushing Quota
    if TOWER_PUSHERS[cand] and allyPushers == 0 then
        breakdown.comp = breakdown.comp + 1.2 * lateDraftMult
    end

    -- 4D. Damage Type Balance (avoid 4+ pure-magic or 0-magic teams)
    if MAGIC_HEAVY[cand] then
        if allyMagic >= 3 then
            breakdown.comp = breakdown.comp - 2.0
        elseif allyMagic == 0 and pickedCount >= 2 then
            breakdown.comp = breakdown.comp + 1.2
        end
    end
    if PHYSICAL_HEAVY[cand] then
        if allyPhys >= 3 then
            breakdown.comp = breakdown.comp - 1.5
        elseif allyPhys == 0 and pickedCount >= 2 and posIndex <= 2 then
            breakdown.comp = breakdown.comp + 1.4
        end
    end

    -- 4E. Melee / Ranged Team Balance (prevent 4-5 melee or 5 squishy ranged)
    if candMelee and allyMelee >= 3 then
        breakdown.comp = breakdown.comp - 2.4
    elseif candRanged and allyRanged >= 3 and not isDurableHero(cand, Role) then
        breakdown.comp = breakdown.comp - 2.0
    end

    -- 4F. Anti-Overgreed Core Cap (never draft 3 AFK-farming cores!)
    if GREEDY_WEAK_LANERS[cand] and posIndex <= 3 and allyGreedy >= 2 then
        breakdown.comp = breakdown.comp - 3.2
    end

    ----------------------------------------------------------------------------
    -- 5. ADDITIVE ROLE FIT & WEAK HERO PENALTY (Equal footing across all 129 heroes!)
    ----------------------------------------------------------------------------
    local posWeights = HeroPositionMap[cand]
    local posWeight = (posWeights and posWeights[posIndex]) or 50
    -- Steep penalty for genuinely off-role heroes (<15 weight); smooth capped fit otherwise
    -- so all legitimate Pos 1-5 heroes compete on enemy counters & lane synergy!
    if posWeight < 10 then
        breakdown.roleFit = -12.0
    elseif posWeight < 25 then
        breakdown.roleFit = -5.5
    else
        breakdown.roleFit = math.max(-1.5, math.min(2.0, (posWeight - 50) / 20.0))
    end

    if isWeak then
        breakdown.weak = -3.0 * (1.0 - math.min(0.95, math.max(0.0, weakPenalty)))
        if breakdown.weak > -1.0 then
            breakdown.weak = -1.0
        end
    end

    -- All 129 heroes now have dedicated per-hero playstyle profiles — zero artificial 21-hero bias!
    breakdown.mastery = 0

    local total = breakdown.counter
        + breakdown.synergy
        + breakdown.lane
        + breakdown.comp
        + breakdown.roleFit
        + breakdown.weak

    return total, breakdown
end

--------------------------------------------------------------------------------
-- Public API: Smart Top-Pick Selection (Counter-Driven + Full-Roster Variety)
-- If #1 clearly dominates #2 by >= 4.5 points (huge hard counter / critical need),
-- lock #1 immediately; otherwise sample with score-weighted probability over up to
-- 8 strong candidates within 3.5 points of #1 so the entire 129-hero roster plays!
--------------------------------------------------------------------------------
function DE.SelectBestWithFuzz(scored, rngFn)
    if not scored or #scored == 0 then return nil end
    if #scored == 1 then return scored[1].name end

    -- Clear dominant hard counter (e.g. AA into Huskar+Necro, ES into PL+Naga) -> lock it!
    if (scored[1].score - scored[2].score) >= 4.5 then
        return scored[1].name
    end

    local topScore = scored[1].score
    local pool = {}
    local weights = {}
    local totalW = 0
    local maxPool = math.min(8, #scored)

    for i = 1, maxPool do
        local gap = topScore - scored[i].score
        if i <= 3 or gap <= 3.5 then
            -- Smooth exponential weight: top hero stays most likely, close counters & flex picks rotate naturally
            local w = math.max(5, math.floor(100 * math.exp(-gap * 0.45) + 0.5))
            pool[#pool + 1] = scored[i].name
            weights[#weights + 1] = w
            totalW = totalW + w
        end
    end

    local roll = rngFn and rngFn(1, totalW) or (RandomInt and RandomInt(1, totalW) or 1)
    local acc = 0
    for i = 1, #pool do
        acc = acc + weights[i]
        if roll <= acc then
            return pool[i]
        end
    end
    return pool[1]
end

return DE
