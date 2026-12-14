--------------------------------------------------------------------------------
-- ImmortalAI: Macro Strategy Brain (Playing From Advantage vs From Behind)
-- Computes a live, FoW-legal strategic posture per team every 0.5s:
--   * DOMINATING  : Press map control, convert won fights into Towers/Roshan,
--                   group 5-man for High Ground with Aegis or 2+ enemy deaths.
--   * EVEN        : Play for timings, trade opposite-lane objectives, Roshan
--                   after pickoffs.
--   * BEHIND      : Anti-feed discipline! Avoid dark-map pushes when enemies
--                   are missing, split-push opposite of visible enemy deathballs,
--                   take fights ONLY on high ground or with +2 numbers edge.
--   * DEFEND_BASE : All-hands high-ground defense behind Tier 3 / Barracks.
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
local EI  = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local MS = {}

local teamStates = {}

local ALL_TOWERS = {
    { id = TOWER_TOP_1, w = 1 }, { id = TOWER_MID_1, w = 1 }, { id = TOWER_BOT_1, w = 1 },
    { id = TOWER_TOP_2, w = 2 }, { id = TOWER_MID_2, w = 2 }, { id = TOWER_BOT_2, w = 2 },
    { id = TOWER_TOP_3, w = 3 }, { id = TOWER_MID_3, w = 3 }, { id = TOWER_BOT_3, w = 3 },
    { id = TOWER_BASE_1, w = 3 }, { id = TOWER_BASE_2, w = 3 },
}

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

local function countTeamTowerScore(team)
    if not GetTower then return 18, 9 end
    local score, count = 0, 0
    for i = 1, #ALL_TOWERS do
        local t = GetTower(team, ALL_TOWERS[i].id)
        if U.IsValidUnit(t) then
            score = score + ALL_TOWERS[i].w
            count = count + 1
        end
    end
    return score, count
end

local function countAliveTeamHeroes(team)
    if not GetTeamPlayers then return 5, 0 end
    local pids = GetTeamPlayers(team) or {}
    local alive, totalLvl = 0, 0
    for _, pid in pairs(pids) do
        if IsHeroAlive and IsHeroAlive(pid) then
            alive = alive + 1
        end
        if GetHeroLevel then
            totalLvl = totalLvl + (GetHeroLevel(pid) or 1)
        end
    end
    return alive, totalLvl
end

local function teamHasAegis(team)
    if not GetUnitList or not UNIT_LIST_ALLIED_HEROES then return false end
    local heroes = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
    for i = 1, #heroes do
        local h = heroes[i]
        if U.IsValidUnit(h) and h:GetTeam() == team and h:FindItemSlot("item_aegis") >= 0 then
            return true
        end
    end
    return false
end

local function countEnemiesNearBase(team)
    if not GetAncient or not GetUnitList or not UNIT_LIST_ENEMY_HEROES then return 0 end
    local anc = GetAncient(team)
    if not U.IsValidUnit(anc) then return 0 end
    local aLoc = anc:GetLocation()
    local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    local cnt = 0
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), aLoc) <= 3600 then
            cnt = cnt + 1
        end
    end
    return cnt
end

-- Determine which lane has the best active push / pressure setup
local function pickBestRallyLane(team)
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local lanes = { LANE_MID, LANE_TOP, LANE_BOT }
    local bestLane, bestScore = LANE_MID, -9999

    for i = 1, #lanes do
        local lane = lanes[i]
        local score = 0
        if GetLaneFrontAmount then
            score = score + (GetLaneFrontAmount(team, lane, false) or 0.5) * 40
        end
        -- Prefer lanes where outer towers (T1/T2) are still up to claim easy map control
        local t1 = (lane == LANE_TOP and TOWER_TOP_1) or (lane == LANE_MID and TOWER_MID_1) or TOWER_BOT_1
        local t2 = (lane == LANE_TOP and TOWER_TOP_2) or (lane == LANE_MID and TOWER_MID_2) or TOWER_BOT_2
        if GetTower then
            if U.IsValidUnit(GetTower(enemyTeam, t1)) then score = score + 22
            elseif U.IsValidUnit(GetTower(enemyTeam, t2)) then score = score + 14 end
        end
        if lane == LANE_MID then score = score + 5 end
        if score > bestScore then
            bestScore = score
            bestLane = lane
        end
    end
    return bestLane
end

