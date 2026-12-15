--------------------------------------------------------------------------------
-- OpenSF Master: 5v5 Multi-Hero Teamfight, Gank Radar, Multi-Target Raze,
--                Runes, Jungle Flash-Farm/Stacking, Roshan & TP Defense Engine
-- Automatically activates ONLY when M.IsMultiHeroMode(bot) == true!
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local MH = {}

local state = {
    lastSeenEnemyAt   = {},
    lastTpAt          = -99,
    stackPullUntil    = -99,
    stackPullLoc      = nil,
    lastStackCampIdx  = nil,
}

function MH.ResetForTest()
    state = {
        lastSeenEnemyAt  = {},
        lastTpAt         = -99,
        stackPullUntil   = -99,
        stackPullLoc     = nil,
        lastStackCampIdx = nil,
    }
end

-- Track enemy hero visibility timestamps for missing-hero gank awareness
function MH.UpdateEnemyVision(bot, enemies)
    local now = M.Now()
    if enemies then
        for i = 1, #enemies do
            local e = enemies[i]
            if M.IsValidEnemy(e) then
                local id = (e.GetPlayerID and e:GetPlayerID()) or tostring(e)
                state.lastSeenEnemyAt[id] = now
            end
        end
    end
end

-- Returns how many enemy heroes are currently missing in fog (for 5v5 gank caution!)
function MH.CountMissingEnemies(bot, visibleEnemies)
    local total = 1
    if GetTeamPlayers then
        local enP = GetTeamPlayers(M.GetEnemyTeam(bot))
        if enP and #enP > 0 then total = #enP end
    end
    local visCnt = visibleEnemies and #visibleEnemies or 0
    return math.max(0, total - visCnt)
end

--------------------------------------------------------------------------------
-- 1. MULTI-HERO OUTNUMBERED / GANK RETREAT ENGINE
--------------------------------------------------------------------------------
function MH.TryOutnumberedRetreat(bot, enemies, allies)
    if not M.IsValid(bot) or not enemies or #enemies == 0 then return false, nil end
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()
    local hpPct = M.HealthPct(bot)

    local enNear = M.CountNearbyHeroes(enemies, bLoc, 950)
    local alNear = M.CountNearbyHeroes(allies, bLoc, 1150)

    -- Outnumbered by 2+ enemies with no winning BKB+Requiem turnaround -> disengage cleanly!
    local hasBkbActive = bot.IsMagicImmune and bot:IsMagicImmune()
    local outnumbered = (enNear >= alNear + 2) and (hpPct < 0.78 or enNear >= 3)
    local critical = (enNear >= 2 and hpPct < 0.32 and not hasBkbActive)

    if not outnumbered and not critical then return false, nil end

    -- Don't run if we're in the middle of a lethal 1-hit kill right next to us while BKB'd
    local primary = M.GetPrimaryEnemy(bot, enemies, 650)
    if hasBkbActive and M.IsValidEnemy(primary) and M.HealthPct(primary) < 0.25 and hpPct > 0.35 then
        return false, nil
    end

    -- Retreat vector: toward closest allied hero cluster if safe, otherwise fountain/mid T2!
    local escapeTarget = C.FOUNTAIN[team]
    local blink = M.FindAnyReadyItem(bot, { "item_swift_blink", "item_arcane_blink", "item_overwhelming_blink", "item_blink" })
    if blink and hpPct < 0.55 then
        local blinkPt = M.PointTowards(bLoc, escapeTarget, 1100)
        bot:Action_UseAbilityOnLocation(blink, blinkPt)
        return true, "5v5_blink_outnumbered_escape"
    end

    local safeStep = M.PointTowards(bLoc, escapeTarget, 450)
    bot:Action_MoveToLocation(safeStep)
    return true, "5v5_outnumbered_retreat"
end

