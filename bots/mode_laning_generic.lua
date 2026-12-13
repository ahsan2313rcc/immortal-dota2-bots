--------------------------------------------------------------------------------
-- ImmortalAI: Immortal-Grade Laning Mode (`mode_laning_generic.lua`)
-- Features:
--  * Frame-accurate projectile + swing-time last-hitting & denying
--  * Ranged creep prioritization & Pos 4/5 core CS respect
--  * Creep aggro manipulation (pulling enemy melee creeps back every 3s)
--  * Instant tower aggro shedding (A-clicking allied creep)
--  * Linear skillshot & AoE danger zone sidestepping
--  * Support camp stacking (:53-:55) & safe-lane pulling
--  * Disciplined hero harass when not drawing creep aggro
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local R  = require(GetScriptDirectory() .. "/core/roles")

local lastAggroPull = {}
local activeStackCamp = {}

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end

    local dt = DotaTime()
    local role = R.GetBotRole(bot)
    local lvl = bot:GetLevel() or 1

    -- Pre-game & early laning phase (0:00 - 10:00)
    if dt < 480 then
        return C.DESIRE_MODERATE + 0.08 -- 0.58: baseline above farm, below retreat/kill/rune
    elseif dt < 720 then
        -- Cores stay laning until ~10-12 min or level 8; Pos 4 starts roaming earlier
        if role == C.ROLE_ROAM then
            return C.DESIRE_LOW + 0.12
        end
        return (lvl < 8) and 0.48 or 0.34
    elseif dt < 960 then
        return 0.22
    end
    return C.DESIRE_VERYLOW
end

-- Shed enemy tower aggro immediately if a friendly creep is inside tower range
local function tryDropTowerAggro(bot, allyCreeps, enemyTowers)
    if #enemyTowers == 0 then return false end
    local tower = enemyTowers[1]
    if not U.IsValidUnit(tower) then return false end
    local tLoc = tower:GetLocation()
    if U.Dist2D(bot:GetLocation(), tLoc) > C.TOWER_ATTACK_RANGE then
        return false
    end

    if bot:TimeSinceDamagedByTower() < 1.8 or tower:GetAttackTarget() == bot then
        local closestCreep, bestDist = nil, 99999
        for i = 1, #allyCreeps do
            local ac = allyCreeps[i]
            if U.IsValidUnit(ac) then
                local d = U.Dist2D(ac:GetLocation(), tLoc)
                if d < C.TOWER_ATTACK_RANGE and d < bestDist then
                    bestDist = d
                    closestCreep = ac
                end
            end
        end
        if closestCreep then
            bot:Action_AttackUnit(closestCreep, true)
            return true
        else
            -- No friendly creeps under tower: step out immediately!
            bot:Action_MoveToLocation(U.PointAwayFrom(bot:GetLocation(), tLoc, 450))
            return true
        end
    end
    return false
end

-- Support Camp Stacking (:52 - :56)
local function trySupportStacking(bot, role)
    if role ~= C.ROLE_ROAM and role ~= C.ROLE_SUPPORT then return false end
    local dt = DotaTime()
    if dt < 110 or dt > 720 then return false end

    local sec = dt % 60
    if sec < 44 or sec > 59 then
        activeStackCamp[bot:GetPlayerID()] = nil
        return false
    end

    local bLoc = bot:GetLocation()
    local pid = bot:GetPlayerID()
    local camp = activeStackCamp[pid]
    if not camp then
        local camps = M.GetNeutralCamps()
        local bestDist = 1400
        for i = 1, #camps do
            local d = U.Dist2D(bLoc, camps[i].location)
            if d < bestDist then
                bestDist = d
                camp = camps[i]
            end
        end
        activeStackCamp[pid] = camp
    end
    if not camp then return false end

    local dist = U.Dist2D(bLoc, camp.location)
    if sec >= 53 and sec <= 56 then
        local neutrals = bot:GetNearbyNeutralCreeps(850) or {}
        if #neutrals > 0 then
            if dist <= (bot:GetAttackRange() + 100) and bot:TimeSinceDamagedByCreep() > 2.0 then
                bot:Action_AttackUnit(neutrals[1], true)
            else
                bot:Action_MoveToLocation(camp.pullTarget)
            end
            return true
        end
    elseif sec > 56 then
        bot:Action_MoveToLocation(camp.pullTarget)
        return true
    elseif sec >= 44 and dist > 450 then
        bot:Action_MoveToLocation(U.PointTowards(camp.location, camp.pullTarget, 320))
        return true
    end
    return false
end

