--------------------------------------------------------------------------------
-- Standalone Verification Suite for OpenSF 1v1 Shadow Fiend Bot
-- Run with: luajit sf_1v1_bot/tests/run_sf1v1_tests.lua
--------------------------------------------------------------------------------

-- Minimal Valve Dota 2 Bot API Mock for Standalone 1v1 SF Simulation
TEAM_RADIANT = 2
TEAM_DIRE    = 3
LANE_MID     = 2
TOWER_MID_1  = 4
BOT_MODE_NONE = 0
UNIT_LIST_ENEMY_HEROES = 2
COURIER_STATE_IDLE = 0
COURIER_STATE_AT_BASE = 1
COURIER_STATE_MOVING = 2
COURIER_STATE_RETURNING_TO_BASE = 4
COURIER_ACTION_RETURN = 0
COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS = 6
COURIER_ACTION_TRANSFER_ITEMS = 5
COURIER_ACTION_BURST = 7

function Vector(x, y, z) return { x = x or 0, y = y or 0, z = z or 128 } end
function GetScriptDirectory() return "sf_1v1_bot/bots" end

local world = {
    time = 0,
    team = TEAM_RADIANT,
    bot = nil,
    enemies = {},
    allyCreeps = {},
    enemyCreeps = {},
    towers = {},
    courier = nil,
    selectedHeroes = {},
}

function DotaTime() return world.time end
function GameTime() return world.time end
function GetTeam() return world.team end
function GetBot() return world.bot end
function GetTeamPlayers(t) return { 0, 1 } end
function IsPlayerBot(id) return id == 0 end
function SelectHero(id, name) world.selectedHeroes[id] = name end
function GetTower(team, id) return world.towers[team] and world.towers[team][id] or nil end
function GetUnitList(kind)
    if kind == UNIT_LIST_ENEMY_HEROES then return world.enemies end
    return {}
end
function GetItemCost(name)
    local costs = {
        item_faerie_fire = 65, item_branches = 50, item_slippers = 140, item_tango = 90,
        item_magic_stick = 200, item_circlet = 155, item_recipe_wraith_band = 210,
        item_boots = 500, item_flask = 110, item_enchanted_mango = 65,
    }
    return costs[name] or 200
end
function GetCourier(i) return world.courier end
function GetCourierState(c) return c._cState or COURIER_STATE_AT_BASE end
function GetHeightLevel(loc) return (loc and loc.z or 128) >= 128 and 2 or 1 end
function GetTreeLocation(id) return Vector(-1300, -1100, 128) end

local function newAbility(opts)
    return {
        _name = opts.name, _lvl = opts.level or 1, _ready = (opts.ready ~= false),
        _charges = opts.charges or 0, _ptStat = opts.ptStat or 2,
        GetName = function(s) return s._name end,
        GetLevel = function(s) return s._lvl end,
        IsFullyCastable = function(s) return s._ready and s._lvl > 0 end,
        CanAbilityBeUpgraded = function(s) return s._lvl < 4 end,
        GetCurrentCharges = function(s) return s._charges end,
        GetPowerTreadsStat = function(s) return s._ptStat end,
    }
end

