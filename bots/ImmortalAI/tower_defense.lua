--------------------------------------------------------------------------------
-- ImmortalAI: Coordinated Tower & High-Ground Defense Engine
-- Upgrades OHA's mode_defend_tower_{top,mid,bot}_generic.lua with:
--   1. Smart "Defend vs Give Up" Decision: abandons doomed <22% HP Tier 1
--      towers when 3+ enemies are on it with <=1 defender (zero 1v4 feeding!).
--   2. All-Hands High-Ground (Tier 3 / Barracks / Ancient) Defense + Auto-TP!
--   3. High-Ground Positioning Discipline: holds BEHIND Tier 3 toward our
--      Ancient (never walks down the ramp into 5 enemies when behind!).
--   4. Wave-Clear First (triggers Backdoor Protection during base sieges!).
--   5. Smart Glyph Timing (never wastes Glyph on dead T1s with no defenders).
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local TFC = require(GetScriptDirectory() .. "/ImmortalAI/teamfight_and_chase")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")

local TD = {}

local function getLaneStructures(team, lane)
    if not GetTower then return nil, 4 end
    local ids
    if lane == LANE_TOP then
        ids = { TOWER_TOP_1, TOWER_TOP_2, TOWER_TOP_3 }
    elseif lane == LANE_MID then
        ids = { TOWER_MID_1, TOWER_MID_2, TOWER_MID_3 }
    else
        ids = { TOWER_BOT_1, TOWER_BOT_2, TOWER_BOT_3 }
    end
    for tier = 1, 3 do
        local t = GetTower(team, ids[tier])
        if U.IsValidUnit(t) then
            return t, tier
        end
    end
    -- Check lane barracks / ancient
    if GetBarracks then
        local meleeRax = (lane == LANE_TOP and BARRACKS_TOP_MELEE)
            or (lane == LANE_MID and BARRACKS_MID_MELEE) or BARRACKS_BOT_MELEE
        local rax = GetBarracks(team, meleeRax)
        if U.IsValidUnit(rax) then
            return rax, 3
        end
    end
    local anc = GetAncient and GetAncient(team) or nil
    if U.IsValidUnit(anc) then
        return anc, 4
    end
    return nil, 4
end

local function countUnitsNear(unitList, loc, radius, realHeroesOnly)
    local cnt = 0
    if not unitList then return 0 end
    for i = 1, #unitList do
        local u = unitList[i]
        if U.IsValidUnit(u) and U.Dist2D(u:GetLocation(), loc) <= radius then
            if (not realHeroesOnly) or (U.IsRealHero(u) and u:CanBeSeen()) then
                cnt = cnt + 1
            end
        end
    end
    return cnt
end

