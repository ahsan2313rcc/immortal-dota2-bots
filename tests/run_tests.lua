--------------------------------------------------------------------------------
-- ImmortalAI Automated Unit & Full-Match Simulation Test Suite (LuaJIT 2.1)
--------------------------------------------------------------------------------

local Mock = require("tests.mock_dota_api")
Mock.InstallGlobals()

local passed, failed = 0, 0

local function assertTrue(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("  [FAIL] " .. tostring(msg) .. "\n")
    end
end

local function assertEq(actual, expected, msg)
    if actual == expected then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write(string.format("  [FAIL] %s (expected=%s, actual=%s)\n",
            tostring(msg), tostring(expected), tostring(actual)))
    end
end

local function section(name)
    print("\n=== " .. name .. " ===")
end

--------------------------------------------------------------------------------
-- TEST 1: Bytecode / Syntax Compilation of ALL Bot Lua Files
--------------------------------------------------------------------------------
section("1. Syntax & Module Load Verification")

local botFiles = {
    "core/constants.lua",
    "core/utils.lua",
    "core/map_data.lua",
    "data/hero_db.lua",
    "core/roles.lua",
    "core/team_brain.lua",
    "core/combo_coordinator.lua",
    "core/item_builds.lua",
    "core/courier_manager.lua",
    "core/skill_builds.lua",
    "core/item_usage.lua",
    "core/ability_engine.lua",
    "core/mode_push.lua",
    "core/mode_defend.lua",
    "heroes/hero_overrides.lua",
    "hero_selection.lua",
    "team_desires.lua",
    "item_purchase_generic.lua",
    "ability_item_usage_generic.lua",
    "mode_laning_generic.lua",
    "mode_attack_generic.lua",
    "mode_retreat_generic.lua",
    "mode_farm_generic.lua",
    "mode_push_tower_top_generic.lua",
    "mode_push_tower_mid_generic.lua",
    "mode_push_tower_bot_generic.lua",
    "mode_defend_tower_top_generic.lua",
    "mode_defend_tower_mid_generic.lua",
    "mode_defend_tower_bot_generic.lua",
    "mode_roshan_generic.lua",
    "mode_rune_generic.lua",
    "mode_roam_generic.lua",
    "mode_ward_generic.lua",
    "mode_secret_shop_generic.lua",
    "bot_generic.lua",
}

for _, rel in ipairs(botFiles) do
    local path = Mock.SCRIPT_DIR .. "/" .. rel
    local chunk, err = loadfile(path)
    assertTrue(chunk ~= nil, "Compile " .. rel .. ": " .. tostring(err))
end
print("  Verified " .. #botFiles .. " Lua files compile cleanly under LuaJIT 2.1")

--------------------------------------------------------------------------------
-- TEST 2: Hero Database Coverage (120+ Heroes) & Balanced 5v5 Drafting
--------------------------------------------------------------------------------
section("2. Hero Database & Balanced 5v5 Drafting")

local H = require(GetScriptDirectory() .. "/data/hero_db")
local R = require(GetScriptDirectory() .. "/core/roles")

local heroCount = 0
for name, data in pairs(H.HEROES) do
    heroCount = heroCount + 1
    assertTrue(#data.roles == 5, "Hero " .. name .. " has 5 role scores")
    assertTrue(data.build ~= nil, "Hero " .. name .. " has build archetype")
end
assertTrue(heroCount >= 120, "Hero database covers >= 120 heroes (found " .. heroCount .. ")")

dofile(Mock.SCRIPT_DIR .. "/hero_selection.lua")
Mock.world.gameTime = -75
for team = TEAM_RADIANT, TEAM_DIRE do
    Mock.world.currentTeam = team
    for step = 1, 6 do
        Mock.world.gameTime = Mock.world.gameTime + 0.7
        Think()
    end
end

local seenHeroes = {}
local uniqueCount = 0
for pid = 0, 9 do
    local hn = GetSelectedHeroName(pid)
    assertTrue(hn ~= "" and H.HEROES[hn] ~= nil, "Player " .. pid .. " picked valid hero: " .. tostring(hn))
    if not seenHeroes[hn] then
        seenHeroes[hn] = true
        uniqueCount = uniqueCount + 1
    end
end
assertEq(uniqueCount, 10, "All 10 drafted heroes are unique")

-- Verify deterministic Pos 1-5 uniqueness & 1-indexed lane assignments
Mock.world.currentTeam = TEAM_RADIANT
local radiantRoles = R.ComputeTeamRoles(TEAM_RADIANT)
local roleSet = {}
for pid = 0, 4 do roleSet[radiantRoles[pid]] = true end
for r = 1, 5 do assertTrue(roleSet[r], "Radiant has unique Pos " .. r) end

local laneMap = UpdateLaneAssignments()
assertTrue(laneMap[0] == nil and laneMap[1] ~= nil and laneMap[5] ~= nil, "UpdateLaneAssignments returns 1-indexed [1..5] slots")
print("  Drafted 10 unique heroes across balanced Pos 1-5 roles (DB size: " .. heroCount .. ")")

--------------------------------------------------------------------------------
-- TEST 3: Adaptive Counter-Itemization & Native Recipe Expansion
--------------------------------------------------------------------------------
section("3. Adaptive Counter-Itemization & Shop Purchasing")

-- Force Dire lineup with PA (evasion), Huskar + Alchemist (high regen), Riki (invis)
Mock.world.selectedHeroes = {
    [0] = "npc_dota_hero_juggernaut",
    [1] = "npc_dota_hero_lina",
    [2] = "npc_dota_hero_axe",
    [3] = "npc_dota_hero_lion",
    [4] = "npc_dota_hero_crystal_maiden",
    [5] = "npc_dota_hero_phantom_assassin",
    [6] = "npc_dota_hero_huskar",
    [7] = "npc_dota_hero_alchemist",
    [8] = "npc_dota_hero_riki",
    [9] = "npc_dota_hero_zuus",
}

local IB = require(GetScriptDirectory() .. "/core/item_builds")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local jugg = Mock.NewUnit({ name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, gold = 3000 })
local cm   = Mock.NewUnit({ name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, gold = 500 })
Mock.world.heroes = { jugg, cm }
Mock.world.currentBot = jugg
Mock.world.currentTeam = TEAM_RADIANT
Mock.world.gameTime = 50 -- force threat refresh

local juggBuild = IB.GenerateTargetBuild(jugg)
local hasMKB, hasSkadi = false, false
for _, it in ipairs(juggBuild) do
    if it == "item_monkey_king_bar" then hasMKB = true end
    if it == "item_skadi" then hasSkadi = true end
end
assertTrue(hasMKB, "Carry automatically adapts Monkey King Bar vs Phantom Assassin")
assertTrue(hasSkadi, "Carry automatically adapts Eye of Skadi vs Huskar+Alchemist")

-- Test recursive recipe resolution (buy components before recipe!)
local owned = { item_magic_stick = 1, item_branches = 2 }
local nextComp = IB.GetNextComponentForTarget(jugg, "item_magic_wand", owned)
assertEq(nextComp, "item_recipe_magic_wand", "Buys Magic Wand recipe last after owning Stick + 2 Branches")

-- Test Support Dust & Free Observer Ward buying vs Riki
dofile(Mock.SCRIPT_DIR .. "/item_purchase_generic.lua")
Mock.world.dotaTime = 300
Mock.world.currentBot = cm
ItemPurchaseThink()
Mock.world.gameTime = 52
ItemPurchaseThink()
Mock.world.gameTime = 54
ItemPurchaseThink()
local boughtObs, boughtDust = false, false
for _, act in ipairs(cm._actions) do
    if act.kind == "purchase" and act.a == "item_ward_observer" then boughtObs = true end
    if act.kind == "purchase" and act.a == "item_dust" then boughtDust = true end
end
assertTrue(boughtObs, "Pos 5 automatically buys free Observer Wards")
assertTrue(boughtDust, "Pos 5 automatically buys Dust of Appearance vs invisible Riki")

--------------------------------------------------------------------------------
-- TEST 4: Frame-Accurate Last-Hitting, Ranged Priority & Tower Aggro Drop
--------------------------------------------------------------------------------
section("4. Laning Engine: Projectile-Predicted CS & Tower Aggro Drop")

dofile(Mock.SCRIPT_DIR .. "/mode_laning_generic.lua")
Mock.world.dotaTime = 180
Mock.world.gameTime = 200

local midBot = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1,
    loc = Vector(-200, -200, 128), attackDmg = 68, attackRange = 650,
    attackPoint = 0.4, projSpeed = 1000, lane = LANE_MID,
})
local meleeCreep = Mock.NewUnit({
    name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false,
    loc = Vector(100, 100, 128), hp = 58, maxHp = 550, armor = 2, attackRange = 100,
})
local rangedCreep = Mock.NewUnit({
    name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false,
    loc = Vector(180, 180, 128), hp = 78, maxHp = 300, armor = 0, attackRange = 500,
    -- Incoming allied ranged creep projectile deals ~24 dmg -> drops ranged creep to ~54 HP (lethal!)
    projectiles = {{
        is_attack = true,
        location = Vector(50, 50, 128),
        caster = Mock.NewUnit({ team = TEAM_RADIANT, isHero = false, attackDmg = 24, projSpeed = 900 }),
    }},
})
Mock.world.heroes = { midBot }
Mock.world.creeps = { meleeCreep, rangedCreep }
Mock.world.towers = {}
Mock.world.currentBot = midBot

Think()
assertTrue(#midBot._actions > 0 and midBot._actions[#midBot._actions].kind == "attack"
    and midBot._actions[#midBot._actions].a == rangedCreep,
    "Prioritizes projectile-predicted lethal Ranged Creep over Melee Creep")

-- Tower Aggro Shedding Test
local enemyTower = Mock.NewUnit({
    name = "npc_dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, isTower = true,
    loc = Vector(400, 400, 128), attackTarget = midBot,
})
local allyCreep = Mock.NewUnit({
    name = "npc_dota_creep_goodguys_melee", team = TEAM_RADIANT, isHero = false,
    loc = Vector(200, 200, 128), hp = 450, maxHp = 550,
})
midBot._loc = Vector(100, 100, 128)
midBot._timeSinceTowerDmg = 0.5
Mock.world.towers[TEAM_DIRE] = { [TOWER_MID_1] = enemyTower }
Mock.world.creeps = { allyCreep, meleeCreep }

Think()
assertTrue(midBot._actions[#midBot._actions].kind == "attack"
    and midBot._actions[#midBot._actions].a == allyCreep,
    "Immediately A-clicks allied creep to drop enemy tower aggro")

--------------------------------------------------------------------------------
-- TEST 5: Combat Ability Engine, Chain-Stun Discipline, Hero Overrides & Items
--------------------------------------------------------------------------------
section("5. Ability Engine, Chain-Stun Discipline & Clutch Active Items")

local AE = require(GetScriptDirectory() .. "/core/ability_engine")
local IU = require(GetScriptDirectory() .. "/core/item_usage")

-- Test A: Axe Culling Blade exact threshold execute
local axe = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "axe_berserkers_call", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, specials = { radius = 300 } }),
        Mock.NewAbility({ name = "axe_culling_blade", behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET, isUltimate = true, damage = 325, specials = { damage = 325 } }),
    },
})
local lowEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 6,
    loc = Vector(180, 0, 128), hp = 260, maxHp = 1200,
})
Mock.world.heroes = { axe, lowEnemy }
Mock.world.currentBot = axe
assertTrue(AE.Think(axe), "Axe executes hero override")
assertEq(axe._actions[#axe._actions].a, "axe_culling_blade", "Axe executes low-HP Sniper with Culling Blade")

-- Test B: Chain-Stun Discipline (do NOT overlap stun while enemy still stunned for 1.8s!)
local lion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "lion_impale", behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET, castRange = 650, damage = 180, specials = { stun_duration = 2.0 } }),
        Mock.NewAbility({ name = "lion_voodoo", behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET, castRange = 575, damage = 0, specials = { duration = 2.5 } }),
    },
})
local alreadyStunnedEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_DIRE, pid = 5,
    loc = Vector(300, 0, 128), hp = 1400, maxHp = 1800,
    stunned = true,
    modifiers = {{ name = "modifier_stunned", rem = 1.8 }},
})
Mock.world.heroes = { lion, alreadyStunnedEnemy }
Mock.world.currentBot = lion
assertTrue(not AE.Think(lion), "Chain-stun discipline holds Hex/Spike while target has 1.8s stun remaining")

