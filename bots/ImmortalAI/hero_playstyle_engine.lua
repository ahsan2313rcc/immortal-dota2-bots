--------------------------------------------------------------------------------
-- ImmortalAI: Rigorous Per-Hero Playstyle & Quantitative Estimation Engine
--
-- Loads dedicated per-hero files from `bots/ImmortalAI/heroes/<hero_key>.lua`
-- (all 129 heroes, Pos 1-5 each) and computes rigorous live estimations:
--   1. 12-axis Enemy Threat Vector (hero kits + live enemy items)
--   2. Continuous Match Win Probability, Team Scaling Curve & Game Condition
--      ("DOMINATING" | "AHEAD" | "EVEN" | "BEHIND" | "DEFEND_BASE")
--   3. Expected-Value (EV) Action Modifiers for Farming, Ganking, Pushing,
--      Defending, Teamfighting, Roshan, Split-Pushing & Hero Retreat Thresholds
--   4. Role-Specific & Game-Condition Adaptive Itemization (Ahead / Even /
--      Behind + Late-Game Scaling + Hero-Tailored Situational Counters)
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")

local HPE = {}

local heroCache   = {} -- [heroKey] = profile table or false
local stateCache  = {} -- [pid] = { t = now, state = ..., desires = ... }
local spikeMemory = {} -- [pid] = { owned = { [item] = true }, spikeUntil = t, lastSpikeItem = name }

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local function clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

function HPE.ResetForTest()
    stateCache  = {}
    spikeMemory = {}
end

function HPE.HeroNameToKey(heroName)
    if type(heroName) ~= "string" then return nil end
    local key = string.gsub(heroName, "^npc_dota_hero_", "")
    if key == "npc_dota_lone_druid_bear" or key == "lone_druid_bear" then
        return "lone_druid_bear"
    end
    return key
end

-- Lazy-load & cache the dedicated per-hero module (`ImmortalAI/heroes/<key>.lua`)
function HPE.GetHeroProfile(heroNameOrBot)
    local hName = heroNameOrBot
    if type(heroNameOrBot) == "table" or type(heroNameOrBot) == "userdata" then
        hName = heroNameOrBot.GetUnitName and heroNameOrBot:GetUnitName() or nil
    end
    local key = HPE.HeroNameToKey(hName)
    if not key or key == "" then return nil end

    if heroCache[key] ~= nil then
        return heroCache[key] or nil
    end

    local ok, mod = pcall(require, GetScriptDirectory() .. "/ImmortalAI/heroes/" .. key)
    if ok and type(mod) == "table" then
        heroCache[key] = mod
        return mod
    end
    heroCache[key] = false
    return nil
end

function HPE.GetRoleSpec(heroNameOrBot, posRole)
    local prof = HPE.GetHeroProfile(heroNameOrBot)
    if not prof or not prof.roles then return nil, prof end
    local r = tonumber(posRole) or prof.primaryRole or 2
    r = clamp(math.floor(r), 1, 5)
    local spec = prof.roles[r] or prof.roles[prof.primaryRole or 2] or prof.roles[1]
    return spec, prof
end

