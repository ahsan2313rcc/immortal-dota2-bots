--------------------------------------------------------------------------------
-- OpenSF Master Config: 1v1 Standard Rules + Auto-Detected 5v5 Multi-Hero Mode
-- Standalone Local-Lua Shadow Fiend Bot (Zero external dependencies)
--------------------------------------------------------------------------------

local C = {}

-- Mode & Standard 1v1 SF Rules:
--   STRICT_1V1_RULES = true  -> In 1v1 lobbies: NO jungling, NO runes, NO Bottle, NO Raindrops, NO Soul Ring.
--   FORCE_5V5_MODE   = false -> Auto-detects 5v5 multi-hero lobbies (>1 player on either team) and unlocks
--                               full 5v5 warding, runes, jungle flash-farm/stacking, Bottle, & teamfight combos!
--   ALLOW_1V1_MID_WARD = true -> Places free (0g) mid high-ground Observer Ward for uphill vision in 1v1!
C.STRICT_1V1_RULES   = true
C.FORCE_5V5_MODE     = false
C.ALLOW_1V1_MID_WARD = true
C.ALLOW_RUNES        = not C.STRICT_1V1_RULES
C.ALLOW_BOTTLE       = not C.STRICT_1V1_RULES
C.ALLOW_RAINDROPS    = not C.STRICT_1V1_RULES
C.ALLOW_SOUL_RING    = not C.STRICT_1V1_RULES
C.ALLOW_JUNGLING     = false -- Forbidden in 1v1; automatically unlocked in 5v5 multi-hero mode!

-- Shadow Fiend Exact Frame & Combat Constants (Patch 7.36 - 7.42a)
C.HERO_NAME          = "npc_dota_hero_nevermore"
C.ATTACK_RANGE       = 500
C.PROJECTILE_SPEED   = 1200
C.BASE_ATTACK_POINT  = 0.50
C.RAZE_CAST_POINT    = 0.55
C.RAZE_RADIUS        = 250
C.RAZE_DIST          = { [1] = 200, [2] = 450, [3] = 700 }
C.RAZE_NAMES         = { [1] = "nevermore_shadowraze1", [2] = "nevermore_shadowraze2", [3] = "nevermore_shadowraze3" }
C.RAZE_BASE_DMG      = { [1] = 90,  [2] = 160, [3] = 230, [4] = 300 }
C.RAZE_STACK_BONUS   = { [1] = 50,  [2] = 60,  [3] = 70,  [4] = 80  }
C.RAZE_MANA_COST     = { [1] = 75,  [2] = 80,  [3] = 85,  [4] = 90  }
C.REQUIEM_CAST_POINT = 1.67
C.EULS_DURATION      = 2.50
C.AGGRO_COOLDOWN     = 3.05
C.AGGRO_RADIUS       = 500

local RAD = TEAM_RADIANT or 2
local DIR = TEAM_DIRE or 3

-- Mid-Lane & Macro Map Geometry
C.MID_RIVER_CENTER = Vector(-420, -340, 0)
C.ROSHAN_LOC       = Vector(-2450, 1800, 0)

C.FOUNTAIN = {
    [RAD] = Vector(-7000, -6500, 384),
    [DIR] = Vector( 6900,  6400, 384),
}

C.ANCIENT = {
    [RAD] = Vector(-5800, -5300, 256),
    [DIR] = Vector( 5550,  5050, 256),
}

C.MID_T1 = {
    [RAD] = Vector(-1544, -1408, 128),
    [DIR] = Vector(  524,   652, 128),
}

C.MID_T2 = {
    [RAD] = Vector(-3559, -2783, 128),
    [DIR] = Vector( 2493,  2119, 128),
}

C.MID_T3 = {
    [RAD] = Vector(-4647, -4141, 256),
    [DIR] = Vector( 4277,  3759, 256),
}

-- Ideal High-Ground Stand Positions (just behind our ramp edge for 25% uphill miss abuse!)
C.HIGH_GROUND_ANCHOR = {
    [RAD] = Vector(-980, -860, 128),
    [DIR] = Vector( 120,  220, 128),
}

-- Safe Healing Salve Retreat Positions (outside enemy Far Raze reach while staying in XP vicinity)
C.SAFE_SALVE_SPOT = {
    [RAD] = Vector(-2050, -1950, 128),
    [DIR] = Vector( 1100,  1200, 128),
}

