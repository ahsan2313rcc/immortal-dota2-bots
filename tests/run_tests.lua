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
local kitePlay = PM.FindKiteStep(sniper)
assertTrue(kitePlay ~= nil and kitePlay.desire >= 0.70 and kitePlay.kind == "kite_back",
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
local smokePlay = PM.FindSmokeOrFlankPlay(smoker, 4)
assertTrue(smokePlay ~= nil and smokePlay.desire >= 0.75 and smokePlay.kind == "use_smoke",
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

--------------------------------------------------------------------------------
-- 11. Combat Damage & Heal/Save Instance Calculator (combat_math.lua)
--------------------------------------------------------------------------------
do
section("11. Combat Damage & Heal/Save Instance Calculator")

local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local SC = require(GetScriptDirectory() .. "/ImmortalAI/synergy_and_counters")

-- 11A: Target with 15-charge Magic Wand + Faerie Fire + nearby Dazzle blocks reckless non-lethal commit!
local laneCore = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), hp = 850, maxHp = 900, attackDamage = 68, attackRange = 150,
})
local wandItem = Mock.NewAbility({ name = "item_magic_wand", isItem = true })
wandItem._charges = 15
wandItem.GetCurrentCharges = function(self) return self._charges end
local enemyOff = Mock.NewUnit({
    name = "npc_dota_hero_mars", team = TEAM_DIRE, pid = 5,
    loc = Vector(260, 0, 128), hp = 380, maxHp = 1100,
    items = {
        [0] = wandItem,
        [1] = Mock.NewAbility({ name = "item_faerie_fire", isItem = true }),
    },
})
local enemyDazzle = Mock.NewUnit({
    name = "npc_dota_hero_dazzle", team = TEAM_DIRE, pid = 9,
    loc = Vector(550, 0, 128), hp = 800, maxHp = 800,
})
local noCommit = CM.EvaluateKillCommit(laneCore, enemyOff, { laneCore }, { enemyOff, enemyDazzle }, 2.5)
assertTrue(not noCommit.shouldCommit, "CombatMath refuses non-lethal commit when enemy has Wand+Faerie+Dazzle save")
assertEq(noCommit.saveSupport, enemyDazzle, "CombatMath identifies nearby enemy Dazzle as save threat")

-- 11B: Lethal duo burst (Lion Finger + Jugg right-clicks) against isolated low-HP target commits cleanly!
local allyLion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4,
    loc = Vector(-120, 0, 128), hp = 700, maxHp = 700, mana = 500,
    abilities = {
        [0] = Mock.NewAbility({ name = "lion_impale", damage = 200, castRange = 600, manaCost = 100 }),
        [5] = Mock.NewAbility({ name = "lion_finger_of_death", damage = 600, castRange = 900, manaCost = 200 }),
    },
})
local isolatedTarget = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_DIRE, pid = 8,
    loc = Vector(220, 0, 128), hp = 520, maxHp = 900,
})
local yesCommit = CM.EvaluateKillCommit(laneCore, isolatedTarget, { laneCore, allyLion }, { isolatedTarget }, 2.8)
assertTrue(yesCommit.shouldCommit and yesCommit.isLethal, "CombatMath confirms lethal duo commit when burst exceeds enemy EHP")

-- 11C: Proactive Ally Save based on Incoming Damage Instance Math (Dazzle saves 38% HP ally under heavy burst!)
local allyDazzle = Mock.NewUnit({
    name = "npc_dota_hero_dazzle", team = TEAM_RADIANT, pid = 4,
    loc = Vector(-200, 0, 128), hp = 900, maxHp = 900, mana = 500,
    abilities = {
        [1] = Mock.NewAbility({ name = "dazzle_shallow_grave", castRange = 900, manaCost = 120 }),
    },
})
local endangeredCarry = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), hp = 390, maxHp = 1000,
})
local enemyBurst1 = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6,
    loc = Vector(260, 0, 128), hp = 1200, maxHp = 1200, mana = 600, attackDamage = 110,
    abilities = {
        [5] = Mock.NewAbility({ name = "lina_laguna_blade", damage = 650, castRange = 600, manaCost = 250 }),
    },
})
enemyBurst1.GetAttackTarget = function() return endangeredCarry end
Mock.world.heroes = { allyDazzle, endangeredCarry, enemyBurst1 }
local saveEval = CM.EvaluateAllySaveUrgency(endangeredCarry, { enemyBurst1 }, 2.0)
assertTrue(saveEval.urgentSave, "CombatMath flags urgentSave on 39% HP ally facing lethal Laguna+auto burst")
assertTrue(SC.Think(allyDazzle, { enemyBurst1 }),
    "SynergyAndCounters uses CombatMath to cast proactive Dazzle Shallow Grave before burst kills ally")
assertEq(allyDazzle._actions[1].a, "dazzle_shallow_grave", "Dazzle casts Shallow Grave on endangered carry")
end

--------------------------------------------------------------------------------
-- 12. Hero Macro Profiles & Item-Timing Power Spikes (hero_macro_profiles.lua)
--------------------------------------------------------------------------------
do
section("12. Hero Macro Profiles & Item-Timing Power Spikes")

local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
HMP.ResetForTest()

assertEq(HMP.GetProfile("npc_dota_hero_luna").farmStyle, "ancient_flash", "Luna classified as ancient_flash farmer")
assertEq(HMP.GetProfile("npc_dota_hero_antimage").farmStyle, "elusive_split", "Anti-Mage classified as elusive_split farmer")
assertEq(HMP.GetProfile("npc_dota_hero_ursa").roshSlayer, true, "Ursa classified as early roshSlayer")
assertEq(HMP.GetProfile("npc_dota_hero_enigma").defendStyle, "counter_init_defender", "Enigma classified as counter_init_defender")
assertEq(HMP.GetProfile("npc_dota_hero_bex").defendStyle, "waveclear_defender", "Bex & Bogg classified as waveclear_defender")

-- 12A: Completing BKB opens a 90s Team Power-Spike Window!
Mock.world.gameTime = 1200; Mock.world.dotaTime = 1200
local spikeCarry = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0,
    loc = Vector(0, 0, 128), hp = 1800, maxHp = 1800,
    items = { [0] = Mock.NewAbility({ name = "item_power_treads", isItem = true }) },
})
local tBefore = HMP.UpdateAndGetTimingState(spikeCarry)
assertTrue(not tBefore.teamSpikeActive, "No power-spike window before BKB completion")
spikeCarry._items[1] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true })
local tAfter = HMP.UpdateAndGetTimingState(spikeCarry)
assertTrue(tAfter.teamSpikeActive and tAfter.spikeItem == "item_black_king_bar",
    "Completing BKB opens 90s Team Power-Spike Window")

-- 12B: Near-Timing Gold Hold (within 400g of finishing 4050g BKB -> farm safely & finish item!)
local nearTimingHero = Mock.NewUnit({
    name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5,
    loc = Vector(0, 0, 128), hp = 1400, maxHp = 1400,
})
nearTimingHero.GetGold = function() return 3700 end
nearTimingHero.GetNextItemPurchaseValue = function() return 4050 end
local tNear = HMP.UpdateAndGetTimingState(nearTimingHero)
assertTrue(tNear.holdForTiming and tNear.goldToTiming == 350,
    "Hero within 350g of finishing 4050g core item activates holdForTiming")
end

--------------------------------------------------------------------------------
-- 13. FoW Enemy Danger Heatmap & Coordinated 3-4 Man Smoke Rally (fow_and_smoke.lua)
--------------------------------------------------------------------------------
do
section("13. FoW Danger Heatmap & Coordinated Smoke Rally")

local FS  = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
FS.ResetForTest()
MS.ResetForTest()

-- 13A: Missing enemy gankers create a high-danger FoW zone in enemy territory!
Mock.world.gameTime = 900; Mock.world.dotaTime = 900
local eStorm = Mock.NewUnit({ name = "npc_dota_hero_storm_spirit", team = TEAM_DIRE, pid = 6, loc = Vector(1600, 1400, 128) })
local eAxe   = Mock.NewUnit({ name = "npc_dota_hero_axe",          team = TEAM_DIRE, pid = 7, loc = Vector(1700, 1300, 128) })
local eLion  = Mock.NewUnit({ name = "npc_dota_hero_lion",         team = TEAM_DIRE, pid = 8, loc = Vector(1800, 1200, 128) })
Mock.world.heroes = { eStorm, eAxe, eLion }
FS.UpdateFoW(TEAM_RADIANT, true)
Mock.world.gameTime = 905; Mock.world.dotaTime = 905
eStorm._canBeSeen = false; eAxe._canBeSeen = false; eLion._canBeSeen = false
FS.UpdateFoW(TEAM_RADIANT, true)
local fowDanger = FS.GetLocationFoWDanger(TEAM_RADIANT, Vector(1500, 1500, 128))
assertTrue(fowDanger.isDangerZone and fowDanger.missingGankers >= 3,
    "FoW Heatmap detects high gank danger when 3 enemy gankers vanish nearby")

-- 13B: Coordinated 3-4 Man Smoke Rally (GATHERING -> POP_SMOKE -> MARCHING)!
FS.ResetForTest()
HMP.ResetForTest()
Mock.world.gameTime = 1100; Mock.world.dotaTime = 1100
local smokeCarrier = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4,
    loc = Vector(-1500, -1500, 128), hp = 1100, maxHp = 1100, mana = 600, maxMana = 600,
    items = { [0] = Mock.NewAbility({ name = "item_smoke_of_deceit", isItem = true }) },
})
local allyMars = Mock.NewUnit({
    name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2,
    loc = Vector(-1350, -1400, 128), hp = 1800, maxHp = 1800, mana = 500, maxMana = 500,
    items = { [0] = Mock.NewAbility({ name = "item_blink", isItem = true }) },
})
local allySven = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0,
    loc = Vector(-1400, -1600, 128), hp = 1900, maxHp = 1900, mana = 400, maxMana = 400,
})
local huntedCarry = Mock.NewUnit({
    name = "npc_dota_hero_luna", team = TEAM_DIRE, pid = 5,
    loc = Vector(2400, 1800, 128), hp = 1400, maxHp = 1400,
})
local farEnemy2 = Mock.NewUnit({
    name = "npc_dota_hero_dazzle", team = TEAM_DIRE, pid = 9,
    loc = Vector(3000, 2600, 128), hp = 900, maxHp = 900,
})
Mock.world.heroes = { smokeCarrier, allyMars, allySven, huntedCarry, farEnemy2 }
HMP.UpdateAndGetTimingState(allyMars)
FS.UpdateFoW(TEAM_RADIANT, true)
local sDir1 = FS.GetSmokeDirective(smokeCarrier)
assertTrue(sDir1.active and (sDir1.action == "gather" or sDir1.action == "pop_smoke"),
    "Smoke Rally initiates when 3 allies & Blink timing spike are ready")
local sDir2 = FS.GetSmokeDirective(smokeCarrier)
assertEq(sDir2.action, "pop_smoke", "Smoke Carrier pops Smoke cleanly once 3 allies are grouped in fog")
assertTrue(FS.ExecuteSmokeDirective(smokeCarrier, sDir2) and smokeCarrier._actions[1].a == "item_smoke_of_deceit",
    "Smoke Carrier casts item_smoke_of_deceit")
table.insert(allyMars._modifiers, { name = "modifier_smoke_of_deceit", rem = 30.0 })
smokeCarrier._items[0] = nil
local marchDir = FS.GetSmokeDirective(allyMars)
assertTrue(marchDir.active and marchDir.action == "march",
    "Smoked allies march together onto hunted enemy carry location")
end

--------------------------------------------------------------------------------
-- 14. Immortal Laning Brain (laning_brain.lua)
--------------------------------------------------------------------------------
do
section("14. Immortal Laning Brain")

local LB = require(GetScriptDirectory() .. "/ImmortalAI/laning_brain")
local FS = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
LB.ResetForTest()
FS.ResetForTest()
Mock.world.gameTime = 180; Mock.world.dotaTime = 180

local laneMid = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1,
    loc = Vector(-400, -400, 128), hp = 700, maxHp = 750, attackDamage = 58, attackRange = 650,
})
local enemyMid = Mock.NewUnit({
    name = "npc_dota_hero_puck", team = TEAM_DIRE, pid = 6,
    loc = Vector(-50, -50, 128), hp = 680, maxHp = 700,
})
local c1 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-200, -250, 128), hp = 500, maxHp = 550 })
local c2 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-220, -200, 128), hp = 500, maxHp = 550 })
local c3 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-180, -220, 128), hp = 500, maxHp = 550 })
local c4 = Mock.NewUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, loc = Vector(-150, -180, 128), hp = 300, maxHp = 300 })
Mock.world.heroes = { laneMid, enemyMid }
Mock.world.creeps = { c1, c2, c3, c4 }
local badTrade = LB.EvaluateLaneAction(laneMid, false)
assertTrue(badTrade.action ~= "harass", "LaningBrain refuses to harass when 4 enemy lane creeps would aggro")

Mock.world.creeps = { c1 }
local goodTrade = LB.EvaluateLaneAction(laneMid, false)
assertEq(goodTrade.action, "harass", "LaningBrain executes wave-safe harass when <= 2 creeps aggro and no CS missed")

c4._hp = 52
Mock.world.creeps = { c1, c4 }
local lhAct = LB.EvaluateLaneAction(laneMid, false)
assertEq(lhAct.action, "last_hit", "LaningBrain prioritizes securing low-HP Ranged Creep last-hit over harass")
assertEq(lhAct.target, c4, "LaningBrain selects Ranged Creep as top last-hit priority")

Mock.world.gameTime = 234; Mock.world.dotaTime = 234
local pos5 = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4,
    loc = Vector(3050, -4600, 128), hp = 600, maxHp = 650,
})
local campNeutral = Mock.NewUnit({
    name = "npc_dota_neutral_kobold", team = TEAM_NEUTRAL, isHero = false,
    loc = Vector(3100, -4700, 128), hp = 350, maxHp = 350,
})
Mock.world.heroes = { pos5 }
Mock.world.creeps = {}
Mock.world.neutrals = { campNeutral }
local stackAct = LB.EvaluateLaneAction(pos5, true)
assertEq(stackAct.action, "stack_camp", "Pos 5 Support stacks neutral camp at :54 for carry gold/XP")
end

--------------------------------------------------------------------------------
-- 15. Hero-Specific Farming Router & Objective Translator (farming_and_objectives.lua)
--------------------------------------------------------------------------------
do
section("15. Farming Router & Gold/XP-to-Objectives Translator")

local FO  = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
local FS  = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
FS.ResetForTest()
HMP.ResetForTest()
MS.ResetForTest()

Mock.world.gameTime = 960; Mock.world.dotaTime = 960
local lunaFarm = Mock.NewUnit({
    name = "npc_dota_hero_luna", team = TEAM_RADIANT, pid = 0, level = 10,
    loc = Vector(-3100, -500, 256), hp = 1200, maxHp = 1200,
})
Mock.world.heroes = { lunaFarm }
local campNormal  = { type = "medium",  cattr = { location = Vector(-2800, -800, 256), speed = 2 } }
local campAncient = { type = "ancient", cattr = { location = Vector(-2850,  350, 256), speed = 4 } }
local pickedCamp = FO.SelectBestFarmCamp(lunaFarm, { campNormal, campAncient })
assertEq(pickedCamp, campAncient, "Ancient-Flash Luna prioritizes Triangle Ancient camp over regular camp")

Mock.world.gameTime = 954; Mock.world.dotaTime = 954
local n1 = Mock.NewUnit({ name = "npc_dota_neutral_black_dragon", team = TEAM_NEUTRAL, isHero = false, hp = 1200, maxHp = 1200 })
local n2 = Mock.NewUnit({ name = "npc_dota_neutral_black_drake",  team = TEAM_NEUTRAL, isHero = false, hp = 800,  maxHp = 800 })
local pullLoc = FO.ShouldSelfStackCamp(lunaFarm, Vector(-2850, 350, 256), { n1, n2 })
assertTrue(pullLoc ~= nil, "Farming core self-stacks Ancients at :54 when camp cannot die before :00")

Mock.world.gameTime = 1200; Mock.world.dotaTime = 1200
local a1 = Mock.NewUnit({ name = "npc_dota_hero_ursa",   team = TEAM_RADIANT, pid = 0, hp = 1800, maxHp = 1800, loc = Vector(1000, -1000, 128) })
local a2 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_RADIANT, pid = 1, hp = 1400, maxHp = 1400, loc = Vector(1100, -1000, 128) })
local a3 = Mock.NewUnit({ name = "npc_dota_hero_mars",   team = TEAM_RADIANT, pid = 2, hp = 2000, maxHp = 2000, loc = Vector(1200, -1000, 128) })
local a4 = Mock.NewUnit({ name = "npc_dota_hero_lion",   team = TEAM_RADIANT, pid = 3, hp = 1000, maxHp = 1000, loc = Vector(1300, -1000, 128) })
local d1 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE,    pid = 5, alive = false })
local d2 = Mock.NewUnit({ name = "npc_dota_hero_axe",    team = TEAM_DIRE,    pid = 6, alive = false })
local d3 = Mock.NewUnit({ name = "npc_dota_hero_puck",   team = TEAM_DIRE,    pid = 7, alive = false })
local d4 = Mock.NewUnit({ name = "npc_dota_hero_dazzle", team = TEAM_DIRE,    pid = 8, alive = true, loc = Vector(6000, 6000, 128) })
Mock.world.heroes = { a1, a2, a3, a4, d1, d2, d3, d4 }
MS.ResetForTest()
local roshD = FO.EvaluateRoshanDesire(a1, 0.20)
assertTrue(roshD >= 0.84, "ObjectiveTranslator converts won fight (4v1 alive) directly into Roshan call")

Mock.world.gameTime = 422; Mock.world.dotaTime = 422
a4._loc = Vector(-6200, -800, 256)
local wisDir = FO.EvaluateObjectiveRoam(a4)
assertTrue(wisDir.active and wisDir.kind == "wisdom_shrine", "ObjectiveTranslator claims 7:00 Shrine of Wisdom XP")

Mock.world.gameTime = 915; Mock.world.dotaTime = 915
local tormLoc = FO.GetTormentorLocation()
a1._loc = Vector(tormLoc.x + 800, tormLoc.y - 800, 256)
local tormDir = FO.EvaluateObjectiveRoam(a1)
assertTrue(tormDir.active and tormDir.kind == "tormentor", "ObjectiveTranslator rallies for 15:00 Tormentor Shard")
end

--------------------------------------------------------------------------------
-- 16. Enemy Ability, Item & Cooldown Intelligence (enemy_intel.lua)
--------------------------------------------------------------------------------
do
section("16. Enemy Ability, Item & Cooldown Intelligence")
local EI  = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local CM  = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local TFC = require(GetScriptDirectory() .. "/ImmortalAI/teamfight_and_chase")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local LB  = require(GetScriptDirectory() .. "/ImmortalAI/laning_brain")
EI.ResetForTest(); MS.ResetForTest(); TFC.ResetForTest(); LB.ResetForTest()

Mock.world.gameTime = 1200; Mock.world.dotaTime = 1200
local mySven = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 15,
    hp = 2000, maxHp = 2000, attackDmg = 170, attackRange = 150, loc = Vector(0, 0, 128),
    abilities = {
        Mock.NewAbility({ name = "sven_storm_bolt", level = 4, damage = 320, castRange = 600 }),
    },
})
Mock.world.currentBot = mySven

-- Enemy Anti-Mage with Blink ON COOLDOWN (6s) and BKB ON COOLDOWN (70s)
local amBlink = Mock.NewAbility({ name = "antimage_blink", level = 4, cdRemaining = 6, cooldown = 8, cooldownReady = false })
local amBkb   = Mock.NewAbility({ name = "item_black_king_bar", isItem = true, cdRemaining = 70, cooldown = 90, cooldownReady = false })
local enemyAM = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_DIRE, pid = 5, level = 15,
    hp = 1400, maxHp = 1600, loc = Vector(500, 0, 128), canBeSeen = true,
    abilities = { amBlink },
    items = { [0] = amBkb },
})
-- Enemy Enigma & Tidehunter with big teamfight ults ON COOLDOWN
local bhAb  = Mock.NewAbility({ name = "enigma_black_hole", level = 2, isUltimate = true, cdRemaining = 140, cooldown = 180, cooldownReady = false })
local ravAb = Mock.NewAbility({ name = "tidehunter_ravage", level = 2, isUltimate = true, cdRemaining = 120, cooldown = 150, cooldownReady = false })
local enemyEnigma = Mock.NewUnit({
    name = "npc_dota_hero_enigma", team = TEAM_DIRE, pid = 6, level = 14,
    hp = 1300, maxHp = 1300, loc = Vector(800, 200, 128), canBeSeen = true,
    abilities = { bhAb },
})
local enemyTide = Mock.NewUnit({
    name = "npc_dota_hero_tidehunter", team = TEAM_DIRE, pid = 7, level = 14,
    hp = 2200, maxHp = 2200, loc = Vector(900, -200, 128), canBeSeen = true,
    abilities = { ravAb },
})
Mock.world.heroes = { mySven, enemyAM, enemyEnigma, enemyTide }
Mock.world.creeps = {}
Mock.world.towers = {}

EI.Update(TEAM_RADIANT, true)
local amProf = EI.GetEnemyProfile(enemyAM, TEAM_RADIANT)
assertTrue(amProf.known and (not amProf.hasEscapeReady) and (not amProf.hasBKBReady),
    "EnemyIntel observes AM Blink and BKB are both on cooldown")
assertTrue(amProf.bkbCdRemaining >= 65 and amProf.escapeCdRemaining >= 5,
    "EnemyIntel records accurate remaining cooldowns")

-- Now AM walks into Fog of War and 20s pass -> still remembers BKB ~50s CD legally!
enemyAM._canBeSeen = false
Mock.world.gameTime = 1220; Mock.world.dotaTime = 1220
EI.Update(TEAM_RADIANT, true)
local bkbRemFog = EI.GetAbilityCooldownRemaining(enemyAM, "item_black_king_bar", TEAM_RADIANT)
assertTrue(bkbRemFog >= 45 and bkbRemFog <= 55,
    "EnemyIntel tracks BKB cooldown countdown legally while enemy is in Fog of War")

-- Reset time to 1201 while AM is visible -> Kill window should be WIDE OPEN!
Mock.world.gameTime = 1201; Mock.world.dotaTime = 1201
enemyAM._canBeSeen = true
EI.Update(TEAM_RADIANT, true)
local kw = EI.IsKillWindowOpen(enemyAM, TEAM_RADIANT)
assertTrue(kw.open and kw.multiplier >= 1.25, "EnemyIntel opens kill window when AM Blink & BKB are down")

-- Teamfight ult count detects 2 big ults down -> macro_strategy boosts push desire!
local ults = EI.CountEnemyTeamfightUlts(TEAM_RADIANT)
assertEq(ults.down, 2, "EnemyIntel detects 2 enemy teamfight ults on cooldown (Black Hole + Ravage)")
MS.ResetForTest()
local stDown = MS.GetState(TEAM_RADIANT, true)
assertEq(stDown.enemyUltsDown, 2, "MacroStrategy exposes enemyUltsDown = 2 in team state")

-- Teamfight focus prefers BKB-down AM over tanky Tidehunter!
local focusTarget = TFC.SelectTeamfightFocus(mySven, { enemyTide, enemyAM }, { mySven })
assertEq(focusTarget, enemyAM, "TeamfightFocus prioritizes BKB-down + escape-down Anti-Mage over Tidehunter")

-- When AM Blink IS ready (1v1) and AM is far away & healthy -> chase aborts with enemy_escape_ready!
amBlink._cdRemaining = 0; amBlink._cooldownReady = true
amBkb._cdRemaining = 0; amBkb._cooldownReady = true
enemyAM._loc = Vector(750, 0, 128)
enemyAM._hp = 1200
Mock.world.heroes = { mySven, enemyAM }
Mock.world.gameTime = 1203; Mock.world.dotaTime = 1203
EI.Update(TEAM_RADIANT, true)
local chasePlan = TFC.EvaluateChase(mySven, enemyAM)
assertEq(chasePlan.action, "abort", "SmartChase aborts chasing AM when Blink is ready and not lethal")
assertEq(chasePlan.reason, "enemy_escape_ready", "SmartChase abort reason identifies ready enemy escape")

-- Laning brain punishes enemy Lion whose Earth Spike stun is on cooldown!
Mock.world.gameTime = 180; Mock.world.dotaTime = 180
EI.ResetForTest(); LB.ResetForTest()
local myLina = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, level = 4,
    hp = 680, maxHp = 700, attackDmg = 60, attackRange = 670, loc = Vector(0, 0, 128), lane = LANE_MID,
})
local enemyLion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 8, level = 4,
    hp = 520, maxHp = 600, loc = Vector(720, 0, 128), canBeSeen = true,
    abilities = {
        Mock.NewAbility({ name = "lion_impale", level = 2, cdRemaining = 10, cooldown = 12, cooldownReady = false }),
    },
})
Mock.world.currentBot = myLina
Mock.world.heroes = { myLina, enemyLion }
Mock.world.creeps = {}
EI.Update(TEAM_RADIANT, true)
local lanePlan = LB.EvaluateLaneAction(myLina, false)
assertEq(lanePlan.action, "harass", "LaningBrain harasses enemy when key disable is on cooldown")
assertEq(lanePlan.reason, "punish_enemy_cooldown_window", "LaningBrain tags harass as cooldown-window punish")
end

--------------------------------------------------------------------------------
-- 17. Matchup-Adaptive Counter Itemization (adaptive_items.lua)
--------------------------------------------------------------------------------
do
section("17. Matchup-Adaptive Counter Itemization")
local AI = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
AI.ResetForTest(); EI.ResetForTest()

Mock.world.gameTime = 900; Mock.world.dotaTime = 900
local carry = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, loc = Vector(0, 0, 128) })
carry.purchaseListInReverseOrder = { "item_greater_crit", "item_black_king_bar", "item_power_treads" }
local pos3  = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, loc = Vector(100, 0, 128) })
pos3.purchaseListInReverseOrder = { "item_blink", "item_phase_boots" }
local pos4  = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3, loc = Vector(200, 0, 128) })
pos4.purchaseListInReverseOrder = { "item_blink", "item_tranquil_boots" }

local ePA     = Mock.NewUnit({ name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5, canBeSeen = true })
local eHuskar = Mock.NewUnit({ name = "npc_dota_hero_huskar", team = TEAM_DIRE, pid = 6, canBeSeen = true })
local eZeus   = Mock.NewUnit({ name = "npc_dota_hero_zuus", team = TEAM_DIRE, pid = 7, canBeSeen = true })
local eBex    = Mock.NewUnit({ name = "npc_dota_hero_bex", team = TEAM_DIRE, pid = 8, canBeSeen = true,
    items = { [0] = Mock.NewAbility({ name = "item_ghost", isItem = true }), [1] = Mock.NewAbility({ name = "item_aeon_disk", isItem = true }) } })
Mock.world.heroes = { carry, pos3, pos4, ePA, eHuskar, eZeus, eBex }
Mock.world.currentBot = carry
EI.Update(TEAM_RADIANT, true)

local carryPick = AI.AdaptPurchaseList(carry, 1, true)
assertTrue(carryPick ~= nil and carryPick.item == "item_monkey_king_bar",
    "AdaptiveItems injects MKB for Pos 1 carry vs Phantom Assassin evasion")

local pos4Pick = AI.AdaptPurchaseList(pos4, 4, true)
assertTrue(pos4Pick ~= nil and pos4Pick.item == "item_spirit_vessel",
    "AdaptiveItems injects Spirit Vessel for Pos 4 vs Huskar + Bex healing")

-- Team deduplication: Pos 3 should NOT get a duplicate Spirit Vessel -> should get Pipe vs Zeus + Bex!
local pos3Pick = AI.AdaptPurchaseList(pos3, 3, true)
assertTrue(pos3Pick ~= nil and pos3Pick.item ~= "item_spirit_vessel",
    "AdaptiveItems deduplicates team-unique Spirit Vessel across teammates")
assertTrue(pos3Pick.item == "item_pipe" or pos3Pick.item == "item_silver_edge",
    "AdaptiveItems assigns Pipe or Silver Edge to Pos 3 vs Zeus/Bex/Huskar/PA")

-- Late game Nullifier recommendation when enemy Ghost + Aeon Disk are observed!
Mock.world.gameTime = 1400; Mock.world.dotaTime = 1400
local carryRecs = AI.RecommendCounterItems(carry, 1)
local hasNullifier = false
for i = 1, #carryRecs do
    if carryRecs[i].item == "item_nullifier" then hasNullifier = true end
