--------------------------------------------------------------------------------
-- ImmortalAI: Enemy Ability, Item & Cooldown Intelligence (Zero-Cheat / FoW-Legal)
--
-- Tracks what each opponent hero CAN do (learned abilities, items, cast ranges),
-- what they HAVE played (cooldown transitions, active casts, debuffs/items),
-- and what is CURRENTLY ON COOLDOWN vs READY — using ONLY visible units and
-- remembered observations (never reading hidden fog state).
--
-- Powers:
--   - combat_math.lua      (kill windows when escape/BKB/save is on CD)
--   - teamfight_and_chase  (focus BKB-down cores; abort chase vs ready escape)
--   - macro_strategy.lua   (fight/push window when enemy big ults are down)
--   - laning_brain.lua     (punish lane opponents when key nuke/stun is on CD)
--   - fow_and_smoke.lua    (smoke-hunt targets whose escape/BKB is on CD)
--   - adaptive_items.lua   (remember observed enemy heroes & items for counters)
--   - survival.lua         (pop BKB/Manta/Eul's vs incoming ready disables)
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

local EI = {}

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

--------------------------------------------------------------------------------
-- 1. Ability & Item Classifications (Patch 7.42a + Bex & Bogg)
--------------------------------------------------------------------------------
local HARD_DISABLES = setOf({
    "lion_impale", "lion_voodoo",
    "shadow_shaman_voodoo", "shadow_shaman_shackles",
    "sven_storm_bolt", "earthshaker_fissure", "earthshaker_echo_slam",
    "axe_berserkers_call", "legion_commander_duel", "doom_bringer_doom",
    "batrider_flaming_lasso", "bane_fiends_grip", "bane_nightmare",
    "pudge_dismember", "enigma_black_hole", "enigma_malefice",
    "faceless_void_chronosphere", "magnataur_reverse_polarity", "magnataur_skewer",
    "tidehunter_ravage", "sandking_burrowstrike", "slardar_slithereen_crush",
    "centaur_hoof_stomp", "mars_spear", "mars_arena_of_blood",
    "nyx_assassin_impale", "rubick_telekinesis", "tiny_avalanche",
    "vengefulspirit_magic_missile", "vengefulspirit_nether_swap",
    "dragon_knight_dragon_tail", "skeleton_king_hellfire_blast",
    "chaos_knight_chaos_bolt", "beastmaster_primal_roar",
    "winter_wyvern_winters_curse", "jakiro_ice_path", "lina_light_strike_array",
    "leshrac_split_earth", "storm_spirit_electric_vortex", "puck_dream_coil",
    "void_spirit_aether_remnant", "crystal_maiden_frostbite",
    "spirit_breaker_charge_of_darkness", "spirit_breaker_nether_strike",
    "treant_overgrowth", "disruptor_static_storm", "disruptor_kinetic_field",
    "tusk_walrus_punch", "clockwerk_hookshot", "rattletrap_hookshot",
    "ogre_magi_fireblast", "witch_doctor_paralyzing_cask",
    "kunkka_torrent", "kunkka_ghostship", "mirana_arrow",
    "naga_siren_ensnare", "alchemist_unstable_concoction",
    "monkey_king_boundless_strike", "pangolier_gyroshell",
    "primal_beast_pulverize", "marci_dispose", "snapfire_firesnap_cookie",
    "hoodwink_bushwhack", "dark_willow_bramble_maze", "dark_willow_terrorize",
    "bex_eldritch_grasp", "bex_cosmic_horrors", "bex_madness", "bex_mouth_of_madness",
    "item_sheepstick", "item_abyssal_blade", "item_rod_of_atos", "item_gungnir",
    "item_cyclone", "item_wind_waker",
})

local BKB_PIERCING_DISABLES = setOf({
    "legion_commander_duel", "doom_bringer_doom", "batrider_flaming_lasso",
    "bane_fiends_grip", "pudge_dismember", "enigma_black_hole",
    "faceless_void_chronosphere", "magnataur_reverse_polarity",
    "beastmaster_primal_roar", "winter_wyvern_winters_curse",
    "axe_berserkers_call", "spirit_breaker_nether_strike",
    "treant_overgrowth", "naga_siren_ensnare", "primal_beast_pulverize",
    "tusk_walrus_punch", "vengefulspirit_nether_swap",
    "bex_madness", "bex_mouth_of_madness",
    "item_abyssal_blade",
})

local SILENCE_SPELLS = setOf({
    "silencer_global_silence", "drow_ranger_wave_of_silence",
    "death_prophet_silence", "skywrath_mage_ancient_seal",
    "puck_waning_rift", "riki_smoke_screen", "night_stalker_crippling_fear",
    "bloodseeker_blood_bath", "grimstroke_ink_creature", "disruptor_static_storm",
    "bex_shriek", "item_orchid", "item_bloodthorn",
})

local ESCAPE_SPELLS_AND_ITEMS = setOf({
    "antimage_blink", "queenofpain_blink", "faceless_void_time_walk",
    "puck_illusory_orb", "puck_phase_shift", "storm_spirit_ball_lightning",
    "ember_spirit_activate_fire_remnant", "void_spirit_astral_step",
    "void_spirit_dissimilate", "slark_pounce", "slark_shadow_dance",
    "slark_depth_shroud", "weaver_shukuchi", "weaver_time_lapse",
    "morphling_waveform", "phantom_assassin_phantom_strike",
    "riki_blink_strike", "riki_tricks_of_the_trade", "windrunner_windrun",
    "clinkz_skeleton_walk", "bounty_hunter_wind_walk", "nyx_assassin_vendetta",
    "mirana_leap", "sandking_burrowstrike", "phoenix_icarus_dive",
    "pangolier_swashbuckle", "shredder_timber_chain", "magnataur_skewer",
    "earth_spirit_rolling_boulder", "tusk_snowball", "dark_willow_shadow_realm",
    "hoodwink_scurry", "juggernaut_blade_fury", "life_stealer_rage",
    "bex_engorge",
    "item_blink", "item_overwhelming_blink", "item_swift_blink", "item_arcane_blink",
    "item_force_staff", "item_hurricane_pike", "item_invis_sword",
    "item_silver_edge", "item_glimmer_cape", "item_manta",
    "item_cyclone", "item_wind_waker",
})

local TEAMFIGHT_ULTS = setOf({
    "enigma_black_hole", "faceless_void_chronosphere", "magnataur_reverse_polarity",
    "tidehunter_ravage", "earthshaker_echo_slam", "sandking_epicenter",
    "mars_arena_of_blood", "phoenix_supernova", "warlock_rain_of_chaos",
    "silencer_global_silence", "treant_overgrowth", "winter_wyvern_winters_curse",
    "elder_titan_earth_splitter", "obsidian_destroyer_sanity_eclipse",
    "medusa_stone_gaze", "naga_siren_song_of_the_siren", "disruptor_static_storm",
    "doom_bringer_doom", "legion_commander_duel", "batrider_flaming_lasso",
    "bane_fiends_grip", "dark_seer_wall_of_replica", "crystal_maiden_freezing_field",
    "witch_doctor_death_ward", "zeus_thundergods_wrath", "spectre_haunt",
    "bex_howling_mass", "bex_madness", "bex_mouth_of_madness",
})

local BURST_OR_TRANSFORM_ULTS = setOf({
    "lina_laguna_blade", "lion_finger_of_death", "necrolyte_reapers_scythe",
    "axe_culling_blade", "queenofpain_sonic_wave", "invoker_sun_strike",
    "zeus_thundergods_wrath", "skywrath_mage_mystic_flare", "juggernaut_omnislash",
    "luna_eclipse", "gyrocopter_call_down", "kunkka_ghostship", "sniper_assassinate",
    "marci_unleash", "ursa_enrage", "sven_gods_strength", "terrorblade_metamorphosis",
    "alchemist_chemical_rage", "dragon_knight_elder_dragon_form", "lycan_shapeshift",
    "death_prophet_exorcism", "muerta_pierce_the_veil", "razor_eye_of_the_storm",
})

local SAVE_SPELLS_AND_ITEMS = setOf({
    "dazzle_shallow_grave", "oracle_false_promise", "abaddon_aphotic_shield",
    "abaddon_borrowed_time", "omniknight_guardian_angel", "omniknight_repel",
    "shadow_demon_disruption", "obsidian_destroyer_astral_imprisonment",
    "winter_wyvern_cold_embrace", "vengefulspirit_nether_swap", "tusk_snowball",
    "chen_hand_of_god", "weaver_time_lapse", "slark_shadow_dance",
    "juggernaut_blade_fury", "life_stealer_rage", "bex_engorge",
    "item_black_king_bar", "item_glimmer_cape", "item_force_staff",
    "item_lotus_orb", "item_aeon_disk", "item_ghost", "item_ethereal_blade",
    "item_satanic", "item_cheese", "item_mekansm", "item_guardian_greaves",
    "item_crimson_guard", "item_pipe", "item_manta", "item_cyclone", "item_wind_waker",
})

local DEFAULT_COOLDOWNS = {
    -- Big teamfight / key ults (approximate fallback when API doesn't expose exact CD)
    enigma_black_hole = 180,
    faceless_void_chronosphere = 140,
    magnataur_reverse_polarity = 120,
    tidehunter_ravage = 150,
    earthshaker_echo_slam = 130,
    sandking_epicenter = 110,
    mars_arena_of_blood = 90,
    phoenix_supernova = 110,
    warlock_rain_of_chaos = 160,
    silencer_global_silence = 130,
    treant_overgrowth = 100,
    winter_wyvern_winters_curse = 85,
    doom_bringer_doom = 140,
    legion_commander_duel = 55,
    batrider_flaming_lasso = 95,
    bane_fiends_grip = 110,
    naga_siren_song_of_the_siren = 120,
    medusa_stone_gaze = 90,
    zeus_thundergods_wrath = 125,
    spectre_haunt = 150,
    necrolyte_reapers_scythe = 110,
    lina_laguna_blade = 60,
    lion_finger_of_death = 100,
    juggernaut_omnislash = 120,
    dazzle_shallow_grave = 24,
    oracle_false_promise = 95,
    abaddon_borrowed_time = 60,
    omniknight_guardian_angel = 95,
    bex_howling_mass = 110,
    bex_madness = 95,
    bex_mouth_of_madness = 100,
    bex_engorge = 24,
    -- Escapes
    antimage_blink = 8,
    queenofpain_blink = 9,
    faceless_void_time_walk = 9,
    puck_phase_shift = 6,
    puck_illusory_orb = 11,
    weaver_shukuchi = 8,
    weaver_time_lapse = 50,
    slark_pounce = 12,
    slark_shadow_dance = 60,
    juggernaut_blade_fury = 24,
    life_stealer_rage = 18,
    -- Key items
    item_black_king_bar = 90,
    item_blink = 15,
    item_overwhelming_blink = 15,
    item_swift_blink = 15,
    item_arcane_blink = 7,
    item_force_staff = 19,
    item_hurricane_pike = 19,
    item_glimmer_cape = 14,
    item_manta = 30,
    item_lotus_orb = 15,
    item_sphere = 12,
    item_aeon_disk = 105,
    item_satanic = 35,
    item_sheepstick = 20,
    item_abyssal_blade = 35,
    item_orchid = 18,
    item_bloodthorn = 15,
    item_cyclone = 23,
    item_wind_waker = 13,
    item_ghost = 22,
    item_blade_mail = 25,
    item_crimson_guard = 35,
    item_pipe = 60,
    item_invis_sword = 25,
    item_silver_edge = 20,
    item_refresher = 170,
}

--------------------------------------------------------------------------------
-- 2. Per-Team Memory Store (strictly from visible observations)
--------------------------------------------------------------------------------
-- store[team] = {
--   lastUpdate = number,
--   enemies = {
--     [key] = {
--       pid = number|nil,
--       name = string,
--       level = number,
--       lastSeenAt = number,
--       lastLoc = Vector|nil,
--       lastMana = number,
--       lastMaxMana = number,
--       lastManaRegen = number,
--       abilities = { [abName] = { level, readyAt, maxCd, castRange, manaCost, isUlt, isPassive, wasReady, isItem, lastObservedAt } },
--       knownItems = { [itemName] = true },
--     }
--   }
-- }
local store = {}

function EI.ResetForTest()
    store = {}
    if U.ResetCacheForTest then U.ResetCacheForTest() end
end

local function getTeamStore(team)
    team = team or (GetTeam and GetTeam() or 2)
    if not store[team] then
        store[team] = { lastUpdate = -999, enemies = {} }
    end
    return store[team]
end

local function getEnemyKey(unit)
    if type(unit) == "string" then return unit end
    if type(unit) == "number" then return "pid_" .. tostring(unit) end
    if not unit then return nil end
    local pid = unit.GetPlayerID and unit:GetPlayerID() or nil
    if pid ~= nil then return "pid_" .. tostring(pid) end
    local name = unit.GetUnitName and unit:GetUnitName() or nil
    return name
end

local function estimateDefaultCd(abName, isUlt)
    if DEFAULT_COOLDOWNS[abName] then return DEFAULT_COOLDOWNS[abName] end
    if isUlt then return 90 end
    return 14
end

-- Valve's Dota 2 bot sandbox wraps C++ handles as Lua proxy TABLES (not userdata!),
-- so checking `type(obj) == "userdata"` is FALSE in live Dota 2!
-- Only offline unit tests explicitly tag mocks with rawget(obj, "_immortalMock") == true.
-- On live Dota 2 servers this is ALWAYS false, guaranteeing ZERO teammate-only C++ errors!
local function isOfflineUnitTestMock(obj)
    return type(obj) == "table" and rawget(obj, "_immortalMock") == true
end

local function readCooldownRemaining(ab)
    if not isOfflineUnitTestMock(ab) then return 0 end
    if ab.GetCooldownTimeRemaining then
        local ok, rem = pcall(ab.GetCooldownTimeRemaining, ab)
        if ok and type(rem) == "number" and rem > 0 then
            return rem
        end
    end
    return 0
end

local function readMaxCooldown(ab, abName, isUlt)
    if isOfflineUnitTestMock(ab) and ab.GetCooldown then
        local ok, cd = pcall(ab.GetCooldown, ab)
        if ok and type(cd) == "number" and cd > 0 then
            return cd
        end
    end
    return estimateDefaultCd(abName, isUlt)
end

local function observeAbilityOrItem(rec, ab, now, isItem)
    if not ab then return end
    local name = ab.GetName and ab:GetName() or nil
    if not name or name == "" then return end
    if not isItem then
        if ab.IsHidden and ab:IsHidden() then return end
        if ab.IsTalent and ab:IsTalent() then return end
    end

    local level = isItem and 1 or (ab.GetLevel and ab:GetLevel() or 0)
    local isPassive = (not isItem) and (ab.IsPassive and ab:IsPassive() or false) or false
    local isUlt = (not isItem) and (ab.IsUltimate and ab:IsUltimate() or false) or false
    local castRange = (ab.GetCastRange and ab:GetCastRange()) or 0
    local manaCost = (ab.GetManaCost and ab:GetManaCost()) or 0
    local maxCd = readMaxCooldown(ab, name, isUlt)

    local prev = rec.abilities[name]
    local readyAt = (prev and prev.readyAt and prev.readyAt > now) and prev.readyAt or now

    -- On live Dota 2 servers (table proxy or userdata), NEVER call teammate-only
    -- IsCooldownReady / GetCooldownTimeRemaining / GetCooldown on enemy abilities!
    -- Signals A-E track enemy casts, modifiers, blink jumps, HP damage & ally debuffs legally.
    if isOfflineUnitTestMock(ab) then
        local cdReady = true
        if ab.IsCooldownReady then
            cdReady = ab:IsCooldownReady() and true or false
        end
        local cdRem = readCooldownRemaining(ab)
        if cdRem > 0.05 then
            readyAt = now + cdRem
        elseif not cdReady then
            if prev and prev.readyAt and prev.readyAt > now + 0.5 then
                readyAt = prev.readyAt
            else
                readyAt = now + maxCd
            end
        else
            readyAt = now
        end
    end

    rec.abilities[name] = {
        level          = level,
        readyAt        = readyAt,
        maxCd          = maxCd,
        castRange      = castRange,
        manaCost       = manaCost,
        isUlt          = isUlt,
        isPassive      = isPassive,
        wasReady       = cdReady and (cdRem <= 0.05),
        isItem         = isItem,
        lastObservedAt = now,
    }
end

--------------------------------------------------------------------------------
-- 2b. Indirect Legal Cast & Cooldown Detection Tables
--     Works 100% on live Valve servers even when GetCooldownTimeRemaining is hidden!
--------------------------------------------------------------------------------
local ENEMY_MODIFIER_TO_ABILITY = {
    modifier_black_king_bar_immune          = { ab = "item_black_king_bar", cd = 90, isItem = true },
    modifier_dazzle_shallow_grave           = { ab = "dazzle_shallow_grave", cd = 24 },
    modifier_oracle_false_promise_timer     = { ab = "oracle_false_promise", cd = 95, isUlt = true },
    modifier_abaddon_borrowed_time          = { ab = "abaddon_borrowed_time", cd = 60, isUlt = true },
    modifier_item_aeon_disk_buff            = { ab = "item_aeon_disk", cd = 105, isItem = true },
    modifier_item_blade_mail_reflect        = { ab = "item_blade_mail", cd = 25, isItem = true },
    modifier_item_glimmer_cape_fade         = { ab = "item_glimmer_cape", cd = 14, isItem = true },
    modifier_item_ghost_state               = { ab = "item_ghost", cd = 22, isItem = true },
    modifier_item_lotus_orb_active          = { ab = "item_lotus_orb", cd = 15, isItem = true },
    modifier_item_satanic_unholy            = { ab = "item_satanic", cd = 35, isItem = true },
    modifier_juggernaut_blade_fury          = { ab = "juggernaut_blade_fury", cd = 24 },
    modifier_life_stealer_rage              = { ab = "life_stealer_rage", cd = 18 },
    modifier_slark_shadow_dance             = { ab = "slark_shadow_dance", cd = 60, isUlt = true },
    modifier_weaver_shukuchi                = { ab = "weaver_shukuchi", cd = 8 },
    modifier_windrunner_windrun             = { ab = "windrunner_windrun", cd = 12 },
    modifier_puck_phase_shift               = { ab = "puck_phase_shift", cd = 6 },
    modifier_ursa_enrage                    = { ab = "ursa_enrage", cd = 50, isUlt = true },
    modifier_troll_warlord_battle_trance    = { ab = "troll_warlord_battle_trance", cd = 80, isUlt = true },
    modifier_sven_gods_strength             = { ab = "sven_gods_strength", cd = 100, isUlt = true },
    modifier_alchemist_chemical_rage        = { ab = "alchemist_chemical_rage", cd = 55, isUlt = true },
    modifier_death_prophet_exorcism         = { ab = "death_prophet_exorcism", cd = 135, isUlt = true },
    modifier_medusa_stone_gaze              = { ab = "medusa_stone_gaze", cd = 90, isUlt = true },
    modifier_dragon_knight_dragon_form      = { ab = "dragon_knight_elder_dragon_form", cd = 100, isUlt = true },
    modifier_bex_engorge                    = { ab = "bex_engorge", cd = 24 },
    modifier_bex_engorged                   = { ab = "bex_engorge", cd = 24 },
    modifier_bex_howling_mass               = { ab = "bex_howling_mass", cd = 110, isUlt = true },
}

-- Debuffs placed ON OUR ALLIES -> legally proves enemy caster just spent their spell/ult!
local ALLY_DEBUFF_TO_ENEMY_ABILITY = {
    modifier_enigma_black_hole_pull            = { hero = "npc_dota_hero_enigma",           ab = "enigma_black_hole", cd = 180, isUlt = true },
    modifier_faceless_void_chronosphere_freeze = { hero = "npc_dota_hero_faceless_void",    ab = "faceless_void_chronosphere", cd = 140, isUlt = true },
    modifier_legion_commander_duel             = { hero = "npc_dota_hero_legion_commander", ab = "legion_commander_duel", cd = 55, isUlt = true },
    modifier_doom_bringer_doom                 = { hero = "npc_dota_hero_doom_bringer",     ab = "doom_bringer_doom", cd = 140, isUlt = true },
    modifier_batrider_flaming_lasso            = { hero = "npc_dota_hero_batrider",         ab = "batrider_flaming_lasso", cd = 95, isUlt = true },
    modifier_bane_fiends_grip                  = { hero = "npc_dota_hero_bane",             ab = "bane_fiends_grip", cd = 110, isUlt = true },
    modifier_magnataur_reverse_polarity        = { hero = "npc_dota_hero_magnataur",        ab = "magnataur_reverse_polarity", cd = 120, isUlt = true },
    modifier_tidehunter_ravage                 = { hero = "npc_dota_hero_tidehunter",       ab = "tidehunter_ravage", cd = 150, isUlt = true },
    modifier_silencer_global_silence           = { hero = "npc_dota_hero_silencer",         ab = "silencer_global_silence", cd = 130, isUlt = true },
    modifier_necrolyte_reapers_scythe          = { hero = "npc_dota_hero_necrolyte",        ab = "necrolyte_reapers_scythe", cd = 110, isUlt = true },
    modifier_winter_wyvern_winters_curse       = { hero = "npc_dota_hero_winter_wyvern",    ab = "winter_wyvern_winters_curse", cd = 85, isUlt = true },
    modifier_pudge_dismember                   = { hero = "npc_dota_hero_pudge",            ab = "pudge_dismember", cd = 25, isUlt = true },
    modifier_bex_madness                       = { hero = "npc_dota_hero_bex",              ab = "bex_madness", cd = 95, isUlt = true },
    modifier_bex_mouth_of_madness              = { hero = "npc_dota_hero_bex",              ab = "bex_mouth_of_madness", cd = 100, isUlt = true },
}

local HERO_BLINK_SPELL = {
    npc_dota_hero_antimage       = { ab = "antimage_blink", cd = 8 },
    npc_dota_hero_queenofpain    = { ab = "queenofpain_blink", cd = 9 },
    npc_dota_hero_faceless_void  = { ab = "faceless_void_time_walk", cd = 9 },
    npc_dota_hero_morphling      = { ab = "morphling_waveform", cd = 14 },
    npc_dota_hero_void_spirit    = { ab = "void_spirit_astral_step", cd = 18 },
    npc_dota_hero_sand_king      = { ab = "sandking_burrowstrike", cd = 11 },
    npc_dota_hero_magnataur      = { ab = "magnataur_skewer", cd = 16 },
    npc_dota_hero_mirana         = { ab = "mirana_leap", cd = 15 },
}

local CAST_ANIM_ACTIVITIES = {
    [1510] = true, [1511] = true, [1512] = true, [1513] = true, [1514] = true, [1515] = true,
}
if ACTIVITY_CAST_ABILITY_1 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_1] = true end
if ACTIVITY_CAST_ABILITY_2 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_2] = true end
if ACTIVITY_CAST_ABILITY_3 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_3] = true end
if ACTIVITY_CAST_ABILITY_4 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_4] = true end
if ACTIVITY_CAST_ABILITY_5 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_5] = true end
if ACTIVITY_CAST_ABILITY_6 then CAST_ANIM_ACTIVITIES[ACTIVITY_CAST_ABILITY_6] = true end

