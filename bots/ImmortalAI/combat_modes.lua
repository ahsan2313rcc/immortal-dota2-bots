--------------------------------------------------------------------------------
-- ImmortalAI: Unified Gold/XP-First Combat & Role Mode Engine
--
-- Core Philosophy:
--   Win Dota by maximizing net Gold & XP advantage:
--     (1) Kill enemy heroes (Teamfights, Skirmishes, High-Value Ganks)
--     (2) Kill enemy towers & Roshan (Objectives)
--     (3) Farm creeps/camps continuously & deny enemy farm (Zero aimless roaming!)
--
-- Clean, Non-Overlapping Mode Hierarchy (wired into Valve's native modes):
--   1. SURVIVE   (mode_retreat_generic)     : Only when genuinely dying/outnumbered
--   2. TEAMFIGHT (mode_attack_generic)      : 0.89-0.96 (all nearby allies commit together!)
--   3. ATTACK    (mode_attack_generic)      : 0.86-0.93 (decisive kill/skirmish commit)
--   4. DEFEND    (mode_defend_tower_*)      : 0.84-0.98 (protect towers/base; hands off to ATTACK on contact)
--   5. GANK      (mode_roam_generic)        : 0.78-0.85 (concrete visible isolated target only — NO aimless roaming!)
--   6. SUPPORT   (mode_team_roam_generic)   : 0.72-0.82 (Pos 4/5 shadows active core + saves/stacks/denies)
--   7. PUSH/ROSH (mode_push_tower_* / rosh) : 0.72-0.84 (yields to ATTACK when enemies contest!)
--   8. FARM/LANE (mode_farm / mode_laning)  : 0.55-0.74 (default Gold/XP engine when no fight/objective)
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CM  = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local TFC = require(GetScriptDirectory() .. "/ImmortalAI/teamfight_and_chase")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")

local CMM = {}

-- Survive / Retreat hard HP threshold: fight decisively down to 15% HP, then retreat!
CMM.RETREAT_HP_THRESHOLD = 0.15

-- Expected Net Worth per minute curve by role (Pos 1..5) for ahead/underfarmed scaling
local ROLE_EXPECTED_GPM = {
    [1] = 560, -- Hard Carry
    [2] = 520, -- Mid Core
    [3] = 430, -- Offlane
    [4] = 290, -- Soft Support
    [5] = 230, -- Hard Support
}

-- Shared per-team active teamfight rally state (so ALL 5 allies collapse onto the same clash!)
local teamFightRally = {} -- [team] = { loc = Vector, target = unit, allies = n, enemies = n, expires = t }

-- Per-bot active mode plan cache
local botPlans = {} -- [pid] = { kind, mode, target, moveLoc, desire, reason, updatedAt }

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

function CMM.ResetForTest()
    teamFightRally = {}
    botPlans = {}
end

local function inferRole(bot, posRole)
    if type(posRole) == "number" and posRole >= 1 and posRole <= 5 then
        return posRole
    end
    local pid = (bot and bot.GetPlayerID and bot:GetPlayerID()) or 2
    return (pid % 5) + 1
end

--------------------------------------------------------------------------------
-- Dynamic Desire Modifier: scales every mode cleanly by:
--   1. Role (Pos 1..5)
--   2. Game Position / Posture ("DOMINATING" | "EVEN" | "BEHIND" | "DEFEND_BASE")
--   3. Net Worth relative to Role/Time curve (ahead vs underfarmed)
--   4. Game Time Phase (early <12m | mid 12-28m | late >=28m)
--
-- modeKind: "attack" | "teamfight" | "gank" | "support" | "defend" | "push" | "farm"
-- Returns: delta (number in [-0.25 .. +0.18]), breakdown (table)
--------------------------------------------------------------------------------
function CMM.GetDynamicDesireMod(bot, posRole, modeKind)
    if not U.IsValidUnit(bot) or not modeKind then
        return 0.0, { role = 0, posture = 0, nw = 0, time = 0, phase = "mid", nwRatio = 1.0 }
    end

    local role = inferRole(bot, posRole)
    local team = bot:GetTeam()
    local st   = MS.GetState(team)
    local posture = (st and st.posture) or "EVEN"

    local now  = math.max(0, getNow())
    local mins = now / 60.0
    local phase = (mins < 12.0) and "early" or ((mins < 28.0) and "mid" or "late")

    local nw = (bot.GetNetWorth and bot:GetNetWorth())
        or (((bot.GetLevel and bot:GetLevel()) or 1) * 550)
    local expectedNW = 600 + (ROLE_EXPECTED_GPM[role] or 400) * math.max(1.0, mins)
    local nwRatio = nw / math.max(1.0, expectedNW)
    local isFarmedCarry = (role == 1) and (nw >= 12000 or phase == "late")

    local rMod, pMod, nMod, tMod = 0.0, 0.0, 0.0, 0.0

    -- 1. ROLE SCALING (Pos 1..5)
    if role == 1 then
        if modeKind == "farm" then rMod = isFarmedCarry and -0.06 or 0.08
        elseif modeKind == "gank" then rMod = -0.10
        elseif modeKind == "teamfight" or modeKind == "attack" then rMod = isFarmedCarry and 0.06 or -0.02
        elseif modeKind == "push" then rMod = isFarmedCarry and 0.05 or -0.02
        elseif modeKind == "defend" then rMod = isFarmedCarry and 0.02 or -0.03 end
    elseif role == 2 then
        if modeKind == "gank" then rMod = 0.06
        elseif modeKind == "attack" or modeKind == "teamfight" then rMod = 0.04
        elseif modeKind == "push" then rMod = 0.02
        elseif modeKind == "farm" then rMod = (phase == "early") and 0.03 or -0.01 end
    elseif role == 3 then
        if modeKind == "teamfight" then rMod = 0.06
        elseif modeKind == "attack" then rMod = 0.04
        elseif modeKind == "defend" or modeKind == "push" then rMod = 0.03
        elseif modeKind == "gank" then rMod = 0.03
        elseif modeKind == "farm" then rMod = -0.03 end
    elseif role == 4 then
        if modeKind == "gank" then rMod = 0.08
        elseif modeKind == "teamfight" then rMod = 0.04
        elseif modeKind == "support" then rMod = 0.04
        elseif modeKind == "defend" then rMod = 0.03
        elseif modeKind == "farm" then rMod = -0.12 end
    elseif role == 5 then
        if modeKind == "support" then rMod = 0.07
        elseif modeKind == "defend" then rMod = 0.05
        elseif modeKind == "teamfight" then rMod = 0.03
        elseif modeKind == "gank" then rMod = -0.02
        elseif modeKind == "farm" then rMod = -0.16 end
    end

    -- 2. GAME POSITION / POSTURE SCALING
    if posture == "DOMINATING" then
        if modeKind == "push" then pMod = 0.05
        elseif modeKind == "attack" or modeKind == "teamfight" then pMod = 0.04
        elseif modeKind == "gank" then pMod = 0.02
        elseif modeKind == "farm" then pMod = -0.04 end
    elseif posture == "BEHIND" then
        if modeKind == "defend" then pMod = 0.06
        elseif modeKind == "farm" and role <= 3 then pMod = 0.05
        elseif modeKind == "push" then pMod = -0.06
        elseif modeKind == "gank" then pMod = -0.04 end
    elseif posture == "DEFEND_BASE" then
        if modeKind == "defend" then pMod = 0.10
        elseif modeKind == "teamfight" then pMod = 0.05
        elseif modeKind == "farm" then pMod = -0.22
        elseif modeKind == "gank" then pMod = -0.22
        elseif modeKind == "push" then pMod = -0.20 end
    end

    -- 3. NET WORTH vs EXPECTED CURVE SCALING
    if nwRatio >= 1.15 then
        -- Rich / ahead of item curve -> press fights & objectives!
        if modeKind == "attack" or modeKind == "teamfight" then nMod = 0.04
        elseif modeKind == "push" then nMod = 0.04
        elseif modeKind == "farm" then nMod = -0.04 end
    elseif nwRatio < 0.85 and role <= 2 and phase ~= "late" then
        -- Underfarmed core -> catch up on Gold/XP before forcing low-odds skirmishes!
        if modeKind == "farm" then nMod = 0.06
        elseif modeKind == "gank" then nMod = -0.05
        elseif modeKind == "push" then nMod = -0.04 end
    end

    -- 4. GAME TIME PHASE SCALING (early / mid / late)
    if phase == "early" then
        if modeKind == "farm" and role <= 3 then tMod = 0.04
        elseif modeKind == "push" then tMod = -0.04
        elseif modeKind == "defend" then tMod = -0.02 end
    elseif phase == "mid" then
        if modeKind == "gank" and (role >= 2 and role <= 4) then tMod = 0.03
        elseif modeKind == "push" then tMod = 0.02 end
    else -- "late" (>= 28 min): teamfights & objectives decide the game!
        if modeKind == "teamfight" then tMod = 0.05
        elseif modeKind == "defend" then tMod = 0.05
        elseif modeKind == "push" then tMod = 0.04
        elseif modeKind == "farm" then tMod = -0.08
        elseif modeKind == "gank" then tMod = -0.06 end
    end

    -- 5. DEDICATED PER-HERO ROLE & EV SCALING (from bots/ImmortalAI/heroes/<hero>.lua!)
    local hMod = 0.0
    local okHPE, HPE = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
    if okHPE and HPE and HPE.EstimateActionDesires then
        local okDes, hDes = pcall(HPE.EstimateActionDesires, bot, role)
        if okDes and hDes then
            local axis = (modeKind == "attack") and "teamfight" or ((modeKind == "support") and "defend" or modeKind)
            hMod = (hDes[axis] or 0.0) * 0.45
        end
    end

    local total = math.max(-0.25, math.min(0.22, rMod + pMod + nMod + tMod + hMod))
    return total, {
        role    = rMod,
        posture = pMod,
        nw      = nMod,
        time    = tMod,
        hero    = hMod,
        phase   = phase,
        nwRatio = nwRatio,
    }
end

function CMM.GetHeroRetreatThreshold(bot, posRole)
    local okHPE, HPE = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
    if okHPE and HPE and HPE.EstimateActionDesires and U.IsValidUnit(bot) then
        local okDes, hDes = pcall(HPE.EstimateActionDesires, bot, inferRole(bot, posRole))
        if okDes and hDes and hDes.retreatHpPct then
            return hDes.retreatHpPct
        end
    end
    return CMM.RETREAT_HP_THRESHOLD
end

local function isUnderEnemyTower(bot, loc)
    if not U.IsValidUnit(bot) or not loc then return false end
    local towers = bot:GetNearbyTowers(1350, true) or {}
    for i = 1, #towers do
        if U.IsValidUnit(towers[i]) and U.Dist2D(loc, towers[i]:GetLocation()) <= 850 then
            return true
        end
    end
    return false
end

local function isNearEnemyFountain(team, loc)
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    return U.Dist2D(loc, U.GetTeamFountain(enemyTeam)) <= 1550
end

-- Simple, clean Gold/XP expected value check for engaging a hero target:
-- Hero kill swing ≈ 300-600g + XP + enemy downtime (~1.5 waves denied), vs death risk.
local function isNearAlliedTowerOrBase(bot, radius)
    if not U.IsValidUnit(bot) then return false end
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    if U.Dist2D(bLoc, U.GetTeamFountain(team)) <= 4200 then
        return true
    end
    local myTowers = bot.GetNearbyTowers and (bot:GetNearbyTowers(radius or 1150, false) or {}) or {}
    for i = 1, #myTowers do
        if U.IsValidUnit(myTowers[i]) then
            return true
        end
    end
    return false
end

local function isWinnableEngagement(bot, target, nearAllies, nearEnemies, isLaning)
    if not U.IsValidEnemy(target) or not U.IsRealHero(target) then return false, 0, "invalid" end
    if U.IsInvulnerableOrProtected(target) then return false, 0, "protected" end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local tLoc = target:GetLocation()
    if isNearEnemyFountain(team, tLoc) then return false, 0, "enemy_fountain" end

    local myHp  = U.GetHealthPct(bot)
    local tHp   = U.GetHealthPct(target)
    local tAbs  = target:GetHealth() or 1000
    local dist  = U.Dist2D(bLoc, tLoc)
    local aCnt  = math.max(1, #(nearAllies or {}))
    local eCnt  = math.max(1, #(nearEnemies or {}))

    -- Survive/retreat below 15% HP (only stay if target is an instant 1-hit kill right beside us!)
    if myHp < CMM.RETREAT_HP_THRESHOLD and not (tAbs <= 220 and dist <= (bot:GetAttackRange() or 150) + 180) then
        return false, 0, "below_15pct_hp_retreat"
    end

    -- Never 1v3 or 2v4 suicide unless finishing a guaranteed 1-hit kill
    if eCnt >= aCnt + 2 and myHp < 0.70 then
        return false, 0, "heavily_outnumbered"
    end

    -- Tower dive check: only dive enemy tower if we outnumber OR guaranteed lethal finish & healthy
    if isUnderEnemyTower(bot, tLoc) then
        local safeDive = (aCnt >= eCnt + 2 and myHp >= 0.55)
            or (tAbs <= 280 and myHp >= 0.52 and dist <= (bot:GetAttackRange() or 150) + 250)
        if not safeDive then
            return false, 0, "tower_dive_unsafe"
        end
    end

    -- Compute real kill-commit math (damage vs enemy HP/heals) & lane trade/TTK math!
    local commit = CM.EvaluateKillCommit(bot, target, nearAllies, nearEnemies, 3.6)
    local okLB, LB = pcall(require, GetScriptDirectory() .. "/ImmortalAI/laning_brain")
    local trade = (okLB and LB and LB.EvaluateLaneTrade)
        and LB.EvaluateLaneTrade(bot, target, nearAllies, nearEnemies) or nil

    -- PRO LANING DISCIPLINE: During laning phase (0-8 min), NEVER override laning CS/XP for
    -- routine 1v1 or 2v2 lane standoffs or losing trades! Only hard-commit ATTACK in lane when:
    --   (1) TTK trade math says COMMIT_KILL (we kill them cleanly before they kill us!), OR
    --   (2) Guaranteed lethal finish & not a losing suicide trade, OR
    --   (3) Strict numbers advantage (2v1 / 3v2 gank/dive punish) with non-losing trade!
    if isLaning then
        local laneKillOk = (trade and trade.shouldKill)
            or (commit.isLethal and (not trade or not trade.losingTrade))
        local laneNumbersPunish = (aCnt >= eCnt + 1) and (not trade or not trade.losingTrade) and myHp >= 0.42
        if not (laneKillOk or laneNumbersPunish) then
            return false, 0, (trade and trade.losingTrade) and "laning_losing_trade_abort" or "laning_keep_farming"
        end
    end

    -- PRO PLAY-FROM-BEHIND PROTOCOL: When team is BEHIND or DEFEND_BASE, DO NOT take fair
    -- even-numbers (2v2 / 3v3 / 5v5) fights in the open map! Only fight when:
    --   (1) Under allied tower / high-ground defense aura, OR
    --   (2) Strict numbers advantage (aCnt >= eCnt + 1 — punishing isolated split-pushers!), OR
    --   (3) Fast guaranteed lethal finish (commit.isLethal and winning TTK trade)!
    local st = MS.GetState(team)
    local isBehind = (st.posture == "BEHIND" or st.posture == "DEFEND_BASE")
    if isBehind and (not isLaning) then
        local underHomeDef = isNearAlliedTowerOrBase(bot, 1150)
        local fastSafePick = commit.isLethal and (not trade or not trade.losingTrade) and myHp >= 0.40
        local strictManAdv = (aCnt >= eCnt + 1)
        if not (underHomeDef or strictManAdv or fastSafePick) then
            return false, 0, "behind_dodge_open_even_fight"
        end
    end

    local killScore = (commit.killRatio or 0.5) * 60 + (1.0 - tHp) * 45 + (aCnt - eCnt) * 20
    if commit.isLethal or (trade and trade.shouldKill) then killScore = killScore + 35 end
    if U.IsDisabled(target) then killScore = killScore + 25 end

    -- Commit if: numbers even/advantage OR lethal kill OR multi-hero teamfight (aCnt >= 2)
    if aCnt >= eCnt or commit.isLethal or (trade and trade.shouldKill)
        or (aCnt >= 2 and eCnt >= 2 and myHp >= CMM.RETREAT_HP_THRESHOLD) then
        return true, killScore, (commit.isLethal or (trade and trade.shouldKill)) and "lethal_kill" or "favorable_fight"
    end
    return false, killScore, "unfavorable_numbers"
end

--------------------------------------------------------------------------------
-- 1. DEDICATED ATTACK & TEAMFIGHT MODE (wired into mode_attack_generic.lua)
--    Runs in Valve's native BOT_MODE_ATTACK so J.IsInTeamFight() and all 128
--    BotLib/hero_*.lua scripts automatically recognize teamfights & cast ults!
--
--    Returns: desire (0..0.96), plan ({ mode="teamfight"|"attack", target, moveLoc, reason })
--------------------------------------------------------------------------------
function CMM.EvaluateAttackOrTeamfight(bot, isLaning, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return 0.0, nil end

    local team  = bot:GetTeam()
    local bLoc  = bot:GetLocation()
    local myHp  = U.GetHealthPct(bot)
    local now   = getNow()
    local pid   = (bot.GetPlayerID and bot:GetPlayerID()) or 0

    -- Scan local combat (1550u) AND broader rally window (2400u)
    local nearEnemies = bot:GetNearbyHeroes(1550, true, BOT_MODE_NONE) or {}
    local nearAllies  = bot:GetNearbyHeroes(1650, false, BOT_MODE_NONE) or {}
    local aCnt = math.max(1, #nearAllies)
    local eCnt = #nearEnemies

    -- A. LIVE TEAMFIGHT (2+ enemies OR 2+ allies clashing right here!)
    if eCnt >= 1 then
        local focusTarget = TFC.SelectTeamfightFocus(bot, nearEnemies, nearAllies)
        if not focusTarget then
            -- Fallback: pick closest valid visible enemy hero
            local bestD = 99999
            for i = 1, eCnt do
                local e = nearEnemies[i]
                if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable() then
                    local d = U.Dist2D(bLoc, e:GetLocation())
                    if d < bestD then bestD = d; focusTarget = e end
                end
            end
        end

        if focusTarget and U.IsValidEnemy(focusTarget) then
            local okFight, score, why = isWinnableEngagement(bot, focusTarget, nearAllies, nearEnemies, isLaning)
            if okFight then
                local isTeamfight = (eCnt >= 2 and aCnt >= 2) or (aCnt >= 3)
                local modeKind = isTeamfight and "teamfight" or "attack"
                local dynMod = CMM.GetDynamicDesireMod(bot, posRole, modeKind)
                local desire
                if isTeamfight then
                    -- Broadcast teamfight rally point so nearby teammates within 2400u collapse immediately!
                    teamFightRally[team] = {
                        loc     = focusTarget:GetLocation(),
                        target  = focusTarget,
                        allies  = aCnt,
                        enemies = eCnt,
                        expires = now + 3.5,
                    }
                    desire = math.max(0.84, math.min(0.96, 0.89 + math.min(0.05, (score / 180) * 0.05) + dynMod * 0.45))
                else
                    -- Clean solo/small skirmish kill commit (beats Farm 0.74 & Push 0.82!)
                    desire = math.max(0.82, math.min(0.94, 0.86 + math.min(0.05, (1.0 - U.GetHealthPct(focusTarget)) * 0.06) + dynMod * 0.45))
                end

                local plan = {
                    mode      = modeKind,
                    target    = focusTarget,
                    moveLoc   = focusTarget:GetLocation(),
                    desire    = desire,
                    reason    = isTeamfight and ("teamfight_" .. why) or ("attack_" .. why),
                    updatedAt = now,
                }
                botPlans[pid] = plan
                return desire, plan
            end
        end
    end

    -- B. TEAMFIGHT REINFORCEMENT: An active teamfight is happening within 2400u!
    --    Walk straight in to join teammates instead of farming a camp 1800u away while allies die 3v5!
    --    (When BEHIND, only reinforce if we will outnumber or are defending home structures!)
    local rally = teamFightRally[team]
    local stB = MS.GetState(team)
    local allowReinforce = (stB.posture ~= "BEHIND" and stB.posture ~= "DEFEND_BASE")
        or isNearAlliedTowerOrBase(bot, 1400)
        or (rally and ((rally.allies or 1) + 1 >= (rally.enemies or 2) + 1))
    if (not isLaning) and allowReinforce and rally and now <= rally.expires and myHp >= 0.40 then
        local rLoc = (U.IsValidEnemy(rally.target) and rally.target:GetLocation()) or rally.loc
        if rLoc then
            local distR = U.Dist2D(bLoc, rLoc)
            if distR <= 2600 then
                local dynMod = CMM.GetDynamicDesireMod(bot, posRole, "teamfight")
                local baseR = (distR <= 1600) and 0.90 or 0.87
                local desire = math.max(0.84, math.min(0.95, baseR + dynMod * 0.35))
                local plan = {
                    mode      = "teamfight",
                    target    = U.IsValidEnemy(rally.target) and rally.target or nil,
                    moveLoc   = rLoc,
                    desire    = desire,
                    reason    = "join_active_teamfight",
                    updatedAt = now,
                }
                botPlans[pid] = plan
                return desire, plan
            end
        end
    end

    -- C. ALLY UNDER ATTACK NEARBY (within 2200u post-lane, 1050u in lane): Collapse to save/turn ganks!
    --    During laning, NEVER all-in on a 1-poke harass trade — only collapse if ally is <55% HP or dove 2v1!
    if myHp >= 0.45 and GetUnitList and UNIT_LIST_ALLIED_HEROES and UNIT_LIST_ENEMY_HEROES then
        local allAllies  = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
        local allEnemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
        if #allEnemies >= 1 then
            for i = 1, #allAllies do
                local a = allAllies[i]
                if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team then
                    local distA = U.Dist2D(bLoc, a:GetLocation())
                    if distA <= (isLaning and 1050 or 2300) then
                        local closestAttacker, bestD = nil, 950
                        local eAroundAlly = 0
                        for j = 1, #allEnemies do
                            local e = allEnemies[j]
                            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable() then
                                local de = U.Dist2D(a:GetLocation(), e:GetLocation())
                                if de <= 950 then
                                    eAroundAlly = eAroundAlly + 1
                                    if de < bestD then bestD = de; closestAttacker = e end
                                end
                            end
                        end
                        local allyActuallyInDanger = isLaning
                            and (U.GetHealthPct(a) < 0.52 and eAroundAlly >= 1 and (a.WasRecentlyDamagedByAnyHero and a:WasRecentlyDamagedByAnyHero(2.0)))
                            or ((not isLaning) and (U.GetHealthPct(a) < 0.78 or (a.WasRecentlyDamagedByAnyHero and a:WasRecentlyDamagedByAnyHero(2.5))))
                        local behindSafeHelp = (stB.posture ~= "BEHIND" and stB.posture ~= "DEFEND_BASE")
                            or (2 >= eAroundAlly + 1) or isNearAlliedTowerOrBase(a, 1150)
                        if closestAttacker and eAroundAlly >= 1 and eAroundAlly <= 3
                            and allyActuallyInDanger and behindSafeHelp then
                            local desire = (eAroundAlly >= 2) and 0.90 or 0.87
                            local plan = {
                                mode      = (eAroundAlly >= 2) and "teamfight" or "attack",
                                target    = closestAttacker,
                                moveLoc   = closestAttacker:GetLocation(),
                                desire    = desire,
                                reason    = "help_fighting_ally",
                                updatedAt = now,
                            }
                            botPlans[pid] = plan
                            return desire, plan
                        end
                    end
                end
            end
        end
    end

    -- D. COMBAT COMMITMENT HYSTERESIS (2.0s): prevent mode-thrashing between ATTACK and FARM/ROAM
    --    mid-teamfight when a target briefly steps just beyond 1550u (NEVER overrides outnumbered 1v3 aborts!).
    local prev = botPlans[pid]
    if (not isLaning) and eCnt == 0 and prev and prev.target and (now - (prev.updatedAt or -999)) <= 2.0
        and myHp >= 0.30
        and U.IsValidEnemy(prev.target) and U.IsRealHero(prev.target) and not prev.target:IsInvulnerable()
    then
        local dPrev = U.Dist2D(bLoc, prev.target:GetLocation())
        if dPrev <= 1850 and not isUnderEnemyTower(bot, prev.target:GetLocation()) then
            prev.moveLoc = prev.target:GetLocation()
            return math.max(0.84, (prev.desire or 0.86) - 0.02), prev
        end
    end

    botPlans[pid] = nil
    return 0.0, nil
end

-- Executes Attack / Teamfight Movement with Clean Orb-Walking & Backline Spacing!
function CMM.ExecuteAttackOrTeamfight(bot, plan)
    if not U.IsValidUnit(bot) or not plan then return false end
    -- Never interrupt an in-progress spell cast, channel, or ability walk-up!
    if (bot.IsChanneling and bot:IsChanneling())
        or (bot.IsCastingAbility and bot:IsCastingAbility())
        or (bot.IsUsingAbility and bot:IsUsingAbility())
    then
        return true
    end

    local target = plan.target
    local bLoc   = bot:GetLocation()

    if target and U.IsValidEnemy(target) and not target:IsInvulnerable() then
        bot:SetTarget(target)
        local tLoc = target:GetLocation()
        local dist = U.Dist2D(bLoc, tLoc)
        local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150

        -- Clean orb-walking / backline kiting between auto-attacks.
        -- NOTE: Valve's `bot:GetLastAttackTime()` uses `GameTime()`, NOT `DotaTime()`!
        local nowGame = (GameTime and GameTime()) or getNow()
        local lastAtk = (bot.GetLastAttackTime and bot:GetLastAttackTime()) or 0
        local atkPt   = (bot.GetAttackPoint and bot:GetAttackPoint()) or 0.35
        local secPerA = (bot.GetSecondsPerAttack and bot:GetSecondsPerAttack()) or 1.0
        local sinceA  = nowGame - lastAtk
        local inBackswing = (lastAtk > 0) and (sinceA > atkPt + 0.04) and (sinceA < secPerA * 0.78)

        local enemyTeam = (bot:GetTeam() == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
        local enemyFountain = U.GetTeamFountain(enemyTeam)
        local targetFleeing = (target.IsFacingLocation and target:IsFacingLocation(enemyFountain, 70)) == true

        if inBackswing then
            -- Ranged backliner kites back if melee enemy is in their face
            if atkRange >= 420 and ((target.GetAttackRange and target:GetAttackRange()) or 150) <= 300
                and dist < 320 and U.GetHealthPct(bot) < 0.78 then
                bot:Action_MoveToLocation(U.PointTowards(bLoc, U.GetTeamFountain(bot:GetTeam()), 240))
                return true
            -- Melee hero orb-walks ahead ONLY when enemy is actually fleeing away!
            elseif atkRange < 350 and targetFleeing and dist > math.max(120, atkRange - 15) and dist < 480 then
                bot:Action_MoveToLocation(U.PointTowards(tLoc, enemyFountain, 130))
                return true
            end
        end

        if dist > atkRange + 320 and targetFleeing then
            -- Cut off fleeing enemy's retreat route toward their fountain so they can't escape!
            local cutOff = U.PointTowards(tLoc, enemyFountain, math.min(200, dist * 0.22))
            bot:Action_MoveToLocation(cutOff)
            return true
        end

        bot:Action_AttackUnit(target, false)
        return true
    elseif plan.moveLoc then
        bot:Action_MoveToLocation(plan.moveLoc)
        return true
    end

    return false
end

--------------------------------------------------------------------------------
-- 2. DEDICATED GANK MODE (wired into mode_roam_generic.lua -> BOT_MODE_ROAM)
--    ZERO aimless wandering & ZERO premature early rotations!
--      * Cores (Pos 2/3) stay in lane for XP until 7:30 AND Level 6+ (unless Smoked/Power Rune!)
--      * Pos 4 holds lane until 6:00 unless Power Rune/Smoke
--      * When BEHIND, refuses non-Smoke solo hunting unless strict +2 numbers ambush!
--
--    Returns: { active = bool, desire = number, target = unit, moveLoc = Vector, reason = string }
--------------------------------------------------------------------------------
function CMM.EvaluateGank(bot, posRole)
    local none = { active = false, desire = 0, reason = "no_gank_target" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end

    local now = getNow()
    local lvl = (bot.GetLevel and bot:GetLevel()) or 1
    local isSmoked = bot:HasModifier("modifier_smoke_of_deceit")
    local hasPowerRune = bot:HasModifier("modifier_rune_haste")
        or bot:HasModifier("modifier_rune_doubledamage")
        or bot:HasModifier("modifier_rune_invis")

    -- PRO LANE XP DISCIPLINE: Never rotate out of lane prematurely!
    if now < 360 then return none end -- Nobody roams before 6:00!
    if (posRole == 2 or posRole == 3) and (now < 450 or lvl < 6) and not (isSmoked or hasPowerRune) then
        return none -- Cores stay in lane for Level 6 / 7:30 XP timing!
    end
    if posRole == 1 and not (isSmoked or hasPowerRune) then return none end
    if posRole == 5 and not isSmoked then return none end

    if U.GetHealthPct(bot) < 0.65 or U.GetManaPct(bot) < 0.38 then return none end

    -- If enemies are ALREADY right here (<1400u), Attack/Teamfight mode handles it!
    local closeEnemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    if #closeEnemies >= 1 then return none end

    local team = bot:GetTeam()
    local st = MS.GetState(team)
    if st.posture == "DEFEND_BASE" and (st.enemiesAtBase or 0) >= 1 then return none end
    local isBehind = (st.posture == "BEHIND" or st.posture == "DEFEND_BASE")

    local bLoc = bot:GetLocation()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local enemyFountain = U.GetTeamFountain(enemyTeam)

    local allEnemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
    local allAllies  = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    if #allEnemies == 0 then return none end

    local maxGankRange = isSmoked and 3800 or (hasPowerRune and 3400 or 2800)
    local bestTarget, bestScore = nil, 0

    for i = 1, #allEnemies do
        local e = allEnemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable() then
            local eLoc = e:GetLocation()
            local dist = U.Dist2D(bLoc, eLoc)
            if dist >= 1100 and dist <= maxGankRange and U.Dist2D(eLoc, enemyFountain) > 2600 then
                -- Count enemies near target vs allies already near target
                local eNear, aNear = 0, 0
                for j = 1, #allEnemies do
                    if j ~= i and U.IsValidEnemy(allEnemies[j]) and U.Dist2D(eLoc, allEnemies[j]:GetLocation()) <= 1500 then
                        eNear = eNear + 1
                    end
                end
                for j = 1, #allAllies do
                    local a = allAllies[j]
                    if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team
                        and U.Dist2D(eLoc, a:GetLocation()) <= 1600 then
                        aNear = aNear + 1
                    end
                end

                local tHp = U.GetHealthPct(e)
                local reqLead = isBehind and 2 or 1
                local outnumberedWin = (1 + aNear) >= (1 + eNear + reqLead)
                local soloKillable   = (not isBehind) and (eNear == 0 and (tHp < 0.56 or isSmoked or hasPowerRune))
                -- Before 8:00, Pos 4 only leaves lane for a clear kill (<58% HP or Smoke/Power Rune)
                local earlyGateOk = (now >= 480) or isSmoked or hasPowerRune or (tHp < 0.58)
                if earlyGateOk and (outnumberedWin or soloKillable) then
                    local score = 60 + (1.0 - tHp) * 55 + aNear * 25 - eNear * 35 - (dist / 55.0)
                    if isSmoked then score = score + 22 end
                    if hasPowerRune then score = score + 18 end
                    if score > bestScore then
                        bestScore  = score
                        bestTarget = e
                    end
                end
            end
        end
    end

    if bestTarget and bestScore >= 45 then
        local eLoc = bestTarget:GetLocation()
        -- Cut off behind enemy toward enemy fountain (true flanking gank angle!)
        local interceptLoc = U.PointTowards(eLoc, enemyFountain, 360)
        local dynMod = CMM.GetDynamicDesireMod(bot, posRole, "gank")
        local gDesire = math.max(0.66, math.min(0.86, (isSmoked and 0.84 or 0.78) + dynMod * 0.55))
        return {
            active  = true,
            desire  = gDesire,
            target  = bestTarget,
            moveLoc = interceptLoc,
            reason  = isSmoked and "smoke_gank_isolated" or "high_value_gank",
        }
    end
    return none
end

--------------------------------------------------------------------------------
-- 3. DEDICATED SUPPORT MODE (wired into mode_team_roam_generic.lua)
--    Stops Pos 4/5 supports from wandering aimlessly across the map!
--    After laning, supports ESCORT & PROTECT their active core (Pos 1/2/3)
--    from clean backline spacing (450-650u toward fountain) so they are ALWAYS
--    present to save, disable, and turn every skirmish into a won teamfight!
--
--    Returns: { active = bool, desire = number, core = unit, moveLoc = Vector, reason = string }
--------------------------------------------------------------------------------
function CMM.EvaluateSupport(bot, posRole, isLaning)
    local none = { active = false, desire = 0, reason = "not_support_escort" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end
    if posRole ~= 4 and posRole ~= 5 then return none end
    if isLaning then return none end -- Laning phase handled by lane positioning + laning_brain
    if U.GetHealthPct(bot) < 0.25 then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local fountain = U.GetTeamFountain(team)

    -- Pick the best active allied core to shadow & protect (prefer pushing/fighting/forward cores!)
    local allAllies = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    local bestCore, bestScore = nil, -9999

    for i = 1, #allAllies do
        local a = allAllies[i]
        if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team then
            local aLoc = a:GetLocation()
            local dist = U.Dist2D(bLoc, aLoc)
            -- Don't escort a hero sitting in fountain
            if U.Dist2D(aLoc, fountain) > 1800 and dist <= 4800 then
                local nw  = (a.GetNetWorth and a:GetNetWorth()) or ((a.GetLevel and a:GetLevel() or 1) * 500)
                local sc  = nw * 0.01 - dist * 0.018
                local mode = a.GetActiveMode and a:GetActiveMode() or 0
                -- Strongly prefer escorting a core who is attacking, pushing, defending, or Roshaning!
                if mode == BOT_MODE_ATTACK or mode == BOT_MODE_TEAM_ROAM then sc = sc + 90
                elseif mode == BOT_MODE_PUSH_TOWER_TOP or mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT then sc = sc + 65
                elseif mode == BOT_MODE_ROSHAN then sc = sc + 75 end
                -- Pos 5 slightly prefers protecting highest-networth carry; Pos 4 prefers playmaking core
                if posRole == 5 then sc = sc + nw * 0.005 end
                if sc > bestScore then
                    bestScore = sc
                    bestCore  = a
                end
            end
        end
    end

    if not bestCore then return none end

    local cLoc = bestCore:GetLocation()
    local distToCore = U.Dist2D(bLoc, cLoc)

    -- Already in clean support backline pocket (320-680u behind core)? Yield so support can auto-attack/cast/stack!
    if distToCore <= 620 and distToCore >= 260 then
        return none
    end

    -- Stand 460u behind the core toward our fountain (safe from AoE initiation, in range for Grave/Glimmer/Hex!)
    local escortLoc = U.PointTowards(cLoc, fountain, 460)
    local baseSup = (distToCore > 1400) and 0.75 or 0.71
    if bestCore.GetActiveMode and bestCore:GetActiveMode() == BOT_MODE_ATTACK then
        baseSup = 0.81 -- Hustle to back up a fighting core!
    end
    local dynMod = CMM.GetDynamicDesireMod(bot, posRole, "support")
    local desire = math.max(0.65, math.min(0.85, baseSup + dynMod * 0.45))

    return {
        active  = true,
        desire  = desire,
        core    = bestCore,
        moveLoc = escortLoc,
        reason  = "support_escort_core",
    }
end

return CMM