local function newUnit(opts)
    local u = {
        _name = opts.name or "npc_dota_hero_nevermore",
        _team = opts.team or TEAM_RADIANT,
        _loc  = opts.loc or Vector(-980, -860, 128),
        _hp   = opts.hp or 620, _maxHp = opts.maxHp or 620,
        _mp   = opts.mp or 350, _maxMp = opts.maxMp or 350,
        _dmg  = opts.dmg or 56, _armor = opts.armor or 2,
        _mres = opts.mres or (opts.isHero == false and 0.0 or 0.25),
        _facing = opts.facing or 45,
        _lvl  = opts.level or 5, _gold = opts.gold or 600,
        _abPts = opts.abPts or 0, _stashVal = opts.stashVal or 0,
        _isHero = (opts.isHero ~= false), _alive = true,
        _abilities = opts.abilities or {}, _items = opts.items or {},
        _mods = opts.mods or {}, _curAb = opts.curAb,
        _atkTarget = opts.atkTarget, _projs = opts.projs or {},
        _actions = {}, _purchases = {}, _courierCmds = {}, _leveled = {},
        _lastAtkTime = opts.lastAtkTime or 0, _vel = opts.vel or Vector(0, 0, 0),
        _cState = opts.cState or COURIER_STATE_AT_BASE,
    }
    function u:GetUnitName() return self._name end
    function u:GetTeam() return self._team end
    function u:GetLocation() return self._loc end
    function u:GetHealth() return self._hp end
    function u:GetMaxHealth() return self._maxHp end
    function u:GetMana() return self._mp end
    function u:GetMaxMana() return self._maxMp end
    function u:GetAttackDamage() return self._dmg end
    function u:GetArmor() return self._armor end
    function u:GetMagicResist() return self._mres end
    function u:GetFacing() return self._facing end
    function u:GetLevel() return self._lvl end
    function u:GetGold() return self._gold end
    function u:GetAbilityPoints() return self._abPts end
    function u:GetStashValue() return self._stashVal end
    function u:GetCourierValue() return 0 end
    function u:GetAttackRange() return 500 end
    function u:GetAttackPoint() return 0.50 end
    function u:GetSecondsPerAttack() return 0.95 end
    function u:GetAttacksPerSecond() return 1.05 end
    function u:GetLastAttackTime() return self._lastAtkTime end
    function u:GetVelocity() return self._vel end
    function u:GetPlayerID() return self._team == TEAM_RADIANT and 0 or 1 end
    function u:IsHero() return self._isHero end
    function u:IsTower() return string.find(self._name, "tower") ~= nil end
    function u:IsAlive() return self._alive end
    function u:IsNull() return false end
    function u:CanBeSeen() return true end
    function u:IsIllusion() return false end
    function u:IsStunned() return false end
    function u:IsHexed() return false end
    function u:IsInvulnerable() return false end
    function u:IsMagicImmune() return false end
    function u:IsChanneling() return false end
    function u:GetAttackTarget() return self._atkTarget end
    function u:GetCurrentActiveAbility() return self._curAb end
    function u:GetIncomingTrackingProjectiles() return self._projs end
    function u:GetAbilityByName(n)
        for i = 1, #self._abilities do
            if self._abilities[i]._name == n then return self._abilities[i] end
        end
        return nil
    end
    function u:FindItemSlot(n)
        for sl, it in pairs(self._items) do
            if it and it._name == n then return sl end
        end
        return -1
    end
    function u:GetItemInSlot(sl) return self._items[sl] end
    function u:HasModifier(n) return self._mods[n] ~= nil end
    function u:GetModifierByName(n)
        if not self._mods[n] then return -1 end
        self._modIdxMap = self._modIdxMap or {}
        if not self._modIdxMap[n] then
            self._modIdxList = self._modIdxList or {}
            table.insert(self._modIdxList, n)
            self._modIdxMap[n] = #self._modIdxList
        end
        return self._modIdxMap[n]
    end
    function u:GetModifierStackCount(idx)
        local n = self._modIdxList and self._modIdxList[idx]
        return (n and self._mods[n] and self._mods[n].stacks) or 0
    end
    function u:GetModifierRemainingDuration(idx)
        local n = self._modIdxList and self._modIdxList[idx]
        return (n and self._mods[n] and self._mods[n].rem) or 0
    end
    function u:GetNearbyHeroes(r, isEnemy) return isEnemy and world.enemies or { self } end
    function u:GetNearbyLaneCreeps(r, isEnemy) return isEnemy and world.enemyCreeps or world.allyCreeps end
    function u:GetNearbyTrees(r) return { 1 } end
    function u:Action_MoveToLocation(loc) table.insert(self._actions, { kind = "move", loc = loc }) end
    function u:Action_AttackUnit(tgt) table.insert(self._actions, { kind = "attack", tgt = tgt }) end
    function u:Action_UseAbility(ab) table.insert(self._actions, { kind = "cast", ab = ab._name }) end
    function u:Action_UseAbilityOnEntity(ab, t) table.insert(self._actions, { kind = "cast_entity", ab = ab._name, tgt = t }) end
    function u:Action_UseAbilityOnLocation(ab, l) table.insert(self._actions, { kind = "cast_loc", ab = ab._name, loc = l }) end
    function u:Action_UseAbilityOnTree(ab, t) table.insert(self._actions, { kind = "cast_tree", ab = ab._name }) end
    function u:Action_ClearActions() table.insert(self._actions, { kind = "clear" }) end
    function u:ActionImmediate_PurchaseItem(n) table.insert(self._purchases, n); self._gold = self._gold - GetItemCost(n) end
    function u:ActionImmediate_LevelAbility(n) table.insert(self._leveled, n); self._abPts = self._abPts - 1 end
    function u:ActionImmediate_Courier(c, cmd) table.insert(self._courierCmds, cmd) end
    return u
