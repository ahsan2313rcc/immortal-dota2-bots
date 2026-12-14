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

-- Exact escalating defense desire bonus by threatened structure tier:
--   T1 (+0.00, okay to trade/give up if doomed), T2 (+0.05), T3/Rax (+0.15),
--   T4 Base Twin Towers (+0.30), Ancient (+0.50)
TD.TIER_DESIRE_BONUS = {
    [1] = 0.00, -- Tier 1 outer tower
    [2] = 0.05, -- Tier 2 tower
    [3] = 0.15, -- Tier 3 high-ground tower & lane Barracks
    [4] = 0.30, -- Tier 4 Base Twin Towers (TOWER_BASE_1 / TOWER_BASE_2)
    [5] = 0.50, -- Ancient
}

local function getLaneStructures(team, lane)
    if not GetTower then return nil, 5 end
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
    -- Check lane barracks (High-Ground Tier 3 equivalent)
    if GetBarracks then
        local meleeRax = (lane == LANE_TOP and BARRACKS_TOP_MELEE)
            or (lane == LANE_MID and BARRACKS_MID_MELEE) or BARRACKS_BOT_MELEE
        local rax = GetBarracks(team, meleeRax)
        if U.IsValidUnit(rax) then
            return rax, 3
        end
    end
    -- Check Tier 4 Base Twin Towers!
    local t4a = TOWER_BASE_1 and GetTower(team, TOWER_BASE_1) or nil
    if U.IsValidUnit(t4a) then return t4a, 4 end
    local t4b = TOWER_BASE_2 and GetTower(team, TOWER_BASE_2) or nil
    if U.IsValidUnit(t4b) then return t4b, 4 end

    -- Ancient (Tier 5 -> +0.50!)
    local anc = GetAncient and GetAncient(team) or nil
    if U.IsValidUnit(anc) then
        return anc, 5
    end
    return nil, 5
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
-- Public API: Evaluate Tower / High-Ground / Base Defense Desire
-- Escalates cleanly as deeper tiers are threatened & more towers are destroyed:
--   T1 (+0.00) -> T2 (+0.05) -> T3/Rax (+0.15) -> T4 (+0.30) -> Ancient (+0.50)
--   + destroyed-tower cumulative bonus (+0.015 per lost allied tower, max +0.12)
--   + dynamic Role / Game Position / Net Worth / Time scaling!
-- Returns: (adjustedDesire, overridePlan|nil)
--------------------------------------------------------------------------------
function TD.EvaluateDefense(bot, lane, baseDesire, posRole)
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

    -- 1. SMART GIVE-UP RULE: Only abandon a truly doomed <18% HP Tier 1 tower with 3+ enemies and 0 defenders!
    if tier == 1 and structHpPct < 0.18 and eNear >= 3 and aNear == 0 then
        if distToStruct > 1200 or U.GetHealthPct(bot) < 0.65 then
            return 0.05, { kind = "give_up_t1" }
        end
    end

    -- Compute exact escalating threshold:
    -- Base (0.62 hero / 0.56 wave) + Tier Bonus (T1:0, T2:+0.05, T3:+0.15, T4:+0.30, Ancient:+0.50)
    -- + Lost-Towers Escalation (+0.01 per destroyed allied tower, capped at +0.11)
    -- + Dynamic Role / Game Position / Net Worth / Time scaling!
    local tierBonus = TD.TIER_DESIRE_BONUS[tier] or 0.0
    local lostTowers = math.max(0, 11 - (st.allyTowers or 11))
    local lostTowerBonus = math.min(0.11, lostTowers * 0.01)

    local dynMod = 0.0
    local okCMM, CMM = pcall(require, GetScriptDirectory() .. "/ImmortalAI/combat_modes")
    if okCMM and CMM and CMM.GetDynamicDesireMod then
        dynMod = CMM.GetDynamicDesireMod(bot, posRole, "defend")
    end

    -- 2. ALL-HANDS HIGH-GROUND / BASE DEFENSE (Tier 3/Rax +0.15, Tier 4 +0.30, Ancient +0.50)
    if tier >= 3 and (eNear >= 1 or cNear >= 4) then
        local baseThreat = (eNear >= 1) and 0.64 or 0.58
        if eNear >= 2 then baseThreat = baseThreat + 0.03 end
        if tier == 3 and eNear >= 1 then baseThreat = baseThreat + 0.05 end -- HG defense urgency
        local tierCap = (tier == 3 and 0.94) or (tier == 4 and 0.97) or 1.00
        local desire = math.max(0.75, math.min(tierCap, baseThreat + tierBonus + lostTowerBonus + dynMod * 0.5))
        if tier == 3 and eNear >= 1 then desire = math.max(desire, 0.90) end
        if tier == 4 and eNear >= 1 then desire = math.max(desire, 0.96) end
        if tier == 5 and eNear >= 1 then desire = 1.00 end

        -- Auto-TP when enemy HEROES hit Ancient/T4 (>=1) or T3/Rax (>=2), far away (>=3200u), <3 defenders
        local urgentHeroSiege = (tier >= 4 and eNear >= 1) or (tier == 3 and eNear >= 2)
        local tp = U.GetTPScroll(bot)
        if urgentHeroSiege and tp and distToStruct >= 3200 and aNear < 3 and U.GetHealthPct(bot) >= 0.50 then
            local tpLoc = U.PointTowards(sLoc, U.GetTeamFountain(team), 320)
            return desire, {
                kind   = "tp_defend",
                item   = tp,
                loc    = tpLoc,
                struct = struct,
                tier   = tier,
                eNear  = eNear,
                cNear  = cNear,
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

    -- 3. Active Tier 1 (+0.00, "maybe okay") / Tier 2 (+0.05) defense with lost-tower & role/time/NW scaling!
    if eNear >= 1 and distToStruct <= (tier == 2 and 4400 or 3800) then
        local baseOuter = (st.posture == "DOMINATING" or (aNear + 1) >= eNear) and 0.64 or 0.60
        local tierCap = (tier == 1) and 0.78 or 0.86
        local defendDesire = math.max(0.55, math.min(tierCap, baseOuter + tierBonus + lostTowerBonus + dynMod * 0.5))
        return math.max(baseDesire or 0, defendDesire), {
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
-- Decisively engages & initiates on enemy pushers BEFORE the tower falls when
-- ahead or matched in numbers (fixes OHA's passive behind-T3 wait!), clears
-- siege/lane creeps attacking the tower, and times Glyph cleanly.
--------------------------------------------------------------------------------
function TD.ExecuteDefense(bot, lane, plan)
    if not U.IsValidUnit(bot) or not plan then return false end
    if plan.kind == "give_up_t1" then return false end

    -- 1. Urgent Auto-TP to threatened High Ground / Ancient
    if plan.kind == "tp_defend" and plan.item and plan.loc then
        if plan.item:IsFullyCastable() then
            bot:Action_UseAbilityOnLocation(plan.item, plan.loc)
            return true
        end
    end

    local struct = plan.struct
    if not U.IsValidUnit(struct) then return false end
    local team = bot:GetTeam()
    local st = MS.GetState(team)

    -- 2. Smart Glyph: protect Tier 2 / Tier 3 / Barracks / Ancient actively taking hero damage!
    if plan.tier >= 2 and U.GetHealthPct(struct) < 0.60 and (plan.eNear >= 1 or plan.cNear >= 3) then
        if GetGlyphCooldown and GetGlyphCooldown() <= 0 then
            if struct.TimeSinceDamagedByAnyHero and struct:TimeSinceDamagedByAnyHero() < 3.0 then
                bot:ActionImmediate_Glyph()
            end
        end
    end

    local sLoc = struct:GetLocation()
    local bLoc = bot:GetLocation()
    local distToStruct = U.Dist2D(bLoc, sLoc)

    -- 3. DECISIVE PRE-FALL ENGAGEMENT: Initiate & fight enemies hitting our tower BEFORE it dies!
    --    Fixes stock OHA's aba_defend.lua bug where bots wait 200u behind T3 until the tower falls!
    if distToStruct <= 1650 and U.GetHealthPct(bot) >= 0.35 then
        local nearEnemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
        local nearAllies  = bot:GetNearbyHeroes(1550, false, BOT_MODE_NONE) or {}
        local allyCnt  = math.max(1, #nearAllies)
        local enemyCnt = #nearEnemies

        if enemyCnt >= 1 then
            local canFight = (st.posture == "DOMINATING")
                or (allyCnt >= enemyCnt)
                or (plan.tier >= 3 and allyCnt >= 2)
                or (enemyCnt == 1 and U.GetHealthPct(bot) >= 0.50)

            if canFight then
                local focusTarget = TFC.SelectTeamfightFocus(bot, nearEnemies, nearAllies)
                if focusTarget and U.IsValidEnemy(focusTarget)
                    and U.Dist2D(focusTarget:GetLocation(), sLoc) <= 1450
                    and U.Dist2D(bLoc, focusTarget:GetLocation()) <= 1350 then
                    bot:SetTarget(focusTarget)
                    bot:Action_AttackUnit(focusTarget, false)
                    return true
                end
            end
        end

        -- 4. Clear enemy creeps hitting the tower immediately (protects tower HP & triggers Backdoor!)
        local enemyCreeps = bot:GetNearbyLaneCreeps(1100, true) or {}
        local bestCreep, bestScore = nil, -9999
        for i = 1, #enemyCreeps do
            local c = enemyCreeps[i]
            if U.IsValidEnemy(c) and U.Dist2D(c:GetLocation(), sLoc) <= 950 then
                local sc = 100 - U.Dist2D(bLoc, c:GetLocation()) * 0.05
                if string.find(c:GetUnitName() or "", "siege") then sc = sc + 90 end
                if sc > bestScore then
                    bestScore = sc
                    bestCreep = c
                end
            end
        end
        if bestCreep then
            bot:Action_AttackUnit(bestCreep, true)
            return true
        end
    end

    -- Hand off long-distance movement to OHA's Defend.DefendThink(bot, lane)
    return false
end

return TD
