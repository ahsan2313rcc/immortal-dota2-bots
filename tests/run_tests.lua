--------------------------------------------------------------------------------
-- ImmortalAI (OpenHyperAI Base + Immortal Combos + Bex & Bogg) Test Suite
-- Run with: luajit tests/run_tests.lua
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
local function section(title)
    print("\n=== " .. title .. " ===")
end

--------------------------------------------------------------------------------
-- 1. Core Entry Points & ImmortalAI Module Compilation
--------------------------------------------------------------------------------
section("1. OpenHyperAI Base & ImmortalAI Module Compilation")

local criticalFiles = {
    "hero_selection.lua",
    "ability_item_usage_generic.lua",
    "item_purchase_generic.lua",
    "bot_generic.lua",
    "mode_laning_generic.lua",
    "mode_attack_generic.lua",
    "mode_retreat_generic.lua",
    "mode_farm_generic.lua",
    "mode_roshan_generic.lua",
    "mode_rune_generic.lua",
    "mode_ward_generic.lua",
    "BotLib/hero_bex.lua",
    "ImmortalAI/helpers.lua",
    "ImmortalAI/combo_coordinator.lua",
    "ImmortalAI/hero_combos.lua",
    "ts_libs/dota/heroes.lua",
    "FunLib/aba_hero_pos_weights.lua",
    "FunLib/aba_hero_roles_map.lua",
    "FunLib/spell_list.lua",
    "FunLib/aba_chat.lua",
    "FunLib/aba_team_names.lua",
    "FretBots/HeroNames.lua",
}

for _, rel in ipairs(criticalFiles) do
    local chunk, err = loadfile(Mock.SCRIPT_DIR .. "/" .. rel)
    assertTrue(chunk ~= nil, "Compile " .. rel .. ": " .. tostring(err))
end

--------------------------------------------------------------------------------
-- 2. Hero #128 (Bex & Bogg) Registration & .Immortal Branding
--------------------------------------------------------------------------------
section("2. Bex & Bogg (128th Hero) Registration & Branding")

local Heroes = require(GetScriptDirectory() .. "/ts_libs/dota/heroes")
local PosWeights = require(GetScriptDirectory() .. "/FunLib/aba_hero_pos_weights").GetHeroPositions()
local RolesMap = require(GetScriptDirectory() .. "/FunLib/aba_hero_roles_map")
local SpellList = require(GetScriptDirectory() .. "/FunLib/spell_list")
local HeroNames = require(GetScriptDirectory() .. "/FretBots/HeroNames")
local TeamNames = require(GetScriptDirectory() .. "/FunLib/aba_team_names")

assertEq(Heroes.HeroName.Bex, "npc_dota_hero_bex", "HeroName.Bex registered in ts_libs/dota/heroes.lua")
assertTrue(PosWeights["npc_dota_hero_bex"] ~= nil, "Bex & Bogg registered in aba_hero_pos_weights.lua")
assertTrue(RolesMap.IsDisabler("npc_dota_hero_bex"), "Bex & Bogg tagged disabler in aba_hero_roles_map.lua")
assertTrue(RolesMap.IsInitiator("npc_dota_hero_bex"), "Bex & Bogg tagged initiator in aba_hero_roles_map.lua")
assertTrue(RolesMap.IsSupport("npc_dota_hero_bex"), "Bex & Bogg tagged support in aba_hero_roles_map.lua")
assertTrue(SpellList.spells["npc_dota_hero_bex"] ~= nil and SpellList.spells["npc_dota_hero_bex"]["bex_howling_mass"] ~= nil,
    "Bex & Bogg abilities registered in spell_list.lua")
assertEq(HeroNames.en.npc_dota_hero_bex, "Bex & Bogg", "Bex & Bogg registered in FretBots/HeroNames.lua (en)")
assertEq(TeamNames.defaultPostfix, "Immortal", "Bot names use .Immortal postfix")

local posCount = 0
for _ in pairs(PosWeights) do posCount = posCount + 1 end
assertTrue(posCount >= 127, "Full hero pool registered in PosWeights (found " .. posCount .. ")")

--------------------------------------------------------------------------------
-- 3. ImmortalAI Team Combos, Zero-Overlap Chain-Stuns & Ability/Item Layering
--------------------------------------------------------------------------------
section("3. ImmortalAI Combos, Zero-Overlap Chain-Stuns, Wake-Ups & Anti-Grief")

local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local HC = require(GetScriptDirectory() .. "/ImmortalAI/hero_combos")
CC.ResetForTest()

-- 3A: Bex & Bogg Engorge -> Force Staff inside The Howling Mass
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
    items = { [0] = Mock.NewAbility({ name = "item_force_staff", isItem = true }) },
})
local e1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(180, 0, 128) })
local e2 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 6, loc = Vector(220, 80, 128) })
Mock.world.heroes = { bex, e1, e2 }
Mock.world.currentBot = bex
Mock.world.gameTime = 600
assertTrue(HC.Think(bex), "Bex & Bogg executes Engorge -> Force Staff combo")
assertEq(bex._actions[1].a, "bex_engorge", "Bex casts Engorge first")
assertEq(bex._actions[2].a, "item_force_staff", "Bex immediately queues Force Staff")