end

local passed, failed = 0, 0
local function assertTrue(cond, msg)
    if cond then passed = passed + 1
    else failed = failed + 1; print("  [FAIL] " .. msg) end
end

local C     = require("sf_1v1_bot/bots/sf1v1/config")
local M     = require("sf_1v1_bot/bots/sf1v1/math_utils")
local CB    = require("sf_1v1_bot/bots/sf1v1/creep_block")
local LM    = require("sf_1v1_bot/bots/sf1v1/laning_micro")
local RC    = require("sf_1v1_bot/bots/sf1v1/raze_and_combat")
local EC    = require("sf_1v1_bot/bots/sf1v1/economy")
local Brain = require("sf_1v1_bot/bots/sf1v1/brain")

print("=== OpenSF 1v1 Standalone Bot Verification Suite ===")

-- 1. Standard 1v1 Rules & Hero Selection
assertTrue(C.STRICT_1V1_RULES and (not C.ALLOW_JUNGLING) and (not C.ALLOW_RUNES)
    and (not C.ALLOW_BOTTLE) and (not C.ALLOW_RAINDROPS) and (not C.ALLOW_SOUL_RING),
    "Strict standard 1v1 SF rules enforced (NO jungling, runes, Bottle, Raindrops, Soul Ring)")

dofile("sf_1v1_bot/bots/hero_selection.lua")
Think()
local lanes = UpdateLaneAssignments()
assertTrue(world.selectedHeroes[0] == "npc_dota_hero_nevermore" and lanes[0] == LANE_MID,
    "hero_selection.lua picks Shadow Fiend and assigns LANE_MID")

