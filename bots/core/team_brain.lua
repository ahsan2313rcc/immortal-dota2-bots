--------------------------------------------------------------------------------
-- ImmortalAI: Shared Team Brain & Immortal Macro Coordinator
-- Maintains a per-team real-time tactical blackboard: enemy threat heatmap,
-- coordinated focus-fire target calling, Roshan/Tormentor/Wisdom/Lotus timing,
-- push/defend lane scoring, Smoke gank coordination, Glyph & Buyback logic.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local U = require(GetScriptDirectory() .. "/core/utils")
local M = require(GetScriptDirectory() .. "/core/map_data")
local R = require(GetScriptDirectory() .. "/core/roles")

local TB = {}

local teamStates = {}

local function createInitialState(team)
    return {
        team = team,
        lastUpdate = -999,
        allyAlive = 5,
        enemyAlive = 5,
        allyTotalLevel = 5,
        enemyTotalLevel = 5,
        allyNetWorth = 3000,
        isAhead = false,
        enemyLastSeen = {},   -- [pid] = { loc=Vector, time=float, alive=bool }
        missingEnemies = 0,
        roshanCall = false,
        roshanDesire = 0.0,
        tormentorCall = false,
        tormentorLastDone = -999,
        wisdomCall = false,
        lotusCall = { [LANE_TOP] = false, [LANE_BOT] = false },
        pushDesires   = { [LANE_TOP] = 0.1, [LANE_MID] = 0.1, [LANE_BOT] = 0.1 },
        defendDesires = { [LANE_TOP] = 0.0, [LANE_MID] = 0.0, [LANE_BOT] = 0.0 },
        farmDesires   = { [LANE_TOP] = 0.2, [LANE_MID] = 0.2, [LANE_BOT] = 0.2 },
        roamTarget = nil,
        roamDesire = 0.0,
        smokeReady = false,
        smokeLeaderPid = nil,
        enemyThreats = nil,
        lastThreatScan = -999,
        aegisCarrierPid = nil,
        roshanDeathCallbackSet = false,
    }
end

function TB.GetState(team)
    team = team or GetTeam()
    if not teamStates[team] then
        teamStates[team] = createInitialState(team)
    end
    local st = teamStates[team]
    local now = GameTime and GameTime() or 0
    if (now - st.lastUpdate) >= C.TEAM_BRAIN_INTERVAL then
        TB.Update(st)
    end
    return st
end

function TB.GetEnemyThreats(team)
    local st = TB.GetState(team)
    local now = GameTime and GameTime() or 0
    if not st.enemyThreats or (now - st.lastThreatScan) > 15.0 then
        st.enemyThreats = R.AnalyzeEnemyThreats(team)
        st.lastThreatScan = now
    end
    return st.enemyThreats
end

