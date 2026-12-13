--------------------------------------------------------------------------------
-- ImmortalAI: Core Constants & Configuration
-- Native Dota 2 Lua Bot Scripting API (Patch 7.41+)
--------------------------------------------------------------------------------

-- Cross-platform (macOS/Linux/Windows) VScript require() compatibility
if GetScriptDirectory == nil then
    GetScriptDirectory = function() return "bots" end
end
if package and package.path then
    local sp = GetScriptDirectory()
    if sp and not string.find(package.path, sp, 1, true) then
        package.path = package.path .. ";" .. sp .. "/?.lua;" .. sp .. "/?/init.lua"
    end
end

local C = {}

-- Bot identity
C.VERSION = "1.1.0-Immortal (Patch 7.42a)"
C.BOT_TAG = "[Immortal]"

-- Roles (1 = Hard Carry, 2 = Mid, 3 = Offlane, 4 = Soft Support, 5 = Hard Support)
C.ROLE_CARRY   = 1
C.ROLE_MID     = 2
C.ROLE_OFFLANE = 3
C.ROLE_ROAM    = 4
C.ROLE_SUPPORT = 5

-- Game phase timings (seconds on DotaTime clock)
C.PHASE_PREGAME    = 0
C.PHASE_LANING     = 600    -- 0:00 - 10:00
C.PHASE_EARLY_MID  = 1200   -- 10:00 - 20:00
C.PHASE_MID_GAME   = 1800   -- 20:00 - 30:00
C.PHASE_LATE_GAME  = 2400   -- 30:00 - 40:00+

-- Patch 7.41 Objective Timings
C.BOUNTY_RUNE_INTERVAL   = 180   -- 0:00, 3:00, 6:00...
C.WATER_RUNE_TIMES       = { 120, 240 } -- 2:00, 4:00
C.POWER_RUNE_START       = 360   -- 6:00, then every 120s
C.POWER_RUNE_INTERVAL    = 120
C.LOTUS_POOL_INTERVAL    = 180   -- 3:00, 6:00, 9:00...
C.WISDOM_SHRINE_INTERVAL = 420   -- 7:00, 14:00, 21:00...
C.TORMENTOR_SPAWN_TIME   = 900   -- 15:00 in Patch 7.38-7.41
C.TORMENTOR_RESPAWN_TIME = 600   -- 10 min respawn
C.ROSHAN_MIN_RESPAWN     = 480   -- 8 min
C.ROSHAN_MAX_RESPAWN     = 660   -- 11 min
C.DAY_NIGHT_CYCLE        = 300   -- 5 min day, 5 min night

-- Laning & Last-hit Precision Tuning
C.CREEP_AGGRO_RANGE      = 500
C.CREEP_AGGRO_COOLDOWN   = 3.0
C.TOWER_ATTACK_RANGE     = 850
C.TOWER_TRUE_SIGHT_RANGE = 900
C.FOUNTAIN_DANGER_RANGE  = 1350
C.XP_RANGE               = 1500
C.LAST_HIT_SAFETY_MARGIN = 0.04  -- seconds buffer for swing timing
C.DENY_THRESHOLD_PCT     = 0.50
C.TOWER_DENY_PCT         = 0.10

-- Teamfight & Threat Tuning
C.DANGER_SCAN_RADIUS     = 1600
C.FIGHT_COMMIT_RATIO     = 1.15  -- Need 15% power edge to commit aggressively
C.RETREAT_POWER_RATIO    = 0.72  -- Retreat if local power ratio drops below 72%
C.MISSING_ENEMY_WINDOW   = 12.0  -- Consider unseen enemy a gank threat for 12s
C.CHAIN_STUN_BUFFER      = 0.35  -- Overlap next disable with 0.35s remaining

-- Item Slot Ranges (Dota 2 API)
C.SLOT_MAIN_FIRST     = 0
C.SLOT_MAIN_LAST      = 5
C.SLOT_BACKPACK_FIRST = 6
C.SLOT_BACKPACK_LAST  = 8
C.SLOT_STASH_FIRST    = 9
C.SLOT_STASH_LAST     = 14
C.SLOT_TP             = 15
C.SLOT_NEUTRAL        = 16