--------------------------------------------------------------------------------
-- Public API: Evaluate Tower / High-Ground Defense Desire Adjustment
-- Returns: (adjustedDesire, overridePlan|nil)
--------------------------------------------------------------------------------
function TD.EvaluateDefense(bot, lane, baseDesire)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then
        return baseDesire or 0, nil
    end

    local team = bot:GetTeam()
    local struct, tier = getLaneStructures(team, lane)
    if not U.IsValidUnit(struct) then
        return baseDesire or 0, nil
    end

    local sLoc = struct:GetLocation()
    local bLoc = bot:GetLocation()
    local distToStruct = U.Dist2D(bLoc, sLoc)
    local structHpPct  = U.GetHealthPct(struct)
    local st = MS.GetState(team)

    local enemyHeroes = (GetUnitList and UNIT_LIST_ENEMY_HEROES) and (GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}) or {}
    local allyHeroes  = (GetUnitList and UNIT_LIST_ALLIED_HEROES) and (GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}) or {}
    local enemyCreeps = (GetUnitList and UNIT_LIST_ENEMY_CREEPS) and (GetUnitList(UNIT_LIST_ENEMY_CREEPS) or {}) or {}

    local eNear = countUnitsNear(enemyHeroes, sLoc, 1450, true)
    local aNear = countUnitsNear(allyHeroes,  sLoc, 1650, false)
    local cNear = countUnitsNear(enemyCreeps, sLoc, 1100, false)

    -- Nothing threatening this lane's front structure
    if eNear == 0 and cNear == 0 then
        return baseDesire or 0, nil
    end

    -- 1. SMART GIVE-UP RULE: Don't chain-feed into a doomed Tier 1 tower!
    if tier == 1 and structHpPct < 0.25 and eNear >= 3 and aNear <= 1 then
        if distToStruct > 900 or U.GetHealthPct(bot) < 0.70 then
            return 0.05, { kind = "give_up_t1" }
        end
    end

    -- 2. ANTI-TRICKLE RULE ON TIER 2: When behind, never walk 1v4 into a T2 siege!
    if tier == 2 and (st.posture == "BEHIND" or st.posture == "DEFEND_BASE")
        and eNear >= 3 and aNear <= 1 and distToStruct > 1200 then
        -- Wait for teammates or defend high ground instead of feeding 1v4
        return math.min(baseDesire or 0, 0.25), nil
    end

    -- 3. ALL-HANDS HIGH-GROUND / BASE DEFENSE (Tier 3, Barracks, Ancient)
    if tier >= 3 and (eNear >= 1 or cNear >= 3) then
        local desire = 0.88
        if tier == 4 then desire = 0.98
        elseif eNear >= 2 then desire = 0.94 end

        -- Auto-TP immediately if far from threatened High Ground / Ancient!
        local tp = U.GetTPScroll(bot)
        if tp and distToStruct >= 2200 and U.GetHealthPct(bot) >= 0.45 then
            local tpLoc = U.PointTowards(sLoc, U.GetTeamFountain(team), 320)
            return desire, {
                kind   = "tp_defend",
                item   = tp,
                loc    = tpLoc,
                struct = struct,
                tier   = tier,
            }
        end

        return math.max(baseDesire or 0, desire), {
            kind   = "high_ground_hold",
            struct = struct,
            tier   = tier,
            eNear  = eNear,
            aNear  = aNear,
            cNear  = cNear,
        }
    end

    -- 4. Standard Tier 1 / Tier 2 active defense boost when we CAN win the defense
    if eNear >= 1 and (aNear + 1) >= eNear and distToStruct <= 2800 then
        return math.max(baseDesire or 0, 0.78), {
            kind   = "tower_defend",
            struct = struct,
            tier   = tier,
            eNear  = eNear,
            aNear  = aNear,
            cNear  = cNear,
        }
    end

    return baseDesire or 0, nil
end

