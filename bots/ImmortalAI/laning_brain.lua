--------------------------------------------------------------------------------
-- ImmortalAI: Laning Brain (Pressure, Harass vs Kill-Commit, Creep Aggro, Stacking)
-- Strictly fair, sandbox-safe laning micro engine:
--   1. Tower Aggro Shedding (A-clicks healthy allied creep or backs out)
--   2. FoW Gank Safety (steps back toward tower if missing gankers close in)
--   3. Priority Last-Hit (Ranged > Siege > Flagbearer > Melee) & Deny (<50% HP)
--      while supports respect their lane core's CS
--   4. Combat-Math Kill Commit vs Wave-Safe Harass & Return to Farm:
--      - Uses combat_math.EvaluateKillCommit (with Wand/Faerie/Save support math)
--      - Commits all-in ONLY when lethal; otherwise pokes ONLY when <= 2 enemy
--        creeps will aggro and no CS is missed, then immediately returns to farm!
--   5. Melee Core Creep-Aggro Pulling (3.5s CD) to bring wave safely closer
--   6. Support Neutral Camp Stacking at :53-:55 for Carry Gold/XP acceleration
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local FS = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local RC = require(GetScriptDirectory() .. "/ImmortalAI/rune_control")

local LB = {}

local lastAggroPull = {} -- [heroKey] = time

-- Patch 7.42a convenient pull / stack neutral camp centers (safe-lane small & triangle)
local RADIANT_STACK_CAMPS = {
    Vector( 3100, -4700, 128), -- Radiant bot safe-lane small pull camp
    Vector( 1200, -4550, 128), -- Radiant bot large pull camp
    Vector(-2850,   350, 256), -- Radiant triangle ancients
    Vector(-3750,  -850, 256), -- Radiant triangle large
}

local DIRE_STACK_CAMPS = {
    Vector(-3100,  4650, 128), -- Dire top safe-lane small pull camp
    Vector(-1200,  4500, 128), -- Dire top large pull camp
    Vector( 2850,  -450, 256), -- Dire triangle ancients
    Vector( 3850,   850, 256), -- Dire triangle large
}

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

local function getClockSec()
    local t = (DotaTime and DotaTime()) or getNow()
    if t < 0 then return 0 end
    return math.floor(t) % 60
end

function LB.ResetForTest()
    lastAggroPull = {}
end

local function isUnderEnemyTower(bot, loc)
    local towers = bot:GetNearbyTowers(1300, true) or {}
    for i = 1, #towers do
        if U.IsValidUnit(towers[i]) and U.Dist2D(loc, towers[i]:GetLocation()) <= 840 then
            return true, towers[i]
        end
    end
    return false, nil
end

local function countCreepsNear(creeps, loc, radius)
    local cnt = 0
    if not creeps then return 0 end
    for i = 1, #creeps do
        local c = creeps[i]
        if U.IsValidUnit(c) and U.Dist2D(c:GetLocation(), loc) <= radius then
            cnt = cnt + 1
        end
    end
    return cnt
end

local function getCreepPriority(creep)
    local name = (creep.GetUnitName and creep:GetUnitName()) or ""
    if string.find(name, "ranged") then return 80 end
    if string.find(name, "siege") then return 65 end
    if string.find(name, "flagbearer") then return 60 end
    return 30
end