-- Stun drops to 0.45s remaining -> Lion pre-casts traveling Earth Spike (0.30s cast + travel)!
alreadyStunnedEnemy._modifiers = {{ name = "modifier_stunned", rem = 0.45 }}
assertTrue(AE.Think(lion), "Lion pre-casts traveling Earth Spike when remaining stun matches cast+travel")
assertEq(lion._actions[#lion._actions].a, "lion_impale", "Lion pre-casts Earth Spike for frame-tight arrival")

-- Reset ledger and test instant Hex at 0.18s remaining (Earth Spike on cooldown)
local CC_t5 = require(GetScriptDirectory() .. "/core/combo_coordinator")
CC_t5.ResetForTest()
lion._abilities[1]._cooldownReady = false
alreadyStunnedEnemy._modifiers = {{ name = "modifier_stunned", rem = 0.18 }}
assertTrue(AE.Think(lion), "Lion chains instant Hex when remaining stun <= 0.23s")
assertEq(lion._actions[#lion._actions].a, "lion_voodoo", "Lion casts instant Hex to chain-stun with zero waste")

-- Test C: Clutch Magic Wand + Dust vs Invisible Enemy
local carry = Mock.NewUnit({
    name = "npc_dota_hero_drow_ranger", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), hp = 210, maxHp = 1200, timeSinceHeroDmg = 0.5,
    mode = BOT_MODE_RETREAT,
    items = {
        [0] = Mock.NewAbility({ name = "item_magic_wand", isItem = true, charges = 12 }),
        [1] = Mock.NewAbility({ name = "item_dust", isItem = true, charges = 2 }),
    },
})
local invisRiki = Mock.NewUnit({
    name = "npc_dota_hero_riki", team = TEAM_DIRE, pid = 8,
    loc = Vector(400, 0, 128), invisible = true,
})
Mock.world.heroes = { carry, invisRiki }
Mock.world.currentBot = carry
assertTrue(IU.Think(carry), "Triggers clutch Magic Wand at low HP")
assertEq(carry._actions[#carry._actions].a, "item_magic_wand", "Pops Magic Wand first for survival")

carry._hp = 1000
carry._mode = BOT_MODE_ATTACK
carry._items[0]._cooldownReady = false
assertTrue(IU.Think(carry), "Triggers Dust against invisible enemy")
assertEq(carry._actions[#carry._actions].a, "item_dust", "Instantly pops Dust vs invisible Riki")

--------------------------------------------------------------------------------
-- TEST 6: Patch 7.41 Map Objectives (Roshan Day/Night, Tormentor, Wisdom, Buyback)
--------------------------------------------------------------------------------
section("6. Patch 7.41 Map Objectives, Courier Safety & Late-Game Buyback")

local M  = require(GetScriptDirectory() .. "/core/map_data")
local CM = require(GetScriptDirectory() .. "/core/courier_manager")

-- Day vs Night Roshan & Tormentor Patch 7.41 rules
Mock.world.dotaTime = 1200
Mock.world.timeOfDay = 0.50 -- Daytime
assertEq(M.GetRoshanLocation(), M.ROSHAN_PIT_BOT, "7.41 Daytime Roshan in Bottom River Pit")
assertEq(M.GetTormentorLocation(), M.TORMENTOR_BOT, "7.41 Daytime Tormentor in South-East Chasm")

Mock.world.timeOfDay = 0.05 -- Nighttime
assertEq(M.GetRoshanLocation(), M.ROSHAN_PIT_TOP, "7.41 Nighttime Roshan in Top River Pit")
assertEq(M.GetTormentorLocation(), M.TORMENTOR_TOP, "7.41 Nighttime Tormentor in North-West Chasm")

-- Courier emergency escape when enemy hero approaches!
local courier = Mock.NewUnit({
    name = "npc_dota_courier", team = TEAM_RADIANT, pid = 0, isHero = false,
    loc = Vector(0, 0, 128), courierState = COURIER_STATE_DELIVERING_ITEMS,
})
Mock.world.couriers = { courier }
Mock.world.heroes = { carry, invisRiki }
invisRiki._loc = Vector(300, 0, 128)
Mock.world.currentBot = carry
Mock.world.gameTime = 500
CM.Think(carry)
local returnedCourier = false
for _, act in ipairs(carry._actions) do
    if act.kind == "courier" and act.a == COURIER_ACTION_RETURN then returnedCourier = true end
end
assertTrue(returnedCourier, "Courier immediately bursts & retreats when enemy hero is within 850 range")

-- Late-game Buyback when Ancient is threatened!
Mock.world.dotaTime = 2100 -- 35:00
local radAncient = Mock.NewUnit({
    name = "dota_goodguys_fort", team = TEAM_RADIANT, isHero = false, isBuilding = true,
    loc = Vector(-5800, -5300, 256), hp = 2200, maxHp = 4500,
})
Mock.world.ancients[TEAM_RADIANT] = radAncient
local deadCarry = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, alive = false,
    hasBuyback = true, respawnTime = 55,
})
local siegingEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(-5200, -4900, 256),
})
Mock.world.heroes = { deadCarry, siegingEnemy }
assertTrue(TB.ShouldBuyback(deadCarry), "Triggers disciplined Buyback when Radiant Ancient is under attack at 35:00")

--------------------------------------------------------------------------------
-- TEST 7: Full Multi-Phase 10-Hero Simulation Stress Test (Zero Crashes!)
--------------------------------------------------------------------------------
section("7. Multi-Phase 10-Hero Full-Match Stress Simulation")

local modeFiles = {
    "mode_laning_generic.lua",
    "mode_attack_generic.lua",
    "mode_retreat_generic.lua",
    "mode_farm_generic.lua",
    "mode_push_tower_top_generic.lua",
    "mode_push_tower_mid_generic.lua",
    "mode_push_tower_bot_generic.lua",
    "mode_defend_tower_top_generic.lua",
    "mode_defend_tower_mid_generic.lua",
    "mode_defend_tower_bot_generic.lua",
    "mode_roshan_generic.lua",
    "mode_rune_generic.lua",
    "mode_roam_generic.lua",
    "mode_ward_generic.lua",
    "mode_secret_shop_generic.lua",
}

local loadedModes = {}
for _, mf in ipairs(modeFiles) do
    local env = setmetatable({}, { __index = _G })
    local fn = assert(loadfile(Mock.SCRIPT_DIR .. "/" .. mf))
    setfenv(fn, env)
    fn()
    table.insert(loadedModes, { name = mf, env = env })
end

dofile(Mock.SCRIPT_DIR .. "/team_desires.lua")
dofile(Mock.SCRIPT_DIR .. "/ability_item_usage_generic.lua")
dofile(Mock.SCRIPT_DIR .. "/bot_generic.lua")

-- Spawn full 10-hero roster
Mock.world.heroes = {}
for pid = 0, 9 do
    local team = (pid < 5) and TEAM_RADIANT or TEAM_DIRE
    local sign = (team == TEAM_RADIANT) and -1 or 1
    table.insert(Mock.world.heroes, Mock.NewUnit({
        name = Mock.world.selectedHeroes[pid],
        team = team,
        pid = pid,
        loc = Vector(sign * (1500 + pid * 200), sign * (1200 + pid * 150), 128),
        level = 12,
        abilityPoints = 1,
        gold = 2200,
        abilities = {
            Mock.NewAbility({ name = "spell_q", level = 2, behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET }),
            Mock.NewAbility({ name = "spell_w", level = 2, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
            Mock.NewAbility({ name = "spell_e", level = 1, isPassive = true }),
            Mock.NewAbility({ name = "spell_r", level = 1, isUltimate = true, behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
        },
        items = {
            [0] = Mock.NewAbility({ name = "item_tango", isItem = true, charges = 3 }),
            [1] = Mock.NewAbility({ name = "item_magic_wand", isItem = true, charges = 8 }),
            [15] = Mock.NewAbility({ name = "item_tpscroll", isItem = true, charges = 1 }),
        },
    }))
end

local simTimes = { -30, 120, 420, 900, 1500, 2200 }
local totalTicks = 0
for _, dt in ipairs(simTimes) do
    Mock.world.dotaTime = dt
    Mock.world.gameTime = dt + 90
    Mock.world.timeOfDay = (math.floor(math.max(0, dt) / 300) % 2 == 0) and 0.5 or 0.05

    -- Team Commander desires
    for _, team in ipairs({ TEAM_RADIANT, TEAM_DIRE }) do
        Mock.world.currentTeam = team
        Mock.world.currentBot = nil
        assertTrue(#UpdatePushLaneDesires() == 3, "Push desires valid at t=" .. dt)
        assertTrue(#UpdateDefendLaneDesires() == 3, "Defend desires valid at t=" .. dt)
        assertTrue(#UpdateFarmLaneDesires() == 3, "Farm desires valid at t=" .. dt)
        UpdateRoamDesire()
        UpdateRoshanDesire()
    end

    -- All 10 heroes arbitrate all 15 modes + abilities + items + leveling + shop + courier + minion!
    for _, hero in ipairs(Mock.world.heroes) do
        Mock.world.currentBot = hero
        local bestMode, bestDesire = nil, -1
        for _, m in ipairs(loadedModes) do
            local d = m.env.GetDesire()
            assertTrue(type(d) == "number" and d >= 0.0 and d <= 1.0,
                m.name .. " GetDesire() in [0,1] at t=" .. dt)
            if d > bestDesire then
                bestDesire = d
                bestMode = m
            end
        end
        if bestMode and bestMode.env.Think then
            bestMode.env.Think()
        end
        AbilityLevelUpThink()
        AbilityUsageThink()
        ItemPurchaseThink()
        CourierUsageThink()
        totalTicks = totalTicks + 1
    end

    -- Test MinionThink (Healing Ward + Illusion)
    Mock.world.currentBot = Mock.world.heroes[1]
    local hward = Mock.NewUnit({ name = "npc_dota_juggernaut_healing_ward", team = TEAM_RADIANT, isHero = false })
    local illu  = Mock.NewUnit({ name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, isIllusion = true })
    MinionThink(hward)
    MinionThink(illu)
    assertTrue(#hward._actions >= 1, "Healing Ward receives safe follow order at t=" .. dt)
end

print(string.format("  Completed %d full-bot simulation ticks across 6 match phases cleanly!", totalTicks))

--------------------------------------------------------------------------------
-- TEST 8: Bex & Bogg (128th Hero), Team Wombo-Combos, Chain-Stuns & Layering
--------------------------------------------------------------------------------
section("8. Bex & Bogg, Team Combos, Zero-Overlap Chain-Stuns & Ability/Item Layering")

local CC = require(GetScriptDirectory() .. "/core/combo_coordinator")
CC.ResetForTest()

-- 8A: Verify Bex & Bogg is hero #128 in hero_db with valid build & abilities
assertEq(heroCount, 128, "Hero database covers all 128 heroes including Bex & Bogg")
assertTrue(H.HEROES["npc_dota_hero_bex"] ~= nil, "Bex & Bogg (npc_dota_hero_bex) exists in hero_db")
assertTrue(H.HasTag("npc_dota_hero_bex", "madness"), "Bex & Bogg tagged with madness mechanic")

-- 8B: Bex & Bogg Engorge -> Force Staff Combo inside The Howling Mass
local bex = Mock.NewUnit({
    name = "npc_dota_hero_bex", team = TEAM_RADIANT, pid = 3,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    modifiers = {{ name = "modifier_bex_howling_mass", rem = 10.0 }},
    abilities = {
        Mock.NewAbility({ name = "bex_cosmic_horrors", behavior = DOTA_ABILITY_BEHAVIOR_POINT, cooldownReady = false }),
        Mock.NewAbility({ name = "bex_eldritch_grasp", behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET, cooldownReady = false }),
        Mock.NewAbility({ name = "bex_shriek", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, cooldownReady = false }),
        Mock.NewAbility({ name = "bex_howling_mass", isUltimate = true, cooldownReady = false }),
        Mock.NewAbility({ name = "bex_engorge", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
    },
    items = {
        [0] = Mock.NewAbility({ name = "item_force_staff", isItem = true }),
    },
})
local e1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(180, 0, 128) })
local e2 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 6, loc = Vector(220, 80, 128) })
Mock.world.heroes = { bex, e1, e2 }
Mock.world.currentBot = bex
Mock.world.gameTime = 600
assertTrue(AE.ThinkHeroCombo(bex), "Bex & Bogg triggers Engorge + Force Staff combo in Howling Mass")
assertEq(bex._actions[1].a, "bex_engorge", "Bex casts Engorge first")
assertEq(bex._actions[2].a, "item_force_staff", "Bex immediately queues Force Staff to drag swallowed enemies")

-- 8C: Abaddon Strong-Dispel Counter against Bex & Bogg Madness
local abaddon = Mock.NewUnit({
    name = "npc_dota_hero_abaddon", team = TEAM_RADIANT, pid = 2, loc = Vector(0, 0, 128),
    abilities = { Mock.NewAbility({ name = "abaddon_aphotic_shield", targetTeam = DOTA_UNIT_TARGET_TEAM_FRIENDLY }) },
})
local madAlly = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, loc = Vector(250, 0, 128),
    modifiers = {{ name = "modifier_bex_madness", rem = 2.5 }},
})
Mock.world.heroes = { abaddon, madAlly, e1 }
Mock.world.currentBot = abaddon
assertTrue(AE.ThinkHeroCombo(abaddon), "Abaddon reacts to ally afflicted by Bex Madness")
assertEq(abaddon._actions[1].a, "abaddon_aphotic_shield", "Abaddon strong-dispels Madness with Aphotic Shield")

-- 8D: Cross-Hero Zero-Overlap Chain-Stun (Sven in-flight Storm Hammer -> Lion holds Hex -> chains at expiry!)
CC.ResetForTest()
Mock.world.gameTime = 700
local sven = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "sven_storm_bolt", castRange = 600 }),
        Mock.NewAbility({ name = "sven_gods_strength", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, isUltimate = true }),
    },
})
local chainLion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4,
    loc = Vector(100, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "lion_voodoo", castRange = 575 }),
    },
})
local victim = Mock.NewUnit({ name = "npc_dota_hero_puck", team = TEAM_DIRE, pid = 6, loc = Vector(400, 0, 128), hp = 1200, maxHp = 1200 })
Mock.world.heroes = { sven, chainLion, victim }