--------------------------------------------------------------------------------
-- Public API: Execute Smart Tower & High-Ground Defense Micro
-- Returns true if ImmortalAI handled this defense tick cleanly
--------------------------------------------------------------------------------
function TD.ExecuteDefense(bot, lane, plan)
    if not U.IsValidUnit(bot) or not plan then return false end
    if plan.kind == "give_up_t1" then return false end

    local team = bot:GetTeam()
    local fountain = U.GetTeamFountain(team)

    -- 1. Urgent Auto-TP to High Ground / Ancient
    if plan.kind == "tp_defend" and plan.item and plan.loc then
        if plan.item:IsFullyCastable() then
            bot:Action_UseAbilityOnLocation(plan.item, plan.loc)
            return true
        end
    end

    local struct = plan.struct
    if not U.IsValidUnit(struct) then return false end
    local sLoc = struct:GetLocation()
    local bLoc = bot:GetLocation()
    local st = MS.GetState(team)

    -- 2. Smart Glyph: protect Tier 2 / Tier 3 / Barracks / Ancient when under heavy attack!
    if plan.tier >= 2 and U.GetHealthPct(struct) < 0.55 and (plan.eNear >= 1 or plan.cNear >= 3) then
        if GetGlyphCooldown and GetGlyphCooldown() <= 0 then
            if struct.TimeSinceDamagedByAnyHero and struct:TimeSinceDamagedByAnyHero() < 3.0 then
                bot:ActionImmediate_Glyph()
            end
        end
    end

    -- Hero-Specific High-Ground Defense Anchor:
    --   * waveclear_defender    (KotL, Sniper, Lina, Jakiro, Medusa, Bex): hold deep 520u behind T3 nuking waves!
    --   * counter_init_defender (Enigma, ES, Tide, Magnus, Mars, WW, Largo): stage off-angle behind T3 for 3-man counter-init!
    --   * frontline_defender    : anchor 260u behind T3 protecting ranged backliners!
    local prof = HMP.GetProfile(bot)
    local backDist = (plan.tier >= 3) and 380 or 300
    if prof.defendStyle == "waveclear_defender" then
        backDist = (plan.tier >= 3) and 520 or 420
    elseif prof.defendStyle == "frontline_defender" then
        backDist = (plan.tier >= 3) and 260 or 220
    end
    local safeAnchor = U.PointTowards(sLoc, fountain, backDist)
    if prof.defendStyle == "counter_init_defender" and plan.tier >= 3 then
        -- Perpendicular off-angle behind high ground so enemy initiation can't catch us alongside our carry!
        local dx = fountain.x - sLoc.x
        local dy = fountain.y - sLoc.y
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1 then
            safeAnchor = Vector(safeAnchor.x - (dy / len) * 280, safeAnchor.y + (dx / len) * 280, safeAnchor.z or 256)
        end
    end

    -- Walk to defense anchor first if far away
    if U.Dist2D(bLoc, sLoc) > 1250 then
        bot:Action_MoveToLocation(safeAnchor)
        return true
    end

    -- 3. HIGH-GROUND DISCIPLINE: Clear enemy lane/siege creeps FIRST to activate Backdoor Protection!
    -- Waveclear defenders ALWAYS prioritize clearing waves even on Tier 2!
    local enemyCreeps = bot:GetNearbyLaneCreeps(1150, true) or {}
    local shouldPrioritizeWave = (plan.tier >= 3 and (plan.eNear >= 2 or st.posture == "DEFEND_BASE"))
        or (prof.defendStyle == "waveclear_defender" and plan.tier >= 2)
    if shouldPrioritizeWave and #enemyCreeps >= 1 then
        local bestCreep, bestCreepScore = nil, -9999
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if U.IsValidEnemy(c) and U.Dist2D(c:GetLocation(), sLoc) <= 950 then
                local sc = 100 - U.Dist2D(bLoc, c:GetLocation()) * 0.05
                if string.find(c:GetUnitName() or "", "siege") then sc = sc + 80 end
                if sc > bestCreepScore then
                    bestCreepScore = sc
                    bestCreep = c
                end
            end
        end
        if bestCreep then
            bot:Action_AttackUnit(bestCreep, true)
            return true
        end
    end

    -- 4. Focus the enemy hero assaulting our tower (using Teamfight Focus Priority!)
    local nearEnemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local nearAllies  = bot:GetNearbyHeroes(1450, false, BOT_MODE_NONE) or {}

    if #nearEnemies >= 1 then
        -- Counter-initiators hold their off-angle on T3 until enemy commits close (<850u) or we outnumber them
        local focusTarget = TFC.SelectTeamfightFocus(bot, nearEnemies, nearAllies)
        if focusTarget then
            local fLoc = focusTarget:GetLocation()
            local distTargetFromStruct = U.Dist2D(fLoc, sLoc)
            local canReachSafely = distTargetFromStruct <= ((bot:GetAttackRange() or 150) + 550)
                or (#nearAllies >= #nearEnemies)
            if prof.defendStyle == "counter_init_defender" and plan.tier >= 3
                and distTargetFromStruct > 820 and #nearAllies < #nearEnemies then
                canReachSafely = false
            end
            if canReachSafely then
                bot:Action_AttackUnit(focusTarget, true)
                return true
            end
        end
    end

    -- 5. Hold the safe hero-specific High-Ground anchor behind the tower!
    bot:Action_MoveToLocation(safeAnchor)
    return true
end

return TD