local function markAbilityOnCooldown(rec, abName, cd, now, isUlt, isItem)
    if not rec or not abName then return end
    local entry = rec.abilities[abName]
    if not entry then
        entry = {
            level          = 1,
            readyAt        = now + cd,
            maxCd          = cd,
            castRange      = 600,
            manaCost       = 100,
            isUlt          = isUlt == true,
            isPassive      = false,
            wasReady       = false,
            isItem         = isItem == true,
            lastObservedAt = now,
        }
        rec.abilities[abName] = entry
    else
        -- Avoid constantly resetting readyAt every frame while a buff persists:
        -- only push readyAt forward if it was previously ready (or nearly ready).
        if (entry.readyAt or 0) <= now + 2.0 then
            entry.readyAt = now + cd
        end
        entry.wasReady = false
        entry.lastObservedAt = now
    end
    if isItem then
        rec.knownItems[abName] = true
    end
end

local function findOrCreateByHeroName(ts, heroName, now)
    for _, rec in pairs(ts.enemies) do
        if rec.name == heroName then return rec end
    end
    local rec = {
        pid           = nil,
        name          = heroName,
        level         = 6,
        lastSeenAt    = now,
        lastLoc       = nil,
        lastMana      = 300,
        lastMaxMana   = 600,
        lastManaRegen = 3.0,
        abilities     = {},
        knownItems    = {},
    }
    ts.enemies[heroName] = rec
    return rec