--------------------------------------------------------------------------------
-- Periodic Team Blackboard Update
--------------------------------------------------------------------------------
function TB.Update(st)
    local now = GameTime and GameTime() or 0
    local dt = DotaTime and DotaTime() or 0
    st.lastUpdate = now

    local team = st.team
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT

    -- 1. Tally allied team strength, alive count, and Aegis carrier candidate
    local allyAlive, allyLevels, allyNW = 0, 0, 0
    local bestCarryPid, bestCarryNW = nil, -1
    local allyPids = GetTeamPlayers(team) or {}

    for i = 1, #allyPids do
        local pid = allyPids[i]
        if IsHeroAlive(pid) then
            allyAlive = allyAlive + 1
        end
        allyLevels = allyLevels + (GetHeroLevel(pid) or 1)
    end

    for i = 1, 5 do
        local member = GetTeamMember(i)
        if member and U.IsValidUnit(member) then
            local nw = member:GetNetWorth() or 0
            allyNW = allyNW + nw
            local role = R.GetBotRole(member)
            if (role == C.ROLE_CARRY or role == C.ROLE_MID) and nw > bestCarryNW then
                bestCarryNW = nw
                bestCarryPid = member:GetPlayerID()
            end
        end
    end

    st.allyAlive = allyAlive
    st.allyTotalLevel = allyLevels
    st.allyNetWorth = allyNW
    st.aegisCarrierPid = bestCarryPid

    -- 2. Track enemy alive count, levels, and last-seen info (Fog-of-War fair!)
    local enemyPids = GetTeamPlayers(enemyTeam) or {}
    local enemyAlive, enemyLevels, missing = 0, 0, 0

    for i = 1, #enemyPids do
        local pid = enemyPids[i]
        local alive = IsHeroAlive(pid)
        if alive then enemyAlive = enemyAlive + 1 end
        enemyLevels = enemyLevels + (GetHeroLevel(pid) or 1)

        local seenInfo = GetHeroLastSeenInfo(pid)
        local entry = nil
        if seenInfo and seenInfo[1] then
            entry = {
                loc = seenInfo[1].location,
                timeSince = seenInfo[1].time_since_seen or 99,
                alive = alive,
            }
        else
            entry = { loc = nil, timeSince = 99, alive = alive }
        end
        st.enemyLastSeen[pid] = entry
        if alive and entry.timeSince > 4.0 and entry.timeSince < 60.0 then
            missing = missing + 1
        end
    end

    st.enemyAlive = enemyAlive
    st.enemyTotalLevel = enemyLevels
    st.missingEnemies = missing
    st.isAhead = (allyLevels >= enemyLevels + 2) or (allyAlive >= enemyAlive + 2)

    -- 3. Evaluate Lane Push / Defend / Farm Desires
    local lanes = { LANE_TOP, LANE_MID, LANE_BOT }
    local enemyHeroes = GetUnitList and GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    local enemyCreeps = GetUnitList and GetUnitList(UNIT_LIST_ENEMY_CREEPS) or {}

    for li = 1, #lanes do
        local lane = lanes[li]
        local allyTower, tier = M.GetFrontTower(team, lane)
        local enemyTower, eTier = M.GetFrontTower(enemyTeam, lane)
        local allyFront = GetLaneFrontLocation(team, lane, 0)

        -- DEFEND desire: enemies near our tower or ancient
        local defend = 0.0
        if U.IsValidUnit(allyTower) then
            local tLoc = allyTower:GetLocation()
            local nearEnemyHeroes = 0
            local nearEnemyCreeps = 0
            for i = 1, #enemyHeroes do
                local eh = enemyHeroes[i]
                if U.IsValidEnemy(eh) and U.IsRealHero(eh)
                    and U.Dist2D(eh:GetLocation(), tLoc) < 1600 then
                    nearEnemyHeroes = nearEnemyHeroes + 1
                end
            end
            for i = 1, #enemyCreeps do
                local ec = enemyCreeps[i]
                if U.IsValidEnemy(ec) and U.Dist2D(ec:GetLocation(), tLoc) < 1100 then
                    nearEnemyCreeps = nearEnemyCreeps + 1
                end
            end

            if nearEnemyHeroes > 0 then
                defend = 0.35 + nearEnemyHeroes * 0.14
                if tier >= 3 then defend = defend + 0.25 end -- Highground / Ancient!
                if U.GetHealthPct(allyTower) < 0.45 then defend = defend + 0.12 end
            elseif nearEnemyCreeps >= 3 then
                defend = 0.28 + (tier >= 3 and 0.28 or 0.0)
            end
        end
        st.defendDesires[lane] = U.Clamp(defend, 0.0, 0.96)

        -- PUSH desire: stronger after laning phase, when enemy heroes are dead, or lane pushed up
        local push = 0.05
        if dt > 480 then
            local frontAmt = GetLaneFrontAmount(team, lane, true) or 0.5
            local manAdv = allyAlive - enemyAlive
            push = 0.18 + frontAmt * 0.22 + math.max(0, manAdv) * 0.16
            if dt > 900 and st.isAhead then
                push = push + 0.14
            end
            if eTier == 4 then
                -- Enemy ancient exposed!
                push = push + 0.25
            end
            -- Don't suicide push into 5 alive enemies early
            if dt < 900 and enemyAlive >= 5 and allyAlive <= 4 then
                push = push * 0.5
            end
        end
        st.pushDesires[lane] = U.Clamp(push, 0.0, 0.90)

        -- FARM lane desire: safe waves near our side of map
        local frontAmt = GetLaneFrontAmount(team, lane, true) or 0.5
        local farm = 0.25
        if frontAmt < 0.55 then
            farm = 0.55 - frontAmt * 0.35
        else
            farm = 0.20
        end
        st.farmDesires[lane] = U.Clamp(farm, 0.1, 0.75)
    end

    -- 4. Evaluate Roshan Objective (7.41 River Pits)
    local roshKillTime = GetRoshanKillTime and GetRoshanKillTime() or -999
    local roshProbablyAlive = (roshKillTime <= 0) or ((dt - roshKillTime) >= C.ROSHAN_MIN_RESPAWN)
    local roshDesire = 0.0
    if dt >= 960 and roshProbablyAlive and allyAlive >= 3 then
        local avgLevel = allyLevels / 5.0
        local manAdv = allyAlive - enemyAlive
        if avgLevel >= 12 and (manAdv >= 2 or (avgLevel >= 16 and manAdv >= 1) or dt >= 1800) then
            roshDesire = 0.52 + math.max(0, manAdv) * 0.14
            if dt >= 1600 and st.isAhead then
                roshDesire = roshDesire + 0.12
            end
            -- Reduce if our base is actively under siege
            local maxDef = math.max(st.defendDesires[LANE_TOP], st.defendDesires[LANE_MID], st.defendDesires[LANE_BOT])
            if maxDef > 0.75 then
                roshDesire = 0.10
            end
        end
    end
    st.roshanDesire = U.Clamp(roshDesire, 0.0, 0.90)
    st.roshanCall = (st.roshanDesire >= 0.62)

    -- 5. Evaluate Tormentor Objective (Patch 7.41: spawns at 15:00, Day Bot / Night Top)
    local tormentorReady = (dt >= C.TORMENTOR_SPAWN_TIME)
        and ((dt - st.tormentorLastDone) >= C.TORMENTOR_RESPAWN_TIME)
    st.tormentorCall = false
    if tormentorReady and allyAlive >= 4 and not st.roshanCall then
        local tLoc = M.GetTormentorLocation()
        -- Prefer taking Tormentor when it is on our side of the map (or we are way ahead)
        local isOnOurSide = (team == TEAM_RADIANT and tLoc.y < 0) or (team == TEAM_DIRE and tLoc.y > 0)
        if isOnOurSide or (st.isAhead and enemyAlive <= 3) then
            local maxDef = math.max(st.defendDesires[LANE_TOP], st.defendDesires[LANE_MID], st.defendDesires[LANE_BOT])
            if maxDef < 0.65 then
                st.tormentorCall = true
            end
        end
    end

    -- 6. Shrines of Wisdom (every 7:00) & Lotus Pools (every 3:00)
    local wisdomMod = dt % C.WISDOM_SHRINE_INTERVAL
    st.wisdomCall = (dt >= 395) and (wisdomMod >= (C.WISDOM_SHRINE_INTERVAL - 22) or wisdomMod <= 25)

    local lotusMod = dt % C.LOTUS_POOL_INTERVAL
    local lotusActive = (dt >= 165 and dt <= 1200)
        and (lotusMod >= (C.LOTUS_POOL_INTERVAL - 12) or lotusMod <= 15)
    st.lotusCall[LANE_TOP] = lotusActive
    st.lotusCall[LANE_BOT] = lotusActive

    -- 7. Roam / Pickoff Target Selection (isolated enemy hero showing on map)
    local bestRoamTarget = nil
    local bestRoamScore = 0
    if dt >= 240 then
        for i = 1, #enemyHeroes do
            local eh = enemyHeroes[i]
            if U.IsValidEnemy(eh) and U.IsRealHero(eh) then
                local eLoc = eh:GetLocation()
                local nearEnemyAllies = 0
                for j = 1, #enemyHeroes do
                    local other = enemyHeroes[j]
                    if other ~= eh and U.IsValidEnemy(other) and U.IsRealHero(other)
                        and U.Dist2D(eLoc, other:GetLocation()) < 1400 then
                        nearEnemyAllies = nearEnemyAllies + 1
                    end
                end
                if nearEnemyAllies == 0 then
                    local score = 0.45 + (1.0 - U.GetHealthPct(eh)) * 0.30
                    -- Bonus if overextended toward our side of the map
                    local ourFountain = M.GetTeamFountain(team)
                    if U.Dist2D(eLoc, ourFountain) < 9500 then
                        score = score + 0.18
                    end
                    if score > bestRoamScore then
                        bestRoamScore = score
                        bestRoamTarget = eh
                    end
                end
            end
        end
    end
    st.roamTarget = bestRoamTarget
    st.roamDesire = U.Clamp(bestRoamScore, 0.0, 0.85)