end
assertTrue(hasNullifier, "AdaptiveItems recommends Nullifier when enemy Ghost Scepter + Aeon Disk are observed")
end

--------------------------------------------------------------------------------
-- 18. Coordinated Late-Game Buyback & Gold Reserve (buyback_logic.lua)
--------------------------------------------------------------------------------
do
section("18. Coordinated Late-Game Buyback & Gold Reserve")
local BB = require(GetScriptDirectory() .. "/ImmortalAI/buyback_logic")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
BB.ResetForTest(); EI.ResetForTest()

local anc = Mock.NewUnit({
    name = "dota_goodguys_fort", team = TEAM_RADIANT, isHero = false, isBuilding = true,
    hp = 4200, maxHp = 4500, loc = Vector(-5800, -5300, 256),
})
Mock.world.ancients = { [TEAM_RADIANT] = anc }
Mock.world.towers = {}

-- 1. Core reserves buyback gold past 35:00
Mock.world.gameTime = 2200; Mock.world.dotaTime = 2200
local core = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, alive = true,
    buybackCost = 1400, hasBuyback = true, respawnTime = 65,
})
local dAlly1 = Mock.NewUnit({ name = "npc_dota_hero_lina",   team = TEAM_RADIANT, pid = 1, alive = false })
local dAlly2 = Mock.NewUnit({ name = "npc_dota_hero_mars",   team = TEAM_RADIANT, pid = 2, alive = false })
local dAlly3 = Mock.NewUnit({ name = "npc_dota_hero_lion",   team = TEAM_RADIANT, pid = 3, alive = false })
local dAlly4 = Mock.NewUnit({ name = "npc_dota_hero_dazzle", team = TEAM_RADIANT, pid = 4, alive = false })
Mock.world.currentBot = core
local resCore = BB.GetBuybackReserve(core, 1)
assertTrue(resCore >= 1400, "BuybackLogic reserves buyback gold for cores past 35:00")

-- 2. Never rage-buyback 1v5 when 4 enemies are at base, 0 allies alive, Ancient healthy!
core._alive = false
local e1 = Mock.NewUnit({ name = "npc_dota_hero_axe",   team = TEAM_DIRE, pid = 5, loc = Vector(-5200, -4900, 256) })
local e2 = Mock.NewUnit({ name = "npc_dota_hero_lina",  team = TEAM_DIRE, pid = 6, loc = Vector(-5100, -4900, 256) })
local e3 = Mock.NewUnit({ name = "npc_dota_hero_sniper",team = TEAM_DIRE, pid = 7, loc = Vector(-5300, -4800, 256) })
local e4 = Mock.NewUnit({ name = "npc_dota_hero_lion",  team = TEAM_DIRE, pid = 8, loc = Vector(-5000, -5000, 256) })
Mock.world.heroes = { core, dAlly1, dAlly2, dAlly3, dAlly4, e1, e2, e3, e4 }
local dec1v5 = BB.EvaluateBuyback(core, 1)
assertTrue(not dec1v5.shouldBuyback and dec1v5.reason == "no_rage_buyback_1v5",
    "BuybackLogic refuses 1v5 rage-buyback into 4 enemies with no allies alive")

-- 3. DOES buyback when Ancient is critically low (<72%) OR teammates are alive to fight!
anc._hp = 2400
local decCrit = BB.EvaluateBuyback(core, 1)
assertTrue(decCrit.shouldBuyback and decCrit.reason == "defend_ancient_critical",
    "BuybackLogic triggers critical Ancient defense buyback")

local didBB = BB.ExecuteBuyback(core, 1)
assertTrue(didBB and core:IsAlive(), "ExecuteBuyback invokes ActionImmediate_Buyback")
end

--------------------------------------------------------------------------------
-- 19. Immortal Retreat, Fog-Juking & Clutch Survival (survival.lua)
--------------------------------------------------------------------------------
do
section("19. Immortal Retreat, Fog-Juking & Clutch Survival")
local SV = require(GetScriptDirectory() .. "/ImmortalAI/survival")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
EI.ResetForTest()

Mock.world.gameTime = 1500; Mock.world.dotaTime = 1500
local bkbItem = Mock.NewAbility({ name = "item_black_king_bar", isItem = true, cooldownReady = true })
local hero = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 15,
    hp = 620, maxHp = 1800, loc = Vector(0, 0, 128), mode = BOT_MODE_RETREAT,
    items = { [0] = bkbItem },
})
local lion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 5, level = 12,
    hp = 1100, maxHp = 1100, loc = Vector(450, 0, 128), canBeSeen = true,
    abilities = {
        Mock.NewAbility({ name = "lion_impale", level = 4, castRange = 650, cooldownReady = true }),
    },
    attackTarget = hero,
})
Mock.world.currentBot = hero
Mock.world.heroes = { hero, lion }
Mock.world.towers = {}
EI.Update(TEAM_RADIANT, true)

local usedBkb, actBkb = SV.TryClutchSave(hero)
assertTrue(usedBkb and actBkb == "clutch_bkb",
    "Survival pops reactive BKB when visible enemy has ready disable during retreat/burst")

-- Now test Magic Wand clutch save at critical lethal HP
local wandHero = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, level = 10,
    hp = 190, maxHp = 1000, loc = Vector(0, 0, 128), mode = BOT_MODE_RETREAT,
    items = { [0] = Mock.NewAbility({ name = "item_magic_wand", isItem = true, charges = 14, cooldownReady = true }) },
})
lion._attackTarget = wandHero
Mock.world.currentBot = wandHero
Mock.world.heroes = { wandHero, lion }
local usedWand, actWand = SV.TryClutchSave(wandHero)
assertTrue(usedWand and actWand == "clutch_wand",
    "Survival pops 14-charge Magic Wand at lethal HP threshold")

-- Smart retreat moves toward healthy ally away from flanker rather than walking into flanker!
local flanker = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 6, loc = Vector(-500, -500, 128), canBeSeen = true,
})
local peelAlly = Mock.NewUnit({
    name = "npc_dota_hero_dazzle", team = TEAM_RADIANT, pid = 4, hp = 1200, maxHp = 1200, loc = Vector(500, 450, 128),
})
wandHero._loc = Vector(0, 0, 128)
Mock.world.heroes = { wandHero, peelAlly, flanker }
EI.Update(TEAM_RADIANT, true)
local retPlan = SV.ComputeSmartRetreatLocation(wandHero)
assertTrue(retPlan.loc.x > -100 and retPlan.loc.y > -100,
    "SmartRetreat steers away from flanker blocking fountain line toward safe ally/angle")
end

--------------------------------------------------------------------------------
-- 20. Mid Rune Control, Power-Rune Ganks & Mode Hysteresis
--------------------------------------------------------------------------------
do
section("20. Mid Rune Control, Power-Rune Ganks & Mode Hysteresis")
local RC = require(GetScriptDirectory() .. "/ImmortalAI/rune_control")
local LB = require(GetScriptDirectory() .. "/ImmortalAI/laning_brain")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
EI.ResetForTest(); LB.ResetForTest(); H.ResetStickyForTest()

-- 1. Mid shoves wave at 5:48 before 6:00 power rune
Mock.world.gameTime = 348; Mock.world.dotaTime = 348
local midHero = Mock.NewUnit({
    name = "npc_dota_hero_storm_spirit", team = TEAM_RADIANT, pid = 1, level = 6,
    hp = 900, maxHp = 900, mp = 500, maxMp = 600, attackDmg = 60, attackRange = 480,
    loc = Vector(-300, -250, 128), lane = LANE_MID,
})
local eCreep = Mock.NewUnit({
    name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false,
    hp = 450, maxHp = 550, loc = Vector(-50, -50, 128),
})
Mock.world.currentBot = midHero
Mock.world.heroes = { midHero }
Mock.world.creeps = { eCreep }
Mock.world.towers = {}

assertTrue(RC.ShouldShoveMidForRune(midHero, 2), "RuneControl triggers mid wave shove at 5:48 before 6:00 power rune")
local shovePlan = LB.EvaluateLaneAction(midHero, false)
assertEq(shovePlan.action, "shove_for_rune", "LaningBrain executes mid shove_for_rune before rune spawn")

-- 2. Pre-spawn river positioning at 5:55 boosts rune desire for Mid and Pos 4!
Mock.world.gameTime = 355; Mock.world.dotaTime = 355
local pos4Hero = Mock.NewUnit({
    name = "npc_dota_hero_earth_spirit", team = TEAM_RADIANT, pid = 3, level = 4,
    hp = 850, maxHp = 850, loc = Vector(500, -600, 128), lane = LANE_TOP,
})
local dMid, locMid = RC.EvaluateRuneDesire(midHero, 2, 0.0)
local dPos4, locPos4 = RC.EvaluateRuneDesire(pos4Hero, 4, 0.0)
assertTrue(dMid >= 0.78 and locMid ~= nil, "Mid pre-positions for 6:00 power rune at 5:55")
assertTrue(dPos4 >= 0.76 and locPos4 ~= nil, "Pos 4 rotates to contest 6:00 power rune at 5:55")

-- 3. Haste power rune converts immediately into sidelane gank!
Mock.world.gameTime = 365; Mock.world.dotaTime = 365
table.insert(midHero._modifiers, { name = "modifier_rune_haste", rem = 20 })
local sideEnemy = Mock.NewUnit({
    name = "npc_dota_hero_drow_ranger", team = TEAM_DIRE, pid = 5, level = 5,
    hp = 520, maxHp = 800, loc = Vector(-2800, 1800, 128), canBeSeen = true,
})
Mock.world.heroes = { midHero, sideEnemy }
EI.Update(TEAM_RADIANT, true)
local gankDir = RC.EvaluateRuneGank(midHero, 2)
assertTrue(gankDir.active and gankDir.target == sideEnemy and gankDir.desire >= 0.85,
    "RuneControl converts Haste rune into immediate sidelane gank directive")

-- 4. Mode-switch hysteresis adds stickiness bonus to active committed mode!
midHero._mode = BOT_MODE_FARM
local baseD = 0.60
local stickyD = H.StickyDesire(midHero, "farm", baseD, 2.5)
assertTrue(stickyD > baseD + 0.04, "StickyDesire adds hysteresis bonus while committed to active mode")
Mock.world.gameTime = 370; Mock.world.dotaTime = 370
local expiredD = H.StickyDesire(midHero, "farm", baseD, 2.5)
assertEq(expiredD, baseD, "StickyDesire expires cleanly after commitment window")
end

--------------------------------------------------------------------------------
-- 21. Live-Play Decisiveness, Zero-TP-Spam & Out-of-Position Punish
--------------------------------------------------------------------------------
do
section("21. Live-Play Decisiveness, Zero-TP-Spam & Out-of-Position Punish")
local TD  = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local SV  = require(GetScriptDirectory() .. "/ImmortalAI/survival")
local TFC = require(GetScriptDirectory() .. "/ImmortalAI/teamfight_and_chase")
local FS  = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
local EI  = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
TFC.ResetForTest(); FS.ResetForTest(); EI.ResetForTest()

-- 1. Tower Defense does NOT waste TP when ONLY creeps approach T3 (0 enemy heroes)!
Mock.world.gameTime = 1400; Mock.world.dotaTime = 1400
local radT3 = Mock.NewUnit({
    name = "dota_goodguys_tower3_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2200, maxHp = 2500, loc = Vector(-4600, -4100, 256),
})
Mock.world.towers = { [TEAM_RADIANT] = { [TOWER_MID_3] = radT3 } }
local tpItem = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local farCarry = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, hp = 1800, maxHp = 1800,
    loc = Vector(2000, 1500, 128), items = { [15] = tpItem },
})
local c1 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-4400, -4000, 256) })
local c2 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-4350, -4000, 256) })
local c3 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-4300, -4000, 256) })
local c4 = Mock.NewUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, loc = Vector(-4250, -4000, 256) })
Mock.world.currentBot = farCarry
Mock.world.heroes = { farCarry }
Mock.world.creeps = { c1, c2, c3, c4 }
local tdDesire, tdPlan = TD.EvaluateDefense(farCarry, LANE_MID, 0.2)
assertTrue(tdPlan == nil or tdPlan.kind ~= "tp_defend",
    "TowerDefense does NOT burn TP on T3 creeps alone when 0 enemy heroes are present")

-- 2. Survival does NOT burn TP casually at 40% HP 1v1 without BKB!
local retHero = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 400, maxHp = 1000,
    loc = Vector(0, 0, 128), mode = BOT_MODE_RETREAT, magicImmune = false,
    items = { [15] = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true }) },
})
local oneEnemy = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 5, hp = 900, maxHp = 900,
    loc = Vector(600, 0, 128), canBeSeen = true,
})
Mock.world.currentBot = retHero
Mock.world.heroes = { retHero, oneEnemy }
local didCasualTP, tpAct = SV.TryClutchSave(retHero)
assertTrue(not didCasualTP or tpAct ~= "clutch_cd_aware_tp_out",
    "Survival never wastes TP scroll casually when retreating 1v1 without BKB")

-- 3. Out-of-position isolated enemy triggers decisive focus_attack punish!
local ally1 = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, hp = 1500, maxHp = 1600, loc = Vector(0, 0, 128) })
local ally2 = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 1100, maxHp = 1200, loc = Vector(200, 0, 128) })
local oopEnemy = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, hp = 1000, maxHp = 1100, loc = Vector(750, 0, 128), canBeSeen = true })
Mock.world.currentBot = ally1
Mock.world.heroes = { ally1, ally2, oopEnemy }
Mock.world.towers = {}
local tfPlan = TFC.EvaluateTeamfight(ally1)
assertEq(tfPlan.action, "focus_attack", "EvaluateTeamfight decisively attacks isolated out-of-position enemy")
assertEq(tfPlan.reason, "punish_enemy_out_of_position", "EvaluateTeamfight tags isolated enemy as out-of-position punish")

-- 4. Smoke cooldown prevents immediate re-gathering loop after timeout!
FS.ResetForTest()
Mock.world.gameTime = 800; Mock.world.dotaTime = 800
local sCarrier = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4, hp = 900, maxHp = 900, mp = 500, maxMp = 500,
    loc = Vector(-2000, -2000, 128),
    items = { [0] = Mock.NewAbility({ name = "item_smoke_of_deceit", isItem = true, cooldownReady = true }) },
})
local sAlly1 = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, hp = 1400, maxHp = 1400, mp = 400, maxMp = 400, loc = Vector(-1000, -2000, 128),
    abilities = { Mock.NewAbility({ name = "mars_arena_of_blood", level = 1, isUltimate = true, cooldownReady = true }) } })
local sAlly2 = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, hp = 1600, maxHp = 1600, mp = 400, maxMp = 400, loc = Vector(-5000, -5000, 128) })
local sEn1   = Mock.NewUnit({ name = "npc_dota_hero_axe",  team = TEAM_DIRE, pid = 5, loc = Vector(4000, 4000, 128) })
local sEn2   = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, loc = Vector(4100, 4100, 128) })
Mock.world.currentBot = sAlly1
Mock.world.heroes = { sCarrier, sAlly1, sAlly2, sEn1, sEn2 }
local gDir1 = FS.GetSmokeDirective(sAlly1)
assertTrue(gDir1.active and gDir1.action == "gather", "Smoke starts gathering when >=2 allies are nearby")
-- Advance 12s -> timeout -> must enter 75s cooldown and NOT restart gathering immediately!
Mock.world.gameTime = 812; Mock.world.dotaTime = 812
local gDirTimeout = FS.GetSmokeDirective(sAlly1)
assertTrue(not gDirTimeout.active, "Smoke times out after 10s cleanly")
Mock.world.gameTime = 815; Mock.world.dotaTime = 815
local gDirCooldown = FS.GetSmokeDirective(sAlly1)
assertTrue(not gDirCooldown.active, "Smoke respects 75s cooldown and never loops aimless gathering")
end

--------------------------------------------------------------------------------
-- 22. Combat & Farming Execution Optimizer (combat_optimizer.lua)
--------------------------------------------------------------------------------
do
section("22. Combat & Farming Execution Optimizer")
local CO = require(GetScriptDirectory() .. "/ImmortalAI/combat_optimizer")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
CC.ResetForTest(); EI.ResetForTest()

Mock.world.gameTime = 1600; Mock.world.dotaTime = 1600

-- 1. Zero-overlap Hex on channeling Enigma (second ally does NOT overlap Hex!)
local hex1 = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3, hp = 1100, maxHp = 1100, loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_sheepstick", isItem = true, cooldownReady = true }) },
})
local hex2 = Mock.NewUnit({
    name = "npc_dota_hero_shadow_shaman", team = TEAM_RADIANT, pid = 4, hp = 1100, maxHp = 1100, loc = Vector(100, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_sheepstick", isItem = true, cooldownReady = true }) },
})
local chanEnigma = Mock.NewUnit({
    name = "npc_dota_hero_enigma", team = TEAM_DIRE, pid = 5, hp = 1200, maxHp = 1400, loc = Vector(450, 0, 128),
    canBeSeen = true, channeling = true,
    activeAbility = Mock.NewAbility({ name = "enigma_black_hole", isUltimate = true }),
})
Mock.world.currentBot = hex1
Mock.world.heroes = { hex1, hex2, chanEnigma }
Mock.world.creeps = {}
local didHex, hexKind = CO.OptimizeCombatItems(hex1)
assertTrue(didHex and hexKind == "combat_hex", "CombatOptimizer instantly Hexes channeling Enigma")
-- Once Enigma stops channeling (now hexed for 2.8s in CC ledger), ally2 does NOT overlap Hex!
chanEnigma._channeling = false
local didHex2 = CO.OptimizeCombatItems(hex2)
assertTrue(not didHex2, "CombatOptimizer respects CC ledger so ally never double-Hexes same target")

-- 2. Nullifier instantly strips enemy Ghost Scepter!
local nullCarry = Mock.NewUnit({
    name = "npc_dota_hero_phantom_assassin", team = TEAM_RADIANT, pid = 0, hp = 1800, maxHp = 1800, loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_nullifier", isItem = true, cooldownReady = true }) },
})
local ghostNecro = Mock.NewUnit({
    name = "npc_dota_hero_necrolyte", team = TEAM_DIRE, pid = 6, hp = 1000, maxHp = 1600, loc = Vector(500, 0, 128),
    canBeSeen = true, modifiers = { { name = "modifier_item_ghost_state", rem = 3.5 } },
})
Mock.world.currentBot = nullCarry
Mock.world.heroes = { nullCarry, ghostNecro }
local didNull, nullKind = CO.OptimizeCombatItems(nullCarry)
assertTrue(didNull and nullKind == "combat_nullifier", "CombatOptimizer fires Nullifier on Ghost Scepter enemy")

-- 3. Spirit Vessel shuts down Huskar healing!
local vesHero = Mock.NewUnit({
    name = "npc_dota_hero_earth_spirit", team = TEAM_RADIANT, pid = 3, hp = 1400, maxHp = 1400, loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_spirit_vessel", isItem = true, charges = 3, cooldownReady = true }) },
})
local eHusk = Mock.NewUnit({
    name = "npc_dota_hero_huskar", team = TEAM_DIRE, pid = 7, hp = 1300, maxHp = 1800, loc = Vector(500, 0, 128), canBeSeen = true,
})
Mock.world.currentBot = vesHero
Mock.world.heroes = { vesHero, eHusk }
local didVes, vesKind = CO.OptimizeCombatItems(vesHero)
assertTrue(didVes and vesKind == "combat_spirit_vessel", "CombatOptimizer casts Spirit Vessel on Huskar")

-- 4. Refresher Orb triggers immediately after Black Hole is spent in active 2+ enemy fight!
local refEnigma = Mock.NewUnit({
    name = "npc_dota_hero_enigma", team = TEAM_RADIANT, pid = 2, hp = 1500, maxHp = 1800, mp = 900, maxMp = 1200, loc = Vector(0, 0, 128),
    abilities = { Mock.NewAbility({ name = "enigma_black_hole", level = 3, isUltimate = true, cooldownReady = false, cdRemaining = 155 }) },
    items = { [0] = Mock.NewAbility({ name = "item_refresher", isItem = true, cooldownReady = true }) },
})
local fEn1 = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_DIRE, pid = 5, loc = Vector(400, 0, 128), canBeSeen = true })
local fEn2 = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, loc = Vector(450, 100, 128), canBeSeen = true })
Mock.world.currentBot = refEnigma
Mock.world.heroes = { refEnigma, fEn1, fEn2 }
local didRef, refKind = CO.OptimizeCombatItems(refEnigma)
assertTrue(didRef and refKind == "combat_refresher", "CombatOptimizer pops Refresher Orb after spending Black Hole in fight")

-- 5. Hand of Midas picks highest-XP creep when farming safely (0 enemies)!
local midasCore = Mock.NewUnit({
    name = "npc_dota_hero_alchemist", team = TEAM_RADIANT, pid = 0, hp = 1600, maxHp = 1600, loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_hand_of_midas", isItem = true, cooldownReady = true }) },
})
local smallC = Mock.NewUnit({ name = "npc_dota_neutral_kobold", team = TEAM_NEUTRAL, isHero = false, level = 2, maxHp = 300, loc = Vector(200, 0, 128) })
local bigC   = Mock.NewUnit({ name = "npc_dota_neutral_satyr_hellcaller", team = TEAM_NEUTRAL, isHero = false, level = 6, maxHp = 1100, loc = Vector(300, 0, 128) })
Mock.world.currentBot = midasCore
Mock.world.heroes = { midasCore }
Mock.world.creeps = { smallC, bigC }
local didMid, midKind = CO.OptimizeCombatItems(midasCore)
assertTrue(didMid and midKind == "farm_midas", "CombatOptimizer uses Hand of Midas on highest-XP neutral creep")

-- 6. Universal kill-secure nuke & fast AoE farming spell!
local linaFarm = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 1100, maxHp = 1100, mp = 700, maxMp = 900,
    loc = Vector(0, 0, 128), mode = BOT_MODE_FARM,
    abilities = {
        Mock.NewAbility({
            name = "lina_dragon_slave", level = 4, damage = 340, castRange = 800,
            behavior = DOTA_ABILITY_BEHAVIOR_POINT, cooldownReady = true,
        }),
    },
})
-- 6a. Kill-secure on 180 HP enemy hero
local lowEn = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 8, hp = 180, maxHp = 1100, loc = Vector(600, 0, 128), canBeSeen = true })
Mock.world.currentBot = linaFarm
Mock.world.heroes = { linaFarm, lowEn }
local didKS, ksKind = CO.OptimizeCombatAndFarmSpells(linaFarm)
assertTrue(didKS and ksKind == "kill_secure_lina_dragon_slave", "CombatOptimizer fires universal kill-secure nuke on lethal low-HP enemy")

-- 6b. Fast AoE farming spell on 3 clustered creeps when 0 enemies nearby and mana >= 52%
local fc1 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, hp = 450, loc = Vector(400, 0, 128) })
local fc2 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, hp = 450, loc = Vector(440, 40, 128) })
local fc3 = Mock.NewUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, hp = 300, loc = Vector(460, -30, 128) })
Mock.world.heroes = { linaFarm }
Mock.world.creeps = { fc1, fc2, fc3 }
local didFarmSp, farmSpKind = CO.OptimizeCombatAndFarmSpells(linaFarm)
assertTrue(didFarmSp and farmSpKind == "farm_spell_lina_dragon_slave", "CombatOptimizer accelerates farming with AoE spell on 3+ clustered creeps")

-- 6c. Conserves mana when below 52% mana!
linaFarm._mp = 300
local didLowMana = CO.OptimizeCombatAndFarmSpells(linaFarm)
assertTrue(not didLowMana, "CombatOptimizer conserves farming spell mana when below 52%")
end

--------------------------------------------------------------------------------
-- 23. Status/Anim/Blink Intel, Pump-Faking, Pre-Fall Tower Defense & Slot Swap
--------------------------------------------------------------------------------
do
section("23. Status/Anim/Blink Intel, Pump-Faking, Pre-Fall Defense & Slot Swap")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local CO = require(GetScriptDirectory() .. "/ImmortalAI/combat_optimizer")
local SV = require(GetScriptDirectory() .. "/ImmortalAI/survival")
local TD = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local AI = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
EI.ResetForTest(); CO.ResetForTest(); AI.ResetForTest(); MS.ResetForTest(); H.ResetCacheForTest()

-- 1. Enemy status modifier (BKB active) marks BKB on 90s CD EVEN when GetCooldownTimeRemaining returns 0!
Mock.world.gameTime = 1800; Mock.world.dotaTime = 1800
local myHero = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, hp = 1800, maxHp = 1800, loc = Vector(0, 0, 128),
    items = { [0] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true, cooldownReady = true }) },
})
local allyInBH = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 900, maxHp = 1200, loc = Vector(300, 0, 128),
    modifiers = { { name = "modifier_enigma_black_hole_pull", rem = 3.5 } },
})
local ePaBkb = Mock.NewUnit({
    name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5, hp = 1500, maxHp = 1600,
    loc = Vector(500, 0, 128), canBeSeen = true,
    items = { [0] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true, cooldownReady = true, cdRemaining = 0 }) },
    modifiers = { { name = "modifier_black_king_bar_immune", rem = 6.0 } },
})
Mock.world.currentBot = myHero
Mock.world.heroes = { myHero, allyInBH, ePaBkb }
Mock.world.creeps = {}
Mock.world.towers = {}
EI.Update(TEAM_RADIANT, true)
local paProf = EI.GetEnemyProfile(ePaBkb, TEAM_RADIANT)
assertTrue(paProf.hasBKB and (not paProf.hasBKBReady) and paProf.bkbCdRemaining >= 80,
    "EnemyIntel detects BKB on 90s CD from status modifier even when Valve hides GetCooldownTimeRemaining")

-- 2. Ally debuff scan marks fogged Enigma's Black Hole on 180s CD!
local bhCd = EI.GetAbilityCooldownRemaining("npc_dota_hero_enigma", "enigma_black_hole", TEAM_RADIANT)
assertTrue(bhCd >= 170, "EnemyIntel detects fogged Enigma Black Hole CD from ally debuff modifier")

-- 3. Position-jump Blink detection (>550u jump in 0.3s) marks AM Blink on CD!
local eAM = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_DIRE, pid = 6, hp = 1400, maxHp = 1500,
    loc = Vector(200, 200, 128), canBeSeen = true,
    abilities = { Mock.NewAbility({ name = "antimage_blink", level = 4, cooldownReady = true, cdRemaining = 0 }) },
})
Mock.world.heroes = { myHero, eAM }
H.ResetCacheForTest()
EI.Update(TEAM_RADIANT, true)
eAM._loc = Vector(1100, 200, 128) -- 900u blink jump!
Mock.world.gameTime = 1800.3; Mock.world.dotaTime = 1800.3
H.ResetCacheForTest()
EI.Update(TEAM_RADIANT, true)
local amJumpProf = EI.GetEnemyProfile(eAM, TEAM_RADIANT)
assertTrue(not amJumpProf.hasEscapeReady and amJumpProf.escapeCdRemaining >= 6,
    "EnemyIntel detects Anti-Mage Blink via sudden 900u position jump")

-- 4. Enemy cast animation wind-up triggers reactive BKB in survival.lua BEFORE stun lands!
EI.ResetForTest()
Mock.world.gameTime = 1810; Mock.world.dotaTime = 1810
local windLion = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 7, hp = 1000, maxHp = 1000,
    loc = Vector(450, 0, 128), canBeSeen = true,
    activeAbility = Mock.NewAbility({ name = "lion_impale", level = 4, castRange = 650 }),
})
windLion._casting = true
myHero._hp = 1500 -- Healthy! Normally wouldn't panic BKB, but Lion is mid-castpoint of Earth Spike!
Mock.world.heroes = { myHero, windLion }
EI.Update(TEAM_RADIANT, true)
local usedWindBkb, windAct = SV.TryClutchSave(myHero)
assertTrue(usedWindBkb and windAct == "clutch_bkb",
    "Survival pops reactive BKB when visible enemy begins cast animation wind-up")