Mock.world.currentBot = sven
assertTrue(AE.ThinkHeroCombo(sven), "Sven launches God's Strength -> Storm Hammer combo")
assertEq(sven._actions[1].a, "sven_gods_strength", "Sven pops God's Strength before throwing stun")
assertEq(sven._actions[2].a, "sven_storm_bolt", "Sven queues Storm Hammer")

-- Immediately after Sven fires Storm Hammer, Lion checks -> MUST HOLD Hex!
Mock.world.currentBot = chainLion
assertTrue(not AE.ThinkHeroCombo(chainLion), "Lion holds Hex while Sven's Storm Hammer stun is active/in-flight")

-- Advance clock to right before Sven's 1.8s + 0.65s stun expires -> Lion chains Hex cleanly!
Mock.world.gameTime = 702.35
assertTrue(AE.ThinkHeroCombo(chainLion), "Lion chains Hex right as Sven's Storm Hammer expires")
assertEq(chainLion._actions[1].a, "lion_voodoo", "Lion executes zero-overlap chain Hex")

-- 8E: Frame-1 Eul's Wake-Up Timing (Lina holds LSA at 1.8s remaining, casts LSA->Dragon Slave at 0.90s!)
CC.ResetForTest()
Mock.world.gameTime = 800
local lina = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "lina_dragon_slave", behavior = DOTA_ABILITY_BEHAVIOR_POINT, castRange = 1000 }),
        Mock.NewAbility({ name = "lina_light_strike_array", behavior = DOTA_ABILITY_BEHAVIOR_POINT, castRange = 625 }),
    },
})
local cycloned = Mock.NewUnit({
    name = "npc_dota_hero_qop", team = TEAM_DIRE, pid = 6, loc = Vector(350, 0, 128),
    invulnerable = true,
    modifiers = {{ name = "modifier_eul_cyclone", rem = 1.8 }},
})
Mock.world.heroes = { lina, cycloned }
Mock.world.currentBot = lina
assertTrue(not AE.ThinkHeroCombo(lina), "Lina holds Light Strike Array while cyclone has 1.8s left")