local TOWER_MELTERS = {
    npc_dota_hero_dragon_knight = 1.6,
    npc_dota_hero_shadow_shaman = 1.8,
    npc_dota_hero_death_prophet = 1.8,
    npc_dota_hero_leshrac       = 1.7,
    npc_dota_hero_pugna         = 1.7,
    npc_dota_hero_jakiro        = 1.5,
    npc_dota_hero_lycan         = 1.7,
    npc_dota_hero_furion        = 1.6,
    npc_dota_hero_luna          = 1.5,
    npc_dota_hero_terrorblade   = 1.6,
    npc_dota_hero_tiny          = 1.5,
    npc_dota_hero_clinkz        = 1.5,
    npc_dota_hero_drow_ranger   = 1.5,
    npc_dota_hero_sniper        = 1.4,
    npc_dota_hero_troll_warlord = 1.5,
    npc_dota_hero_broodmother   = 1.6,
    npc_dota_hero_beastmaster   = 1.4,
    npc_dota_hero_visage        = 1.4,
    npc_dota_hero_chen          = 1.4,
    npc_dota_hero_razor         = 1.3,
    npc_dota_hero_chaos_knight  = 1.4,
    npc_dota_hero_lone_druid    = 1.7,
    npc_dota_hero_alchemist     = 1.3,
    npc_dota_hero_huskar        = 1.3,
}

local function computeUnitTowerPower(u)
    if not U.IsValidUnit(u) or not U.IsRealHero(u) then return 0 end
    local name = u:GetUnitName() or ""
    local power = TOWER_MELTERS[name] or 0.70
    local dmg = (u.GetAttackDamage and u:GetAttackDamage()) or 65
    if dmg >= 130 then power = power + 0.35
    elseif dmg >= 95 then power = power + 0.18 end
    if u.FindItemSlot then
        if u:FindItemSlot("item_desolator") >= 0 then power = power + 0.65 end
        if u:FindItemSlot("item_meteor_hammer") >= 0 then power = power + 0.65 end
        if u:FindItemSlot("item_assault") >= 0 then power = power + 0.45 end
    end
    return power
end

-- Evaluates whether our team should gang up on an outer Tier 1 / Tier 2 tower
-- ONLY when paired with an allied Siege Creep (Catapult) OR strong tower-melting damage!
function MS.EvaluateSiegePushWindow(team, posture, aliveAllies, aliveEnemies, enemiesAtBase)
    local none = { active = false, lane = nil, tower = nil, tier = 0, hasSiegeCreep = false, towerPower = 0, reason = "no_siege_window" }
    local now = getNow()
    -- Outer tower economy pushes: 4:45 .. 28:00, not when base is threatened or behind!
    if now < 285 or now > 1680 then return none end
    if posture == "DEFEND_BASE" or posture == "BEHIND" or (enemiesAtBase or 0) >= 1 then return none end
    if (aliveAllies or 5) < 3 then return none end

    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local allies = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    local enemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
    local allyCreeps = U.GetCachedUnitList(UNIT_LIST_ALLIED_CREEPS)

    local lanes = {
        { lane = LANE_TOP, t1 = TOWER_TOP_1, t2 = TOWER_TOP_2 },
        { lane = LANE_MID, t1 = TOWER_MID_1, t2 = TOWER_MID_2 },
        { lane = LANE_BOT, t1 = TOWER_BOT_1, t2 = TOWER_BOT_2 },
    }

    local best = nil
    local bestScore = -1e9

    for i = 1, #lanes do
        local info = lanes[i]
        local t = GetTower and GetTower(enemyTeam, info.t1) or nil
        local tier = 1
        if not U.IsValidUnit(t) then
            t = GetTower and GetTower(enemyTeam, info.t2) or nil
            tier = 2
        end
        if U.IsValidUnit(t) then
            local tLoc = t:GetLocation()
            local tHpPct = U.GetHealthPct(t)

            local hasSiegeCreep = false
            local allyCreepsNear = 0
            for ci = 1, #allyCreeps do
                local c = allyCreeps[ci]
                if U.IsValidUnit(c) and c:GetTeam() == team then
                    local d = U.Dist2D(c:GetLocation(), tLoc)
                    if d <= 2200 then
                        allyCreepsNear = allyCreepsNear + 1
                        if string.find(string.lower(c:GetUnitName() or ""), "siege") then
                            hasSiegeCreep = true
                        end
                    end
                end
            end

            local towerPower = 0
            local readyAllies = 0
            for ai = 1, #allies do
                local a = allies[ai]
                if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team and U.GetHealthPct(a) >= 0.50 then
                    local d = U.Dist2D(a:GetLocation(), tLoc)
                    if d <= 3400 then
                        readyAllies = readyAllies + 1
                        towerPower = towerPower + computeUnitTowerPower(a)
                    end
                end
            end

            local defenders = 0
            for ei = 1, #enemies do
                local e = enemies[ei]
                if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), tLoc) <= 1800 then
                    defenders = defenders + 1
                end
            end

            local qualifies = false
            local reason = "no_siege_window"
            if readyAllies >= 2 and (readyAllies >= defenders or posture == "DOMINATING") then
                if hasSiegeCreep and towerPower >= 1.9 then
                    qualifies = true
                    reason = "siege_creep_tower_push"
                elseif tHpPct < 0.48 and towerPower >= 1.8 then
                    qualifies = true
                    reason = "finish_low_outer_tower"
                elseif towerPower >= 3.2 and allyCreepsNear >= 2 then
                    qualifies = true
                    reason = "high_tower_damage_group_push"
                end
            end

            if qualifies then
                local sc = towerPower * 25 + readyAllies * 20 + (1.0 - tHpPct) * 60 - defenders * 22
                if hasSiegeCreep then sc = sc + 45 end
                if tier == 1 then sc = sc + 20 end
                if info.lane == LANE_MID then sc = sc + 12 end
                if sc > bestScore then
                    bestScore = sc
                    best = {
                        active        = true,
                        lane          = info.lane,
                        tower         = t,
                        towerLoc      = tLoc,
                        tier          = tier,
                        hasSiegeCreep = hasSiegeCreep,
                        towerPower    = towerPower,
                        readyAllies   = readyAllies,
                        reason        = reason,
                    }
                end
            end
        end
    end

    return best or none