end

--------------------------------------------------------------------------------
-- Location Danger / Missing-Hero Heatmap (Fair, FoW-Respecting!)
--------------------------------------------------------------------------------
function TB.GetLocationDanger(team, loc)
    local st = TB.GetState(team)
    local danger = 0.0
    local dt = DotaTime and DotaTime() or 0

    for _, info in pairs(st.enemyLastSeen) do
        if info.alive then
            if info.loc and info.timeSince < 12.0 then
                local dist = U.Dist2D(loc, info.loc)
                -- Enemy could have moved ~360 units/sec since last seen
                local reachable = dist - (info.timeSince * 360)
                if reachable < 900 then
                    danger = danger + 1.0
                elseif reachable < 1800 then
                    danger = danger + 0.5
                end
            elseif info.timeSince >= 12.0 and dt > 300 then
                -- Long missing enemy adds ambient fog danger in enemy territory
                local enemyFountain = M.GetEnemyFountain(team)
                if U.Dist2D(loc, enemyFountain) < 10500 then
                    danger = danger + 0.35
                end
            end
        end
    end

    return danger
end

--------------------------------------------------------------------------------
-- Immortal Coordinated Target Calling
-- All nearby allies focus the same optimal priority target!
--------------------------------------------------------------------------------
function TB.SelectBestTarget(bot, radius)
    radius = math.min(radius or 1400, 1600)
    local enemies = bot:GetNearbyHeroes(radius, true, BOT_MODE_NONE) or {}
    if #enemies == 0 then return nil, 0 end

    local bestTarget = nil
    local bestScore = -9999
    local bLoc = bot:GetLocation()
    local allies = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
            local score = 100
            local hp = e:GetHealth()
            local hpPct = U.GetHealthPct(e)
            local dist = U.Dist2D(bLoc, e:GetLocation())

            -- 1. Finish low-HP / killable targets immediately
            score = score + (1.0 - hpPct) * 85
            if hp < 350 then score = score + 55 end

            -- 2. Interrupt priority channelers (Enigma, CM, Bane, WD, TP)
            if U.IsChannelingPrioritySpell(e) then
                score = score + 95
            end

            -- 3. Focus targets already stunned/rooted or being hit by allies!
            if U.IsDisabled(e) then
                score = score + 40
            end
            for a = 1, #allies do
                local ally = allies[a]
                if ally ~= bot and U.IsValidUnit(ally) then
                    local allyTarget = (ally.IsBot and ally:IsBot()) and ally:GetTarget() or nil
                    if allyTarget == e or ally:GetAttackTarget() == e then
                        score = score + 38
                    end
                end
            end

            -- 4. Prefer squishy high-DPS / support glass cannons over tanky frontline
            local maxHp = e:GetMaxHealth() or 1000
            if maxHp < 1800 then
                score = score + 22
            elseif maxHp > 3500 and hpPct > 0.65 then
                score = score - 25
            end

            -- 5. Penalize targets far away or behind enemy towers early
            score = score - (dist * 0.045)
            if e:IsAttackImmune() then
                score = score - 40
            end

            if score > bestScore then
                bestScore = score
                bestTarget = e
            end
        end
    end

    return bestTarget, bestScore