-- 5. Anti-Whiff Cast-Cancel: Magnus mid-cast of RP with 0 enemies in range cancels to save 120s CD!
local magnus = Mock.NewUnit({
    name = "npc_dota_hero_magnataur", team = TEAM_RADIANT, pid = 2, hp = 1800, maxHp = 2000, loc = Vector(0, 0, 128),
    activeAbility = Mock.NewAbility({ name = "magnataur_reverse_polarity", level = 2, isUltimate = true }),
})
magnus._casting = true
local farTarget = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, loc = Vector(1200, 0, 128), canBeSeen = true })
Mock.world.currentBot = magnus
Mock.world.heroes = { magnus, farTarget }
local didWhiff, whiffKind = CO.TryCancelWhiffOrPumpFake(magnus)
assertTrue(didWhiff and whiffKind == "anti_whiff_magnataur_reverse_polarity",
    "CombatOptimizer cancels Magnus RP mid-castpoint when targets blink out of AoE (anti-whiff)")

-- 6. Intentional Offensive Pump-Fake: Magnus baits enemy BKB once, then commits real RP on 2nd cast!
EI.ResetForTest(); CO.ResetForTest()
Mock.world.gameTime = 1820; Mock.world.dotaTime = 1820
local bkbCarrier = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_DIRE, pid = 5, hp = 2000, maxHp = 2000,
    loc = Vector(300, 0, 128), canBeSeen = true,
    items = { [0] = Mock.NewAbility({ name = "item_black_king_bar", isItem = true, cooldownReady = true }) },
})
Mock.world.heroes = { magnus, bkbCarrier }
EI.Update(TEAM_RADIANT, true)
local didFakeUlt = CO.TryCancelWhiffOrPumpFake(magnus)
assertTrue(not didFakeUlt, "CombatOptimizer NEVER aborts teamfight ultimates (Magnus RP) via pump-fake")
local linaPF = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 2, hp = 1400, maxHp = 1500,
    loc = Vector(100, 0, 128),
    activeAbility = Mock.NewAbility({ name = "lina_light_strike_array", level = 4, isUltimate = false }),
})
linaPF._casting = true
Mock.world.heroes = { linaPF, bkbCarrier }
local didFake1 = CO.TryCancelWhiffOrPumpFake(linaPF)
assertTrue(not didFake1,
    "CombatOptimizer NEVER stutter-cancels normal spells (Lina Light Strike Array) mid-cast")
local didFake2 = CO.TryCancelWhiffOrPumpFake(linaPF)
assertTrue(not didFake2, "CombatOptimizer commits spells cleanly without stutter loops")

-- 7. Lane Ranged-Creep Spell Secure during BOT_MODE_LANING!
local midLina = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 680, maxHp = 700, mp = 400, maxMp = 500,
    loc = Vector(0, 0, 128), mode = BOT_MODE_LANING,
    abilities = {
        Mock.NewAbility({ name = "lina_dragon_slave", level = 2, damage = 170, castRange = 800, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
    },
})
local laneOpp = Mock.NewUnit({ name = "npc_dota_hero_puck", team = TEAM_DIRE, pid = 6, hp = 600, maxHp = 650, loc = Vector(450, 0, 128), canBeSeen = true })
local rangedCreep = Mock.NewUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, hp = 110, maxHp = 300, loc = Vector(400, 0, 128) })
Mock.world.currentBot = midLina
Mock.world.heroes = { midLina, laneOpp }
Mock.world.creeps = { rangedCreep }
local didSec, secKind = CO.OptimizeCombatAndFarmSpells(midLina)
assertTrue(didSec and secKind == "lane_secure_ranged_lina_dragon_slave",
    "CombatOptimizer secures contested lane ranged creep with Dragon Slave")

-- 8. Pre-Fall Tower Defense Engagement: initiates BEFORE Tier 3 falls when matched/ahead!
local radT3 = Mock.NewUnit({
    name = "dota_goodguys_tower3_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2000, maxHp = 2500, loc = Vector(-4600, -4100, 256),
})
Mock.world.towers = { [TEAM_RADIANT] = { [TOWER_MID_3] = radT3 } }
local defMars = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, hp = 1800, maxHp = 2000, loc = Vector(-4800, -4200, 256) })
local defLina = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 1200, maxHp = 1300, loc = Vector(-4850, -4250, 256) })
local siegeEn = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, hp = 1200, maxHp = 1300, loc = Vector(-3900, -3500, 256), canBeSeen = true })
Mock.world.currentBot = defMars
Mock.world.heroes = { defMars, defLina, siegeEn }
Mock.world.creeps = {}
MS.ResetForTest(); EI.ResetForTest()
local tdD, tdP = TD.EvaluateDefense(defMars, LANE_MID, 0.3)
assertTrue(tdD >= 0.90 and tdP ~= nil, "TowerDefense raises urgent desire (>=0.90) when enemy hits T3")
local didEngage = TD.ExecuteDefense(defMars, LANE_MID, tdP)
assertTrue(didEngage and defMars:GetTarget() == siegeEn,
    "TowerDefense decisively initiates onto T3 pusher BEFORE the tower falls")

-- 9. Adaptive Item Slot Replacement (replaces luxury Daedalus instead of bloating past 6 slots!)
AI.ResetForTest(); EI.ResetForTest()
Mock.world.gameTime = 1000; Mock.world.dotaTime = 1000
local slotCarry = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, loc = Vector(0, 0, 128) })
slotCarry.purchaseListInReverseOrder = { "item_greater_crit", "item_satanic", "item_black_king_bar", "item_power_treads" }
local ePA2 = Mock.NewUnit({ name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5, canBeSeen = true })
Mock.world.currentBot = slotCarry
Mock.world.heroes = { slotCarry, ePA2 }
EI.Update(TEAM_RADIANT, true)
local swapPick = AI.AdaptPurchaseList(slotCarry, 1, true)
assertTrue(swapPick ~= nil and swapPick.item == "item_monkey_king_bar" and swapPick.replaced == "item_greater_crit",
    "AdaptiveItems swaps out luxury Daedalus when injecting MKB so 6-slot build never overflows")
assertEq(#slotCarry.purchaseListInReverseOrder, 4, "AdaptiveItems preserves exact 4-item remaining queue length via slot swap")
end

--------------------------------------------------------------------------------
-- 24. Math-Driven 3s Retreat TP & Siege-Creep Group Tower Push
--------------------------------------------------------------------------------
do
section("24. Math-Driven 3s Retreat TP & Siege-Creep Group Tower Push")
local SV = require(GetScriptDirectory() .. "/ImmortalAI/survival")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
EI.ResetForTest(); MS.ResetForTest(); H.ResetCacheForTest()

Mock.world.gameTime = 900; Mock.world.dotaTime = 900
local tpScroll = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local escHero = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_RADIANT, pid = 1, level = 11,
    hp = 950, maxHp = 1100, ms = 320, loc = Vector(1500, 1500, 128), mode = BOT_MODE_RETREAT,
    items = { [15] = tpScroll },
})
local lionStun = Mock.NewAbility({ name = "lion_impale", level = 4, castRange = 650, cooldownReady = true, cdRemaining = 0 })
local chaser = Mock.NewUnit({
    name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 5, level = 10,
    hp = 1000, maxHp = 1000, ms = 355, attackDmg = 65, attackRange = 600,
    loc = Vector(1950, 1500, 128), canBeSeen = true,
    abilities = { lionStun },
})
Mock.world.currentBot = escHero
Mock.world.heroes = { escHero, chaser }
Mock.world.creeps = {}
Mock.world.towers = {}

-- 1a. Refuses Retreat TP when enemy has ready TP cancel!
EI.Update(TEAM_RADIANT, true)
local tp1 = SV.EvaluateRetreatTP(escHero)
assertTrue((not tp1.shouldTP) and tp1.reason == "enemy_tp_cancel_ready",
    "RetreatTP refuses TP when chaser has ready stun/TP cancel")

-- 1b. Now Lion's stun is ON COOLDOWN, Lion is faster (355 vs 320 -> cannot outrun), and Sniper survives 3s dmg!
lionStun._cooldownReady = false; lionStun._cdRemaining = 10
Mock.world.gameTime = 902; Mock.world.dotaTime = 902
H.ResetCacheForTest(); EI.Update(TEAM_RADIANT, true)
local tp2 = SV.EvaluateRetreatTP(escHero)
assertTrue(tp2.shouldTP and tp2.reason == "safe_3s_escape_tp",
    "RetreatTP triggers when enemy has no TP cancel, bot survives 3s dmg, and cannot outrun")

-- 1c. Refuses Retreat TP when 3s incoming damage kills bot during the 3-second channel!
escHero._hp = 120
local tp3 = SV.EvaluateRetreatTP(escHero)
assertTrue((not tp3.shouldTP) and tp3.reason == "dies_during_3s_tp_channel",
    "RetreatTP refuses TP when 3s incoming damage is lethal during channel")

-- 1d. Refuses Retreat TP when bot can simply OUTRUN a slower enemy (no gap-closer, out of attack range)!
escHero._hp = 950; escHero._ms = 420
chaser._ms = 300; chaser._attackRange = 150; chaser._loc = Vector(2250, 1500, 128)
H.ResetCacheForTest(); EI.Update(TEAM_RADIANT, true)
local tp4 = SV.EvaluateRetreatTP(escHero)
assertTrue((not tp4.shouldTP) and tp4.reason == "can_outrun_save_tp",
    "RetreatTP saves 100g TP scroll when bot can simply outrun chaser")

-- 2. Coordinated Early/Mid Siege-Creep & Tower-Damage Group Push!
MS.ResetForTest(); H.ResetCacheForTest()
Mock.world.gameTime = 620; Mock.world.dotaTime = 620 -- 10:20 catapult wave!
local direMidT1 = Mock.NewUnit({
    name = "dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true,
    hp = 1600, maxHp = 1800, loc = Vector(600, 500, 128),
})
local direMidT2 = Mock.NewUnit({
    name = "dota_badguys_tower2_mid", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(2600, 2100, 128),
})
Mock.world.towers = {
    [TEAM_DIRE] = { [TOWER_MID_1] = direMidT1, [TOWER_MID_2] = direMidT2 },
    [TEAM_RADIANT] = {},
}
local pAlly1 = Mock.NewUnit({ name = "npc_dota_hero_dragon_knight", team = TEAM_RADIANT, pid = 1, hp = 1200, maxHp = 1200, loc = Vector(-200, -100, 128) })
local pAlly2 = Mock.NewUnit({ name = "npc_dota_hero_shadow_shaman", team = TEAM_RADIANT, pid = 4, hp = 800,  maxHp = 800,  loc = Vector(-300, -150, 128) })
local pAlly3 = Mock.NewUnit({ name = "npc_dota_hero_lion",          team = TEAM_RADIANT, pid = 3, hp = 800,  maxHp = 800,  loc = Vector(-400, -200, 128) })
local siegeCreep = Mock.NewUnit({
    name = "npc_dota_creep_goodguys_siege", team = TEAM_RADIANT, isHero = false,
    hp = 900, maxHp = 900, loc = Vector(100, 100, 128),
})
Mock.world.currentBot = pAlly1
Mock.world.heroes = { pAlly1, pAlly2, pAlly3 }
Mock.world.creeps = { siegeCreep }
local sp = MS.EvaluateSiegePushWindow(TEAM_RADIANT, "EVEN", 5, 5, 0)
assertTrue(sp.active and sp.lane == LANE_MID and sp.hasSiegeCreep and sp.reason == "siege_creep_tower_push",
    "MacroStrategy calls coordinated Siege-Creep group push on Mid T1")

local midPushD = MS.AdjustPushDesire(pAlly1, LANE_MID, 0.35)
assertTrue(midPushD >= 0.80, "AdjustPushDesire boosts Mid push (>=0.80) so teammates gang up behind Catapult")

-- Without a siege creep AND without high tower-melt damage (low-push heroes), should NOT force group push!
local lowP1 = Mock.NewUnit({ name = "npc_dota_hero_puck", team = TEAM_RADIANT, pid = 1, hp = 900, maxHp = 900, attackDmg = 60, loc = Vector(-200, -100, 128) })
local lowP2 = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3, hp = 800, maxHp = 800, attackDmg = 55, loc = Vector(-300, -150, 128) })
Mock.world.heroes = { lowP1, lowP2 }
Mock.world.creeps = {}
H.ResetCacheForTest()
local spNo = MS.EvaluateSiegePushWindow(TEAM_RADIANT, "EVEN", 5, 5, 0)
assertTrue(not spNo.active, "MacroStrategy refuses early tower group-push without siege creep or tower-melt damage")
end

--------------------------------------------------------------------------------
-- 25. Patch 7.42 Roshan Pit Alignment & Vision-Maximizing Next-Fight Warding
--------------------------------------------------------------------------------
do
section("25. Patch 7.42 Roshan Pit Alignment & Vision-Maximizing Next-Fight Warding")
local FO = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
local WI = require(GetScriptDirectory() .. "/ImmortalAI/ward_intel")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
WI.ResetForTest(); MS.ResetForTest(); H.ResetCacheForTest()

-- 1. Patch 7.42a Roshan Pit Day/Night Alignment: Daytime = TOP pit (-2984, 2349), Nighttime = BOT pit (2980, -2816)
Mock.world.gameTime = 1210; Mock.world.dotaTime = 1210 -- 20:10 = Daytime
local dayPit = FO.GetRoshanPitLocation()
assertTrue(dayPit.x < 0 and dayPit.y > 0, "Patch 7.42a Daytime Roshan pit is TOP river pit (NW)")

Mock.world.gameTime = 920; Mock.world.dotaTime = 920 -- 15:20 = Nighttime
local nightPit = FO.GetRoshanPitLocation()
assertTrue(nightPit.x > 0 and nightPit.y < 0, "Patch 7.42a Nighttime Roshan pit is BOTTOM river pit (SE)")

-- 2. Roshan Desire refuses forcing Roshan when >=2 enemies are actively contesting inside the pit
Mock.world.gameTime = 1220; Mock.world.dotaTime = 1220 -- 20:20 Daytime (Top pit)
local rBot = Mock.NewUnit({ name = "npc_dota_hero_ursa", team = TEAM_RADIANT, pid = 0, hp = 1500, maxHp = 1600, loc = Vector(-2800, 2200, 128) })
local rE1  = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_DIRE, pid = 5, hp = 1800, maxHp = 1800, loc = Vector(-2900, 2300, 128), canBeSeen = true })
local rE2  = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, hp = 1400, maxHp = 1400, loc = Vector(-3000, 2400, 128), canBeSeen = true })
Mock.world.currentBot = rBot
Mock.world.heroes = { rBot, rE1, rE2 }
Mock.world.towers = {}
MS.ResetForTest(); H.ResetCacheForTest()
local rContestD = FO.EvaluateRoshanDesire(rBot, 0.0)
assertTrue(rContestD <= 0.25, "EvaluateRoshanDesire refuses forcing Roshan when >=2 enemies contest the pit")

-- 3. Elevated Eye Cliff reachability: ALLOWS impassable High-Ground Eye Cliffs when walkable ground exists within cast range!
local cliffLoc = Vector(-4335, -1036, 655)
Mock.world.heightFn = function(loc)
    if math.abs(loc.x - cliffLoc.x) < 120 and math.abs(loc.y - cliffLoc.y) < 120 then return 5 end
    if math.abs(loc.x - 100) < 120 and math.abs(loc.y - 100) < 120 then return 1 end
    return 3
end
Mock.world.passableFn = function(loc)
    -- Cliff pillar center is impassable, surrounding ground at 340u IS passable!
    if math.abs(loc.x - cliffLoc.x) < 120 and math.abs(loc.y - cliffLoc.y) < 120 then return false end
    return true
end
assertTrue(WI.IsWardLocReachable(cliffLoc),
    "WardIntel accepts impassable High-Ground Eye Cliffs when walkable ground exists within 500u cast range")

-- 4. Vision Maximization: High-Ground Eye Cliff massively outscores low-ground river basin & overlapping spots
Mock.world.wards = {}
Mock.world.towers = {}
local cliffVision = WI.EstimateVisionScore(TEAM_RADIANT, cliffLoc, true)
local riverVision = WI.EstimateVisionScore(TEAM_RADIANT, Vector(100, 100, 128), false)
assertTrue(cliffVision > riverVision + 60,
    "EstimateVisionScore strongly prefers 360-degree Eye Cliff over blind low-ground river basin")

-- Overlapping allied Observer penalty
local existingObs = Mock.NewUnit({ name = "npc_dota_observer_wards", team = TEAM_RADIANT, isHero = false, loc = Vector(-4100, -1000, 256) })
Mock.world.wards = { existingObs }
local overlappedVision = WI.EstimateVisionScore(TEAM_RADIANT, cliffLoc, true)
assertTrue(overlappedVision < cliffVision - 60,
    "EstimateVisionScore heavily penalizes placing an Observer overlapping an existing allied Observer")
Mock.world.wards = {}

-- 5. Next-Fight Ward Placement: Picks high-ground ward overlooking the predicted Next Fight (Offensive Siege Tower)
--    even when a bad low-ground ward is much closer to the support!
Mock.world.gameTime = 1100; Mock.world.dotaTime = 1100 -- 18:20
local direMidT2 = Mock.NewUnit({
    name = "dota_badguys_tower2_mid", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(2500, 2100, 256),
})
local radMidT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1800, maxHp = 1800, loc = Vector(-1600, -1500, 256),
})
local radTopT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_top", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1800, maxHp = 1800, loc = Vector(-6200, 1800, 256),
})
local radBotT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_bot", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1800, maxHp = 1800, loc = Vector(4900, -6100, 256),
})
local radMidT2 = Mock.NewUnit({
    name = "dota_goodguys_tower2_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-3500, -2800, 256),
})
local radMidT3 = Mock.NewUnit({
    name = "dota_goodguys_tower3_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-4600, -4100, 256),
})
local radTopT2 = Mock.NewUnit({
    name = "dota_goodguys_tower2_top", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-6200, -800, 256),
})
local radTopT3 = Mock.NewUnit({
    name = "dota_goodguys_tower3_top", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-6500, -3400, 256),
})
local radBotT2 = Mock.NewUnit({
    name = "dota_goodguys_tower2_bot", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-500, -6100, 256),
})
local radBotT3 = Mock.NewUnit({
    name = "dota_goodguys_tower3_bot", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2500, maxHp = 2500, loc = Vector(-3900, -6100, 256),
})
Mock.world.towers = {
    [TEAM_RADIANT] = {
        [TOWER_TOP_1] = radTopT1, [TOWER_TOP_2] = radTopT2, [TOWER_TOP_3] = radTopT3,
        [TOWER_MID_1] = radMidT1, [TOWER_MID_2] = radMidT2, [TOWER_MID_3] = radMidT3,
        [TOWER_BOT_1] = radBotT1, [TOWER_BOT_2] = radBotT2, [TOWER_BOT_3] = radBotT3,
    },
    [TEAM_DIRE] = {
        [TOWER_MID_2] = direMidT2, -- Radiant dominates tower count -> offensive siege on Dire Mid T2!
    },
}
local wSupp = Mock.NewUnit({ name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, hp = 900, maxHp = 900, loc = Vector(300, 200, 128) })
local wCarry = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, hp = 1600, maxHp = 1600, loc = Vector(1200, 1000, 128), items = { [0] = Mock.NewAbility({ name = "item_aegis", isItem = true }) } })
Mock.world.currentBot = wSupp
Mock.world.heroes = { wSupp, wCarry }
Mock.world.heightFn = function(loc)
    -- Siege cliff at (2800, 2700) is elevated (5), while nearby river spot (100, 100) is low (1)
    if math.abs(loc.x - 2800) < 120 and math.abs(loc.y - 2700) < 120 then return 5 end
    if math.abs(loc.x - 100) < 120 and math.abs(loc.y - 100) < 120 then return 1 end
    return 3
end
Mock.world.passableFn = nil
MS.ResetForTest(); WI.ResetForTest(); H.ResetCacheForTest()

local fz = WI.PredictNextFightZone(TEAM_RADIANT)
assertEq(fz.reason, "offensive_siege_fight", "PredictNextFightZone identifies upcoming Offensive Siege fight when Dominating with Aegis")

local badNearSpot  = { location = Vector(100, 100, 128) }    -- Only 220u from support, but low-ground river!
local siegeCliff   = { location = Vector(2800, 2700, 655) }  -- High-ground Eye Cliff overlooking Dire Mid T2 siege fight!
local chosenWard = WI.ChooseBestObserverSpot(wSupp, { badNearSpot, siegeCliff }, false)
assertTrue(chosenWard == siegeCliff,
    "ChooseBestObserverSpot picks High-Ground Next-Fight Siege Cliff over closer low-ground ward")

Mock.world.heightFn = nil
Mock.world.passableFn = nil
end

--------------------------------------------------------------------------------
-- 26. Map-Expansion Tower Pushes, Conquered-Map Farming, Stacking & Lane Chase-vs-Farm
--------------------------------------------------------------------------------
do
section("26. Map-Expansion Tower Pushes, Conquered-Map Farming, Stacking & Lane Chase-vs-Farm")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local FO = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
local LB = require(GetScriptDirectory() .. "/ImmortalAI/laning_brain")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
MS.ResetForTest(); LB.ResetForTest(); H.ResetCacheForTest()

-- 1. Map-Expansion Tower Push: groups teammates onto Mid T1 first, then Enemy Safelane T1 (Dire Top for Radiant)!
Mock.world.gameTime = 720; Mock.world.dotaTime = 720 -- 12:00
local dMidT1 = Mock.NewUnit({ name = "dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector(600, 500, 128) })
local dTopT1 = Mock.NewUnit({ name = "dota_badguys_tower1_top", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector(-4600, 6000, 128) })
local dBotT1 = Mock.NewUnit({ name = "dota_badguys_tower1_bot", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector(6200, -1800, 128) })
Mock.world.towers = {
    [TEAM_DIRE] = { [TOWER_MID_1] = dMidT1, [TOWER_TOP_1] = dTopT1, [TOWER_BOT_1] = dBotT1 },
    [TEAM_RADIANT] = {},
}
local mA1 = Mock.NewUnit({ name = "npc_dota_hero_dragon_knight", team = TEAM_RADIANT, pid = 1, hp = 1300, maxHp = 1300, loc = Vector(-500, -400, 128) })
local mA2 = Mock.NewUnit({ name = "npc_dota_hero_jakiro",        team = TEAM_RADIANT, pid = 4, hp = 950,  maxHp = 950,  loc = Vector(-900, -700, 128) })
local mA3 = Mock.NewUnit({ name = "npc_dota_hero_sven",          team = TEAM_RADIANT, pid = 0, hp = 1400, maxHp = 1400, loc = Vector(-1500, 1200, 128) })
local mA4 = Mock.NewUnit({ name = "npc_dota_hero_lion",          team = TEAM_RADIANT, pid = 3, hp = 850,  maxHp = 850,  loc = Vector(-1200, 800, 128) })
Mock.world.currentBot = mA1
Mock.world.heroes = { mA1, mA2, mA3, mA4 }
Mock.world.creeps = {}
local exp1 = MS.EvaluateMapExpansionPush(TEAM_RADIANT, "EVEN", 5, 5, 0)
assertTrue(exp1.active and exp1.lane == LANE_MID and exp1.reason == "map_expansion_t1_push",
    "MapExpansionPush rallies team onto Enemy Mid T1 first to unlock river & jungle")

local expMidD = MS.AdjustPushDesire(mA1, LANE_MID, 0.30)
local expBotD = MS.AdjustPushDesire(mA1, LANE_BOT, 0.30)
assertTrue(expMidD >= 0.78 and expBotD < 0.25,
    "AdjustPushDesire boosts chosen expansion lane (>=0.78) and trims other lanes so team pushes together")

-- Once Mid T1 falls, Radiant prioritizes Dire Top T1 (enemy safelane) to open enemy main jungle!
Mock.world.towers[TEAM_DIRE][TOWER_MID_1] = nil
mA1._loc = Vector(-2000, 3200, 128); mA2._loc = Vector(-2200, 3400, 128); mA3._loc = Vector(-2500, 3600, 128)
MS.ResetForTest(); H.ResetCacheForTest()
local exp2 = MS.EvaluateMapExpansionPush(TEAM_RADIANT, "EVEN", 5, 5, 0)
assertTrue(exp2.active and exp2.lane == LANE_TOP,
    "MapExpansionPush shifts to Enemy Safelane T1 (Dire Top) after Mid T1 falls to unlock enemy jungle")

-- 2. Conquered-Map Camp Routing: once enemy towers fall & enemies show elsewhere, farming core prefers safe conquered enemy-side camp!
Mock.world.gameTime = 1100; Mock.world.dotaTime = 1100
local radT1M = Mock.NewUnit({ name = "dota_goodguys_tower1_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector(-1600, -1500, 256) })
local radT2M = Mock.NewUnit({ name = "dota_goodguys_tower2_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true, hp = 2500, maxHp = 2500, loc = Vector(-3500, -2800, 256) })
local radT1T = Mock.NewUnit({ name = "dota_goodguys_tower1_top", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector(-6200,  1800, 256) })
local radT1B = Mock.NewUnit({ name = "dota_goodguys_tower1_bot", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true, hp = 1800, maxHp = 1800, loc = Vector( 4900, -6100, 256) })
Mock.world.towers = {
    [TEAM_RADIANT] = { [TOWER_MID_1] = radT1M, [TOWER_MID_2] = radT2M, [TOWER_TOP_1] = radT1T, [TOWER_BOT_1] = radT1B },
    [TEAM_DIRE]    = { [TOWER_BOT_1] = dBotT1 }, -- Dire lost outer towers -> Radiant expanded map!
}
local farmCore = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 13, hp = 1600, maxHp = 1600, loc = Vector(0, 0, 128) })
-- Enemies showing far away at bot/base -> enemy-side camp at (1400, 1400) is completely safe!
local farE1 = Mock.NewUnit({ name = "npc_dota_hero_axe",  team = TEAM_DIRE, pid = 5, loc = Vector(6000, -5500, 128), canBeSeen = true })
local farE2 = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 6, loc = Vector(5800, -5200, 128), canBeSeen = true })
local farE3 = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 7, loc = Vector(6100, -5400, 128), canBeSeen = true })
Mock.world.currentBot = farmCore
Mock.world.heroes = { farmCore, farE1, farE2, farE3 }
MS.ResetForTest(); H.ResetCacheForTest()
local ownCamp   = { type = "large", cattr = { location = Vector(-1400, -1400, 128), speed = 2 } }
local enemyCamp = { type = "large", cattr = { location = Vector( 1400,  1400, 128), speed = 2 } }
local pickedCamp = FO.SelectBestFarmCamp(farmCore, { ownCamp, enemyCamp })
assertTrue(pickedCamp == enemyCamp,
    "SelectBestFarmCamp farms safe conquered enemy-side camp to expand map economy & starve enemies")

-- 3. Core Self-Stacking (:53 aggro -> :55 pull) & Support Camp Stacking (:50 approach -> :53 aggro -> :55 pull)
Mock.world.gameTime = 653; Mock.world.dotaTime = 653 -- 10:53
local bigNeutral = Mock.NewUnit({ name = "npc_dota_neutral_centaur_khan", team = TEAM_NEUTRAL, isHero = false, hp = 1400, maxHp = 1400, loc = Vector(-3750, -850, 256) })
local pullLoc53, phase53, targ53 = FO.ShouldSelfStackCamp(farmCore, Vector(-3750, -850, 256), { bigNeutral })
assertTrue(pullLoc53 ~= nil and phase53 == "aggro" and targ53 == bigNeutral,
    "ShouldSelfStackCamp triggers aggro hit at :53 when camp cannot die before :00")

Mock.world.gameTime = 655; Mock.world.dotaTime = 655 -- 10:55
local pullLoc55, phase55 = FO.ShouldSelfStackCamp(farmCore, Vector(-3750, -850, 256), { bigNeutral })
assertTrue(pullLoc55 ~= nil and phase55 == "pull",
    "ShouldSelfStackCamp pulls neutrals out of spawn box at :55")

local stackSupp = Mock.NewUnit({ name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, hp = 800, maxHp = 800, loc = Vector(-3200, -500, 256) })
Mock.world.currentBot = stackSupp
Mock.world.heroes = { stackSupp, farmCore }
Mock.world.neutrals = { bigNeutral }
local campsTable = { { type = "ancient", cattr = { location = Vector(-3750, -850, 256), type = "ancient" } } }

Mock.world.gameTime = 650; Mock.world.dotaTime = 650 -- 10:50
local st50 = FO.EvaluateSupportStack(stackSupp, 5, campsTable)
assertTrue(st50.active and st50.phase == "approach", "EvaluateSupportStack approaches camp at :50")

Mock.world.gameTime = 653; Mock.world.dotaTime = 653 -- 10:53
stackSupp._loc = Vector(-3600, -800, 256)
local st53 = FO.EvaluateSupportStack(stackSupp, 5, campsTable)
assertTrue(st53.active and st53.phase == "aggro" and st53.target == bigNeutral,
    "EvaluateSupportStack attacks neutral at :53 to aggro camp")