-- 3B: Abaddon Strong-Dispel Counter vs Bex & Bogg Madness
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
assertTrue(HC.Think(abaddon), "Abaddon reacts to ally afflicted by Bex Madness")
assertEq(abaddon._actions[1].a, "abaddon_aphotic_shield", "Abaddon strong-dispels Madness with Aphotic Shield")

-- 3C: Cross-Hero Zero-Overlap Chain-Stun (Sven Storm Hammer -> Lion holds Hex -> chains on expiry!)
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
    abilities = { Mock.NewAbility({ name = "lion_voodoo", castRange = 575 }) },
})
local victim = Mock.NewUnit({ name = "npc_dota_hero_puck", team = TEAM_DIRE, pid = 6, loc = Vector(400, 0, 128), hp = 1200, maxHp = 1200 })
Mock.world.heroes = { sven, chainLion, victim }
Mock.world.currentBot = sven
assertTrue(HC.Think(sven), "Sven launches God's Strength -> Storm Hammer")
assertEq(sven._actions[1].a, "sven_gods_strength", "Sven pops God's Strength first")
assertEq(sven._actions[2].a, "sven_storm_bolt", "Sven queues Storm Hammer")

Mock.world.currentBot = chainLion
assertTrue(not HC.Think(chainLion), "Lion holds Hex while Sven's Storm Hammer is active/in-flight")

Mock.world.gameTime = 702.35
assertTrue(HC.Think(chainLion), "Lion chains Hex right as Sven's Storm Hammer expires")
assertEq(chainLion._actions[1].a, "lion_voodoo", "Lion executes zero-overlap chain Hex")

-- 3D: Frame-1 Eul's Wake-Up Timing (Lina holds LSA at 1.8s, drops LSA -> Dragon Slave at 0.90s!)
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
assertTrue(not HC.Think(lina), "Lina holds LSA while Eul's has 1.8s remaining")

cycloned._modifiers = {{ name = "modifier_eul_cyclone", rem = 0.90 }}
assertTrue(HC.Think(lina), "Lina times LSA wake-up at 0.90s Eul's remaining")
assertEq(lina._actions[1].a, "lina_light_strike_array", "Lina casts LSA for frame-1 Eul's landing")
assertEq(lina._actions[2].a, "lina_dragon_slave", "Lina queues Dragon Slave behind LSA")

-- 3E: Team Wombo-Combo Sync (Magnus RP -> Enigma Blink+BKB+Black Hole!)
CC.ResetForTest()
Mock.world.gameTime = 900
local magnus = Mock.NewUnit({
    name = "npc_dota_hero_magnataur", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "magnataur_reverse_polarity", behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET, isUltimate = true }),
        Mock.NewAbility({ name = "magnataur_shockwave", behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
        Mock.NewAbility({ name = "magnataur_skewer", behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
    },
    items = { [0] = Mock.NewAbility({ name = "item_blink", isItem = true }) },
})
local enigma = Mock.NewUnit({
    name = "npc_dota_hero_enigma", team = TEAM_RADIANT, pid = 3,
    loc = Vector(-150, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "enigma_black_hole", behavior = DOTA_ABILITY_BEHAVIOR_POINT, isUltimate = true }),
    },
    items = {
        [0] = Mock.NewAbility({ name = "item_blink", isItem = true }),
        [1] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true }),
    },
})
local t1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(750, 0, 128) })
local t2 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 6, loc = Vector(790, 40, 128) })
local t3 = Mock.NewUnit({ name = "npc_dota_hero_lion",   team = TEAM_DIRE, pid = 7, loc = Vector(760, -50, 128) })
Mock.world.heroes = { magnus, enigma, t1, t2, t3 }
Mock.world.currentBot = magnus
assertTrue(HC.Think(magnus), "Magnus initiates 3-man Blink -> RP -> Shockwave -> Skewer")
assertEq(magnus._actions[1].a, "item_blink", "Magnus Blinks into cluster")
assertEq(magnus._actions[2].a, "magnataur_reverse_polarity", "Magnus casts RP")

Mock.world.currentBot = enigma
assertTrue(HC.Think(enigma), "Enigma syncs onto Magnus RP epicenter with BKB -> Blink -> Black Hole")
assertEq(enigma._actions[1].a, "item_black_king_bar", "Enigma pops BKB before Blinking in")
assertEq(enigma._actions[2].a, "item_blink", "Enigma Blinks into RP epicenter")
assertEq(enigma._actions[3].a, "enigma_black_hole", "Enigma layers Black Hole")

-- 3F: Faceless Void Ally-Safe Anti-Grief Chronosphere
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
assertTrue(not HC.Think(void), "Faceless Void refuses to trap allied Axe in Chronosphere")
allyInside._loc = Vector(-400, 0, 128)
assertTrue(HC.Think(void), "Faceless Void casts clean 2-man Chronosphere once allies are clear")

--------------------------------------------------------------------------------
-- 4. ImmortalAI Drafting Engine (Counters, Synergy, Lane Strength & Pick Order)
--------------------------------------------------------------------------------
section("4. ImmortalAI Drafting Engine (Synergy, Counters & Lane Strength)")