cycloned._modifiers = {{ name = "modifier_eul_cyclone", rem = 0.90 }}
assertTrue(AE.ThinkHeroCombo(lina), "Lina pre-casts LSA -> Dragon Slave at 0.90s cyclone remaining for frame-1 hit")
assertEq(lina._actions[1].a, "lina_light_strike_array", "Lina casts Light Strike Array first on wake-up")
assertEq(lina._actions[2].a, "lina_dragon_slave", "Lina queues Dragon Slave right behind LSA")

-- 8F: Team Wombo-Combo Sync + Anti-Grief Protection (Magnus BKB->Blink->RP->Shockwave->Skewer => CM Glimmer->Ult & Ally Eul's blocked!)
CC.ResetForTest()
Mock.world.gameTime = 900
local magnus = Mock.NewUnit({
    name = "npc_dota_hero_magnataur", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "magnataur_shockwave", behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
        Mock.NewAbility({ name = "magnataur_skewer", behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
        Mock.NewAbility({ name = "magnataur_reverse_polarity", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, isUltimate = true }),
    },
    items = {
        [0] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true }),
        [1] = Mock.NewAbility({ name = "item_blink", isItem = true }),
    },
})
local cmFollow = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4,
    loc = Vector(500, 0, 128), mode = BOT_MODE_LANING,
    abilities = {
        Mock.NewAbility({ name = "crystal_maiden_freezing_field", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, isUltimate = true }),
    },
    items = {
        [0] = Mock.NewAbility({ name = "item_glimmer_cape", isItem = true }),
        [1] = Mock.NewAbility({ name = "item_cyclone", isItem = true }),
    },
})
local rpVictim1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(850, 0, 128), channeling = true })
local rpVictim2 = Mock.NewUnit({ name = "npc_dota_hero_drow_ranger", team = TEAM_DIRE, pid = 6, loc = Vector(920, 40, 128) })
Mock.world.heroes = { magnus, cmFollow, rpVictim1, rpVictim2 }