-- 2. Level-1 Mid Creep Block
Brain.ResetForTest()
world.time = -5.0
local sf = newUnit({ loc = Vector(-6800, -6300, 384), level = 1, gold = 600, abPts = 1,
    abilities = {
        newAbility({ name = "nevermore_shadowraze1", level = 0 }),
        newAbility({ name = "nevermore_shadowraze2", level = 0 }),
        newAbility({ name = "nevermore_shadowraze3", level = 0 }),
        newAbility({ name = "nevermore_necromastery", level = 0 }),
        newAbility({ name = "nevermore_requiem", level = 0 }),
    }
})
world.bot = sf; world.enemies = {}; world.allyCreeps = {}; world.enemyCreeps = {}
local okB1, tagB1 = Brain.Think(sf)
assertTrue(okB1 and tagB1 == "creep_block_stage", "Pre-0:00 stages SF at mid T3/T2 ramp for Level-1 creep block")
assertTrue(#sf._leveled == 1 and sf._leveled[1] == "nevermore_necromastery", "Levels Necromastery at Level 1")
assertTrue(#sf._purchases >= 1 and sf._purchases[1] == "item_faerie_fire", "Buys starting 1v1 SF Faerie Fire build")

world.time = 8.0
sf._loc = Vector(-3400, -2900, 128)
local leadCreep = newUnit({ name = "npc_dota_creep_goodguys_melee", team = TEAM_RADIANT, isHero = false, loc = Vector(-3500, -3000, 128) })
world.allyCreeps = { leadCreep }
local okB2, tagB2 = CB.Execute(sf)
assertTrue(okB2 and (tagB2 == "creep_block_intercept" or tagB2 == "creep_block_body_stop"),
    "Actively body-blocks leading mid melee creep along mid axis")

-- 3. Frame-Exact CS/Deny, S-Key Attack Cancel & Tower Aggro Shedding
Brain.ResetForTest()
world.time = 120.0
sf._loc = Vector(-950, -850, 128); sf._dmg = 64; sf._hp = 620
local rCreep = newUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, hp = 50, maxHp = 300, loc = Vector(-600, -520, 128) })
local mCreep = newUnit({ name = "npc_dota_creep_badguys_melee",  team = TEAM_DIRE, isHero = false, hp = 55, maxHp = 550, loc = Vector(-650, -580, 128) })
world.enemyCreeps = { mCreep, rCreep }; world.allyCreeps = {}
local okCS, tagCS = LM.Execute(sf, nil)
assertTrue(okCS and tagCS == "lasthit" and sf._actions[#sf._actions].tgt == rCreep,
    "Prioritizes Ranged Creep last-hit over melee creep")

-- S-Key Attack-Animation Cancel when creep won't die yet!
world.time = 122.0
mCreep._hp = 92 -- ~1.48x SF dmg (triggers S-key prep swing!)
local hittingAlly = newUnit({ name = "npc_dota_creep_goodguys_melee", team = TEAM_RADIANT, isHero = false, hp = 500, maxHp = 550, dmg = 21, loc = Vector(-670, -600, 128), atkTarget = mCreep })
world.enemyCreeps = { mCreep }; world.allyCreeps = { hittingAlly }
local okPrep, tagPrep = LM.Execute(sf, nil)
assertTrue(okPrep and tagPrep == "lasthit_prep", "Starts S-key pre-swing windup right as creep enters kill window")
world.time = 122.22 -- ~79% of scaled 0.279s attack point; mCreep still has ~84 HP (> 1.25x dmg) -> cancel prep swing!
local okCan, tagCan = LM.Execute(sf, nil)
assertTrue(okCan and tagCan == "s_key_attack_cancel_hold",
    "Executes OpenAI S-key Action_ClearActions attack cancel when prep swing would land too early")

-- Committed real lasthit swing is NEVER S-key canceled mid-windup!
world.time = 123.0
mCreep._hp = 56
local okRealLH, tagRealLH = LM.Execute(sf, nil)
world.time = 123.22
mCreep._hp = 88 -- even if HP fluctuates slightly, a real lasthit swing finishes cleanly
local _, tagNoCancel = LM.Execute(sf, nil)
assertTrue(okRealLH and tagRealLH == "lasthit" and tagNoCancel ~= "s_key_attack_cancel_hold",
    "Never S-key cancels a committed real lasthit swing mid-windup")

-- Tower Aggro Shedding!
local eT1 = newUnit({ name = "npc_dota_badguys_tower1_mid", team = TEAM_DIRE, isHero = false, hp = 1800, maxHp = 1800, loc = C.MID_T1[TEAM_DIRE], atkTarget = sf })
world.towers[TEAM_DIRE] = { [TOWER_MID_1] = eT1 }
sf._loc = Vector(200, 350, 128)
hittingAlly._loc = Vector(280, 420, 128)
local okShed, tagShed = LM.Execute(sf, nil)
assertTrue(okShed and tagShed == "shed_tower_aggro", "Immediately A-clicks allied creep to shed enemy T1 tower aggro")
eT1._atkTarget = nil

-- 4. Anti-Raze Animation & Facing Sidestep Dodge!
Brain.ResetForTest()
world.time = 180.0
sf._loc = Vector(-420, -340, 128); sf._hp = 620
local enemyRazeX = newAbility({ name = "nevermore_shadowraze2", level = 3 })
-- Enemy SF 450u away facing 225 deg (directly at our SF!) winding up Medium Raze!
local eSF = newUnit({
    name = "npc_dota_hero_nevermore", team = TEAM_DIRE, level = 5, hp = 550, maxHp = 620,
    loc = Vector(-102, -22, 128), facing = 225, curAb = enemyRazeX,
    abilities = { newAbility({ name = "nevermore_shadowraze1", level = 3 }), enemyRazeX },
})
world.enemies = { eSF }; world.enemyCreeps = {}; world.allyCreeps = {}
local okDg, tagDg = Brain.Think(sf)
assertTrue(okDg and tagDg == "sidestep_enemy_raze_2",
    "Detects enemy SF Medium Raze windup + facing ray and immediately sidesteps outside 250u circle")

-- 5. Facing-First Shadowraze Turn-Before-Cast + Lethal Raze + Anti-Whiff Cancel!
eSF._curAb = nil; eSF._hp = 140 -- lethal to Level-3 Raze!
sf._abilities = {
    newAbility({ name = "nevermore_shadowraze1", level = 3, ready = true }),
    newAbility({ name = "nevermore_shadowraze2", level = 3, ready = true }),
    newAbility({ name = "nevermore_shadowraze3", level = 3, ready = true }),
    newAbility({ name = "nevermore_necromastery", level = 2, ready = true }),
    newAbility({ name = "nevermore_requiem", level = 1, ready = true }),
}
sf._facing = 180 -- facing AWAY from enemy SF (who is at 45 deg!)
local okTurn, tagTurn = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads)
assertTrue(okTurn and tagTurn == "raze_turn_to_face_2", "Turns directly toward target BEFORE casting Raze (never whiffs sideways!)")

