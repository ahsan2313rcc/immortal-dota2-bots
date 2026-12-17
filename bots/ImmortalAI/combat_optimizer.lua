--------------------------------------------------------------------------------
-- ImmortalAI: Farming, Teamfight & Ability/Item Execution Optimizer
--
-- Zero movement hijacks! Runs cleanly inside ItemUsageThink and AbilityUsageThink:
--   1. OptimizeCombatItems(bot):
--      - Zero-overlap instant Hex / Abyssal on channelers & BKB/escape-ready cores
--      - Orchid / Bloodthorn on elusive spirits, casters & save supports
--      - Nullifier on active Ghost / Aeon / Glimmer / Windrun / Necro / Pugna / GA
--      - Spirit Vessel on high-regen/healing heroes (Huskar, Alch, Morph, Necro, Bex)
--      - Teamfight auras: Pipe, Crimson Guard, Shiva's Guard, Solar Crest
--      - Heaven's Halberd disarm on enemy right-click carries
--      - Refresher Orb right after major teamfight ults are cast!
--      - Hand of Midas on highest-XP neutral/siege creep while farming
--   2. OptimizeCombatAndFarmSpells(bot):
--      - Universal low-HP kill-secure nuke across all 128 heroes (skips Grave/Aeon)
--      - Fast AoE farming spell usage on >=3 clustered creeps (or >=2 Ancients)
--        when safely farming/pushing with >=52% mana and 0 nearby enemy heroes!
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local CO = {}

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

--------------------------------------------------------------------------------
-- 1. Classifications for Offensive Items & Safe Farming Spells
--------------------------------------------------------------------------------
local SILENCE_PRIORITY_HEROES = setOf({
    "npc_dota_hero_storm_spirit", "npc_dota_hero_puck", "npc_dota_hero_ember_spirit",
    "npc_dota_hero_void_spirit", "npc_dota_hero_antimage", "npc_dota_hero_queenofpain",
    "npc_dota_hero_slark", "npc_dota_hero_weaver", "npc_dota_hero_morphling",
    "npc_dota_hero_invoker", "npc_dota_hero_dazzle", "npc_dota_hero_oracle",
    "npc_dota_hero_abaddon", "npc_dota_hero_enigma", "npc_dota_hero_bex",
    "npc_dota_hero_faceless_void", "npc_dota_hero_tinker", "npc_dota_hero_leshrac",
})

local VESSEL_PRIORITY_HEROES = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_alchemist", "npc_dota_hero_morphling",
    "npc_dota_hero_necrolyte", "npc_dota_hero_shredder", "npc_dota_hero_death_prophet",
    "npc_dota_hero_abaddon", "npc_dota_hero_oracle", "npc_dota_hero_dazzle",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_undying", "npc_dota_hero_pudge",
    "npc_dota_hero_bex", "npc_dota_hero_largo", "npc_dota_hero_wisp",
})

local HALBERD_PRIORITY_HEROES = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_ursa", "npc_dota_hero_troll_warlord",
    "npc_dota_hero_sven", "npc_dota_hero_phantom_assassin", "npc_dota_hero_sniper",
    "npc_dota_hero_drow_ranger", "npc_dota_hero_medusa", "npc_dota_hero_slark",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_clinkz", "npc_dota_hero_muerta",
    "npc_dota_hero_terrorblade", "npc_dota_hero_luna", "npc_dota_hero_gyrocopter",
    "npc_dota_hero_windrunner", "npc_dota_hero_weaver", "npc_dota_hero_monkey_king",
})

local NULLIFIER_BUFFS = {
    "modifier_item_ghost_state",
    "modifier_item_aeon_disk_buff",
    "modifier_item_glimmer_cape_fade",
    "modifier_windrunner_windrun",
    "modifier_necrolyte_sadist_active",
    "modifier_pugna_decrepify",
    "modifier_omniknight_guardian_angel",
    "modifier_ursa_enrage",
    "modifier_monkey_king_quadruple_tap_bonuses",
    "modifier_item_crimson_guard_extra",
    "modifier_item_solar_crest_armor_addition",
}

local REFRESHER_KEY_ULTS = {
    "enigma_black_hole", "tidehunter_ravage", "magnataur_reverse_polarity",
    "faceless_void_chronosphere", "earthshaker_echo_slam", "mars_arena_of_blood",
    "warlock_rain_of_chaos", "silencer_global_silence", "zeus_thundergods_wrath",
    "death_prophet_exorcism", "sandking_epicenter", "treant_overgrowth",
    "doom_bringer_doom", "razor_eye_of_the_storm", "bex_howling_mass",
}