local DE = require(GetScriptDirectory() .. "/ImmortalAI/draft_engine")
local MatchupData = require(GetScriptDirectory() .. "/FretBots/matchups_data")
local HeroMatchups = require(GetScriptDirectory() .. "/FunLib/aba_matchups")
local Role = require(GetScriptDirectory() .. "/FunLib/aba_role")

local function scoreCand(cand, pos, allies, enemies, isWeak)
    local s, bd = DE.ScoreCandidate({
        cand            = cand,
        posIndex        = pos,
        allyEntries     = allies or {},
        enemyNames      = enemies or {},
        matchups        = MatchupData,
        HeroMatchups    = HeroMatchups,
        HeroPositionMap = PosWeights,
        Role            = Role,
        isWeak          = isWeak or false,
        weakPenalty     = 0.6,
    })
    return s, bd
end

-- 4A: Counter-picking (Anti-Heal, Anti-Illusion, Anti-Mobility, Anti-Bex)
local aaVsRegen = scoreCand("npc_dota_hero_ancient_apparition", 5, {}, { "npc_dota_hero_huskar", "npc_dota_hero_necrophos" })
local cmVsRegen = scoreCand("npc_dota_hero_crystal_maiden", 5, {}, { "npc_dota_hero_huskar", "npc_dota_hero_necrophos" })
assertTrue(aaVsRegen > cmVsRegen + 3.0, "DraftEngine strongly favors AA over CM into Huskar + Necrophos")

local esVsIllu = scoreCand("npc_dota_hero_earthshaker", 4, {}, { "npc_dota_hero_phantom_lancer", "npc_dota_hero_naga_siren" })
local baneVsIllu = scoreCand("npc_dota_hero_bane", 4, {}, { "npc_dota_hero_phantom_lancer", "npc_dota_hero_naga_siren" })
assertTrue(esVsIllu > baneVsIllu + 3.0, "DraftEngine strongly favors Earthshaker over Bane into PL + Naga")

local lionVsMob = scoreCand("npc_dota_hero_lion", 4, {}, { "npc_dota_hero_storm_spirit", "npc_dota_hero_puck" })
local venoVsMob = scoreCand("npc_dota_hero_venomancer", 4, {}, { "npc_dota_hero_storm_spirit", "npc_dota_hero_puck" })
assertTrue(lionVsMob > venoVsMob + 2.5, "DraftEngine favors instant lockdown Lion over Veno into Storm + Puck")

local _, abaVsBexBd = scoreCand("npc_dota_hero_abaddon", 5, {}, { "npc_dota_hero_bex" })
assertTrue(abaVsBexBd.counter >= 2.5, "DraftEngine rewards Abaddon strong-dispel counter into Bex & Bogg")

-- 4B: Team Synergy & Wombo-Combo Pairing
local _, svenWithMag = scoreCand("npc_dota_hero_sven", 1, { { name = "npc_dota_hero_magnataur", pos = 3 } }, {})
local _, svenAlone   = scoreCand("npc_dota_hero_sven", 1, {}, {})
assertTrue(svenWithMag.synergy > svenAlone.synergy + 3.0, "DraftEngine rewards Magnus + Sven Empower/RP wombo-combo")

local _, bexWithAxe = scoreCand("npc_dota_hero_bex", 4, { { name = "npc_dota_hero_axe", pos = 3 } }, {})
local _, bexAlone   = scoreCand("npc_dota_hero_bex", 4, {}, {})
assertTrue(bexWithAxe.synergy >= 3.0 and bexWithAxe.lane > bexAlone.lane + 2.0,
    "DraftEngine rewards Bex & Bogg + Axe Eldritch Grasp & melee+ranged offlane chemistry")

local _, skyWithVoid   = scoreCand("npc_dota_hero_skywrath_mage", 4, { { name = "npc_dota_hero_faceless_void", pos = 1 } }, {})
local _, meleeWithVoid = scoreCand("npc_dota_hero_slardar", 3, { { name = "npc_dota_hero_faceless_void", pos = 1 } }, {})
assertTrue(skyWithVoid.synergy > meleeWithVoid.synergy + 3.0, "DraftEngine favors ranged Chrono follow-up over melee core into Void")

-- 4C: Lane Strength & Sidelane Partner Chemistry
local warlockWithSpec, wBd = scoreCand("npc_dota_hero_warlock", 5, { { name = "npc_dota_hero_spectre", pos = 1 } }, {})
local pudgeWithSpec,   pBd = scoreCand("npc_dota_hero_pudge",   5, { { name = "npc_dota_hero_spectre", pos = 1 } }, {})
assertTrue(wBd.lane > pBd.lane + 5.0 and warlockWithSpec > pudgeWithSpec + 5.0,
    "DraftEngine pairs greedy Spectre with ranged babysitter Warlock over double-melee greedy Pudge")

local _, cmWithJugg = scoreCand("npc_dota_hero_crystal_maiden", 5, { { name = "npc_dota_hero_juggernaut", pos = 1 } }, {})
assertTrue(cmWithJugg.lane >= 6.0, "DraftEngine scores Juggernaut + CM kill-lane very highly")