--------------------------------------------------------------------------------
-- 1. LIVE 12-AXIS ENEMY THREAT VECTOR ESTIMATOR (Hero Kits + Live Enemy Items)
--------------------------------------------------------------------------------
local THREAT_SETS = {
    magicBurst = setOf({
        "npc_dota_hero_zuus", "npc_dota_hero_lina", "npc_dota_hero_leshrac",
        "npc_dota_hero_skywrath_mage", "npc_dota_hero_invoker", "npc_dota_hero_tinker",
        "npc_dota_hero_pugna", "npc_dota_hero_necrolyte", "npc_dota_hero_queenofpain",
        "npc_dota_hero_storm_spirit", "npc_dota_hero_puck", "npc_dota_hero_earthshaker",
        "npc_dota_hero_sand_king", "npc_dota_hero_jakiro", "npc_dota_hero_lion",
        "npc_dota_hero_nevermore", "npc_dota_hero_death_prophet", "npc_dota_hero_muerta",
        "npc_dota_hero_bex", "npc_dota_hero_techies", "npc_dota_hero_venomancer",
    }),
    physBurst = setOf({
        "npc_dota_hero_phantom_assassin", "npc_dota_hero_sven", "npc_dota_hero_ursa",
        "npc_dota_hero_templar_assassin", "npc_dota_hero_drow_ranger", "npc_dota_hero_sniper",
        "npc_dota_hero_clinkz", "npc_dota_hero_troll_warlord", "npc_dota_hero_juggernaut",
        "npc_dota_hero_slardar", "npc_dota_hero_legion_commander", "npc_dota_hero_chaos_knight",
        "npc_dota_hero_luna", "npc_dota_hero_terrorblade", "npc_dota_hero_weaver",
        "npc_dota_hero_monkey_king", "npc_dota_hero_kez", "npc_dota_hero_marci",
    }),
    evasion = setOf({
        "npc_dota_hero_phantom_assassin", "npc_dota_hero_windrunner",
        "npc_dota_hero_brewmaster", "npc_dota_hero_arc_warden", "npc_dota_hero_troll_warlord",
    }),
    passives = setOf({
        "npc_dota_hero_bristleback", "npc_dota_hero_phantom_assassin", "npc_dota_hero_huskar",
        "npc_dota_hero_spectre", "npc_dota_hero_tidehunter", "npc_dota_hero_dragon_knight",
        "npc_dota_hero_shredder", "npc_dota_hero_viper", "npc_dota_hero_enchantress",
        "npc_dota_hero_mars", "npc_dota_hero_abaddon", "npc_dota_hero_antimage",
    }),
    healing = setOf({
        "npc_dota_hero_huskar", "npc_dota_hero_necrolyte", "npc_dota_hero_alchemist",
        "npc_dota_hero_morphling", "npc_dota_hero_bristleback", "npc_dota_hero_pudge",
        "npc_dota_hero_wisp", "npc_dota_hero_oracle", "npc_dota_hero_dazzle",
        "npc_dota_hero_chen", "npc_dota_hero_enchantress", "npc_dota_hero_abaddon",
        "npc_dota_hero_life_stealer", "npc_dota_hero_death_prophet", "npc_dota_hero_bloodseeker",
        "npc_dota_hero_dragon_knight", "npc_dota_hero_shredder", "npc_dota_hero_undying",
    }),
    illusions = setOf({
        "npc_dota_hero_phantom_lancer", "npc_dota_hero_naga_siren", "npc_dota_hero_terrorblade",
        "npc_dota_hero_chaos_knight", "npc_dota_hero_meepo", "npc_dota_hero_arc_warden",
    }),
    summons = setOf({
        "npc_dota_hero_broodmother", "npc_dota_hero_furion", "npc_dota_hero_lycan",
        "npc_dota_hero_beastmaster", "npc_dota_hero_chen", "npc_dota_hero_enigma",
        "npc_dota_hero_visage", "npc_dota_hero_lone_druid", "npc_dota_hero_warlock",
    }),
    silences = setOf({
        "npc_dota_hero_silencer", "npc_dota_hero_skywrath_mage", "npc_dota_hero_riki",
        "npc_dota_hero_night_stalker", "npc_dota_hero_death_prophet", "npc_dota_hero_drow_ranger",
        "npc_dota_hero_puck", "npc_dota_hero_bloodseeker", "npc_dota_hero_earth_spirit",
        "npc_dota_hero_grimstroke", "npc_dota_hero_bex",
    }),
    singleTargetUlt = setOf({
        "npc_dota_hero_doom_bringer", "npc_dota_hero_bane", "npc_dota_hero_batrider",
        "npc_dota_hero_legion_commander", "npc_dota_hero_beastmaster", "npc_dota_hero_spirit_breaker",
        "npc_dota_hero_bloodseeker", "npc_dota_hero_pudge", "npc_dota_hero_necrolyte",
        "npc_dota_hero_lion", "npc_dota_hero_lina", "npc_dota_hero_shadow_shaman",
    }),
    highArmor = setOf({
        "npc_dota_hero_terrorblade", "npc_dota_hero_dragon_knight", "npc_dota_hero_shredder",
        "npc_dota_hero_sven", "npc_dota_hero_axe", "npc_dota_hero_morphling",
        "npc_dota_hero_tidehunter", "npc_dota_hero_medusa", "npc_dota_hero_ogre_magi",
    }),
    invis = setOf({
        "npc_dota_hero_riki", "npc_dota_hero_bounty_hunter", "npc_dota_hero_clinkz",
        "npc_dota_hero_nyx_assassin", "npc_dota_hero_weaver", "npc_dota_hero_mirana",
        "npc_dota_hero_sand_king", "npc_dota_hero_templar_assassin", "npc_dota_hero_invoker",
    }),
    mobility = setOf({
        "npc_dota_hero_antimage", "npc_dota_hero_storm_spirit", "npc_dota_hero_ember_spirit",
        "npc_dota_hero_void_spirit", "npc_dota_hero_puck", "npc_dota_hero_queenofpain",
        "npc_dota_hero_slark", "npc_dota_hero_weaver", "npc_dota_hero_faceless_void",
        "npc_dota_hero_morphling", "npc_dota_hero_pangolier", "npc_dota_hero_kez",
        "npc_dota_hero_spirit_breaker", "npc_dota_hero_tinker",
    }),
}