end

--------------------------------------------------------------------------------
-- Coordinated Map-Expansion Tower Push (Mid T1 -> Enemy Safelane T1 -> T2)
-- Groups 3-5 teammates onto ONE outer enemy tower to unlock enemy jungle farm
-- & control Roshan/river territory instead of splitting 1-1-1!
--------------------------------------------------------------------------------
function MS.EvaluateMapExpansionPush(team, posture, aliveAllies, aliveEnemies, enemiesAtBase)
    local none = { active = false, lane = nil, tower = nil, tier = 0, reason = "no_expansion_window" }
    local now = getNow()
    if now < 480 or (enemiesAtBase or 0) >= 1 then return none end
    if posture == "DEFEND_BASE" or posture == "BEHIND" then return none end
    if (aliveAllies or 5) < 4 or (aliveAllies or 5) < (aliveEnemies or 5) then return none end

    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local enemySafeLane = (team == TEAM_RADIANT) and LANE_TOP or LANE_BOT
    local allies = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    local enemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)

    local lanes = {
        { lane = LANE_MID, t1 = TOWER_MID_1, t2 = TOWER_MID_2 },
        { lane = LANE_TOP, t1 = TOWER_TOP_1, t2 = TOWER_TOP_2 },
        { lane = LANE_BOT, t1 = TOWER_BOT_1, t2 = TOWER_BOT_2 },
    }

    local best, bestScore = nil, -1e9
    for i = 1, #lanes do
        local info = lanes[i]
        local t = GetTower and GetTower(enemyTeam, info.t1) or nil
        local tier = 1
        if not U.IsValidUnit(t) and now >= 810 then
            t = GetTower and GetTower(enemyTeam, info.t2) or nil
            tier = 2
        end
        if U.IsValidUnit(t) then
            local tLoc = t:GetLocation()
            local tHpPct = U.GetHealthPct(t)

            local convergingAllies = 0
            local towerPower = 0
            for ai = 1, #allies do
                local a = allies[ai]
                if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team and U.GetHealthPct(a) >= 0.55 then
                    local d = U.Dist2D(a:GetLocation(), tLoc)
                    if d <= 4800 then
                        convergingAllies = convergingAllies + 1
                        towerPower = towerPower + computeUnitTowerPower(a)
                    end
                end
            end

            local defenders = 0
            for ei = 1, #enemies do
                local e = enemies[ei]
                if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), tLoc) <= 2200 then
                    defenders = defenders + 1
                end
            end

            local hasManpower = (convergingAllies >= 3 and towerPower >= 2.4)
                or (convergingAllies >= 2 and (aliveAllies > aliveEnemies or posture == "DOMINATING") and towerPower >= 2.0)
            local favorableNumbers = (convergingAllies >= defenders) or (posture == "DOMINATING") or (aliveAllies > aliveEnemies)

            if hasManpower and favorableNumbers then
                local sc = towerPower * 18 + convergingAllies * 22 + (1.0 - tHpPct) * 55 - defenders * 18
                if tier == 1 then
                    sc = sc + 30 -- Outer T1s unlock map & economy first!
                    if info.lane == LANE_MID then sc = sc + 35 end          -- Mid T1 opens whole river & Roshan!
                    if info.lane == enemySafeLane then sc = sc + 28 end     -- Enemy Safelane T1 opens enemy main jungle!
                else
                    sc = sc + 16
                    if info.lane == LANE_MID then sc = sc + 18 end
                    if info.lane == enemySafeLane then sc = sc + 14 end
                end
                if sc > bestScore then
                    bestScore = sc
                    best = {
                        active           = true,
                        lane             = info.lane,
                        tower            = t,
                        towerLoc         = tLoc,
                        tier             = tier,
                        convergingAllies = convergingAllies,
                        towerPower       = towerPower,
                        reason           = (tier == 1) and "map_expansion_t1_push" or "map_expansion_t2_push",
                    }
                end
            end
        end
    end

    return best or none