--------------------------------------------------------------------------------
-- 2. MULTI-TARGET SHADOWRAZE (Hits 2+ Enemy Heroes in One Raze with 7.5-deg Aim!)
--------------------------------------------------------------------------------
function MH.TryMultiTargetRaze(bot, enemies)
    if not M.IsValid(bot) or not enemies or #enemies < 2 then return false, nil end
    local bLoc = bot:GetLocation()

    local razes = {
        [1] = M.GetReadyAbility(bot, C.RAZE_NAMES[1]),
        [2] = M.GetReadyAbility(bot, C.RAZE_NAMES[2]),
        [3] = M.GetReadyAbility(bot, C.RAZE_NAMES[3]),
    }
    if (not razes[1]) and (not razes[2]) and (not razes[3]) then return false, nil end

    local bestIdx, bestAim, bestHits = nil, nil, 1
    for i = 1, #enemies do
        local ei = enemies[i]
        if M.IsValidEnemy(ei) and not (ei.IsMagicImmune and ei:IsMagicImmune()) and not (ei.IsInvulnerable and ei:IsInvulnerable()) then
            local li = M.PredictLocation(ei, 0.25, 100) or ei:GetLocation()
            local dist = M.Dist2D(bLoc, li)
            if dist <= 930 then
                local deg = M.DesiredFacingDeg(bLoc, li)
                for idx = 1, 3 do
                    if razes[idx] and math.abs(dist - C.RAZE_DIST[idx]) <= (C.RAZE_RADIUS - 20) then
                        local center = M.PointAlongFacing(bLoc, deg, C.RAZE_DIST[idx])
                        local hits = 0
                        for j = 1, #enemies do
                            local ej = enemies[j]
                            if M.IsValidEnemy(ej) and not (ej.IsMagicImmune and ej:IsMagicImmune()) then
                                local lj = M.PredictLocation(ej, 0.25, 100) or ej:GetLocation()
                                if M.Dist2D(center, lj) <= C.RAZE_RADIUS then
                                    hits = hits + 1
                                end
                            end
                        end
                        if hits > bestHits then
                            bestHits = hits
                            bestIdx  = idx
                            bestAim  = li
                        end
                    end
                end
            end
        end
    end

    if not bestIdx or not bestAim or bestHits < 2 then return false, nil end

    -- Strict straight-line Action_MoveDirectly turn + 7.5 deg native facing!
    if not M.IsFacingPoint(bot, bestAim, 7.5) then
        local step = M.PointTowards(bLoc, bestAim, 75)
        if bot.Action_MoveDirectly then bot:Action_MoveDirectly(step)
        else bot:Action_MoveToLocation(step) end
        return true, "5v5_multi_raze_turn_" .. tostring(bestIdx)
    end

    bot:Action_UseAbility(razes[bestIdx])
    return true, "5v5_multi_hero_raze_" .. tostring(bestHits) .. "x"
end