Mock.world.currentBot = magnus
assertTrue(AE.ThinkHeroCombo(magnus), "Magnus fires full BKB->Blink->RP->Shockwave->Skewer initiation")
assertEq(magnus._actions[1].a, "item_black_king_bar", "Magnus pops BKB first")
assertEq(magnus._actions[2].a, "item_blink", "Magnus Blinks onto 2-hero cluster")
assertEq(magnus._actions[3].a, "magnataur_reverse_polarity", "Magnus casts Reverse Polarity")
assertEq(magnus._actions[4].a, "magnataur_shockwave", "Magnus queues Shockwave")
assertEq(magnus._actions[5].a, "magnataur_skewer", "Magnus queues Skewer back toward team")

-- Anti-grief check: Eul's MUST NOT cyclone an enemy locked in Magnus RP!
assertTrue(CC.IsProtectedAllyComboTarget(TEAM_RADIANT, rpVictim1), "RP target marked protected from grief-banishes")
Mock.world.currentBot = cmFollow
assertTrue(AE.ThinkHeroCombo(cmFollow), "Crystal Maiden immediately layers Glimmer -> Freezing Field onto Magnus RP!")
assertEq(cmFollow._actions[1].a, "item_glimmer_cape", "CM pops Glimmer Cape first")
assertEq(cmFollow._actions[2].a, "crystal_maiden_freezing_field", "CM queues Freezing Field onto RP epicenter")