end

--------------------------------------------------------------------------------
-- Public API: Evaluate Live Team Macro Strategy State
--------------------------------------------------------------------------------
function MS.ResetForTest()
    teamStates = {}
    if U.ResetCacheForTest then U.ResetCacheForTest() end
end

function MS.GetState(team, forceRefresh)
    local now = getNow()
    local st = teamStates[team]
    if st and not forceRefresh and (now - st.updatedAt) < 0.45 then
        return st
    end

    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local allyTowerScore, allyTowers   = countTeamTowerScore(team)
    local enemyTowerScore, enemyTowers = countTeamTowerScore(enemyTeam)
    local aliveAllies, allyLvl         = countAliveTeamHeroes(team)
    local aliveEnemies, enemyLvl       = countAliveTeamHeroes(enemyTeam)
    local hasAegis                     = teamHasAegis(team)
    local enemiesAtBase                = countEnemiesNearBase(team)

    -- Compute normalized advantage score in [-1.0, +1.0]
    local towerDiff = (allyTowerScore - enemyTowerScore) / 24.0
    local lvlDiff   = (allyLvl - enemyLvl) / math.max(15.0, (allyLvl + enemyLvl) * 0.5)
    local numDiff   = (aliveAllies - aliveEnemies) * 0.08
    local aegisDiff = hasAegis and 0.14 or 0.0
    local advantage = math.max(-1.0, math.min(1.0, towerDiff * 0.45 + lvlDiff * 0.40 + numDiff + aegisDiff))

    -- Classify Strategic Posture
    local posture = "EVEN"
    if enemiesAtBase >= 2 or advantage <= -0.28 then
        posture = "DEFEND_BASE"
    elseif advantage <= -0.12 then
        posture = "BEHIND"
    elseif advantage >= 0.15 or (aliveAllies - aliveEnemies >= 2 and aliveAllies >= 3) or hasAegis then
        posture = "DOMINATING"
    end

    -- High-Ground Siege Safety Check: only commit onto enemy T3 if Aegis, 2+ enemies dead, or overwhelming lead!
    local canSiegeHighGround = hasAegis
        or (aliveEnemies <= 3 and aliveAllies >= 4)
        or (advantage >= 0.30 and aliveAllies >= 4)

    -- Count visible enemies to know if the map is dark (dangerous when behind!)
    local visibleEnemies = 0
    if UNIT_LIST_ENEMY_HEROES then
        local eList = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
        for i = 1, #eList do
            if U.IsValidEnemy(eList[i]) and U.IsRealHero(eList[i]) then
                visibleEnemies = visibleEnemies + 1
            end
        end
    end
    local missingAliveEnemies = math.max(0, aliveEnemies - visibleEnemies)
    local enemyUlts = EI.CountEnemyTeamfightUlts(team)

    -- Unified Post-Fight 5-Man Objective Call (prevents team splitting 2 push / 1 rosh / 2 jungle!)
    local postFightCall = "none"
    if (aliveAllies - aliveEnemies) >= 3 and aliveAllies >= 3 and enemiesAtBase == 0 then
        local roshKill = (GetRoshanKillTime and GetRoshanKillTime()) or 0
        local roshAlive = (roshKill == 0) or ((now - roshKill) >= 660)
        if now >= 960 and roshAlive and (not hasAegis) and enemyTowers >= 3 then
            postFightCall = "roshan"
        else
            postFightCall = "push"
        end
    end

    local siegePush     = MS.EvaluateSiegePushWindow(team, posture, aliveAllies, aliveEnemies, enemiesAtBase)
    local expansionPush = MS.EvaluateMapExpansionPush(team, posture, aliveAllies, aliveEnemies, enemiesAtBase)

    st = {
        updatedAt           = now,
        team                = team,
        posture             = posture,            -- "DOMINATING" | "EVEN" | "BEHIND" | "DEFEND_BASE"
        advantage           = advantage,          -- [-1.0 .. +1.0]
        aliveAllies         = aliveAllies,
        aliveEnemies        = aliveEnemies,
        missingAliveEnemies = missingAliveEnemies,
        allyTowers          = allyTowers,
        enemyTowers         = enemyTowers,
        hasAegis            = hasAegis,
        enemiesAtBase       = enemiesAtBase,
        canSiegeHighGround  = canSiegeHighGround,
        enemyUltsDown       = enemyUlts.down,
        enemyUltsReady      = enemyUlts.ready,
        postFightCall       = postFightCall,
        siegePush           = siegePush,
        expansionPush       = expansionPush,
        rallyLane           = (siegePush and siegePush.active and siegePush.lane)
            or (expansionPush and expansionPush.active and expansionPush.lane)
            or pickBestRallyLane(team),
    }
    teamStates[team] = st
    return st