--------------------------------------------------------------------------------
-- 3. 5v5 TEAMFIGHT POSITIONING, KITING & FOCUS-FIRE
--------------------------------------------------------------------------------
function MH.ExecuteTeamfight(bot, enemies, allies)
    if not M.IsValid(bot) or not enemies or #enemies == 0 then return false, nil end
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()
    local hpPct = M.HealthPct(bot)
    local atkRange = M.GetAttackRange(bot)

    local enNear = M.CountNearbyHeroes(enemies, bLoc, 1250)
    local alNear = M.CountNearbyHeroes(allies, bLoc, 1300)

    -- Teamfight trigger: 2+ enemies in skirmish range, or late-game (>14m) hero engagement with allies
    local inTeamfight = (enNear >= 2) or (M.Now() > 840 and enNear >= 1 and alNear >= 1)
    if not inTeamfight then return false, nil end

    -- A. Multi-target Shadowraze hitting 2+ heroes beats single right-clicks!
    local didMR, mrTag = MH.TryMultiTargetRaze(bot, enemies)
    if didMR then return true, mrTag end

    local primary = M.GetPrimaryEnemy(bot, enemies, 1350)
    if not M.IsValidEnemy(primary) then return false, nil end

    -- B. Pop Feast of Souls (`nevermore_frenzy`) during active teamfight DPS window!
    local frenzy = M.GetReadyAbility(bot, "nevermore_frenzy")
    if frenzy and M.GetSouls(bot) >= 8 and M.UnitDist(bot, primary) <= atkRange + 150 then
        bot:Action_UseAbility(frenzy)
        return true, "5v5_feast_of_souls_teamfight"
    end

    -- C. Ranged Carry Kiting: if a melee enemy closes < 320u while we're NOT BKB'd, kite back to max range!
    local bkbActive = bot.IsMagicImmune and bot:IsMagicImmune()
    local closestMeleeDist = 9999
    local closestMeleeLoc  = nil
    for i = 1, #enemies do
        local e = enemies[i]
        if M.IsValidEnemy(e) then
            local d = M.Dist2D(bLoc, e:GetLocation())
            local nm = (e.GetUnitName and e:GetUnitName()) or ""
            if (C.MELEE_DIVER_HEROES[nm] or d <= 300) and d < closestMeleeDist then
                closestMeleeDist = d
                closestMeleeLoc  = e:GetLocation()
            end
        end
    end

    if closestMeleeLoc and closestMeleeDist < 310 and (not bkbActive) and hpPct < 0.85 and M.HealthPct(primary) > 0.25 then
        -- Kite away from diver toward fountain/allies while keeping primary in attack range!
        local kiteDir = M.PointTowards(closestMeleeLoc, bLoc, closestMeleeDist + 240)
        local towardBase = M.PointTowards(bLoc, C.FOUNTAIN[team], 240)
        local kiteLoc = Vector((kiteDir.x + towardBase.x) * 0.5, (kiteDir.y + towardBase.y) * 0.5, bLoc.z or 128)
        bot:Action_MoveToLocation(kiteLoc)
        return true, "5v5_kite_melee_diver"
    end

    -- D. Focus-Fire Priority Target!
    local dP = M.UnitDist(bot, primary)
    if dP <= atkRange + 180 then
        bot:Action_AttackUnit(primary, true)
        return true, "5v5_teamfight_focus_fire"
    elseif alNear + 1 >= enNear and hpPct >= 0.48 then
        -- Step into safe firing range (never face-tank directly on top of enemy clump!)
        local idealPos = M.PointTowards(primary:GetLocation(), bLoc, math.max(380, atkRange * 0.85))
        bot:Action_MoveToLocation(idealPos)
        return true, "5v5_teamfight_reposition"
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 4. 5v5 MACRO: DEFENSIVE TP, RUNES, ROSHAN, JUNGLE STACKING & FLASH-FARMING
--------------------------------------------------------------------------------
function MH.TryDefensiveTP(bot, enemies)
    if not M.IsValid(bot) or M.Now() < 240 then return false, nil end
    local now = M.Now()
    if (now - state.lastTpAt) < 12.0 then return false, nil end
    if M.HealthPct(bot) < 0.70 or M.ManaPct(bot) < 0.45 then return false, nil end

    local tp = M.FindAnyReadyItem(bot, { "item_travel_boots_2", "item_travel_boots", "item_tpscroll" })
    if not tp then return false, nil end

    local bLoc = bot:GetLocation()
    -- Never TP while enemy hero is right next to us (would get canceled!)
    if M.CountNearbyHeroes(enemies, bLoc, 1000) >= 1 then return false, nil end

    local team = bot:GetTeam()
    if GetTower and enemies and #enemies > 0 then
        local towerIds = { TOWER_MID_1, TOWER_MID_2, TOWER_MID_3, TOWER_TOP_1, TOWER_BOT_1, TOWER_TOP_2, TOWER_BOT_2 }
        for i = 1, #towerIds do
            local tid = towerIds[i]
            if tid then
                local twr = GetTower(team, tid)
                if M.IsValid(twr) then
                    local tLoc = twr:GetLocation()
                    local dBot = M.Dist2D(bLoc, tLoc)
                    local enAtTower = M.CountNearbyHeroes(enemies, tLoc, 950)
                    if dBot >= 2400 and enAtTower >= 1 and enAtTower <= 3 then
                        bot:Action_UseAbilityOnLocation(tp, M.PointTowards(tLoc, C.FOUNTAIN[team], 200))
                        state.lastTpAt = now
                        return true, "5v5_tp_defend_tower"
                    end
                end
            end
        end
    end
    return false, nil
end

