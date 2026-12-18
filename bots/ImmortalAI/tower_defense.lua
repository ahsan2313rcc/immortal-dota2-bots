--------------------------------------------------------------------------------
-- ImmortalAI: Pro-Level Coordinated Tower & High-Ground Defense Engine
-- Upgrades OHA's mode_defend_tower_{top,mid,bot}_generic.lua to mimic pro teams:
--   1. Pro Strategic Tower Valuation:
--        * Mid T1       -> Highest-value outer tower (river, Roshan, Triangle, TP anchor)
--        * Safelane T1  -> High early value (protects Pos 1 jungle/lotus; Pos 2/4/5 rotate)
--        * Offlane T1   -> Defend when squad can win fight; trade if 4+ enemies commit
--        * Mid & Triangle T2 -> Critical Outpost/Tormentor/Ancient-camp anchors (4-5 man rally!)
--        * T3/Rax/T4/Ancient -> All-hands High-Ground & Base defense
--   2. Team Defense Squad Coordinator (`computeDefenseSquad`):
--        * Assigns the exact right number of defenders (`requiredDefenders`) ranked by
--          arrival time (walking or TP), role (Pos 4/5/2/3 first, Pos 1 when nearby/mid-late),
--          and HP — so the WHOLE squad rotates/TPs together instead of 1 hero feeding!
--        * Assigns exactly 1 wave-clearer when only creeps/siege catapults hit T1/T2!
--   3. Pro "Defend vs Trade/Give-Up" Discipline:
--        * Abandons doomed <18% HP T1s (or outnumbered non-Mid T1s when squad can't arrive)
--          so teammates trade opposite towers/farm instead of feeding 1v4.
--   4. Coordinated TP-to-Defend Behind Towers (Mid T1, Safelane T1, ALL T2s, T3/Base!):
--        * Channels TP safely 340u BEHIND the tower (toward fountain/trees, never into stuns).
--   5. Anti-1v4 Rally Staging & Pre-Fall Counter-Initiation:
--        * First defender to arrive stages behind tower / clears siege creeps safely until
--          teammates arrive, then ALL defenders counter-initiate TOGETHER before tower falls!
--   6. Pro Glyph Timing (including T1 refresh-Glyph when defenders are rotating/TPing!).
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

local function isSafelane(team, lane)
    if team == TEAM_RADIANT then return lane == LANE_BOT end
    return lane == LANE_TOP
end

local function isOfflane(team, lane)
    if team == TEAM_RADIANT then return lane == LANE_TOP end
    return lane == LANE_BOT
end

-- Pro Strategic Tower Valuation (Mid T1 > Safelane T1 > Offlane T1; Mid/Triangle T2 > Safe T2)
function TD.GetStrategicTowerProfile(team, lane, tier)
    if tier == 1 then
        if lane == LANE_MID then
            return {
                label       = "mid_t1",
                priority    = 0.06,
                maxSquad    = 4,
                allowTP     = true,
                minHpForTP  = 0.24,
                minEnemiesTP = 2,
            }
        elseif isSafelane(team, lane) then
            return {
                label       = "safelane_t1",
                priority    = 0.03,
                maxSquad    = 3,
                allowTP     = true,
                minHpForTP  = 0.28,
                minEnemiesTP = 2,
            }
        else
            return {
                label       = "offlane_t1",
                priority    = 0.00,
                maxSquad    = 3,
                allowTP     = false, -- Only rotate on foot / trade opposite objective if 4-man dove
                minHpForTP  = 0.40,
                minEnemiesTP = 3,
            }
        end
    elseif tier == 2 then
        local highAnchor = (lane == LANE_MID) or isOfflane(team, lane) -- Mid T2 & Triangle/Ancient T2!
        return {
            label       = highAnchor and "key_t2" or "safelane_t2",
            priority    = highAnchor and 0.06 or 0.04,
            maxSquad    = 5,
            allowTP     = true,
            minHpForTP  = 0.20,
            minEnemiesTP = 2,
        }
    end
    return {
        label       = "high_ground",
        priority    = 0.08,
        maxSquad    = 5,
        allowTP     = true,
        minHpForTP  = 0.05,
        minEnemiesTP = 2,
    }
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

local function hasSiegeCreepNear(enemyCreeps, loc, radius)
    if not enemyCreeps then return false end
    for i = 1, #enemyCreeps do
        local c = enemyCreeps[i]
        if U.IsValidUnit(c) and U.Dist2D(c:GetLocation(), loc) <= radius then
            if string.find(c:GetUnitName() or "", "siege") ~= nil then
                return true
            end
        end
    end
    return false
end

local function getHeroRoleSafe(unit, fallbackRole)
    if fallbackRole then return fallbackRole end
    if unit and unit._posRole then return unit._posRole end
    local jMod = package and package.loaded and (package.loaded[GetScriptDirectory() .. "/FunLib/jmz_func"]
        or package.loaded["bots/FunLib/jmz_func"]) or nil
    if jMod and jMod.GetPosition then
        local okP, r = pcall(jMod.GetPosition, unit)
        if okP and type(r) == "number" then return r end
    end
    return 3
end

-- Pro Team Defense Squad Coordinator:
-- Ranks all alive allied heroes for defending `(lane, tier)` and selects the exact
-- optimal squad of `requiredDefenders` so the team arrives TOGETHER (no 1v4 trickling,
-- no 5-man over-rotation for a lone creep wave!).
local function computeDefenseSquad(bot, botRole, team, lane, sLoc, tier, eNear, cNear, allyHeroes, profile)
    local dotaTime = (DotaTime and DotaTime()) or 0
    local required
    if eNear >= 1 then
        if tier == 2 then
            -- Pro rule: bring +1 man advantage to wipe enemy pushes under Tier 2 aura!
            required = math.min(profile.maxSquad, math.max(2, eNear + 1))
        else
            -- Tier 1: match enemy numbers (minimum 2 for Mid/Safe T1 vs >=2 pushers, 1 vs solo pusher)
            required = math.min(profile.maxSquad, (eNear == 1) and 1 or math.max(2, eNear))
        end
    else
        -- Creep-wave / catapult-only threat: assign ONLY 1 wave-clearer!
        required = 1
    end

    local candidates = {}
    local botIncludedInList = false

    local function evalAlly(u, explicitRole)
        if not U.IsValidUnit(u) or not U.IsRealHero(u) then return end
        local hpPct = U.GetHealthPct(u)
        if hpPct < 0.28 then return end

        local dist = U.Dist2D(u:GetLocation(), sLoc)
        local hasTP = (U.GetTPScroll(u) ~= nil)
        local role = getHeroRoleSafe(u, explicitRole)

        -- Estimate effective arrival time (seconds): walking vs TP (3.5s)
        local ms = (u.GetCurrentMovementSpeed and u:GetCurrentMovementSpeed()) or 320
        local walkSec = dist / math.max(250, ms)
        local canUseTP = profile.allowTP and hasTP and dist >= 2600 and hpPct >= 0.52
        -- Pro Pos 1 discipline: carry doesn't TP across the map for an early T1 (<14m)
        -- unless already nearby (<2600u); Pos 2/3/4/5 rotate first!
        if role == 1 and tier == 1 and dotaTime < 14 * 60 then
            canUseTP = false
        end
        local eta = canUseTP and math.min(walkSec, 4.0) or walkSec

        -- Maximum realistic response window: ~13s for T1, ~16s for T2 (or instant via TP!)
        local maxEta = (tier == 2) and 16.0 or 13.0
        if eta > maxEta then return end

        -- Pro defender priority score (higher = preferred for squad):
        -- Closest/fastest responders + supports/mid/offlane first; Pos 1 farms early unless nearby or T2 mid-late!
        local score = 100 - eta * 4.5 + hpPct * 18
        if dist <= 1600 then score = score + 22 end
        if canUseTP then score = score + 10 end
        if eNear >= 1 then
            if role == 4 or role == 5 then score = score + 14
            elseif role == 2 or role == 3 then score = score + 11
            elseif role == 1 then
                if dist <= 2200 or (tier >= 2 and dotaTime >= 16 * 60) then
                    score = score + 8
                else
                    score = score - 18
                end
            end
        else
            -- Creep-wave only: prefer core/wave-clearer closest to tower for free gold/XP!
            if role == 1 or role == 2 or role == 3 then score = score + 10 end
        end

        candidates[#candidates + 1] = {
            unit = u, dist = dist, eta = eta, hasTP = hasTP, canUseTP = canUseTP,
            role = role, score = score,
        }
    end

    for i = 1, #allyHeroes do
        local a = allyHeroes[i]
        if a == bot then
            botIncludedInList = true
            evalAlly(a, botRole)
        else
            evalAlly(a, nil)
        end
    end
    if not botIncludedInList then
        evalAlly(bot, botRole)
    end

    table.sort(candidates, function(a, b) return a.score > b.score end)

    local squadCount = math.min(#candidates, required)
    local inSquad = false
    local myRank = 99
    local myCanTP = false
    for i = 1, squadCount do
        if candidates[i].unit == bot then
            inSquad = true
            myRank = i
            myCanTP = candidates[i].canUseTP
            break
        end
    end

    return {
        inSquad          = inSquad,
        myRank           = myRank,
        myCanTP          = myCanTP,
        required         = required,
        squadCount       = squadCount,
        totalResponders  = #candidates,
    }
end

--------------------------------------------------------------------------------
-- Public API: Evaluate Tower / High-Ground / Base Defense Desire
-- Escalates cleanly as deeper tiers are threatened & more towers are destroyed:
--   T1 (+0.00) -> T2 (+0.05) -> T3/Rax (+0.15) -> T4 (+0.30) -> Ancient (+0.50)
--   + lost-tower escalation + pro team-squad T1/T2 coordination + role/time/NW scaling!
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

    -- Wider early-warning hero detection (1750u) so defenders react BEFORE the tower loses half its HP!
    local eNear = countUnitsNear(enemyHeroes, sLoc, 1750, true)
    local aNear = countUnitsNear(allyHeroes,  sLoc, 1750, false)
    local cNear = countUnitsNear(enemyCreeps, sLoc, 1150, false)
    local hasSiege = hasSiegeCreepNear(enemyCreeps, sLoc, 1150)

    -- Nothing threatening this lane's front structure
    if eNear == 0 and cNear == 0 then
        return baseDesire or 0, nil
    end

    -- 1. PRO GIVE-UP RULE: Abandon a truly doomed <18% HP Tier 1 tower with 3+ enemies and 0 defenders!
    if tier == 1 and structHpPct < 0.18 and eNear >= 3 and aNear == 0 then
        if distToStruct > 1200 or U.GetHealthPct(bot) < 0.65 then
            return 0.05, { kind = "give_up_t1" }
        end
    end

    -- Compute exact escalating threshold:
    -- Tier Bonus (T1:0, T2:+0.05, T3:+0.15, T4:+0.30, Ancient:+0.50)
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
        local baseThreat = (eNear >= 1) and 0.66 or 0.60
        if eNear >= 2 then baseThreat = baseThreat + 0.03 end
        if tier == 3 and eNear >= 1 then baseThreat = baseThreat + 0.05 end -- HG defense urgency
        local tierCap = (tier == 3 and 0.95) or (tier == 4 and 0.98) or 1.00
        local desire = math.max(0.76, math.min(tierCap, baseThreat + tierBonus + lostTowerBonus + dynMod * 0.5))
        if tier == 3 and eNear >= 1 then desire = math.max(desire, 0.91) end
        if tier == 4 and eNear >= 1 then desire = math.max(desire, 0.96) end
        if tier == 5 and eNear >= 1 then desire = 1.00 end

        -- Auto-TP when enemy HEROES hit Ancient/T4 (>=1) or T3/Rax (>=2), far away (>=3200u), <3 defenders
        local urgentHeroSiege = (tier >= 4 and eNear >= 1) or (tier == 3 and eNear >= 2)
        local tp = U.GetTPScroll(bot)
        if urgentHeroSiege and tp and distToStruct >= 3200 and aNear < 3 and U.GetHealthPct(bot) >= 0.50 then
            local tpLoc = U.PointTowards(sLoc, U.GetTeamFountain(team), 340)
            return desire, {
                kind   = "tp_defend",
                item   = tp,
                loc    = tpLoc,
                struct = struct,
                tier   = tier,
                eNear  = eNear,
                aNear  = aNear,
                cNear  = cNear,
                squadCount = 5,
            }
        end

        return math.max(baseDesire or 0, desire), {
            kind   = "high_ground_hold",
            struct = struct,
            tier   = tier,
            eNear  = eNear,
            aNear  = aNear,
            cNear  = cNear,
            squadCount = 5,
        }
    end

    -- 3. PRO COORDINATED TIER 1 & TIER 2 TEAM DEFENSE (Squad Rally + Strategic TP + Wave Clear + Anti-Feed!)
    local profile = TD.GetStrategicTowerProfile(team, lane, tier)
    local squad = computeDefenseSquad(bot, posRole, team, lane, sLoc, tier, eNear, cNear, allyHeroes, profile)

    -- 3a. Enemy HEROES threatening Tier 1 or Tier 2
    if eNear >= 1 then
        -- PRO LANING XP DISCIPLINE (<7:30): Do NOT pull other lanes to a Tier 1 tower just because
        -- 1-2 normal enemy laners are farming lane creeps near the wave! Only trigger cross-lane T1
        -- defense before 7:30 if 3+ enemies are diving/pushing OR the tower is actively taking hero damage!
        local dotaNow = (DotaTime and DotaTime()) or 0
        if tier == 1 and dotaNow < 7.5 * 60 and distToStruct > 1650 then
            local towerDamaged = struct.TimeSinceDamagedByAnyHero and (struct:TimeSinceDamagedByAnyHero() < 4.0) or false
            local realEarlySiege = (eNear >= 3) or (towerDamaged and structHpPct < 0.85) or (structHpPct < 0.68)
            if not realEarlySiege then
                return baseDesire or 0, nil
            end
        end

        -- Pro "Trade Don't Feed" rule: if 3+ enemies commit to an outer T1 and our alive team CANNOT
        -- assemble enough defenders (`totalResponders < eNear - 1`), abandon and trade opposite objectives!
        if tier == 1 and eNear >= 3 and squad.totalResponders < (eNear - 1) and (lane ~= LANE_MID or structHpPct < 0.28) then
            return 0.05, { kind = "give_up_t1" }
        end

        -- Only pull heroes selected in the Defense Squad (plus anyone already standing right under the tower)
        if squad.inSquad or distToStruct <= 1650 then
            -- Base desire beats passive farm (~0.68-0.75) while preserving strict T1 < T2 < T3 < T4 < Ancient!
            local teamRallyBonus = (eNear >= 2 and squad.squadCount >= 2) and 0.06 or 0.0
            local baseOuter = 0.68 + profile.priority + teamRallyBonus
            if st.posture == "DOMINATING" or squad.squadCount >= eNear then
                baseOuter = baseOuter + 0.02
            end
            local tierCap = (tier == 1) and 0.84 or 0.90
            local defendDesire = math.max(0.66, math.min(tierCap, baseOuter + tierBonus + lostTowerBonus + dynMod * 0.45))

            -- PRO TP-TO-DEFEND ON MID T1, SAFELANE T1, AND ALL TIER 2 TOWERS!
            local tp = U.GetTPScroll(bot)
            local wantsOuterTP = profile.allowTP
                and squad.inSquad
                and squad.myCanTP
                and tp ~= nil
                and distToStruct >= 2600
                and eNear >= profile.minEnemiesTP
                and structHpPct >= profile.minHpForTP
                and aNear < squad.required
                and U.GetHealthPct(bot) >= 0.55
                -- Only TP if enough team responders are coming to actually contest (never TP solo 1v4!)
                and (squad.totalResponders >= math.max(2, eNear - 1))

            if wantsOuterTP then
                local tpLoc = U.PointTowards(sLoc, U.GetTeamFountain(team), 340)
                return math.max(baseDesire or 0, defendDesire), {
                    kind       = "tp_defend",
                    item       = tp,
                    loc        = tpLoc,
                    struct     = struct,
                    tier       = tier,
                    eNear      = eNear,
                    aNear      = aNear,
                    cNear      = cNear,
                    squadCount = squad.squadCount,
                    label      = profile.label,
                }
            end

            return math.max(baseDesire or 0, defendDesire), {
                kind       = "tower_defend",
                struct     = struct,
                tier       = tier,
                eNear      = eNear,
                aNear      = aNear,
                cNear      = cNear,
                squadCount = squad.squadCount,
                label      = profile.label,
            }
        end
    end

    -- 3b. Uncontested Creep Wave / Siege Catapult hitting T1 or T2:
    --     Assign ONLY the single best responder (free gold/XP + preserves tower HP!)
    if eNear == 0 and (cNear >= 3 or hasSiege) and squad.inSquad and distToStruct <= 3800 then
        local waveDesire = math.min((tier == 1) and 0.76 or 0.82, 0.68 + tierBonus + (hasSiege and 0.05 or 0.0))
        return math.max(baseDesire or 0, waveDesire), {
            kind       = "wave_clear_defend",
            struct     = struct,
            tier       = tier,
            eNear      = 0,
            aNear      = aNear,
            cNear      = cNear,
            squadCount = 1,
            label      = profile.label,
        }
    end

    return baseDesire or 0, nil
end

--------------------------------------------------------------------------------
-- Public API: Execute Smart Tower & High-Ground Defense Micro
--   1. Coordinated Safe TP Behind Tower (Mid T1 / Safe T1 / T2 / T3 / Base)
--   2. Pro Glyph Timing (including free-refresh T1 Glyph during squad TP!)
--   3. Anti-1v4 Staging: holds behind tower / clears creeps safely until squad arrives!
--   4. Decisive Pre-Fall Team Counter-Initiation once defenders arrive TOGETHER!
--------------------------------------------------------------------------------
function TD.ExecuteDefense(bot, lane, plan)
    if not U.IsValidUnit(bot) or not plan then return false end
    if (bot.IsCastingAbility and bot:IsCastingAbility())
        or (bot.IsUsingAbility and bot:IsUsingAbility())
        or (bot.IsChanneling and bot:IsChanneling())
    then
        return true
    end
    if plan.kind == "give_up_t1" then return false end

    -- 1. Coordinated Auto-TP behind threatened T1 / T2 / High Ground / Ancient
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

    -- 2. Pro Smart Glyph Timing:
    --    * Tier 1 refreshes Glyph when destroyed -> ALWAYS fortify T1 when defenders are rallying/TPing!
    --    * Tier 2 / Tier 3 / Barracks / Ancient -> fortify when actively taking hero damage <60% HP!
    if GetGlyphCooldown and GetGlyphCooldown() <= 0 then
        local damagedByHero = struct.TimeSinceDamagedByAnyHero and struct:TimeSinceDamagedByAnyHero() < 3.0
        local hpPct = U.GetHealthPct(struct)
        if plan.tier == 1 and damagedByHero and hpPct < 0.45 and (plan.eNear or 0) >= 2 and ((plan.aNear or 0) >= 1 or (plan.squadCount or 0) >= 2) then
            bot:ActionImmediate_Glyph()
        elseif plan.tier >= 2 and damagedByHero and hpPct < 0.60 and ((plan.eNear or 0) >= 1 or (plan.cNear or 0) >= 3) then
            bot:ActionImmediate_Glyph()
        end
    end

    local sLoc = struct:GetLocation()
    local bLoc = bot:GetLocation()
    local distToStruct = U.Dist2D(bLoc, sLoc)
    local holdPt = U.PointTowards(sLoc, U.GetTeamFountain(team), 330)

    -- 3. DECISIVE PRE-FALL ENGAGEMENT vs ANTI-1v4 RALLY STAGING
    if distToStruct <= 1650 and U.GetHealthPct(bot) >= 0.35 then
        local nearEnemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
        local nearAllies  = bot:GetNearbyHeroes(1550, false, BOT_MODE_NONE) or {}
        local allyCnt  = math.max(1, #nearAllies)
        local enemyCnt = #nearEnemies

        if enemyCnt >= 1 then
            local canFight = (st.posture == "DOMINATING" and allyCnt >= enemyCnt - 1)
                or (allyCnt >= enemyCnt)
                or (plan.tier >= 2 and allyCnt >= enemyCnt - 1 and allyCnt >= 2)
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
            elseif (plan.squadCount or 1) > allyCnt and enemyCnt >= 2 then
                -- PRO ANTI-1v4 STAGING: Our teammates are rotating/TPing in!
                -- Clear safe creeps in range or hold behind the tower until the squad arrives!
                local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
                local enemyCreeps = bot:GetNearbyLaneCreeps(math.min(950, atkRange + 140), true) or {}
                local safeCreep = nil
                for i = 1, #enemyCreeps do
                    local c = enemyCreeps[i]
                    if U.IsValidEnemy(c) and U.Dist2D(c:GetLocation(), sLoc) <= 850 then
                        safeCreep = c
                        break
                    end
                end
                if safeCreep and U.Dist2D(bLoc, holdPt) <= 450 then
                    bot:Action_AttackUnit(safeCreep, true)
                    return true
                end
                if U.Dist2D(bLoc, holdPt) > 150 then
                    bot:Action_MoveToLocation(holdPt)
                    return true
                end
            end
        end

        -- 4. Clear enemy creeps hitting the tower immediately (prioritize Siege Catapults!)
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

    -- 5. High-Ground Hold Discipline when outnumbered on Tier 3+
    if plan.kind == "high_ground_hold" and st.posture == "BEHIND" and (plan.eNear or 0) > (plan.aNear or 0) then
        if U.Dist2D(bLoc, holdPt) > 220 then
            bot:Action_MoveToLocation(holdPt)
            return true
        end
    end

    return false
end

return TD
