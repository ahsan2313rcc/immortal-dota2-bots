--------------------------------------------------------------------------------
-- ImmortalAI Test Harness: Realistic Dota 2 Lua Bot Scripting API Mock Engine
-- Simulates Valve's global bot functions, enums, units, abilities, items,
-- couriers, runes, projectiles, and structures under LuaJIT 2.1.
--------------------------------------------------------------------------------

local Mock = {}

-- Script root directory for require(GetScriptDirectory() .. "/...")
Mock.SCRIPT_DIR = "bots"

function Mock.InstallGlobals()
    -- Core Enums
    TEAM_RADIANT = 2
    TEAM_DIRE    = 3
    TEAM_NEUTRAL = 4

    LANE_NONE = 0
    LANE_TOP  = 1
    LANE_MID  = 2
    LANE_BOT  = 3

    GAMEMODE_AP     = 1
    GAMEMODE_CM     = 2
    GAMEMODE_1V1MID = 21

    HEROPICK_STATE_AP_SELECT       = 1
    HEROPICK_STATE_CM_CAPTAINPICK  = 6
    HEROPICK_STATE_CM_PICK         = 29

    BOT_MODE_NONE              = 0
    BOT_MODE_LANING            = 1
    BOT_MODE_ATTACK            = 2
    BOT_MODE_ROAM              = 3
    BOT_MODE_RETREAT           = 4
    BOT_MODE_SECRET_SHOP       = 5
    BOT_MODE_SIDE_SHOP         = 6
    BOT_MODE_RUNE              = 7
    BOT_MODE_PUSH_TOWER_TOP    = 8
    BOT_MODE_PUSH_TOWER_MID    = 9
    BOT_MODE_PUSH_TOWER_BOT    = 10
    BOT_MODE_DEFEND_TOWER_TOP  = 11
    BOT_MODE_DEFEND_TOWER_MID  = 12
    BOT_MODE_DEFEND_TOWER_BOT  = 13
    BOT_MODE_ASSEMBLE          = 14
    BOT_MODE_TEAM_ROAM         = 15
    BOT_MODE_FARM              = 16
    BOT_MODE_DEFEND_ALLY       = 17
    BOT_MODE_EVASIVE_MANEUVERS = 18
    BOT_MODE_ROSHAN            = 19
    BOT_MODE_ITEM              = 20
    BOT_MODE_WARD              = 21

    BOT_MODE_DESIRE_NONE     = 0.0
    BOT_MODE_DESIRE_VERYLOW  = 0.1
    BOT_MODE_DESIRE_LOW      = 0.25
    BOT_MODE_DESIRE_MODERATE = 0.5
    BOT_MODE_DESIRE_HIGH     = 0.75
    BOT_MODE_DESIRE_VERYHIGH = 0.9
    BOT_MODE_DESIRE_ABSOLUTE = 1.0

    BOT_ACTION_DESIRE_NONE     = 0.0
    BOT_ACTION_DESIRE_VERYLOW  = 0.1
    BOT_ACTION_DESIRE_LOW      = 0.25
    BOT_ACTION_DESIRE_MODERATE = 0.5
    BOT_ACTION_DESIRE_HIGH     = 0.75
    BOT_ACTION_DESIRE_VERYHIGH = 0.9
    BOT_ACTION_DESIRE_ABSOLUTE = 1.0

    DAMAGE_TYPE_NONE     = 0
    DAMAGE_TYPE_PHYSICAL = 1
    DAMAGE_TYPE_MAGICAL  = 2
    DAMAGE_TYPE_PURE     = 4
    DAMAGE_TYPE_ALL      = 7

    DOTA_ABILITY_BEHAVIOR_NONE          = 0
    DOTA_ABILITY_BEHAVIOR_HIDDEN        = 1
    DOTA_ABILITY_BEHAVIOR_PASSIVE       = 2
    DOTA_ABILITY_BEHAVIOR_NO_TARGET     = 4
    DOTA_ABILITY_BEHAVIOR_UNIT_TARGET   = 8
    DOTA_ABILITY_BEHAVIOR_POINT         = 16
    DOTA_ABILITY_BEHAVIOR_AOE           = 32
    DOTA_ABILITY_BEHAVIOR_NOT_LEARNABLE = 64
    DOTA_ABILITY_BEHAVIOR_CHANNELLED    = 128
    DOTA_ABILITY_BEHAVIOR_TOGGLE        = 512
    DOTA_ABILITY_BEHAVIOR_AUTOCAST      = 4096

    DOTA_UNIT_TARGET_TEAM_FRIENDLY = 1
    DOTA_UNIT_TARGET_TEAM_ENEMY    = 2
    DOTA_UNIT_TARGET_TEAM_BOTH     = 3

    DOTA_UNIT_TARGET_HERO     = 1
    DOTA_UNIT_TARGET_CREEP    = 2
    DOTA_UNIT_TARGET_BUILDING = 4
    DOTA_UNIT_TARGET_TREE     = 64

    DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES = 16

    TOWER_TOP_1  = 0; TOWER_TOP_2  = 1; TOWER_TOP_3  = 2
    TOWER_MID_1  = 3; TOWER_MID_2  = 4; TOWER_MID_3  = 5
    TOWER_BOT_1  = 6; TOWER_BOT_2  = 7; TOWER_BOT_3  = 8
    TOWER_BASE_1 = 9; TOWER_BASE_2 = 10

    BARRACKS_TOP_MELEE  = 0; BARRACKS_TOP_RANGED = 1
    BARRACKS_MID_MELEE  = 2; BARRACKS_MID_RANGED = 3
    BARRACKS_BOT_MELEE  = 4; BARRACKS_BOT_RANGED = 5

    RUNE_POWERUP_1 = 0; RUNE_POWERUP_2 = 1
    RUNE_BOUNTY_1  = 2; RUNE_BOUNTY_2  = 3
    RUNE_STATUS_UNKNOWN   = 0
    RUNE_STATUS_AVAILABLE = 1
    RUNE_STATUS_MISSING   = 2

    SHOP_HOME   = 0
    SHOP_SIDE   = 1
    SHOP_SECRET = 2

    COURIER_STATE_IDLE             = 0
    COURIER_STATE_AT_BASE          = 1
    COURIER_STATE_MOVING           = 2
    COURIER_STATE_DELIVERING_ITEMS = 3
    COURIER_STATE_RETURNING_TO_BASE= 4
    COURIER_STATE_DEAD             = 5

    COURIER_ACTION_BURST                    = 5
    COURIER_ACTION_RETURN                   = 0
    COURIER_ACTION_SECRET_SHOP              = 1
    COURIER_ACTION_TRANSFER_ITEMS           = 4
    COURIER_ACTION_TAKE_AND_TRANSFER_ITEMS  = 6

    PURCHASE_ITEM_SUCCESS = 0
    PURCHASE_ITEM_OUT_OF_STOCK = 1

    UNIT_LIST_ALL           = 0
    UNIT_LIST_ALLIED_HEROES = 1
    UNIT_LIST_ENEMY_HEROES  = 2
    UNIT_LIST_ALLIED_CREEPS = 3
    UNIT_LIST_ENEMY_CREEPS  = 4
    UNIT_LIST_ALLIED_WARDS  = 10
    UNIT_LIST_ENEMY_WARDS   = 11

    -- Vector Constructor
    function Vector(x, y, z)
        return { x = x or 0, y = y or 0, z = z or 0 }
    end

    -- World State
    Mock.world = {
        dotaTime = 0,
        gameTime = 10,
        timeOfDay = 0.5, -- Noon (Daytime)
        gameMode = GAMEMODE_AP,
        currentBot = nil,
        currentTeam = TEAM_RADIANT,
        players = {
            [TEAM_RADIANT] = { 0, 1, 2, 3, 4 },
            [TEAM_DIRE]    = { 5, 6, 7, 8, 9 },
        },
        selectedHeroes = {},
        isBotPlayer = {},
        heroes = {},
        creeps = {},
        neutrals = {},
        towers = {},
        ancients = {},
        couriers = {},
        wards = {},
        droppedItems = {},
        avoidanceZones = {},
        linearProjectiles = {},
        runeStatuses = {
            [RUNE_POWERUP_1] = RUNE_STATUS_UNKNOWN,
            [RUNE_POWERUP_2] = RUNE_STATUS_UNKNOWN,
            [RUNE_BOUNTY_1]  = RUNE_STATUS_AVAILABLE,
            [RUNE_BOUNTY_2]  = RUNE_STATUS_AVAILABLE,
        },
        itemStock = {
            item_ward_observer   = 2,
            item_ward_sentry     = 4,
            item_smoke_of_deceit = 2,
        },
        glyphCooldown = 0,
        roshanKillTime = -999,
        chatCallback = nil,
    }
    for pid = 0, 9 do
        Mock.world.isBotPlayer[pid] = true
    end

    -- Recipe & Item Cost DB for realistic shop testing
    Mock.ITEM_COSTS = {
        item_tango = 90, item_flask = 110, item_clarity = 50, item_faerie_fire = 65,
        item_branches = 50, item_quelling_blade = 100, item_blood_grenade = 50,
        item_tpscroll = 100, item_ward_observer = 0, item_ward_sentry = 50,
        item_dust = 80, item_smoke_of_deceit = 50, item_bottle = 675,
        item_magic_stick = 200, item_magic_wand = 450, item_recipe_magic_wand = 150,
        item_boots = 500, item_gloves = 450, item_belt_of_strength = 450,
        item_power_treads = 1400, item_phase_boots = 1500, item_chainmail = 500,
        item_blades_of_attack = 450, item_ring_of_health = 700, item_void_stone = 700,
        item_blink = 2250, item_black_king_bar = 4050, item_ogre_axe = 1000,
        item_mithril_hammer = 1600, item_recipe_black_king_bar = 1450,
        item_monkey_king_bar = 4700, item_demon_edge = 2200, item_javelin = 900,
        item_blitz_knuckles = 1000, item_recipe_monkey_king_bar = 600,
        item_wraith_band = 505, item_circlet = 155, item_slippers = 140, item_recipe_wraith_band = 210,
        item_bracer = 505, item_gauntlets = 140, item_recipe_bracer = 210,
        item_maelstrom = 2950, item_manta = 4650, item_butterfly = 5450,
        item_abyssal_blade = 6250, item_satanic = 5050, item_silver_edge = 5450,
        item_skadi = 5300, item_pipe = 3725, item_shivas_guard = 5175,
        item_glimmer_cape = 2150, item_force_staff = 2200, item_arcane_boots = 1400,
        item_tranquil_boots = 900, item_urn_of_shadows = 880, item_spirit_vessel = 2780,
        item_solar_crest = 2600, item_aether_lens = 2275, item_aeon_disk = 3000,
        item_guardian_greaves = 5050, item_sheepstick = 5200, item_orchid = 3275,
        item_aghanims_shard = 1400, item_blade_mail = 2100, item_echo_sabre = 2700,
        item_harpoon = 4700, item_dragon_lance = 1900, item_hurricane_pike = 4450,
        item_greater_crit = 5100, item_bfury = 4100, item_desolator = 3500,
        item_travel_boots = 2500, item_travel_boots_2 = 4500, item_kaya = 2100,
        item_kaya_and_sange = 4200, item_octarine_core = 4800, item_witch_blade = 2775,
        item_devastator = 5000, item_overwhelming_blink = 6800, item_heart = 5200,
        item_mekansm = 1775, item_crimson_guard = 3725, item_lotus_orb = 3850,
        item_vanguard = 1700, item_sange_and_yasha = 4200, item_assault = 5125,
        item_boots_of_bearing = 4225, item_rod_of_atos = 2250, item_gleipnir = 5750,
        item_ultimate_scepter = 4200, item_refresher = 5000, item_nullifier = 4375,
    }

    Mock.ITEM_RECIPES = {
        item_magic_wand = {{ "item_magic_stick", "item_branches", "item_branches", "item_recipe_magic_wand" }},
        item_wraith_band = {{ "item_circlet", "item_slippers", "item_recipe_wraith_band" }},
        item_bracer = {{ "item_circlet", "item_gauntlets", "item_recipe_bracer" }},
        item_power_treads = {{ "item_boots", "item_gloves", "item_belt_of_strength" }},
        item_phase_boots = {{ "item_boots", "item_chainmail", "item_blades_of_attack" }},
        item_black_king_bar = {{ "item_ogre_axe", "item_mithril_hammer", "item_recipe_black_king_bar" }},
        item_monkey_king_bar = {{ "item_demon_edge", "item_javelin", "item_blitz_knuckles", "item_recipe_monkey_king_bar" }},
    }

    Mock.SECRET_SHOP_ITEMS = {
        item_ring_of_health = true,
        item_void_stone = true,
        item_demon_edge = true,
    }

    -- Global API Implementations
    function GetScriptDirectory() return Mock.SCRIPT_DIR end
    function DotaTime() return Mock.world.dotaTime end
    function GameTime() return Mock.world.gameTime end
    function RealTime() return Mock.world.gameTime end
    function GetTimeOfDay() return Mock.world.timeOfDay end
    function GetGameMode() return Mock.world.gameMode end
    function GetHeroPickState() return HEROPICK_STATE_AP_SELECT end
    function GetBot() return Mock.world.currentBot end
    function GetTeam()
        if Mock.world.currentBot then return Mock.world.currentBot:GetTeam() end
        return Mock.world.currentTeam
    end
    function GetOpposingTeam()
        return (GetTeam() == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    end
    function GetTeamPlayers(team) return Mock.world.players[team] or {} end
    function GetTeamForPlayer(pid)
        return (pid < 5) and TEAM_RADIANT or TEAM_DIRE
    end
    function IsPlayerBot(pid) return Mock.world.isBotPlayer[pid] ~= false end
    function IsPlayerInHeroSelectionControl(pid) return true end
    function GetSelectedHeroName(pid) return Mock.world.selectedHeroes[pid] or "" end
    function SelectHero(pid, name) Mock.world.selectedHeroes[pid] = name end
    function IsCMBannedHero(name) return false end
    function IsCMPickedHero(team, name) return false end
    function IsInCMBanPhase() return false end
    function IsInCMPickPhase() return false end
    function InstallChatCallback(fn) Mock.world.chatCallback = fn end
    function RandomInt(a, b) return math.random(a, b) end
    function RandomFloat(a, b) return a + math.random() * (b - a) end

    function GetTeamMember(idx)
        local team = GetTeam()
        local list = {}
        for _, h in ipairs(Mock.world.heroes) do
            if h:GetTeam() == team then table.insert(list, h) end
        end
        return list[idx]
    end

    function IsHeroAlive(pid)
        for _, h in ipairs(Mock.world.heroes) do
            if h:GetPlayerID() == pid then return h:IsAlive() end
        end
        return true
    end

    function GetHeroLevel(pid)
        for _, h in ipairs(Mock.world.heroes) do
            if h:GetPlayerID() == pid then return h:GetLevel() end
        end
        return 1
    end

    function GetHeroLastSeenInfo(pid)
        for _, h in ipairs(Mock.world.heroes) do
            if h:GetPlayerID() == pid then
                return {{ location = h:GetLocation(), time_since_seen = h._timeSinceSeen or 0.5 }}
            end
        end
        return {}
    end

    function GetUnitList(listType)
        local myTeam = GetTeam()
        local res = {}
        if listType == UNIT_LIST_ENEMY_HEROES then
            for _, h in ipairs(Mock.world.heroes) do
                if h:GetTeam() ~= myTeam and h:IsAlive() then table.insert(res, h) end
            end
        elseif listType == UNIT_LIST_ALLIED_HEROES then
            for _, h in ipairs(Mock.world.heroes) do
                if h:GetTeam() == myTeam and h:IsAlive() then table.insert(res, h) end
            end
        elseif listType == UNIT_LIST_ALLIED_CREEPS then
            for _, c in ipairs(Mock.world.creeps) do
                if c:GetTeam() == myTeam and c:IsAlive() then table.insert(res, c) end
            end
        elseif listType == UNIT_LIST_ENEMY_CREEPS then
            for _, c in ipairs(Mock.world.creeps) do
                if c:GetTeam() ~= myTeam and c:IsAlive() then table.insert(res, c) end
            end
        elseif listType == UNIT_LIST_ALLIED_WARDS then
            for _, w in ipairs(Mock.world.wards) do
                if w:GetTeam() == myTeam and w:IsAlive() then table.insert(res, w) end
            end
        elseif listType == UNIT_LIST_ENEMY_WARDS then
            for _, w in ipairs(Mock.world.wards) do
                if w:GetTeam() ~= myTeam and w:IsAlive() then table.insert(res, w) end
            end
        end
        return res
    end

    function GetTower(team, tid)
        return Mock.world.towers[team] and Mock.world.towers[team][tid] or nil
    end

    function GetAncient(team)
        return Mock.world.ancients[team]
    end

    function GetBarracks(team, bid) return nil end
    function GetGlyphCooldown() return Mock.world.glyphCooldown end
    function GetRoshanKillTime() return Mock.world.roshanKillTime end

    function GetLaneFrontAmount(team, lane, ignoreTowers) return 0.5 end
    function GetLaneFrontLocation(team, lane, delta)
        if lane == LANE_TOP then return Vector(-5500, 4800, 128) end
        if lane == LANE_BOT then return Vector( 5500, -4800, 128) end
        return Vector(0, 0, 128)
    end

    function GetUnitToUnitDistance(a, b)
        if not a or not b then return 99999 end
        local la, lb = a:GetLocation(), b:GetLocation()
        return math.sqrt((la.x - lb.x)^2 + (la.y - lb.y)^2)
    end

    function GetUnitToLocationDistance(a, loc)
        if not a or not loc then return 99999 end
        local la = a:GetLocation()
        return math.sqrt((la.x - loc.x)^2 + (la.y - loc.y)^2)
    end

    function GetItemCost(name) return Mock.ITEM_COSTS[name] or 500 end
    function GetItemComponents(name) return Mock.ITEM_RECIPES[name] or {} end
    function GetItemStockCount(name) return Mock.world.itemStock[name] or 0 end
    function IsItemPurchasedFromSecretShop(name) return Mock.SECRET_SHOP_ITEMS[name] == true end
    function GetShopLocation(team, shopType)
        if team == TEAM_RADIANT then return Vector(-4600, 1400, 128) end
        return Vector(4600, -1400, 128)
    end

    function GetRuneSpawnLocation(id)
        if id == RUNE_POWERUP_1 then return Vector(-1640, 1112, 0) end
        if id == RUNE_POWERUP_2 then return Vector(1180, -1220, 0) end
        if id == RUNE_BOUNTY_1  then return Vector(-3800, -1200, 128) end
        return Vector(3800, 1200, 128)
    end
    function GetRuneStatus(id) return Mock.world.runeStatuses[id] or RUNE_STATUS_UNKNOWN end

    function GetNumCouriers() return #Mock.world.couriers end
    function GetCourier(idx) return Mock.world.couriers[idx + 1] end
    function GetCourierState(c) return c and c._courierState or COURIER_STATE_AT_BASE end

    function GetNeutralSpawners() return nil end -- uses built-in fallback camps
    function GetAvoidanceZones() return Mock.world.avoidanceZones end
    function GetLinearProjectiles() return Mock.world.linearProjectiles end
    function GetDroppedItemList() return Mock.world.droppedItems end
    function GetTreeLocation(treeId) return Vector(treeId * 50, treeId * 50, 128) end
    function GetHeightLevel(loc)
        if Mock.world.heightFn then return Mock.world.heightFn(loc) end
        return 3
    end
    function IsLocationPassable(loc)
        if Mock.world.passableFn then return Mock.world.passableFn(loc) end
        return true
    end
    function IsLocationVisible(loc) return true end
end

--------------------------------------------------------------------------------
-- Mock Ability / Item Constructor
--------------------------------------------------------------------------------
function Mock.NewAbility(opts)
    local a = {
        _immortalMock = true,
        _name = opts.name or "generic_spell",
        _level = opts.level or 1,
        _maxLevel = opts.maxLevel or 4,
        _behavior = opts.behavior or DOTA_ABILITY_BEHAVIOR_UNIT_TARGET,
        _targetTeam = opts.targetTeam or DOTA_UNIT_TARGET_TEAM_ENEMY,
        _targetType = opts.targetType or DOTA_UNIT_TARGET_HERO,
        _targetFlags = opts.targetFlags or 0,
        _castRange = opts.castRange or 600,
        _aoeRadius = opts.aoeRadius or 275,
        _castPoint = opts.castPoint or 0.30,
        _damage = opts.damage or 200,
        _damageType = opts.damageType or DAMAGE_TYPE_MAGICAL,
        _manaCost = opts.manaCost or 100,
        _cooldownReady = opts.cooldownReady ~= false,
        _cdRemaining = opts.cdRemaining or 0,
        _cooldown = opts.cooldown or 0,
        _isPassive = opts.isPassive == true,
        _isHidden = opts.isHidden == true,
        _isUltimate = opts.isUltimate == true,
        _isTalent = opts.isTalent == true,
        _isItem = opts.isItem == true,
        _isToggle = opts.isToggle == true,
        _toggleState = opts.toggleState == true,
        _autoCast = opts.autoCast == true,
        _charges = opts.charges or 0,
        _specials = opts.specials or {},
    }
    function a:GetName() return self._name end
    function a:GetLevel() return self._level end
    function a:GetMaxLevel() return self._maxLevel end
    function a:GetBehavior() return self._behavior end
    function a:GetTargetTeam() return self._targetTeam end
    function a:GetTargetType() return self._targetType end
    function a:GetTargetFlags() return self._targetFlags end
    function a:GetCastRange() return self._castRange end
    function a:GetAOERadius() return self._aoeRadius end
    function a:GetCastPoint() return self._castPoint end
    function a:GetAbilityDamage() return self._damage end
    function a:GetDamageType() return self._damageType end
    function a:GetManaCost() return self._manaCost end
    function a:IsPassive() return self._isPassive end
    function a:IsHidden() return self._isHidden end
    function a:IsUltimate() return self._isUltimate end
    function a:IsTalent() return self._isTalent end
    function a:IsItem() return self._isItem end
    function a:IsToggle() return self._isToggle end
    function a:GetToggleState() return self._toggleState end
    function a:GetAutoCastState() return self._autoCast end
    function a:ToggleAutoCast() self._autoCast = not self._autoCast end
    function a:IsCooldownReady() return self._cooldownReady and (self._cdRemaining <= 0) end
    function a:GetCooldownTimeRemaining() return self._cdRemaining end
    function a:GetCooldown() return self._cooldown end
    function a:IsFullyCastable() return self:IsCooldownReady() and (self._isItem or self._level > 0) end
    function a:CanAbilityBeUpgraded() return (not self._isHidden) and (self._level < self._maxLevel) end
    function a:GetCurrentCharges() return self._charges end
    function a:GetSpecialValueInt(k) return self._specials[k] or self._damage end
    function a:GetSpecialValueFloat(k) return self._specials[k] or 0 end
    return a
end

--------------------------------------------------------------------------------
-- Mock Unit / Hero Constructor
--------------------------------------------------------------------------------
function Mock.NewUnit(opts)
    local u = {
        _immortalMock = true,
        _name = opts.name or "npc_dota_hero_sven",
        _team = opts.team or TEAM_RADIANT,
        _pid = opts.pid or 0,
        _loc = opts.loc or Vector(0, 0, 128),
        _hp = opts.hp or 800,
        _maxHp = opts.maxHp or 800,
        _mp = opts.mp or 400,
        _maxMp = opts.maxMp or 400,
        _armor = opts.armor or 4,
        _magicResist = opts.magicResist or 0.25,
        _attackDmg = opts.attackDmg or 65,
        _attackRange = opts.attackRange or 150,
        _attackPoint = opts.attackPoint or 0.35,
        _attackSpeed = opts.attackSpeed or 1.0,
        _projSpeed = opts.projSpeed or 900,
        _ms = opts.ms or 310,
        _level = opts.level or 6,
        _gold = opts.gold or 1000,
        _netWorth = opts.netWorth or 3000,
        _alive = opts.alive ~= false,
        _isHero = opts.isHero ~= false,
        _isIllusion = opts.isIllusion == true,
        _isTower = opts.isTower == true,
        _isBuilding = opts.isBuilding == true,
        _isAncientCreep = opts.isAncientCreep == true,
        _canBeSeen = opts.canBeSeen ~= false,
        _lane = opts.lane or LANE_MID,
        _mode = opts.mode or BOT_MODE_LANING,
        _modeDesire = opts.modeDesire or 0.5,
        _abilityPoints = opts.abilityPoints or 0,
        _abilities = opts.abilities or {},
        _items = opts.items or {}, -- [0..16] = MockAbility(isItem=true)
        _modifiers = opts.modifiers or {}, -- list of {name=..., rem=...}
        _projectiles = opts.projectiles or {},
        _target = opts.target,
        _attackTarget = opts.attackTarget,
        _lastAttackTime = opts.lastAttackTime or 0,
        _timeSinceHeroDmg = opts.timeSinceHeroDmg or 99,
        _timeSinceTowerDmg = opts.timeSinceTowerDmg or 99,
        _timeSinceCreepDmg = opts.timeSinceCreepDmg or 99,
        _stunned = opts.stunned == true,
        _hexed = opts.hexed == true,
        _silenced = opts.silenced == true,
        _rooted = opts.rooted == true,
        _muted = opts.muted == true,
        _disarmed = opts.disarmed == true,
        _invisible = opts.invisible == true,
        _magicImmune = opts.magicImmune == true,
        _invulnerable = opts.invulnerable == true,
        _channeling = opts.channeling == true,
        _activeAbility = opts.activeAbility,
        _hasBuyback = opts.hasBuyback ~= false,
        _buybackCost = opts.buybackCost or 800,
        _respawnTime = opts.respawnTime or 0,
        _stashValue = opts.stashValue or 0,
        _courierValue = opts.courierValue or 0,
        _courierState = opts.courierState or COURIER_STATE_AT_BASE,
        _nextPurchaseVal = 0,
        _actions = {}, -- Recorded actions for test assertions!
    }

    local function logAction(kind, a, b)
        table.insert(u._actions, { kind = kind, a = a, b = b })
    end

    function u:GetUnitName() return self._name end
    function u:GetTeam() return self._team end
    function u:GetPlayerID() return self._pid end
    function u:GetLocation() return self._loc end
    function u:GetExtrapolatedLocation(dt) return self._loc end
    function u:GetFacing() return 45 end
    function u:IsFacingLocation(loc, deg) return true end
    function u:GetBoundingRadius() return 24 end
    function u:GetHealth() return self._hp end
    function u:GetMaxHealth() return self._maxHp end
    function u:GetHealthRegen() return 2.0 end
    function u:GetMana() return self._mp end
    function u:GetMaxMana() return self._maxMp end
    function u:GetArmor() return self._armor end
    function u:GetMagicResist() return self._magicResist end
    function u:GetAttackDamage() return self._attackDmg end
    function u:GetAttackRange() return self._attackRange end
    function u:GetAttackPoint() return self._attackPoint end
    function u:GetAttackSpeed() return self._attackSpeed end
    function u:GetSecondsPerAttack() return 1.0 / math.max(0.2, self._attackSpeed) end
    function u:GetAttackProjectileSpeed() return self._projSpeed end
    function u:GetCurrentMovementSpeed() return self._ms end
    function u:GetLevel() return self._level end
    function u:GetGold() return self._gold end
    function u:GetNetWorth() return self._netWorth end
    function u:GetRawOffensivePower() return 150 + self._level * 30 end
    function u:IsAlive() return self._alive end
    function u:IsNull() return false end
    function u:CanBeSeen() return self._canBeSeen end
    function u:IsHero() return self._isHero end
    function u:IsIllusion() return self._isIllusion end
    function u:IsTower() return self._isTower end
    function u:IsBuilding() return self._isBuilding end
    function u:IsAncientCreep() return self._isAncientCreep end
    function u:GetAssignedLane() return self._lane end
    function u:GetActiveMode() return self._mode end
    function u:GetActiveModeDesire() return self._modeDesire end
    function u:GetAbilityPoints() return self._abilityPoints end
    function u:GetTarget() return self._target end
    function u:SetTarget(t) self._target = t end
    function u:GetAttackTarget() return self._attackTarget end
    function u:GetLastAttackTime() return self._lastAttackTime end
    function u:TimeSinceDamagedByAnyHero() return self._timeSinceHeroDmg end
    function u:WasRecentlyDamagedByAnyHero(t) return self._timeSinceHeroDmg <= t end
    function u:TimeSinceDamagedByTower() return self._timeSinceTowerDmg end
    function u:TimeSinceDamagedByCreep() return self._timeSinceCreepDmg end
    function u:IsStunned() return self._stunned end
    function u:IsHexed() return self._hexed end
    function u:IsNightmared() return false end
    function u:IsSilenced() return self._silenced end
    function u:IsRooted() return self._rooted end
    function u:IsMuted() return self._muted end
    function u:IsDisarmed() return self._disarmed end
    function u:IsAttackImmune() return false end
    function u:IsInvisible() return self._invisible end
    function u:IsMagicImmune() return self._magicImmune end
    function u:IsInvulnerable() return self._invulnerable end
    function u:IsChanneling() return self._channeling end
    function u:IsUsingAbility() return self._usingAbility == true end
    function u:IsCastingAbility() return self._casting == true end
    function u:GetCurrentActiveAbility() return self._activeAbility end
    function u:Action_ClearActions(stop) logAction("clear_actions", stop) end
    function u:HasBuyback() return self._hasBuyback end
    function u:GetBuybackCooldown() return 0 end
    function u:GetBuybackCost() return self._buybackCost end
    function u:GetRespawnTime() return self._respawnTime end
    function u:GetStashValue() return self._stashValue end
    function u:GetCourierValue() return self._courierValue end
    function u:GetNextItemPurchaseValue() return self._nextPurchaseVal end
    function u:SetNextItemPurchaseValue(v) self._nextPurchaseVal = v end

    function u:DistanceFromFountain()
        local f = (self._team == TEAM_RADIANT) and Vector(-7160, -6680, 384) or Vector(7030, 6450, 384)
        return math.sqrt((self._loc.x - f.x)^2 + (self._loc.y - f.y)^2)
    end
    function u:DistanceFromSecretShop()
        local s = GetShopLocation(self._team, SHOP_SECRET)
        local d = math.sqrt((self._loc.x - s.x)^2 + (self._loc.y - s.y)^2)
        return d < 400 and 0 or d
    end

    function u:GetActualIncomingDamage(dmg, dmgType)
        if dmgType == DAMAGE_TYPE_PURE then return dmg end
        if dmgType == DAMAGE_TYPE_PHYSICAL then
            return dmg * (1 - (0.06 * self._armor) / (1 + 0.06 * math.abs(self._armor)))
        end
        return dmg * (1 - self._magicResist)
    end

    function u:GetAbilityInSlot(s) return self._abilities[s + 1] end
    function u:GetAbilityByName(name)
        for _, ab in ipairs(self._abilities) do
            if ab:GetName() == name then return ab end
        end
        return nil
    end

    function u:GetItemInSlot(slot) return self._items[slot] end
    function u:FindItemSlot(name)
        for s = 0, 16 do
            if self._items[s] and self._items[s]:GetName() == name then return s end
        end
        return -1
    end

    function u:NumModifiers() return #self._modifiers end
    function u:GetModifierName(i) return self._modifiers[i + 1] and self._modifiers[i + 1].name or "" end
    function u:GetModifierRemainingDuration(i) return self._modifiers[i + 1] and self._modifiers[i + 1].rem or 0 end
    function u:HasModifier(name)
        for _, m in ipairs(self._modifiers) do
            if m.name == name then return true end
        end
        return false
    end

    function u:GetIncomingTrackingProjectiles() return self._projectiles end
    function u:GetNearbyTrees(r) return { 1, 2 } end

    local function filterNearby(list, r, enemyOnly, sameTeamOnly)
        local res = {}
        for _, x in ipairs(list) do
            if x:IsAlive() then
                local ok = true
                if enemyOnly then ok = (x:GetTeam() ~= u._team) end
                if sameTeamOnly then ok = (x:GetTeam() == u._team) end
                if ok and GetUnitToUnitDistance(u, x) <= r then
                    table.insert(res, x)
                end
            end
        end
        return res
    end

    function u:GetNearbyHeroes(r, enemies, mode)
        return filterNearby(Mock.world.heroes, r, enemies, not enemies)
    end
    function u:GetNearbyLaneCreeps(r, enemies)
        return filterNearby(Mock.world.creeps, r, enemies, not enemies)
    end
    function u:GetNearbyNeutralCreeps(r)
        return filterNearby(Mock.world.neutrals, r, false, false)
    end
    function u:GetNearbyCreeps(r, enemies)
        local list = filterNearby(Mock.world.creeps, r, enemies, not enemies)
        if enemies then
            for _, n in ipairs(filterNearby(Mock.world.neutrals, r, false, false)) do
                table.insert(list, n)
            end
        end
        return list
    end
    function u:GetNearbyTowers(r, enemies)
        local tTeam = enemies and ((self._team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT) or self._team
        local res = {}
        if Mock.world.towers[tTeam] then
            for _, t in pairs(Mock.world.towers[tTeam]) do
                if t:IsAlive() and GetUnitToUnitDistance(self, t) <= r then
                    table.insert(res, t)
                end
            end
        end
        return res
    end
    function u:GetNearbyBarracks(r, enemies) return {} end

    function u:FindAoELocation(bEnemies, bHeroes, baseLoc, maxDist, radius, delay, maxHP)
        local list = bHeroes and self:GetNearbyHeroes(maxDist, bEnemies, BOT_MODE_NONE)
            or self:GetNearbyCreeps(maxDist, bEnemies)
        if #list == 0 then return { count = 0, targetloc = baseLoc } end
        return { count = #list, targetloc = list[1]:GetLocation() }
    end

    -- Actions (logged for assertions & side-effects simulated!)
    function u:Action_MoveToLocation(loc) logAction("move", loc) end
    function u:Action_AttackUnit(t, once) logAction("attack", t, once) end
    function u:Action_AttackMove(loc) logAction("attack_move", loc) end
    function u:Action_UseAbility(ab) logAction("use_ability", ab:GetName()) end
    function u:Action_UseAbilityOnEntity(ab, t) logAction("use_ability_entity", ab:GetName(), t) end
    function u:Action_UseAbilityOnLocation(ab, loc) logAction("use_ability_loc", ab:GetName(), loc) end
    function u:Action_UseAbilityOnTree(ab, tree) logAction("use_ability_tree", ab:GetName(), tree) end
    function u:ActionQueue_UseAbility(ab) logAction("queue_ability", ab:GetName()) end
    function u:ActionQueue_UseAbilityOnEntity(ab, t) logAction("queue_ability_entity", ab:GetName(), t) end
    function u:ActionQueue_UseAbilityOnLocation(ab, loc) logAction("queue_ability_loc", ab:GetName(), loc) end
    function u:Action_PickUpItem(it) logAction("pickup_item", it:GetName()) end
    function u:Action_PickUpRune(id) logAction("pickup_rune", id) end
    function u:ActionImmediate_Glyph() logAction("glyph"); Mock.world.glyphCooldown = 300 end
    function u:ActionImmediate_Buyback() logAction("buyback"); self._alive = true end
    function u:ActionImmediate_LevelAbility(name)
        logAction("level_ability", name)
        local ab = self:GetAbilityByName(name)
        if ab then ab._level = ab._level + 1 end
        self._abilityPoints = math.max(0, self._abilityPoints - 1)
    end
    function u:ActionImmediate_PurchaseItem(name)
        local cost = GetItemCost(name)
        if self._gold < cost then return PURCHASE_ITEM_OUT_OF_STOCK end
        self._gold = self._gold - cost
        if name == "item_tpscroll" then
            if self._items[15] then
                self._items[15]._charges = (self._items[15]._charges or 0) + 1
            else
                self._items[15] = Mock.NewAbility({ name = name, isItem = true, charges = 1 })
            end
        else
            for s = 0, 8 do
                if not self._items[s] then
                    self._items[s] = Mock.NewAbility({ name = name, isItem = true, charges = 1 })
                    break
                end
            end
        end
        logAction("purchase", name)
        return PURCHASE_ITEM_SUCCESS
    end
    function u:ActionImmediate_SellItem(item)
        for s = 0, 8 do
            if self._items[s] == item then self._items[s] = nil break end
        end
        logAction("sell", item:GetName())
    end
    function u:ActionImmediate_SwapItems(s1, s2)
        self._items[s1], self._items[s2] = self._items[s2], self._items[s1]
        logAction("swap", s1, s2)
    end
    function u:ActionImmediate_Courier(c, act)
        logAction("courier", act)
        return true
    end

    return u
end

return Mock