local function collectEnemiesAndItems(bot, enemyHeroes, enemyItems)
    local hNames = {}
    local iMap   = enemyItems or {}

    if enemyHeroes and #enemyHeroes > 0 then
        for i = 1, #enemyHeroes do
            local e = enemyHeroes[i]
            if type(e) == "string" then
                hNames[#hNames + 1] = e
            elseif e and (not e.IsNull or not e:IsNull()) then
                local nm = e.GetUnitName and e:GetUnitName() or nil
                if nm then hNames[#hNames + 1] = nm end
                if not enemyItems and e.GetItemInSlot then
                    for sl = 0, 5 do
                        local it = e:GetItemInSlot(sl)
                        if it and it.GetName then iMap[it:GetName()] = true end
                    end
                end
            end
        end
    elseif GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local list = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #list do
            local e = list[i]
            if U.IsValidUnit(e) and U.IsRealHero(e) then
                hNames[#hNames + 1] = e:GetUnitName()
                if e.GetItemInSlot then
                    for sl = 0, 5 do
                        local it = e:GetItemInSlot(sl)
                        if it and it.GetName then iMap[it:GetName()] = true end
                    end
                end
            end
        end
    end

    return hNames, iMap
end

function HPE.EstimateEnemyThreats(bot, enemyHeroes, enemyItems)
    local hNames, iMap = collectEnemiesAndItems(bot, enemyHeroes, enemyItems)
    local raw = {
        magicBurst = 0, physBurst = 0, evasion = 0, passives = 0,
        healing = 0, illusions = 0, summons = 0, silences = 0,
        singleTargetUlt = 0, highArmor = 0, invis = 0, mobility = 0,
    }

    for i = 1, #hNames do
        local nm = hNames[i]
        for k, set in pairs(THREAT_SETS) do
            if set[nm] then
                raw[k] = raw[k] + 0.38
            end
        end
    end

    -- Live enemy item threat boosts!
    if iMap["item_butterfly"] or iMap["item_radiance"] or iMap["item_heavens_halberd"] then
        raw.evasion = raw.evasion + 0.50
    end
    if iMap["item_orchid"] or iMap["item_bloodthorn"] or iMap["item_rod_of_atos"] or iMap["item_gungir"] then
        raw.silences = raw.silences + 0.45
    end
    if iMap["item_satanic"] or iMap["item_heart"] or iMap["item_vladmir"] or iMap["item_holy_locket"] then
        raw.healing = raw.healing + 0.45
    end
    if iMap["item_invis_sword"] or iMap["item_silver_edge"] or iMap["item_glimmer_cape"] then
        raw.invis = raw.invis + 0.48
    end
    if iMap["item_manta"] then
        raw.illusions = raw.illusions + 0.25
    end
    if iMap["item_dagon"] or iMap["item_dagon_5"] or iMap["item_ethereal_blade"] or iMap["item_veil_of_discord"] or iMap["item_kaya_and_sange"] then
        raw.magicBurst = raw.magicBurst + 0.35
    end
    if iMap["item_greater_crit"] or iMap["item_desolator"] or iMap["item_monkey_king_bar"] or iMap["item_rapier"] then
        raw.physBurst = raw.physBurst + 0.40
    end
    if iMap["item_assault"] or iMap["item_shivas_guard"] or iMap["item_crimson_guard"] then
        raw.highArmor = raw.highArmor + 0.42
    end
    if iMap["item_sheepstick"] or iMap["item_abyssal_blade"] then
        raw.singleTargetUlt = raw.singleTargetUlt + 0.35
    end

    for k, v in pairs(raw) do
        raw[k] = clamp(v, 0.0, 1.0)
    end
    return raw, hNames, iMap
end

--------------------------------------------------------------------------------
-- 2. RIGOROUS MATCH WIN PROBABILITY, SCALING CURVE & GAME CONDITION ESTIMATOR
--------------------------------------------------------------------------------
local function estimateTeamMetrics(team)
    local totalNW, totalLvl, count, lateSum, curPowerSum, hasAegis = 0, 0, 0, 0, 0, false
    local now = math.max(0, getNow())
    local mins = now / 60.0
    local phase = (mins < 12) and "early" or ((mins < 28) and "mid" or ((mins < 45) and "late" or "ultraLate"))

    local isMyTeam = (not GetTeam) or (GetTeam() == team)
    local listKey = isMyTeam and UNIT_LIST_ALLIED_HEROES or UNIT_LIST_ENEMY_HEROES
    if GetUnitList and listKey then
        local units = GetUnitList(listKey) or {}
        for i = 1, #units do
            local u = units[i]
            if u and (not u.IsNull or not u:IsNull()) and U.IsRealHero(u) then
                count = count + 1
                local lvl = (u.GetLevel and u:GetLevel()) or 1
                local nw
                if isMyTeam and u.GetNetWorth then
                    nw = u:GetNetWorth() or (600 + lvl * 650)
                else
                    -- Legal enemy NW estimation (Valve forbids GetNetWorth on non-teammates!)
                    local itemSum = 0
                    if u.GetItemInSlot and GetItemCost and (not u.CanBeSeen or u:CanBeSeen()) then
                        for sl = 0, 5 do
                            local it = u:GetItemInSlot(sl)
                            if it and it.GetName then
                                itemSum = itemSum + (GetItemCost(it:GetName()) or 0)
                            end
                        end
                    end
                    nw = math.max(600 + lvl * 650, itemSum + 800)
                end
                totalNW  = totalNW + nw
                totalLvl = totalLvl + lvl
                if u.FindItemSlot and u:FindItemSlot("item_aegis") >= 0 then
                    hasAegis = true
                end
                local p = HPE.GetHeroProfile(u)
                if p and p.powerCurve then
                    lateSum     = lateSum + (p.powerCurve.late or 0.65) * 0.6 + (p.powerCurve.ultraLate or 0.65) * 0.4
                    curPowerSum = curPowerSum + (p.powerCurve[phase] or 0.65)
                else
                    lateSum     = lateSum + 0.65
                    curPowerSum = curPowerSum + 0.65
                end
            end
        end
    end

    if count == 0 then
        return { nw = 3000, avgLvl = 1, lateScale = 0.65, curPower = 0.65, hasAegis = false, count = 0 }
    end
    return {
        nw        = totalNW,
        avgLvl    = totalLvl / count,
        lateScale = lateSum / count,
        curPower  = curPowerSum / count,
        hasAegis  = hasAegis,
        count     = count,
    }
end

local function countAliveTowers(team)
    if not GetTower then return 9 end
    local ids = {
        TOWER_TOP_1, TOWER_TOP_2, TOWER_TOP_3,
        TOWER_MID_1, TOWER_MID_2, TOWER_MID_3,
        TOWER_BOT_1, TOWER_BOT_2, TOWER_BOT_3,
    }
    local alive = 0
    for i = 1, #ids do
        if ids[i] then
            local t = GetTower(team, ids[i])
            if U.IsValidUnit(t) then alive = alive + 1 end
        end
    end
    return alive
end

local function updateSpikeState(bot, roleSpec)
    local pid = (bot.GetPlayerID and bot:GetPlayerID()) or 0
    local now = getNow()
    local mem = spikeMemory[pid]
    if not mem then
        mem = { owned = {}, spikeUntil = -99, lastSpikeItem = nil }
        spikeMemory[pid] = mem
    end

    local nearSpike = false
    local nextSpikeItem = nil
    local gold = (bot.GetGold and bot:GetGold()) or 0
    local timings = (roleSpec and roleSpec.coreTimings) or {}

    for i = 1, #timings do
        local itemName = timings[i]
        local hasIt = bot.FindItemSlot and bot:FindItemSlot(itemName) >= 0
        if hasIt then
            if not mem.owned[itemName] then
                mem.owned[itemName] = true
                mem.spikeUntil = now + 95.0 -- 95s Power-Spike Window!
                mem.lastSpikeItem = itemName
            end
        elseif not nextSpikeItem then
            nextSpikeItem = itemName
            local cost = (GetItemCost and GetItemCost(itemName)) or 2250
            if cost >= 1800 and gold >= (cost - 650) and gold < cost then
                nearSpike = true
            end
        end
    end

    return {
        nearSpike     = nearSpike,
        nextSpikeItem = nextSpikeItem,
        spikeActive   = now < mem.spikeUntil,
        lastSpikeItem = mem.lastSpikeItem,
    }
end

local function isUltReady(bot)
    if not U.IsValidUnit(bot) or not bot.GetAbilityInSlot then return true end
    for sl = 5, 3, -1 do
        local ab = bot:GetAbilityInSlot(sl)
        if ab and ab.IsUltimate and ab:IsUltimate() then
            if ab.GetLevel and ab:GetLevel() <= 0 then return false end
            if ab.IsPassive and ab:IsPassive() then return true end
            return ab.IsFullyCastable and ab:IsFullyCastable() or false
        end
    end
    return true
end

function HPE.EstimateGameState(bot, posRole)
    if not U.IsValidUnit(bot) then return nil end
    local role = tonumber(posRole) or 2
    role = clamp(math.floor(role), 1, 5)
    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local now = math.max(0, getNow())
    local mins = now / 60.0
    local phase = (mins < 12.0) and "early" or ((mins < 28.0) and "mid" or ((mins < 45.0) and "late" or "ultraLate"))

    local roleSpec, prof = HPE.GetRoleSpec(bot, role)
    local msState = MS.GetState(team)

    local myTeamStats = estimateTeamMetrics(team)
    local enTeamStats = estimateTeamMetrics(enemyTeam)

    local myTowers = countAliveTowers(team)
    local enTowers = countAliveTowers(enemyTeam)
    if myTowers == 0 and enTowers == 0 then
        myTowers = 9
        enTowers = 9
    end
    local towerDiff = myTowers - enTowers
    local alliedTowersLost = math.max(0, 9 - myTowers)

    local nw = (bot.GetNetWorth and bot:GetNetWorth())
        or (600 + ((bot.GetLevel and bot:GetLevel()) or 1) * 580)
    local expGpm = (roleSpec and roleSpec.expectedGPM) or ({ 560, 520, 430, 290, 230 })[role] or 400
    local expectedNW = 600 + expGpm * math.max(1.0, mins)
    local nwRatio = nw / math.max(1.0, expectedNW)
    local nwBucket = (nwRatio < 0.82) and "underfarmed" or ((nwRatio > 1.18) and "snowballing" or "onCurve")

    local teamNwDiff = myTeamStats.nw - enTeamStats.nw
    local avgLvlDiff = myTeamStats.avgLvl - enTeamStats.avgLvl
    local scalingDelta = myTeamStats.lateScale - enTeamStats.lateScale -- >0 = WE outscale late!

    -- Logistic Win Probability Estimator combining NW diff, Level diff, Tower diff, Aegis & phase power
    local nwScale = math.max(4000, 3500 + mins * 550)
    local z = (teamNwDiff / nwScale) * 1.45
        + (avgLvlDiff * 0.24)
        + (towerDiff * 0.22)
        + ((myTeamStats.curPower - enTeamStats.curPower) * 1.10)
        + (myTeamStats.hasAegis and 0.42 or 0)
        - (enTeamStats.hasAegis and 0.42 or 0)
    local winProb = clamp(1.0 / (1.0 + math.exp(-z)), 0.05, 0.95)

    local condition = "EVEN"
    if (msState and msState.posture == "DEFEND_BASE") or alliedTowersLost >= 6 then
        condition = "DEFEND_BASE"
    elseif winProb >= 0.72 or (msState and msState.posture == "DOMINATING") then
        condition = "DOMINATING"
    elseif winProb >= 0.58 then
        condition = "AHEAD"
    elseif winProb < 0.42 or (msState and msState.posture == "BEHIND") then
        condition = "BEHIND"
    end

    local spike = updateSpikeState(bot, roleSpec)
    local powerSpikeNW = (roleSpec and roleSpec.powerSpikeNW) or 9000

    return {
        role             = role,
        phase            = phase,
        mins             = mins,
        nw               = nw,
        expectedNW       = expectedNW,
        nwRatio          = nwRatio,
        nwBucket         = nwBucket,
        isOnline         = nw >= powerSpikeNW or phase == "late" or phase == "ultraLate",
        teamNwDiff       = teamNwDiff,
        avgLvlDiff       = avgLvlDiff,
        towerDiff        = towerDiff,
        alliedTowersLost = alliedTowersLost,
        scalingDelta     = scalingDelta,
        winProb          = winProb,
        condition        = condition,
        hasAegis         = myTeamStats.hasAegis,
        enemyHasAegis    = enTeamStats.hasAegis,
        nearSpike        = spike.nearSpike,
        nextSpikeItem    = spike.nextSpikeItem,
        spikeActive      = spike.spikeActive,
        lastSpikeItem    = spike.lastSpikeItem,
        ultReady         = isUltReady(bot),
        heroPowerNow     = (prof and prof.powerCurve and prof.powerCurve[phase]) or 0.65,
    }
end

--------------------------------------------------------------------------------
-- 3. EXPECTED-VALUE (EV) PER-HERO ACTION DESIRE ESTIMATOR
-- Returns desire deltas in [-0.25 .. +0.25] + hero retreatHpPct + tactical info!
--------------------------------------------------------------------------------
function HPE.EstimateActionDesires(bot, posRole, precomputedState)
    if not U.IsValidUnit(bot) then
        return { farm = 0, gank = 0, push = 0, defend = 0, teamfight = 0, roshan = 0, splitPush = 0, retreatHpPct = 0.15 }
    end

    local pid = (bot.GetPlayerID and bot:GetPlayerID()) or 0
    local now = getNow()
    if not precomputedState and stateCache[pid] and (now - stateCache[pid].t) < 0.45 and stateCache[pid].role == posRole then
        return stateCache[pid].desires, stateCache[pid].state
    end

    local st = precomputedState or HPE.EstimateGameState(bot, posRole)
    local roleSpec, prof = HPE.GetRoleSpec(bot, st.role)
    if not roleSpec or not prof then
        return { farm = 0, gank = 0, push = 0, defend = 0, teamfight = 0, roshan = 0, splitPush = 0, retreatHpPct = 0.15 }, st
    end

    local w = roleSpec.weights or {}
    local phaseMult = (roleSpec.phaseMultipliers and roleSpec.phaseMultipliers[st.phase]) or {}
    local condMult  = (roleSpec.conditionMultipliers and roleSpec.conditionMultipliers[st.condition]) or {}

    local function evalAxis(axis)
        local base = (w[axis] or 0.50) - 0.50 -- centered around 0.50 neutral
        local pAdj = ((phaseMult[axis] or 1.0) - 1.0) * 0.18
        local cAdj = ((condMult[axis] or 1.0) - 1.0) * 0.18
        return base * 0.24 + pAdj + cAdj
    end

    local dFarm      = evalAxis("farm")
    local dGank      = evalAxis("gank")
    local dPush      = evalAxis("push")
    local dDefend    = evalAxis("defend")
    local dTeamfight = evalAxis("teamfight")
    local dRoshan    = evalAxis("roshan")
    local dSplit     = evalAxis("splitPush")

    -- A. Hero Power Curve & Net Worth Calibration
    if st.nwBucket == "underfarmed" then
        if st.role == 1 then
            dFarm = dFarm + 0.10
            dGank = dGank - 0.08
            dPush = dPush - 0.05
        elseif st.role <= 3 then
            dFarm = dFarm + 0.07
            if st.nwRatio < 0.72 and prof.gankStyle ~= "pickoff_hunter" then
                dGank = dGank - 0.06
            end
            dPush = dPush - 0.04
        else
            dDefend = dDefend + 0.04
        end
    elseif st.nwBucket == "snowballing" then
        dTeamfight = dTeamfight + 0.07
        dPush      = dPush + 0.07
        dGank      = dGank + 0.06
        dFarm      = dFarm - 0.05
    end

    -- B. Item-Timing Spike & Near-Spike Gold Discipline (Immortal discipline!)
    if st.nearSpike and st.role <= 3 and st.condition ~= "DEFEND_BASE" then
        -- Within 650g of finishing BKB/Blink/Manta/BFury -> finish item before risky skirmishes!
        dFarm      = dFarm + 0.11
        dGank      = dGank - 0.09
        dTeamfight = dTeamfight - 0.05
    elseif st.spikeActive then
        -- Just completed major spike item -> capitalize on 95s window!
        dTeamfight = dTeamfight + 0.09
        dPush      = dPush + 0.08
        dGank      = dGank + 0.07
        dRoshan    = dRoshan + 0.06
        dFarm      = dFarm - 0.07
    end

    -- C. Ultimate Cooldown Tempo (big-ult heroes farm/split while ult is on CD, fight when ready!)
    if prof.ultDependent then
        if st.ultReady then
            dTeamfight = dTeamfight + 0.08
            dGank      = dGank + 0.06
        else
            dTeamfight = dTeamfight - 0.08
            dGank      = dGank - 0.07
            dFarm      = dFarm + 0.06
        end
    end

    -- D. Team Scaling Urgency (if enemy outscales late, force tempo & pushes NOW; if we outscale, farm safely when behind!)
    if st.scalingDelta < -0.08 and (st.phase == "mid" or st.condition == "AHEAD") then
        dPush      = dPush + 0.06
        dRoshan    = dRoshan + 0.06
        dTeamfight = dTeamfight + 0.04
    elseif st.scalingDelta > 0.08 and st.condition == "BEHIND" and st.role <= 2 then
        dFarm   = dFarm + 0.07
        dDefend = dDefend + 0.05
        dSplit  = dSplit + 0.06
    end

    -- E. Hero Specialty Bonuses (Roshan Slayers, Tower Melters, Waveclear Defenders)
    if prof.roshSlayer and st.mins >= 14 and st.condition ~= "DEFEND_BASE" then
        dRoshan = dRoshan + 0.09
    end
    if prof.towerMelter and (st.condition == "AHEAD" or st.condition == "DOMINATING" or st.hasAegis) then
        dPush = dPush + 0.06
    end
    if prof.waveClear and (st.condition == "BEHIND" or st.condition == "DEFEND_BASE") then
        dDefend = dDefend + 0.07
    end

    -- F. Dynamic Hero Retreat HP Threshold (default 0.15; lower for undying/cheese heroes, higher for glass supports)
    local retreatHp = (roleSpec.retreatHpPct or 0.15)
    if st.condition == "DOMINATING" and st.isOnline then
        retreatHp = math.max(0.10, retreatHp - 0.02)
    elseif st.condition == "BEHIND" and st.role <= 2 then
        retreatHp = math.min(0.24, retreatHp + 0.03)
    end

    local desires = {
        farm         = clamp(dFarm,      -0.22, 0.22),
        gank         = clamp(dGank,      -0.22, 0.22),
        push         = clamp(dPush,      -0.22, 0.22),
        defend       = clamp(dDefend,    -0.22, 0.22),
        teamfight    = clamp(dTeamfight, -0.22, 0.22),
        roshan       = clamp(dRoshan,    -0.22, 0.22),
        splitPush    = clamp(dSplit,     -0.22, 0.22),
        retreatHpPct = retreatHp,
        tactics      = roleSpec.tactics,
        archetype    = prof.archetype,
        condition    = st.condition,
        winProb      = st.winProb,
    }

    stateCache[pid] = { t = now, role = posRole, state = st, desires = desires }
    return desires, st
end

--------------------------------------------------------------------------------
-- 4. ROLE-SPECIFIC & GAME-CONDITION ADAPTIVE ITEMIZATION ENGINE
--------------------------------------------------------------------------------
function HPE.EvaluateHeroItems(bot, posRole, enemyHeroes, enemyItems, precomputedState)
    local recs = {}
    if not U.IsValidUnit(bot) then return recs end

    local st = precomputedState or HPE.EstimateGameState(bot, posRole)
    local roleSpec, prof = HPE.GetRoleSpec(bot, st.role)
    if not roleSpec or not prof then return recs end

    local threats = HPE.EstimateEnemyThreats(bot, enemyHeroes, enemyItems)
    local seen = {}

    local function addRec(itemName, priority, reason)
        if not itemName or itemName == "" or seen[itemName] then return end
        if bot.FindItemSlot and bot:FindItemSlot(itemName) >= 0 then return end
        seen[itemName] = true
        recs[#recs + 1] = { item = itemName, priority = priority, reason = reason }
    end

    -- A. Condition-Specific Core Progression Items (Ahead / Even / Behind + Late)
    local condList = roleSpec.midEven
    local condTag  = "hero_core_even"
    if st.condition == "DOMINATING" or st.condition == "AHEAD" or st.nwBucket == "snowballing" then
        condList = roleSpec.midAhead or roleSpec.midEven
        condTag  = "hero_snowball_ahead"
    elseif st.condition == "BEHIND" or st.condition == "DEFEND_BASE" or st.nwBucket == "underfarmed" then
        condList = roleSpec.midBehind or roleSpec.midEven
        condTag  = "hero_recovery_behind"
    end

    if condList and st.mins >= 6 then
        for i = 1, #condList do
            addRec(condList[i], 88 - (i - 1) * 3, condTag .. "_" .. tostring(prof.key))
        end
    end

    if roleSpec.late and st.mins >= 25 then
        for i = 1, #roleSpec.late do
            addRec(roleSpec.late[i], 84 - (i - 1) * 2, "hero_late_luxury_" .. tostring(prof.key))
        end
    end

    -- B. Hero-Specific Situational Counter Rules (Scored against Live 12-Axis Enemy Threat Vector!)
    local counters = roleSpec.situationalCounters or {}
    local threatMap = {
        vsMagicBurst      = threats.magicBurst,
        vsPhysicalBurst   = threats.physBurst,
        vsEvasion         = threats.evasion,
        vsPassives        = threats.passives,
        vsHealing         = threats.healing,
        vsIllusions       = threats.illusions,
        vsSummons         = threats.summons,
        vsSilences        = threats.silences,
        vsSingleTargetUlt = threats.singleTargetUlt,
        vsHighArmor       = threats.highArmor,
        vsInvis           = threats.invis,
        vsMobility        = threats.mobility,
    }

    for condKey, itemChoice in pairs(counters) do
        local score = threatMap[condKey] or 0
        if score >= 0.35 then
            local prio = math.floor(82 + score * 20)
            if type(itemChoice) == "string" then
                addRec(itemChoice, prio, "hero_counter_" .. condKey)
            elseif type(itemChoice) == "table" then
                for j = 1, #itemChoice do
                    addRec(itemChoice[j], prio - (j - 1) * 4, "hero_counter_" .. condKey)
                end
            end
        end
    end

    table.sort(recs, function(a, b) return a.priority > b.priority end)
    return recs
end

-- Construct a complete ordered purchase list for a hero in a specific role (Pos 1..5)
function HPE.BuildRolePurchaseList(heroNameOrBot, posRole, condition)
    local roleSpec = HPE.GetRoleSpec(heroNameOrBot, posRole)
    if not roleSpec then return nil end

    local list = {}
    local function appendAll(src)
        if not src then return end
        for i = 1, #src do
            list[#list + 1] = src[i]
        end
    end

    appendAll(roleSpec.starting)
    appendAll(roleSpec.early)
    if condition == "AHEAD" or condition == "DOMINATING" then
        appendAll(roleSpec.midAhead or roleSpec.midEven)
    elseif condition == "BEHIND" or condition == "DEFEND_BASE" then
        appendAll(roleSpec.midBehind or roleSpec.midEven)
    else
        appendAll(roleSpec.midEven)
    end
    appendAll(roleSpec.late)
    return list
end

return HPE