Mock.world.gameTime = 655; Mock.world.dotaTime = 655 -- 10:55
local st55 = FO.EvaluateSupportStack(stackSupp, 5, campsTable)
assertTrue(st55.active and st55.phase == "pull" and st55.moveLoc ~= nil,
    "EvaluateSupportStack runs out of spawn box at :55 to stack for core")

local stCarryNo = FO.EvaluateSupportStack(farmCore, 1, campsTable)
assertTrue(not stCarryNo.active, "EvaluateSupportStack stays dedicated to Pos 4/5 supports (cores self-stack in mode_farm)")

-- 4. In-Lane Chase for Kill Completion vs Return to Farming Calculator!
Mock.world.gameTime = 240; Mock.world.dotaTime = 240 -- 4:00 laning
local spinAb = Mock.NewAbility({ name = "juggernaut_blade_fury", level = 3, damage = 320, castRange = 250, cooldownReady = true })
local laneCore = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, level = 5,
    hp = 850, maxHp = 900, ms = 325, attackDmg = 72, attackRange = 150,
    loc = Vector(2000, -4000, 128), abilities = { spinAb },
})
local dyingCreep1 = Mock.NewUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, hp = 90, maxHp = 300, loc = Vector(2150, -4000, 128) })
local dyingCreep2 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee",  team = TEAM_DIRE, isHero = false, hp = 110, maxHp = 550, loc = Vector(2100, -4050, 128) })

-- 4a. Low-HP catchable lane enemy -> COMMIT to complete the kill!
local lowEnemy = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_DIRE, pid = 5, level = 4,
    hp = 160, maxHp = 650, ms = 285, loc = Vector(2200, -4000, 128), canBeSeen = true,
})
Mock.world.currentBot = laneCore
Mock.world.heroes = { laneCore, lowEnemy }
Mock.world.creeps = { dyingCreep1, dyingCreep2 }
Mock.world.towers = {}
local chaseYes = LB.ShouldChaseKillOrReturnToFarm(laneCore, lowEnemy)
assertTrue(chaseYes.shouldChase and chaseYes.reason == "complete_lethal_lane_kill",
    "ShouldChaseKillOrReturnToFarm commits decisively when lane kill is completable")

-- 4b. Faster escaping enemy while dying creeps wait -> ABORT chase and return to lane farming!
local fastEnemy = Mock.NewUnit({
    name = "npc_dota_hero_windrunner", team = TEAM_DIRE, pid = 6, level = 5,
    hp = 520, maxHp = 750, ms = 390, loc = Vector(2550, -4000, 128), canBeSeen = true,
})
Mock.world.heroes = { laneCore, fastEnemy }
local chaseNo = LB.ShouldChaseKillOrReturnToFarm(laneCore, fastEnemy)
assertTrue((not chaseNo.shouldChase) and chaseNo.reason == "cannot_catch_return_to_farm",
    "ShouldChaseKillOrReturnToFarm aborts futile chase and returns to farm dying lane creeps")

-- 4c. Enemy retreats under enemy tower with non-overwhelming kill ratio -> ABORT dive and return to lane farm!
local safeTower = Mock.NewUnit({
    name = "dota_badguys_tower1_bot", team = TEAM_DIRE, isHero = false, isTower = true, isBuilding = true,
    hp = 1800, maxHp = 1800, loc = Vector(2650, -4000, 128),
})
local towerEnemy = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 7, level = 5,
    hp = 450, maxHp = 900, ms = 315, loc = Vector(2300, -4000, 128), canBeSeen = true,
})
Mock.world.heroes = { laneCore, towerEnemy }
Mock.world.towers = { [TEAM_DIRE] = { [TOWER_BOT_1] = safeTower } }
local chaseTowerNo = LB.ShouldChaseKillOrReturnToFarm(laneCore, towerEnemy)
assertTrue((not chaseTowerNo.shouldChase) and chaseTowerNo.reason == "enemy_under_tower_return_farm",
    "ShouldChaseKillOrReturnToFarm refuses bad early tower dive and returns to lane farming")
end

--------------------------------------------------------------------------------
-- 27. Signature Hero Mastery (6 Heroes: Detailed Mechanics & Conditional Builds)
--------------------------------------------------------------------------------
(function()
section("27. Signature Hero Mastery (6 Heroes: Detailed Mechanics & Conditional Builds)")
local HM = require(GetScriptDirectory() .. "/ImmortalAI/hero_mastery")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
HM.ResetForTest(); EI.ResetForTest(); MS.ResetForTest(); H.ResetCacheForTest()

local function hasRec(recs, itemName)
    for i = 1, #recs do
        if recs[i].item == itemName then return true end
    end
    return false
end

-- 1. JUGGERNAUT: Spin-TP Escape (with no BKB-pierce cancel) + Refuses vs Axe/Beastmaster + Conditional Build
Mock.world.gameTime = 950; Mock.world.dotaTime = 950
local spinAb = Mock.NewAbility({ name = "juggernaut_blade_fury", level = 4, cooldownReady = true })
local juggTP = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local jugg = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, level = 12,
    hp = 450, maxHp = 1200, loc = Vector(1000, 1000, 128),
    abilities = { spinAb }, items = { [15] = juggTP },
})
local eLina = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, hp = 1100, maxHp = 1100, loc = Vector(1400, 1000, 128), canBeSeen = true })
local eLion = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 6, hp = 900,  maxHp = 900,  loc = Vector(1350, 1100, 128), canBeSeen = true })
Mock.world.currentBot = jugg
Mock.world.heroes = { jugg, eLina, eLion }
Mock.world.creeps = {}
Mock.world.towers = {}

local usedJ1, actJ1 = HM.ExecuteMasteryMechanics(jugg)
assertTrue(usedJ1 and actJ1 == "jugg_spin_tp_initiate", "Juggernaut initiates Spin-TP when threatened with no BKB-pierce stun nearby")
-- Next tick while spinning -> immediately channels TP to Fountain!
table.insert(jugg._modifiers, { name = "modifier_juggernaut_blade_fury" })
spinAb._cooldownReady = false
local usedJ2, actJ2 = HM.ExecuteMasteryMechanics(jugg)
assertTrue(usedJ2 and actJ2 == "jugg_spin_tp_channel", "Juggernaut immediately channels TP Scroll during Blade Fury for Spin-TP escape")

-- Conditional Itemization: BFury vs Phantom Lancer, Mjollnir vs high-armor Terrorblade/DK, Nullifier vs Necro
local jRecsPL = HM.EvaluateMasteryItems(jugg, 1, { npc_dota_hero_phantom_lancer = true, npc_dota_hero_necrolyte = true }, {})
assertTrue(hasRec(jRecsPL, "item_bfury") and hasRec(jRecsPL, "item_nullifier"),
    "Juggernaut chooses Battle Fury vs illusions (PL) and Nullifier vs Ghost/Necro")
local jRecsArmor = HM.EvaluateMasteryItems(jugg, 1, { npc_dota_hero_dragon_knight = true, npc_dota_hero_axe = true }, {})
assertTrue(hasRec(jRecsArmor, "item_mjollnir"),
    "Juggernaut switches to Mjollnir vs high-armor tempo enemies (DK/Axe)")

-- 2. EMBER SPIRIT: Mid-Sleight Searing Chains Combo + Eul's vs Silence
local chainsAb  = Mock.NewAbility({ name = "ember_spirit_searing_chains", level = 4, cooldownReady = true })
local sleightAb = Mock.NewAbility({ name = "ember_spirit_sleight_of_fist", level = 4, cooldownReady = true })
local ember = Mock.NewUnit({
    name = "npc_dota_hero_ember_spirit", team = TEAM_RADIANT, pid = 1, level = 12,
    hp = 1100, maxHp = 1200, loc = Vector(1200, 1000, 128),
    abilities = { chainsAb, sleightAb },
    modifiers = { { name = "modifier_ember_spirit_sleight_of_fist_caster" } },
})
Mock.world.currentBot = ember
Mock.world.heroes = { ember, eLina }
local usedE1, actE1 = HM.ExecuteMasteryMechanics(ember)
assertTrue(usedE1 and actE1 == "ember_sleight_chains_combo",
    "Ember Spirit fires Searing Chains mid-Sleight-of-Fist for instant root combo")
local eRecsSil = HM.EvaluateMasteryItems(ember, 2, { npc_dota_hero_silencer = true, npc_dota_hero_zuus = true, npc_dota_hero_lina = true }, {})
assertTrue(hasRec(eRecsSil, "item_cyclone") and hasRec(eRecsSil, "item_mage_slayer"),
    "Ember Spirit builds Eul's vs Silence and Mage Slayer vs heavy magic burst")

-- 3. PUCK: Phase Shift -> Blink Escape + Blink -> Waning Rift -> Dream Coil
local phaseAb = Mock.NewAbility({ name = "puck_phase_shift", level = 4, cooldownReady = true })
local riftAb  = Mock.NewAbility({ name = "puck_waning_rift", level = 4, cooldownReady = true })
local coilAb  = Mock.NewAbility({ name = "puck_dream_coil",  level = 2, cooldownReady = true })
local pBlink  = Mock.NewAbility({ name = "item_blink", isItem = true, cooldownReady = true })
local puck = Mock.NewUnit({
    name = "npc_dota_hero_puck", team = TEAM_RADIANT, pid = 1, level = 12,
    hp = 450, maxHp = 1100, loc = Vector(1200, 1000, 128),
    abilities = { phaseAb, riftAb, coilAb }, items = { [0] = pBlink },
    modifiers = { { name = "modifier_puck_phase_shift" } },
})
Mock.world.currentBot = puck
Mock.world.heroes = { puck, eLina, eLion }
local usedP1, actP1 = HM.ExecuteMasteryMechanics(puck)
assertTrue(usedP1 and actP1 == "puck_phase_shift_blink_escape",
    "Puck instantly Blinks out of Phase Shift for untouchable escape")

-- Healthy Puck initiates Blink -> Waning Rift (silence first!) onto 2 clustered enemies
puck._modifiers = {}
puck._hp = 1050
puck._loc = Vector(500, 1000, 128) -- 900u away from Lina+Lion cluster
local pAlly = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, hp = 1500, maxHp = 1500, loc = Vector(700, 1000, 128) })
Mock.world.heroes = { puck, pAlly, eLina, eLion }
local usedP2, actP2 = HM.ExecuteMasteryMechanics(puck)
assertTrue(usedP2 and actP2 == "puck_blink_initiate_combo",
    "Puck Blinks into 2-enemy cluster to initiate Waning Rift -> Dream Coil")

-- 4. MARS: Arena of Blood -> Instant Spear-into-Arena-Wall Pin + Conditional Pipe vs Crimson
local spearAb  = Mock.NewAbility({ name = "mars_spear", level = 4, cooldownReady = true })
local arenaAb  = Mock.NewAbility({ name = "mars_arena_of_blood", level = 2, cooldownReady = true })
local mars = Mock.NewUnit({
    name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, level = 12,
    hp = 1600, maxHp = 1800, loc = Vector(1250, 1020, 128),
    abilities = { spearAb, arenaAb },
})
Mock.world.currentBot = mars
Mock.world.heroes = { mars, pAlly, eLina, eLion }
local usedM1, actM1 = HM.ExecuteMasteryMechanics(mars)
assertTrue(usedM1 and actM1 == "mars_arena_of_blood_initiate", "Mars drops Arena of Blood on 2-enemy cluster")
arenaAb._cooldownReady = false
local usedM2, actM2 = HM.ExecuteMasteryMechanics(mars)
assertTrue(usedM2 and actM2 == "mars_arena_spear_wall_pin", "Mars immediately Spears trapped enemy outward into Arena wall")
local mRecsMagic = HM.EvaluateMasteryItems(mars, 3, { npc_dota_hero_zuus = true, npc_dota_hero_lina = true }, {})
local mRecsPhys  = HM.EvaluateMasteryItems(mars, 3, { npc_dota_hero_sniper = true, npc_dota_hero_drow_ranger = true }, {})
assertTrue(hasRec(mRecsMagic, "item_pipe") and hasRec(mRecsPhys, "item_crimson_guard"),
    "Mars adapts build: Pipe vs magic burst, Crimson Guard vs ranged physical carries")

-- 5. AXE: Frame-Tight Culling Blade Execute (Pierces Shallow Grave!) + Blade Mail -> Call on BKB carry
local callAb = Mock.NewAbility({ name = "axe_berserkers_call", level = 4, cooldownReady = true })
local cullAb = Mock.NewAbility({ name = "axe_culling_blade",   level = 2, cooldownReady = true })
local axeBM  = Mock.NewAbility({ name = "item_blade_mail", isItem = true, cooldownReady = true })
local axe = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2, level = 12,
    hp = 1700, maxHp = 1900, loc = Vector(1200, 1000, 128),
    abilities = { callAb, cullAb }, items = { [0] = axeBM },
})
local gravedEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_DIRE, pid = 5, level = 12,
    hp = 310, maxHp = 1800, loc = Vector(1400, 1000, 128), canBeSeen = true,
    modifiers = { { name = "modifier_dazzle_shallow_grave" } },
})
Mock.world.currentBot = axe
Mock.world.heroes = { axe, gravedEnemy }
local usedA1, actA1 = HM.ExecuteMasteryMechanics(axe)
assertTrue(usedA1 and actA1 == "axe_culling_blade_execute",
    "Axe executes 310 HP Shallow-Graved enemy instantly with lvl-2 Culling Blade (350 threshold)")
cullAb._cooldownReady = false
gravedEnemy._hp = 1400; gravedEnemy._modifiers = { { name = "modifier_black_king_bar_immune" } }
local usedA2, actA2 = HM.ExecuteMasteryMechanics(axe)
assertTrue(usedA2 and actA2 == "axe_blademail_berserkers_call",
    "Axe pops Blade Mail + Berserker's Call onto BKB-active carry")

-- 6. ORACLE: Clutch Lethal False Promise + 2x Purifying Flames Heal Stacking + Conditional Aeon vs PA
local qPurge  = Mock.NewAbility({ name = "oracle_fortunes_end",     level = 4, cooldownReady = true })
local wEdict  = Mock.NewAbility({ name = "oracle_fates_edict",      level = 4, cooldownReady = true })
local eFlames = Mock.NewAbility({ name = "oracle_purifying_flames", level = 4, cooldownReady = true })
local rProm   = Mock.NewAbility({ name = "oracle_false_promise",    level = 2, cooldownReady = true })
local oracle = Mock.NewUnit({
    name = "npc_dota_hero_oracle", team = TEAM_RADIANT, pid = 4, level = 12,
    hp = 900, maxHp = 1000, loc = Vector(1000, 1000, 128),
    abilities = { qPurge, wEdict, eFlames, rProm },
})
local dyingCarry = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 13,
    hp = 320, maxHp = 1800, loc = Vector(1350, 1000, 128),
})
Mock.world.currentBot = oracle
Mock.world.heroes = { oracle, dyingCarry, eLina }
local usedO1, actO1 = HM.ExecuteMasteryMechanics(oracle)
assertTrue(usedO1 and actO1 == "oracle_clutch_false_promise_save",
    "Oracle casts clutch False Promise on dying 18% HP carry")
rProm._cooldownReady = false
table.insert(dyingCarry._modifiers, { name = "modifier_oracle_false_promise_timer" })
local usedO2, actO2 = HM.ExecuteMasteryMechanics(oracle)
assertTrue(usedO2 and actO2 == "oracle_false_promise_2x_flames_heal",
    "Oracle immediately stacks 2x Purifying Flames heal onto False-Promised ally")
local oRecsJump = HM.EvaluateMasteryItems(oracle, 5, { npc_dota_hero_phantom_assassin = true, npc_dota_hero_storm_spirit = true }, {})
assertTrue(hasRec(oRecsJump, "item_aeon_disk") and hasRec(oRecsJump, "item_glimmer_cape"),
    "Oracle builds Aeon Disk + Glimmer Cape vs jump assassins (PA/Storm) so he never dies before ult")
end)()

--------------------------------------------------------------------------------
-- 28. Extended Signature Hero Mastery (+15 Heroes -> 21 Total Across Pos 1-5)
--------------------------------------------------------------------------------
print("\n=== 28. Extended Signature Hero Mastery (+15 Heroes -> 21 Total) ===")
;(function()
local HM    = require(GetScriptDirectory() .. "/ImmortalAI/hero_mastery")
local CC    = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI    = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local MS    = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local Draft = require(GetScriptDirectory() .. "/ImmortalAI/draft_engine")
HM.ResetForTest()
CC.ResetForTest()

local function hasRec(recs, itemName)
    for i = 1, #(recs or {}) do
        if recs[i].item == itemName then return true end
    end
    return false
end

-- Verify 21 total mastered heroes + Draft Engine comfort bonus (+1.6)
local allMastered = HM.GetMasteredHeroes()
local mCount = 0
for _ in pairs(allMastered) do mCount = mCount + 1 end
assertTrue(mCount == 21, "Hero Mastery Engine tracks all 21 mastered heroes (6 core + 15 extended)")

local extList = {
    "npc_dota_hero_faceless_void", "npc_dota_hero_phantom_assassin", "npc_dota_hero_morphling",
    "npc_dota_hero_storm_spirit", "npc_dota_hero_queenofpain", "npc_dota_hero_invoker",
    "npc_dota_hero_tidehunter", "npc_dota_hero_legion_commander", "npc_dota_hero_slardar",
    "npc_dota_hero_earthshaker", "npc_dota_hero_lion", "npc_dota_hero_rubick",
    "npc_dota_hero_dazzle", "npc_dota_hero_shadow_shaman", "npc_dota_hero_winter_wyvern",
}
local all15Flagged = true
for i = 1, #extList do
    if not HM.IsMasteredHero(extList[i]) then all15Flagged = false end
end
assertTrue(all15Flagged, "All 15 extended heroes are registered in HM.IsMasteredHero")

local _, voidDraftBd = Draft.ScoreCandidate({ cand = "npc_dota_hero_faceless_void", posIndex = 1 })
assertTrue(voidDraftBd and voidDraftBd.mastery == 0,
    "Draft engine removes static 21-hero mastery bias so all 129 heroes draft on counters & lane synergy")

Mock.world.dotaTime = 1800
MS.GetState(TEAM_RADIANT).posture = "EVEN"

local e1 = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, level = 14, hp = 1200, maxHp = 1400, loc = Vector(1400, 1000, 128), canBeSeen = true })
local e2 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 6, level = 14, hp = 1100, maxHp = 1300, loc = Vector(1500, 1020, 128), canBeSeen = true })
local allyMelee = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 2, level = 14, hp = 1600, maxHp = 1800, loc = Vector(1100, 1000, 128), attackRange = 150 })

-- 1. FACELESS VOID: 2s Time Walk burst undo + Anti-Grief Chrono + Manta/Refresher items
local twAb = Mock.NewAbility({ name = "faceless_void_time_walk", level = 4, cooldownReady = true })
local chAb = Mock.NewAbility({ name = "faceless_void_chronosphere", level = 2, cooldownReady = true })
local voidBot = Mock.NewUnit({ name = "npc_dota_hero_faceless_void", team = TEAM_RADIANT, pid = 0, level = 15, hp = 1800, maxHp = 1800, loc = Vector(1000, 1000, 128), abilities = { twAb, chAb } })
Mock.world.currentBot = voidBot
Mock.world.heroes = { voidBot, allyMelee, e1, e2 }
HM.ExecuteMasteryMechanics(voidBot) -- seed HP history at 1800
Mock.world.dotaTime = 1801
voidBot._hp = 1100 -- took 700 burst (>28% maxHp in 1s!)
local uV1, aV1 = HM.ExecuteMasteryMechanics(voidBot)
assertTrue(uV1 and aV1 == "void_time_walk_burst_undo", "Faceless Void triggers Time Walk to undo >28% HP burst taken in 2s")
twAb._cooldownReady = false
voidBot._hp = 1600; voidBot._loc = Vector(1100, 1000, 128)
allyMelee._loc = Vector(1050, 1000, 128) -- safely outside shifted Chrono center!
local uV2, aV2 = HM.ExecuteMasteryMechanics(voidBot)
assertTrue(uV2 and aV2 == "void_antigrief_chronosphere", "Faceless Void drops Anti-Grief Chronosphere onto 2-enemy cluster")
local vRecs = HM.EvaluateMasteryItems(voidBot, 1, { npc_dota_hero_silencer = true, npc_dota_hero_oracle = true }, {})
assertTrue(hasRec(vRecs, "item_manta") and hasRec(vRecs, "item_nullifier") and hasRec(vRecs, "item_refresher"),
    "Faceless Void builds Manta vs silence, Nullifier vs Oracle, and late Refresher")

-- 2. PHANTOM ASSASSIN: Phantom Strike Assassinate + BF (even) vs Deso (behind)
local psAb = Mock.NewAbility({ name = "phantom_assassin_phantom_strike", level = 4, cooldownReady = true })
local paBot = Mock.NewUnit({ name = "npc_dota_hero_phantom_assassin", team = TEAM_RADIANT, pid = 0, level = 14, hp = 1500, maxHp = 1500, loc = Vector(1050, 1000, 128), abilities = { psAb } })
Mock.world.currentBot = paBot
Mock.world.heroes = { paBot, allyMelee, e1 }
local uPA, aPA = HM.ExecuteMasteryMechanics(paBot)
assertTrue(uPA and aPA == "pa_phantom_strike_assassinate", "Phantom Assassin jumps squishy target with Phantom Strike")
MS.GetState(TEAM_RADIANT).posture = "BEHIND"
local paBehind = HM.EvaluateMasteryItems(paBot, 1, { npc_dota_hero_lina = true }, {})
MS.GetState(TEAM_RADIANT).posture = "EVEN"
local paEven = HM.EvaluateMasteryItems(paBot, 1, { npc_dota_hero_phantom_lancer = true }, {})
assertTrue(hasRec(paBehind, "item_desolator") and hasRec(paEven, "item_bfury"),
    "PA adapts: Desolator fast tempo from behind, Battle Fury vs illusions/even")

-- 3. MORPHLING: Clutch STR Shift on low HP/danger
local mStrAb = Mock.NewAbility({ name = "morphling_morph_str", level = 4, cooldownReady = true })
mStrAb.GetToggleState = function() return false end
local morphBot = Mock.NewUnit({ name = "npc_dota_hero_morphling", team = TEAM_RADIANT, pid = 0, level = 14, hp = 500, maxHp = 1400, loc = Vector(1100, 1000, 128), abilities = { mStrAb } })
Mock.world.currentBot = morphBot
Mock.world.heroes = { morphBot, e1 }
local uMo, aMo = HM.ExecuteMasteryMechanics(morphBot)
assertTrue(uMo and aMo == "morph_clutch_shift_str_on", "Morphling shifts Strength immediately when low HP in danger")

-- 4. STORM SPIRIT: Electric Vortex lockdown + Ball Lightning dodge
local ballAb = Mock.NewAbility({ name = "storm_spirit_ball_lightning", level = 2, cooldownReady = true })
local vortAb = Mock.NewAbility({ name = "storm_spirit_electric_vortex", level = 4, cooldownReady = true })
local stormBot = Mock.NewUnit({ name = "npc_dota_hero_storm_spirit", team = TEAM_RADIANT, pid = 1, level = 14, hp = 400, maxHp = 1400, mana = 900, maxMana = 1500, loc = Vector(1150, 1000, 128), abilities = { ballAb, vortAb } })
Mock.world.currentBot = stormBot
Mock.world.heroes = { stormBot, e1 }
local uSt1, aSt1 = HM.ExecuteMasteryMechanics(stormBot)
assertTrue(uSt1 and aSt1 == "storm_ball_dodge_or_escape", "Storm Spirit escapes low-HP danger with Ball Lightning")
stormBot._hp = 1300; ballAb._cooldownReady = false
CC.ResetForTest()
local uSt2, aSt2 = HM.ExecuteMasteryMechanics(stormBot)
assertTrue(uSt2 and aSt2 == "storm_vortex_lockdown", "Storm Spirit locks down nearby enemy with Electric Vortex")

-- 5. QUEEN OF PAIN: Multi-enemy Sonic Wave + Eul's vs Silence
local swAb = Mock.NewAbility({ name = "queenofpain_sonic_wave", level = 2, cooldownReady = true })
local qopBot = Mock.NewUnit({ name = "npc_dota_hero_queenofpain", team = TEAM_RADIANT, pid = 1, level = 14, hp = 1300, maxHp = 1300, loc = Vector(1100, 1000, 128), abilities = { swAb } })
Mock.world.currentBot = qopBot
Mock.world.heroes = { qopBot, e1, e2 }
local uQop, aQop = HM.ExecuteMasteryMechanics(qopBot)
assertTrue(uQop and aQop == "qop_multi_sonic_wave", "Queen of Pain blasts >=2 clustered enemies with Pure Sonic Wave")
local qopRecs = HM.EvaluateMasteryItems(qopBot, 2, { npc_dota_hero_silencer = true }, {})
assertTrue(hasRec(qopRecs, "item_cyclone"), "Queen of Pain builds Eul's vs silence catch")

-- 6. INVOKER: Global Sun Strike onto stunned enemy across map + Ghost Walk escape
Mock.world.dotaTime = 1802
local ssAb = Mock.NewAbility({ name = "invoker_sun_strike", level = 4, cooldownReady = true })
local gwAb = Mock.NewAbility({ name = "invoker_ghost_walk", level = 4, cooldownReady = true })
local invBot = Mock.NewUnit({ name = "npc_dota_hero_invoker", team = TEAM_RADIANT, pid = 1, level = 15, hp = 1400, maxHp = 1400, loc = Vector(-3000, -3000, 128), abilities = { ssAb, gwAb } })
local stunnedFar = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, level = 14, hp = 500, maxHp = 1400, loc = Vector(4000, 4000, 128), canBeSeen = true, stunned = true })
Mock.world.currentBot = invBot
Mock.world.heroes = { invBot, stunnedFar }
local uInv1, aInv1 = HM.ExecuteMasteryMechanics(invBot)
assertTrue(uInv1 and aInv1 == "invoker_global_sun_strike_stunned", "Invoker fires global Sun Strike onto stunned enemy across the map")
invBot._hp = 350; invBot._loc = Vector(1200, 1000, 128)
Mock.world.heroes = { invBot, e1 }
local uInv2, aInv2 = HM.ExecuteMasteryMechanics(invBot)
assertTrue(uInv2 and aInv2 == "invoker_clutch_ghost_walk_escape", "Invoker escapes at <32% HP with clutch Ghost Walk")

-- 7. TIDEHUNTER: Multi-enemy Ravage + Pipe vs magic / Crimson vs phys
local ravAb = Mock.NewAbility({ name = "tidehunter_ravage", level = 2, cooldownReady = true })
local tideBot = Mock.NewUnit({ name = "npc_dota_hero_tidehunter", team = TEAM_RADIANT, pid = 2, level = 14, hp = 2000, maxHp = 2100, loc = Vector(1200, 1000, 128), abilities = { ravAb } })
Mock.world.currentBot = tideBot
Mock.world.heroes = { tideBot, allyMelee, e1, e2 }
local uTide, aTide = HM.ExecuteMasteryMechanics(tideBot)
assertTrue(uTide and aTide == "tide_multi_ravage", "Tidehunter casts multi-enemy Ravage with allies ready to follow up")
local tMagic = HM.EvaluateMasteryItems(tideBot, 3, { npc_dota_hero_zuus = true, npc_dota_hero_lina = true }, {})
local tPhys  = HM.EvaluateMasteryItems(tideBot, 3, { npc_dota_hero_sniper = true, npc_dota_hero_drow_ranger = true }, {})
assertTrue(hasRec(tMagic, "item_pipe") and hasRec(tPhys, "item_crimson_guard"),
    "Tidehunter adapts aura: Pipe vs magic, Crimson Guard vs physical carries")