local linaVsViper = scoreCand("npc_dota_hero_lina", 2, {}, { "npc_dota_hero_viper" })
local invVsViper  = scoreCand("npc_dota_hero_invoker", 2, {}, { "npc_dota_hero_viper" })
assertTrue(linaVsViper > invVsViper + 2.5, "DraftEngine prefers strong waveclear mid Lina over greedy Invoker into Viper")

-- 4D: Macro Completeness & Additive Role-Fit Fix (No Negative-Multiply Inversion!)
local stunNeedTeam = {
    { name = "npc_dota_hero_drow_ranger", pos = 1 },
    { name = "npc_dota_hero_viper", pos = 2 },
    { name = "npc_dota_hero_dazzle", pos = 5 },
}
local _, axeComp = scoreCand("npc_dota_hero_axe", 3, stunNeedTeam, {})
local _, bbComp  = scoreCand("npc_dota_hero_bristleback", 3, stunNeedTeam, {})
assertTrue(axeComp.comp > bbComp.comp + 2.0, "DraftEngine boosts initiator+stun Axe over stun-less Bristleback when team has 0 stuns")

-- Verify additive role fit never rewards off-role heroes when countered
local realCarry = scoreCand("npc_dota_hero_juggernaut", 1, {}, { "npc_dota_hero_axe", "npc_dota_hero_ursa" })
local offRole   = scoreCand("npc_dota_hero_crystal_maiden", 1, {}, { "npc_dota_hero_axe", "npc_dota_hero_ursa" })
assertTrue(realCarry > offRole + 4.0, "Additive role-fit never rewards off-role Pos 1 CM over real Pos 1 carry when countered")

-- 4E: Immortal Pick Order (Pos 5 -> Pos 4 -> Pos 3 -> Pos 1 -> Pos 2)
assertTrue(DE.GetPickOrderIndex(5) < DE.GetPickOrderIndex(4)
    and DE.GetPickOrderIndex(4) < DE.GetPickOrderIndex(3)
    and DE.GetPickOrderIndex(3) < DE.GetPickOrderIndex(1)
    and DE.GetPickOrderIndex(1) < DE.GetPickOrderIndex(2),
    "Immortal pick order drafts Pos 5 -> Pos 4 -> Pos 3 -> Pos 1 -> Pos 2 (Carry & Mid counter-pick last)")

-- Clear dominant pick locks #1 immediately
local locked = DE.SelectBestWithFuzz({
    { name = "npc_dota_hero_ancient_apparition", score = 14.2 },
    { name = "npc_dota_hero_crystal_maiden", score = 9.0 },
}, function() return 100 end)
assertEq(locked, "npc_dota_hero_ancient_apparition", "SelectBestWithFuzz locks #1 immediately when ahead by >= 3.0 points")

--------------------------------------------------------------------------------
-- 5. Prior-Knowledge Warding & Dewarding Intelligence (ward_intel.lua)
--------------------------------------------------------------------------------
section("5. Prior-Knowledge Warding & Dewarding Intelligence")

local WI = require(GetScriptDirectory() .. "/ImmortalAI/ward_intel")
WI.ResetForTest()

-- 5A: Enemy Inventory Ward-Drop Spy (visible enemy CM drops 1 Obs near River Cliff!)
local suppBot = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4, loc = Vector(1000, -1000, 128) })
local enemyCM = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_DIRE, pid = 9,
    loc = Vector(1600, -1550, 256),
    items = { [0] = Mock.NewAbility({ name = "item_ward_observer", isItem = true, charges = 2 }) },
})
Mock.world.heroes = { suppBot, enemyCM }
Mock.world.dotaTime = 400
WI.Update(TEAM_RADIANT) -- Sees CM carrying 2 Obs

-- 2 seconds later CM has 1 Obs remaining -> WardIntel deduces enemy Observer drop!
enemyCM._items[0]._charges = 1
Mock.world.dotaTime = 402
WI.Update(TEAM_RADIANT)
local dewardSpot = WI.GetPriorKnowledgeDewardSpot(suppBot, 3200)
assertTrue(dewardSpot ~= nil and dewardSpot.reason == "enemy_obs_drop",
    "WardIntel deduces enemy Observer drop from visible inventory charge drop")

-- 5B: Compromised-Cliff Memory (allied Obs dies early -> avoid re-feeding Obs & flag deward!)
WI.ResetForTest()
local cliffLoc = Vector(-1560, 1560, 256)
local altLoc   = Vector( 1620, -1580, 256)
local allyObs  = Mock.NewUnit({ name = "npc_dota_observer_wards", team = TEAM_RADIANT, isHero = false, loc = cliffLoc })
Mock.world.wards = { allyObs }
Mock.world.dotaTime = 600
WI.Update(TEAM_RADIANT)
Mock.world.dotaTime = 640
WI.Update(TEAM_RADIANT)
-- Allied ward killed early at t=642 (only lived 40s out of 360s!)
Mock.world.wards = {}
Mock.world.dotaTime = 642
WI.Update(TEAM_RADIANT)
assertTrue(WI.IsSpotCompromised(TEAM_RADIANT, cliffLoc), "WardIntel marks early-killed allied Observer cliff as COMPROMISED")
local chosenObs = WI.ChooseBestObserverSpot(suppBot, { { location = cliffLoc }, { location = altLoc } })
assertTrue(chosenObs ~= nil and chosenObs.location == altLoc,
    "WardIntel avoids compromised cliff and selects safe uncompromised Observer cliff")

