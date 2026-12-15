--------------------------------------------------------------------------------
-- OpenSF 1v1: Configuration, Standard 1v1 Rules & Mid-Lane Geometry
-- Standalone Local-Lua 1v1 Shadow Fiend Bot (Zero external dependencies)
--------------------------------------------------------------------------------

local C = {}

-- Standard 1v1 SF Tournament Rules (default: true)
--   true  = Strict 1v1 SF rules: NO jungling, NO runes, NO Bottle, NO Infused Raindrops, NO Soul Ring
--   false = TI7 OpenAI 1v1 rules: allows Bottle + River Runes + Infused Raindrops (still NO jungling)
C.STRICT_1V1_RULES = true
C.ALLOW_RUNES      = not C.STRICT_1V1_RULES
C.ALLOW_BOTTLE     = not C.STRICT_1V1_RULES
C.ALLOW_RAINDROPS  = not C.STRICT_1V1_RULES
C.ALLOW_SOUL_RING  = not C.STRICT_1V1_RULES
C.ALLOW_JUNGLING   = false -- Always forbidden in 1v1 mid!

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

-- Mid-Lane Geometry (Radiant = Bottom-Left -> Dire = Top-Right)
C.MID_RIVER_CENTER = Vector(-420, -340, 0)

C.FOUNTAIN = {
    [TEAM_RADIANT or 2] = Vector(-7000, -6500, 384),
    [TEAM_DIRE    or 3] = Vector( 6900,  6400, 384),
}

C.MID_T1 = {
    [TEAM_RADIANT or 2] = Vector(-1544, -1408, 128),
    [TEAM_DIRE    or 3] = Vector(  524,   652, 128),
}

-- Ideal High-Ground Stand Positions (just behind our ramp edge for 25% uphill miss abuse!)
C.HIGH_GROUND_ANCHOR = {
    [TEAM_RADIANT or 2] = Vector(-980, -860, 128),
    [TEAM_DIRE    or 3] = Vector( 120,  220, 128),
}

-- Safe Healing Salve Retreat Positions (outside enemy Far Raze reach while staying in XP vicinity)
C.SAFE_SALVE_SPOT = {
    [TEAM_RADIANT or 2] = Vector(-2050, -1950, 128),
    [TEAM_DIRE    or 3] = Vector( 1100,  1200, 128),
}

-- Level-1 Creep Block Staging & Stop-Block Points
C.BLOCK_START = {
    [TEAM_RADIANT or 2] = Vector(-4350, -3850, 128),
    [TEAM_DIRE    or 3] = Vector( 3950,  3450, 128),
}

-- Stop blocking before pulling creeps under our own T1 tower!
C.BLOCK_STOP_DIST_TO_T1 = 220

-- Optimal 1v1 SF Skill & Talent Order (Levels 1..18)
-- Lv1 Necromastery (or Raze if innate), Lv2-3 Raze, Lv4 Necromastery/Dark Lord, Lv5 Raze (Lv3!),
-- Lv6 Requiem, Lv7 Max Raze, Lv8-9 Presence of the Dark Lord (melts enemy SF & Mid T1!),
-- Lv10 Talent (+Raze stack dmg / AS), Lv11 Feast of Souls, Lv12 Requiem, Lv15 Talent (Presence affects buildings!)
C.SKILL_ORDER = {
    "nevermore_necromastery",
    "nevermore_shadowraze1",
    "nevermore_shadowraze1",
    "nevermore_necromastery",
    "nevermore_shadowraze1",
    "nevermore_requiem",
    "nevermore_shadowraze1",
    "nevermore_dark_lord",
    "nevermore_necromastery",
    "special_bonus_unique_nevermore_3",
    "nevermore_frenzy",
    "nevermore_requiem",
    "nevermore_dark_lord",
    "nevermore_dark_lord",
    "special_bonus_unique_nevermore_1",
    "nevermore_dark_lord",
    "nevermore_necromastery",
    "nevermore_requiem",
}

return C