-- Performance Throttling (seconds)
C.TEAM_BRAIN_INTERVAL = 0.20
C.WARD_SCAN_INTERVAL  = 1.00
C.SHOP_THINK_INTERVAL = 0.35

-- Safe Enum Fallbacks (for standalone LuaJIT testing or partial engine states)
C.DESIRE_NONE     = BOT_MODE_DESIRE_NONE     or 0.0
C.DESIRE_VERYLOW  = BOT_MODE_DESIRE_VERYLOW  or 0.1
C.DESIRE_LOW      = BOT_MODE_DESIRE_LOW      or 0.25
C.DESIRE_MODERATE = BOT_MODE_DESIRE_MODERATE or 0.5
C.DESIRE_HIGH     = BOT_MODE_DESIRE_HIGH     or 0.75
C.DESIRE_VERYHIGH = BOT_MODE_DESIRE_VERYHIGH or 0.9
C.DESIRE_ABSOLUTE = BOT_MODE_DESIRE_ABSOLUTE or 1.0

C.ACTION_DESIRE_NONE     = BOT_ACTION_DESIRE_NONE     or 0.0
C.ACTION_DESIRE_VERYLOW  = BOT_ACTION_DESIRE_VERYLOW  or 0.1
C.ACTION_DESIRE_LOW      = BOT_ACTION_DESIRE_LOW      or 0.25
C.ACTION_DESIRE_MODERATE = BOT_ACTION_DESIRE_MODERATE or 0.5
C.ACTION_DESIRE_HIGH     = BOT_ACTION_DESIRE_HIGH     or 0.75
C.ACTION_DESIRE_VERYHIGH = BOT_ACTION_DESIRE_VERYHIGH or 0.9
C.ACTION_DESIRE_ABSOLUTE = BOT_ACTION_DESIRE_ABSOLUTE or 1.0

-- Ability Behavior & Target Bitmasks (works with DOTA_ABILITY_BEHAVIOR_* or ABILITY_BEHAVIOR_*)
C.BEHAVIOR_HIDDEN        = DOTA_ABILITY_BEHAVIOR_HIDDEN        or ABILITY_BEHAVIOR_HIDDEN        or 1
C.BEHAVIOR_PASSIVE       = DOTA_ABILITY_BEHAVIOR_PASSIVE       or ABILITY_BEHAVIOR_PASSIVE       or 2
C.BEHAVIOR_NO_TARGET     = DOTA_ABILITY_BEHAVIOR_NO_TARGET     or ABILITY_BEHAVIOR_NO_TARGET     or 4
C.BEHAVIOR_UNIT_TARGET   = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET   or ABILITY_BEHAVIOR_UNIT_TARGET   or 8
C.BEHAVIOR_POINT         = DOTA_ABILITY_BEHAVIOR_POINT         or ABILITY_BEHAVIOR_POINT         or 16
C.BEHAVIOR_AOE           = DOTA_ABILITY_BEHAVIOR_AOE           or ABILITY_BEHAVIOR_AOE           or 32
C.BEHAVIOR_NOT_LEARNABLE = DOTA_ABILITY_BEHAVIOR_NOT_LEARNABLE or ABILITY_BEHAVIOR_NOT_LEARNABLE or 64
C.BEHAVIOR_CHANNELLED    = DOTA_ABILITY_BEHAVIOR_CHANNELLED    or ABILITY_BEHAVIOR_CHANNELLED    or 128
C.BEHAVIOR_TOGGLE        = DOTA_ABILITY_BEHAVIOR_TOGGLE        or ABILITY_BEHAVIOR_TOGGLE        or 512
C.BEHAVIOR_AUTOCAST      = DOTA_ABILITY_BEHAVIOR_AUTOCAST      or ABILITY_BEHAVIOR_AUTOCAST      or 4096