local function hasLaneCoreNearby(bot, allies)
    if not allies then return false end
    local bLoc = bot:GetLocation()
    local myNw = (bot.GetNetWorth and bot:GetNetWorth()) or 0
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and a ~= bot and U.IsRealHero(a)
            and U.Dist2D(bLoc, a:GetLocation()) <= 750
            and U.GetHealthPct(a) >= 0.35 then
            local aNw = (a.GetNetWorth and a:GetNetWorth()) or 0
            if aNw >= myNw - 150 then
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- Public API: Pro Lane Trade & Time-To-Kill (TTK) Calculator
-- Before trading blows or committing for a kill in lane, computes:
--   * myOutDmg / myDps   (bot + nearby healthy lane partner over 3.0s)
--   * inDmg    / inDps   (target + enemy lane partner + aggro'd enemy lane creeps + tower)
--   * myTTK    = enemyEhp / myDps  (how fast WE kill THEM)
--   * enemyTTK = myEhp    / inDps  (how fast THEY + creeps kill US)
--   * tradeRatio = myOutDmg / inDmg (>1.0 = we win the trade; <0.88 = we lose the trade!)
--
-- Returns: {
--   verdict     = "COMMIT_KILL" | "WINNING_POKE" | "LOSING_TRADE" | "NEUTRAL",
--   shouldKill  = bool,
--   winsTrade   = bool,
--   losingTrade = bool,
--   myOutDmg    = number,
--   inDmg       = number,
--   myTTK       = number,
--   enemyTTK    = number,
--   tradeRatio  = number,
--   creepAggro  = number,
--   reason      = string,
-- }
--------------------------------------------------------------------------------
function LB.EvaluateLaneTrade(bot, target, nearAllies, nearEnemies, enemyCreeps)
    local empty = {
        verdict = "NEUTRAL", shouldKill = false, winsTrade = false, losingTrade = false,
        myOutDmg = 0, inDmg = 0, myTTK = 99, enemyTTK = 99, tradeRatio = 1.0,
        creepAggro = 0, reason = "invalid",
    }
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) or not U.IsRealHero(target) then
        return empty
    end

    local bLoc = bot:GetLocation()
    local tLoc = target:GetLocation()
    local myHp = bot:GetHealth() or 600
    local myHpPct = U.GetHealthPct(bot)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
    local window = 3.0

    nearAllies  = nearAllies  or (bot.GetNearbyHeroes and bot:GetNearbyHeroes(1350, false, BOT_MODE_NONE)) or {}
    nearEnemies = nearEnemies or (bot.GetNearbyHeroes and bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE)) or {}
    enemyCreeps = enemyCreeps or (bot.GetNearbyLaneCreeps and bot:GetNearbyLaneCreeps(1100, true)) or {}

    -- 1. Outgoing 3.0s damage (bot + healthy nearby lane partner)
    local myOutDmg = CM.EstimateUnitBurst(bot, target, window)
    local allyFighters = 1
    for i = 1, #nearAllies do
        local a = nearAllies[i]
        if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a)
            and U.GetHealthPct(a) >= 0.35 and not U.IsHardDisabled(a)
            and U.Dist2D(a:GetLocation(), tLoc) <= 850 then
            myOutDmg = myOutDmg + CM.EstimateUnitBurst(a, target, window) * 0.72
            allyFighters = allyFighters + 1
        end
    end

    -- 2. Incoming 3.0s counter-trade damage (target + enemy lane partner + enemy creep aggro + enemy tower!)
    local inDmg = 0
    local enemyFighters = 0
    for i = 1, #nearEnemies do
        local e = nearEnemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), bLoc) <= 1000 then
            local eD = CM.EstimateUnitBurst(e, bot, window)
            if U.IsHardDisabled(e) then
                eD = eD * 0.45
            end
            if e == target then
                inDmg = inDmg + eD
            else
                inDmg = inDmg + eD * 0.82
            end
            enemyFighters = enemyFighters + 1
        end
    end

    -- Enemy lane creep aggro damage (500u aggro radius; ~50 actual dmg per creep over 3.0s!)
    local eCreepsAggro = countCreepsNear(enemyCreeps, bLoc, 500)
    -- Ranged heroes attacking from outside 500u of enemy creeps draw 0 creep aggro
    if eCreepsAggro > 0 then
        inDmg = inDmg + eCreepsAggro * 48
    end

    -- Enemy tower damage if standing or diving inside enemy tower range
    local underEnemyT = isUnderEnemyTower(bot, bLoc) or isUnderEnemyTower(bot, tLoc)
    if underEnemyT then
        inDmg = inDmg + 310
    end

    -- 3. Effective HP & Time-To-Kill (TTK) race!
    local surv = CM.EstimateEnemySurvivalHP(target, nearEnemies, window)
    local enemyEhp = math.max(1, surv.ehp or (target:GetHealth() or 600))
    local myEhp = math.max(1, myHp + ((bot.GetHealthRegen and bot:GetHealthRegen()) or 2.5) * window)

    local myDps = math.max(1, myOutDmg / window)
    local inDps = math.max(1, inDmg / window)
    local myTTK = enemyEhp / myDps
    local enemyTTK = myEhp / inDps
    local tradeRatio = myOutDmg / math.max(1, inDmg)

    -- 4. Pro 3-Way Lane Trade Verdict
    -- A) COMMIT_KILL: We kill them cleanly BEFORE they kill us, and kill is completable quickly!
    local safeTowerDive = (not underEnemyT) or (myTTK <= 1.7 and myHpPct >= 0.56)
    local canFinishFast = (myOutDmg >= enemyEhp * 0.94) or (myTTK <= 3.6 and (target:GetHealth() or 999) <= myOutDmg * 1.15)
    local winsKillRace  = (myTTK < enemyTTK * 0.80) and (enemyTTK >= 2.2 or myTTK <= 1.1)
    if safeTowerDive and canFinishFast and winsKillRace and (myHpPct >= 0.28 or myTTK <= 1.0) then
        return {
            verdict = "COMMIT_KILL", shouldKill = true, winsTrade = true, losingTrade = false,
            myOutDmg = myOutDmg, inDmg = inDmg, myTTK = myTTK, enemyTTK = enemyTTK,
            tradeRatio = tradeRatio, creepAggro = eCreepsAggro,
            reason = "ttk_win_finish_kill",
        }
    end

    -- B) LOSING_TRADE: Taking more damage than we deal, outnumbered 1v2, in enemy creep wave, or dying first!
    local isOutnumbered = (enemyFighters > allyFighters) and (myHpPct < 0.78 or tradeRatio < 1.10)
    local maxAggro = (atkRange >= 420) and 2 or 1
    if tradeRatio < 0.88 or (enemyTTK < myTTK * 0.95 and enemyTTK < 6.0)
        or enemyTTK < 3.4 or eCreepsAggro > maxAggro or isOutnumbered then
        return {
            verdict = "LOSING_TRADE", shouldKill = false, winsTrade = false, losingTrade = true,
            myOutDmg = myOutDmg, inDmg = inDmg, myTTK = myTTK, enemyTTK = enemyTTK,
            tradeRatio = tradeRatio, creepAggro = eCreepsAggro,
            reason = (eCreepsAggro > maxAggro) and "losing_trade_creep_aggro"
                or (isOutnumbered and "losing_trade_outnumbered" or "losing_trade_negative_dps"),
        }
    end

    -- C) WINNING_POKE: We out-trade safely without risking death -> land 1-2 hits & back to CS!
    local minPokeRatio = (atkRange >= 420) and 0.90 or 1.02
    if (not underEnemyT) and tradeRatio >= minPokeRatio and enemyTTK >= 4.5 and myHpPct >= 0.44 then
        return {
            verdict = "WINNING_POKE", shouldKill = false, winsTrade = true, losingTrade = false,
            myOutDmg = myOutDmg, inDmg = inDmg, myTTK = myTTK, enemyTTK = enemyTTK,
            tradeRatio = tradeRatio, creepAggro = eCreepsAggro,
            reason = "winning_lane_poke",
        }
    end

    return {
        verdict = "NEUTRAL", shouldKill = false, winsTrade = false, losingTrade = false,
        myOutDmg = myOutDmg, inDmg = inDmg, myTTK = myTTK, enemyTTK = enemyTTK,
        tradeRatio = tradeRatio, creepAggro = eCreepsAggro,
        reason = "even_trade_prefer_cs",
    }