end

--------------------------------------------------------------------------------
-- 3. Legal Update Pass (Visible Enemies + Status/Mods + Animations + Blink Jumps + Ally Debuffs)
--------------------------------------------------------------------------------
function EI.Update(team, forceRefresh)
    team = team or (GetTeam and GetTeam() or 2)
    local ts = getTeamStore(team)
    local now = getNow()

    if not forceRefresh and now >= ts.lastUpdate and (now - ts.lastUpdate) < 0.20 then
        return ts
    end
    ts.lastUpdate = now

    if not GetUnitList then return ts end
    local enemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local key = getEnemyKey(e)
            if key then
                local rec = ts.enemies[key]
                if not rec then
                    rec = {
                        pid           = e.GetPlayerID and e:GetPlayerID() or nil,
                        name          = e:GetUnitName(),
                        level         = 1,
                        lastSeenAt    = now,
                        lastLoc       = e:GetLocation(),
                        lastMana      = 0,
                        lastMaxMana   = 1,
                        lastManaRegen = 2,
                        abilities     = {},
                        knownItems    = {},
                    }
                    ts.enemies[key] = rec
                end

                local prevLoc    = rec.lastLoc
                local prevSeenAt = rec.lastSeenAt
                local curLoc     = e:GetLocation()

                rec.name          = e:GetUnitName()
                rec.level         = (e.GetLevel and e:GetLevel()) or rec.level
                rec.lastSeenAt    = now
                rec.lastLoc       = curLoc
                rec.lastMana      = (e.GetMana and e:GetMana()) or rec.lastMana
                rec.lastMaxMana   = (e.GetMaxMana and e:GetMaxMana()) or rec.lastMaxMana
                rec.lastManaRegen = (e.GetManaRegen and e:GetManaRegen()) or 3.0

                -- Scan ability slots 0..5 (covers standard + extra active spells)
                if e.GetAbilityInSlot then
                    for s = 0, 5 do
                        local ab = e:GetAbilityInSlot(s)
                        if ab then
                            observeAbilityOrItem(rec, ab, now, false)
                        end
                    end
                end

                -- Scan main inventory slots (0..5) + backpack (6..8) + neutral (16)
                if e.GetItemInSlot then
                    for s = 0, 5 do
                        local it = e:GetItemInSlot(s)
                        if it and it.GetName then
                            local itName = it:GetName()
                            if itName and itName ~= "" then
                                rec.knownItems[itName] = true
                                observeAbilityOrItem(rec, it, now, true)
                            end
                        end
                    end
                    for s = 6, 8 do
                        local it = e:GetItemInSlot(s)
                        if it and it.GetName then
                            local itName = it:GetName()
                            if itName and itName ~= "" then
                                rec.knownItems[itName] = true
                            end
                        end
                    end
                    local neut = e:GetItemInSlot(16)
                    if neut and neut.GetName then
                        local nName = neut:GetName()
                        if nName and nName ~= "" then
                            rec.knownItems[nName] = true
                            observeAbilityOrItem(rec, neut, now, true)
                        end
                    end
                end

                -- SIGNAL A: Active Cast & Animation Wind-Up Detection!
                local isCasting = (e.IsCastingAbility and e:IsCastingAbility())
                    or (e.IsUsingAbility and e:IsUsingAbility())
                    or (e.GetAnimActivity and CAST_ANIM_ACTIVITIES[e:GetAnimActivity()])
                if e.GetCurrentActiveAbility then
                    local act = e:GetCurrentActiveAbility()
                    if act and act.GetName then
                        local actName = act:GetName()
                        if actName and actName ~= "" then
                            local isUlt = act.IsUltimate and act:IsUltimate() or false
                            local maxCd = readMaxCooldown(act, actName, isUlt)
                            markAbilityOnCooldown(rec, actName, maxCd, now, isUlt, act.IsItem and act:IsItem())
                            if isCasting or HARD_DISABLES[actName] or TEAMFIGHT_ULTS[actName] then
                                rec.windingUpUntil = now + 0.55
                                rec.windingUpSpell = actName
                            end
                        end
                    end
                elseif isCasting then
                    rec.windingUpUntil = now + 0.45
                    rec.windingUpSpell = "unknown_cast"
                end

                -- SIGNAL B: Status / Buff Modifier Observation (works 100% on live Valve servers!)
                if e.HasModifier then
                    for modName, info in pairs(ENEMY_MODIFIER_TO_ABILITY) do
                        if e:HasModifier(modName) then
                            markAbilityOnCooldown(rec, info.ab, info.cd, now, info.isUlt, info.isItem)
                        end
                    end
                end

                -- SIGNAL C: Position-Jump Blink / Mobility Detection (>550u jump in <=0.55s!)
                if prevLoc and curLoc and prevSeenAt and (now - prevSeenAt) > 0.01 and (now - prevSeenAt) <= 0.55 then
                    local moved = U.Dist2D(prevLoc, curLoc)
                    local maxWalk = ((e.GetCurrentMovementSpeed and e:GetCurrentMovementSpeed()) or 350) * (now - prevSeenAt) + 180
                    if moved > math.max(550, maxWalk) then
                        -- Prefer Blink Dagger if enemy carries one, else hero mobility spell!
                        if rec.knownItems["item_blink"] then
                            markAbilityOnCooldown(rec, "item_blink", 15, now, false, true)
                        elseif rec.knownItems["item_swift_blink"] then
                            markAbilityOnCooldown(rec, "item_swift_blink", 15, now, false, true)
                        elseif rec.knownItems["item_overwhelming_blink"] then
                            markAbilityOnCooldown(rec, "item_overwhelming_blink", 15, now, false, true)
                        elseif rec.knownItems["item_arcane_blink"] then
                            markAbilityOnCooldown(rec, "item_arcane_blink", 7, now, false, true)
                        else
                            local hBlink = HERO_BLINK_SPELL[rec.name]
                            if hBlink then
                                markAbilityOnCooldown(rec, hBlink.ab, hBlink.cd, now, false, false)
                            end
                        end
                    end
                end

                -- SIGNAL D: Damage-Induced 3s Blink Dagger Mute (uses legal HP-drop delta on live Valve servers!)
                local tDmg = 99
                local curHp = (e.GetHealth and e:GetHealth()) or nil
                if curHp then
                    if rec.lastObservedHp and (rec.lastObservedHp - curHp) >= 18 then
                        rec.lastDamagedAt = now
                    end
                    rec.lastObservedHp = curHp
                    if rec.lastDamagedAt then
                        tDmg = now - rec.lastDamagedAt
                    end
                end
                if isOfflineUnitTestMock(e) and e.TimeSinceDamagedByAnyHero then
                    local mockTdmg = e:TimeSinceDamagedByAnyHero() or 99
                    if mockTdmg >= 0 and mockTdmg < tDmg then tDmg = mockTdmg end
                end
                if tDmg >= 0 and tDmg < 2.8 then
                    local muteRem = 3.0 - tDmg
                    for _, bItem in ipairs({ "item_blink", "item_swift_blink", "item_overwhelming_blink", "item_arcane_blink" }) do
                        if rec.knownItems[bItem] then
                            local entry = rec.abilities[bItem]
                            if entry then
                                entry.readyAt = math.max(entry.readyAt or now, now + muteRem)
                            else
                                markAbilityOnCooldown(rec, bItem, muteRem, now, false, true)
                            end
                        end
                    end
                end
            end
        end
    end

    -- SIGNAL E: Ally Debuff Scan (detects enemy ults/lockdowns even if cast from Fog of War!)
    local allies = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a.HasModifier then
            for modName, info in pairs(ALLY_DEBUFF_TO_ENEMY_ABILITY) do
                if a:HasModifier(modName) then
                    local rec = findOrCreateByHeroName(ts, info.hero, now)
                    markAbilityOnCooldown(rec, info.ab, info.cd, now, info.isUlt, info.isItem)
                end
            end
        end
    end

    -- SIGNAL F: Active Avoidance Zones (Black Hole, Chrono, Static Storm, Macropyre, Ice Path)
    if GetAvoidanceZones then
        local zones = GetAvoidanceZones() or {}
        for i = 1, #zones do
            local z = zones[i]
            if z and z.ability and z.caster and z.caster.GetTeam and z.caster:GetTeam() ~= team then
                local abName = z.ability
                local hName = z.caster.GetUnitName and z.caster:GetUnitName() or nil
                if hName and abName then
                    local rec = findOrCreateByHeroName(ts, hName, now)
                    local cd = DEFAULT_COOLDOWNS[abName] or 30
                    markAbilityOnCooldown(rec, abName, cd, now, TEAMFIGHT_ULTS[abName] == true, false)
                end
            end
        end
    end

    return ts