-- Find optimal Last-Hit or Deny using projectile + swing-time HP prediction!
local function findLastHitOrDeny(bot, role, enemyCreeps, allyCreeps, enemyTowers, enemyHeroes)
    local isSupportWithCore = false
    if role == C.ROLE_ROAM or role == C.ROLE_SUPPORT then
        local allies = bot:GetNearbyHeroes(1100, false, BOT_MODE_NONE) or {}
        for i = 1, #allies do
            if allies[i] ~= bot and U.IsRealHero(allies[i]) and R.IsCore(allies[i]) then
                isSupportWithCore = true
                break
            end
        end
    end

    local bestLastHit, bestLHScore = nil, -999
    local bestPrepCreep = nil

    -- 1. Evaluate Enemy Creeps for Last-Hitting (Cores always; Supports only if no core nearby or ranged creep uncontested)
    if not isSupportWithCore then
        for i = 1, #enemyCreeps do
            local ec = enemyCreeps[i]
            if U.IsValidEnemy(ec) then
                local dmg = U.EstimatePhysicalDamage(bot, ec)
                local tth = U.GetTimeToHit(bot, ec)
                local predHP = U.PredictUnitHealth(ec, tth + C.LAST_HIT_SAFETY_MARGIN, allyCreeps, enemyCreeps, enemyTowers)

                if predHP <= dmg and predHP > -dmg * 0.6 then
                    local score = 100 - predHP
                    -- Immortal priority: Ranged Creep > Siege Creep > Melee Creep
                    if U.IsRanged(ec) then score = score + 65 end
                    if string.find(ec:GetUnitName() or "", "siege") then score = score + 45 end
                    score = score - GetUnitToUnitDistance(bot, ec) * 0.04
                    if score > bestLHScore then
                        bestLHScore = score
                        bestLastHit = ec
                    end
                elseif predHP <= dmg * 2.1 and not bestPrepCreep then
                    bestPrepCreep = ec
                end
            end
        end
    end

    if bestLastHit then
        return "lasthit", bestLastHit
    end

    -- 2. Evaluate Friendly Creeps for Denying (ALL roles deny; supports excel at it!)
    local bestDeny, bestDenyScore = nil, -999
    for i = 1, #allyCreeps do
        local ac = allyCreeps[i]
        if U.IsValidUnit(ac) and U.GetHealthPct(ac) < C.DENY_THRESHOLD_PCT then
            local dmg = U.EstimatePhysicalDamage(bot, ac)
            local tth = U.GetTimeToHit(bot, ac)
            local predHP = U.PredictUnitHealth(ac, tth + C.LAST_HIT_SAFETY_MARGIN, allyCreeps, enemyCreeps, enemyTowers)
            if predHP <= dmg * 1.05 and predHP > -dmg * 0.5 then
                local score = 90 - predHP
                if U.IsRanged(ac) then score = score + 70 end
                if score > bestDenyScore then
                    bestDenyScore = score
                    bestDeny = ac
                end
            end
        end
    end

    if bestDeny then
        return "deny", bestDeny
    end

    -- 3. Prep-positioning near a creep that will soon be last-hittable
    if bestPrepCreep then
        return "prep", bestPrepCreep
    end

    return nil, nil
end