end

--------------------------------------------------------------------------------
-- Public API: Evaluate Laning Action (Pure Decision -> Easy to Test & Execute)
-- Returns: {
--   action = "shed_tower_aggro" | "fow_back_off" | "losing_trade_back_off" |
--            "kill_commit" | "last_hit" | "deny" | "creep_aggro_pull" |
--            "harass" | "stack_camp" | "none",
--   target = unit|nil,
--   loc    = Vector|nil,
--   reason = string,
--   math   = table|nil,
-- }
--------------------------------------------------------------------------------
function LB.EvaluateLaneAction(bot, isSupport)
    local none = { action = "none", reason = "default_lane" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local fountain = U.GetTeamFountain(team)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
    local atkDmg   = (bot.GetAttackDamage and bot:GetAttackDamage()) or 58
    local myHpPct  = U.GetHealthPct(bot)
    local now      = getNow()

    local nearEnemies     = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local nearAllies      = bot:GetNearbyHeroes(1350, false, BOT_MODE_NONE) or {}
    local enemyCreeps     = bot:GetNearbyLaneCreeps(1100, true) or {}
    local allyCreeps      = bot:GetNearbyLaneCreeps(1100, false) or {}
    local enemyTowers     = bot:GetNearbyTowers(1100, true) or {}

    -- 1. PRIORITY 1: Shed Enemy Tower Aggro immediately!
    for i = 1, #enemyTowers do
        local t = enemyTowers[i]
        if U.IsValidUnit(t) and t.GetAttackTarget and t:GetAttackTarget() == bot then
            -- A-click a healthy allied creep to reset tower aggro cleanly
            for j = 1, #allyCreeps do
                local ac = allyCreeps[j]
                if U.IsValidUnit(ac) and U.GetHealthPct(ac) >= 0.45
                    and U.Dist2D(bLoc, ac:GetLocation()) <= atkRange + 350 then
                    return {
                        action = "shed_tower_aggro",
                        target = ac,
                        reason = "reset_tower_aggro_on_ally_creep",
                    }
                end
            end
            return {
                action = "fow_back_off",
                loc    = U.PointTowards(bLoc, fountain, 480),
                reason = "exit_enemy_tower_range",
            }
        end
    end

    -- 2. PRIORITY 2: FoW Gank Safety (back toward tower if missing gankers close in!)
    local fow = FS.GetLocationFoWDanger(team, bLoc)
    if fow.isDangerZone and fow.missingGankers >= 1 and #nearAllies <= 2 and myHpPct < 0.85 then
        local safeLoc = U.PointTowards(bLoc, fountain, 650)
        return {
            action = "fow_back_off",
            loc    = safeLoc,
            reason = "fow_gank_threat_" .. tostring(math.floor(fow.danger)),
        }
    end

    -- 3. PRIORITY 3: TTK-Verified Kill Commit OR Immediate Losing-Trade Back-Off!
    if #nearEnemies >= 1 then
        local bestKillTarget, bestCommit, bestTrade = nil, nil, nil
        local worstLosingThreat = nil
        for i = 1, #nearEnemies do
            local e = nearEnemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= 1050 then
                local trade = LB.EvaluateLaneTrade(bot, e, nearAllies, nearEnemies, enemyCreeps)
                if trade.shouldKill then
                    local commit = CM.EvaluateKillCommit(bot, e, nearAllies, nearEnemies, 3.0)
                    if (not bestTrade) or (trade.myTTK < bestTrade.myTTK) then
                        bestKillTarget = e
                        bestCommit = commit
                        bestTrade = trade
                    end
                elseif trade.losingTrade and U.Dist2D(bLoc, e:GetLocation()) <= ((e.GetAttackRange and e:GetAttackRange()) or 300) + 180
                    and (myHpPct < 0.58 or (bot.WasRecentlyDamagedByAnyHero and bot:WasRecentlyDamagedByAnyHero(1.8))) then
                    worstLosingThreat = trade
                end
            end
        end
        if bestKillTarget and bestTrade then
            return {
                action = "kill_commit",
                target = bestKillTarget,
                math   = bestCommit,
                trade  = bestTrade,
                reason = bestTrade.reason,
            }
        end
        -- Actively taking a losing trade in lane -> immediately step back behind creeps instead of dying!
        if worstLosingThreat then
            return {
                action = "losing_trade_back_off",
                loc    = U.PointTowards(bLoc, fountain, 420),
                trade  = worstLosingThreat,
                reason = worstLosingThreat.reason,
            }
        end
    end

    -- 4. PRIORITY 4: Last-Hit & Deny (Maximize Lane Gold & XP!)
    local corePresent = isSupport and hasLaneCoreNearby(bot, nearAllies)
    local bestLH, bestLHScore = nil, -9999
    local soonCreepExists = false

    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if U.IsValidEnemy(c) then
            local cHp = c:GetHealth() or 9999
            local dist = U.Dist2D(bLoc, c:GetLocation())
            local physDmg = (c.GetActualIncomingDamage and c:GetActualIncomingDamage(atkDmg, DAMAGE_TYPE_PHYSICAL))
                or (atkDmg * 0.90)
            local lhWindow = physDmg * 1.18
            if cHp <= physDmg * 2.4 and dist <= atkRange + 420 then
                soonCreepExists = true
            end
            if cHp <= lhWindow and dist <= atkRange + 320 then
                local prio = getCreepPriority(c)
                -- Supports don't steal easy melee CS from their healthy core, but DO secure ranged creeps!
                if (not corePresent) or prio >= 80 then
                    local sc = prio - dist * 0.04 + (lhWindow - cHp) * 0.15
                    if sc > bestLHScore then
                        bestLHScore = sc
                        bestLH = c
                    end
                end
            end
        end
    end

    if bestLH then
        local underT = isUnderEnemyTower(bot, bestLH:GetLocation())
        if not underT or myHpPct >= 0.72 then
            return {
                action = "last_hit",
                target = bestLH,
                reason = "secure_priority_last_hit",
            }
        end
    end

    -- Deny allied creeps below 50% HP when no enemy CS is imminent!
    if not soonCreepExists then
        local bestDeny, bestDenyScore = nil, -9999
        for i = 1, #allyCreeps do
            local ac = allyCreeps[i]
            if U.IsValidUnit(ac) and U.GetHealthPct(ac) < 0.50 then
                local cHp = ac:GetHealth() or 9999
                local dist = U.Dist2D(bLoc, ac:GetLocation())
                if cHp <= atkDmg * 1.15 and dist <= atkRange + 260 then
                    local sc = getCreepPriority(ac) - dist * 0.05
                    if sc > bestDenyScore then
                        bestDenyScore = sc
                        bestDeny = ac
                    end
                end
            end
        end
        if bestDeny then
            return {
                action = "deny",
                target = bestDeny,
                reason = "deny_enemy_xp",
            }
        end
    end

    -- 5. PRIORITY 5: Support Neutral Camp Stacking (:52-:55) for Carry Gold/XP!
    local sec = getClockSec()
    local dotaNow = (DotaTime and DotaTime()) or now
    if isSupport and dotaNow >= 110 and sec >= 52 and sec <= 56 and myHpPct >= 0.48 then
        local camps = (team == TEAM_RADIANT) and RADIANT_STACK_CAMPS or DIRE_STACK_CAMPS
        local nearestCamp, bestDist = nil, 1150
        for i = 1, #camps do
            local d = U.Dist2D(bLoc, camps[i])
            if d < bestDist then
                bestDist = d
                nearestCamp = camps[i]
            end
        end
        if nearestCamp then
            local neutrals = bot:GetNearbyNeutralCreeps(900) or {}
            if #neutrals >= 1 and sec >= 53 and sec <= 55 then
                -- Hit neutral to aggro and pull out!
                return {
                    action = "stack_camp",
                    target = neutrals[1],
                    loc    = U.PointTowards(nearestCamp, fountain, 650),
                    reason = "stack_camp_for_core",
                }
            elseif bestDist > 350 and sec <= 54 then
                return {
                    action = "stack_camp",
                    target = nil,
                    loc    = nearestCamp,
                    reason = "approach_stack_camp",
                }
            end
        end
    end

    -- 5b. PRIORITY 5b: Mid Wave Shove at :42–:56 Before Even-Minute Water/Power Runes!
    if (not isSupport) and #enemyCreeps >= 1 and RC.ShouldShoveMidForRune(bot, nil) then
        local shoveTarget = nil
        local bestDist = 1e9
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if U.IsValidEnemy(c) then
                local d = U.Dist2D(bLoc, c:GetLocation())
                if d <= atkRange + 360 and d < bestDist then
                    bestDist = d
                    shoveTarget = c
                end
            end
        end
        if shoveTarget then
            return {
                action = "shove_for_rune",
                target = shoveTarget,
                reason = "mid_shove_before_rune",
            }
        end
    end

    -- 6. PRIORITY 6: Melee Core Creep-Aggro Pulling (3.5s CD)
    -- Pulls enemy melee creeps safely toward our ranged creep when enemies are pressuring!
    local heroKey = tostring(team) .. ":" .. tostring((bot.GetPlayerID and bot:GetPlayerID()) or (bot:GetUnitName() or "b"))
    if (not isSupport) and atkRange <= 240 and #nearEnemies >= 1 and #enemyCreeps >= 2
        and (now - (lastAggroPull[heroKey] or -99)) >= 3.8 then
        local eCreepClose = countCreepsNear(enemyCreeps, bLoc, 490)
        if eCreepClose >= 2 and not soonCreepExists then
            local aggroHero = nearEnemies[1]
            if U.IsValidEnemy(aggroHero) and U.Dist2D(bLoc, aggroHero:GetLocation()) <= 1100 then
                lastAggroPull[heroKey] = now
                return {
                    action = "creep_aggro_pull",
                    target = aggroHero,
                    loc    = U.PointTowards(bLoc, fountain, 380),
                    reason = "melee_creep_aggro_pull",
                }
            end
        end
    end

    -- 7. PRIORITY 7: Trade-Verified Wave-Safe Harass & Cooldown-Window Punishing!
    -- Only harass when NO CS is about to die, LB.EvaluateLaneTrade confirms we WIN the trade
    -- (not taking more damage than we deal, not outnumbered, not drawing heavy creep aggro!),
    -- we're NOT under enemy tower, and our HP is healthy!
    if (not soonCreepExists or isSupport) and myHpPct >= 0.44 and #nearEnemies >= 1 then
        local enemyCreepsAroundMe = countCreepsNear(enemyCreeps, bLoc, 500)
        local maxAggroCreeps = (atkRange >= 420) and 2 or 1
        local bestPoke, bestPokeScore, bestPokeReason, bestPokeTrade = nil, -9999, "wave_safe_harass_trade", nil
        for i = 1, #nearEnemies do
            local e = nearEnemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
                local dist = U.Dist2D(bLoc, e:GetLocation())
                local eProf = EI.GetEnemyProfile(e, team)
                local cdPunish = eProf.known and (eProf.keySpellsDownCount >= 1) and (not eProf.hasDisableReady)
                local maxRange = cdPunish and (atkRange + 240) or (atkRange + 160)
                local aggroSafe = (enemyCreepsAroundMe <= maxAggroCreeps) or (atkRange >= 480 and enemyCreepsAroundMe == 0)
                if aggroSafe and dist <= maxRange then
                    local underT = isUnderEnemyTower(bot, bLoc) or isUnderEnemyTower(bot, e:GetLocation())
                    local riskyDisable = eProf.known and eProf.hasDisableReady and myHpPct < 0.56 and #nearAllies <= 1
                    local trade = LB.EvaluateLaneTrade(bot, e, nearAllies, nearEnemies, enemyCreeps)
                    local tradeOk = (not trade.losingTrade) and (trade.winsTrade or cdPunish)
                    if (not underT) and (not riskyDisable) and tradeOk then
                        local sc = 100 - U.GetHealthPct(e) * 60 - dist * 0.05 + (trade.tradeRatio - 1.0) * 35
                        if cdPunish then sc = sc + 38 end
                        if isSupport then sc = sc + 15 end
                        if sc > bestPokeScore then
                            bestPokeScore = sc
                            bestPoke = e
                            bestPokeTrade = trade
                            bestPokeReason = cdPunish and "punish_enemy_cooldown_window" or "wave_safe_harass_trade"
                        end
                    end
                end
            end
        end
        if bestPoke then
            return {
                action = "harass",
                target = bestPoke,
                trade  = bestPokeTrade,
                reason = bestPokeReason,
            }
        end
    end

    return none
end

--------------------------------------------------------------------------------
-- Public API: Chase for Kill Completion vs Return to Lane Farming Calculator
-- Prevents bots from chasing an escaping/unkillable enemy for 8 seconds and
-- throwing away 2-3 lane creeps (gold & XP) for nothing, while committing
-- decisively whenever the kill IS actually completable!
--------------------------------------------------------------------------------
function LB.ShouldChaseKillOrReturnToFarm(bot, enemy)
    local no = { shouldChase = false, desire = 0.0, reason = "invalid_target", killRatio = 0, missedCreeps = 0 }
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(enemy) or not U.IsRealHero(enemy) then
        return no
    end
    if U.IsInvulnerableOrProtected(enemy) then
        return { shouldChase = false, desire = 0.0, reason = "enemy_protected", killRatio = 0, missedCreeps = 0 }
    end

    local myHpPct = U.GetHealthPct(bot)
    if myHpPct < 0.30 then
        return { shouldChase = false, desire = 0.0, reason = "low_hp_return_safe", killRatio = 0, missedCreeps = 0 }
    end

    local bLoc = bot:GetLocation()
    local eLoc = enemy:GetLocation()
    local dist = U.Dist2D(bLoc, eLoc)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
    local atkDmg   = (bot.GetAttackDamage and bot:GetAttackDamage()) or 60
    local myMS     = (bot.GetCurrentMovementSpeed and bot:GetCurrentMovementSpeed()) or 300
    local eMS      = (enemy.GetCurrentMovementSpeed and enemy:GetCurrentMovementSpeed()) or 300

    local nearAllies  = bot:GetNearbyHeroes(1350, false, BOT_MODE_NONE) or {}
    local nearEnemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local enemyCreeps = bot:GetNearbyLaneCreeps(1100, true) or {}

    -- Count lane farm opportunity cost waiting right here in lane
    local waitingCreeps = 0
    local dyingCreeps = 0
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if U.IsValidEnemy(c) then
            waitingCreeps = waitingCreeps + 1
            if (c:GetHealth() or 9999) <= atkDmg * 2.5 then
                dyingCreeps = dyingCreeps + 1
            end
        end
    end

    -- Evaluate 3.0s kill math + exact TTK trade math!
    local commit = CM.EvaluateKillCommit(bot, enemy, nearAllies, nearEnemies, 3.0)
    local trade  = LB.EvaluateLaneTrade(bot, enemy, nearAllies, nearEnemies, enemyCreeps)
    local killRatio = commit.killRatio or 0

    -- Check enemy tower safety
    local underTower = isUnderEnemyTower(bot, eLoc)
    if underTower and (killRatio < 1.38 or myHpPct < 0.62) then
        return {
            shouldChase  = false,
            desire       = 0.0,
            reason       = "enemy_under_tower_return_farm",
            killRatio    = killRatio,
            missedCreeps = dyingCreeps,
        }
    end

    -- Check catchability: can we actually stay in range to land the killing blows?
    local hasReadyCatch = false
    for s = 0, 5 do
        local ab = bot.GetAbilityInSlot and bot:GetAbilityInSlot(s) or nil
        if ab and ab.IsFullyCastable and ab:IsFullyCastable() and (not ab.GetLevel or ab:GetLevel() > 0) then
            local cr = (ab.GetCastRange and ab:GetCastRange()) or 0
            if cr >= dist - 80 and cr >= 350 then
                hasReadyCatch = true
                break
            end
        end
    end
    local enemyDisabled = U.IsHardDisabled(enemy) or (enemy.IsRooted and enemy:IsRooted()) or (eMS < myMS - 15)
    local canCatch = (dist <= atkRange + 150) or enemyDisabled or hasReadyCatch or (myMS >= eMS + 10 and dist <= 650)

    if not canCatch then
        return {
            shouldChase  = false,
            desire       = 0.0,
            reason       = "cannot_catch_return_to_farm",
            killRatio    = killRatio,
            missedCreeps = waitingCreeps,
        }
    end

    -- Never chase into a losing TTK trade where they kill us first!
    if trade.losingTrade and not trade.shouldKill then
        return {
            shouldChase  = false,
            desire       = 0.0,
            reason       = trade.reason,
            killRatio    = killRatio,
            missedCreeps = waitingCreeps,
        }
    end

    -- Final Kill-Completion vs Lane-Farm Decision:
    local reqRatio = (dyingCreeps >= 1) and 1.12 or ((#nearAllies > #nearEnemies) and 0.96 or 1.02)
    if (commit.shouldCommit and killRatio >= reqRatio) or (trade.shouldKill and killRatio >= 0.92) then
        return {
            shouldChase  = true,
            desire       = math.min(0.90, 0.80 + math.min(0.10, (math.max(killRatio, 1.0) - 1.0) * 0.25)),
            reason       = "complete_lethal_lane_kill",
            killRatio    = killRatio,
            missedCreeps = dyingCreeps,
        }
    end

    return {
        shouldChase  = false,
        desire       = 0.0,
        reason       = (waitingCreeps >= 1) and "nonlethal_return_to_lane_farm" or "nonlethal_hold_position",
        killRatio    = killRatio,
        missedCreeps = waitingCreeps,
    }
end

--------------------------------------------------------------------------------
-- Public API: Execute Laning Decision Safely
-- Returns true if ImmortalAI issued a deliberate laning micro command this tick
--------------------------------------------------------------------------------
function LB.ExecuteLaneAction(bot, isSupport)
    local plan = LB.EvaluateLaneAction(bot, isSupport)
    if not plan or plan.action == "none" then return false, plan end

    if plan.action == "shed_tower_aggro" and U.IsValidUnit(plan.target) then
        bot:Action_AttackUnit(plan.target, true)
        return true, plan
    elseif (plan.action == "fow_back_off" or plan.action == "losing_trade_back_off") and plan.loc then
        bot:Action_MoveToLocation(plan.loc)
        return true, plan
    elseif (plan.action == "kill_commit" or plan.action == "last_hit"
        or plan.action == "deny" or plan.action == "harass"
        or plan.action == "shove_for_rune") and U.IsValidUnit(plan.target) then
        bot:Action_AttackUnit(plan.target, true)
        return true, plan
    elseif plan.action == "creep_aggro_pull" and U.IsValidEnemy(plan.target) then
        -- Issue attack on enemy hero for 1 frame to trigger 500u creep aggro!
        bot:Action_AttackUnit(plan.target, true)
        return true, plan
    elseif plan.action == "stack_camp" then
        if U.IsValidUnit(plan.target) then
            bot:Action_AttackUnit(plan.target, true)
        elseif plan.loc then
            bot:Action_MoveToLocation(plan.loc)
        end
        return true, plan
    end

    return false, plan
end

return LB
