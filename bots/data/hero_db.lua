--------------------------------------------------------------------------------
-- ImmortalAI: Complete Hero Database (All 128 Heroes through Patch 7.42a)
-- Maps every Dota 2 hero (including Bex & Bogg, Largo, Kez, Ringmaster) to
-- Pos 1-5 affinity scores, range class, primary attribute, combat archetypes,
-- and threat traits (for adaptive counter-buys).
--------------------------------------------------------------------------------

local H = {}

-- Entry format:
-- [internal_name] = {
--   roles = { pos1, pos2, pos3, pos4, pos5 },  -- 0..100 suitability
--   ranged = bool,
--   attr = "str" | "agi" | "int" | "all",
--   build = "agi_carry" | "str_carry" | "ranged_carry" | "spell_mid" | "tempo_mid"
--         | "blink_offlane" | "aura_offlane" | "brawler_offlane"
--         | "roam_support" | "save_support" | "nuker_support",
--   tags = { stun=true, invis=true, evasion=true, regen=true, passive=true,
--            magic=true, illusion=true, mobile=true, pusher=true, init=true },
-- }

H.HEROES = {
    -- STRENGTH HEROES
    npc_dota_hero_alchemist         = { roles={95,70,40,10,5},  ranged=false, attr="str", build="str_carry",       tags={stun=true,regen=true} },
    npc_dota_hero_axe               = { roles={15,20,98,20,5},  ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true,passive=true} },
    npc_dota_hero_bristleback       = { roles={65,40,95,10,5},  ranged=false, attr="str", build="brawler_offlane", tags={regen=true,passive=true} },
    npc_dota_hero_centaur           = { roles={15,20,98,30,10}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_chaos_knight      = { roles={92,35,70,15,5},  ranged=false, attr="str", build="str_carry",       tags={stun=true,illusion=true} },
    npc_dota_hero_dawnbreaker       = { roles={40,45,90,65,35}, ranged=false, attr="str", build="brawler_offlane", tags={stun=true,init=true} },
    npc_dota_hero_doom_bringer      = { roles={20,30,94,30,10}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_dragon_knight     = { roles={78,88,82,10,5},  ranged=false, attr="str", build="str_carry",       tags={stun=true,pusher=true,passive=true} },
    npc_dota_hero_earth_spirit      = { roles={5,65,45,95,45},  ranged=false, attr="str", build="roam_support",    tags={stun=true,mobile=true,init=true} },
    npc_dota_hero_earthshaker       = { roles={10,72,78,94,55}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true,magic=true} },
    npc_dota_hero_elder_titan       = { roles={15,20,55,75,85}, ranged=false, attr="str", build="roam_support",    tags={stun=true,init=true} },
    npc_dota_hero_huskar            = { roles={55,92,55,5,5},   ranged=true,  attr="str", build="brawler_offlane", tags={regen=true,passive=true} },
    npc_dota_hero_kunkka            = { roles={35,88,80,55,20}, ranged=false, attr="str", build="brawler_offlane", tags={stun=true,init=true,magic=true} },
    npc_dota_hero_legion_commander  = { roles={35,45,96,15,5},  ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_life_stealer      = { roles={96,20,35,5,5},   ranged=false, attr="str", build="str_carry",       tags={regen=true} },
    npc_dota_hero_mars              = { roles={15,45,96,35,10}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_night_stalker     = { roles={20,30,94,35,10}, ranged=false, attr="str", build="brawler_offlane", tags={stun=true,init=true} },
    npc_dota_hero_ogre_magi         = { roles={5,35,55,75,92},  ranged=false, attr="str", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_omniknight        = { roles={10,20,75,45,88}, ranged=false, attr="str", build="save_support",    tags={regen=true} },
    npc_dota_hero_primal_beast      = { roles={15,78,94,50,15}, ranged=false, attr="str", build="brawler_offlane", tags={stun=true,init=true,magic=true} },
    npc_dota_hero_pudge             = { roles={20,65,78,86,55}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true,magic=true} },
    npc_dota_hero_rattletrap        = { roles={5,20,65,92,85},  ranged=false, attr="str", build="roam_support",    tags={stun=true,init=true} },
    npc_dota_hero_skeleton_king     = { roles={92,20,75,10,5},  ranged=false, attr="str", build="str_carry",       tags={stun=true,pusher=true} },
    npc_dota_hero_slardar           = { roles={45,35,95,40,10}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_spirit_breaker    = { roles={10,45,75,95,40}, ranged=false, attr="str", build="roam_support",    tags={stun=true,init=true,mobile=true} },
    npc_dota_hero_sven              = { roles={95,20,40,20,15}, ranged=false, attr="str", build="str_carry",       tags={stun=true,pusher=true} },
    npc_dota_hero_tidehunter        = { roles={10,25,96,25,15}, ranged=false, attr="str", build="aura_offlane",    tags={stun=true,init=true,passive=true} },
    npc_dota_hero_shredder          = { roles={15,82,92,15,5},  ranged=false, attr="str", build="brawler_offlane", tags={mobile=true,magic=true,passive=true,regen=true} },
    npc_dota_hero_tiny              = { roles={75,85,60,90,45}, ranged=false, attr="str", build="blink_offlane",   tags={stun=true,init=true,pusher=true} },
    npc_dota_hero_treant            = { roles={5,10,45,75,95},  ranged=false, attr="str", build="save_support",    tags={stun=true,init=true,regen=true} },
    npc_dota_hero_tusk              = { roles={5,35,45,96,75},  ranged=false, attr="str", build="roam_support",    tags={stun=true,init=true} },
    npc_dota_hero_abyssal_underlord = { roles={10,20,95,20,15}, ranged=false, attr="str", build="aura_offlane",    tags={init=true,pusher=true} },
    npc_dota_hero_undying           = { roles={5,15,65,70,95},  ranged=false, attr="str", build="save_support",    tags={regen=true} },

    -- AGILITY HEROES
    npc_dota_hero_antimage          = { roles={96,20,15,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={mobile=true} },
    npc_dota_hero_arc_warden        = { roles={85,88,15,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={pusher=true,magic=true} },
    npc_dota_hero_bloodseeker       = { roles={88,65,55,15,5},  ranged=false, attr="agi", build="agi_carry",       tags={regen=true,mobile=true} },
    npc_dota_hero_bounty_hunter     = { roles={10,45,40,92,65}, ranged=false, attr="agi", build="roam_support",    tags={invis=true} },
    npc_dota_hero_broodmother       = { roles={65,85,78,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={pusher=true,regen=true} },
    npc_dota_hero_clinkz            = { roles={85,65,30,45,25}, ranged=true,  attr="agi", build="ranged_carry",    tags={invis=true,pusher=true} },
    npc_dota_hero_drow_ranger       = { roles={96,45,10,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={pusher=true} },
    npc_dota_hero_ember_spirit      = { roles={45,96,25,10,5},  ranged=false, attr="agi", build="tempo_mid",       tags={mobile=true,magic=true} },
    npc_dota_hero_faceless_void     = { roles={96,15,45,10,5},  ranged=false, attr="agi", build="agi_carry",       tags={stun=true,init=true,mobile=true} },
    npc_dota_hero_gyrocopter        = { roles={92,60,25,65,55}, ranged=true,  attr="agi", build="ranged_carry",    tags={stun=true,magic=true} },
    npc_dota_hero_hoodwink          = { roles={10,40,25,95,75}, ranged=true,  attr="agi", build="nuker_support",   tags={stun=true,mobile=true} },
    npc_dota_hero_juggernaut        = { roles={96,35,20,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={pusher=true,regen=true} },
    npc_dota_hero_kez               = { roles={90,85,30,15,5},  ranged=false, attr="agi", build="agi_carry",       tags={mobile=true} },
    npc_dota_hero_luna              = { roles={95,35,15,15,10}, ranged=true,  attr="agi", build="ranged_carry",    tags={stun=true,pusher=true,magic=true} },
    npc_dota_hero_medusa            = { roles={96,55,40,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={pusher=true} },
    npc_dota_hero_meepo             = { roles={78,90,20,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={pusher=true} },
    npc_dota_hero_monkey_king       = { roles={90,80,45,55,20}, ranged=false, attr="agi", build="agi_carry",       tags={stun=true,mobile=true} },
    npc_dota_hero_morphling         = { roles={96,70,15,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={mobile=true,regen=true} },
    npc_dota_hero_naga_siren        = { roles={94,35,30,45,50}, ranged=false, attr="agi", build="agi_carry",       tags={illusion=true,pusher=true,init=true} },
    npc_dota_hero_phantom_assassin  = { roles={96,35,15,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={evasion=true,passive=true} },
    npc_dota_hero_phantom_lancer    = { roles={95,25,15,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={illusion=true,mobile=true} },
    npc_dota_hero_razor             = { roles={82,80,85,10,5},  ranged=true,  attr="agi", build="brawler_offlane", tags={passive=true} },
    npc_dota_hero_riki              = { roles={75,45,25,75,40}, ranged=false, attr="agi", build="agi_carry",       tags={invis=true,mobile=true} },
    npc_dota_hero_nevermore         = { roles={85,95,15,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={magic=true,pusher=true} },
    npc_dota_hero_slark             = { roles={96,25,20,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={invis=true,mobile=true,regen=true} },
    npc_dota_hero_sniper            = { roles={85,90,10,30,20}, ranged=true,  attr="agi", build="ranged_carry",    tags={pusher=true} },
    npc_dota_hero_spectre           = { roles={95,15,20,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={passive=true,illusion=true} },
    npc_dota_hero_templar_assassin  = { roles={88,94,15,5,5},   ranged=true,  attr="agi", build="ranged_carry",    tags={invis=true,pusher=true} },
    npc_dota_hero_terrorblade       = { roles={96,20,30,25,15}, ranged=false, attr="agi", build="agi_carry",       tags={illusion=true,pusher=true} },
    npc_dota_hero_troll_warlord     = { roles={95,30,20,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={pusher=true} },
    npc_dota_hero_ursa              = { roles={95,35,35,5,5},   ranged=false, attr="agi", build="agi_carry",       tags={passive=true} },
    npc_dota_hero_vengefulspirit    = { roles={45,35,55,80,92}, ranged=true,  attr="agi", build="save_support",    tags={stun=true,init=true} },
    npc_dota_hero_viper             = { roles={40,86,82,25,20}, ranged=true,  attr="agi", build="brawler_offlane", tags={magic=true,passive=true} },
    npc_dota_hero_weaver            = { roles={90,40,55,75,45}, ranged=true,  attr="agi", build="ranged_carry",    tags={invis=true,mobile=true} },

    -- INTELLIGENCE HEROES
    npc_dota_hero_ancient_apparition= { roles={5,25,10,75,95},  ranged=true,  attr="int", build="nuker_support",   tags={magic=true} },
    npc_dota_hero_bex               = { roles={10,82,74,94,88}, ranged=true,  attr="int", build="nuker_support",   tags={stun=true,init=true,magic=true,madness=true} },
    npc_dota_hero_crystal_maiden    = { roles={5,15,10,75,96},  ranged=true,  attr="int", build="save_support",    tags={stun=true,magic=true} },
    npc_dota_hero_dark_seer         = { roles={5,25,95,25,10},  ranged=false, attr="int", build="aura_offlane",    tags={init=true,illusion=true} },
    npc_dota_hero_dark_willow       = { roles={25,45,25,92,80}, ranged=true,  attr="int", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_death_prophet     = { roles={20,86,88,20,10}, ranged=true,  attr="int", build="aura_offlane",    tags={pusher=true,magic=true,regen=true} },
    npc_dota_hero_disruptor         = { roles={5,10,10,75,96},  ranged=true,  attr="int", build="save_support",    tags={init=true,magic=true} },
    npc_dota_hero_enchantress       = { roles={15,30,60,72,90}, ranged=true,  attr="int", build="save_support",    tags={regen=true,passive=true} },
    npc_dota_hero_grimstroke        = { roles={5,20,10,85,92},  ranged=true,  attr="int", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_jakiro            = { roles={5,35,35,78,96},  ranged=true,  attr="int", build="nuker_support",   tags={stun=true,pusher=true,magic=true} },
    npc_dota_hero_keeper_of_the_light={ roles={5,72,20,85,82},  ranged=true,  attr="int", build="save_support",    tags={magic=true} },
    npc_dota_hero_largo             = { roles={10,40,65,85,90}, ranged=false, attr="int", build="save_support",    tags={stun=true,regen=true,magic=true} },
    npc_dota_hero_leshrac           = { roles={35,94,65,30,15}, ranged=true,  attr="int", build="spell_mid",       tags={stun=true,pusher=true,magic=true} },
    npc_dota_hero_lich              = { roles={5,20,10,70,96},  ranged=true,  attr="int", build="save_support",    tags={stun=true,magic=true} },
    npc_dota_hero_lina              = { roles={85,94,25,65,40}, ranged=true,  attr="int", build="spell_mid",       tags={stun=true,magic=true,pusher=true} },
    npc_dota_hero_lion              = { roles={5,25,10,88,95},  ranged=true,  attr="int", build="nuker_support",   tags={stun=true,init=true,magic=true} },
    npc_dota_hero_muerta            = { roles={90,65,15,60,45}, ranged=true,  attr="int", build="ranged_carry",    tags={magic=true} },
    npc_dota_hero_furion            = { roles={65,55,65,80,75}, ranged=true,  attr="int", build="ranged_carry",    tags={pusher=true,mobile=true} },
    npc_dota_hero_necrolyte         = { roles={35,88,88,10,5},  ranged=true,  attr="int", build="aura_offlane",    tags={regen=true,magic=true} },
    npc_dota_hero_oracle            = { roles={5,20,5,55,96},   ranged=true,  attr="int", build="save_support",    tags={regen=true,magic=true} },
    npc_dota_hero_obsidian_destroyer= { roles={30,94,45,15,10}, ranged=true,  attr="int", build="spell_mid",       tags={magic=true} },
    npc_dota_hero_puck              = { roles={15,96,40,35,10}, ranged=true,  attr="int", build="tempo_mid",       tags={stun=true,init=true,mobile=true,magic=true} },
    npc_dota_hero_pugna             = { roles={10,75,35,82,88}, ranged=true,  attr="int", build="nuker_support",   tags={pusher=true,magic=true,regen=true} },
    npc_dota_hero_queenofpain       = { roles={25,95,45,45,15}, ranged=true,  attr="int", build="tempo_mid",       tags={mobile=true,magic=true} },
    npc_dota_hero_ringmaster        = { roles={5,25,15,88,94},  ranged=true,  attr="int", build="save_support",    tags={stun=true,magic=true} },
    npc_dota_hero_rubick            = { roles={5,65,15,95,80},  ranged=true,  attr="int", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_shadow_demon      = { roles={5,20,10,82,95},  ranged=true,  attr="int", build="save_support",    tags={illusion=true,magic=true} },
    npc_dota_hero_shadow_shaman     = { roles={5,25,15,85,95},  ranged=true,  attr="int", build="nuker_support",   tags={stun=true,pusher=true,init=true} },
    npc_dota_hero_silencer          = { roles={25,55,15,65,92}, ranged=true,  attr="int", build="save_support",    tags={magic=true} },
    npc_dota_hero_skywrath_mage     = { roles={5,65,10,92,75},  ranged=true,  attr="int", build="nuker_support",   tags={magic=true} },
    npc_dota_hero_storm_spirit      = { roles={20,96,15,5,5},   ranged=true,  attr="int", build="tempo_mid",       tags={stun=true,init=true,mobile=true,magic=true} },
    npc_dota_hero_tinker            = { roles={5,82,15,75,78},  ranged=true,  attr="int", build="spell_mid",       tags={mobile=true,magic=true} },
    npc_dota_hero_warlock           = { roles={5,15,10,55,96},  ranged=true,  attr="int", build="save_support",    tags={stun=true,init=true,regen=true,pusher=true} },
    npc_dota_hero_witch_doctor      = { roles={5,20,10,75,96},  ranged=true,  attr="int", build="save_support",    tags={stun=true,regen=true,magic=true} },
    npc_dota_hero_zuus              = { roles={10,94,20,78,50}, ranged=true,  attr="int", build="spell_mid",       tags={magic=true} },

    -- UNIVERSAL HEROES
    npc_dota_hero_abaddon           = { roles={72,20,82,45,90}, ranged=false, attr="all", build="aura_offlane",    tags={regen=true} },
    npc_dota_hero_bane              = { roles={5,35,10,75,96},  ranged=true,  attr="all", build="save_support",    tags={stun=true,magic=true} },
    npc_dota_hero_batrider          = { roles={5,78,86,88,55},  ranged=true,  attr="all", build="blink_offlane",   tags={stun=true,init=true,magic=true} },
    npc_dota_hero_beastmaster       = { roles={15,45,95,35,10}, ranged=false, attr="all", build="aura_offlane",    tags={stun=true,init=true,pusher=true} },
    npc_dota_hero_brewmaster        = { roles={10,35,94,30,10}, ranged=false, attr="all", build="aura_offlane",    tags={stun=true,init=true,evasion=true} },
    npc_dota_hero_chen              = { roles={5,10,15,50,92},  ranged=true,  attr="all", build="save_support",    tags={regen=true,pusher=true} },
    npc_dota_hero_dazzle            = { roles={10,65,45,65,95}, ranged=true,  attr="all", build="save_support",    tags={regen=true} },
    npc_dota_hero_enigma            = { roles={5,25,92,70,50},  ranged=true,  attr="all", build="blink_offlane",   tags={stun=true,init=true,pusher=true} },
    npc_dota_hero_invoker           = { roles={15,94,25,75,40}, ranged=true,  attr="all", build="spell_mid",       tags={stun=true,invis=true,magic=true} },
    npc_dota_hero_wisp              = { roles={15,20,10,75,92}, ranged=true,  attr="all", build="save_support",    tags={regen=true} },
    npc_dota_hero_lone_druid        = { roles={85,82,55,5,5},   ranged=true,  attr="all", build="ranged_carry",    tags={pusher=true} },
    npc_dota_hero_lycan             = { roles={65,45,90,15,5},  ranged=false, attr="all", build="aura_offlane",    tags={pusher=true} },
    npc_dota_hero_magnataur         = { roles={55,70,94,55,20}, ranged=false, attr="all", build="blink_offlane",   tags={stun=true,init=true} },
    npc_dota_hero_marci             = { roles={72,45,65,92,70}, ranged=false, attr="all", build="roam_support",    tags={stun=true,init=true,mobile=true} },
    npc_dota_hero_mirana            = { roles={35,45,35,92,75}, ranged=true,  attr="all", build="roam_support",    tags={stun=true,invis=true,mobile=true} },
    npc_dota_hero_nyx_assassin      = { roles={5,45,40,95,55},  ranged=false, attr="all", build="roam_support",    tags={stun=true,invis=true,magic=true} },
    npc_dota_hero_pangolier         = { roles={20,88,88,45,15}, ranged=false, attr="all", build="brawler_offlane", tags={stun=true,init=true,mobile=true} },
    npc_dota_hero_phoenix           = { roles={5,35,72,92,80},  ranged=true,  attr="all", build="save_support",    tags={stun=true,init=true,magic=true} },
    npc_dota_hero_sand_king         = { roles={10,75,95,65,20}, ranged=false, attr="all", build="blink_offlane",   tags={stun=true,init=true,invis=true,magic=true} },
    npc_dota_hero_snapfire          = { roles={15,65,40,94,82}, ranged=true,  attr="all", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_techies           = { roles={5,40,20,90,72},  ranged=true,  attr="all", build="nuker_support",   tags={stun=true,magic=true} },
    npc_dota_hero_venomancer        = { roles={10,30,65,85,82}, ranged=true,  attr="all", build="aura_offlane",    tags={magic=true,pusher=true} },
    npc_dota_hero_visage            = { roles={25,85,88,30,15}, ranged=true,  attr="all", build="aura_offlane",    tags={stun=true,pusher=true} },
    npc_dota_hero_void_spirit       = { roles={25,95,40,35,10}, ranged=false, attr="all", build="tempo_mid",       tags={stun=true,mobile=true,magic=true} },
    npc_dota_hero_windrunner        = { roles={78,86,55,85,65}, ranged=true,  attr="all", build="ranged_carry",    tags={stun=true,evasion=true,mobile=true} },
    npc_dota_hero_winter_wyvern     = { roles={15,55,40,75,95}, ranged=true,  attr="all", build="save_support",    tags={stun=true,regen=true} },
}

-- High-reliability competitive Immortal pool prioritized during auto-drafting
-- (heroes whose mechanics translate cleanly into ultra-sharp bot micro & combos)
H.IMMORTAL_DRAFT_POOL = {
    [1] = {
        "npc_dota_hero_juggernaut", "npc_dota_hero_sven", "npc_dota_hero_luna",
        "npc_dota_hero_drow_ranger", "npc_dota_hero_chaos_knight", "npc_dota_hero_phantom_assassin",
        "npc_dota_hero_life_stealer", "npc_dota_hero_skeleton_king", "npc_dota_hero_ursa",
        "npc_dota_hero_medusa", "npc_dota_hero_faceless_void", "npc_dota_hero_gyrocopter",
        "npc_dota_hero_dragon_knight", "npc_dota_hero_weaver", "npc_dota_hero_bloodseeker",
        "npc_dota_hero_troll_warlord", "npc_dota_hero_alchemist", "npc_dota_hero_slark",
    },
    [2] = {
        "npc_dota_hero_lina", "npc_dota_hero_queenofpain", "npc_dota_hero_nevermore",
        "npc_dota_hero_leshrac", "npc_dota_hero_zuus", "npc_dota_hero_dragon_knight",
        "npc_dota_hero_viper", "npc_dota_hero_sniper", "npc_dota_hero_death_prophet",
        "npc_dota_hero_necrolyte", "npc_dota_hero_obsidian_destroyer", "npc_dota_hero_puck",
        "npc_dota_hero_storm_spirit", "npc_dota_hero_void_spirit", "npc_dota_hero_kunkka",
        "npc_dota_hero_huskar", "npc_dota_hero_windrunner", "npc_dota_hero_razor",
        "npc_dota_hero_bex",
    },
    [3] = {
        "npc_dota_hero_axe", "npc_dota_hero_centaur", "npc_dota_hero_tidehunter",
        "npc_dota_hero_slardar", "npc_dota_hero_mars", "npc_dota_hero_legion_commander",
        "npc_dota_hero_bristleback", "npc_dota_hero_sand_king", "npc_dota_hero_abyssal_underlord",
        "npc_dota_hero_night_stalker", "npc_dota_hero_primal_beast", "npc_dota_hero_dawnbreaker",
        "npc_dota_hero_doom_bringer", "npc_dota_hero_necrolyte", "npc_dota_hero_abaddon",
        "npc_dota_hero_razor", "npc_dota_hero_viper", "npc_dota_hero_earthshaker",
        "npc_dota_hero_magnataur", "npc_dota_hero_enigma",
    },
    [4] = {
        "npc_dota_hero_lion", "npc_dota_hero_shadow_shaman", "npc_dota_hero_skywrath_mage",
        "npc_dota_hero_spirit_breaker", "npc_dota_hero_tusk", "npc_dota_hero_earthshaker",
        "npc_dota_hero_snapfire", "npc_dota_hero_hoodwink", "npc_dota_hero_mirana",
        "npc_dota_hero_nyx_assassin", "npc_dota_hero_rattletrap", "npc_dota_hero_tiny",
        "npc_dota_hero_vengefulspirit", "npc_dota_hero_bounty_hunter", "npc_dota_hero_grimstroke",
        "npc_dota_hero_pugna", "npc_dota_hero_marci", "npc_dota_hero_dark_willow",
        "npc_dota_hero_bex",
    },
    [5] = {
        "npc_dota_hero_crystal_maiden", "npc_dota_hero_jakiro", "npc_dota_hero_lich",
        "npc_dota_hero_witch_doctor", "npc_dota_hero_ogre_magi", "npc_dota_hero_warlock",
        "npc_dota_hero_undying", "npc_dota_hero_dazzle", "npc_dota_hero_disruptor",
        "npc_dota_hero_ancient_apparition", "npc_dota_hero_silencer", "npc_dota_hero_bane",
        "npc_dota_hero_treant", "npc_dota_hero_omniknight", "npc_dota_hero_vengefulspirit",
        "npc_dota_hero_winter_wyvern", "npc_dota_hero_shadow_demon", "npc_dota_hero_oracle",
        "npc_dota_hero_bex",
    },
}

local DEFAULT_ENTRY = {
    roles  = { 50, 50, 50, 50, 50 },
    ranged = false,
    attr   = "all",
    build  = "brawler_offlane",
    tags   = {},
}

function H.GetHeroData(heroName)
    if not heroName then return DEFAULT_ENTRY end
    return H.HEROES[heroName] or DEFAULT_ENTRY
end

function H.GetRoleScore(heroName, role)
    local data = H.GetHeroData(heroName)
    return (data.roles and data.roles[role]) or 30
end

function H.HasTag(heroName, tag)
    local data = H.GetHeroData(heroName)
    return data.tags and data.tags[tag] == true
end

function H.GetBuildArchetype(heroName)
    local data = H.GetHeroData(heroName)
    return data.build or "brawler_offlane"
end

return H