sf._facing = 45 -- now aligned within 14 deg!
local okLeth, tagLeth = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads)
assertTrue(okLeth and tagLeth == "raze_lethal_kill", "Fires Medium Raze immediately once facing aligns for lethal kill")

-- Anti-Whiff Cancel when enemy walks out of 250u circle during our 0.55s castpoint!
world.time = 180.25
sf._curAb = sf._abilities[2]
eSF._loc = Vector(500, 500, 128) -- enemy stepped way outside our 450u Raze circle!
local okAw, tagAw = RC.TryAntiWhiffOrPumpFakeCancel(sf, eSF, {})
assertTrue(okAw and tagAw == "raze_anti_whiff_cancel", "Cancels whiffed Raze mid-castpoint via Action_ClearActions (0% wasted mana!)")
sf._curAb = nil

-- 6. Frame-Perfect Eul's -> Requiem One-Shot Combo!
Brain.ResetForTest()
world.time = 400.0
local eulsIt = newAbility({ name = "item_cyclone", level = 1, ready = true })
sf._items = { [0] = eulsIt }
sf._mods = { modifier_nevermore_necromastery = { stacks = 18 } }
sf._loc = Vector(-420, -340, 128); sf._mp = 450
eSF._loc = Vector(-120, -140, 128); eSF._hp = 750; eSF._mods = {}
local okE1, tagE1 = RC.TryEulsRequiemCombo(sf, eSF, EC.SwitchTreads)
assertTrue(okE1 and tagE1 == "euls_requiem_initiate", "Initiates Eul's -> Requiem one-shot with >=12 souls")
eulsIt._ready = false
sf._loc = eSF._loc -- walked right underneath cycloned enemy SF!
eSF._mods = { modifier_eul_cyclone = { stacks = 1, rem = 1.70 } }
local okE2, tagE2 = RC.TryEulsRequiemCombo(sf, eSF, EC.SwitchTreads)
assertTrue(okE2 and tagE2 == "euls_requiem_frame_perfect_cast",
    "Fires 1.67s Requiem at 1.70s remaining on Eul's cyclone for frame-perfect one-shot")

-- 7. Clutch Faerie Fire, Personal Courier & 15% HP Emergency Survival
Brain.ResetForTest()
world.time = 250.0
local ff = newAbility({ name = "item_faerie_fire", level = 1, ready = true })
local salve = newAbility({ name = "item_flask", level = 1, ready = true })
sf._items = { [0] = ff }; sf._hp = 55; sf._maxHp = 620
sf._projs = { { location = sf._loc, caster = eSF } } -- lethal auto projectile inbound!
local okFF, tagFF = EC.UseClutchItems(sf, eSF)
assertTrue(okFF and tagFF == "clutch_faerie_fire_bait", "Pops Clutch Faerie Fire (+85 HP) on exact incoming lethal projectile")

-- Personal Courier Ferrying + Enemy Retreat Protection!
local cour = newUnit({ name = "npc_dota_courier", team = TEAM_RADIANT, isHero = false, loc = Vector(-6500, -6200, 384), cState = COURIER_STATE_AT_BASE })
world.courier = cour; sf._stashVal = 110; sf._hp = 350
local okC1, tagC1 = EC.ManageCourier(sf, eSF)
assertTrue(okC1 and tagC1 == "courier_deliver_items", "Dispatches personal courier immediately to ferry Salve/items")
world.time = 252.0
cour._loc = eSF._loc; cour._cState = COURIER_STATE_MOVING
local okC2, tagC2 = EC.ManageCourier(sf, eSF)
assertTrue(okC2 and tagC2 == "courier_retreat_from_enemy", "Retreats courier safely if enemy SF approaches within 720u")