-- 8. LEGION COMMANDER: Linken's break -> PTA -> Blade Mail -> Duel + Ally Strong Dispel
local ptaAb  = Mock.NewAbility({ name = "legion_commander_press_the_attack", level = 4, cooldownReady = true })
local duelAb = Mock.NewAbility({ name = "legion_commander_duel", level = 2, cooldownReady = true })
local lcBM   = Mock.NewAbility({ name = "item_blade_mail", isItem = true, cooldownReady = true })
local lcHalb = Mock.NewAbility({ name = "item_heavens_halberd", isItem = true, cooldownReady = true })
local lcBot = Mock.NewUnit({ name = "npc_dota_hero_legion_commander", team = TEAM_RADIANT, pid = 2, level = 14, hp = 1800, maxHp = 1900, loc = Vector(1250, 1000, 128), abilities = { ptaAb, duelAb }, items = { [0] = lcBM, [1] = lcHalb } })
local linkenEnemy = Mock.NewUnit({ name = "npc_dota_hero_morphling", team = TEAM_DIRE, pid = 5, level = 14, hp = 900, maxHp = 1500, loc = Vector(1450, 1000, 128), canBeSeen = true, modifiers = { { name = "modifier_item_sphere_target" } } })
Mock.world.currentBot = lcBot
Mock.world.heroes = { lcBot, allyMelee, linkenEnemy }
local uLC1, aLC1 = HM.ExecuteMasteryMechanics(lcBot)
assertTrue(uLC1 and aLC1 == "lc_break_linkens_before_duel", "Legion Commander pops enemy Linken's with Halberd before Dueling")
linkenEnemy._modifiers = {}
local uLC2, aLC2 = HM.ExecuteMasteryMechanics(lcBot)
assertTrue(uLC2 and aLC2 == "lc_pta_before_duel", "Legion Commander pre-buffs Press the Attack before Duel")
table.insert(lcBot._modifiers, { name = "modifier_legion_commander_press_the_attack" })
local uLC3, aLC3 = HM.ExecuteMasteryMechanics(lcBot)
assertTrue(uLC3 and aLC3 == "lc_blademail_before_duel", "Legion Commander pops Blade Mail before Duel")
table.insert(lcBot._modifiers, { name = "modifier_item_blade_mail_reflect" })
local uLC4, aLC4 = HM.ExecuteMasteryMechanics(lcBot)
assertTrue(uLC4 and aLC4 == "lc_execute_duel_combo", "Legion Commander executes Duel once PTA & Blade Mail are active")

-- 9. SLARDAR: Corrosive Haze on Roshan!
local hazeAb = Mock.NewAbility({ name = "slardar_amplify_damage", level = 2, cooldownReady = true })
local slarBot = Mock.NewUnit({ name = "npc_dota_hero_slardar", team = TEAM_RADIANT, pid = 2, level = 14, hp = 1700, maxHp = 1800, loc = Vector(-2900, 2300, 128), abilities = { hazeAb } })
local roshUnit = Mock.NewUnit({ name = "npc_dota_roshan", team = TEAM_NEUTRAL, hp = 7000, maxHp = 8000, loc = Vector(-2984, 2349, 128), isHero = false })
slarBot.GetNearbyNeutralCreeps = function() return { roshUnit } end
Mock.world.currentBot = slarBot
Mock.world.heroes = { slarBot }
local uSlar, aSlar = HM.ExecuteMasteryMechanics(slarBot)
assertTrue(uSlar and aSlar == "slardar_haze_roshan", "Slardar immediately applies Corrosive Haze onto Roshan")

-- 10. EARTHSHAKER: Echo Slam on cluster + Enchant Totem Aftershock Chain
local echoAb  = Mock.NewAbility({ name = "earthshaker_echo_slam", level = 2, cooldownReady = true })
local totemAb = Mock.NewAbility({ name = "earthshaker_enchant_totem", level = 4, cooldownReady = true })
local esBot = Mock.NewUnit({ name = "npc_dota_hero_earthshaker", team = TEAM_RADIANT, pid = 3, level = 14, hp = 1500, maxHp = 1600, loc = Vector(1350, 1000, 128), abilities = { echoAb, totemAb } })
Mock.world.currentBot = esBot
Mock.world.heroes = { esBot, allyMelee, e1, e2 }
CC.ResetForTest()
local uES1, aES1 = HM.ExecuteMasteryMechanics(esBot)
assertTrue(uES1 and aES1 == "es_echo_slam_execute", "Earthshaker casts Echo Slam onto >=2 enemy cluster")
echoAb._cooldownReady = false; CC.ResetForTest()
e1._loc = Vector(1450, 1000, 128)
local uES2, aES2 = HM.ExecuteMasteryMechanics(esBot)
assertTrue(uES2 and aES2 == "es_totem_aftershock_chain", "Earthshaker chains Enchant Totem Aftershock stun onto nearby enemy")

-- 11. LION: Mana Drain Linken's break -> 0-castpoint Hex first -> Finger execute
local drainAb  = Mock.NewAbility({ name = "lion_mana_drain", level = 4, cooldownReady = true })
local lHexAb   = Mock.NewAbility({ name = "lion_voodoo", level = 4, cooldownReady = true })
local fingerAb = Mock.NewAbility({ name = "lion_finger_of_death", level = 2, cooldownReady = true })
local lionBot = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 3, level = 12, hp = 1000, maxHp = 1100, loc = Vector(1200, 1000, 128), abilities = { drainAb, lHexAb, fingerAb } })
linkenEnemy._modifiers = { { name = "modifier_item_sphere_target" } }
Mock.world.currentBot = lionBot
Mock.world.heroes = { lionBot, linkenEnemy }
CC.ResetForTest()
local uLi1, aLi1 = HM.ExecuteMasteryMechanics(lionBot)
assertTrue(uLi1 and aLi1 == "lion_mana_drain_break_linkens", "Lion breaks enemy Linken's Sphere with Mana Drain before burning Hex/Finger")
linkenEnemy._modifiers = {}
local uLi2, aLi2 = HM.ExecuteMasteryMechanics(lionBot)
assertTrue(uLi2 and aLi2 == "lion_instant_hex_first", "Lion opens with instant 0-castpoint Hex before Earth Spike")
lHexAb._cooldownReady = false; linkenEnemy._hp = 450
local uLi3, aLi3 = HM.ExecuteMasteryMechanics(lionBot)
assertTrue(uLi3 and aLi3 == "lion_finger_of_death_execute", "Lion executes 450 HP enemy cleanly with Finger of Death")

-- 12. RUBICK: Instant Telekinesis + High-Value Spell Steal (Enigma)
local liftAb  = Mock.NewAbility({ name = "rubick_telekinesis", level = 4, cooldownReady = true })
local stealAb = Mock.NewAbility({ name = "rubick_spell_steal", level = 2, cooldownReady = true })
local rubBot = Mock.NewUnit({ name = "npc_dota_hero_rubick", team = TEAM_RADIANT, pid = 3, level = 12, hp = 1000, maxHp = 1100, loc = Vector(1000, 1000, 128), abilities = { liftAb, stealAb } })
local eEnigma = Mock.NewUnit({ name = "npc_dota_hero_enigma", team = TEAM_DIRE, pid = 6, level = 14, hp = 1400, maxHp = 1500, loc = Vector(1450, 1000, 128), canBeSeen = true, channeling = true })
Mock.world.currentBot = rubBot
Mock.world.heroes = { rubBot, eEnigma }
CC.ResetForTest()
local uRu1, aRu1 = HM.ExecuteMasteryMechanics(rubBot)
assertTrue(uRu1 and aRu1 == "rubick_instant_telekinesis", "Rubick interrupts channeling Enigma instantly with Telekinesis")
liftAb._cooldownReady = false; eEnigma._channeling = false
local uRu2, aRu2 = HM.ExecuteMasteryMechanics(rubBot)
assertTrue(uRu2 and aRu2 == "rubick_high_value_spell_steal", "Rubick prioritizes Spell Steal from Enigma/teamfight ult heroes")

-- 13. DAZZLE: Clutch lethal Shallow Grave -> Immediate Shadow Wave heal
local graveAb = Mock.NewAbility({ name = "dazzle_shallow_grave", level = 4, cooldownReady = true })
local sWaveAb = Mock.NewAbility({ name = "dazzle_shadow_wave", level = 4, cooldownReady = true })
local dazBot = Mock.NewUnit({ name = "npc_dota_hero_dazzle", team = TEAM_RADIANT, pid = 4, level = 12, hp = 950, maxHp = 1000, loc = Vector(1000, 1000, 128), abilities = { graveAb, sWaveAb } })
local lowAlly = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 13, hp = 280, maxHp = 1800, loc = Vector(1350, 1000, 128) })
Mock.world.currentBot = dazBot
Mock.world.heroes = { dazBot, lowAlly, e1 }
local uDz1, aDz1 = HM.ExecuteMasteryMechanics(dazBot)
assertTrue(uDz1 and aDz1 == "dazzle_clutch_shallow_grave", "Dazzle casts clutch Shallow Grave on dying 15% HP ally")
graveAb._cooldownReady = false
table.insert(lowAlly._modifiers, { name = "modifier_dazzle_shallow_grave" })
local uDz2, aDz2 = HM.ExecuteMasteryMechanics(dazBot)
assertTrue(uDz2 and aDz2 == "dazzle_shadow_wave_save_heal", "Dazzle immediately heals Graved ally with Shadow Wave")

-- 14. SHADOW SHAMAN: Instant Hex First + Mass Serpent Wards melting tower
local sHexAb   = Mock.NewAbility({ name = "shadow_shaman_voodoo", level = 4, cooldownReady = true })
local sWardsAb = Mock.NewAbility({ name = "shadow_shaman_mass_serpent_ward", level = 2, cooldownReady = true })
local shamBot = Mock.NewUnit({ name = "npc_dota_hero_shadow_shaman", team = TEAM_RADIANT, pid = 4, level = 12, hp = 950, maxHp = 1000, loc = Vector(1200, 1000, 128), abilities = { sHexAb, sWardsAb } })
Mock.world.currentBot = shamBot
Mock.world.heroes = { shamBot, e1 }
CC.ResetForTest()
local uSh1, aSh1 = HM.ExecuteMasteryMechanics(shamBot)
assertTrue(uSh1 and aSh1 == "shaman_instant_hex_first", "Shadow Shaman opens with 0-castpoint Hex first")
sHexAb._cooldownReady = false
local eTow = Mock.NewUnit({ name = "npc_dota_badguys_tower1_mid", team = TEAM_DIRE, hp = 1500, maxHp = 1800, loc = Vector(1600, 1000, 128), isHero = false })
shamBot.GetNearbyTowers = function() return { eTow } end
local uSh2, aSh2 = HM.ExecuteMasteryMechanics(shamBot)
assertTrue(uSh2 and aSh2 == "shaman_serpent_wards_melt_tower", "Shadow Shaman drops Mass Serpent Wards onto enemy tower to melt it")

-- 15. WINTER WYVERN: Anti-Grief Winter's Curse (refuses isolated enemy; casts on clustered!) + Physical Cold Embrace
local embAb   = Mock.NewAbility({ name = "winter_wyvern_cold_embrace", level = 4, cooldownReady = true })
local curseAb = Mock.NewAbility({ name = "winter_wyvern_winters_curse", level = 2, cooldownReady = true })
local wwBot = Mock.NewUnit({ name = "npc_dota_hero_winter_wyvern", team = TEAM_RADIANT, pid = 4, level = 12, hp = 1000, maxHp = 1100, loc = Vector(1000, 1000, 128), abilities = { embAb, curseAb } })
Mock.world.currentBot = wwBot
Mock.world.heroes = { wwBot, e1 } -- only 1 isolated enemy!
local uWW0, aWW0 = HM.ExecuteMasteryMechanics(wwBot)
assertTrue(not uWW0, "Winter Wyvern refuses to grief Winter's Curse onto an isolated enemy with 0 nearby attackers")
e1._loc = Vector(1400, 1000, 128); e2._loc = Vector(1500, 1020, 128) -- e2 is Sniper (physical carry) right next to e1!
Mock.world.heroes = { wwBot, e1, e2 }
CC.ResetForTest()
local uWW1, aWW1 = HM.ExecuteMasteryMechanics(wwBot)
assertTrue(uWW1 and aWW1 == "ww_antigrief_winters_curse", "Winter Wyvern casts Winter's Curse when physical carry (Sniper) is beside target")
curseAb._cooldownReady = false
lowAlly._hp = 550; lowAlly._modifiers = {} -- 30% HP ally facing Sniper
Mock.world.heroes = { wwBot, lowAlly, e2 }
local uWW2, aWW2 = HM.ExecuteMasteryMechanics(wwBot)
assertTrue(uWW2 and aWW2 == "ww_smart_cold_embrace_save", "Winter Wyvern protects low-HP ally from physical carry with Cold Embrace")
end)()

--------------------------------------------------------------------------------
-- 29. Unified Gold/XP Combat Modes: Attack, Teamfight, Gank, Support & Push Yield
--------------------------------------------------------------------------------
print("\n=== 29. Unified Combat Modes (Attack, Teamfight, Gank, Support & Push Yield) ===")
;(function()
local CMM = require(GetScriptDirectory() .. "/ImmortalAI/combat_modes")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
CMM.ResetForTest()

Mock.world.dotaTime = 900
MS.GetState(TEAM_RADIANT).posture = "EVEN"

-- 1. ATTACK MODE: Decisive commit (>=0.86) on reachable killable enemy, refuses 1v3 suicide!
local carry = Mock.NewUnit({ name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, level = 12, hp = 1500, maxHp = 1600, loc = Vector(1000, 1000, 128), attackDamage = 135 })
local eLina = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, level = 11, hp = 650, maxHp = 1200, loc = Vector(1450, 1000, 128), canBeSeen = true })
Mock.world.currentBot = carry
Mock.world.heroes = { carry, eLina }
Mock.world.towers = {}

local atkD, atkPlan = CMM.EvaluateAttackOrTeamfight(carry, false)
assertTrue(atkD >= 0.86 and atkPlan and atkPlan.mode == "attack" and atkPlan.target == eLina,
    "Attack mode decisively commits (>=0.86) onto isolated reachable enemy hero")
local execOk = CMM.ExecuteAttackOrTeamfight(carry, atkPlan)
assertTrue(execOk, "Attack mode executes clean attack/intercept action")

-- 1v3 suicide brake
local eAxe  = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 6, level = 12, hp = 1800, maxHp = 1800, loc = Vector(1350, 1050, 128), canBeSeen = true })
local eLion = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_DIRE, pid = 7, level = 11, hp = 1100, maxHp = 1100, loc = Vector(1400, 950, 128), canBeSeen = true })
carry._hp = 800 -- 50% HP 1v3
Mock.world.heroes = { carry, eLina, eAxe, eLion }
local suicD = CMM.EvaluateAttackOrTeamfight(carry, false)
assertTrue(suicD == 0, "Attack mode refuses 1v3 suicide engagement at 50% HP")

-- 2. TEAMFIGHT MODE: 2v2+ clash commits >=0.89 AND rallies teammate 2000u away to join!
carry._hp = 1500
local mid   = Mock.NewUnit({ name = "npc_dota_hero_ember_spirit", team = TEAM_RADIANT, pid = 1, level = 13, hp = 1400, maxHp = 1500, loc = Vector(1100, 1050, 128), attackDamage = 110 })
local off   = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, level = 12, hp = 1700, maxHp = 1800, loc = Vector(-700, 1000, 128), attackDamage = 105 }) -- 2150u away!
Mock.world.dotaTime = 901
Mock.world.heroes = { carry, mid, off, eLina, eLion }
local tfD, tfPlan = CMM.EvaluateAttackOrTeamfight(carry, false)
assertTrue(tfD >= 0.89 and tfPlan and tfPlan.mode == "teamfight",
    "Teamfight mode triggers (>=0.89) on 2v2+ clash and broadcasts teamfight rally")

Mock.world.currentBot = off
local joinD, joinPlan = CMM.EvaluateAttackOrTeamfight(off, false)
assertTrue(joinD >= 0.87 and joinPlan and joinPlan.mode == "teamfight" and joinPlan.reason == "join_active_teamfight",
    "Nearby ally (2150u away) immediately collapses to join active teamfight instead of AFK farming")

-- 3. GANK MODE: Pos 2 ganks concrete visible isolated enemy within 2800u; Pos 1 stays farming!
CMM.ResetForTest()
Mock.world.dotaTime = 905
local gankVictim = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, level = 10, hp = 500, maxHp = 1100, loc = Vector(3000, 1000, 128), canBeSeen = true })
mid._loc = Vector(1000, 1000, 128); mid._hp = 1400; mid._mana = 900; mid._maxMana = 1000
carry._loc = Vector(1000, 1000, 128); carry._hp = 1500; carry._mana = 600; carry._maxMana = 700
Mock.world.heroes = { carry, mid, gankVictim }
Mock.world.currentBot = mid
local gMid = CMM.EvaluateGank(mid, 2)
assertTrue(gMid.active and gMid.desire >= 0.80 and gMid.target == gankVictim,
    "Gank mode activates (>=0.80) for Pos 2 onto concrete visible isolated low-HP target")
Mock.world.currentBot = carry
local gCarry = CMM.EvaluateGank(carry, 1)
assertTrue(not gCarry.active, "Pos 1 carry does not abandon farming to roam without Smoke/Power Rune")

-- 4. SUPPORT MODE: Pos 5 shadows active core from clean backline pocket (higher desire if core is attacking!)
Mock.world.dotaTime = 910
local sup = Mock.NewUnit({ name = "npc_dota_hero_oracle", team = TEAM_RADIANT, pid = 4, level = 10, hp = 950, maxHp = 1000, loc = Vector(-500, 1000, 128) })
carry._loc = Vector(1200, 1000, 128)
carry._mode = BOT_MODE_ATTACK
Mock.world.heroes = { carry, sup }
Mock.world.currentBot = sup
local supDir = CMM.EvaluateSupport(sup, 5, false)
assertTrue(supDir.active and supDir.core == carry and supDir.desire >= 0.80,
    "Support mode escorts active attacking core instead of roaming aimlessly")
sup._loc = Vector(800, 1000, 128) -- 400u behind core (already in pocket!)
local supInPocket = CMM.EvaluateSupport(sup, 5, false)
assertTrue(not supInPocket.active, "Support mode yields once inside 260-620u backline pocket so support can cast/attack")

-- 5. PUSH YIELDS TO ATTACK/TEAMFIGHT: When enemy hero contests within 1350u, Push drops <= 0.48!
Mock.world.dotaTime = 915
carry._loc = Vector(1000, 1000, 128)
eLina._loc = Vector(1400, 1000, 128)
Mock.world.heroes = { carry, mid, eLina, eLion }
Mock.world.currentBot = carry
local pushUnderContest = MS.AdjustPushDesire(carry, LANE_MID, 0.82)
assertTrue(pushUnderContest <= 0.48,
    "Push desire yields (<=0.48) when enemy heroes contest within 1350u so Attack/Teamfight (0.86-0.96) always wins first")
end)()

--------------------------------------------------------------------------------
-- 30. 15% HP Retreat, Escalating T1-T4/Ancient Defense & Role/Posture/NW/Time Scaling
--------------------------------------------------------------------------------
print("\n=== 30. 15% HP Retreat, Escalating Defend Tiers & Role/Posture/NW/Time Scaling ===")
;(function()
local CMM = require(GetScriptDirectory() .. "/ImmortalAI/combat_modes")
local TD  = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local FO  = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
CMM.ResetForTest()

-- 1. 15% HP SURVIVE/RETREAT THRESHOLD
assertTrue(CMM.RETREAT_HP_THRESHOLD == 0.15, "Hard Survive/Retreat threshold is set to 15% HP")
Mock.world.dotaTime = 1200
MS.GetState(TEAM_RADIANT).posture = "EVEN"
local fighter = Mock.NewUnit({ name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, level = 14, hp = 320, maxHp = 1600, loc = Vector(1000, 1000, 128), attackDamage = 140 }) -- 20% HP
local foe     = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, level = 13, hp = 700, maxHp = 1300, loc = Vector(1300, 1000, 128), canBeSeen = true })
Mock.world.currentBot = fighter
Mock.world.heroes = { fighter, foe }
Mock.world.towers = {}

local d20 = CMM.EvaluateAttackOrTeamfight(fighter, false, 1)
assertTrue(d20 >= 0.82, "Bot at 20% HP (>15%) keeps fighting in even skirmish instead of prematurely retreating")
fighter._hp = 190 -- 11.8% HP (<15%!)
local d12 = CMM.EvaluateAttackOrTeamfight(fighter, false, 1)
assertTrue(d12 == 0, "Bot below 15% HP yields fight immediately to Survive/Retreat mode")

-- 2. ESCALATING DEFEND TIER THRESHOLDS (T1 +0, T2 +0.05, T3 +0.15, T4 +0.30, Ancient +0.50)
assertTrue(TD.TIER_DESIRE_BONUS[1] == 0.00 and TD.TIER_DESIRE_BONUS[2] == 0.05
    and TD.TIER_DESIRE_BONUS[3] == 0.15 and TD.TIER_DESIRE_BONUS[4] == 0.30
    and TD.TIER_DESIRE_BONUS[5] == 0.50,
    "Exact escalating Defend tier bonuses match T1(+0), T2(+0.05), T3(+0.15), T4(+0.30), Ancient(+0.50)")

local defBot = Mock.NewUnit({ name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, level = 14, hp = 1600, maxHp = 1800, loc = Vector(-2000, -2000, 128) })
local siegeE = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 5, level = 14, hp = 1200, maxHp = 1200, loc = Vector(-1500, -1500, 128), canBeSeen = true })
Mock.world.currentBot = defBot
Mock.world.heroes = { defBot, siegeE }

local function evalTier(setupTowersFn, targetLoc)
    Mock.world.towers = {}
    Mock.world.barracks = {}
    Mock.world.ancient = {}
    setupTowersFn()
    siegeE._loc = targetLoc
    defBot._loc = Vector(targetLoc.x - 400, targetLoc.y - 400, 128)
    Mock.world.dotaTime = Mock.world.dotaTime + 2
    local d = TD.EvaluateDefense(defBot, LANE_MID, 0.20, 3)
    return d
end

local dT1 = evalTier(function()
    Mock.world.towers[TEAM_RADIANT] = {
        [TOWER_MID_1] = Mock.NewUnit({ name = "t1", team = TEAM_RADIANT, hp = 1500, maxHp = 1800, loc = Vector(-1500, -1500, 128), isHero = false }),
        [TOWER_MID_2] = Mock.NewUnit({ name = "t2", team = TEAM_RADIANT, hp = 2500, maxHp = 2500, loc = Vector(-3000, -3000, 128), isHero = false }),
        [TOWER_MID_3] = Mock.NewUnit({ name = "t3", team = TEAM_RADIANT, hp = 2500, maxHp = 2500, loc = Vector(-4500, -4500, 128), isHero = false }),
    }
end, Vector(-1500, -1500, 128))

local dT2 = evalTier(function()
    Mock.world.towers[TEAM_RADIANT] = {
        [TOWER_MID_2] = Mock.NewUnit({ name = "t2", team = TEAM_RADIANT, hp = 2000, maxHp = 2500, loc = Vector(-3000, -3000, 128), isHero = false }),
        [TOWER_MID_3] = Mock.NewUnit({ name = "t3", team = TEAM_RADIANT, hp = 2500, maxHp = 2500, loc = Vector(-4500, -4500, 128), isHero = false }),
    }
end, Vector(-3000, -3000, 128))

local dT3 = evalTier(function()
    Mock.world.towers[TEAM_RADIANT] = {
        [TOWER_MID_3] = Mock.NewUnit({ name = "t3", team = TEAM_RADIANT, hp = 2000, maxHp = 2500, loc = Vector(-4500, -4500, 128), isHero = false }),
    }
end, Vector(-4500, -4500, 128))

local dT4 = evalTier(function()
    Mock.world.towers[TEAM_RADIANT] = {
        [TOWER_BASE_1] = Mock.NewUnit({ name = "t4", team = TEAM_RADIANT, hp = 2200, maxHp = 2600, loc = Vector(-5500, -5500, 128), isHero = false }),
    }
end, Vector(-5500, -5500, 128))

local dAnc = evalTier(function()
    Mock.world.towers[TEAM_RADIANT] = {}
    Mock.world.ancient[TEAM_RADIANT] = Mock.NewUnit({ name = "anc", team = TEAM_RADIANT, hp = 3500, maxHp = 4500, loc = Vector(-5800, -5800, 128), isHero = false })
end, Vector(-5800, -5800, 128))

assertTrue(dT2 > dT1 and dT3 > dT2 and dT4 >= 0.96 and dAnc >= 0.99,
    string.format("Defend desire escalates strictly across tiers: T1(%.2f) < T2(%.2f) < T3(%.2f) < T4(%.2f) <= Ancient(%.2f)", dT1, dT2, dT3, dT4, dAnc))

-- 3. DYNAMIC ROLE, GAME POSITION, NET WORTH & TIME SCALING
Mock.world.dotaTime = 840 -- 14 min (early-mid)
MS.GetState(TEAM_RADIANT).posture = "EVEN"
local earlyCarry = Mock.NewUnit({ name = "npc_dota_hero_faceless_void", team = TEAM_RADIANT, pid = 0, level = 10, hp = 1200, maxHp = 1200 })
earlyCarry.GetNetWorth = function() return 4500 end -- underfarmed early Pos 1
local softSup = Mock.NewUnit({ name = "npc_dota_hero_earthshaker", team = TEAM_RADIANT, pid = 3, level = 8, hp = 1000, maxHp = 1000 })
softSup.GetNetWorth = function() return 3800 end
local hardSup = Mock.NewUnit({ name = "npc_dota_hero_oracle", team = TEAM_RADIANT, pid = 4, level = 7, hp = 900, maxHp = 900 })
hardSup.GetNetWorth = function() return 3200 end

local cFarmMod = CMM.GetDynamicDesireMod(earlyCarry, 1, "farm")
local sFarmMod = CMM.GetDynamicDesireMod(hardSup, 5, "farm")
local sGankMod = CMM.GetDynamicDesireMod(softSup, 4, "gank")
local cGankMod = CMM.GetDynamicDesireMod(earlyCarry, 1, "gank")
assertTrue(cFarmMod > sFarmMod and sGankMod > cGankMod,
    "Desires scale by Role & NW: underfarmed Pos 1 boosts Farm while Pos 4 boosts Gank")

-- Late-game rich carry pivots from Farming to Teamfighting & Pushing!
Mock.world.dotaTime = 2000 -- 33 min (late game)
earlyCarry.GetNetWorth = function() return 22000 end
local lateFarmMod = CMM.GetDynamicDesireMod(earlyCarry, 1, "farm")
local lateTFMod   = CMM.GetDynamicDesireMod(earlyCarry, 1, "teamfight")
assertTrue(lateFarmMod < 0 and lateTFMod > 0.10,
    "Late-game farmed Pos 1 carry shifts desire away from passive Farm into Teamfights")

-- Game Position (Posture): DOMINATING boosts Push vs BEHIND boosting Defend
MS.GetState(TEAM_RADIANT).posture = "DOMINATING"
local domPush = CMM.GetDynamicDesireMod(earlyCarry, 1, "push")
local domDef  = CMM.GetDynamicDesireMod(hardSup, 5, "defend")
MS.GetState(TEAM_RADIANT).posture = "BEHIND"
local behPush = CMM.GetDynamicDesireMod(earlyCarry, 1, "push")
local behDef  = CMM.GetDynamicDesireMod(hardSup, 5, "defend")
assertTrue(domPush > behPush and behDef > domDef,
    "Game position scales desires: DOMINATING boosts Push; BEHIND boosts Defend")
end)()