-- Level-1 Creep Block Staging & Stop-Block Points
C.BLOCK_START = {
    [RAD] = Vector(-4350, -3850, 128),
    [DIR] = Vector( 3950,  3450, 128),
}
C.BLOCK_STOP_DIST_TO_T1 = 220

--------------------------------------------------------------------------------
-- Warding Geometry (1v1 Mid Uphill Vision + 5v5 River / Rosh / Triangle / Base)
--------------------------------------------------------------------------------
-- Enemy mid high-ground uphill ward (gives unobstructed vision over enemy ramp for CS, Denies & Razes!)
C.MID_UPHILL_WARD = {
    [RAD] = Vector(  160,   270, 128), -- Radiant places on Dire mid ramp edge (outside T1 true sight!)
    [DIR] = Vector( -990,  -870, 128), -- Dire places on Radiant mid ramp edge (outside T1 true sight!)
}

-- Sentry deward spots to clear opponent's mid high-ground ward
C.MID_DEWARD_SENTRY = {
    [RAD] = Vector( -920,  -820, 128),
    [DIR] = Vector(  110,   210, 128),
}

-- 5v5 River / Rune Gank-Protection Observer Spots
C.RIVER_WARDS = {
    [RAD] = {
        Vector(-1850,  1050, 256), -- Top rune / Dire mid gank corridor
        Vector(  950, -1900, 256), -- Bot rune / Radiant jungle entrance
    },
    [DIR] = {
        Vector( 1050, -1850, 256), -- Bot rune / Radiant mid gank corridor
        Vector(-1900,  1100, 256), -- Top rune / Dire jungle entrance
    },
}

-- 5v5 Offensive Mid-Game / Push / Enemy Triangle Wards
C.OFFENSIVE_WARDS = {
    [RAD] = {
        Vector( 1250,  1950, 256), -- Dire mid T2 / top jungle cliff
        Vector( 2450,   350, 256), -- Dire triangle high-ground eye
    },
    [DIR] = {
        Vector(-2300, -1450, 256), -- Radiant mid T2 / bot jungle cliff
        Vector(-3100,   250, 256), -- Radiant triangle high-ground eye
    },
}

-- 5v5 Roshan / Mid-River Control Ward
C.ROSHAN_WARD = Vector(-1700, 1450, 256)

-- 5v5 Defensive High-Ground / Jungle Entrance Wards (when behind)
C.DEFENSIVE_WARDS = {
    [RAD] = {
        Vector(-2950, -2100, 256), -- Radiant mid T2 defense cliff
        Vector(-3900, -3350, 256), -- Radiant base approach
    },
    [DIR] = {
        Vector( 2100,  1750, 256), -- Dire mid T2 defense cliff
        Vector( 3400,  2950, 256), -- Dire base approach
    },
}

--------------------------------------------------------------------------------
-- 5v5 River Runes & Mid-Adjacent Neutral Camps (Flash-Farm & :53 Stacking)
--------------------------------------------------------------------------------
C.RUNE_SPOTS = {
    TOP = Vector(-1640,  1110, 0),
    BOT = Vector( 1180, -1220, 0),
}

C.MID_JUNGLE_CAMPS = {
    [RAD] = {
        { camp = Vector(-1820, -2620, 128), pull = Vector(-2450, -2000, 128), stackSec = 54.0 }, -- Mid small/med camp
        { camp = Vector( -780, -3280, 128), pull = Vector(-1450, -2800, 128), stackSec = 54.0 }, -- Mid large camp
        { camp = Vector(-3750,  -850, 128), pull = Vector(-3100,  -400, 128), stackSec = 53.5 }, -- Triangle ancients/med
    },
    [DIR] = {
        { camp = Vector( 1280,  2280, 128), pull = Vector( 1950,  1750, 128), stackSec = 54.0 }, -- Mid small/med camp
        { camp = Vector( -240,  2980, 128), pull = Vector(  450,  2450, 128), stackSec = 54.0 }, -- Mid large camp
        { camp = Vector( 3100,   420, 128), pull = Vector( 2500,  -150, 128), stackSec = 53.5 }, -- Triangle ancients/med
    },
}

--------------------------------------------------------------------------------
-- Reactive Enemy Lineup Classification Sets (for Adaptive Counter-Itemization & Combos)
--------------------------------------------------------------------------------
C.INVIS_HEROES = {
    npc_dota_hero_riki = true,
    npc_dota_hero_bounty_hunter = true,
    npc_dota_hero_clinkz = true,
    npc_dota_hero_nyx_assassin = true,
    npc_dota_hero_weaver = true,
    npc_dota_hero_mirana = true,
    npc_dota_hero_invoker = true,
    npc_dota_hero_sand_king = true,
    npc_dota_hero_templar_assassin = true,
}