-- Immortal Creep Aggro Manipulation: melee core pulls enemy melee creeps toward
-- own ranged creep when enemy hero is harassing and lane equilibrium is unsafe
local function tryCreepAggroPull(bot, enemyHeroes, enemyCreeps)
    if U.IsRanged(bot) or #enemyHeroes == 0 or #enemyCreeps < 2 then
        return false
    end
    local pid = bot:GetPlayerID()
    local now = GameTime()
    if lastAggroPull[pid] and (now - lastAggroPull[pid]) < (C.CREEP_AGGRO_COOLDOWN + 2.5) then
        return false
    end

    -- Only pull aggro if enemy melee creeps are within 480 units and an enemy hero is visible
    local nearCreep = false
    for i = 1, #enemyCreeps do
        if U.IsValidEnemy(enemyCreeps[i]) and GetUnitToUnitDistance(bot, enemyCreeps[i]) <= 480 then
            nearCreep = true
            break
        end
    end
    if not nearCreep then return false end

    local eh = enemyHeroes[1]
    if U.IsValidEnemy(eh) and GetUnitToUnitDistance(bot, eh) <= 1200 then
        lastAggroPull[pid] = now
        -- Issue attack order on enemy hero to draw creep aggro, then immediately step back
        bot:Action_AttackUnit(eh, true)
        return true
    end
    return false
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local team = bot:GetTeam()
    local role = R.GetBotRole(bot)
    local lane = bot:GetAssignedLane()
    if not lane or lane == LANE_NONE or lane == 0 then
        lane = R.GetRoleLane(team, role)
    end
    local bLoc = bot:GetLocation()

    -- 1. Sidestep incoming linear skillshots / AoE danger zones immediately!
    local linThreat = U.FindLinearProjectileThreat(bot)
    if linThreat and linThreat.dodgeLoc then
        bot:Action_MoveToLocation(linThreat.dodgeLoc)
        return
    end
    local inDanger, zone = U.IsLocationInDangerZone(bLoc)
    if inDanger and zone then
        bot:Action_MoveToLocation(U.PointAwayFrom(bLoc, zone.location, zone.radius + 200))
        return
    end

    local enemyHeroes = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local enemyCreeps = bot:GetNearbyLaneCreeps(1350, true) or {}
    local allyCreeps  = bot:GetNearbyLaneCreeps(1350, false) or {}
    local enemyTowers = bot:GetNearbyTowers(1100, true) or {}

    -- 2. Drop enemy tower aggro immediately
    if tryDropTowerAggro(bot, allyCreeps, enemyTowers) then
        return
    end

    -- 3. Pre-game: walk to assigned lane Tier 1 / rune staging position
    if DotaTime() < 0 then
        local frontTower = M.GetFrontTower(team, lane)
        local targetLoc = U.IsValidUnit(frontTower)
            and U.PointTowards(frontTower:GetLocation(), Vector(0, 0, 128), 350)
            or M.GetSafeLaneFront(team, lane, -300)
        if targetLoc then
            bot:Action_MoveToLocation(targetLoc)
        end
        return
    end

    -- 4. Support Stacking (:53-:55)
    if trySupportStacking(bot, role) then
        return
    end

    -- 5. Frame-Accurate Last-Hitting & Denying
    local actionType, creepTarget = findLastHitOrDeny(bot, role, enemyCreeps, allyCreeps, enemyTowers, enemyHeroes)
    if (actionType == "lasthit" or actionType == "deny") and U.IsValidUnit(creepTarget) then
        -- Safety check: don't step deep under enemy tower for a single melee creep
        if not U.IsUnderEnemyTower(bot, creepTarget:GetLocation()) or #allyCreeps >= 2 then
            bot:Action_AttackUnit(creepTarget, true)
            return
        end
    end

    -- 6. Disciplined Harass: poke enemy hero when we won't eat a full creep wave!
    if #enemyHeroes >= 1 and U.GetHealthPct(bot) > 0.50 then
        local eh = enemyHeroes[1]
        if U.IsValidEnemy(eh) and U.IsRealHero(eh)
            and not U.IsUnderEnemyTower(bot, eh:GetLocation()) then
            local dist = GetUnitToUnitDistance(bot, eh)
            local atkRange = bot:GetAttackRange() or 150
            -- Check how many enemy creeps would aggro us
            local aggroCreeps = 0
            for i = 1, #enemyCreeps do
                if U.IsValidEnemy(enemyCreeps[i]) and GetUnitToUnitDistance(bot, enemyCreeps[i]) <= C.CREEP_AGGRO_RANGE then
                    aggroCreeps = aggroCreeps + 1
                end
            end
            local safeHarass = (aggroCreeps <= 1) or (U.IsRanged(bot) and dist <= atkRange + 50 and aggroCreeps <= 2)
            if safeHarass and dist <= (atkRange + 160) and U.GetHealthPct(eh) <= U.GetHealthPct(bot) + 0.15 then
                bot:Action_AttackUnit(eh, true)
                return
            end
        end
    end

    -- 7. Melee Core Creep Aggro Pull when enemy heroes threaten the wave
    if actionType == "prep" and tryCreepAggroPull(bot, enemyHeroes, enemyCreeps) then
        return
    end

    -- 8. Optimal Lane Positioning (hover in safe attack/XP pocket behind allied creeps)
    local laneFront = M.GetSafeLaneFront(team, lane, 0)
    local fountain = M.GetTeamFountain(team)
    local hoverDist = U.IsRanged(bot) and math.min((bot:GetAttackRange() or 400) - 40, 520) or 260
    if actionType == "prep" and U.IsValidUnit(creepTarget) then
        local prepSpot = U.PointTowards(creepTarget:GetLocation(), fountain, hoverDist)
        if not U.IsUnderEnemyTower(bot, prepSpot) then
            bot:Action_MoveToLocation(prepSpot)
            return
        end
    end

    -- Stay behind allied creeps and outside enemy tower range
    local safeSpot = U.PointTowards(laneFront, fountain, hoverDist + 140)
    if U.IsUnderEnemyTower(bot, safeSpot) then
        safeSpot = U.PointTowards(laneFront, fountain, 700)
    end
    bot:Action_MoveToLocation(safeSpot)
end