-- Safe AoE wave/camp-clearing spells for rapid farming (castType: "point"|"no_target"|"unit")
local FARM_AOE_SPELLS = {
    -- Point / Ground AoE
    lina_dragon_slave            = { kind = "point", radius = 275, minCreeps = 2 },
    lina_light_strike_array      = { kind = "point", radius = 250, minCreeps = 2 },
    death_prophet_carrion_swarm  = { kind = "point", radius = 300, minCreeps = 2 },
    dragon_knight_breathe_fire   = { kind = "point", radius = 250, minCreeps = 2 },
    magnataur_shockwave          = { kind = "point", radius = 250, minCreeps = 2 },
    jakiro_dual_breath           = { kind = "point", radius = 250, minCreeps = 2 },
    crystal_maiden_crystal_nova  = { kind = "point", radius = 350, minCreeps = 2 },
    puck_illusory_orb            = { kind = "point", radius = 225, minCreeps = 2 },
    grimstroke_dark_artistry     = { kind = "point", radius = 220, minCreeps = 2 },
    mars_gods_rebuke             = { kind = "point", radius = 350, minCreeps = 2 },
    alchemist_acid_spray         = { kind = "point", radius = 450, minCreeps = 2 },
    snapfire_scatterblast        = { kind = "point", radius = 275, minCreeps = 2 },
    hoodwink_acorn_shot          = { kind = "point", radius = 325, minCreeps = 2 },
    ember_spirit_sleight_of_fist = { kind = "point", radius = 350, minCreeps = 2 },
    bex_cosmic_horrors           = { kind = "point", radius = 300, minCreeps = 2 },
    leshrac_split_earth          = { kind = "point", radius = 225, minCreeps = 2 },
    tiny_avalanche               = { kind = "point", radius = 325, minCreeps = 2 },
    kunkka_torrent               = { kind = "point", radius = 225, minCreeps = 2 },
    pugna_nether_blast           = { kind = "point", radius = 350, minCreeps = 2 },
    windrunner_powershot         = { kind = "point", radius = 200, minCreeps = 2 },
    undying_decay                = { kind = "point", radius = 300, minCreeps = 3 },
    dawnbreaker_fire_wreath      = { kind = "point", radius = 300, minCreeps = 2 },
    dawnbreaker_celestial_hammer = { kind = "point", radius = 250, minCreeps = 2 },
    muerta_dead_shot             = { kind = "point", radius = 250, minCreeps = 2 },
    drow_ranger_multishot        = { kind = "point", radius = 400, minCreeps = 3 },
    vengefulspirit_wave_of_terror = { kind = "point", radius = 300, minCreeps = 2 },
    batrider_sticky_napalm       = { kind = "point", radius = 375, minCreeps = 2 },
    venomancer_venomous_gale     = { kind = "point", radius = 250, minCreeps = 3 },
    keeper_of_the_light_illuminate = { kind = "point", radius = 350, minCreeps = 3 },
    -- Self / No-Target AoE (hero must be close to cluster)
    queenofpain_scream_of_pain   = { kind = "no_target", radius = 480, minCreeps = 2 },
    tidehunter_anchor_smash      = { kind = "no_target", radius = 375, minCreeps = 2 },
    slardar_slithereen_crush     = { kind = "no_target", radius = 350, minCreeps = 2 },
    storm_spirit_static_remnant  = { kind = "no_target", radius = 260, minCreeps = 2 },
    void_spirit_resonant_pulse   = { kind = "no_target", radius = 450, minCreeps = 2 },
    void_spirit_dissimilate      = { kind = "no_target", radius = 350, minCreeps = 3 },
    shredder_whirling_death      = { kind = "no_target", radius = 325, minCreeps = 2 },
    bristleback_quill_spray      = { kind = "no_target", radius = 625, minCreeps = 2 },
    gyrocopter_flak_cannon       = { kind = "no_target", radius = 850, minCreeps = 2 },
    gyrocopter_rocket_barrage    = { kind = "no_target", radius = 380, minCreeps = 2 },
    primal_beast_trample         = { kind = "no_target", radius = 325, minCreeps = 2 },
    razor_plasma_field           = { kind = "no_target", radius = 650, minCreeps = 2 },
    necrolyte_death_pulse        = { kind = "no_target", radius = 480, minCreeps = 2 },
    mirana_starfall              = { kind = "no_target", radius = 600, minCreeps = 2 },
    ember_spirit_flame_guard     = { kind = "no_target", radius = 400, minCreeps = 2 },
    sandking_sand_storm          = { kind = "no_target", radius = 420, minCreeps = 3 },
    leshrac_diabolic_edict       = { kind = "no_target", radius = 450, minCreeps = 2 },
    puck_waning_rift             = { kind = "no_target", radius = 350, minCreeps = 2 },
    ursa_earthshock              = { kind = "no_target", radius = 350, minCreeps = 2 },
    troll_warlord_whirling_axes_melee = { kind = "no_target", radius = 400, minCreeps = 2 },
    huskar_inner_fire            = { kind = "no_target", radius = 450, minCreeps = 2 },
    -- Unit-target bounce / AoE / low-CD farm nukes
    zuus_arc_lightning           = { kind = "unit", radius = 350, minCreeps = 2 },
    medusa_mystic_snake          = { kind = "unit", radius = 400, minCreeps = 2 },
    dazzle_shadow_wave           = { kind = "unit", radius = 250, minCreeps = 2 },
    centaur_double_edge          = { kind = "unit", radius = 220, minCreeps = 2, minHpPct = 0.65 },
    leshrac_lightning_storm      = { kind = "unit", radius = 400, minCreeps = 2 },
    shadow_shaman_ether_shock    = { kind = "unit", radius = 350, minCreeps = 2 },
    rubick_fade_bolt             = { kind = "unit", radius = 350, minCreeps = 2 },
    lich_frost_nova              = { kind = "unit", radius = 250, minCreeps = 2 },
    luna_lucent_beam             = { kind = "unit", radius = 150, minCreeps = 1 },
    phantom_assassin_stifling_dagger = { kind = "unit", radius = 150, minCreeps = 1 },
    jakiro_liquid_fire           = { kind = "unit", radius = 300, minCreeps = 2 },
    skywrath_mage_arcane_bolt    = { kind = "unit", radius = 150, minCreeps = 1 },
    sven_storm_bolt              = { kind = "unit", radius = 250, minCreeps = 3 },
}

-- Pro Farming & Roshan Steroids, Armor-Shred, Tank Summons & Pit Heals!
-- category: "armor_shred" | "summon" | "pit_heal" | "steroid"
-- targetMode: "roshan" | "self" | "ally_tank" | "roshan_loc" | "self_loc" | "creep"
local PRO_ROSHAN_AND_FARM_BUFFS = {
    -- Armor Shred & Damage Amp (Top pro priority on Roshan + Ancients!)
    slardar_amplify_damage         = { cat = "armor_shred", targetMode = "roshan",     roshOnly = true  },
    templar_assassin_meld          = { cat = "armor_shred", targetMode = "self",       roshOnly = false },
    vengefulspirit_wave_of_terror  = { cat = "armor_shred", targetMode = "roshan_loc", roshOnly = false },
    bristleback_viscous_nasal_goo  = { cat = "armor_shred", targetMode = "roshan",     roshOnly = true  },
    alchemist_acid_spray           = { cat = "armor_shred", targetMode = "roshan_loc", roshOnly = false },
    weaver_the_swarm               = { cat = "armor_shred", targetMode = "roshan_loc", roshOnly = true  },
    dazzle_poison_touch            = { cat = "armor_shred", targetMode = "roshan",     roshOnly = false },
    snapfire_lil_shredder          = { cat = "armor_shred", targetMode = "self",       roshOnly = false },
    tidehunter_gush                = { cat = "armor_shred", targetMode = "roshan",     roshOnly = true  },
    -- Tank Summons & Illusions (Tank Roshan bashes & accelerate jungle farm!)
    lycan_summon_wolves            = { cat = "summon",      targetMode = "self",       roshOnly = false },
    naga_siren_mirror_image        = { cat = "summon",      targetMode = "self",       roshOnly = false },
    terrorblade_conjure_image      = { cat = "summon",      targetMode = "self",       roshOnly = false },
    beastmaster_call_of_the_wild_boar = { cat = "summon",   targetMode = "self",       roshOnly = false },
    venomancer_plague_ward         = { cat = "summon",      targetMode = "roshan_loc", roshOnly = false },
    -- Pit Heals & Shields on the Roshan Tank!
    juggernaut_healing_ward        = { cat = "pit_heal",    targetMode = "self_loc",   roshOnly = true  },
    dazzle_shadow_wave             = { cat = "pit_heal",    targetMode = "ally_tank",  roshOnly = true  },
    abaddon_aphotic_shield         = { cat = "pit_heal",    targetMode = "ally_tank",  roshOnly = false },
    omniknight_purification        = { cat = "pit_heal",    targetMode = "ally_tank",  roshOnly = true  },
    warlock_shadow_word            = { cat = "pit_heal",    targetMode = "ally_tank",  roshOnly = true  },
    treant_living_armor            = { cat = "pit_heal",    targetMode = "ally_tank",  roshOnly = true  },
    -- Attack-Speed / Damage Steroids (Farm + Roshan DPS!)
    ursa_overpower                 = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    templar_assassin_refraction    = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    sven_warcry                    = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    magnataur_empower              = { cat = "steroid",     targetMode = "ally_tank",  roshOnly = false },
    ogre_magi_bloodlust            = { cat = "steroid",     targetMode = "ally_tank",  roshOnly = false },
    legion_commander_press_the_attack = { cat = "steroid",  targetMode = "ally_tank",  roshOnly = false },
    clinkz_strafe                  = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    windrunner_focusfire           = { cat = "steroid",     targetMode = "roshan",     roshOnly = true  },
    phantom_assassin_phantom_strike = { cat = "steroid",    targetMode = "roshan",     roshOnly = false },
    earthshaker_enchant_totem      = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    dark_seer_ion_shell            = { cat = "steroid",     targetMode = "ally_tank",  roshOnly = false },
    broodmother_insatiable_hunger  = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    marci_bodyguard                = { cat = "steroid",     targetMode = "ally_tank",  roshOnly = false },
    wisp_overcharge                = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    troll_warlord_whirling_axes_melee = { cat = "steroid",  targetMode = "self",       roshOnly = false },
    gyrocopter_rocket_barrage      = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    leshrac_diabolic_edict         = { cat = "steroid",     targetMode = "self",       roshOnly = true  },
    ember_spirit_flame_guard       = { cat = "steroid",     targetMode = "self",       roshOnly = false },
    huskar_inner_fire              = { cat = "steroid",     targetMode = "self",       roshOnly = false },
}