-- 8G: Skywrath Atos -> Ancient Seal -> Concussive Shot -> Mystic Flare -> Arcane Bolt Layering
CC.ResetForTest()
local sky = Mock.NewUnit({
    name = "npc_dota_hero_skywrath_mage", team = TEAM_RADIANT, pid = 3,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "skywrath_mage_arcane_bolt" }),
        Mock.NewAbility({ name = "skywrath_mage_concussive_shot", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
        Mock.NewAbility({ name = "skywrath_mage_ancient_seal" }),
        Mock.NewAbility({ name = "skywrath_mage_mystic_flare", behavior = DOTA_ABILITY_BEHAVIOR_POINT, isUltimate = true }),
    },
    items = {
        [0] = Mock.NewAbility({ name = "item_rod_of_atos", isItem = true }),
    },
})
local skyTarget = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(500, 0, 128) })
Mock.world.heroes = { sky, skyTarget }
Mock.world.currentBot = sky
assertTrue(AE.ThinkHeroCombo(sky), "Skywrath executes full 5-step Atos->Seal->Shot->Flare->Bolt burst")
assertEq(sky._actions[1].a, "item_rod_of_atos", "Skywrath roots with Rod of Atos first")
assertEq(sky._actions[2].a, "skywrath_mage_ancient_seal", "Skywrath applies Ancient Seal magic-amp BEFORE Flare")
assertEq(sky._actions[3].a, "skywrath_mage_concussive_shot", "Skywrath layers Concussive Shot")
assertEq(sky._actions[4].a, "skywrath_mage_mystic_flare", "Skywrath drops Mystic Flare")
assertEq(sky._actions[5].a, "skywrath_mage_arcane_bolt", "Skywrath follows with Arcane Bolt")