--------------------------------------------------------------------------------
-- 31. Custom ImmortalAI All-Chat + 129 Dedicated Per-Hero Role Playstyles & EV Engine
--------------------------------------------------------------------------------
print("\n=== 31. ImmortalAI All-Chat & 129 Dedicated Per-Hero Role Playstyles ===")
;(function()
local Loc = require(GetScriptDirectory() .. "/FunLib/localization")
local HPE = require(GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
local AI  = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
HPE.ResetForTest()

-- 1. Zero Open Hyper AI / OHA strings in all-chat welcome & announcements!
local enWel = Loc.Get("welcome_msgs")
local joinedWel = table.concat(enWel or {}, " ")
assertTrue(string.find(joinedWel, "ImmortalAI", 1, true) ~= nil
    and string.find(string.lower(joinedWel), "open hyper ai", 1, true) == nil
    and string.find(joinedWel, "OHA", 1, true) == nil,
    "Bot all-chat welcome banner displays ImmortalAI branding with zero Open Hyper AI / OHA text")

local winMsg  = Loc.Get("say_will_win") or ""
local loseMsg = Loc.Get("say_will_lose") or ""
assertTrue(string.find(winMsg, "ImmortalAI", 1, true) ~= nil and string.find(loseMsg, "ImmortalAI", 1, true) ~= nil,
    "Win/loss probability all-chat messages use custom ImmortalAI voice")

-- 2. Verify EVERY SINGLE ONE of the 129 dedicated hero files loads cleanly & has all 5 roles!
local p = io.popen("ls bots/BotLib/hero_*.lua")
local allKeys = {}
if p then
    for line in p:lines() do
        local k = line:match("hero_([%w_]+)%.lua$")
        if k then allKeys[#allKeys + 1] = k end
    end
    p:close()
end

local loadedCount, completeRolesCount = 0, 0
for i = 1, #allKeys do
    local k = allKeys[i]
    local hName = (k == "lone_druid_bear") and "npc_dota_lone_druid_bear" or ("npc_dota_hero_" .. k)
    local prof = HPE.GetHeroProfile(hName)
    if prof and prof.key == k and prof.powerCurve and prof.roles then
        loadedCount = loadedCount + 1
        local all5 = true
        for r = 1, 5 do
            local rs = prof.roles[r]
            if not (rs and rs.starting and rs.early and rs.midAhead and rs.midEven and rs.midBehind and rs.late
                and rs.situationalCounters and rs.weights and rs.phaseMultipliers and rs.conditionMultipliers and rs.tactics) then
                all5 = false
                break
            end
        end
        if all5 then completeRolesCount = completeRolesCount + 1 end
    end
end
assertTrue(#allKeys >= 129 and loadedCount == #allKeys and completeRolesCount == #allKeys,
    string.format("All %d/%d individual hero playstyle files load cleanly with complete Pos 1-5 specs", completeRolesCount, #allKeys))

-- 3. True Role Differentiation across Pos 1..5 inside a single hero file!
local abaP1 = HPE.GetRoleSpec("npc_dota_hero_abaddon", 1)
local abaP5 = HPE.GetRoleSpec("npc_dota_hero_abaddon", 5)
assertTrue(abaP1.midEven[1] == "item_radiance" and abaP5.midEven[1] == "item_holy_locket",
    "Abaddon differentiates Pos 1 Carry (Radiance/Manta/Harpoon) vs Pos 5 Hard Support (Holy Locket/Glimmer)")

local esP2 = HPE.GetRoleSpec("npc_dota_hero_earthshaker", 2)
local esP4 = HPE.GetRoleSpec("npc_dota_hero_earthshaker", 4)
assertTrue(esP2.midAhead[3] == "item_greater_crit" and esP4.midEven[2] == "item_force_staff",
    "Earthshaker differentiates Pos 2 Core (Blink/Aghs/Daedalus) vs Pos 4 Roamer (Blink/Force/Aghs)")

local linaP2 = HPE.GetRoleSpec("npc_dota_hero_lina", 2)
local linaP4 = HPE.GetRoleSpec("npc_dota_hero_lina", 4)
assertTrue(linaP2.midEven[2] == "item_gungir" and linaP4.midEven[1] == "item_cyclone",
    "Lina differentiates Pos 2 Core (Gleipnir/BKB/Crit) vs Pos 4 Support (Eul's/Force/Glimmer)")

-- 4. Rigorous Game-Condition, Net-Worth, Near-Spike & Ult-CD EV Estimation!
Mock.world.dotaTime = 600 -- 10:00 Early Game
MS.GetState(TEAM_RADIANT).posture = "BEHIND"
local amBot = Mock.NewUnit({ name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 0, level = 8, hp = 1000, maxHp = 1000 })
amBot.GetNetWorth = function() return 4000 end -- underfarmed early AM!
amBot.GetGold = function() return 3700 end -- within 650g of Battle Fury!
Mock.world.heroes = { amBot }
HPE.ResetForTest()
local amEarlyDes, amEarlySt = HPE.EstimateActionDesires(amBot, 1)
assertTrue(amEarlySt.nwBucket == "underfarmed" and amEarlyDes.farm > 0.12 and amEarlyDes.gank < -0.08,
    "Underfarmed early Anti-Mage near Battle Fury strongly prioritizes safe Farming over Ganking")

-- Snowballing late-game Anti-Mage flips cleanly to Teamfight/Push!
Mock.world.dotaTime = 2100 -- 35:00 Late Game
MS.GetState(TEAM_RADIANT).posture = "DOMINATING"
amBot.GetNetWorth = function() return 28000 end
amBot.GetGold = function() return 500 end
HPE.ResetForTest()
local amLateDes, amLateSt = HPE.EstimateActionDesires(amBot, 1)
assertTrue(amLateSt.condition == "DOMINATING" and amLateDes.push > 0.10 and amLateDes.teamfight > 0.10 and amLateDes.farm < 0,
    "Snowballing 35-min Anti-Mage pivots from passive Farming to Pushing & Teamfighting")

-- 5. Dynamic 12-Axis Counter Adaptation & Off-Role Purchase Queue Sync!
local sfBot = Mock.NewUnit({ name = "npc_dota_hero_nevermore", team = TEAM_RADIANT, pid = 1, level = 15, hp = 1500, maxHp = 1500 })
sfBot.GetNetWorth = function() return 14000 end
local ePA   = Mock.NewUnit({ name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5, level = 15 })
local eBB   = Mock.NewUnit({ name = "npc_dota_hero_bristleback",      team = TEAM_DIRE, pid = 6, level = 15 })
local eDoom = Mock.NewUnit({ name = "npc_dota_hero_doom_bringer",     team = TEAM_DIRE, pid = 7, level = 15 })
local recs = HPE.EvaluateHeroItems(sfBot, 2, { ePA, eBB, eDoom }, { item_butterfly = true })
local hasMkb, hasSilver, hasLinken = false, false, false
for i = 1, #recs do
    if recs[i].item == "item_monkey_king_bar" then hasMkb = true end
    if recs[i].item == "item_silver_edge" then hasSilver = true end
    if recs[i].item == "item_sphere" then hasLinken = true end
end
assertTrue(hasMkb and hasSilver and hasLinken,
    "12-axis counter estimator recommends MKB (PA+Butterfly), Silver Edge (Bristleback), and Linken's (Doom)")

-- Off-role initial purchase queue sync (Pos 4 Lina switches cleanly to support build!)
AI.ResetForTest()
local linaSup = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 3, level = 2 })
linaSup.purchaseListInReverseOrder = { "item_greater_crit", "item_gungir", "item_travel_boots" }
local synced = AI.SyncRoleBuildIfOffRole(linaSup, 4)
local hasSupportItem = false
for i = 1, #linaSup.purchaseListInReverseOrder do
    if linaSup.purchaseListInReverseOrder[i] == "item_glimmer_cape" or linaSup.purchaseListInReverseOrder[i] == "item_force_staff" then
        hasSupportItem = true
    end
end
assertTrue(synced and hasSupportItem,
    "Off-role SyncRoleBuildIfOffRole swaps Pos 4 Lina's purchase queue to her dedicated Pos 4 support build")
end)()

--------------------------------------------------------------------------------
-- 32. Patch-Proof Live Recipe Verifier, Lane Sustain TP Guards & Zero Enemy API Errors
--------------------------------------------------------------------------------
section("32. Live Patch-Proof Recipe Verifier, Lane TP Guard & Enemy C++ API Safety")
;(function()
local RV = require(GetScriptDirectory() .. "/ImmortalAI/recipe_verifier")
local SV = require(GetScriptDirectory() .. "/ImmortalAI/survival")
local AI = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

-- Save & restore global GetItemComponents / GetItemCost mocks cleanly
local origGetItemComponents = _G.GetItemComponents
local origGetItemCost       = _G.GetItemCost

local mockRecipes = {
    item_soul_ring = {
        { "item_ring_of_protection", "item_gauntlets", "item_gauntlets", "item_recipe_soul_ring" },
    },
    item_sange_and_yasha = {
        { "item_sange", "item_yasha" },
    },
    item_sange = {
        { "item_ogre_axe", "item_belt_of_strength", "item_recipe_sange" },
    },
    item_yasha = {
        { "item_blade_of_alacrity", "item_band_of_elvenskin", "item_recipe_yasha" },
    },
    item_power_treads = {
        { "item_boots", "item_gloves", "item_belt_of_strength" },
        { "item_boots", "item_gloves", "item_boots_of_elves" },
        { "item_boots", "item_gloves", "item_robe" },
    },
}
local mockCosts = {
    item_ring_of_protection = 175, item_gauntlets = 140, item_recipe_soul_ring = 350,
    item_ring_of_regen = 175, item_circlet = 155,
    item_ogre_axe = 1000, item_belt_of_strength = 450, item_recipe_sange = 600,
    item_blade_of_alacrity = 1000, item_band_of_elvenskin = 450, item_recipe_yasha = 600,
    item_boots = 500, item_gloves = 450, item_boots_of_elves = 450, item_robe = 450,
    item_soul_ring = 805, item_sange_and_yasha = 4100, item_power_treads = 1400,
}

_G.GetItemComponents = function(name)
    return mockRecipes[name] or {}
end
_G.GetItemCost = function(name)
    return mockCosts[name] or 0
end
RV.ResetCache()

-- 1. Soul Ring 2x Gauntlets: hero owns 1 Gauntlets -> MUST still demand the 2nd Gauntlets + exact target count = 2!
local gaunt1 = Mock.NewAbility({ name = "item_gauntlets", isItem = true })
local dkBot = Mock.NewUnit({
    name = "npc_dota_hero_dragon_knight", team = TEAM_RADIANT, pid = 0, level = 5,
    items = { [0] = gaunt1 },
})
local srMissing, srReq = RV.ComputeMissingBasicComponents("item_soul_ring", dkBot)
local srMissingMap = {}
for i = 1, #srMissing do srMissingMap[srMissing[i]] = (srMissingMap[srMissing[i]] or 0) + 1 end
assertTrue(srMissingMap["item_gauntlets"] == 1
    and srMissingMap["item_ring_of_protection"] == 1
    and srMissingMap["item_recipe_soul_ring"] == 1
    and srReq["item_gauntlets"] == 2,
    "RecipeVerifier accurately demands 2nd Gauntlets for Soul Ring when 1st is owned (reqCount=2)")

-- 2. Legacy alias `item_broken_soul_ring` resolves to real `item_soul_ring` and detects completion!
assertTrue(RV.ResolveRealItemName("item_broken_soul_ring") == "item_soul_ring",
    "RecipeVerifier maps item_broken_soul_ring alias to live item_soul_ring")
local soulRingItem = Mock.NewAbility({ name = "item_soul_ring", isItem = true })
local dkDone = Mock.NewUnit({
    name = "npc_dota_hero_dragon_knight", team = TEAM_RADIANT, pid = 0, level = 6,
    items = { [0] = soulRingItem },
})
local diagDone = RV.VerifyItemCompletion("item_broken_soul_ring", dkDone)
assertTrue(diagDone.valid and diagDone.completed and #diagDone.missing == 0,
    "RecipeVerifier recognizes Soul Ring completion through broken alias")

-- 3. Patch-Change Auto-Adaptation: simulate Valve changing Soul Ring's recipe in a new patch!
local prevLeaves = RV.ExpandFullBasicRecipe("item_soul_ring")
mockRecipes.item_soul_ring = {
    { "item_ring_of_regen", "item_circlet", "item_recipe_soul_ring" },
}
RV.ResetCache()
local diagPatch = RV.VerifyItemCompletion("item_soul_ring", dkBot, prevLeaves)
local patchMap = {}
for i = 1, #diagPatch.missing do patchMap[diagPatch.missing[i]] = true end
assertTrue(diagPatch.valid and not diagPatch.completed and diagPatch.recipeChanged
    and patchMap["item_ring_of_regen"] and patchMap["item_circlet"] and not patchMap["item_gauntlets"],
    "RecipeVerifier dynamically detects mid-patch recipe changes from live GetItemComponents()")

-- 4. Nested Tree-Aware Subtraction: S&Y when hero owns completed Sange + Blade of Alacrity
local sangeIt = Mock.NewAbility({ name = "item_sange", isItem = true })
local bladeIt = Mock.NewAbility({ name = "item_blade_of_alacrity", isItem = true })
local snyBot = Mock.NewUnit({
    name = "npc_dota_hero_slark", team = TEAM_RADIANT, pid = 1, level = 12,
    items = { [0] = sangeIt, [1] = bladeIt },
})
local snyMissing = RV.ComputeMissingBasicComponents("item_sange_and_yasha", snyBot)
assertTrue(#snyMissing == 2
    and ((snyMissing[1] == "item_band_of_elvenskin" and snyMissing[2] == "item_recipe_yasha")
        or (snyMissing[2] == "item_band_of_elvenskin" and snyMissing[1] == "item_recipe_yasha")),
    "RecipeVerifier skips entire owned Sange subtree and owned Blade of Alacrity for S&Y")

-- 5. Multi-Recipe Selector (Power Treads variant & cheapest owned branch)
local robeIt = Mock.NewAbility({ name = "item_robe", isItem = true })
local treadsBot = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 2, level = 6,
    items = { [0] = robeIt },
})
local ptStr = RV.ComputeMissingBasicComponents("item_power_treads_str", treadsBot)
local ptAny = RV.ComputeMissingBasicComponents("item_power_treads", treadsBot)
local hasBelt, hasRobeInAny = false, false
for i = 1, #ptStr do if ptStr[i] == "item_belt_of_strength" then hasBelt = true end end
for i = 1, #ptAny do if ptAny[i] == "item_robe" then hasRobeInAny = true end end
assertTrue(hasBelt and #ptAny == 2 and not hasRobeInAny,
    "RecipeVerifier picks explicit Treads STR branch or cheapest branch reusing owned Robe")

-- 6. Removed / Invalid Patch Item Detection
assertTrue(not RV.IsItemValidInCurrentPatch("item_removed_in_future_patch"),
    "RecipeVerifier immediately flags items removed in a future patch (cost=0, no components)")

-- Restore global mocks
_G.GetItemComponents = origGetItemComponents
_G.GetItemCost       = origGetItemCost
RV.ResetCache()

-- 7. Laning RetreatTP Guards: never TP out to fountain in lane when healthy or safe near own tower!
Mock.world.gameTime = 300; Mock.world.dotaTime = 300 -- 5:00 laning phase
local tpItem = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local laner = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 5,
    hp = 350, maxHp = 1000, ms = 315, loc = Vector(-3500, -3500, 128), mode = BOT_MODE_RETREAT,
    items = { [15] = tpItem },
})
local laneEnemy = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 5, level = 5,
    hp = 900, maxHp = 900, ms = 330, loc = Vector(-3100, -3500, 128), canBeSeen = true,
})
local alliedT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_bot", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1800, maxHp = 1800, loc = Vector(-3900, -3500, 128),
})
Mock.world.currentBot = laner
Mock.world.heroes = { laner, laneEnemy }
Mock.world.towers = { [TEAM_RADIANT] = { [TOWER_BOT_1] = alliedT1 } }
H.ResetCacheForTest()
local laneTp1 = SV.EvaluateRetreatTP(laner)
assertTrue((not laneTp1.shouldTP) and laneTp1.reason == "safe_near_allied_lane_tower",
    "RetreatTP refuses to abandon lane near allied tower at 35% HP (stay & courier regen instead)")
laner._hp = 600 -- 60% HP even away from tower
Mock.world.towers = {}
local laneTp2 = SV.EvaluateRetreatTP(laner)
assertTrue((not laneTp2.shouldTP) and laneTp2.reason == "lane_hp_healthy_no_tp_needed",
    "RetreatTP refuses to TP out during laning at 60% HP")

-- 8. Adaptive Itemization preserves active currBuyingItemInPurchaseList & strips starting consumables
AI.ResetForTest()
local offRoleBot = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 4, level = 4 })
offRoleBot.purchaseListInReverseOrder = { "item_sheepstick", "item_soul_ring" }
offRoleBot.currBuyingItemInPurchaseList = "item_soul_ring"
AI.SyncRoleBuildIfOffRole(offRoleBot, 4)
local topItem = offRoleBot.purchaseListInReverseOrder[#offRoleBot.purchaseListInReverseOrder]
local hasTango = false
for i = 1, #offRoleBot.purchaseListInReverseOrder do
    if offRoleBot.purchaseListInReverseOrder[i] == "item_tango" then hasTango = true end
end
assertTrue(topItem == "item_soul_ring" and not hasTango,
    "SyncRoleBuildIfOffRole preserves active in-progress item on top and strips starting Tangos")

-- 9. Zero Teammate-Only C++ API calls on Enemies / Unseen Towers
local enemyIllusionCalled = false
local enemyAxe = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 6, level = 5, canBeSeen = true })
enemyAxe.IsIllusion = function() enemyIllusionCalled = true; return false end
Mock.world.currentBot = laner -- TEAM_RADIANT
assertTrue(H.IsRealHero(enemyAxe) and not enemyIllusionCalled,
    "H.IsRealHero never calls teammate-only IsIllusion() on enemy heroes")

local unseenMaxHpCalled = false
local unseenEnemyTower = Mock.NewUnit({
    name = "npc_dota_badguys_tower1_top", team = TEAM_DIRE, isHero = false, isTower = true, canBeSeen = false,
})
unseenEnemyTower.GetMaxHealth = function() unseenMaxHpCalled = true; return 1800 end
local towerPct = H.GetHealthPct(unseenEnemyTower)
assertTrue(towerPct == 1.0 and not unseenMaxHpCalled,
    "H.GetHealthPct never calls GetMaxHealth() on unseen enemy towers")

-- 10. Pro Team Tier 1 & Tier 2 Coordinated Tower Defense!
local TD = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
MS.ResetForTest(); H.ResetCacheForTest()
Mock.world.dotaTime = 600; Mock.world.gameTime = 600 -- 10:00

local midT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1400, maxHp = 1800, loc = Vector(-1500, -1400, 128),
})
local midT2 = Mock.NewUnit({
    name = "dota_goodguys_tower2_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 2100, maxHp = 2500, loc = Vector(-3500, -3000, 128),
})
local offT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_top", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1200, maxHp = 1800, loc = Vector(-6200, 1800, 128),
})
Mock.world.towers = {
    [TEAM_RADIANT] = { [TOWER_MID_1] = midT1, [TOWER_MID_2] = midT2, [TOWER_TOP_1] = offT1 },
}
Mock.world.creeps = {}

local tpSup4 = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local tpSup5 = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })
local tpPos1 = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true })

local allyMid  = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, level = 8, hp = 900, maxHp = 950, loc = Vector(-1800, -1600, 128) })
local allySup4 = Mock.NewUnit({ name = "npc_dota_hero_earthshaker", team = TEAM_RADIANT, pid = 3, level = 6, hp = 850, maxHp = 900, loc = Vector(-5500, 2000, 128), items = { [15] = tpSup4 } })
local allySup5 = Mock.NewUnit({ name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, level = 6, hp = 720, maxHp = 750, loc = Vector(3500, -5500, 128), items = { [15] = tpSup5 } })
local allyCarry = Mock.NewUnit({ name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 0, level = 8, hp = 950, maxHp = 950, loc = Vector(4200, -5800, 128), items = { [15] = tpPos1 } })

local pushE1 = Mock.NewUnit({ name = "npc_dota_hero_death_prophet", team = TEAM_DIRE, pid = 5, level = 8, hp = 1100, maxHp = 1100, loc = Vector(-1300, -1200, 128), canBeSeen = true })
local pushE2 = Mock.NewUnit({ name = "npc_dota_hero_lion",          team = TEAM_DIRE, pid = 6, level = 6, hp = 800,  maxHp = 800,  loc = Vector(-1250, -1250, 128), canBeSeen = true })
local pushE3 = Mock.NewUnit({ name = "npc_dota_hero_axe",           team = TEAM_DIRE, pid = 7, level = 7, hp = 1200, maxHp = 1200, loc = Vector(-1200, -1300, 128), canBeSeen = true })

Mock.world.heroes = { allyMid, allySup4, allySup5, allyCarry, pushE1, pushE2, pushE3 }
Mock.world.currentBot = allySup4

-- 10a. Mid T1 Team Squad Defense: Pos 4 TPs behind Mid T1 with high desire (>=0.78), Pos 1 stays farming at 10m!
local midT1Des4, midT1Plan4 = TD.EvaluateDefense(allySup4, LANE_MID, 0.25, 4)
assertTrue(midT1Des4 >= 0.78 and midT1Plan4 ~= nil and midT1Plan4.kind == "tp_defend",
    "Pro TowerDefense rallies Pos 4 with TP-behind-tower on contested Mid T1 (desire >= 0.78)")

Mock.world.currentBot = allyCarry
local midT1Des1, midT1Plan1 = TD.EvaluateDefense(allyCarry, LANE_MID, 0.20, 1)
assertTrue(midT1Plan1 == nil or midT1Plan1.kind ~= "tp_defend",
    "Pro Pos 1 discipline: early carry at 10:00 keeps farming instead of burning cross-map TP on T1")

-- 10b. Tier 2 Team Squad TP Defense: when Mid T1 is down & 3 enemies hit Mid T2, team rallies with TP (>=0.84)!
midT1._alive = false
Mock.world.dotaTime = 1200; Mock.world.gameTime = 1200 -- 20:00
pushE1._loc = Vector(-3200, -2800, 128)
pushE2._loc = Vector(-3150, -2850, 128)
pushE3._loc = Vector(-3100, -2900, 128)
allyMid._loc = Vector(-3600, -3100, 128)
Mock.world.currentBot = allySup5
H.ResetCacheForTest()
local t2Des5, t2Plan5 = TD.EvaluateDefense(allySup5, LANE_MID, 0.25, 5)
assertTrue(t2Des5 >= 0.84 and t2Plan5 ~= nil and t2Plan5.kind == "tp_defend" and (t2Plan5.squadCount or 0) >= 3,
    "Pro TowerDefense rallies full 3-4+ man squad with TP-behind-tower to defend Tier 2")

-- 10c. Anti-1v4 Staging: lone defender at Mid T2 vs 3 enemies holds behind tower while squad TPs in!
Mock.world.currentBot = allyMid
allyMid._loc = Vector(-3400, -2950, 128) -- slightly in front of holdPt (-3730, -3230)
local prevActN = #allyMid._actions
local staged = TD.ExecuteDefense(allyMid, LANE_MID, {
    kind = "tower_defend", struct = midT2, tier = 2, eNear = 3, aNear = 1, cNear = 0, squadCount = 4,
})
assertTrue(staged and allyMid._actions[prevActN + 1] and allyMid._actions[prevActN + 1].kind == "move",
    "Pro Anti-1v4 Staging: lone defender holds behind T2 instead of suiciding 1v3 while teammates arrive")

-- 10d. Uncontested Siege Wave: ONLY 1 closest defender responds (wave_clear_defend), far allies don't over-rotate!
Mock.world.heroes = { allyMid, allySup5 }
local siegeCreep = Mock.NewUnit({
    name = "npc_dota_badguys_siege", team = TEAM_DIRE, isHero = false, hp = 800, maxHp = 800,
    loc = Vector(-3350, -2950, 128), canBeSeen = true,
})
Mock.world.creeps = { siegeCreep }
Mock.world.currentBot = allyMid
local wDesClose, wPlanClose = TD.EvaluateDefense(allyMid, LANE_MID, 0.20, 2)
Mock.world.currentBot = allySup5
local wDesFar, wPlanFar = TD.EvaluateDefense(allySup5, LANE_MID, 0.20, 5)
assertTrue(wPlanClose ~= nil and wPlanClose.kind == "wave_clear_defend" and wDesClose >= 0.75 and wPlanFar == nil,
    "Pro Wave-Clear Defense assigns exactly 1 nearby hero to clear Siege wave without pulling far allies")

-- 10e. Pro Trade/Give-Up on Outnumbered Offlane T1: 4 enemies vs 1 lone responder -> trade instead of feeding!
Mock.world.creeps = {}
local pushE4 = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 8, level = 8, hp = 900, maxHp = 900, loc = Vector(-6000, 1800, 128), canBeSeen = true })
pushE1._loc = Vector(-6050, 1850, 128)
pushE2._loc = Vector(-6100, 1820, 128)
pushE3._loc = Vector(-6080, 1760, 128)
allySup4._loc = Vector(-5000, 1600, 128)
Mock.world.heroes = { allySup4, pushE1, pushE2, pushE3, pushE4 } -- other allies dead/far
Mock.world.currentBot = allySup4
local tradeDes, tradePlan = TD.EvaluateDefense(allySup4, LANE_TOP, 0.60, 4)
assertTrue(tradeDes <= 0.10 and tradePlan ~= nil and tradePlan.kind == "give_up_t1",
    "Pro Objective Trading abandons outnumbered Offlane T1 vs 4 enemies when team cannot rally")

-- 11. Valve Lua-Table-Proxy Safety: live Dota 2 wraps C++ handles as Lua TABLES (without _immortalMock)!
--     Verify ZERO calls to GetCooldown, IsCooldownReady, GetCooldownTimeRemaining, IsFullyCastable, TimeSinceDamagedByAnyHero!
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
EI.ResetForTest()
local forbiddenCalls = 0
local liveEnemyAb = Mock.NewAbility({ name = "warlock_rain_of_chaos", level = 2, isUltimate = true })
liveEnemyAb._immortalMock = nil -- simulates Valve's real live Lua proxy table!
liveEnemyAb.GetCooldown = function() forbiddenCalls = forbiddenCalls + 1; return 165 end
liveEnemyAb.IsCooldownReady = function() forbiddenCalls = forbiddenCalls + 1; return true end
liveEnemyAb.GetCooldownTimeRemaining = function() forbiddenCalls = forbiddenCalls + 1; return 0 end
liveEnemyAb.IsFullyCastable = function() forbiddenCalls = forbiddenCalls + 1; return true end

local liveEnemyBlink = Mock.NewAbility({ name = "item_blink", isItem = true })
liveEnemyBlink._immortalMock = nil
liveEnemyBlink.GetCooldown = function() forbiddenCalls = forbiddenCalls + 1; return 15 end
liveEnemyBlink.IsCooldownReady = function() forbiddenCalls = forbiddenCalls + 1; return true end
liveEnemyBlink.GetCooldownTimeRemaining = function() forbiddenCalls = forbiddenCalls + 1; return 0 end
liveEnemyBlink.IsFullyCastable = function() forbiddenCalls = forbiddenCalls + 1; return true end

local liveEnemyWarlock = Mock.NewUnit({
    name = "npc_dota_hero_warlock", team = TEAM_DIRE, pid = 9, level = 12,
    hp = 1100, maxHp = 1100, loc = Vector(1180, -1216, 0), canBeSeen = true,
    abilities = { liveEnemyAb }, items = { [0] = liveEnemyBlink },
})
liveEnemyWarlock._immortalMock = nil
liveEnemyWarlock.TimeSinceDamagedByAnyHero = function() forbiddenCalls = forbiddenCalls + 1; return 1.0 end

Mock.world.currentBot = allyMid
Mock.world.heroes = { allyMid, liveEnemyWarlock }
Mock.world.dotaTime = 1300; Mock.world.gameTime = 1300
EI.Update(TEAM_RADIANT, true)
CM.EstimateUnitBurst(liveEnemyWarlock, allyMid, 2.5)
CM.EstimateEnemySurvivalHP(liveEnemyWarlock, {}, 2.5)
assertTrue(forbiddenCalls == 0,
    "Zero teammate-only C++ calls on live Dota 2 enemy Lua table proxies (Warlock GetCooldown/IsCooldownReady/GetCooldownTimeRemaining/TimeSinceDamaged)")
end)()

--------------------------------------------------------------------------------
-- 33. Pro Laning Trade/TTK Math, Zero Early Rotations, Play-From-Behind & Pro Lane Sustain
--------------------------------------------------------------------------------
section("33. Pro Laning Trade/TTK, Zero Early Rotations, Play-From-Behind & Lane Sustain")
;(function()
local LB  = require(GetScriptDirectory() .. "/ImmortalAI/laning_brain")
local CMM = require(GetScriptDirectory() .. "/ImmortalAI/combat_modes")
local TD  = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local AI  = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local RV  = require(GetScriptDirectory() .. "/ImmortalAI/recipe_verifier")
local H   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
LB.ResetForTest(); CMM.ResetForTest(); MS.ResetForTest(); AI.ResetForTest(); H.ResetCacheForTest()

-- 1. Pro Lane Trade & TTK Math: COMMIT_KILL vs LOSING_TRADE vs WINNING_POKE
Mock.world.gameTime = 240; Mock.world.dotaTime = 240 -- 4:00 laning
local nukeQ = Mock.NewAbility({ name = "lina_dragon_slave", level = 2, damage = 170, castRange = 800, manaCost = 100, cooldownReady = true })
local myHero = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 0, level = 4,
    hp = 680, maxHp = 720, mp = 350, maxMp = 400, attackDmg = 62, attackRange = 670,
    loc = Vector(-400, -400, 128), abilities = { nukeQ },
})
local lowVictim = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_DIRE, pid = 5, level = 3,
    hp = 230, maxHp = 600, attackDmg = 48, attackRange = 600,
    loc = Vector(-100, -400, 128), canBeSeen = true,
})
Mock.world.currentBot = myHero
Mock.world.heroes = { myHero, lowVictim }
Mock.world.creeps = {}
Mock.world.towers = {}