-- Spells that MUST NEVER be wasted by universal low-CD farm/Roshan auto-discovery
-- (escapes, blinks, hard saves, grief/displacement, long teamfight setups)
local NEVER_WASTE_FARM_SPELLS = setOf({
    "antimage_blink", "queenofpain_blink", "faceless_void_time_walk", "morphling_waveform",
    "puck_phase_shift", "puck_ethereal_jaunt", "ember_spirit_activate_fire_remnant",
    "storm_spirit_ball_lightning", "void_spirit_astral_step", "slark_pounce", "slark_shadow_dance",
    "weaver_time_lapse", "mirana_leap", "windrunner_windrun", "dazzle_shallow_grave",
    "oracle_false_promise", "oracle_fates_edict", "obsidian_destroyer_astral_imprisonment",
    "shadow_demon_disruption", "bane_nightmare", "tiny_toss", "vengefulspirit_nether_swap",
    "tusk_snowball", "phoenix_icarus_dive", "sandking_burrowstrike", "earth_spirit_rolling_boulder",
    "magnataur_skewer", "pangolier_swashbuckle", "spirit_breaker_charge_of_darkness",
    "riki_blink_strike", "juggernaut_blade_fury", "life_stealer_rage", "bounty_hunter_wind_walk",
    "clinkz_wind_walk", "nyx_assassin_spiked_carapace", "abaddon_borrowed_time",
    "medusa_mana_shield", "winter_wyvern_cold_embrace", "pugna_decrepify",
})

-- Clean point/unit single-target kill-secure nukes (no big teamfight ults wasted on 100 HP support!)
local KILL_SECURE_SPELLS = setOf({
    "zuus_lightning_bolt", "zuus_arc_lightning",
    "lina_dragon_slave", "queenofpain_scream_of_pain",
    "luna_lucent_beam", "skywrath_mage_arcane_bolt",
    "tinker_laser", "ogre_magi_fireblast", "ogre_magi_ignite",
    "lion_impale", "shadow_shaman_ether_shock",
    "crystal_maiden_crystal_nova", "lich_frost_nova",
    "vengefulspirit_magic_missile", "sven_storm_bolt",
    "skeleton_king_hellfire_blast", "chaos_knight_chaos_bolt",
    "phantom_assassin_stifling_dagger", "phantom_lancer_spirit_lance",
    "dragon_knight_breathe_fire", "death_prophet_carrion_swarm",
    "magnataur_shockwave", "rubick_fade_bolt",
    "oracle_purifying_flames", "snapfire_scatterblast",
    "muerta_dead_shot", "hoodwink_acorn_shot",
    "mars_gods_rebuke", "tidehunter_gush", "visage_soul_assumption",
    "bounty_hunter_shuriken_toss", "leshrac_lightning_storm",
    "necrolyte_death_pulse", "pugna_nether_blast",
    "bex_cosmic_horrors",
})

local function hasFlag(behavior, flag)
    if not behavior or not flag then return false end
    if bit and bit.band then
        return bit.band(behavior, flag) ~= 0
    end
    return (behavior % (flag * 2)) >= flag
end

local function isLinkensActive(u)
    if not U.IsValidEnemy(u) then return false end
    local p = EI.GetEnemyProfile(u)
    return (p and p.hasLinkensReady) or u:HasModifier("modifier_item_sphere_target")
end

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

--------------------------------------------------------------------------------
-- 1b. Pump-Faking & Anti-Whiff Cast-Point Canceling (Action_ClearActions)
--------------------------------------------------------------------------------
local ANTI_WHIFF_SPELLS = {
    magnataur_reverse_polarity = { range = 430,  pumpFake = true },
    tidehunter_ravage          = { range = 1200, pumpFake = false },
    enigma_black_hole          = { range = 700,  pumpFake = false },
    faceless_void_chronosphere = { range = 1050, pumpFake = false },
    mars_arena_of_blood        = { range = 950,  pumpFake = false },
    earthshaker_fissure        = { range = 1400, pumpFake = true },
    lina_light_strike_array    = { range = 875,  pumpFake = true },
    leshrac_split_earth        = { range = 825,  pumpFake = true },
    jakiro_ice_path            = { range = 1350, pumpFake = true },
    kunkka_torrent             = { range = 1500, pumpFake = true },
    pudge_meat_hook            = { range = 1350, pumpFake = true },
    mars_spear                 = { range = 1350, pumpFake = true },
    nevermore_requiem          = { range = 950,  pumpFake = true },
    bex_howling_mass           = { range = 900,  pumpFake = true },
    bex_cosmic_horrors         = { range = 950,  pumpFake = true },
}

local BKB_BEFORE_CHANNEL_ULTS = {
    "enigma_black_hole", "crystal_maiden_freezing_field", "witch_doctor_death_ward",
    "shadow_shaman_shackles", "sandking_epicenter", "bane_fiends_grip",
    "bex_howling_mass", "bex_shriek",
}

local lastPumpFake = {} -- [botKey..":"..abName] = timestamp

function CO.ResetForTest()
    lastPumpFake = {}
end