-- 8H: Faceless Void Ally-Safe Chronosphere (refuses when teammate is inside radius!)
CC.ResetForTest()
local void = Mock.NewUnit({
    name = "npc_dota_hero_faceless_void", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "faceless_void_chronosphere", behavior = DOTA_ABILITY_BEHAVIOR_POINT, isUltimate = true }) },
})
local allyInside = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2, loc = Vector(350, 0, 128) })
local v1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(400, 0, 128) })
local v2 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 6, loc = Vector(440, 40, 128) })
Mock.world.heroes = { void, allyInside, v1, v2 }
Mock.world.currentBot = void
assertTrue(not AE.ThinkHeroCombo(void), "Faceless Void refuses to grief allied Axe inside Chronosphere")

allyInside._loc = Vector(-400, 0, 128) -- Ally steps safely outside!
assertTrue(AE.ThinkHeroCombo(void), "Faceless Void casts clean 2-man Chronosphere once allies are clear")
assertEq(void._actions[1].a, "faceless_void_chronosphere", "Void casts Chronosphere cleanly")

print("  Verified Bex & Bogg (128th hero), zero-overlap chain-stuns, Eul's wake-ups, team wombo-combos & anti-grief!")

--------------------------------------------------------------------------------
-- TEST 9: Strict Dota 2 Sandbox Verification (No pcall, No bit, No Vector in Draft, LANE_NONE=0)
--------------------------------------------------------------------------------
section("9. Strict Dota 2 Bot Sandbox & Edge-Case Verification")