-- Critical <15% HP Survive Retreat (2 kills = instant 1v1 loss!)
sf._items = { [0] = salve }; sf._projs = {}; sf._hp = 80; sf._maxHp = 620 -- 12.9% HP!
eSF._loc = Vector(-150, -150, 128); eSF._hp = 500; eSF._mods = {}
sf._loc = Vector(-420, -340, 128)
world.enemies = { eSF }
local okRet, tagRet = Brain.Think(sf)
assertTrue(okRet and (tagRet == "step_back_for_safe_salve" or tagRet == "critical_15pct_survive_retreat"),
    "Disengages safely below 15% HP / steps outside 1020u Far Raze range to Salve instead of feeding")

-- 8. UPGRADED BUILD, ADAPTIVE PUMP-FAKE -> REAL PUNISH, MULTI-RAZE CHASE & LANE PRESSURE
Brain.ResetForTest()
world.time = 260.0
sf._hp = 620; sf._maxHp = 620; sf._mp = 150; sf._maxMp = 400 -- 37.5% MP (triggers CS-denial pump-fake!)
sf._loc = Vector(-420, -340, 128); sf._facing = 45; sf._curAb = nil
eSF._loc = Vector(-100, -20, 128); eSF._hp = 580; eSF._maxHp = 620; eSF._mods = {} -- 452u away!
local lowAllyRanged = newUnit({ name = "npc_dota_creep_goodguys_ranged", team = TEAM_RADIANT, isHero = false, hp = 110, maxHp = 300, loc = Vector(-200, -120, 128) })
sf._abilities = {
    newAbility({ name = "nevermore_shadowraze1", level = 3, ready = true }),
    newAbility({ name = "nevermore_shadowraze2", level = 3, ready = true }),
    newAbility({ name = "nevermore_shadowraze3", level = 3, ready = true }),
    newAbility({ name = "nevermore_necromastery", level = 2, ready = true }),
    newAbility({ name = "nevermore_requiem", level = 1, ready = true }),
}
sf._items = {}
local okPF1, tagPF1 = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads, { lowAllyRanged })
assertTrue(okPF1 and tagPF1 == "raze_cs_denial_pump_fake",
    "Fires CS-denial pump-fake Raze when enemy SF steps up to last-hit our low-HP ranged creep")

-- Advance 0.36s while enemy stands still (disrespects fake!) -> cancels fake and learns disrespect!
world.time = 260.38
local okPFc, tagPFc = RC.TryAntiWhiffOrPumpFakeCancel(sf, eSF, {})
assertTrue(okPFc and tagPFc == "raze_pump_fake_cancel",
    "Cancels CS-denial pump-fake cleanly inside 0.25-0.34s window")

-- Next tick: because enemy disrespected the fake, SF punishes with a REAL Raze!
world.time = 260.50
local okPun, tagPun = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads, { lowAllyRanged })
assertTrue(okPun and tagPun == "raze_punish_disrespect_on_cs",
    "Adapts mix-up: punishes enemy who disrespected pump-fake with a REAL Raze")

-- Multi-Raze Chase Combo + Mid-Combo Mango!
Brain.ResetForTest()
world.time = 300.0
sf._loc = Vector(-420, -340, 128); sf._hp = 620; sf._mp = 45 -- low mana!
local mangoIt = newAbility({ name = "item_enchanted_mango", level = 1, ready = true })
sf._items = { [0] = mangoIt }
eSF._loc = Vector(-100, -20, 128); eSF._hp = 420; eSF._mods = { modifier_nevermore_shadowraze_debuff = { stacks = 1 } }
local okMg, tagMg = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads, {})
assertTrue(okMg and tagMg == "raze_combo_mango_mana",
    "Auto-pops Enchanted Mango mid-combo when short on mana with enemy Raze-stacked")

sf._mp = 300; sf._items = {}
sf._loc = Vector(-920, -840, 128)
eSF._loc = Vector(-230, -150, 128) -- ~975u away in open river (just outside Far Raze reach!) with 1 Raze stack!
local okCh, tagCh = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads, {})
assertTrue(okCh and tagCh == "raze_combo_step_in",
    "Actively chases / steps into next Raze distance to chain Multi-Raze combo on stacked enemy")