function MH.TryRiverRune(bot, enemies)
    if not M.IsValid(bot) then return false, nil end
    local now = M.Now()
    if now < 110 then return false, nil end
    local bLoc = bot:GetLocation()
    local hpPct = M.HealthPct(bot)
    if hpPct < 0.45 then return false, nil end

    -- Water runes at 2:00 / 4:00, Power runes every 2:00 from 6:00 onward!
    local mod120 = now % 120
    local isRuneWindow = (mod120 >= 114 or mod120 <= 14)

    -- Check native GetRuneStatus if available
    if GetRuneStatus and RUNE_STATUS_AVAILABLE and RUNE_POWERUP_1 and RUNE_POWERUP_2 then
        local spots = {
            { id = RUNE_POWERUP_1, loc = C.RUNE_SPOTS.TOP },
            { id = RUNE_POWERUP_2, loc = C.RUNE_SPOTS.BOT },
        }
        local bestRune, bestDist = nil, 1500
        for i = 1, #spots do
            local st = GetRuneStatus(spots[i].id)
            local d = M.Dist2D(bLoc, spots[i].loc)
            if st == RUNE_STATUS_AVAILABLE and d < bestDist
                and M.CountNearbyHeroes(enemies, spots[i].loc, 700) < 2 then
                bestDist = d
                bestRune = spots[i]
            end
        end
        if bestRune then
            if bestDist <= 300 and bot.Action_PickUpRune then
                bot:Action_PickUpRune(bestRune.id)
                return true, "5v5_pickup_river_rune"
            else
                bot:Action_MoveToLocation(bestRune.loc)
                return true, "5v5_contest_river_rune"
            end
        end
    elseif isRuneWindow then
        local dTop = M.Dist2D(bLoc, C.RUNE_SPOTS.TOP)
        local dBot = M.Dist2D(bLoc, C.RUNE_SPOTS.BOT)
        local target = (dTop <= dBot) and C.RUNE_SPOTS.TOP or C.RUNE_SPOTS.BOT
        if M.Dist2D(bLoc, target) <= 1350 and M.CountNearbyHeroes(enemies, target, 700) < 2 then
            bot:Action_MoveToLocation(target)
            return true, "5v5_contest_river_rune"
        end
    end
    return false, nil
end

function MH.TryRoshanObjective(bot, enemies, allies)
    if not M.IsValid(bot) or M.Now() < 1080 then return false, nil end -- After 18:00
    local bLoc = bot:GetLocation()
    if M.Dist2D(bLoc, C.ROSHAN_LOC) > 2800 then return false, nil end
    local alliesAtRosh = M.CountNearbyHeroes(allies, C.ROSHAN_LOC, 1200)
    if alliesAtRosh < 2 or M.HealthPct(bot) < 0.55 then return false, nil end

    -- Attack Roshan if visible inside pit!
    local neutrals = bot.GetNearbyNeutralCreeps and (bot:GetNearbyNeutralCreeps(900) or {}) or {}
    for i = 1, #neutrals do
        local n = neutrals[i]
        if M.IsValid(n) and string.find((n.GetUnitName and n:GetUnitName()) or "", "roshan") then
            local frenzy = M.GetReadyAbility(bot, "nevermore_frenzy")
            if frenzy and M.GetSouls(bot) >= 8 then
                bot:Action_UseAbility(frenzy)
                return true, "5v5_roshan_feast_of_souls"
            end
            bot:Action_AttackUnit(n, true)
            return true, "5v5_attack_roshan"
        end
    end

    if M.Dist2D(bLoc, C.ROSHAN_LOC) > 350 then
        bot:Action_MoveToLocation(C.ROSHAN_LOC)
        return true, "5v5_join_allies_roshan"
    end
    return false, nil
end