-- 9A: Verify core/utils.lua loads and BitAnd/HasFlag work with pcall=nil AND bit=nil
local savedPcall = _G.pcall
local savedBit   = _G.bit
local savedUtils = package.loaded[GetScriptDirectory() .. "/core/utils"]
package.loaded[GetScriptDirectory() .. "/core/utils"] = nil
_G.pcall = nil
_G.bit   = nil
local okSandbox, U_sandbox = savedPcall(require, GetScriptDirectory() .. "/core/utils")
_G.pcall = savedPcall
_G.bit   = savedBit
package.loaded[GetScriptDirectory() .. "/core/utils"] = savedUtils
assertTrue(okSandbox and type(U_sandbox) == "table", "core/utils.lua loads cleanly when pcall=nil and bit=nil")
if okSandbox then
    local savedBit2 = _G.bit
    _G.bit = nil
    assertEq(U_sandbox.BitAnd(0x18, 0x08), 8, "Pure Lua BitAnd matches bit 8")
    assertTrue(U_sandbox.HasFlag(4 + 16 + 32, 16), "Pure Lua HasFlag detects POINT flag")
    assertTrue(not U_sandbox.HasFlag(4 + 16, 8), "Pure Lua HasFlag rejects absent UNIT_TARGET flag")
    -- Negative 32-bit signed behavior mask (common in Dota 2 VScript!)
    assertTrue(U_sandbox.HasFlag(-2147483640, 8), "Pure Lua HasFlag handles negative 32-bit Dota flags")
    _G.bit = savedBit2
end

-- 9B: Verify hero_selection.lua waits cleanly during Ban Phase (control=false), then picks all 5 heroes
-- when Pick Phase opens (control=true) even with Vector=nil & frozen negative GameTime, AND auto-retries!
local savedVector = _G.Vector
local savedControl = _G.IsPlayerInHeroSelectionControl
local savedSelectHero = _G.SelectHero
local savedSelected = Mock.world.selectedHeroes
Mock.world.selectedHeroes = {}
Mock.world.currentTeam = TEAM_RADIANT
Mock.world.gameTime = -90
_G.Vector = nil

local inPickPhase = false
_G.IsPlayerInHeroSelectionControl = function() return inPickPhase end

local rejectedFirst = {}
local banPhaseSelects = 0
_G.SelectHero = function(pid, heroName)
    if not inPickPhase then
        banPhaseSelects = banPhaseSelects + 1
        return
    end
    if pid == 0 and not rejectedFirst[pid] then
        rejectedFirst[pid] = heroName -- Simulate engine rejecting first hero pick
        return
    end
    Mock.world.selectedHeroes[pid] = heroName
end

local hsEnv = setmetatable({}, { __index = _G })
local hsChunk = assert(loadfile(Mock.SCRIPT_DIR .. "/hero_selection.lua"))
setfenv(hsChunk, hsEnv)
hsChunk()

-- Ban Phase: 40 ticks with control=false -> must NOT spam SelectHero or blacklist anything!
for tick = 1, 40 do
    hsEnv.Think()
end
assertEq(banPhaseSelects, 0, "hero_selection.lua waits cleanly during Ban Phase (control=false)")

-- Pick Phase opens: run with completely FROZEN clock (-90) for 130 ticks -> all 5 pick + retry!
inPickPhase = true
for tick = 1, 130 do
    hsEnv.Think()
end

local pickedCount = 0
for pid = 0, 4 do
    local hn = GetSelectedHeroName(pid)
    if hn and hn ~= "" then pickedCount = pickedCount + 1 end
end
assertEq(pickedCount, 5, "hero_selection.lua picks all 5 Radiant bots once control=true (Vector=nil, frozen clock=-90)")
assertTrue(GetSelectedHeroName(0) ~= rejectedFirst[0], "hero_selection.lua blacklists rejected hero and retries cleanly")

local sandboxLanes = hsEnv.UpdateLaneAssignments()
assertTrue(sandboxLanes[1] ~= nil and sandboxLanes[5] ~= nil and sandboxLanes[0] == nil,
    "hero_selection.lua UpdateLaneAssignments returns 1-indexed [1..5] without Vector")

_G.Vector = savedVector
_G.IsPlayerInHeroSelectionControl = savedControl
_G.SelectHero = savedSelectHero
Mock.world.selectedHeroes = savedSelected

-- 9C: Verify mode_laning_generic.lua handles LANE_NONE (0) truthy bug and moves bot cleanly!
local laningEnv = setmetatable({}, { __index = _G })
local laningChunk = assert(loadfile(Mock.SCRIPT_DIR .. "/mode_laning_generic.lua"))
setfenv(laningChunk, laningEnv)
laningChunk()

local laneNoneBot = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0,
    loc = Vector(-6800, -6400, 384), lane = LANE_NONE,
})
Mock.world.heroes = { laneNoneBot }
Mock.world.currentBot = laneNoneBot
Mock.world.dotaTime = -20
Mock.world.gameTime = 10
laningEnv.Think()
assertTrue(#laneNoneBot._actions >= 1 and laneNoneBot._actions[1].kind == "move"
    and laneNoneBot._actions[1].a ~= nil and (laneNoneBot._actions[1].a.x ~= 0 or laneNoneBot._actions[1].a.y ~= 0),
    "mode_laning_generic.lua moves bot to role lane when GetAssignedLane() returns LANE_NONE (0)")

print("  Verified strict Dota 2 sandbox safety (no pcall/bit/Vector, frozen negative clock, retry, LANE_NONE=0)!")

print(string.format("\n========================================"))
print(string.format("RESULTS: %d passed, %d failed", passed, failed))
print(string.format("========================================"))
if failed > 0 then
    os.exit(1)
end