-- Once swept with Sentry, compromised flag clears!
WI.MarkSwept(TEAM_RADIANT, cliffLoc)
assertTrue(not WI.IsSpotCompromised(TEAM_RADIANT, cliffLoc), "WardIntel clears compromised flag once cliff is swept")

--------------------------------------------------------------------------------
-- 6. Movement, Skillshot Dodging, Counter-Gank TP & Combat Kiting (playmaking.lua)
--------------------------------------------------------------------------------
section("6. Movement, Skillshot Dodging, Kiting & Playmaking")

local PM = require(GetScriptDirectory() .. "/ImmortalAI/playmaking")

-- 6A: Linear Skillshot Sidestep (Pudge Meat Hook flying directly at bot!)
local targetBot = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, loc = Vector(500, 0, 128) })
Mock.world.heroes = { targetBot }
Mock.world.linearProjectiles = {
    { location = Vector(0, 0, 128), velocity = Vector(1450, 0, 0), radius = 100, playerid = 8 },
}
local dodgeDesire, dodgePlay = PM.Evaluate(targetBot, 2)
assertTrue(dodgeDesire >= 0.90 and dodgePlay ~= nil and dodgePlay.kind == "dodge_skillshot",
    "Playmaking detects incoming linear skillshot and issues high-priority sidestep")
assertTrue(PM.Execute(targetBot) and targetBot._actions[1].kind == "move" and math.abs(targetBot._actions[1].a.y) > 200,
    "Playmaking sidesteps perpendicular to linear skillshot trajectory")
Mock.world.linearProjectiles = {}

-- 6B: Ranged Combat Kiting (melee Ursa right on top of low-HP Sniper -> kites away!)
local sniper = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_RADIANT, pid = 1,
    loc = Vector(0, 0, 128), hp = 500, maxHp = 1000, attackRange = 800,
})
local ursa = Mock.NewUnit({
    name = "npc_dota_hero_ursa", team = TEAM_DIRE, pid = 5,
    loc = Vector(200, 0, 128), attackRange = 150,
})
Mock.world.heroes = { sniper, ursa }
local kiteDesire, kitePlay = PM.Evaluate(sniper, 2)
assertTrue(kiteDesire >= 0.70 and kitePlay ~= nil and kitePlay.kind == "kite_back",
    "Playmaking kites ranged Sniper back when melee Ursa closes into melee range")

-- 6C: Smoke of Deceit Playmaking when 2+ allies grouped out of enemy vision
local smoker = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4,
    loc = Vector(-3000, -3000, 128),
    items = { [0] = Mock.NewAbility({ name = "item_smoke_of_deceit", isItem = true }) },
})
local allyA = Mock.NewUnit({ name = "npc_dota_hero_axe",  team = TEAM_RADIANT, pid = 2, loc = Vector(-2800, -3000, 128) })
local allyB = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, loc = Vector(-2900, -2800, 128) })
local farEnemy = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(2000, 2000, 128) })
Mock.world.heroes = { smoker, allyA, allyB, farEnemy }
Mock.world.dotaTime = 600
local smokeDesire, smokePlay = PM.Evaluate(smoker, 4)
assertTrue(smokeDesire >= 0.75 and smokePlay ~= nil and smokePlay.kind == "use_smoke",
    "Playmaking pops Smoke of Deceit when allies are grouped out of enemy vision")

--------------------------------------------------------------------------------
-- 7. Cross-Hero Synergistic Combos & Reactive Counter-Combos
--------------------------------------------------------------------------------
section("7. Cross-Hero Synergistic Combos & Reactive Counter-Combos")

-- 7A: BKB-Piercing Channel Interrupt (Beastmaster Primal Roar vs BKB-channeling Enigma Black Hole!)
CC.ResetForTest()
Mock.world.gameTime = 1100
local bm = Mock.NewUnit({
    name = "npc_dota_hero_beastmaster", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "beastmaster_primal_roar", castRange = 600 }) },
})
local bkbEnigma = Mock.NewUnit({
    name = "npc_dota_hero_enigma", team = TEAM_DIRE, pid = 7,
    loc = Vector(400, 0, 128), magicImmune = true, channeling = true,
    activeAbility = Mock.NewAbility({ name = "enigma_black_hole" }),
})
Mock.world.heroes = { bm, bkbEnigma }
Mock.world.currentBot = bm
assertTrue(HC.Think(bm), "Beastmaster interrupts BKB-channeling Enigma Black Hole")
assertEq(bm._actions[1].a, "beastmaster_primal_roar", "Beastmaster uses BKB-piercing Primal Roar")