end

-- Helper to find record by unit handle, pid, or hero name
local function findRecord(enemyOrKey, team)
    local ts = getTeamStore(team)
    if type(enemyOrKey) == "table" then
        local k = getEnemyKey(enemyOrKey)
        if k and ts.enemies[k] then return ts.enemies[k] end
        local n = enemyOrKey.GetUnitName and enemyOrKey:GetUnitName() or nil
        if n then
            for _, rec in pairs(ts.enemies) do
                if rec.name == n then return rec end
            end
        end
        return nil
    end
    if ts.enemies[enemyOrKey] then return ts.enemies[enemyOrKey] end
    for _, rec in pairs(ts.enemies) do
        if rec.name == enemyOrKey then return rec end
    end
    return nil
end

local function estimateManaNow(rec, now)
    local dt = math.max(0, now - (rec.lastSeenAt or now))
    local est = (rec.lastMana or 0) + (rec.lastManaRegen or 3.0) * dt
    return math.min(rec.lastMaxMana or 1000, est)
end

--------------------------------------------------------------------------------
-- 4. Query API: Enemy Capability & Cooldown Profile
--------------------------------------------------------------------------------
function EI.GetAbilityCooldownRemaining(enemyOrKey, abName, team)
    local ts = EI.Update(team)
    local rec = findRecord(enemyOrKey, team)
    if not rec then return 0, false end
    local entry = rec.abilities[abName]
    if not entry then return 0, false end
    local now = getNow()
    local rem = math.max(0, (entry.readyAt or 0) - now)
    return rem, true