local tKill = LB.EvaluateLaneTrade(myHero, lowVictim)
assertTrue(tKill.verdict == "COMMIT_KILL" and tKill.shouldKill and tKill.myTTK < tKill.enemyTTK,
    "LB.EvaluateLaneTrade commits decisively to finish kill when myTTK beats enemyTTK")
local laneKillAct = LB.EvaluateLaneAction(myHero, false)
assertTrue(laneKillAct.action == "kill_commit" and laneKillAct.target == lowVictim,
    "LB.EvaluateLaneAction executes kill_commit on TTK-verified low-HP lane target")

-- 1b. Losing Trade (outnumbered 1v2 + enemy creeps + recently damaged -> backs off instead of dying!)
local enemyUrsa = Mock.NewUnit({
    name = "npc_dota_hero_ursa", team = TEAM_DIRE, pid = 6, level = 4,
    hp = 850, maxHp = 850, attackDmg = 82, attackRange = 150,
    loc = Vector(-300, -400, 128), canBeSeen = true,
})
local enemySup = Mock.NewUnit({
    name = "npc_dota_hero_ogre_magi", team = TEAM_DIRE, pid = 7, level = 4,
    hp = 820, maxHp = 820, attackDmg = 72, attackRange = 150,
    loc = Vector(-280, -370, 128), canBeSeen = true,
})
local ec1 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-350, -390, 128), hp = 500, maxHp = 550 })
local ec2 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-360, -410, 128), hp = 500, maxHp = 550 })
local ec3 = Mock.NewUnit({ name = "npc_dota_creep_badguys_melee", team = TEAM_DIRE, isHero = false, loc = Vector(-340, -420, 128), hp = 500, maxHp = 550 })
myHero._hp = 380 -- 53% HP
myHero.WasRecentlyDamagedByAnyHero = function() return true end
Mock.world.heroes = { myHero, enemyUrsa, enemySup }
Mock.world.creeps = { ec1, ec2, ec3 }
local tLose = LB.EvaluateLaneTrade(myHero, enemyUrsa)
assertTrue(tLose.verdict == "LOSING_TRADE" and tLose.losingTrade,
    "LB.EvaluateLaneTrade identifies losing 1v2 + creep-aggro trade")
local backAct = LB.EvaluateLaneAction(myHero, false)
assertTrue(backAct.action == "losing_trade_back_off",
    "LB.EvaluateLaneAction backs off immediately on losing lane trade instead of feeding")

-- 2. Zero Premature Early Rotations (Laning XP Discipline!)
-- 2a. Normal 2 enemy laners near healthy T1 at 4:00 must NOT pull sidelaners out of lane XP!
local safeT1 = Mock.NewUnit({
    name = "dota_goodguys_tower1_mid", team = TEAM_RADIANT, isHero = false, isTower = true, isBuilding = true,
    hp = 1780, maxHp = 1800, loc = Vector(-1500, -1400, 128),
})
safeT1.TimeSinceDamagedByAnyHero = function() return 99 end
Mock.world.towers = { [TEAM_RADIANT] = { [TOWER_MID_1] = safeT1 } }
local farPos3 = Mock.NewUnit({
    name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, level = 5,
    hp = 900, maxHp = 900, mp = 350, maxMp = 400, loc = Vector(-5500, 2200, 128),
    items = { [15] = Mock.NewAbility({ name = "item_tpscroll", isItem = true, cooldownReady = true }) },
})
enemyUrsa._loc = Vector(-1100, -1100, 128)
enemySup._loc  = Vector(-1150, -1150, 128)
Mock.world.currentBot = farPos3
Mock.world.heroes = { farPos3, enemyUrsa, enemySup }
Mock.world.creeps = {}
local earlyDefD, earlyDefP = TD.EvaluateDefense(farPos3, LANE_MID, 0.20, 3)
assertTrue(earlyDefP == nil and earlyDefD <= 0.25,
    "TowerDefense does NOT pull sidelaners out of lane XP at 4:00 for normal enemy laners near healthy T1")

-- 2b. Pos 2/3 core at 6:30 (Level 5) stays in lane for Level 6 / 7:30 XP instead of rotating to gank!
Mock.world.gameTime = 390; Mock.world.dotaTime = 390 -- 6:30
local farIsoEnemy = Mock.NewUnit({
    name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 8, level = 5,
    hp = 400, maxHp = 700, loc = Vector(-3500, 1500, 128), canBeSeen = true,
})
Mock.world.heroes = { farPos3, farIsoEnemy }
H.ResetCacheForTest()
local earlyGank = CMM.EvaluateGank(farPos3, 3)
assertTrue(not earlyGank.active,
    "EvaluateGank holds Level 5 Pos 3 core in lane for Level 6 / 7:30 XP instead of early roaming")

-- 2c. Routine 2v2 healthy lane standoff does NOT trigger BOT_MODE_ATTACK overriding laning CS!
local allyLane1 = Mock.NewUnit({ name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 4, hp = 850, maxHp = 850, attackDmg = 60, loc = Vector(3000, -4000, 128) })
local allyLane2 = Mock.NewUnit({ name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, level = 3, hp = 600, maxHp = 600, attackDmg = 48, loc = Vector(2900, -4100, 128) })
local enLane1   = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_DIRE, pid = 5, level = 4, hp = 920, maxHp = 920, attackDmg = 62, loc = Vector(3450, -3950, 128), canBeSeen = true })
local enLane2   = Mock.NewUnit({ name = "npc_dota_hero_lich", team = TEAM_DIRE, pid = 6, level = 3, hp = 640, maxHp = 640, attackDmg = 50, loc = Vector(3550, -3900, 128), canBeSeen = true })
Mock.world.currentBot = allyLane1
Mock.world.heroes = { allyLane1, allyLane2, enLane1, enLane2 }
Mock.world.towers = {}
local lane2v2Des = CMM.EvaluateAttackOrTeamfight(allyLane1, true, 1)
assertTrue(lane2v2Des == 0,
    "EvaluateAttackOrTeamfight yields to LaningBrain during routine full-HP 2v2 laning standoff")

-- 3. Strict Pro Play-From-Behind Protocol (dodge open 2v2, fight under tower or 3v2, no solo non-smoke ganks!)
Mock.world.gameTime = 1200; Mock.world.dotaTime = 1200 -- 20:00 midgame
MS.ResetForTest()
MS.GetState(TEAM_RADIANT).posture = "BEHIND"
allyLane1._loc = Vector(0, 0, 128)
allyLane2._loc = Vector(-150, -100, 128)
enLane1._loc   = Vector(350, 0, 128); enLane1._hp = 1600; enLane1._maxHp = 1600
enLane2._loc   = Vector(450, 100, 128); enLane2._hp = 1300; enLane2._maxHp = 1300
allyLane1._hp  = 1400; allyLane1._maxHp = 1400
allyLane2._hp  = 1100; allyLane2._maxHp = 1100
Mock.world.currentBot = allyLane1
Mock.world.heroes = { allyLane1, allyLane2, enLane1, enLane2 }
Mock.world.towers = {}
H.ResetCacheForTest()
local behindOpenDes = CMM.EvaluateAttackOrTeamfight(allyLane1, false, 1)
assertTrue(behindOpenDes == 0,
    "Play-From-Behind protocol dodges open-map even-numbers 2v2 fight instead of chain-feeding")

-- With strict 3v2 numbers advantage while BEHIND -> DOES punish isolated enemy!
local allyLane3 = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, level = 12, hp = 1200, maxHp = 1200, loc = Vector(-100, 150, 128) })
Mock.world.heroes = { allyLane1, allyLane2, allyLane3, enLane1, enLane2 }
local behind3v2Des = CMM.EvaluateAttackOrTeamfight(allyLane1, false, 1)
assertTrue(behind3v2Des >= 0.84,
    "Play-From-Behind protocol commits cleanly when catching enemies with 3v2 numbers advantage")

-- Non-smoke solo gank while BEHIND is rejected!
local soloFarE = Mock.NewUnit({ name = "npc_dota_hero_sniper", team = TEAM_DIRE, pid = 7, level = 12, hp = 500, maxHp = 1200, loc = Vector(2000, 0, 128), canBeSeen = true })
Mock.world.heroes = { allyLane3, soloFarE }
Mock.world.currentBot = allyLane3
H.ResetCacheForTest()
local behindGank = CMM.EvaluateGank(allyLane3, 2)
assertTrue(not behindGank.active,
    "Play-From-Behind protocol rejects risky non-Smoke solo ganks while team is behind")

-- 4. Pro Lane Sustain Itemization (Build-Path Ring of Health, Ring of Protection vs Phys, Stick/Raindrop vs Spell Spam, Tango vs Emergency Salve!)
local origGIC = _G.GetItemComponents
local origCost = _G.GetItemCost
_G.GetItemComponents = function(name)
    if name == "item_bfury" then return { { "item_ring_of_health", "item_void_stone", "item_broadsword", "item_quelling_blade" } } end
    return {}
end
_G.GetItemCost = function(name)
    local t = { item_ring_of_health = 700, item_ring_of_protection = 175, item_magic_stick = 200, item_infused_raindrop = 225, item_tango = 90, item_flask = 110 }
    return t[name] or 200
end
RV.ResetCache()
Mock.world.gameTime = 240; Mock.world.dotaTime = 240

-- 4a. Build-Path Sustain: AM planning Battle Fury at 65% HP with 750g -> buys Ring of Health (zero wasted gold!)
local amLaner = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 0, level = 5,
    hp = 480, maxHp = 750, gold = 760, loc = Vector(2500, -4200, 128),
})
amLaner.purchaseListInReverseOrder = { "item_manta", "item_bfury" }
Mock.world.currentBot = amLaner
Mock.world.heroes = { amLaner }
local pickRoH = AI.EvaluateProLaneSustain(amLaner, 1)
assertTrue(pickRoH ~= nil and pickRoH.item == "item_ring_of_health" and pickRoH.isBuildPath,
    "Pro Lane Sustain accelerates build-path Ring of Health for Battle Fury hero instead of spamming Salves")

-- 4b. Physical Harass Counter: Hero laning vs Drow Ranger buys Ring of Protection (+2 armor, 175g)!
local drowEnemy = Mock.NewUnit({ name = "npc_dota_hero_drow_ranger", team = TEAM_DIRE, pid = 5, level = 4, loc = Vector(2900, -4200, 128), canBeSeen = true })
local offLaner = Mock.NewUnit({
    name = "npc_dota_hero_centaur", team = TEAM_RADIANT, pid = 2, level = 4,
    hp = 620, maxHp = 900, gold = 250, loc = Vector(2500, -4200, 128),
})
offLaner.purchaseListInReverseOrder = { "item_blink" }
Mock.world.currentBot = offLaner
Mock.world.heroes = { offLaner, drowEnemy }
local pickRoP = AI.EvaluateProLaneSustain(offLaner, 3)
assertTrue(pickRoP ~= nil and pickRoP.item == "item_ring_of_protection",
    "Pro Lane Sustain buys Ring of Protection (+2 armor) against physical lane harass (Drow Ranger)")

-- 4c. Spell Spam Counter: Hero laning vs Bristleback buys Magic Stick, then Infused Raindrop at 3:00+!
local bbEnemy = Mock.NewUnit({ name = "npc_dota_hero_bristleback", team = TEAM_DIRE, pid = 6, level = 4, loc = Vector(2900, -4200, 128), canBeSeen = true })
Mock.world.heroes = { offLaner, bbEnemy }
local pickStick = AI.EvaluateProLaneSustain(offLaner, 3)
assertTrue(pickStick ~= nil and pickStick.item == "item_magic_stick",
    "Pro Lane Sustain buys Magic Stick against spell-spam laner (Bristleback)")
offLaner._items[0] = Mock.NewAbility({ name = "item_magic_stick", isItem = true })
Mock.world.itemStock["item_infused_raindrop"] = 2
local pickDrop = AI.EvaluateProLaneSustain(offLaner, 3)
assertTrue(pickDrop ~= nil and pickDrop.item == "item_infused_raindrop",
    "Pro Lane Sustain buys Infused Raindrop at 3:00+ vs spell-spam laner once Stick is owned")

-- 4d. Consumable discipline: 60% HP chip -> Tango (NOT Salve!); 30% HP critical -> emergency Salve!
local genericLaner = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 4,
    hp = 480, maxHp = 800, gold = 200, loc = Vector(2500, -4200, 128),
})
genericLaner.purchaseListInReverseOrder = { "item_echo_sabre" }
Mock.world.currentBot = genericLaner
Mock.world.heroes = { genericLaner }
local pickChip = AI.EvaluateProLaneSustain(genericLaner, 1)
assertTrue(pickChip ~= nil and pickChip.item == "item_tango",
    "Pro Lane Sustain uses gold-efficient Tango (not Salve) for mild 60% HP chip harass")
genericLaner._hp = 240 -- 30% HP emergency!
local pickEmerg = AI.EvaluateProLaneSustain(genericLaner, 1)
assertTrue(pickEmerg ~= nil and pickEmerg.item == "item_flask",
    "Pro Lane Sustain buys emergency Salve when critically low (<38% HP)")

_G.GetItemComponents = origGIC
_G.GetItemCost = origCost
RV.ResetCache()
end)()

--------------------------------------------------------------------------------
-- 34. Pro Team Roshan Coordination (Zero 1-by-1 Deaths) & All-Hero Farm/Roshan Spells
--------------------------------------------------------------------------------
section("34. Pro Team Roshan Coordination & All-Hero Low-CD Farm / Roshan Spells")
;(function()
local FO = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
local CO = require(GetScriptDirectory() .. "/ImmortalAI/combat_optimizer")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local H  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
MS.ResetForTest(); H.ResetCacheForTest()

Mock.world.gameTime = 1320; Mock.world.dotaTime = 1320 -- 22:00
local pitLoc = FO.GetRoshanPitLocation()
local roshan = Mock.NewUnit({
    name = "npc_dota_roshan", team = TEAM_NEUTRAL, isHero = false,
    hp = 6800, maxHp = 7000, loc = pitLoc, canBeSeen = true,
})

-- 1. Lone non-solo hero stages OUTSIDE the pit instead of entering 1v1 and dying to Roshan!
local loneSven = Mock.NewUnit({
    name = "npc_dota_hero_sven", team = TEAM_RADIANT, pid = 0, level = 14,
    hp = 1600, maxHp = 1800, armor = 12, attackRange = 150,
    loc = Vector(pitLoc.x - 450, pitLoc.y + 450, 128),
})
Mock.world.currentBot = loneSven
Mock.world.heroes = { loneSven }
Mock.world.neutrals = { roshan }
Mock.world.creeps = {}
H.ResetCacheForTest()
local soloWait = FO.EvaluateTeamRoshanPlan(loneSven, roshan, pitLoc, 1)
assertTrue(soloWait.action == "stage_wait_team",
    "Pro Roshan Coordinator stages lone non-solo hero outside pit until team arrives")

-- 2. True Solo-Rosh Slayer (Ursa lvl 9 with Morbid Mask) IS permitted to start Roshan!
local ursaSlayer = Mock.NewUnit({
    name = "npc_dota_hero_ursa", team = TEAM_RADIANT, pid = 1, level = 10,
    hp = 1350, maxHp = 1400, armor = 10, attackRange = 150,
    loc = Vector(pitLoc.x - 200, pitLoc.y + 200, 128),
    items = { [0] = Mock.NewAbility({ name = "item_lifesteal", isItem = true }) },
})
Mock.world.currentBot = ursaSlayer
Mock.world.heroes = { ursaSlayer }
H.ResetCacheForTest()
assertTrue(FO.CanSoloRoshan(ursaSlayer), "FO.CanSoloRoshan recognizes Ursa with Morbid Mask")
local ursaPlan = FO.EvaluateTeamRoshanPlan(ursaSlayer, roshan, pitLoc, 1)
assertTrue(ursaPlan.action == "attack_roshan", "Solo-Rosh Slayer Ursa engages Roshan cleanly")

-- 3. Team Squad Entry Together (3 healthy allies at pit -> attack_roshan) & Squishy Support avoids melee tanking!
local tankMars = Mock.NewUnit({
    name = "npc_dota_hero_mars", team = TEAM_RADIANT, pid = 2, level = 14,
    hp = 1900, maxHp = 2000, armor = 14, attackRange = 150,
    loc = Vector(pitLoc.x - 140, pitLoc.y + 140, 128),
})
local squishyCM = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4, level = 11,
    hp = 950, maxHp = 1000, armor = 4, attackRange = 600,
    loc = Vector(pitLoc.x - 90, pitLoc.y + 90, 128), -- accidentally inside Roshan melee range!
})
Mock.world.heroes = { loneSven, tankMars, squishyCM }
Mock.world.currentBot = loneSven
H.ResetCacheForTest()
local squadGo = FO.EvaluateTeamRoshanPlan(loneSven, roshan, pitLoc, 1)
assertTrue(squadGo.action == "attack_roshan" and squadGo.readyAllies == 3,
    "Pro Roshan Coordinator commits together once 3+ healthy allies assemble")

Mock.world.currentBot = squishyCM
local cmPos = FO.EvaluateTeamRoshanPlan(squishyCM, roshan, pitLoc, 5)
assertTrue(cmPos.action == "reposition_ranged",
    "Squishy Pos 5 support repositions to pit-edge ranged pocket instead of melee-tanking Roshan")

-- 4. Bulletproof Aggro-Swap vs Anti-Death Abort (ZERO deaths to Roshan!)
roshan.GetAttackTarget = function() return tankMars end
tankMars._hp = 720 -- 36% HP (<44%!), while loneSven is healthy at pit!
loneSven._loc = Vector(pitLoc.x - 180, pitLoc.y + 180, 128)
Mock.world.currentBot = tankMars
H.ResetCacheForTest()
local swapPlan = FO.EvaluateTeamRoshanPlan(tankMars, roshan, pitLoc, 3)
assertTrue(swapPlan.action == "pass_aggro",
    "Low-HP Roshan tank steps cleanly toward pit entrance to pass aggro to healthy teammate")

-- When NO healthier teammate is in pit and tank drops to 35% -> ABORT cleanly instead of dying!
Mock.world.heroes = { tankMars }
H.ResetCacheForTest()
local abortPlan = FO.EvaluateTeamRoshanPlan(tankMars, roshan, pitLoc, 3)
assertTrue(abortPlan.action == "abort_low_hp",
    "Low-HP hero with no healthy tank aborts Roshan pit instead of dying to Roshan")

-- 5. Pro Roshan Killing Spells (Armor Shred, Summons, Pit Heals, Steroids, Low-CD Nukes!)
roshan.GetAttackTarget = function() return tankMars end
tankMars._hp = 1100 -- 55% HP (<82% so Jugg Healing Ward triggers!)