-- 7B: Axe Anti-Save Culling Blade executes THROUGH Dazzle Shallow Grave!
local axeExec = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "axe_culling_blade", level = 3, castRange = 175 }) },
})
local gravedEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5,
    loc = Vector(150, 0, 128), hp = 120, maxHp = 1500,
    modifiers = {{ name = "modifier_dazzle_shallow_grave", rem = 3.0 }},
})
Mock.world.heroes = { axeExec, gravedEnemy }
Mock.world.currentBot = axeExec
assertTrue(HC.Think(axeExec), "Axe executes through Dazzle Shallow Grave")
assertEq(axeExec._actions[1].a, "axe_culling_blade", "Axe casts Culling Blade through Shallow Grave")

-- 7C: Grimstroke Soulbind -> Lion Instant 2-for-1 Finger of Death Synergy!
CC.ResetForTest()
Mock.world.gameTime = 1200
local grim = Mock.NewUnit({
    name = "npc_dota_hero_grimstroke", team = TEAM_RADIANT, pid = 4,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "grimstroke_soul_chain", castRange = 700 }) },
})
local sbLion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3,
    loc = Vector(100, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "lion_finger_of_death", castRange = 900 }) },
})
local fo1 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 5, loc = Vector(450, 0, 128) })
local fo2 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 6, loc = Vector(550, 100, 128) })
Mock.world.heroes = { grim, sbLion, fo1, fo2 }
Mock.world.currentBot = grim
assertTrue(HC.Think(grim), "Grimstroke casts Soulbind on 2 clustered enemies")
assertEq(grim._actions[1].a, "grimstroke_soul_chain", "Grimstroke casts Soulbind")

Mock.world.currentBot = sbLion
assertTrue(HC.Think(sbLion), "Lion immediately follows ally Grimstroke Soulbind for 2-for-1 ultimate")
assertEq(sbLion._actions[1].a, "lion_finger_of_death", "Lion fires Finger of Death into Soulbind")

-- 7D: Legion Commander Duel -> Skywrath Ancient Seal + Mystic Flare Synergy!
CC.ResetForTest()
Mock.world.gameTime = 1300
local lc = Mock.NewUnit({
    name = "npc_dota_hero_legion_commander", team = TEAM_RADIANT, pid = 2,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = { Mock.NewAbility({ name = "legion_commander_duel", castRange = 200 }) },
})
local skyDuel = Mock.NewUnit({
    name = "npc_dota_hero_skywrath_mage", team = TEAM_RADIANT, pid = 4,
    loc = Vector(200, 0, 128), mode = BOT_MODE_ATTACK,
    abilities = {
        Mock.NewAbility({ name = "skywrath_mage_ancient_seal", castRange = 700 }),
        Mock.NewAbility({ name = "skywrath_mage_mystic_flare", castRange = 1200 }),
    },
})
local duelVictim = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(160, 0, 128) })
Mock.world.heroes = { lc, skyDuel, duelVictim }
Mock.world.currentBot = lc
assertTrue(HC.Think(lc), "Legion Commander initiates Duel and broadcasts to team")
Mock.world.currentBot = skyDuel
assertTrue(HC.Think(skyDuel), "Skywrath immediately layers Ancient Seal -> Mystic Flare onto LC Duel target")
assertEq(skyDuel._actions[1].a, "skywrath_mage_ancient_seal", "Skywrath amplifies with Ancient Seal")
assertEq(skyDuel._actions[2].a, "skywrath_mage_mystic_flare", "Skywrath queues Mystic Flare onto Duel")

-- 7E: Proactive Save Counter-Combo (Dazzle Shallow Grave on ally caught in Necro Reaper's Scythe!)
CC.ResetForTest()
local dazzle = Mock.NewUnit({
    name = "npc_dota_hero_dazzle", team = TEAM_RADIANT, pid = 4,
    loc = Vector(0, 0, 128),
    abilities = { Mock.NewAbility({ name = "dazzle_shallow_grave", castRange = 900 }) },
})
local dyingCarry = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0,
    loc = Vector(300, 0, 128), hp = 200, maxHp = 1500,
    modifiers = {{ name = "modifier_necrolyte_reapers_scythe", rem = 1.2 }},
})
Mock.world.heroes = { dazzle, dyingCarry, fo1 }
Mock.world.currentBot = dazzle
assertTrue(HC.Think(dazzle), "Dazzle proactively saves carry from Reaper's Scythe")
assertEq(dazzle._actions[1].a, "dazzle_shallow_grave", "Dazzle casts Shallow Grave on endangered carry")

--------------------------------------------------------------------------------
-- 8. Macro Strategy: Playing From Advantage vs Playing From Behind
--------------------------------------------------------------------------------
section("8. Macro Strategy (Playing From Advantage vs From Behind)")

local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
MS.ResetForTest()