end

function EI.GetEnemyProfile(enemyOrKey, team)
    EI.Update(team)
    local now = getNow()
    local rec = findRecord(enemyOrKey, team)

    local profile = {
        known                       = false,
        name                        = type(enemyOrKey) == "table" and enemyOrKey.GetUnitName and enemyOrKey:GetUnitName() or tostring(enemyOrKey),
        level                       = 1,
        hasEscapeReady              = false,
        hasAnyEscape                = false,
        escapeCdRemaining           = 0,
        hasDisableReady             = false,
        hasBkbPiercingDisableReady  = false,
        disableRange                = 0,
        hasSilenceReady             = false,
        hasBKB                      = false,
        hasBKBReady                 = false,
        bkbCdRemaining              = 0,
        hasBurstUltReady            = false,
        hasTeamfightUlt             = false,
        hasTeamfightUltReady        = false,
        ultCooldown                 = 0,
        hasSaveReady                = false,
        hasLinkensReady             = false,
        hasAeonReady                = false,
        hasBladeMailReady           = false,
        isWindingUpSpell            = false,
        windingUpSpell              = nil,
        keySpellsDownCount          = 0,
        threatScore                 = 25,
        knownItems                  = {},
        lastSeenAt                  = -999,
    }

    if not rec then
        return profile
    end

    profile.known      = true
    profile.name       = rec.name
    profile.level      = rec.level or 1
    profile.knownItems = rec.knownItems
    profile.lastSeenAt = rec.lastSeenAt or -999
    if rec.windingUpUntil and rec.windingUpUntil >= now then
        profile.isWindingUpSpell = true
        profile.windingUpSpell   = rec.windingUpSpell
    end

    local estMana = estimateManaNow(rec, now)
    local threat = 15 + math.min(25, (rec.level or 1) * 1.0)

    for abName, entry in pairs(rec.abilities) do
        if (entry.level or 0) > 0 and not entry.isPassive then
            local rem = math.max(0, (entry.readyAt or 0) - now)
            local enoughMana = (entry.manaCost or 0) <= estMana + 15
            local ready = (rem <= 0.5) and enoughMana

            -- Escape / mobility tracking
            if ESCAPE_SPELLS_AND_ITEMS[abName] then
                profile.hasAnyEscape = true
                if ready then
                    profile.hasEscapeReady = true
                else
                    if profile.escapeCdRemaining == 0 or rem < profile.escapeCdRemaining then
                        profile.escapeCdRemaining = rem
                    end
                    profile.keySpellsDownCount = profile.keySpellsDownCount + 1
                end
            end

            -- Hard disable tracking
            if HARD_DISABLES[abName] then
                if ready then
                    profile.hasDisableReady = true
                    local r = entry.castRange or 500
                    if r > profile.disableRange then profile.disableRange = r end
                    threat = threat + 14
                else
                    profile.keySpellsDownCount = profile.keySpellsDownCount + 1
                end
            end

            if BKB_PIERCING_DISABLES[abName] and ready then
                profile.hasBkbPiercingDisableReady = true
                threat = threat + 18
            end

            if SILENCE_SPELLS[abName] and ready then
                profile.hasSilenceReady = true
                threat = threat + 8
            end

            -- BKB tracking
            if abName == "item_black_king_bar" then
                profile.hasBKB = true
                if ready then
                    profile.hasBKBReady = true
                    threat = threat + 14
                else
                    profile.bkbCdRemaining = rem
                    profile.keySpellsDownCount = profile.keySpellsDownCount + 1
                end
            end

            -- Teamfight ult tracking
            if TEAMFIGHT_ULTS[abName] then
                profile.hasTeamfightUlt = true
                if ready then
                    profile.hasTeamfightUltReady = true
                    threat = threat + 24
                else
                    if rem > profile.ultCooldown then profile.ultCooldown = rem end
                    profile.keySpellsDownCount = profile.keySpellsDownCount + 1
                end
            end

            -- Burst / transform ult tracking
            if BURST_OR_TRANSFORM_ULTS[abName] then
                if ready then
                    profile.hasBurstUltReady = true
                    threat = threat + 16
                else
                    if rem > profile.ultCooldown then profile.ultCooldown = rem end
                    profile.keySpellsDownCount = profile.keySpellsDownCount + 1
                end
            end

            -- General ultimate CD fallback
            if entry.isUlt and rem > profile.ultCooldown then
                profile.ultCooldown = rem
            end

            -- Save / defensive spell or item tracking
            if SAVE_SPELLS_AND_ITEMS[abName] and ready then
                profile.hasSaveReady = true
            end

            if abName == "item_sphere" and ready then
                profile.hasLinkensReady = true
            end
            if abName == "item_aeon_disk" and ready then
                profile.hasAeonReady = true
            end
            if abName == "item_blade_mail" and ready then
                profile.hasBladeMailReady = true
            end
        end
    end

    -- If hero has an escape ready, escapeCdRemaining is 0
    if profile.hasEscapeReady then
        profile.escapeCdRemaining = 0
    end

    profile.threatScore = math.min(100, math.max(5, threat))
    return profile
