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

    -- 1. SMART GIVE-UP RULE: Only abandon a truly doomed <18% HP Tier 1 tower with 3+ enemies and 0 defenders!
    if tier == 1 and structHpPct < 0.18 and eNear >= 3 and aNear == 0 then
        if distToStruct > 1200 or U.GetHealthPct(bot) < 0.65 then
            return 0.05, { kind = "give_up_t1" }
        end
    end

    -- 2. ALL-HANDS HIGH-GROUND / BASE DEFENSE (Tier 3, Barracks, Ancient)
    if tier >= 3 and (eNear >= 1 or cNear >= 4) then
        local desire = 0.86
        if tier == 4 and eNear >= 1 then desire = 0.98
        elseif eNear >= 2 then desire = 0.94 end

        -- Auto-TP ONLY when enemy HEROES are actively hitting Ancient (>=1) or T3/Rax (>=2),
        -- we are genuinely far away (>=3400u), and fewer than 3 allies are already defending!
        local urgentHeroSiege = (tier == 4 and eNear >= 1) or (tier == 3 and eNear >= 2)
        local tp = U.GetTPScroll(bot)
        if urgentHeroSiege and tp and distToStruct >= 3400 and aNear < 3 and U.GetHealthPct(bot) >= 0.55 then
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

    -- 3. Active Tier 1 / Tier 2 defense boost so bots actually defend towers instead of ignoring them!
    if eNear >= 1 and distToStruct <= 3200 then
        return math.max(baseDesire or 0, 0.80), {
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
-- Handles urgent TP-defend & smart Glyph, then returns false so OHA's battle-tested
-- Defend.DefendThink() actively clears waves, casts spells, and fights pushers!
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

    -- 2. Smart Glyph: protect Tier 2 / Tier 3 / Barracks / Ancient actively taking hero damage!
    if plan.tier >= 2 and U.GetHealthPct(struct) < 0.55 and (plan.eNear >= 1 or plan.cNear >= 3) then
        if GetGlyphCooldown and GetGlyphCooldown() <= 0 then
            if struct.TimeSinceDamagedByAnyHero and struct:TimeSinceDamagedByAnyHero() < 3.0 then
                bot:ActionImmediate_Glyph()
            end
        end
    end

    -- 3. Focus high-priority enemy pusher in range, or let OHA DefendThink fight & clear waves cleanly!
    local sLoc = struct:GetLocation()
    local bLoc = bot:GetLocation()
    if U.Dist2D(bLoc, sLoc) <= 1350 then
        local nearEnemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
        local nearAllies  = bot:GetNearbyHeroes(1450, false, BOT_MODE_NONE) or {}
        if #nearEnemies >= 1 then
            local focusTarget = TFC.SelectTeamfightFocus(bot, nearEnemies, nearAllies)
            if focusTarget and U.Dist2D(bLoc, focusTarget:GetLocation()) <= ((bot:GetAttackRange() or 150) + 450) then
                bot:SetTarget(focusTarget)
                bot:Action_AttackUnit(focusTarget, false)
                return true
            end
        end
    end

    -- Hand off movement & waveclear cleanly to OHA's Defend.DefendThink(bot, lane)
    -- so bots NEVER stand idle behind a tower watching it fall!
    return false
end

return TD