Mock.world.ancients[TEAM_RADIANT] = Mock.NewUnit({ name = "dota_goodguys_fort", team = TEAM_RADIANT, isHero = false, loc = Vector(-5800, -5300, 256), hp = 4500, maxHp = 4500 })
Mock.world.ancients[TEAM_DIRE]    = Mock.NewUnit({ name = "dota_badguys_fort",  team = TEAM_DIRE,    isHero = false, loc = Vector( 5700,  5200, 256), hp = 4500, maxHp = 4500 })
Mock.world.towers[TEAM_RADIANT] = {
    [TOWER_TOP_1] = Mock.NewUnit({ name = "dota_goodguys_tower1_top", team = TEAM_RADIANT, isHero = false, isTower = true, loc = Vector(-6200, 1800, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_MID_1] = Mock.NewUnit({ name = "dota_goodguys_tower1_mid", team = TEAM_RADIANT, isHero = false, isTower = true, loc = Vector(-1500, -1400, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_BOT_1] = Mock.NewUnit({ name = "dota_goodguys_tower1_bot", team = TEAM_RADIANT, isHero = false, isTower = true, loc = Vector( 4900, -6100, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_MID_2] = Mock.NewUnit({ name = "dota_goodguys_tower2_mid", team = TEAM_RADIANT, isHero = false, isTower = true, loc = Vector(-3500, -2800, 128), hp = 2500, maxHp = 2500 }),
    [TOWER_MID_3] = Mock.NewUnit({ name = "dota_goodguys_tower3_mid", team = TEAM_RADIANT, isHero = false, isTower = true, loc = Vector(-4600, -4100, 256), hp = 2500, maxHp = 2500 }),
}
Mock.world.towers[TEAM_DIRE] = {
    [TOWER_TOP_1] = Mock.NewUnit({ name = "dota_badguys_tower1_top", team = TEAM_DIRE, isHero = false, isTower = true, loc = Vector(-4700, 6000, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_MID_1] = Mock.NewUnit({ name = "dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, isTower = true, loc = Vector( 1000,  700, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_BOT_1] = Mock.NewUnit({ name = "dota_badguys_tower1_bot", team = TEAM_DIRE, isHero = false, isTower = true, loc = Vector( 6200, -1700, 128), hp = 1800, maxHp = 1800 }),
    [TOWER_MID_2] = Mock.NewUnit({ name = "dota_badguys_tower2_mid", team = TEAM_DIRE, isHero = false, isTower = true, loc = Vector( 2500,  2100, 128), hp = 2500, maxHp = 2500 }),
    [TOWER_MID_3] = Mock.NewUnit({ name = "dota_badguys_tower3_mid", team = TEAM_DIRE, isHero = false, isTower = true, loc = Vector( 4200,  3700, 256), hp = 2500, maxHp = 2500 }),
}

-- 8A: Playing From Advantage (Aegis + extra alive heroes -> DOMINATING, presses rally lane!)
local aegisCarry = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 18,
    loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_aegis", isItem = true }) },
})
Mock.world.heroes = { aegisCarry }
Mock.world.gameTime = 1600
local stAhead = MS.GetState(TEAM_RADIANT, true)
assertEq(stAhead.posture, "DOMINATING", "MacroStrategy detects DOMINATING posture with Aegis lead")
local boostedPush = MS.AdjustPushDesire(aegisCarry, stAhead.rallyLane, 0.55)
assertTrue(boostedPush > 0.65, "Playing From Advantage boosts push desire on rally lane")

-- 8B: Playing From Behind (2+ enemies at our Ancient -> DEFEND_BASE, suppresses lane pushing!)
MS.ResetForTest()
local radAncient = GetAncient(TEAM_RADIANT)
local baseLoc = radAncient:GetLocation()
local eSiege1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(baseLoc.x + 800, baseLoc.y + 800, 128) })
local eSiege2 = Mock.NewUnit({ name = "npc_dota_hero_axe",    team = TEAM_DIRE, pid = 6, loc = Vector(baseLoc.x + 700, baseLoc.y + 900, 128) })
local defHero = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_RADIANT, pid = 1, loc = Vector(0, 0, 128) })
Mock.world.heroes = { defHero, eSiege1, eSiege2 }
Mock.world.gameTime = 1700
local stBehind = MS.GetState(TEAM_RADIANT, true)
assertEq(stBehind.posture, "DEFEND_BASE", "MacroStrategy switches to DEFEND_BASE when 2+ enemies threaten base")
local suppressedPush = MS.AdjustPushDesire(defHero, LANE_TOP, 0.75)
assertTrue(suppressedPush <= 0.15, "DEFEND_BASE suppresses lane pushing to bring team home")

--------------------------------------------------------------------------------
-- 9. Smart Hero Chasing & 5v5 Teamfight Focus Engine
--------------------------------------------------------------------------------
section("9. Smart Hero Chasing & 5v5 Teamfight Focus")

local TFC = require(GetScriptDirectory() .. "/ImmortalAI/teamfight_and_chase")
TFC.ResetForTest()
MS.ResetForTest()

-- 9A: Anti-Overchase Brake near Enemy Fountain
local chaser = Mock.NewUnit({ name = "npc_dota_hero_ursa", team = TEAM_RADIANT, pid = 0, loc = Vector(5800, 5600, 128) })
local fountainRunner = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, loc = Vector(6500, 6100, 384), hp = 200, maxHp = 1200 })
Mock.world.heroes = { chaser, fountainRunner }
Mock.world.gameTime = 1800
local fChase = TFC.EvaluateChase(chaser, fountainRunner)
assertEq(fChase.action, "abort", "Anti-overchase brake stops chasing into enemy fountain")

-- 9B: Intercept-Angle Chase on killable open-field enemy
local openRunner = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, loc = Vector(200, 200, 128), hp = 250, maxHp = 1200 })
chaser._loc = Vector(-150, -150, 128)
Mock.world.heroes = { chaser, openRunner }
local okChase = TFC.EvaluateChase(chaser, openRunner)
assertEq(okChase.action, "chase", "Smart chase commits to killable open-field enemy")
assertTrue(okChase.moveLoc.x > openRunner._loc.x and okChase.moveLoc.y > openRunner._loc.y,
    "Smart chase cuts off retreat angle toward enemy fountain")