end

--------------------------------------------------------------------------------
-- Smart Glyph & Buyback Coordination
--------------------------------------------------------------------------------
function TB.TrySmartGlyph(bot)
    if not GetGlyphCooldown or GetGlyphCooldown() > 0 then return false end
    local team = bot:GetTeam()
    local criticalStructures = {
        GetAncient(team),
        GetTower(team, TOWER_BASE_1),
        GetTower(team, TOWER_BASE_2),
        GetTower(team, TOWER_TOP_3),
        GetTower(team, TOWER_MID_3),
        GetTower(team, TOWER_BOT_3),
        GetTower(team, TOWER_TOP_2),
        GetTower(team, TOWER_MID_2),
        GetTower(team, TOWER_BOT_2),
        GetTower(team, TOWER_MID_1),
    }

    local enemyHeroes = GetUnitList and GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    for i = 1, #criticalStructures do
        local s = criticalStructures[i]
        if U.IsValidUnit(s) and U.GetHealthPct(s) < 0.48 and s:TimeSinceDamagedByAnyHero() < 2.5 then
            -- Verify enemies are actively hitting it
            local attackers = 0
            for j = 1, #enemyHeroes do
                if U.IsValidEnemy(enemyHeroes[j])
                    and U.Dist2D(enemyHeroes[j]:GetLocation(), s:GetLocation()) < 1000 then
                    attackers = attackers + 1
                end
            end
            if attackers >= 2 or (i <= 6 and attackers >= 1) then
                bot:ActionImmediate_Glyph()
                return true
            end
        end
    end
    return false
end

function TB.ShouldBuyback(bot)
    if bot:IsAlive() then return false end
    if not bot:HasBuyback() then return false end
    if bot:GetBuybackCooldown() > 0 then return false end
    local respawn = bot:GetRespawnTime() or 0
    if respawn < 22 then return false end
    if DotaTime() < 1500 then return false end -- Never waste buyback before 25 min

    local team = bot:GetTeam()
    local ancient = GetAncient(team)
    local enemyHeroes = GetUnitList and GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}

    -- Check if enemies are attacking T3/Barracks/Ancient!
    local baseThreatCount = 0
    if U.IsValidUnit(ancient) then
        local aLoc = ancient:GetLocation()
        for i = 1, #enemyHeroes do
            local eh = enemyHeroes[i]
            if U.IsValidEnemy(eh) and U.IsRealHero(eh) and U.Dist2D(eh:GetLocation(), aLoc) < 3200 then
                baseThreatCount = baseThreatCount + 1
            end
        end
        if U.GetHealthPct(ancient) < 0.70 and baseThreatCount >= 1 then
            return true
        end
    end

    if baseThreatCount >= 3 then
        local st = TB.GetState(team)
        -- Buy back to defend highground if we can actually contest (at least 2 other allies alive)
        if st.allyAlive >= 2 then
            return true
        end
    end

    return false
end

return TB