-- Mid-Adjacent Jungle Stacking (:53.5-:55.5) & Double-Raze Flash-Farming (5v5 ONLY!)
function MH.TryFlashFarmOrStackJungle(bot, enemies, enemyCreeps)
    if not M.IsValid(bot) then return false, nil end
    local now = M.Now()
    if now < 240 or M.HealthPct(bot) < 0.45 then return false, nil end
    -- Never abandon lane creeps right next to us to farm jungle!
    if enemyCreeps and #enemyCreeps > 0 then return false, nil end
    -- Never farm jungle when enemy heroes are dangerously close!
    if M.CountNearbyHeroes(enemies, bot:GetLocation(), 1100) >= 1 then return false, nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local camps = C.MID_JUNGLE_CAMPS[team] or {}
    if #camps == 0 then return false, nil end

    -- Continue active stack pull away from camp!
    if now < state.stackPullUntil and state.stackPullLoc then
        bot:Action_MoveToLocation(state.stackPullLoc)
        return true, "5v5_jungle_stack_pull_out"
    end

    local sec = now % 60
    local nearestCamp, nearestDist = nil, 99999
    for i = 1, #camps do
        local d = M.Dist2D(bLoc, camps[i].camp)
        if d < nearestDist then
            nearestDist = d
            nearestCamp = camps[i]
        end
    end
    if not nearestCamp or nearestDist > 2200 then return false, nil end

    local neutrals = bot.GetNearbyNeutralCreeps and (bot:GetNearbyNeutralCreeps(800) or {}) or {}
    local targetNeutral = nil
    for i = 1, #neutrals do
        if M.IsValid(neutrals[i]) then targetNeutral = neutrals[i]; break end
    end

    -- Stack timing window (:53.5 - :55.5): aggro camp & pull out!
    if sec >= (nearestCamp.stackSec - 0.5) and sec <= (nearestCamp.stackSec + 1.5) and nearestDist <= 900 then
        if targetNeutral then
            bot:Action_AttackUnit(targetNeutral, true)
            state.stackPullUntil = now + 2.8
            state.stackPullLoc   = nearestCamp.pull
            return true, "5v5_jungle_stack_aggro"
        end
    end

    -- Flash-farm neutral camp using Raze (if >= 2 neutrals & mana > 45%) + right-clicks!
    if targetNeutral then
        if #neutrals >= 2 and M.ManaPct(bot) > 0.45 then
            local nLoc = targetNeutral:GetLocation()
            local dN = M.Dist2D(bLoc, nLoc)
            for idx = 1, 3 do
                local rz = M.GetReadyAbility(bot, C.RAZE_NAMES[idx])
                if rz and math.abs(dN - C.RAZE_DIST[idx]) <= 200 then
                    if not M.IsFacingPoint(bot, nLoc, 10.0) then
                        local step = M.PointTowards(bLoc, nLoc, 75)
                        if bot.Action_MoveDirectly then bot:Action_MoveDirectly(step)
                        else bot:Action_MoveToLocation(step) end
                        return true, "5v5_jungle_raze_turn"
                    end
                    bot:Action_UseAbility(rz)
                    return true, "5v5_jungle_flash_farm_raze"
                end
            end
        end
        bot:Action_AttackUnit(targetNeutral, true)
        return true, "5v5_jungle_flash_farm_attack"
    end

    -- Walk to nearest mid camp if mid wave is shoved and we have Lv3+ Raze!
    local r1 = bot.GetAbilityByName and bot:GetAbilityByName("nevermore_shadowraze1") or nil
    if r1 and r1.GetLevel and r1:GetLevel() >= 3 then
        bot:Action_MoveToLocation(nearestCamp.camp)
        return true, "5v5_move_to_jungle_camp"
    end

    return false, nil
end

function MH.ExecuteMacro5v5(bot, enemies, allies, enemyCreeps)
    if not M.IsValid(bot) then return false, nil end

    -- 1. Defensive TP to save allied tower / counter-gank
    local didTp, tpTag = MH.TryDefensiveTP(bot, enemies)
    if didTp then return true, tpTag end

    -- 2. Join allied Roshan take
    local didRosh, roshTag = MH.TryRoshanObjective(bot, enemies, allies)
    if didRosh then return true, roshTag end

    -- 3. Contest river Power / Water runes when mid wave is clear
    if (not enemyCreeps) or #enemyCreeps == 0 then
        local didRune, runeTag = MH.TryRiverRune(bot, enemies)
        if didRune then return true, runeTag end
    end

    -- 4. Stack (:53-:55) & Flash-Farm adjacent mid camps when mid wave is shoved!
    local didFarm, farmTag = MH.TryFlashFarmOrStackJungle(bot, enemies, enemyCreeps)
    if didFarm then return true, farmTag end

    return false, nil
end

return MH