-- 9C: 5v5 Teamfight Focus avoids Blade Mail / Shallow Grave / Tank and focuses backline Oracle!
TFC.ResetForTest()
local carry = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_RADIANT, pid = 0, loc = Vector(0, 0, 128), hp = 900, maxHp = 1500, attackRange = 800 })
local bmTank = Mock.NewUnit({
    name = "npc_dota_hero_bristleback", team = TEAM_DIRE, pid = 7, loc = Vector(300, 0, 128),
    modifiers = {{ name = "modifier_item_blade_mail_reflect", rem = 3.0 }},
})
local graved = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_DIRE, pid = 5, loc = Vector(350, 50, 128), hp = 50, maxHp = 2000,
    modifiers = {{ name = "modifier_dazzle_shallow_grave", rem = 3.0 }},
})
local backOracle = Mock.NewUnit({ name = "npc_dota_hero_oracle", team = TEAM_DIRE, pid = 9, loc = Vector(650, 0, 128), hp = 700, maxHp = 1100 })
Mock.world.heroes = { carry, bmTank, graved, backOracle }
local focus = TFC.SelectTeamfightFocus(carry, { bmTank, graved, backOracle }, { carry })
assertEq(focus, backOracle, "5v5 Teamfight Focus skips Blade Mail Bristle & Graved Sven to focus backline Oracle")

--------------------------------------------------------------------------------
-- 10. Coordinated Tower & High-Ground Defense (tower_defense.lua)
--------------------------------------------------------------------------------
section("10. Coordinated Tower & High-Ground Defense")

local TD = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
MS.ResetForTest()

-- 10A: Smart Give-Up on doomed <25% HP Tier 1 tower with 3+ enemies and 0 defenders nearby!
local radT1Mid = GetTower(TEAM_RADIANT, TOWER_MID_1)
local t1Loc = radT1Mid:GetLocation()
radT1Mid._hp = 200; radT1Mid._maxHp = 1800
local farBot = Mock.NewUnit({ name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, loc = Vector(-5000, -5000, 128) })
local p1 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_DIRE, pid = 5, loc = Vector(t1Loc.x + 200, t1Loc.y + 200, 128) })
local p2 = Mock.NewUnit({ name = "npc_dota_hero_axe",    team = TEAM_DIRE, pid = 6, loc = Vector(t1Loc.x + 250, t1Loc.y + 150, 128) })
local p3 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 7, loc = Vector(t1Loc.x + 300, t1Loc.y + 250, 128) })
Mock.world.heroes = { farBot, p1, p2, p3 }
local giveUpDesire, giveUpPlan = TD.EvaluateDefense(farBot, LANE_MID, 0.75)
assertTrue(giveUpDesire <= 0.10 and giveUpPlan ~= nil and giveUpPlan.kind == "give_up_t1",
    "TowerDefense abandons doomed <25% HP Tier 1 with 3 enemies instead of chain-feeding 1v3")

-- 10B: All-Hands High-Ground Defense + Auto-TP when Tier 3 is threatened!
radT1Mid._alive = false
local radT2Mid = GetTower(TEAM_RADIANT, TOWER_MID_2); radT2Mid._alive = false
local radT3Mid = GetTower(TEAM_RADIANT, TOWER_MID_3); radT3Mid._alive = true; radT3Mid._hp = 2000; radT3Mid._maxHp = 2500
local t3Loc = radT3Mid:GetLocation()
local tpDefBot = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1,
    loc = Vector(2000, 2000, 128), hp = 1200, maxHp = 1200,
    items = { [15] = Mock.NewAbility({ name = "item_tpscroll", isItem = true }) },
})
p1._loc = Vector(t3Loc.x + 300, t3Loc.y + 300, 128)
p2._loc = Vector(t3Loc.x + 350, t3Loc.y + 250, 128)
Mock.world.heroes = { tpDefBot, p1, p2 }
local hgDesire, hgPlan = TD.EvaluateDefense(tpDefBot, LANE_MID, 0.50)
assertTrue(hgDesire >= 0.90 and hgPlan ~= nil and hgPlan.kind == "tp_defend",
    "TowerDefense triggers All-Hands High-Ground Auto-TP when 2+ enemies siege Tier 3")
assertTrue(TD.ExecuteDefense(tpDefBot, LANE_MID, hgPlan) and tpDefBot._actions[1].a == "item_tpscroll",
    "TowerDefense executes TP scroll behind Tier 3 tower")

print(string.format("\n========================================"))
print(string.format("RESULTS: %d passed, %d failed", passed, failed))
print(string.format("========================================"))
if failed > 0 then os.exit(1) end