end

--------------------------------------------------------------------------------
-- Public API: Adjust Push Desire Based on Advantage vs Behind Strategy
--------------------------------------------------------------------------------
function MS.AdjustPushDesire(bot, lane, baseDesire, posRole)
    if not U.IsValidUnit(bot) then return baseDesire or 0 end
    local team = bot:GetTeam()
    local st = MS.GetState(team)
    local timing = HMP.UpdateAndGetTimingState(bot)
    local d = baseDesire or 0

    -- Never push lanes while our own base is under siege!
    if st.posture == "DEFEND_BASE" and st.enemiesAtBase >= 2 then
        return math.min(d, 0.12)
    end

    -- Yield Push to Attack/Teamfight (0.86-0.96) when enemy heroes actively contest our push!
    -- Bots KILL the defending enemies first, then melt the tower cleanly instead of dying hitting creeps!
    local closeEnemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    if #closeEnemies >= 1 and st.postFightCall ~= "push" then
        return math.min(d, 0.48)
    end

    -- Unified Post-Fight 5-Man Push Call: all 5 push rallyLane together when enemies are wiped!
    if st.postFightCall == "push" and lane == st.rallyLane then
        return math.min(0.88, math.max(d + 0.16, 0.84))
    elseif st.postFightCall == "roshan" then
        -- Don't split-push while team is rallying Roshan!
        d = math.min(d, 0.45)
    end

    -- Coordinated Early/Mid Tower Economy Push (paired with Siege Creep OR high tower damage!)
    if st.siegePush and st.siegePush.active then
        if lane == st.siegePush.lane and U.GetHealthPct(bot) >= 0.50 then
            local distT = st.siegePush.towerLoc and U.Dist2D(bot:GetLocation(), st.siegePush.towerLoc) or 9999
            if distT <= 4200 then
                local boost = st.siegePush.hasSiegeCreep and 0.82 or 0.78
                return math.min(0.84, math.max(d + 0.14, boost))
            end
        elseif lane ~= st.siegePush.lane then
            -- Keep teammates grouped on the chosen siege lane instead of splitting 1-1-1!
            d = math.max(0.0, d - 0.10)
        end
    end

    -- Coordinated Map-Expansion Tower Push (Mid T1 -> Enemy Safelane T1 -> T2)
    -- Groups teammates onto ONE outer tower to unlock enemy jungle territory for farming!
    if st.expansionPush and st.expansionPush.active and (not timing.holdForTiming) then
        if lane == st.expansionPush.lane and U.GetHealthPct(bot) >= 0.55 then
            local distT = st.expansionPush.towerLoc and U.Dist2D(bot:GetLocation(), st.expansionPush.towerLoc) or 9999
            if distT <= 5200 then
                local boost = (st.expansionPush.tier == 1) and 0.78 or 0.75
                if st.posture == "DOMINATING" or timing.teamSpikeActive then boost = boost + 0.04 end
                return math.min(0.83, math.max(d + 0.14, boost))
            end
        elseif lane ~= st.expansionPush.lane then
            -- Collapse teammates onto the single expansion objective instead of splitting!
            d = math.max(0.0, d - 0.12)
        end
    end

    -- Check if pushing this lane is a High-Ground (Tier 3) siege
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local t2Id = (lane == LANE_TOP and TOWER_TOP_2) or (lane == LANE_MID and TOWER_MID_2) or TOWER_BOT_2
    local t2Alive = GetTower and U.IsValidUnit(GetTower(enemyTeam, t2Id)) or false
    local isHighGroundSiege = not t2Alive

    -- Item-Timing Discipline: if within 650g of a major spike item and enemies aren't wiped,
    -- finish the item safely instead of forcing a risky mid-game push!
    if timing.holdForTiming and (st.aliveAllies - st.aliveEnemies) < 2 and not st.hasAegis then
        d = math.min(d, 0.32)
    end

    -- Active 90s Item-Timing Power Spike (e.g. Carry BKB / Offlane Blink / Desolator):
    -- Force the rally lane to convert our power spike into Towers & map control!
    if timing.teamSpikeActive and lane == st.rallyLane then
        if (not isHighGroundSiege) or st.canSiegeHighGround then
            d = math.max(d, 0.72) + 0.08 * timing.spikeWeight
        end
    end

    -- Enemy Cooldown Window: when >=2 enemy big teamfight ults (Black Hole/Ravage/RP/Chrono/Bex)
    -- are on cooldown, press objectives aggressively!
    if (st.enemyUltsDown or 0) >= 2 and lane == st.rallyLane then
        if (not isHighGroundSiege) or st.canSiegeHighGround then
            d = d + 0.11
        end
    elseif (st.enemyUltsReady or 0) >= 3 and st.posture == "BEHIND" then
        d = d - 0.08
    end

    if st.posture == "DOMINATING" then
        -- Playing From Advantage: Press the rally lane & convert won fights into objectives!
        if isHighGroundSiege and not st.canSiegeHighGround then
            -- Discipline when ahead: don't throw our lead diving Tier 3 without Aegis or picks!
            return math.min(d, 0.35)
        end
        if lane == st.rallyLane then
            d = d + 0.16
            if st.aliveAllies - st.aliveEnemies >= 2 then
                d = d + 0.14 -- Enemy team wiped -> immediately take towers/rax!
            end
        end
    elseif st.posture == "BEHIND" then
        -- Playing From Behind:
        -- 1. If 3+ enemies are missing in fog, DO NOT overextend pushing deep!
        if st.missingAliveEnemies >= 3 then
            local frontAmt = GetLaneFrontAmount and GetLaneFrontAmount(team, lane, false) or 0.5
            if frontAmt > 0.55 then
                return math.min(d, 0.18) -- Unsafe dark-map push -> farm safely / stay near base
            end
        else
            -- 2. Enemies ARE visible across the map -> safe opposite-lane split-push to relieve pressure!
            local enemiesInThisLane = 0
            if GetUnitList and UNIT_LIST_ENEMY_HEROES and GetLaneFrontLocation then
                local fLoc = GetLaneFrontLocation(team, lane, 0)
                if fLoc then
                    local eList = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
                    for i = 1, #eList do
                        if U.IsValidEnemy(eList[i]) and U.Dist2D(eList[i]:GetLocation(), fLoc) < 2200 then
                            enemiesInThisLane = enemiesInThisLane + 1
                        end
                    end
                end
            end
            if enemiesInThisLane == 0 and st.aliveEnemies >= 3 and st.missingAliveEnemies <= 1 then
                -- Safe split-push while enemy deathball shows elsewhere!
                d = math.max(d, 0.62)
            end
        end
    end

    -- Dynamic Role / Game Position / Net Worth / Time scaling for Push
    local okCMM, CMM = pcall(require, GetScriptDirectory() .. "/ImmortalAI/combat_modes")
    if okCMM and CMM and CMM.GetDynamicDesireMod then
        local dynMod = CMM.GetDynamicDesireMod(bot, posRole, "push")
        d = d + dynMod * 0.40
    end

    return math.max(0.0, math.min(0.90, d))
end

return MS