C.PASSIVE_BREAK_HEROES = {
    npc_dota_hero_bristleback = true,
    npc_dota_hero_phantom_assassin = true,
    npc_dota_hero_huskar = true,
    npc_dota_hero_spectre = true,
    npc_dota_hero_tidehunter = true,
    npc_dota_hero_dragon_knight = true,
    npc_dota_hero_shredder = true, -- Timbersaw
    npc_dota_hero_viper = true,
    npc_dota_hero_mars = true,
    npc_dota_hero_enchantress = true,
}

C.EVASION_HEROES = {
    npc_dota_hero_phantom_assassin = true,
    npc_dota_hero_windrunner = true,
    npc_dota_hero_brewmaster = true,
    npc_dota_hero_arc_warden = true,
    npc_dota_hero_troll_warlord = true,
}

C.LINKEN_THREAT_HEROES = {
    npc_dota_hero_doom_bringer = true,
    npc_dota_hero_bane = true,
    npc_dota_hero_batrider = true,
    npc_dota_hero_legion_commander = true,
    npc_dota_hero_beastmaster = true,
    npc_dota_hero_spirit_breaker = true,
    npc_dota_hero_bloodseeker = true,
    npc_dota_hero_pudge = true,
}

C.SILENCE_ROOT_HEROES = {
    npc_dota_hero_silencer = true,
    npc_dota_hero_death_prophet = true,
    npc_dota_hero_skywrath_mage = true,
    npc_dota_hero_drow_ranger = true,
    npc_dota_hero_puck = true,
    npc_dota_hero_storm_spirit = true,
    npc_dota_hero_ember_spirit = true,
    npc_dota_hero_treant = true,
    npc_dota_hero_crystal_maiden = true,
    npc_dota_hero_underlord = true,
    npc_dota_hero_rod_of_atos = true,
}

C.MELEE_DIVER_HEROES = {
    npc_dota_hero_ursa = true,
    npc_dota_hero_phantom_assassin = true,
    npc_dota_hero_sven = true,
    npc_dota_hero_life_stealer = true,
    npc_dota_hero_juggernaut = true,
    npc_dota_hero_troll_warlord = true,
    npc_dota_hero_slark = true,
    npc_dota_hero_riki = true,
    npc_dota_hero_marci = true,
    npc_dota_hero_axe = true,
    npc_dota_hero_spirit_breaker = true,
    npc_dota_hero_lycan = true,
    npc_dota_hero_monkey_king = true,
}

-- Full Level 1..25 Skill & Talent Order (supports both 1v1 and 5v5 late-game scaling!)
C.SKILL_ORDER = {
    "nevermore_necromastery",           -- Lv 1
    "nevermore_shadowraze1",            -- Lv 2
    "nevermore_shadowraze1",            -- Lv 3
    "nevermore_necromastery",           -- Lv 4
    "nevermore_shadowraze1",            -- Lv 5 (Lv3 Raze spike!)
    "nevermore_requiem",                -- Lv 6
    "nevermore_shadowraze1",            -- Lv 7 (Max Raze!)
    "nevermore_dark_lord",              -- Lv 8
    "nevermore_necromastery",           -- Lv 9
    "special_bonus_unique_nevermore_3", -- Lv 10 Talent (+Raze stack dmg / AS)
    "nevermore_frenzy",                 -- Lv 11 (Feast of Souls if available)
    "nevermore_requiem",                -- Lv 12
    "nevermore_dark_lord",              -- Lv 13
    "nevermore_dark_lord",              -- Lv 14
    "special_bonus_unique_nevermore_1", -- Lv 15 Talent (Presence affects buildings!)
    "nevermore_dark_lord",              -- Lv 16
    "nevermore_necromastery",           -- Lv 17
    "nevermore_requiem",                -- Lv 18
    "nevermore_frenzy",                 -- Lv 19
    "special_bonus_unique_nevermore_2", -- Lv 20 Talent (+Raze dmg / +damage per soul)
    "nevermore_frenzy",                 -- Lv 21
    "nevermore_frenzy",                 -- Lv 22
    "special_bonus_unique_nevermore_5", -- Lv 25 Talent (-Cooldown / Presence armor!)
}

return C