-- 5a. Slardar prioritizes Corrosive Haze armor shred on Roshan!
local slarBot = Mock.NewUnit({
    name = "npc_dota_hero_slardar", team = TEAM_RADIANT, pid = 2, level = 12,
    hp = 1500, maxHp = 1600, mp = 400, maxMp = 500, mode = BOT_MODE_ROSHAN,
    loc = Vector(pitLoc.x - 180, pitLoc.y + 180, 128),
    abilities = {
        Mock.NewAbility({ name = "slardar_slithereen_crush", level = 4, damage = 240, manaCost = 90, cooldown = 8, behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
        Mock.NewAbility({ name = "slardar_amplify_damage", level = 2, damage = 0, manaCost = 25, castRange = 700, cooldown = 5, behavior = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET }),
    },
})
Mock.world.currentBot = slarBot
Mock.world.heroes = { slarBot, tankMars }
Mock.world.neutrals = { roshan }
local uSlar, actSlar = CO.OptimizeCombatAndFarmSpells(slarBot)
assertTrue(uSlar and actSlar == "roshan_spell_slardar_amplify_damage",
    "Slardar prioritizes Corrosive Haze armor-shred on Roshan before nukes")

-- 5b. Lycan spawns Wolves to tank Roshan & Juggernaut drops Healing Ward for injured pit tank!
local lycanBot = Mock.NewUnit({
    name = "npc_dota_hero_lycan", team = TEAM_RADIANT, pid = 0, level = 12,
    hp = 1400, maxHp = 1500, mp = 380, maxMp = 450, mode = BOT_MODE_ROSHAN,
    loc = Vector(pitLoc.x - 180, pitLoc.y + 180, 128),
    abilities = {
        Mock.NewAbility({ name = "lycan_summon_wolves", level = 4, manaCost = 110, cooldown = 28, behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
    },
})
Mock.world.currentBot = lycanBot
local uLyc, actLyc = CO.OptimizeCombatAndFarmSpells(lycanBot)
assertTrue(uLyc and actLyc == "roshan_buff_lycan_summon_wolves",
    "Lycan casts Summon Wolves inside Roshan pit to tank bashes & boost DPS")

local juggBot = Mock.NewUnit({
    name = "npc_dota_hero_juggernaut", team = TEAM_RADIANT, pid = 0, level = 13,
    hp = 1500, maxHp = 1600, mp = 380, maxMp = 450, mode = BOT_MODE_ROSHAN,
    loc = Vector(pitLoc.x - 200, pitLoc.y + 200, 128),
    abilities = {
        Mock.NewAbility({ name = "juggernaut_healing_ward", level = 2, manaCost = 140, cooldown = 60, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
    },
})
Mock.world.currentBot = juggBot
Mock.world.heroes = { juggBot, tankMars }
local uJugg, actJugg = CO.OptimizeCombatAndFarmSpells(juggBot)
assertTrue(uJugg and actJugg == "roshan_buff_juggernaut_healing_ward",
    "Juggernaut drops Healing Ward inside Roshan pit when tank is below 82% HP")

-- 5c. Lina casts low-CD Dragon Slave on Roshan!
local linaRosh = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, level = 14,
    hp = 1200, maxHp = 1200, mp = 600, maxMp = 900, mode = BOT_MODE_ROSHAN,
    loc = Vector(pitLoc.x - 280, pitLoc.y + 280, 128),
    abilities = {
        Mock.NewAbility({ name = "lina_dragon_slave", level = 4, damage = 310, manaCost = 115, castRange = 800, cooldown = 8, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
    },
})
Mock.world.currentBot = linaRosh
local uLinR, actLinR = CO.OptimizeCombatAndFarmSpells(linaRosh)
assertTrue(uLinR and actLinR == "roshan_nuke_lina_dragon_slave",
    "Lina casts low-CD Dragon Slave onto Roshan to melt pit HP faster")

-- 6. All-Hero Low-CD Farming Spells (Steroids + Universal Auto-Discovery + Zero Ultimate/Escape Waste!)
local anc1 = Mock.NewUnit({ name = "npc_dota_neutral_black_dragon", team = TEAM_NEUTRAL, isHero = false, hp = 1500, maxHp = 1500, loc = Vector(-2800, 350, 256), canBeSeen = true })
anc1.IsAncientCreep = function() return true end
local anc2 = Mock.NewUnit({ name = "npc_dota_neutral_black_drake", team = TEAM_NEUTRAL, isHero = false, hp = 900, maxHp = 900, loc = Vector(-2760, 380, 256), canBeSeen = true })
anc2.IsAncientCreep = function() return true end

-- 6a. Curated farm steroid (Ursa Overpower on Ancients!)
local ursaFarm = Mock.NewUnit({
    name = "npc_dota_hero_ursa", team = TEAM_RADIANT, pid = 0, level = 10,
    hp = 1300, maxHp = 1400, mp = 320, maxMp = 500, mode = BOT_MODE_FARM,
    loc = Vector(-2900, 350, 256),
    abilities = {
        Mock.NewAbility({ name = "ursa_overpower", level = 4, manaCost = 60, cooldown = 10, behavior = DOTA_ABILITY_BEHAVIOR_NO_TARGET }),
    },
})
Mock.world.currentBot = ursaFarm
Mock.world.heroes = { ursaFarm }
Mock.world.neutrals = { anc1, anc2 }
Mock.world.creeps = {}
local uUF, actUF = CO.OptimizeCombatAndFarmSpells(ursaFarm)
assertTrue(uUF and actUF == "farm_buff_ursa_overpower",
    "Pro Farm Spells activates Ursa Overpower steroid while clearing Ancient camp")

-- 6b. Universal Low-CD Auto-Discovery (generic hero low-CD spell NOT in hardcoded list!)
--     AND verifies it NEVER wastes Ultimates or blacklisted escapes (antimage_blink)!
local customHero = Mock.NewUnit({
    name = "npc_dota_hero_kez", team = TEAM_RADIANT, pid = 1, level = 10,
    hp = 1200, maxHp = 1300, mp = 450, maxMp = 600, mode = BOT_MODE_FARM,
    loc = Vector(-2900, 350, 256),
    abilities = {
        Mock.NewAbility({ name = "antimage_blink", level = 4, damage = 0, manaCost = 45, cooldown = 6, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
        Mock.NewAbility({ name = "big_teamfight_ult", level = 2, damage = 500, manaCost = 150, cooldown = 12, isUltimate = true, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
        Mock.NewAbility({ name = "custom_hero_lowcd_slash", level = 4, damage = 190, manaCost = 75, castRange = 550, cooldown = 9, behavior = DOTA_ABILITY_BEHAVIOR_POINT }),
    },
})
Mock.world.currentBot = customHero
Mock.world.heroes = { customHero }
local uUni, actUni = CO.OptimizeCombatAndFarmSpells(customHero)
assertTrue(uUni and actUni == "farm_lowcd_custom_hero_lowcd_slash",
    "Universal Low-CD Farm Discovery casts low-CD non-ultimate spell while skipping blinks & ultimates")
end)()

--------------------------------------------------------------------------------
-- 35. Removed-Item Sanitizer, Quickbuy Preview, Combine-Bug Self-Healer &
--     Pro Wards / Dust / Smoke Regression Tests
--------------------------------------------------------------------------------
print("\n[35] Testing Sanitizer, Quickbuy, Completion Healer & Wards/Dust/Smoke")
;(function()
local RV = require(GetScriptDirectory() .. "/ImmortalAI/recipe_verifier")
local WI = require(GetScriptDirectory() .. "/ImmortalAI/ward_intel")
local FS = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
RV.ResetCache()
WI.ResetForTest()
FS.ResetForTest()

local function newItem(name, extra)
    local opts = { name = name, isItem = true }
    if extra then
        for k, v in pairs(extra) do opts[k] = v end
    end
    local it = Mock.NewAbility(opts)
    if extra and extra.charges ~= nil then
        it.GetCurrentCharges = function() return extra.charges end
    end
    if extra and extra.secondaryCharges ~= nil then
        it.GetSecondaryCharges = function() return extra.secondaryCharges end
    end
    return it
end

-- 1. Removed / misspelled patch item auto-replacement & deduplication
local origGetItemComp = _G.GetItemComponents
local origGetItemCost = _G.GetItemCost
_G.GetItemComponents = function(name)
    if name == "item_soul_ring" then
        return { { "item_ring_of_protection", "item_gauntlets", "item_gauntlets", "item_recipe_soul_ring" } }
    elseif name == "item_pipe" then
        return { { "item_cloak", "item_headdress", "item_ring_of_tarrasque", "item_recipe_pipe" } }
    elseif name == "item_vladmir" then
        return { { "item_ring_of_basilius", "item_buckler", "item_lifesteal", "item_blades_of_attack" } }
    elseif name == "item_gungir" then
        return { { "item_rod_of_atos", "item_maelstrom", "item_recipe_gungir" } }
    elseif name == "item_greater_crit" then
        return { { "item_lesser_crit", "item_demon_edge", "item_recipe_greater_crit" } }
    elseif name == "item_manta" then
        return { { "item_yasha", "item_diadem", "item_recipe_manta" } }
    elseif name == "item_yasha" then
        return { { "item_blade_of_alacrity", "item_band_of_elvenskin", "item_recipe_yasha" } }
    elseif name == "item_black_king_bar" then
        return { { "item_ogre_axe", "item_mithril_hammer", "item_recipe_black_king_bar" } }
    elseif name == "item_power_treads" then
        return { { "item_boots", "item_gloves", "item_belt_of_strength" } }
    elseif name == "item_bfury" then
        return { { "item_broadsword", "item_claymore", "item_quelling_blade", "item_cornucopia" } }
    end
    return {}
end
_G.GetItemCost = function(name)
    local costs = {
        item_branches = 50, item_faerie_fire = 65, item_tango = 90,
        item_ring_of_protection = 175, item_gauntlets = 140, item_recipe_soul_ring = 350,
        item_soul_ring = 805, item_boots = 500, item_gloves = 450, item_belt_of_strength = 450,
        item_power_treads = 1400, item_bfury = 4100, item_broadsword = 1000, item_claymore = 1350,
        item_quelling_blade = 100, item_cornucopia = 1200,
        item_yasha = 2100, item_diadem = 1000, item_recipe_manta = 1550, item_manta = 4650,
        item_black_king_bar = 4050, item_ogre_axe = 1000, item_mithril_hammer = 1600, item_recipe_black_king_bar = 1450,
        item_pipe = 3725, item_vladmir = 2200, item_gungir = 5750, item_greater_crit = 5100,
        item_blade_of_alacrity = 1000, item_band_of_elvenskin = 450, item_recipe_yasha = 650,
        item_cloak = 800, item_headdress = 425, item_ring_of_tarrasque = 1700, item_recipe_pipe = 800,
        item_ring_of_basilius = 425, item_buckler = 425, item_lifesteal = 900, item_blades_of_attack = 450,
        item_rod_of_atos = 2250, item_maelstrom = 2950, item_recipe_gungir = 550,
        item_lesser_crit = 2000, item_demon_edge = 2200, item_recipe_greater_crit = 900,
        -- Removed items return 0 in live engine!
        item_eternal_shroud = 0, item_wraith_pact = 0, item_necronomicon = 0,
        item_tome_of_knowledge = 0, item_gungnir = 0, item_daedalus = 0,
        item_totally_deleted_799 = 0,
    }
    return costs[name] or 0
end
RV.ResetCache()

local sanBot = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 0, gold = 900 })
-- Reverse stack order: #rev is bought FIRST
sanBot.purchaseListInReverseOrder = {
    "item_totally_deleted_799",
    "item_daedalus",
    "item_gungnir",
    "item_tome_of_knowledge",
    "item_necronomicon",
    "item_wraith_pact",
    "item_pipe",              -- already queued -> eternal_shroud replacement should dedupe cleanly!
    "item_eternal_shroud",
}
local repCnt, remCnt = RV.SanitizePurchaseQueue(sanBot, nil)
assertTrue(repCnt == 3 and remCnt == 4,
    "SanitizePurchaseQueue replaces wraith_pact/gungnir/daedalus and deduplicates eternal_shroud against existing item_pipe")
local hasShroud = false
local pipeCount = 0
for _, nm in ipairs(sanBot.purchaseListInReverseOrder) do
    if nm == "item_eternal_shroud" or nm == "item_necronomicon" or nm == "item_totally_deleted_799" then hasShroud = true end
    if nm == "item_pipe" then pipeCount = pipeCount + 1 end
end
assertTrue(not hasShroud, "Sanitized queue contains ZERO removed patch items")
assertEq(pipeCount, 1, "SanitizePurchaseQueue deduplicates item_pipe instead of queuing two Pipes")

-- 2. Quickbuy next-4 planned items preview & formatter
local qbBot = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 1, gold = 500,
    items = { [0] = newItem("item_boots") },
})
qbBot.currBuyingItemInPurchaseList = "item_power_treads"
qbBot.purchaseListInReverseOrder = {
    "item_greater_crit",
    "item_black_king_bar",
    "item_manta",
    "item_bfury",
    "item_power_treads",
    "item_double_branches", -- virtual bundle skipped in Quickbuy preview
}
local preview = RV.GetQuickBuyPreview(qbBot, 4, nil)
assertEq(#preview, 4, "GetQuickBuyPreview returns exactly next 4 real planned items")
assertEq(preview[1].displayName, "Power Treads", "Quickbuy #1 is current target Power Treads")
assertEq(preview[2].displayName, "Battle Fury", "Quickbuy #2 is Battle Fury")
assertEq(preview[3].displayName, "Manta Style", "Quickbuy #3 is Manta Style")
assertEq(preview[4].displayName, "BKB", "Quickbuy #4 is BKB")
local planText = RV.FormatQuickBuyPlan(qbBot, 4, nil)
assertTrue(string.find(planText, "Power Treads (400g left) -> Battle Fury -> Manta Style -> BKB", 1, true) ~= nil,
    "FormatQuickBuyPlan prints exact remaining gold + next 4 items cleanly")

-- 3. Item Completion Checker & Self-Healer (all 4 Dota 2 combine/slot failure modes!)
-- 3a. Combine-lock unlock
local lockUnlocked = false
local lockedGauntlet = newItem("item_gauntlets")
lockedGauntlet.IsCombineLocked = function() return true end
local healBot = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2, loc = Vector(0, 0, 0),
    items = {
        [0] = newItem("item_ring_of_protection"),
        [1] = lockedGauntlet,
        [2] = newItem("item_gauntlets"),
        [3] = newItem("item_recipe_soul_ring"),
    },
})
healBot.currBuyingItemInPurchaseList = "item_soul_ring"
healBot.ActionImmediate_SetItemCombineLock = function(_, it, val)
    if it == lockedGauntlet and val == false then lockUnlocked = true end
end
local actLock = RV.AuditAndHealIncompleteItems(healBot, nil, nil)
assertEq(actLock, "unlocked_combine", "AuditAndHealIncompleteItems detects and unlocks combine-locked component")
assertTrue(lockUnlocked, "ActionImmediate_SetItemCombineLock(item, false) invoked on locked component")

-- 3b. Stash slot 9 (not slot 14!) courier dispatch
local courierDispatched = false
local mockCourier = { _state = COURIER_STATE_AT_BASE }
local origGetCourierState = _G.GetCourierState
_G.GetCourierState = function(c) return c and c._state or COURIER_STATE_IDLE end
local stashBot = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 3, loc = Vector(1000, 1000, 0),
    items = {
        [0] = newItem("item_ring_of_protection"),
        [1] = newItem("item_gauntlets"),
        [2] = newItem("item_gauntlets"),
        [9] = newItem("item_recipe_soul_ring"), -- slot 9 in stash!
    },
})
stashBot.currBuyingItemInPurchaseList = "item_soul_ring"
stashBot.ActionImmediate_Courier = function(_, c, cmd)
    if c == mockCourier and cmd == COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS then courierDispatched = true end
end
local actStash = RV.AuditAndHealIncompleteItems(stashBot, nil, mockCourier)
assertEq(actStash, "dispatched_courier", "AuditAndHealIncompleteItems dispatches idle courier for component in Stash slot 9")
assertTrue(courierDispatched, "Courier immediately dispatched to deliver stashed Soul Ring recipe")

-- 3c. Full 9/9 inventory filler eviction to unblock final component delivery!
local droppedName = nil
local fullBot = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 4, loc = Vector(2000, 2000, 0),
    items = {
        [0] = newItem("item_ring_of_protection"),
        [1] = newItem("item_gauntlets"),
        [2] = newItem("item_gauntlets"),
        [3] = newItem("item_boots"),
        [4] = newItem("item_bfury"),
        [5] = newItem("item_black_king_bar"),
        [6] = newItem("item_manta"),
        [7] = newItem("item_branches"),          -- disposable 50g filler blocking delivery!
        [8] = newItem("item_tpscroll"),
        [9] = newItem("item_recipe_soul_ring"),  -- waiting in stash!
    },
})
fullBot.currBuyingItemInPurchaseList = "item_soul_ring"
fullBot.DistanceFromFountain = function() return 4000 end
fullBot.DistanceFromSecretShop = function() return 3000 end
fullBot.Action_DropItem = function(_, it) droppedName = it and it:GetName() end
local actEvict = RV.AuditAndHealIncompleteItems(fullBot, nil, mockCourier)
assertEq(actEvict, "freed_slot", "AuditAndHealIncompleteItems evicts cheap filler when 9/9 full blocks completion")
assertEq(droppedName, "item_branches", "Evicts lowest-cost non-component filler (item_branches), never core/TP/recipe parts")

-- 3d. Dota 2 backpack auto-combine glitch recovery (all components in 0..8, recipe in backpack slot 6 -> swap into main!)
local swappedA, swappedB = nil, nil
local bpGlitchBot = Mock.NewUnit({
    name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 5, loc = Vector(1500, 1500, 0),
    items = {
        [0] = newItem("item_ring_of_protection"),
        [1] = newItem("item_gauntlets"),
        [2] = newItem("item_gauntlets"),
        [6] = newItem("item_recipe_soul_ring"), -- stuck in backpack!
    },
})
bpGlitchBot.currBuyingItemInPurchaseList = "item_soul_ring"
bpGlitchBot.ActionImmediate_SwapItems = function(_, a, b) swappedA, swappedB = a, b end
local actSwap = RV.AuditAndHealIncompleteItems(bpGlitchBot, nil, nil)
assertEq(actSwap, "swapped_to_combine", "AuditAndHealIncompleteItems swaps backpack component into main to force Dota 2 assembly")
assertTrue(swappedA == 6 and swappedB >= 0 and swappedB <= 5, "Swapped slot 6 (backpack) into an empty main slot 0..5")

-- 4. Orphaned half-built item recovery
local orphBot = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 6,
    items = {
        [0] = newItem("item_yasha"),
        [1] = newItem("item_diadem"),
    },
})
orphBot.purchaseListInReverseOrder = {
    "item_greater_crit",
    "item_manta",          -- 2/3 components owned (~3100g invested!) -> should be promoted!
    "item_black_king_bar", -- top of queue, 0 parts owned
}
local orphIdx, orphName = RV.FindOrphanedIncompleteTarget(orphBot, nil)
assertEq(orphName, "item_manta", "FindOrphanedIncompleteTarget detects half-built Manta (Yasha+Diadem) and promotes it")
assertEq(orphIdx, 2, "Returns exact queue index of orphaned incomplete item")

-- 5. Ward Dispenser exact charge detection & backpack ward detection
local sentryOnlyDispenser = newItem("item_ward_dispenser", { charges = 0, secondaryCharges = 2 })
local dispBot = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4,
    items = { [7] = sentryOnlyDispenser }, -- sitting in backpack slot 7!
})
local fObs, fObsSlot, fSen, fSenSlot = WI.FindWardItems(dispBot)
assertTrue(fObs == nil and fObsSlot == -1, "FindWardItems does NOT treat 0-Observer / 2-Sentry dispenser as an Observer Ward")
assertTrue(fSen == sentryOnlyDispenser and fSenSlot == 7, "FindWardItems detects Sentry charges in backpack slot 7")

-- 6. Pro Dust of Appearance (tree-agnostic, active Glimmer fade + vanished invis enemy + skips already-dusted)
local dustBot = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4, loc = Vector(0, 0, 0) })
local glimmerEnemy = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_DIRE, pid = 5, loc = Vector(500, 0, 0), canBeSeen = true,
    modifiers = { { name = "modifier_item_glimmer_cape_fade", rem = 4.0 } },
})
Mock.world.heroes = { dustBot, glimmerEnemy }
Mock.world.currentBot = dustBot
local popGlim, reasonGlim = WI.ShouldPopDust(dustBot)
assertTrue(popGlim and reasonGlim == "active_invis_modifier", "ShouldPopDust immediately dusts enemy fading with Glimmer Cape regardless of trees")

-- Already dusted enemy should NOT waste a second Dust!
table.insert(glimmerEnemy._modifiers, { name = "modifier_item_dustofappearance", rem = 8.0 })
local popAlready = WI.ShouldPopDust(dustBot)
assertTrue(not popAlready, "ShouldPopDust does NOT waste Dust on an enemy already debuffed by Dust")

-- Vanished Riki 1.2s ago at 750u (previously missed by OHA's 0.2-0.5s & <600u & #trees<5 bugs!)
local vanishedRiki = Mock.NewUnit({
    name = "npc_dota_hero_riki", team = TEAM_DIRE, pid = 5, loc = Vector(750, 0, 0), canBeSeen = false,
})
vanishedRiki._timeSinceSeen = 1.2
Mock.world.heroes = { dustBot, vanishedRiki }
Mock.world.players[TEAM_DIRE] = { 5 }
Mock.world.selectedHeroes[5] = "npc_dota_hero_riki"
local popVanish, reasonVanish = WI.ShouldPopDust(dustBot)
assertTrue(popVanish and reasonVanish == "vanished_invis_enemy", "ShouldPopDust dusts vanished Riki within 980u up to 2.5s after disappearing")

-- 7. Pro Smoke of Deceit (strict AND enemy+tower check + coordinated group smoke!)
Mock.world.dotaTime = 900
local smokeBot = Mock.NewUnit({ name = "npc_dota_hero_lion", team = TEAM_RADIANT, pid = 4, loc = Vector(-1000, -1000, 0), mode = BOT_MODE_TEAM_ROAM })
local allyA = Mock.NewUnit({ name = "npc_dota_hero_axe", team = TEAM_RADIANT, pid = 2, loc = Vector(-900, -1000, 0), hp = 1400, maxHp = 1500 })
local allyB = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, loc = Vector(-1100, -950, 0), hp = 1100, maxHp = 1200 })
local enemyTowerNear = Mock.NewUnit({ name = "dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, loc = Vector(-400, -1000, 0), canBeSeen = true })
Mock.world.heroes = { smokeBot, allyA, allyB }
Mock.world.towers[TEAM_DIRE] = { enemyTowerNear }
Mock.world.currentBot = smokeBot

local smNearTower, smReasonT = FS.ShouldPopSmokeNow(smokeBot)
assertTrue(not smNearTower, "ShouldPopSmokeNow refuses to pop Smoke within 1200u of an enemy tower (fixes OHA or->and bug)")
assertEq(smReasonT, "enemy_or_tower_nearby", "Exact refusal reason reported when enemy tower is nearby")

-- Move enemy tower out of 1200u -> 3 healthy grouped allies pop Smoke cleanly!
Mock.world.towers[TEAM_DIRE] = {}
local smSafe, smReasonS = FS.ShouldPopSmokeNow(smokeBot)
assertTrue(smSafe and smReasonS == "grouped_hunt_smoke", "ShouldPopSmokeNow pops Smoke when 0 enemies AND 0 towers nearby with >=3 grouped allies")

-- Restore mock globals
_G.GetItemComponents = origGetItemComp
_G.GetItemCost = origGetItemCost
_G.GetCourierState = origGetCourierState
RV.ResetCache()
end)()

--------------------------------------------------------------------------------
-- 36. v2.5 Clean Core Scaling, Full-Roster Draft Diversity & Spell-Cast Safety
--------------------------------------------------------------------------------
print("\n[36] Testing v2.5 Core Scaling, Draft Diversity & Spell-Cast Execution Fixes")
;(function()
local Version = require(GetScriptDirectory() .. "/FunLib/version")
local AI      = require(GetScriptDirectory() .. "/ImmortalAI/adaptive_items")
local DE      = require(GetScriptDirectory() .. "/ImmortalAI/draft_engine")
local CO      = require(GetScriptDirectory() .. "/ImmortalAI/combat_optimizer")
local CMM     = require(GetScriptDirectory() .. "/ImmortalAI/combat_modes")
local EI      = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
AI.ResetForTest()
EI.ResetForTest()
CMM.ResetForTest()

-- 1. Version bumped cleanly to v2.6 (7.42a)
assertEq(Version.number, "v2.6 (7.42a)", "Version.number is bumped to v2.6 (7.42a)")

-- 2. Zero small-item bloat: strict max-1 off-build lane item cap & 13:00/4200 NW core scaling protection
Mock.world.dotaTime = 240
Mock.world.gameTime = 330
local carryNoBloat = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 0, gold = 500, netWorth = 2100,
    hp = 480, maxHp = 700, mp = 200, maxMp = 300, loc = Vector(0, 0, 128),
})
carryNoBloat.purchaseListInReverseOrder = { "item_manta", "item_bfury", "item_power_treads" }
carryNoBloat._immortalOffBuildLaneBuys = 1 -- already bought 1 off-build lane item
carryNoBloat._immortalExtraConsumables = 2 -- already bought max 2 extra consumables
local physBully = Mock.NewUnit({
    name = "npc_dota_hero_viper", team = TEAM_DIRE, pid = 5, loc = Vector(500, 0, 128), canBeSeen = true,
})
Mock.world.heroes = { carryNoBloat, physBully }
Mock.world.currentBot = carryNoBloat
local noMoreSmall = AI.EvaluateProLaneSustain(carryNoBloat, 1, nil)
assertTrue(noMoreSmall == nil, "EvaluateProLaneSustain stops buying off-build small items/consumables once cap is hit")

-- Early AdaptPurchaseList (<13:00 / <4200 NW) does NOT delay Pos 1's 1st core Battle Fury!
Mock.world.dotaTime = 540 -- 9:00
local enemyPA = Mock.NewUnit({ name = "npc_dota_hero_phantom_assassin", team = TEAM_DIRE, pid = 5, canBeSeen = true })
Mock.world.heroes = { carryNoBloat, enemyPA }
EI.Update(TEAM_RADIANT, true)
local tooEarlyAdapt = AI.AdaptPurchaseList(carryNoBloat, 1, false)
assertTrue(tooEarlyAdapt == nil, "AdaptPurchaseList protects Pos 1 core scaling timings before 13:00 / 4200 NW")

-- 3. Full-roster hero variety: SelectBestWithFuzz rotates across top 8 close candidates,
--    while still deterministically locking dominant hard counters (#1 - #2 >= 4.5)!
local closeCandidates = {
    { name = "npc_dota_hero_phantom_assassin", score = 10.0 },
    { name = "npc_dota_hero_juggernaut",       score = 9.5 },
    { name = "npc_dota_hero_drow_ranger",      score = 9.0 },
    { name = "npc_dota_hero_slark",            score = 8.5 },
    { name = "npc_dota_hero_morphling",        score = 8.0 },
    { name = "npc_dota_hero_terrorblade",      score = 7.5 },
    { name = "npc_dota_hero_weaver",           score = 7.0 },
    { name = "npc_dota_hero_medusa",           score = 6.8 },
}
local picked6th = DE.SelectBestWithFuzz(closeCandidates, function(_, maxW) return maxW end)
assertEq(picked6th, "npc_dota_hero_medusa",
    "SelectBestWithFuzz can sample up to #8 close viable candidate for rich full-roster variety")
local hardCounterBoard = {
    { name = "npc_dota_hero_earthshaker", score = 16.0 },
    { name = "npc_dota_hero_lion",        score = 10.5 },
}
local lockedCounter = DE.SelectBestWithFuzz(hardCounterBoard, function(_, maxW) return maxW end)
assertEq(lockedCounter, "npc_dota_hero_earthshaker",
    "SelectBestWithFuzz still locks dominant hard counter (#1 leads by >=4.5)")

-- 4. Critical Valve Engine Fix: TryCancelWhiffOrPumpFake NEVER aborts a hero WALKING into cast range
--    (`IsUsingAbility() == true` while `IsCastingAbility() == false`)!
local walkingLina = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 900, maxHp = 1000,
    loc = Vector(0, 0, 128), isCasting = false,
    activeAbility = Mock.NewAbility({ name = "lina_light_strike_array", level = 4 }),
})
walkingLina.IsUsingAbility = function() return true end
Mock.world.heroes = { walkingLina } -- enemy is slightly further away while walking into cast range!
local abortedWalk = CO.TryCancelWhiffOrPumpFake(walkingLina)
assertTrue(not abortedWalk, "TryCancelWhiffOrPumpFake NEVER cancels a hero walking into cast range (IsUsingAbility ~= IsCastingAbility)")

-- 5. ExecuteAttackOrTeamfight NEVER interrupts an active spell cast!
local moveCalled = false
local castingHero = Mock.NewUnit({
    name = "npc_dota_hero_tidehunter", team = TEAM_RADIANT, pid = 2, hp = 1500, maxHp = 1800,
    loc = Vector(0, 0, 128),
})
castingHero._casting = true
castingHero.Action_MoveToLocation = function() moveCalled = true end
castingHero.Action_AttackUnit = function() moveCalled = true end
local enemyTarget = Mock.NewUnit({ name = "npc_dota_hero_lina", team = TEAM_DIRE, pid = 5, loc = Vector(300, 0, 128), canBeSeen = true })
CMM.ExecuteAttackOrTeamfight(castingHero, { mode = "teamfight", target = enemyTarget, moveLoc = enemyTarget:GetLocation() })
assertTrue(not moveCalled, "ExecuteAttackOrTeamfight never overrides an active spell cast with move/attack")
end)()

--------------------------------------------------------------------------------
-- 37. v2.6 Zero Mid-Cast Spell Cancels, Pro Lane Camp Pulling & Live Stacking
--------------------------------------------------------------------------------
print("\n[37] Testing v2.6 Zero Mid-Cast Cancels, Lane Camp Pulling & Live Stacking")
;(function()
local CO = require(GetScriptDirectory() .. "/ImmortalAI/combat_optimizer")
local TD = require(GetScriptDirectory() .. "/ImmortalAI/tower_defense")
local FO = require(GetScriptDirectory() .. "/ImmortalAI/farming_and_objectives")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")

-- 1. Normal ground/skillshot spells cast on creeps/neutrals/fog (0 enemy heroes!) are NEVER canceled!
local farmingLina = Mock.NewUnit({
    name = "npc_dota_hero_lina", team = TEAM_RADIANT, pid = 1, hp = 900, maxHp = 1000,
    loc = Vector(0, 0, 128), mode = BOT_MODE_FARM,
    activeAbility = Mock.NewAbility({ name = "lina_light_strike_array", level = 4 }),
})
farmingLina._casting = true
Mock.world.heroes = { farmingLina } -- 0 enemy heroes!
assertTrue(not CO.TryCancelWhiffOrPumpFake(farmingLina),
    "TryCancelWhiffOrPumpFake NEVER cancels Lina LSA cast on creeps/neutrals/fog")

local fissureES = Mock.NewUnit({
    name = "npc_dota_hero_earthshaker", team = TEAM_RADIANT, pid = 3, hp = 1200, maxHp = 1400,
    loc = Vector(0, 0, 128), mode = BOT_MODE_ATTACK,
    activeAbility = Mock.NewAbility({ name = "earthshaker_fissure", level = 4 }),
})
fissureES._casting = true
assertTrue(not CO.TryCancelWhiffOrPumpFake(fissureES),
    "TryCancelWhiffOrPumpFake NEVER cancels Earthshaker Fissure cast into fog or at max range")

-- 2. TD.ExecuteDefense NEVER cancels an active spell cast while defending a tower!
local defMoved = false
local defCaster = Mock.NewUnit({
    name = "npc_dota_hero_warlock", team = TEAM_RADIANT, pid = 4, hp = 1000, maxHp = 1100,
    loc = Vector(-4000, -4000, 128),
})
defCaster._casting = true
defCaster.Action_MoveToLocation = function() defMoved = true end
defCaster.Action_AttackUnit = function() defMoved = true end
local defTower = Mock.NewUnit({ name = "dota_goodguys_tower1_bot", team = TEAM_RADIANT, isHero = false, loc = Vector(-4200, -4200, 128) })
TD.ExecuteDefense(defCaster, LANE_BOT, { kind = "walk_defend", struct = defTower, loc = defTower:GetLocation() })
assertTrue(not defMoved, "TD.ExecuteDefense never overrides an active spell cast with move/attack")

-- 3. Pro Laning Camp Pulling: Pos 5 pulls Safe-Lane Small Camp at :15/:45 when wave is pushed!
local origSpawners = _G.GetNeutralSpawners
local origLaneAmt  = _G.GetLaneFrontAmount
local origLaneLoc  = _G.GetLaneFrontLocation
local smallCampLoc = Vector(3000, -4500, 128)
local triAncLoc    = Vector(-3100, -250, 256)
_G.GetNeutralSpawners = function()
    return {
        { location = smallCampLoc, type = "small",   team = TEAM_RADIANT },
        { location = triAncLoc,    type = "ancient", team = TEAM_RADIANT },
    }
end
_G.GetLaneFrontAmount = function() return 0.48 end -- pushed past 0.32 threshold!
_G.GetLaneFrontLocation = function() return Vector(3800, -5200, 128) end

Mock.world.dotaTime = 255 -- 4:15 (:15 exact aggro second for Small Camp!)
local pos5Puller = Mock.NewUnit({
    name = "npc_dota_hero_crystal_maiden", team = TEAM_RADIANT, pid = 4,
    hp = 680, maxHp = 700, loc = Vector(3150, -4550, 128),
})
local smallNeutral = Mock.NewUnit({
    name = "npc_dota_neutral_kobold", team = TEAM_NEUTRAL, isHero = false,
    hp = 240, maxHp = 240, loc = smallCampLoc, canBeSeen = true,
})
Mock.world.heroes = { pos5Puller }
Mock.world.neutrals = { smallNeutral }
Mock.world.currentBot = pos5Puller
local pullAggro = FO.EvaluateLanePull(pos5Puller, 5, nil)
assertTrue(pullAggro.active and pullAggro.phase == "aggro" and pullAggro.desire >= 0.83,
    "Pos 5 aggros Safe-Lane Small Camp at :15 via live GetNeutralSpawners when wave is pushed")

Mock.world.dotaTime = 258 -- 4:18 (pull into lane wave!)
local pullRun = FO.EvaluateLanePull(pos5Puller, 5, nil)
assertTrue(pullRun.active and pullRun.phase == "pull" and pullRun.desire >= 0.83,
    "Pos 5 drags aggroed Small Camp directly into Safe-Lane creep wave at :18")

-- When Safe Lane wave is already safely near own tower (0.20 < 0.32), do NOT pull!
_G.GetLaneFrontAmount = function() return 0.20 end
local pullSkip = FO.EvaluateLanePull(pos5Puller, 5, nil)
assertTrue(not pullSkip.active, "Pos 5 does NOT pull when Safe-Lane wave equilibrium is already near own tower")

-- 4. Support Stacking works from minute 2:00 via live GetNeutralSpawners even when availableCampTable == nil!
Mock.world.dotaTime = 173 -- 2:53 (:53 stack aggro second!)
MS.GetState(TEAM_RADIANT).posture = "EVEN"
MS.GetState(TEAM_RADIANT).enemiesAtBase = 0
local pos4Stacker = Mock.NewUnit({
    name = "npc_dota_hero_rubick", team = TEAM_RADIANT, pid = 3,
    hp = 720, maxHp = 750, loc = Vector(-3000, -200, 256),
})
local ancNeutral = Mock.NewUnit({
    name = "npc_dota_neutral_black_dragon", team = TEAM_NEUTRAL, isHero = false,
    hp = 1500, maxHp = 1500, loc = triAncLoc, canBeSeen = true,
})
Mock.world.heroes = { pos4Stacker }
Mock.world.neutrals = { ancNeutral }
Mock.world.currentBot = pos4Stacker
local stackDir = FO.EvaluateSupportStack(pos4Stacker, 4, nil) -- nil availableCampTable!
assertTrue(stackDir.active and stackDir.phase == "aggro" and stackDir.desire >= 0.83,
    "Support stacking discovers live camps via GetNeutralSpawners from 1:45+ with 0.84 desire")

-- 5. Core Farm Efficiency Floor keeps Pos 1 carry actively farming (>= 0.77) in mid-game
Mock.world.dotaTime = 900
MS.GetState(TEAM_RADIANT).aliveAllies = 5
MS.GetState(TEAM_RADIANT).aliveEnemies = 5
local pos1Carry = Mock.NewUnit({
    name = "npc_dota_hero_antimage", team = TEAM_RADIANT, pid = 0,
    hp = 1300, maxHp = 1400, netWorth = 7500, loc = Vector(-2000, -2000, 128),
})
Mock.world.heroes = { pos1Carry }
Mock.world.currentBot = pos1Carry
local farmD = FO.AdjustFarmDesire(pos1Carry, 0.62, 1)
assertTrue(farmD >= 0.77, "AdjustFarmDesire keeps Pos 1 carry at >= 0.77 farm efficiency floor when safe")

_G.GetNeutralSpawners   = origSpawners
_G.GetLaneFrontAmount   = origLaneAmt
_G.GetLaneFrontLocation = origLaneLoc
end)()

print(string.format("\n========================================"))
print(string.format("RESULTS: %d passed, %d failed", passed, failed))
print(string.format("========================================"))
if failed > 0 then os.exit(1) end