function CO.TryCancelWhiffOrPumpFake(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if bot:IsChanneling() or U.IsHardDisabled(bot) then return false, nil end

    -- CRITICAL Valve Engine Fix: NEVER check `bot:IsUsingAbility()` here!
    -- `IsUsingAbility()` returns true while the hero is still WALKING into cast range,
    -- which previously caused Action_ClearActions(true) to abort spells before cast!
    -- ONLY `bot:IsCastingAbility()` means the hero is genuinely in cast-point animation.
    local isCasting = (bot.IsCastingAbility and bot:IsCastingAbility()) == true
    if not isCasting then return false, nil end

    local ab = bot.GetCurrentActiveAbility and bot:GetCurrentActiveAbility() or nil
    if not ab or not ab.GetName then return false, nil end
    local abName = ab:GetName()
    local spec = ANTI_WHIFF_SPELLS[abName]
    if not spec then return false, nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(math.min(1600, spec.range + 220), true, BOT_MODE_NONE) or {}

    local validTargets = 0
    local hasDisabledOrLow = false
    local hasDodgeReadyEnemy = false

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
            local d = U.Dist2D(bLoc, e:GetLocation())
            if d <= spec.range + 180 then
                validTargets = validTargets + 1
                if U.IsDisabled(e) or U.GetHealthPct(e) < 0.40 then
                    hasDisabledOrLow = true
                end
                local prof = EI.GetEnemyProfile(e, team)
                if prof.known and (prof.hasBKBReady or prof.hasEscapeReady) then
                    hasDodgeReadyEnemy = true
                end
            end
        end
    end

    -- Rule A: Anti-Whiff Cancel — EVERY enemy blinked out / went invulnerable / died mid-cast!
    if validTargets == 0 then
        if bot.Action_ClearActions then
            bot:Action_ClearActions(true)
            return true, "anti_whiff_" .. abName
        end
    end

    -- Rule B: Intentional Offensive Pump-Fake ONLY in clean 1v1 non-ultimate setups!
    -- NEVER cancel teamfight ultimates (Ravage, RP, Black Hole, Chrono, Requiem, Call) or
    -- multi-enemy teamfight casts — landing the spell immediately wins teamfights!
    local isUlt = (ab.IsUltimate and ab:IsUltimate())
        or (abName == "axe_berserkers_call" or abName == "tidehunter_ravage"
            or abName == "magnataur_reverse_polarity" or abName == "enigma_black_hole"
            or abName == "nevermore_requiem" or abName == "faceless_void_chronosphere")
    if spec.pumpFake and (not isUlt) and validTargets == 1 and hasDodgeReadyEnemy
        and (not hasDisabledOrLow) and U.GetHealthPct(bot) >= 0.65
    then
        local now = getNow()
        local bKey = tostring((bot.GetPlayerID and bot:GetPlayerID()) or bot:GetUnitName()) .. ":" .. abName
        if (now - (lastPumpFake[bKey] or -999)) >= 18.0 then
            lastPumpFake[bKey] = now
            if bot.Action_ClearActions then
                bot:Action_ClearActions(true)
                return true, "pump_fake_" .. abName
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 2. Offensive, BKB-Before-Channel & Farming Item Usage Optimizer (ItemUsageThink)
--------------------------------------------------------------------------------
function CO.OptimizeCombatItems(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if U.IsHardDisabled(bot) or bot:IsChanneling() or bot:IsMuted() or bot:IsInvulnerable() then
        return false, nil
    end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local mode    = (bot.GetActiveMode and bot:GetActiveMode()) or 0
    local isFarmOrPush = (mode == BOT_MODE_FARM)
        or (mode == BOT_MODE_PUSH_TOWER_TOP)
        or (mode == BOT_MODE_PUSH_TOWER_MID)
        or (mode == BOT_MODE_PUSH_TOWER_BOT)

    -- A. FARMING OPTIMIZATION (when 0 enemy heroes nearby):
    --    Midas on highest-XP creep + Soul Ring + Manta farming + Clarity + Power Treads INT
    if #enemies == 0 then
        local creeps = bot:GetNearbyCreeps(850, true) or {}

        local midas = U.FindActiveItem(bot, "item_hand_of_midas")
        if midas and #creeps >= 1 then
            local bestCreep, bestScore = nil, -1
            for i = 1, #creeps do
                local c = creeps[i]
                if U.IsValidEnemy(c) and not (c.IsAncientCreep and c:IsAncientCreep()) and not c:IsMagicImmune() then
                    local lvl = (c.GetLevel and c:GetLevel()) or 1
                    local maxHp = (c.GetMaxHealth and c:GetMaxHealth()) or 300
                    local sc = lvl * 100 + maxHp * 0.1
                    if sc > bestScore then
                        bestScore = sc
                        bestCreep = c
                    end
                end
            end
            if bestCreep then
                bot:Action_UseAbilityOnEntity(midas, bestCreep)
                return true, "farm_midas"
            end
        end

        if isFarmOrPush then
            -- Soul Ring for free farming mana when healthy
            local soulRing = U.FindActiveItem(bot, "item_soul_ring")
            if soulRing and U.GetHealthPct(bot) >= 0.68 and U.GetManaPct(bot) < 0.72 and #creeps >= 2 then
                bot:Action_UseAbility(soulRing)
                return true, "farm_soul_ring"
            end

            -- Manta illusions accelerate wave & ancient clearing when completely safe
            local manta = U.FindActiveItem(bot, "item_manta")
            if manta and #creeps >= 3 and U.GetManaPct(bot) >= 0.40 then
                bot:Action_UseAbility(manta)
                return true, "farm_manta"
            end

            -- Clarity while jungling safely at low mana
            local clarity = U.FindActiveItem(bot, "item_clarity")
            if clarity and U.GetManaPct(bot) < 0.48
                and not bot:HasModifier("modifier_clarity_potion")
                and ((bot.TimeSinceDamagedByAnyHero and bot:TimeSinceDamagedByAnyHero()) or 99) > 5.0 then
                bot:Action_UseAbilityOnEntity(clarity, bot)
                return true, "farm_clarity"
            end

            -- Power Treads smart switch to INT while safely farming with <65% mana (if API supported)
            local treads = U.FindActiveItem(bot, "item_power_treads")
            if treads and treads.GetPowerTreadsStat and U.GetManaPct(bot) < 0.65 then
                local okStat, stat = pcall(treads.GetPowerTreadsStat, treads)
                if okStat and stat ~= nil and ATTRIBUTE_INTELLECT ~= nil and stat ~= ATTRIBUTE_INTELLECT then
                    bot:Action_UseAbility(treads)
                    return true, "farm_treads_int"
                end
            end
        end
        return false, nil
    end

    -- B. TEAMFIGHT / SKIRMISH OFFENSIVE & AURA ITEMS (#enemies >= 1)

    -- 0. BKB-Before-Channel: Pop BKB before channeling Black Hole / Freezing Field / Death Ward / Bex!
    if not bot:IsMagicImmune() and #enemies >= 2 then
        local bkb = U.FindActiveItem(bot, "item_black_king_bar")
        if bkb then
            local threat = EI.GetThreatAt(team, bLoc, 1100)
            if (threat.readyDisables or 0) >= 1 then
                for i = 1, #BKB_BEFORE_CHANNEL_ULTS do
                    local chUlt = bot:GetAbilityByName(BKB_BEFORE_CHANNEL_ULTS[i])
                    if chUlt and chUlt:IsFullyCastable() then
                        bot:Action_UseAbility(bkb)
                        return true, "combat_bkb_before_channel"
                    end
                end
            end
        end
    end

    -- 1. Instant Hard Lockdown (Hex / Abyssal): Channelers first, then BKB/escape-ready cores!
    local hex     = U.FindActiveItem(bot, "item_sheepstick")
    local abyssal = U.FindActiveItem(bot, "item_abyssal_blade")
    if hex or abyssal then
        local bestTarget, bestPrio, useAbyssal = nil, -1, false
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
                local dist = U.Dist2D(bLoc, e:GetLocation())
                local isChan = U.IsChannelingPrioritySpell(e)
                local canLayer = isChan or CC.ShouldLayerHardDisable(bot, e, 0.05, 0.0)
                if canLayer then
                    local prof = EI.GetEnemyProfile(e, team)
                    local prio = 0
                    if isChan then
                        prio = 200
                    elseif prof.known and (prof.hasBKBReady or prof.hasTeamfightUltReady or prof.hasEscapeReady) then
                        prio = 130 + (prof.threatScore or 30)
                    elseif U.GetHealthPct(e) < 0.65 then
                        prio = 90
                    end

                    -- Abyssal pierces BKB! Prefer Abyssal vs magic-immune channelers/cores
                    if abyssal and dist <= 260 and prio >= 90 and not isLinkensActive(e) then
                        if e:IsMagicImmune() then prio = prio + 40 end
                        if prio > bestPrio then
                            bestPrio = prio
                            bestTarget = e
                            useAbyssal = true
                        end
                    end
                    if hex and dist <= 820 and not e:IsMagicImmune() and prio >= 90 and not isLinkensActive(e) then
                        if prio > bestPrio then
                            bestPrio = prio
                            bestTarget = e
                            useAbyssal = false
                        end
                    end
                end
            end
        end

        if bestTarget then
            if useAbyssal and abyssal then
                bot:Action_UseAbilityOnEntity(abyssal, bestTarget)
                CC.RegisterDisable(bot, bestTarget, "stun", 2.0, 0.05)
                return true, "combat_abyssal"
            elseif hex then
                bot:Action_UseAbilityOnEntity(hex, bestTarget)
                CC.RegisterDisable(bot, bestTarget, "hex", 2.8, 0.05)
                return true, "combat_hex"
            end
        end
    end

    -- 2. Nullifier: Instantly strip active Ghost / Aeon / Glimmer / Windrun / Necro / Pugna / GA!
    local nullifier = U.FindActiveItem(bot, "item_nullifier")
    if nullifier then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsMagicImmune()
                and U.Dist2D(bLoc, e:GetLocation()) <= 900
                and U.HasAnyModifier(e, NULLIFIER_BUFFS) then
                bot:Action_UseAbilityOnEntity(nullifier, e)
                return true, "combat_nullifier"
            end
        end
    end

    -- 3. Orchid / Bloodthorn: Silence elusive spirits, casters & save supports before they act!
    local silenceItem = U.FindActiveItem(bot, "item_bloodthorn") or U.FindActiveItem(bot, "item_orchid")
    if silenceItem then
        local bestSil, bestSilScore = nil, -1
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:IsSilenced() and not U.IsInvulnerableOrProtected(e)
                and not isLinkensActive(e)
                and U.Dist2D(bLoc, e:GetLocation()) <= 920 then
                local sc = 0
                local prof = EI.GetEnemyProfile(e, team)
                if SILENCE_PRIORITY_HEROES[e:GetUnitName()] then sc = sc + 75 end
                if prof.known and (prof.hasEscapeReady or prof.hasSaveReady or prof.hasTeamfightUltReady) then
                    sc = sc + 60
                end
                if U.GetHealthPct(e) < 0.70 then sc = sc + 30 end
                if sc >= 70 and sc > bestSilScore then
                    bestSilScore = sc
                    bestSil = e
                end
            end
        end
        if bestSil then
            bot:Action_UseAbilityOnEntity(silenceItem, bestSil)
            return true, "combat_silence_item"
        end
    end

    -- 4. Spirit Vessel: Shut down Huskar / Alch / Morph / Necro / Bex / Timbersaw healing!
    local vessel = U.FindActiveItem(bot, "item_spirit_vessel")
    if vessel and ((vessel.GetCurrentCharges and vessel:GetCurrentCharges()) or 0) >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:HasModifier("modifier_item_spirit_vessel_damage")
                and U.Dist2D(bLoc, e:GetLocation()) <= 950 then
                if VESSEL_PRIORITY_HEROES[e:GetUnitName()] or U.GetHealthPct(e) < 0.55 then
                    bot:Action_UseAbilityOnEntity(vessel, e)
                    return true, "combat_spirit_vessel"
                end
            end
        end
    end

    -- 5. Heaven's Halberd: Disarm enemy right-click carries during fights!
    local halberd = U.FindActiveItem(bot, "item_heavens_halberd")
    if halberd then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:IsDisarmed() and not U.IsHardDisabled(e)
                and not isLinkensActive(e)
                and U.Dist2D(bLoc, e:GetLocation()) <= 650 then
                if HALBERD_PRIORITY_HEROES[e:GetUnitName()] or ((e.GetAttackDamage and e:GetAttackDamage()) or 0) >= 165 then
                    bot:Action_UseAbilityOnEntity(halberd, e)
                    return true, "combat_halberd_disarm"
                end
            end
        end
    end

    -- 6. Teamfight Auras (Pipe of Insight, Crimson Guard, Shiva's Guard)
    local closeEnemies = 0
    local healThreatClose = false
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= 950 then
            closeEnemies = closeEnemies + 1
            if VESSEL_PRIORITY_HEROES[e:GetUnitName()] then healThreatClose = true end
        end
    end

    if closeEnemies >= 2 or (closeEnemies >= 1 and #allies >= 2) then
        local pipe = U.FindActiveItem(bot, "item_pipe")
        if pipe and #allies >= 2 and closeEnemies >= 2 then
            bot:Action_UseAbility(pipe)
            return true, "combat_pipe_aura"
        end

        local crimson = U.FindActiveItem(bot, "item_crimson_guard")
        if crimson and #allies >= 2 and closeEnemies >= 2 then
            bot:Action_UseAbility(crimson)
            return true, "combat_crimson_aura"
        end

        local shivas = U.FindActiveItem(bot, "item_shivas_guard")
        if shivas and (closeEnemies >= 2 or healThreatClose) then
            bot:Action_UseAbility(shivas)
            return true, "combat_shivas"
        end
    end

    -- 7. Refresher Orb: Immediately refresh after spending a major teamfight ultimate while fight is live!
    local refresher = U.FindActiveItem(bot, "item_refresher")
    if refresher and closeEnemies >= 2 and U.GetManaPct(bot) >= 0.40 then
        for i = 1, #REFRESHER_KEY_ULTS do
            local ult = bot:GetAbilityByName(REFRESHER_KEY_ULTS[i])
            if ult and (ult:GetLevel() or 0) > 0 and not ult:IsCooldownReady() then
                local cdRem = (ult.GetCooldownTimeRemaining and ult:GetCooldownTimeRemaining()) or 50
                if cdRem >= 25 then
                    bot:Action_UseAbility(refresher)
                    return true, "combat_refresher"
                end
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Universal Kill-Secure & Fast AoE Farming Spell Optimizer (AbilityUsageThink)
--------------------------------------------------------------------------------
function CO.OptimizeCombatAndFarmSpells(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then return false, nil end
    if U.IsHardDisabled(bot) or bot:IsSilenced() or bot:IsInvulnerable() then return false, nil end

    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}

    -- A. UNIVERSAL KILL-SECURE NUKE (works across all 128 heroes!)
    if #enemies >= 1 and bot.GetAbilityInSlot then
        for s = 0, 5 do
            local ab = bot:GetAbilityInSlot(s)
            if ab and ab:IsFullyCastable() and not ab:IsPassive() and not ab:IsHidden() then
                local abName = ab:GetName()
                if KILL_SECURE_SPELLS[abName] then
                    local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                    if rawDmg < 60 and ab.GetSpecialValueInt then
                        rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                    end
                    if rawDmg >= 90 then
                        local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                        if castRange <= 0 then castRange = 450 end
                        local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                        local isNoTarget = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
                        local isPoint    = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT)
                        local isUnit     = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)

                        for i = 1, #enemies do
                            local e = enemies[i]
                            if U.IsValidEnemy(e) and U.IsRealHero(e)
                                and not e:IsMagicImmune() and not U.IsInvulnerableOrProtected(e) then
                                local dist = U.Dist2D(bLoc, e:GetLocation())
                                if dist <= castRange then
                                    local dmgType = (ab.GetDamageType and ab:GetDamageType()) or DAMAGE_TYPE_MAGICAL
                                    local effDmg = (e.GetActualIncomingDamage and e:GetActualIncomingDamage(rawDmg, dmgType))
                                        or (rawDmg * 0.75)
                                    local eHp = e:GetHealth() or 9999
                                    if eHp > 0 and eHp <= effDmg * 0.92 then
                                        if isNoTarget then
                                            bot:Action_UseAbility(ab)
                                            return true, "kill_secure_" .. abName
                                        elseif isUnit then
                                            bot:Action_UseAbilityOnEntity(ab, e)
                                            return true, "kill_secure_" .. abName
                                        elseif isPoint then
                                            bot:Action_UseAbilityOnLocation(ab, e:GetLocation())
                                            return true, "kill_secure_" .. abName
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Helper: find alive Roshan nearby (pit fight!)
    local nearbyRoshan = nil
    if bot.GetNearbyNeutralCreeps then
        local nNeutrals = bot:GetNearbyNeutralCreeps(950) or {}
        for i = 1, #nNeutrals do
            local nc = nNeutrals[i]
            if U.IsValidEnemy(nc) and nc:GetUnitName() == "npc_dota_roshan" then
                nearbyRoshan = nc
                break
            end
        end
    end

    local mode = bot.GetActiveMode and bot:GetActiveMode() or 0
    local manaPct = U.GetManaPct(bot)
    local curMana = (bot.GetMana and bot:GetMana()) or 300
    local maxMana = math.max(1, (bot.GetMaxMana and bot:GetMaxMana()) or 400)

    local function hasManaReserveAfter(ab, minReservePct)
        local mCost = (ab.GetManaCost and ab:GetManaCost()) or 0
        return ((curMana - mCost) / maxMana) >= minReservePct
    end

    local function getEffectiveCooldown(ab)
        if ab.GetCooldown then
            local ok, cd = pcall(ab.GetCooldown, ab)
            if ok and type(cd) == "number" and cd > 0 then return cd end
        end
        return 12
    end

    local function isSafeLowCdFarmOrRoshSpell(ab, abName, maxCd)
        if not ab or not ab:IsFullyCastable() then return false end
        if (ab.IsPassive and ab:IsPassive()) or (ab.IsHidden and ab:IsHidden()) then return false end
        if ab.IsTalent and ab:IsTalent() then return false end
        if ab.IsUltimate and ab:IsUltimate() then return false end
        if NEVER_WASTE_FARM_SPELLS[abName] then return false end
        local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
        if hasFlag(beh, DOTA_ABILITY_BEHAVIOR_CHANNELLED) or hasFlag(beh, DOTA_ABILITY_BEHAVIOR_TOGGLE) then
            return false
        end
        return getEffectiveCooldown(ab) <= (maxCd or 18)
    end

    -- Helper: pop Soul Ring on its own tick before farming/Roshan spell burst when mana < 52% & HP >= 65%!
    local function tryPopSoulRing()
        if U.GetHealthPct(bot) >= 0.65 and manaPct < 0.52 then
            local sr = U.FindActiveItem(bot, "item_soul_ring")
            if sr then
                bot:Action_UseAbility(sr)
                return true
            end
        end
        return false
    end

    -- B1. PRO ROSHAN KILLING SPELL ENGINE (All 129 Heroes: Armor Shred -> Summons -> Pit Heals -> Steroids -> Low-CD Nukes!)
    local isDoingRoshan = (mode == BOT_MODE_ROSHAN) or (nearbyRoshan ~= nil and U.Dist2D(bLoc, nearbyRoshan:GetLocation()) <= 850)
    if isDoingRoshan and nearbyRoshan ~= nil and #enemies == 0 and bot.GetAbilityInSlot then
        local rLoc = nearbyRoshan:GetLocation()
        local distR = U.Dist2D(bLoc, rLoc)
        if distR <= 900 then
            if tryPopSoulRing() then return true, "roshan_soul_ring_prep" end
            -- Find best allied tank inside the pit for pit heals/buffs (Empower, Bloodlust, Shield, Shadow Wave)
            local tankTarget = bot
            local alliesPit = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(900, false, BOT_MODE_NONE)) or {}
            local lowestTankHp = U.GetHealthPct(bot)
            local roshAtkT = nearbyRoshan.GetAttackTarget and nearbyRoshan:GetAttackTarget() or nil
            if roshAtkT and U.IsValidUnit(roshAtkT) and U.IsRealHero(roshAtkT) and U.Dist2D(bLoc, roshAtkT:GetLocation()) <= 850 then
                tankTarget = roshAtkT
            else
                for i = 1, #alliesPit do
                    local a = alliesPit[i]
                    if U.IsValidUnit(a) and U.IsRealHero(a) and U.GetHealthPct(a) < lowestTankHp then
                        lowestTankHp = U.GetHealthPct(a)
                        tankTarget = a
                    end
                end
            end

            -- 1. Pro Curated Roshan Priority Pass (Armor Shred -> Tank Summons -> Pit Heals -> Attack Steroids)
            local catOrder = { "armor_shred", "summon", "pit_heal", "steroid" }
            for ci = 1, #catOrder do
                local wantCat = catOrder[ci]
                for s = 0, 5 do
                    local ab = bot:GetAbilityInSlot(s)
                    if ab and ab:IsFullyCastable() and not (ab.IsPassive and ab:IsPassive()) and not (ab.IsHidden and ab:IsHidden()) then
                        local abName = ab:GetName()
                        local spec = PRO_ROSHAN_AND_FARM_BUFFS[abName]
                        if spec and spec.cat == wantCat and manaPct >= 0.22 and hasManaReserveAfter(ab, 0.14) then
                            -- For pit heals, cast when tank or self is actually missing HP (<82%)!
                            local healOk = (wantCat ~= "pit_heal") or (U.GetHealthPct(tankTarget) < 0.82) or (U.GetHealthPct(bot) < 0.82)
                            local cRange = (ab.GetCastRange and ab:GetCastRange()) or 650
                            if cRange <= 0 then cRange = 650 end
                            if healOk then
                                if spec.targetMode == "self" and distR <= 520 then
                                    bot:Action_UseAbility(ab)
                                    return true, "roshan_buff_" .. abName
                                elseif spec.targetMode == "self_loc" and distR <= 550 then
                                    bot:Action_UseAbilityOnLocation(ab, U.PointTowards(bLoc, rLoc, 120))
                                    return true, "roshan_buff_" .. abName
                                elseif spec.targetMode == "roshan" and distR <= cRange + 80 then
                                    bot:Action_UseAbilityOnEntity(ab, nearbyRoshan)
                                    return true, "roshan_spell_" .. abName
                                elseif spec.targetMode == "roshan_loc" and distR <= cRange + 80 then
                                    bot:Action_UseAbilityOnLocation(ab, rLoc)
                                    return true, "roshan_spell_" .. abName
                                elseif spec.targetMode == "ally_tank" and U.IsValidUnit(tankTarget)
                                    and U.Dist2D(bLoc, tankTarget:GetLocation()) <= cRange + 80 then
                                    bot:Action_UseAbilityOnEntity(ab, tankTarget)
                                    return true, "roshan_ally_" .. abName
                                end
                            end
                        end
                    end
                end
            end

            -- 2. Low-CD Damage Spells on Roshan (Curated FARM_AOE_SPELLS + Universal Low-CD Non-Ultimate Spells!)
            if manaPct >= 0.26 then
                for s = 0, 5 do
                    local ab = bot:GetAbilityInSlot(s)
                    if ab and ab:IsFullyCastable() then
                        local abName = ab:GetName()
                        local farmSpec = FARM_AOE_SPELLS[abName]
                        local isSafeLowCd = isSafeLowCdFarmOrRoshSpell(ab, abName, 20)
                        if (farmSpec or isSafeLowCd) and hasManaReserveAfter(ab, 0.18) then
                            local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                            if rawDmg < 60 and ab.GetSpecialValueInt then
                                rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                            end
                            if farmSpec or rawDmg >= 70 then
                                local cRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                                if cRange <= 0 then cRange = (farmSpec and farmSpec.radius) or 450 end
                                local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                                local isNoTarget = (farmSpec and farmSpec.kind == "no_target") or hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
                                local isUnit     = (farmSpec and farmSpec.kind == "unit") or hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)
                                local isPoint    = (farmSpec and farmSpec.kind == "point") or hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT)
                                local okHp = (not farmSpec or not farmSpec.minHpPct or U.GetHealthPct(bot) >= farmSpec.minHpPct)

                                if okHp then
                                    if isNoTarget and distR <= math.max(380, (farmSpec and farmSpec.radius) or 420) then
                                        bot:Action_UseAbility(ab)
                                        return true, "roshan_nuke_" .. abName
                                    elseif isUnit and distR <= cRange + 60 then
                                        bot:Action_UseAbilityOnEntity(ab, nearbyRoshan)
                                        return true, "roshan_nuke_" .. abName
                                    elseif isPoint and distR <= cRange + 60 then
                                        bot:Action_UseAbilityOnLocation(ab, rLoc)
                                        return true, "roshan_nuke_" .. abName
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- B2. PRO ALL-HERO FARMING / WAVECLEAR / JUNGLE / ANCIENT SPELL ACCELERATION
    --     Works in Farm, Push, Defend wave-clear, AND post-6:00 Laning wave-shove when safe (0 enemies nearby)!
    local dotaNow = getNow()
    local isFarmOrPush = (mode == BOT_MODE_FARM)
        or (mode == BOT_MODE_PUSH_TOWER_TOP)
        or (mode == BOT_MODE_PUSH_TOWER_MID)
        or (mode == BOT_MODE_PUSH_TOWER_BOT)
        or (mode == BOT_MODE_DEFEND_TOWER_TOP)
        or (mode == BOT_MODE_DEFEND_TOWER_MID)
        or (mode == BOT_MODE_DEFEND_TOWER_BOT)
        or (mode == BOT_MODE_LANING and dotaNow >= 360)

    if isFarmOrPush and #enemies == 0 and manaPct >= 0.36 and bot.GetAbilityInSlot then
        local creeps = bot:GetNearbyCreeps(900, true) or {}
        if #creeps >= 1 then
            if #creeps >= 2 and tryPopSoulRing() then return true, "farm_soul_ring_prep" end
            -- Find best high-HP target (Ancient / Large neutral / Siege creep) and total creep cluster info
            local bestBigCreep, bestBigHp, anyAncient = nil, 0, false
            for i = 1, #creeps do
                local c = creeps[i]
                if U.IsValidEnemy(c) and not c:IsMagicImmune() and U.Dist2D(bLoc, c:GetLocation()) <= 850 then
                    local chp = c:GetHealth() or 0
                    local isAnc = (c.IsAncientCreep and c:IsAncientCreep()) or false
                    if isAnc then anyAncient = true end
                    local sc = chp + (isAnc and 500 or 0)
                    if sc > bestBigHp then
                        bestBigHp = sc
                        bestBigCreep = c
                    end
                end
            end

            -- 1. Pro Farming Steroids, Summons & Armor-Shred (Ursa Overpower, TA Refraction/Meld, Lycan Wolves,
            --    Naga/TB illusions, Magnus Empower, Sven Warcry, Clinkz Strafe, Ember Flame Guard, etc.!)
            if (#creeps >= 2 or (bestBigCreep and (bestBigCreep:GetHealth() or 0) >= 550)) and manaPct >= 0.38 then
                for s = 0, 5 do
                    local ab = bot:GetAbilityInSlot(s)
                    if ab and ab:IsFullyCastable() and not (ab.IsPassive and ab:IsPassive()) and not (ab.IsHidden and ab:IsHidden()) then
                        local abName = ab:GetName()
                        local spec = PRO_ROSHAN_AND_FARM_BUFFS[abName]
                        if spec and (not spec.roshOnly) and hasManaReserveAfter(ab, 0.28) then
                            local targetC = bestBigCreep or creeps[1]
                            if targetC and U.IsValidEnemy(targetC) then
                                local dC = U.Dist2D(bLoc, targetC:GetLocation())
                                local cRange = (ab.GetCastRange and ab:GetCastRange()) or 550
                                if cRange <= 0 then cRange = 550 end
                                if spec.targetMode == "self" and dC <= 500 then
                                    bot:Action_UseAbility(ab)
                                    return true, "farm_buff_" .. abName
                                elseif spec.targetMode == "ally_tank" and dC <= 500 then
                                    bot:Action_UseAbilityOnEntity(ab, bot)
                                    return true, "farm_buff_" .. abName
                                elseif spec.targetMode == "roshan" and dC <= cRange then
                                    bot:Action_UseAbilityOnEntity(ab, targetC)
                                    return true, "farm_spell_" .. abName
                                elseif spec.targetMode == "roshan_loc" and dC <= cRange then
                                    bot:Action_UseAbilityOnLocation(ab, targetC:GetLocation())
                                    return true, "farm_spell_" .. abName
                                end
                            end
                        end
                    end
                end
            end

            -- 2. Curated Pro AoE Wave/Jungle Clearing Spells (FARM_AOE_SPELLS)
            for s = 0, 5 do
                local ab = bot:GetAbilityInSlot(s)
                if ab and ab:IsFullyCastable() and not (ab.IsPassive and ab:IsPassive()) and not (ab.IsHidden and ab:IsHidden()) then
                    local abName = ab:GetName()
                    local spec = FARM_AOE_SPELLS[abName]
                    if spec and hasManaReserveAfter(ab, 0.26) then
                        if (not spec.minHpPct) or (U.GetHealthPct(bot) >= spec.minHpPct) then
                            local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                            if spec.kind == "no_target" then
                                castRange = spec.radius
                            elseif castRange <= 0 then
                                castRange = 600
                            end

                            -- Find densest creep cluster within castRange
                            local bestCreep, bestCount, hasAncient = nil, 0, false
                            for i = 1, #creeps do
                                local c = creeps[i]
                                if U.IsValidEnemy(c) and not c:IsMagicImmune() then
                                    local cLoc = c:GetLocation()
                                    if U.Dist2D(bLoc, cLoc) <= castRange then
                                        local cnt = 0
                                        local anc = false
                                        local refLoc = (spec.kind == "no_target") and bLoc or cLoc
                                        for j = 1, #creeps do
                                            local c2 = creeps[j]
                                            if U.IsValidEnemy(c2) and U.Dist2D(refLoc, c2:GetLocation()) <= spec.radius then
                                                cnt = cnt + 1
                                                if c2.IsAncientCreep and c2:IsAncientCreep() then anc = true end
                                            end
                                        end
                                        if cnt > bestCount then
                                            bestCount = cnt
                                            bestCreep = c
                                            hasAncient = anc
                                        end
                                    end
                                end
                            end

                            local reqCreeps = hasAncient and math.min(2, spec.minCreeps) or spec.minCreeps
                            if bestCreep and (bestCount >= reqCreeps or (bestCount >= 1 and (bestCreep:GetHealth() or 0) >= 650 and spec.minCreeps <= 2)) then
                                if spec.kind == "no_target" then
                                    bot:Action_UseAbility(ab)
                                    return true, "farm_spell_" .. abName
                                elseif spec.kind == "point" then
                                    bot:Action_UseAbilityOnLocation(ab, bestCreep:GetLocation())
                                    return true, "farm_spell_" .. abName
                                elseif spec.kind == "unit" then
                                    bot:Action_UseAbilityOnEntity(ab, bestCreep)
                                    return true, "farm_spell_" .. abName
                                end
                            end
                        end
                    end
                end
            end

            -- 3. Universal Low-CD Non-Ultimate Farming Auto-Discovery (covers ALL 129 heroes!)
            --    Any hero's low-CD (<=18s) damage spell not in NEVER_WASTE_FARM_SPELLS melts >=2 creeps or big Ancient/neutral!
            if manaPct >= 0.42 and (#creeps >= 2 or anyAncient or (bestBigCreep and (bestBigCreep:GetHealth() or 0) >= 620)) then
                for s = 0, 5 do
                    local ab = bot:GetAbilityInSlot(s)
                    if ab and ab:IsFullyCastable() then
                        local abName = ab:GetName()
                        if (not FARM_AOE_SPELLS[abName]) and isSafeLowCdFarmOrRoshSpell(ab, abName, 18) and hasManaReserveAfter(ab, 0.30) then
                            local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                            if rawDmg < 60 and ab.GetSpecialValueInt then
                                rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                            end
                            local tTeam = (ab.GetTargetTeam and ab:GetTargetTeam()) or 0
                            local targetsEnemies = (tTeam == 0) or hasFlag(tTeam, DOTA_UNIT_TARGET_TEAM_ENEMY)
                            if rawDmg >= 75 and targetsEnemies then
                                local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                                local isNoTarget = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
                                local isPoint    = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT)
                                local isUnit     = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)
                                local cRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                                if cRange <= 0 then cRange = 450 end
                                local targetC = bestBigCreep or creeps[1]
                                if targetC and U.IsValidEnemy(targetC) then
                                    local dC = U.Dist2D(bLoc, targetC:GetLocation())
                                    if isNoTarget and dC <= 380 and (#creeps >= 2 or anyAncient) then
                                        bot:Action_UseAbility(ab)
                                        return true, "farm_lowcd_" .. abName
                                    elseif isPoint and dC <= cRange then
                                        bot:Action_UseAbilityOnLocation(ab, targetC:GetLocation())
                                        return true, "farm_lowcd_" .. abName
                                    elseif isUnit and dC <= cRange then
                                        bot:Action_UseAbilityOnEntity(ab, targetC)
                                        return true, "farm_lowcd_" .. abName
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- C. LANE RANGED-CREEP SPELL SECURE (zero movement hijack!)
    --    During laning, secure contested ranged creeps when an enemy hero is in deny range!
    if mode == BOT_MODE_LANING and #enemies >= 1 and U.GetManaPct(bot) >= 0.45 and bot.GetAbilityInSlot then
        local laneCreeps = bot:GetNearbyLaneCreeps(950, true) or {}
        local contestedRanged = nil
        for i = 1, #laneCreeps do
            local c = laneCreeps[i]
            if U.IsValidEnemy(c) and string.find(c:GetUnitName() or "", "ranged") and U.GetHealthPct(c) <= 0.42 then
                for ei = 1, #enemies do
                    if U.IsValidEnemy(enemies[ei]) and U.Dist2D(enemies[ei]:GetLocation(), c:GetLocation()) <= 640 then
                        contestedRanged = c
                        break
                    end
                end
                if contestedRanged then break end
            end
        end

        if contestedRanged then
            local cLoc = contestedRanged:GetLocation()
            local cHp  = contestedRanged:GetHealth() or 999
            for s = 0, 5 do
                local ab = bot:GetAbilityInSlot(s)
                if ab and ab:IsFullyCastable() and not ab:IsPassive() and not ab:IsHidden() then
                    local abName = ab:GetName()
                    if KILL_SECURE_SPELLS[abName] then
                        local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                        if rawDmg < 60 and ab.GetSpecialValueInt then
                            rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                        end
                        local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                        if castRange <= 0 then castRange = 450 end
                        if rawDmg >= 75 and U.Dist2D(bLoc, cLoc) <= castRange then
                            local effDmg = rawDmg * 0.90
                            if cHp > 0 and cHp <= effDmg then
                                local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                                if hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
                                    bot:Action_UseAbilityOnEntity(ab, contestedRanged)
                                    return true, "lane_secure_ranged_" .. abName
                                elseif hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT) then
                                    bot:Action_UseAbilityOnLocation(ab, cLoc)
                                    return true, "lane_secure_ranged_" .. abName
                                elseif hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET) and U.Dist2D(bLoc, cLoc) <= 450 then
                                    bot:Action_UseAbility(ab)
                                    return true, "lane_secure_ranged_" .. abName
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return false, nil
end

return CO