C.TARGET_TEAM_FRIENDLY   = DOTA_UNIT_TARGET_TEAM_FRIENDLY      or ABILITY_TARGET_TEAM_FRIENDLY   or 1
C.TARGET_TEAM_ENEMY      = DOTA_UNIT_TARGET_TEAM_ENEMY         or ABILITY_TARGET_TEAM_ENEMY      or 2
C.TARGET_HERO            = DOTA_UNIT_TARGET_HERO               or ABILITY_TARGET_TYPE_HERO       or 1
C.TARGET_CREEP           = DOTA_UNIT_TARGET_CREEP              or ABILITY_TARGET_TYPE_CREEP      or 2
C.TARGET_TREE            = DOTA_UNIT_TARGET_TREE               or ABILITY_TARGET_TYPE_TREE       or 64
C.FLAG_MAGIC_IMMUNE      = DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES or ABILITY_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES or 16

-- Modifiers that indicate strong defensive states we should not waste burst on
C.INVULNERABLE_MODIFIERS = {
    "modifier_dazzle_shallow_grave",
    "modifier_oracle_false_promise_timer",
    "modifier_abaddon_borrowed_time",
    "modifier_skeleton_king_reincarnation_scepter_active",
    "modifier_troll_warlord_battle_trance",
    "modifier_ursa_enrage",
    "modifier_winter_wyvern_cold_embrace",
    "modifier_eul_cyclone",
    "modifier_wind_waker",
    "modifier_obsidian_destroyer_astral_imprisonment_prison",
    "modifier_shadow_demon_disruption",
    "modifier_puck_phase_shift",
    "modifier_juggernaut_omnislash",
    "modifier_dark_willow_shadow_realm_buff",
    "modifier_item_aeon_disk_buff",
    "modifier_nyx_assassin_spiked_carapace",
    "modifier_item_blade_mail_reflect",
    "modifier_bex_engorge",
    "modifier_bex_engorged",
}

-- Modifiers that can be dispelled cleanly (basic or strong dispel)
C.DISPELLABLE_DEBUFFS = {
    "modifier_orchid_malevolence_debuff",
    "modifier_bloodthorn_debuff",
    "modifier_rod_of_atos_debuff",
    "modifier_gungnir_debuff",
    "modifier_item_diffusal_blade_slow",
    "modifier_item_dustofappearance",
    "modifier_bounty_hunter_track",
    "modifier_slardar_amplify_damage",
    "modifier_silencer_global_silence",
    "modifier_silencer_last_word",
    "modifier_drow_ranger_wave_of_silence",
    "modifier_skywrath_mage_ancient_seal",
    "modifier_treant_overgrowth",
    "modifier_crystal_maiden_frostbite",
    "modifier_ember_spirit_searing_chains",
    "modifier_venomancer_venomous_gale",
    "modifier_viper_poison_attack_slow",
    "modifier_item_spirit_vessel_damage",
    "modifier_item_urn_damage",
    "modifier_ogre_magi_ignite",
    "modifier_jakiro_dual_breath_burn",
    "modifier_queenofpain_shadow_strike",
    "modifier_dark_seer_ion_shell",
    "modifier_warlock_fatal_bonds",
    "modifier_underlord_pit_of_malice_ensare",
    "modifier_bex_cosmic_horrors_root",
    "modifier_bex_madness",
    "modifier_bex_mouth_of_madness",
}

-- High-priority channeling abilities to interrupt immediately
C.PRIORITY_CHANNELS = {
    "enigma_black_hole",
    "bane_fiends_grip",
    "crystal_maiden_freezing_field",
    "witch_doctor_death_ward",
    "shadow_shaman_shackles",
    "pudge_dismember",
    "sandking_epicenter",
    "pugna_life_drain",
    "warlock_upheaval",
    "lion_mana_drain",
    "tinker_rearm",
    "keeper_of_the_light_illuminate",
    "bex_shriek",
    "item_tpscroll",
    "item_travel_boots",
    "item_travel_boots_2",
    "item_meteor_hammer",
}

return C