-- Relentless Lane Pressuring: Free CS-window punish + Forward Zoning Step!
Brain.ResetForTest()
world.time = 320.0
sf._loc = Vector(-420, -340, 128); sf._hp = 620; sf._mods = { modifier_nevermore_necromastery = { stacks = 14 } }
eSF._loc = Vector(-120, -40, 128); eSF._hp = 500; eSF._mods = {}; eSF._atkTarget = lowAllyRanged
world.enemyCreeps = {}; world.allyCreeps = {}; world.towers = {}
local okLP1, tagLP1 = LM.Execute(sf, eSF)
assertTrue(okLP1 and tagLP1 == "harass_punish_enemy_cs",
    "Immediately punishes enemy SF with free harass while they swing at a creep")

eSF._atkTarget = nil; eSF._loc = Vector(40, 120, 128) -- ~650u away while SF has +14 soul lead!
local okLP2, tagLP2 = LM.Execute(sf, eSF)
assertTrue(okLP2 and tagLP2 == "zone_pressure_step_forward",
    "Proactively steps forward to zone & pressure enemy SF off wave when ahead on souls/HP")

-- 9. REGRESSION TESTS: Zero Random-Direction Razes + Contested CS/Deny & Fast Close-Range Step!
Brain.ResetForTest()
world.time = 350.0
sf._loc = Vector(-420, -340, 128); sf._hp = 620; sf._mp = 300; sf._dmg = 64
sf._facing = 58 -- 13 deg off 45 deg (within old sloppy 13-deg window, outside strict 7.5-deg!)
local usedDirectMove = false
sf.Action_MoveDirectly = function(s, loc) usedDirectMove = true; table.insert(s._actions, { kind = "move_direct", loc = loc }) end
eSF._loc = Vector(-100, -20, 128); eSF._hp = 140; eSF._mods = {}
local okTight, tagTight = RC.TryShadowrazeAndFrenzy(sf, eSF, {}, EC.SwitchTreads, {}, false)
assertTrue(okTight and tagTight == "raze_turn_to_face_2" and usedDirectMove,
    "Refuses 13-deg off-angle Raze and turns cleanly via Action_MoveDirectly (zero creep-pathing detours!)")

-- Real committed lasthit NEVER gets canceled by S-key; close-range step activates on <230 HP creep!
Brain.ResetForTest()
world.time = 360.0
sf._loc = Vector(-950, -850, 128); sf._hp = 620; sf._dmg = 64
local contestedCreep = newUnit({ name = "npc_dota_creep_badguys_ranged", team = TEAM_DIRE, isHero = false, hp = 180, maxHp = 300, loc = Vector(-500, -420, 128) }) -- ~620u away
world.enemyCreeps = { contestedCreep }; world.allyCreeps = {}; world.enemies = {}; world.towers = {}
local okStepClose, tagStepClose = LM.ExecuteUrgentCSAndDeny(sf, nil)
assertTrue(okStepClose and tagStepClose == "step_close_for_fast_cs_projectile",
    "Steps closer (~275u) to contested <230 HP creep for faster projectile arrival")

-- Immediate Deny beats non-lethal Pump-Fake in Brain.Think!
Brain.ResetForTest()
world.time = 370.0
sf._loc = Vector(-420, -340, 128); sf._hp = 620; sf._mp = 150; sf._facing = 45; sf._dmg = 64
eSF._loc = Vector(-100, -20, 128); eSF._hp = 580; eSF._mods = {}; eSF._curAb = nil
local denyTarget = newUnit({ name = "npc_dota_creep_goodguys_ranged", team = TEAM_RADIANT, isHero = false, hp = 55, maxHp = 300, loc = Vector(-260, -180, 128) })
world.enemies = { eSF }; world.enemyCreeps = {}; world.allyCreeps = { denyTarget }
local okDenyFirst, tagDenyFirst = Brain.Think(sf)
assertTrue(okDenyFirst and tagDenyFirst == "deny",
    "Brain.Think secures immediate Ranged Creep Deny BEFORE doing non-lethal pump-fakes or harass")

print(string.format("\n========================================"))
print(string.format("OPENSF 1V1 RESULTS: %d passed, %d failed", passed, failed))
print(string.format("========================================"))
if failed > 0 then os.exit(1) end