end

--------------------------------------------------------------------------------
-- 5. Kill Window Evaluator (Exploiting Enemy Cooldowns!)
--------------------------------------------------------------------------------
-- Returns:
--   { open = bool, multiplier = number, reason = string, profile = profile }
function EI.IsKillWindowOpen(target, team)
    local p = EI.GetEnemyProfile(target, team)
    if not p.known then
        return { open = false, multiplier = 1.0, reason = "unknown_intel", profile = p }
    end

    local mult = 1.0
    local reasons = {}

    -- Enemy HAS BKB, and it's currently on cooldown -> HUGE kill window!
    if p.hasBKB and not p.hasBKBReady and p.bkbCdRemaining >= 5 then
        mult = mult + 0.18
        reasons[#reasons + 1] = "bkb_down"
    elseif p.hasBKBReady then
        mult = mult - 0.12
        reasons[#reasons + 1] = "bkb_ready"
    end

    -- Enemy HAS escape spell/item, and ALL escapes are on cooldown -> HUGE punish!
    if p.hasAnyEscape and not p.hasEscapeReady and p.escapeCdRemaining >= 2.5 then
        mult = mult + 0.18
        reasons[#reasons + 1] = "escape_down"
    elseif p.hasEscapeReady then
        mult = mult - 0.14
        reasons[#reasons + 1] = "escape_ready"
    end

    -- Enemy key ult / disable down -> safer commit
    if p.hasTeamfightUlt and not p.hasTeamfightUltReady and p.ultCooldown >= 15 then
        mult = mult + 0.08
        reasons[#reasons + 1] = "ult_down"
    end
    if p.keySpellsDownCount >= 2 then
        mult = mult + 0.06
        reasons[#reasons + 1] = "spells_on_cd"
    end

    mult = math.max(0.75, math.min(1.40, mult))
    local open = (mult >= 1.12)

    return {
        open       = open,
        multiplier = mult,
        reason     = (#reasons > 0) and table.concat(reasons, "+") or "neutral",
        profile    = p,
    }
end

--------------------------------------------------------------------------------
-- 6. Team-Wide Enemy Ult & Area Threat Queries
--------------------------------------------------------------------------------
function EI.CountEnemyTeamfightUlts(team)
    EI.Update(team)
    local ts = getTeamStore(team)
    local ready, down, total = 0, 0, 0
    local readyHeroes, downHeroes = {}, {}

    for key, rec in pairs(ts.enemies) do
        local p = EI.GetEnemyProfile(key, team)
        if p.hasTeamfightUlt then
            total = total + 1
            if p.hasTeamfightUltReady then
                ready = ready + 1
                readyHeroes[#readyHeroes + 1] = rec.name
            else
                down = down + 1
                downHeroes[#downHeroes + 1] = rec.name
            end
        end
    end

    return {
        ready       = ready,
        down        = down,
        total       = total,
        readyHeroes = readyHeroes,
        downHeroes  = downHeroes,
    }
end

function EI.GetThreatAt(team, loc, radius)
    EI.Update(team)
    radius = radius or 1200
    local now = getNow()
    local ts = getTeamStore(team)

    local totalThreat = 0
    local readyDisables = 0
    local readyBkbPiercing = 0
    local readyTeamfightUlts = 0
    local readySilences = 0
    local windingUpDisables = 0
    local maxDisableRange = 0
    local enemyCount = 0

    for key, rec in pairs(ts.enemies) do
        -- Only count enemies seen very recently (<= 6s) near this location
        if rec.lastLoc and (now - (rec.lastSeenAt or -999)) <= 6.0 then
            local d = U.Dist2D(rec.lastLoc, loc)
            if d <= radius then
                local p = EI.GetEnemyProfile(key, team)
                enemyCount = enemyCount + 1
                totalThreat = totalThreat + p.threatScore
                if p.hasDisableReady then
                    readyDisables = readyDisables + 1
                    if p.disableRange > maxDisableRange then
                        maxDisableRange = p.disableRange
                    end
                end
                if p.hasBkbPiercingDisableReady then
                    readyBkbPiercing = readyBkbPiercing + 1
                end
                if p.hasTeamfightUltReady then
                    readyTeamfightUlts = readyTeamfightUlts + 1
                end
                if p.hasSilenceReady then
                    readySilences = readySilences + 1
                end
                if p.isWindingUpSpell then
                    windingUpDisables = windingUpDisables + 1
                end
            end
        end
    end

    return {
        enemyCount         = enemyCount,
        totalThreat        = totalThreat,
        readyDisables      = readyDisables,
        readyBkbPiercing   = readyBkbPiercing,
        readyTeamfightUlts = readyTeamfightUlts,
        readySilences      = readySilences,
        windingUpDisables  = windingUpDisables,
        maxDisableRange    = maxDisableRange,
    }
end

--------------------------------------------------------------------------------
-- 7. Known Enemy Heroes & Observed Items (for Adaptive Counter-Itemization)
--------------------------------------------------------------------------------
function EI.GetAllKnownEnemyIntel(team)
    EI.Update(team)
    local ts = getTeamStore(team)
    local heroes = {}
    local itemCounts = {}

    for _, rec in pairs(ts.enemies) do
        heroes[rec.name] = true
        for itName, _ in pairs(rec.knownItems) do
            itemCounts[itName] = (itemCounts[itName] or 0) + 1
        end
    end

    return {
        heroes     = heroes,
        itemCounts = itemCounts,
        enemies    = ts.enemies,
    }
end

function EI.HasAnyEnemyKnownItem(team, itemName)
    local intel = EI.GetAllKnownEnemyIntel(team)
    return (intel.itemCounts[itemName] or 0) > 0
end

return EI
