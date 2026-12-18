--------------------------------------------------------------------------------
-- ImmortalAI: Hero-Specific Farming Router & Gold/XP-to-Objectives Translator
-- Maximizes Gold & XP per minute and converts item timings & won fights into:
--   1. Roshan (Day Bot Pit / Night Top Pit, early Roshan slayers, post-fight
--      Roshan, and Aegis-before-High-Ground discipline)
--   2. Tormentor (15:00+, Day Bot / Night Top chasm for 1400g Aghanim's Shard)
--   3. Shrines of Wisdom (every 7:00 for massive free XP boost)
--   4. Healing Lotus Pools (every 3:00 during early/laning phase)
--   5. Hero-Specific Farming Patterns:
--      - ancient_flash : prioritizes Triangle Ancient + Large camp :00 loops
--                        & :53 self-stacking!
--      - elusive_split : shoves opposite side lanes safely when enemies show!
--      - tempo_battle  : farms forward river/mid camps to join skirmishes fast!
--      - FoW-safe routing when BEHIND or within 650g of a major timing item!
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
local FS  = require(GetScriptDirectory() .. "/ImmortalAI/fow_and_smoke")

local FO = {}

-- Patch 7.42a Map Objective Coordinates
-- Roshan: Daytime = Top river pit (NW), Nighttime = Bottom river pit (SE)
local ROSH_TOP_PIT = Vector(-2984,  2349, 128) -- Daytime Roshan Pit (Top / NW river)
local ROSH_BOT_PIT = Vector( 2980, -2816, 128) -- Nighttime Roshan Pit (Bot / SE river)

local TORMENTOR_BOT = Vector( 7499, -7847, 256) -- Daytime Tormentor (Bot-East corner, opposite Top Roshan)
local TORMENTOR_TOP = Vector(-7229,  7933, 256) -- Nighttime Tormentor (Top-West corner, opposite Bot Roshan)

local RADIANT_WISDOM = Vector(-8126,  -320, 256) -- Radiant Shrine of Wisdom (Left edge)
local DIRE_WISDOM    = Vector( 8319,   266, 256) -- Dire Shrine of Wisdom (Right edge)

local LOTUS_TOP = Vector(-6600,  4950, 128)
local LOTUS_BOT = Vector( 6600, -4950, 128)

local RADIANT_TRIANGLE_CENTER = Vector(-3200,  -200, 256)
local DIRE_TRIANGLE_CENTER    = Vector( 3200,   200, 256)

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

-- Dota 2 Day/Night cycle: 0-5m Day, 5-10m Night, 10-15m Day, etc. (5 min = 300s)
function FO.IsDayTime()
    local t = math.max(0, getNow())
    return (math.floor(t / 300) % 2) == 0
end

function FO.GetRoshanPitLocation()
    if FO.IsDayTime() then
        return ROSH_TOP_PIT
    end
    return ROSH_BOT_PIT
end

function FO.GetTormentorLocation()
    if FO.IsDayTime() then
        return TORMENTOR_BOT
    end
    return TORMENTOR_TOP
end

local function teamHasRoshSlayer(team)
    if not GetUnitList or not UNIT_LIST_ALLIED_HEROES then return false end
    local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team then
            if HMP.GetProfile(a).roshSlayer then
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 1. Hero-Specific Farm Desire Modifier (Item-Timing & Ult-CD Aware!)
--------------------------------------------------------------------------------
function FO.AdjustFarmDesire(bot, baseDesire, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return baseDesire or 0 end
    local d = baseDesire or 0
    local team = bot:GetTeam()
    local st = MS.GetState(team)
    local prof = HMP.GetProfile(bot)
    local timing = HMP.UpdateAndGetTimingState(bot)

    -- Never AFK farm while our base is being sieged!
    if st.posture == "DEFEND_BASE" and st.enemiesAtBase >= 2 then
        return math.min(d, 0.10)
    end

    -- Dynamic Role / Game Position / Net Worth / Time scaling:
    -- Underfarmed early Pos 1 farms hard (+); farmed late carries & Pos 4/5 supports yield to fights/objectives!
    local okCMM, CMM = pcall(require, GetScriptDirectory() .. "/ImmortalAI/combat_modes")
    if okCMM and CMM and CMM.GetDynamicDesireMod then
        local dynMod = CMM.GetDynamicDesireMod(bot, posRole, "farm")
        d = d + dynMod * 0.50
    end

    -- A. NEAR-TIMING GOLD HOLD: Core is within 650g of BKB/Blink/major spike -> finish it FAST!
    if timing.holdForTiming and st.enemiesAtBase == 0 then
        d = math.max(d, 0.68)
    end

    -- B. ULT-CD PLAYMAKER DISCIPLINE: While Black Hole / Ravage / Chrono / RP is on long CD (>=30s),
    -- maximize gold & XP instead of forcing bad fights!
    if prof.gankStyle == "ult_cd_playmaker" and (not timing.ultReady) and timing.ultCooldown >= 30
        and st.posture ~= "DEFEND_BASE" then
        d = d + 0.10
    end

    -- C. ACTIVE 90s TEAM POWER SPIKE: Slightly prefer fighting/objectives over passive jungle, without killing farm!
    if timing.teamSpikeActive and not timing.holdForTiming then
        if prof.farmStyle == "tempo_battle" or prof.gankStyle == "pickoff_hunter"
            or (prof.gankStyle == "ult_cd_playmaker" and timing.ultReady) then
            d = d - 0.08
        else
            d = d - 0.04
        end
    end

    -- D. MAJOR WON TEAMFIGHT (3+ advantage) -> prefer pushing / Roshan over jungle
    if st.aliveAllies - st.aliveEnemies >= 3 and st.aliveAllies >= 3 and getNow() >= 900 then
        d = math.min(d, 0.42)
    end

    -- E. CORE FARM EFFICIENCY FLOOR: When no base defense or won-fight objective rush is active,
    --    ensure Pos 1 (and underfarmed Pos 2/3) stays above passive roam/escort desires so cores
    --    continuously chain waves -> camps -> camps instead of idling!
    local role = posRole or 3
    if role == 1 and d >= 0.45 and st.enemiesAtBase == 0 and not (st.aliveAllies - st.aliveEnemies >= 3 and getNow() >= 900) then
        d = math.max(d, 0.77)
    elseif (role == 2 or role == 3) and d >= 0.50 and st.enemiesAtBase == 0 and timing.holdForTiming then
        d = math.max(d, 0.76)
    end

    return math.max(0.0, math.min(0.84, d))
end

--------------------------------------------------------------------------------
-- Internal Camp Helpers (Live Patch-Proof GetNeutralSpawners + Passable Pull Vector)
--------------------------------------------------------------------------------
local function collectLiveCamps(availableCamps)
    local out = {}
    if availableCamps and #availableCamps > 0 then
        for i = 1, #availableCamps do
            local c = availableCamps[i]
            if c and c.cattr and c.cattr.location then
                out[#out + 1] = {
                    location = c.cattr.location,
                    type     = c.type or c.cattr.type or "medium",
                    team     = c.cattr.team,
                }
            elseif c and c.location then
                out[#out + 1] = {
                    location = c.location,
                    type     = c.type or "medium",
                    team     = c.team,
                }
            end
        end
    end
    if #out == 0 and GetNeutralSpawners then
        local ok, raw = pcall(GetNeutralSpawners)
        if ok and type(raw) == "table" then
            for _, camp in pairs(raw) do
                if camp and camp.location then
                    out[#out + 1] = {
                        location = camp.location,
                        type     = camp.type or "medium",
                        team     = camp.team,
                    }
                end
            end
        end
    end
    return out
end

-- Finds a genuinely passable pull-out point ~760u from campLoc (prefers direction toward prefLoc,
-- falling back across 8 angles so bots never walk into cliffs/trees while stacking or pulling!)
local function findPassablePullLoc(campLoc, prefLoc, dist)
    dist = dist or 760
    local primary = U.PointTowards(campLoc, prefLoc, dist)
    if not IsLocationPassable then return primary end

    local okP, passP = pcall(IsLocationPassable, primary)
    if okP and passP then return primary end

    local baseAngle = math.atan2(prefLoc.y - campLoc.y, prefLoc.x - campLoc.x)
    local offsets = { 0.45, -0.45, 0.90, -0.90, 1.35, -1.35, 1.80, -1.80, math.pi }
    for i = 1, #offsets do
        local ang = baseAngle + offsets[i]
        local cand = Vector(campLoc.x + math.cos(ang) * dist, campLoc.y + math.sin(ang) * dist, campLoc.z or 128)
        local okC, passC = pcall(IsLocationPassable, cand)
        if okC and passC then
            return cand
        end
    end
    return primary
end

--------------------------------------------------------------------------------
-- 2. Hero-Specific & FoW-Safe Neutral Camp Selector (Maximizes GPM & XPM)
-- Takes OHA's availableCampTable ({ { cattr = { location = Vector, speed = n, ... }, type = "ancient"|"large"|... }, ... })
--------------------------------------------------------------------------------
function FO.SelectBestFarmCamp(bot, availableCamps)
    if not U.IsValidUnit(bot) or not availableCamps or #availableCamps == 0 then return nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local lvl  = (bot.GetLevel and bot:GetLevel()) or 10
    local st   = MS.GetState(team)
    local prof = HMP.GetProfile(bot)
    local timing = HMP.UpdateAndGetTimingState(bot)
    local triLoc = (team == TEAM_RADIANT) and RADIANT_TRIANGLE_CENTER or DIRE_TRIANGLE_CENTER
    local enemyTriLoc = (team == TEAM_RADIANT) and DIRE_TRIANGLE_CENTER or RADIANT_TRIANGLE_CENTER
    local roshLoc = FO.GetRoshanPitLocation()
    local fountain = U.GetTeamFountain(team)
    local enemyFountain = U.GetTeamFountain((team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT)
    local mapExpanded = (st.enemyTowers or 11) <= 8 and (st.posture == "DOMINATING" or st.posture == "EVEN")

    local bestCamp, bestScore = nil, -99999

    for i = 1, #availableCamps do
        local camp = availableCamps[i]
        if camp and camp.cattr and camp.cattr.location then
            local cLoc = camp.cattr.location
            local dist = U.Dist2D(bLoc, cLoc)
            local isAncient = (camp.type == "ancient") or (camp.cattr.type == "ancient")
                or (U.Dist2D(cLoc, triLoc) <= 1300 and (camp.cattr.speed or 0) >= 3)
                or (U.Dist2D(cLoc, enemyTriLoc) <= 1300 and (camp.cattr.speed or 0) >= 3)

            -- Skip Ancients if too low level to clear efficiently
            local minAncientLvl = (prof.farmStyle == "ancient_flash") and 7 or 11
            if (not isAncient) or (lvl >= minAncientLvl) then
                local score = 200 - dist * 0.045

                -- Smooth camp-to-camp chaining bonus (sweep adjacent camps without zig-zagging!)
                if dist <= 1150 then
                    score = score + 28
                elseif dist <= 1800 then
                    score = score + 14
                end

                -- Hero-specific farming pattern bonuses!
                if prof.farmStyle == "ancient_flash" then
                    if isAncient then score = score + 75 end
                    if U.Dist2D(cLoc, triLoc) <= 1800 then score = score + 45 end
                elseif prof.farmStyle == "tempo_battle" then
                    -- Prefer camps close to mid / Roshan to react instantly to skirmishes
                    if U.Dist2D(cLoc, roshLoc) <= 2800 then score = score + 38 end
                elseif prof.farmStyle == "elusive_split" then
                    -- Elusive split-pushers gladly farm aggressive outer camps when enemies are visible elsewhere
                    if st.missingAliveEnemies <= 1 and U.Dist2D(cLoc, fountain) > 4800 then
                        score = score + 32
                    end
                end

                -- FoW Gank Danger Penalty!
                local fow = FS.GetLocationFoWDanger(team, cLoc)
                local dangerMult = (st.posture == "BEHIND" or timing.holdForTiming) and 2.4 or 1.4
                score = score - fow.danger * dangerMult

                -- Conquered Map Area Farming: once we knock down enemy outer towers, farm SAFE enemy-side
                -- camps to starve the opponent and maximize total camps cleared per minute!
                local isEnemySide = U.Dist2D(cLoc, enemyFountain) < U.Dist2D(cLoc, fountain)
                if mapExpanded and isEnemySide and (not fow.isDangerZone) and (not timing.holdForTiming) then
                    score = score + 34
                end

                -- Extra safety bonus for our own side of the map when behind or close to a timing item
                if st.posture == "BEHIND" or timing.holdForTiming then
                    local distFountain = U.Dist2D(cLoc, fountain)
                    if distFountain <= 5200 then
                        score = score + 40
                    end
                end

                if score > bestScore then
                    bestScore = score
                    bestCamp = camp
                end
            end
        end
    end

    return bestCamp
end

--------------------------------------------------------------------------------
-- 3. Self-Stacking Helper for Farming Cores (:52-:58 when camp can't die in time)
-- Returns: moveLoc|nil, phase ("aggro"|"pull"|nil), targetNeutral|nil
--------------------------------------------------------------------------------
function FO.ShouldSelfStackCamp(bot, campLoc, nearbyNeutrals)
    if not U.IsValidUnit(bot) or not campLoc or not nearbyNeutrals or #nearbyNeutrals < 1 then
        return nil, nil, nil
    end
    local sec = math.floor(math.max(0, getNow())) % 60
    if sec < 52 or sec > 58 then return nil, nil, nil end

    -- Check total remaining HP of neutrals; if we can't finish them before :00, aggro & pull out to stack!
    local totalHp = 0
    local firstValid = nil
    for i = 1, #nearbyNeutrals do
        if U.IsValidUnit(nearbyNeutrals[i]) then
            if not firstValid then firstValid = nearbyNeutrals[i] end
            totalHp = totalHp + (nearbyNeutrals[i]:GetHealth() or 0)
        end
    end
    if not firstValid then return nil, nil, nil end

    local dps = ((bot.GetAttackDamage and bot:GetAttackDamage()) or 90)
        * ((bot.GetAttacksPerSecond and bot:GetAttacksPerSecond()) or 1.0)
    local secsLeft = math.max(1, 60 - sec)
    if totalHp > dps * math.min(3.5, secsLeft * 0.65) then
        local fountain = U.GetTeamFountain(bot:GetTeam())
        local pullLoc = findPassablePullLoc(campLoc, fountain, 780)
        if sec <= 53 then
            return pullLoc, "aggro", firstValid
        end
        return pullLoc, "pull", firstValid
    end
    return nil, nil, nil
end

--------------------------------------------------------------------------------
-- 3b. Support / Passing-Hero Opportunistic Camp Stacking (:46-:58)
-- Uses live `GetNeutralSpawners()` directly (works from 1:45 onward, even during
-- laning when `availableCampTable` isn't populated yet!) and passable pull angles.
-- Returns: { active = bool, desire = number, phase = "approach"|"aggro"|"pull"|"wait",
--            campLoc = Vector, moveLoc = Vector, target = unit|nil, reason = string }
--------------------------------------------------------------------------------
function FO.EvaluateSupportStack(bot, pos, availableCamps)
    local none = { active = false, desire = 0, reason = "no_stack_window" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end
    if (pos or 5) < 4 then return none end -- Dedicated to Pos 4/5 supports (cores self-stack in mode_farm)

    local now = getNow()
    if now < 105 then return none end
    local sec = math.floor(now) % 60
    if sec < 46 or sec > 58 then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    if U.GetHealthPct(bot) < 0.45 then return none end

    local st = MS.GetState(team)
    if st.posture == "DEFEND_BASE" or st.enemiesAtBase >= 1 then return none end

    local nearEnemies = bot:GetNearbyHeroes(1100, true, BOT_MODE_NONE) or {}
    if #nearEnemies >= 1 then return none end

    local fountain = U.GetTeamFountain(team)
    local enemyFountain = U.GetTeamFountain((team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT)
    local triLoc = (team == TEAM_RADIANT) and RADIANT_TRIANGLE_CENTER or DIRE_TRIANGLE_CENTER
    local bestCampLoc, bestScore = nil, -1e9

    local camps = collectLiveCamps(availableCamps)
    if #camps > 0 then
        for i = 1, #camps do
            local c = camps[i]
            local cLoc = c.location
            local d = U.Dist2D(bLoc, cLoc)
            local isAlliedSide = (c.team == team) or (U.Dist2D(cLoc, fountain) <= U.Dist2D(cLoc, enemyFountain) + 600)
            if d <= 1850 and isAlliedSide then
                local fow = FS.GetLocationFoWDanger(team, cLoc)
                if not fow.isDangerZone then
                    local sc = 130 - d * 0.055
                    if c.type == "ancient" or U.Dist2D(cLoc, triLoc) <= 1350 then
                        sc = sc + 48 -- Stacking Triangle Ancients is huge GPM for carry!
                    elseif c.type == "large" then
                        sc = sc + 28
                    elseif c.type == "medium" then
                        sc = sc + 14
                    end
                    if sc > bestScore then
                        bestScore = sc
                        bestCampLoc = cLoc
                    end
                end
            end
        end
    else
        -- Safe fallback triangle camps when GetNeutralSpawners isn't available (e.g. unit tests)
        local dTri = U.Dist2D(bLoc, triLoc)
        if dTri <= 1850 then
            bestCampLoc = triLoc
        end
    end

    if not bestCampLoc then return none end

    local distCamp = U.Dist2D(bLoc, bestCampLoc)
    local pullLoc = findPassablePullLoc(bestCampLoc, fountain, 780)
    local neutrals = (bot.GetNearbyNeutralCreeps and bot:GetNearbyNeutralCreeps(900)) or {}

    -- Desire 0.84 beats mode_laning & support escort (0.78-0.82) for the brief 10s stack window,
    -- while still yielding immediately to teamfights (0.89+), attacks (0.86+), & tower defenses (0.85+)!
    if sec >= 54 then
        -- Pull phase (:54..:58): run straight out of spawn box so neutrals leash out at :00!
        if #neutrals >= 1 or distCamp <= 900 then
            return {
                active  = true,
                desire  = 0.84,
                phase   = "pull",
                campLoc = bestCampLoc,
                moveLoc = pullLoc,
                target  = neutrals[1],
                reason  = "support_stack_pull_out",
            }
        end
        return none
    elseif sec >= 53 then
        -- Aggro phase (:53): hit neutral once to aggro before running out!
        if #neutrals >= 1 and U.IsValidUnit(neutrals[1]) then
            return {
                active  = true,
                desire  = 0.84,
                phase   = "aggro",
                campLoc = bestCampLoc,
                moveLoc = pullLoc,
                target  = neutrals[1],
                reason  = "support_stack_aggro_camp",
            }
        elseif distCamp > 380 then
            return {
                active  = true,
                desire  = 0.83,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "support_stack_approach",
            }
        end
        return none
    else
        -- Approach phase (:46..:52): arrive right beside camp in time for :53 aggro!
        if distCamp > 380 then
            return {
                active  = true,
                desire  = 0.83,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "support_stack_approach",
            }
        else
            return {
                active  = true,
                desire  = 0.83,
                phase   = "wait",
                campLoc = bestCampLoc,
                moveLoc = findPassablePullLoc(bestCampLoc, fountain, 360),
                target  = nil,
                reason  = "support_stack_wait_53",
            }
        end
    end
end

--------------------------------------------------------------------------------
-- 3c. Pro Laning Camp Pulling (Pos 5 Small Camp :15/:45 & Pos 4 Large Camp :17/:47)
-- Denies enemy creep waves & resets pushed lane equilibrium right in front of tower!
-- Returns: { active = bool, desire = number, phase = "approach"|"aggro"|"pull"|"wait",
--            campLoc = Vector, moveLoc = Vector, target = unit|nil, reason = string }
--------------------------------------------------------------------------------
function FO.EvaluateLanePull(bot, pos, availableCamps)
    local none = { active = false, desire = 0, reason = "no_pull_window" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end
    if pos ~= 4 and pos ~= 5 then return none end

    local now = getNow()
    if now < 105 or now > 540 then return none end -- Laning phase pulls (1:45 - 9:00)

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    if U.GetHealthPct(bot) < 0.45 then return none end

    -- Don't abandon carry if an enemy is actively diving right next to us!
    local nearEnemies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(1050, true, BOT_MODE_NONE)) or {}
    if #nearEnemies >= 2 then return none end

    -- Safe Lane: Radiant BOT / Dire TOP (Pos 5 -> Small Camp at :15 / :45)
    -- Offlane  : Radiant TOP / Dire BOT (Pos 4 -> Large Camp at :17 / :47)
    local safeLane = (team == TEAM_RADIANT) and LANE_BOT or LANE_TOP
    local offLane  = (team == TEAM_RADIANT) and LANE_TOP or LANE_BOT
    local myLane   = (pos == 5) and safeLane or offLane
    local wantType = (pos == 5) and "small" or "large"

    -- Only pull when our lane equilibrium is pushed too far forward toward the enemy tower!
    local laneFrontAmt = 0.45
    if GetLaneFrontAmount then
        local okF, amt = pcall(GetLaneFrontAmount, team, myLane, false)
        if okF and type(amt) == "number" then laneFrontAmt = amt end
    end
    local pushThresh = (pos == 5) and 0.32 or 0.50
    if laneFrontAmt < pushThresh then
        return none
    end

    -- Exact pull timing windows (:15/:45 for Small Camp, :17/:47 for Large Camp)
    local sec = math.floor(now) % 60
    local halfSec = sec % 30 -- 0..29 (mirrors :00-:29 and :30-:59 wave spawns!)
    local aggroSec = (pos == 5) and 15 or 17
    if halfSec < (aggroSec - 5) or halfSec > (aggroSec + 6) then
        return none
    end

    -- Find the closest matching live Small/Large pull camp near our lane!
    local laneAnchor = nil
    if GetLaneFrontLocation then
        local okL, loc = pcall(GetLaneFrontLocation, team, myLane, -350)
        if okL and loc then laneAnchor = loc end
    end
    laneAnchor = laneAnchor or bLoc

    local fountain = U.GetTeamFountain(team)
    local enemyFountain = U.GetTeamFountain((team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT)
    local camps = collectLiveCamps(availableCamps)
    local bestCampLoc, bestDist = nil, 2400

    for i = 1, #camps do
        local c = camps[i]
        if c.type == wantType then
            local cLoc = c.location
            local dHero = U.Dist2D(bLoc, cLoc)
            local dLane = U.Dist2D(laneAnchor, cLoc)
            local sideOk = (pos == 4) or (c.team == team) or (U.Dist2D(cLoc, fountain) <= U.Dist2D(cLoc, enemyFountain))
            if sideOk and dHero <= 2200 and dLane <= 2400 and dHero < bestDist then
                bestDist = dHero
                bestCampLoc = cLoc
            end
        end
    end

    if not bestCampLoc then return none end

    -- Pull straight toward the lane wave intersection point so allied lane creeps aggro onto neutrals!
    local pullTargetLoc = findPassablePullLoc(bestCampLoc, laneAnchor, 780)
    local distCamp = U.Dist2D(bLoc, bestCampLoc)
    local neutrals = (bot.GetNearbyNeutralCreeps and bot:GetNearbyNeutralCreeps(850)) or {}

    if halfSec >= (aggroSec + 1) then
        -- Pull phase (:16..:21 / :46..:51 for Small; :18..:23 / :48..:53 for Large):
        -- drag aggroed neutrals directly into our incoming lane creep wave!
        if #neutrals >= 1 or distCamp <= 900 then
            return {
                active  = true,
                desire  = 0.84,
                phase   = "pull",
                campLoc = bestCampLoc,
                moveLoc = pullTargetLoc,
                target  = neutrals[1],
                reason  = (pos == 5) and "pos5_small_camp_lane_pull" or "pos4_large_camp_lane_pull",
            }
        end
        return none
    elseif halfSec >= aggroSec then
        -- Aggro phase (:15/:45 Small, :17/:47 Large): hit neutral once to pull wave!
        if #neutrals >= 1 and U.IsValidUnit(neutrals[1]) then
            return {
                active  = true,
                desire  = 0.84,
                phase   = "aggro",
                campLoc = bestCampLoc,
                moveLoc = pullTargetLoc,
                target  = neutrals[1],
                reason  = (pos == 5) and "pos5_small_camp_pull_aggro" or "pos4_large_camp_pull_aggro",
            }
        elseif distCamp > 380 then
            return {
                active  = true,
                desire  = 0.83,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "lane_pull_approach",
            }
        end
        return none
    else
        -- Approach / stage beside pull camp 2-5s before pull second
        if distCamp > 360 then
            return {
                active  = true,
                desire  = 0.83,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "lane_pull_approach",
            }
        else
            return {
                active  = true,
                desire  = 0.83,
                phase   = "wait",
                campLoc = bestCampLoc,
                moveLoc = findPassablePullLoc(bestCampLoc, laneAnchor, 340),
                target  = nil,
                reason  = "lane_pull_stage_wait",
            }
        end
    end
end

--------------------------------------------------------------------------------
-- 4. Gold/XP -> Roshan Objective Translator (Hooks into mode_roshan_generic.lua)
--------------------------------------------------------------------------------
-- True pro Solo-Rosh slayers (only these heroes with real sustain/items can start Roshan solo/duo!)
local SOLO_ROSH_SLAYERS = {
    npc_dota_hero_ursa             = { minLvl = 7,  needAny = { "item_lifesteal", "item_vladmir", "item_mask_of_madness", "item_satanic" } },
    npc_dota_hero_huskar           = { minLvl = 8,  needAny = { "item_armlet", "item_satanic" } },
    npc_dota_hero_troll_warlord    = { minLvl = 10, needAny = { "item_lifesteal", "item_vladmir", "item_satanic", "item_bfury" } },
    npc_dota_hero_templar_assassin = { minLvl = 11, needAny = { "item_desolator", "item_dragon_lance" } },
    npc_dota_hero_lycan            = { minLvl = 10, needAny = nil },
    npc_dota_hero_meepo            = { minLvl = 10, needAny = nil },
    npc_dota_hero_lone_druid       = { minLvl = 9,  needAny = nil },
    npc_dota_hero_broodmother      = { minLvl = 11, needAny = nil },
}

local function unitOwnsAny(unit, itemList)
    if not itemList then return true end
    if not unit or not unit.FindItemSlot then return false end
    for i = 1, #itemList do
        local sl = unit:FindItemSlot(itemList[i])
        if sl ~= nil and sl >= 0 and sl <= 5 then
            return true
        end
    end
    return false
end

function FO.CanSoloRoshan(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false end
    local name = bot:GetUnitName() or ""
    local spec = SOLO_ROSH_SLAYERS[name]
    if not spec then return false end
    local lvl = (bot.GetLevel and bot:GetLevel()) or 1
    if lvl < spec.minLvl then return false end
    if U.GetHealthPct(bot) < 0.62 then return false end
    return unitOwnsAny(bot, spec.needAny)
end

local function computeRoshTankScore(u)
    if not U.IsValidUnit(u) or not U.IsRealHero(u) then return -9999 end
    local hp = u:GetHealth() or 800
    local hpPct = U.GetHealthPct(u)
    if hpPct < 0.42 then return -5000 end
    local armor = (u.GetArmor and u:GetArmor()) or 6
    local atkRange = (u.GetAttackRange and u:GetAttackRange()) or 150
    local ehp = hp * (1.0 + math.max(0, armor) * 0.06)
    local sc = ehp + hpPct * 400
    if atkRange <= 280 then sc = sc + 450 end -- Melee heroes tank Roshan ahead of ranged backliners
    if unitOwnsAny(u, { "item_lifesteal", "item_vladmir", "item_satanic", "item_armlet", "item_vanguard", "item_crimson_guard" }) then
        sc = sc + 650
    end
    if FO.CanSoloRoshan(u) then sc = sc + 800 end
    return sc
end

function FO.EvaluateRoshanDesire(bot, baseDesire)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return baseDesire or 0 end

    local now = getNow()
    local d = baseDesire or 0
    local team = bot:GetTeam()
    local st = MS.GetState(team)
    local prof = HMP.GetProfile(bot)
    local timing = HMP.UpdateAndGetTimingState(bot)

    -- Never Roshan while our base is under attack or when team already holds Aegis!
    if st.posture == "DEFEND_BASE" or st.enemiesAtBase >= 2 or st.hasAegis then
        return math.min(d, 0.05)
    end

    -- Too early for Roshan unless early Roshan slayer (Ursa/Huskar/TA) >= 13 min
    local hasSlayer = prof.roshSlayer or teamHasRoshSlayer(team)
    local minRoshTime = hasSlayer and 780 or 1080
    if now < minRoshTime then
        return math.min(d, 0.10)
    end

    -- Anti-Death Gate: Never walk into Roshan at low HP (<36% unconditionally, or <46% if not solo slayer)
    local myHpPct = U.GetHealthPct(bot)
    if myHpPct < 0.36 then
        return 0.0
    end
    if (myHpPct < 0.46 and not FO.CanSoloRoshan(bot)) or (st.aliveAllies < 3 and not FO.CanSoloRoshan(bot)) then
        return math.min(d, 0.15)
    end

    local pitLoc = FO.GetRoshanPitLocation()
    local enemiesAtPit = 0
    for _, e in ipairs(U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)) do
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), pitLoc) <= 1350 then
            enemiesAtPit = enemiesAtPit + 1
        end
    end
    if enemiesAtPit >= 2 and (st.aliveAllies - st.aliveEnemies) < 2 then
        return math.min(d, 0.15)
    end

    -- Count healthy allies already rallying near the pit so the ENTIRE team commits TOGETHER!
    local alliesRallying = 0
    for _, a in ipairs(U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)) do
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team and U.GetHealthPct(a) >= 0.45 then
            if U.Dist2D(a:GetLocation(), pitLoc) <= 2400 then
                alliesRallying = alliesRallying + 1
            end
        end
    end

    -- CASE 1: Won a teamfight (2+ enemy deaths, 3+ allies alive) -> Immediately translate into Team Roshan!
    if (st.aliveAllies - st.aliveEnemies) >= 2 and st.aliveAllies >= 3 then
        d = math.max(d, 0.86)
        if not st.canSiegeHighGround then
            d = math.max(d, 0.90) -- Claim Aegis TOGETHER before sieging High Ground!
        end
    end

    -- CASE 2: Dominating without Aegis (enemies alive -> secure Aegis as 4-5 man squad before pushing T3!)
    if st.posture == "DOMINATING" and not st.hasAegis and st.aliveAllies >= 4 and now >= 1200 then
        if st.enemyTowers <= 6 then
            d = math.max(d, 0.84)
        end
    end

    -- CASE 3: Early Roshan Slayer + Active Item-Timing Spike (Ursa/TA/Huskar) -> rally team to support!
    if hasSlayer and (timing.teamSpikeActive or timing.ownSpikeCount >= 2)
        and st.aliveAllies >= 3 and st.posture ~= "BEHIND" then
        d = math.max(d, 0.82)
    end

    -- CASE 4: Synchronized Team Rally! If >=2 healthy teammates are ALREADY heading to Roshan,
    -- join them immediately so nobody enters the pit 1-by-1!
    if alliesRallying >= 2 and st.aliveAllies >= 3 and st.posture ~= "BEHIND" and myHpPct >= 0.50 then
        d = math.max(d, 0.86)
    end

    return math.min(0.92, d)
end

--------------------------------------------------------------------------------
-- 4b. Pro Team Roshan Execution & Anti-Death Aggro-Swap Coordinator
-- Prevents bots from trickling into the pit 1-by-1 and dying to Roshan!
--   * Non-solo heroes STAGE outside pit entrance until >=3 healthy allies arrive
--     (or >=2 with a Solo-Rosh Slayer, or Roshan already mid-burn <72% HP).
--   * Designates highest-EHP melee/lifesteal hero as Tank; squishy supports/ranged
--     stay at pit-edge valid range (never melee-tanking Roshan!).
--   * Steps cleanly toward pit entrance (river center, NEVER cave wall!) on low HP
--     to transfer aggro to healthier tank, or ABORTS cleanly if no tank can take over!
--
-- Returns: { action = "stage_wait_team" | "pass_aggro" | "abort_low_hp" |
--                     "reposition_ranged" | "attack_roshan",
--            loc = Vector|nil, tank = unit|nil, readyAllies = number, reason = string }
--------------------------------------------------------------------------------
function FO.EvaluateTeamRoshanPlan(bot, roshan, pitLoc, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then
        return { action = "abort_low_hp", reason = "invalid_bot" }
    end

    local team = bot:GetTeam()
    pitLoc = pitLoc or FO.GetRoshanPitLocation()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
    local isSquishy = (posRole and posRole >= 4) or (atkRange >= 420 and (bot:GetMaxHealth() or 1200) < 1850)
    local canSolo = FO.CanSoloRoshan(bot)

    -- Pit entrance direction (toward map center / river — NEVER back into the cave corner wall!)
    local mapCenter = Vector(0, 0, 128)
    local stageLoc = U.PointTowards(pitLoc, mapCenter, 660)

    -- Gather healthy allies near pit (<=1450u) and inside pit (<=580u)
    local allAllies = U.GetCachedUnitList(UNIT_LIST_ALLIED_HEROES)
    local readyNearPit = 0
    local healthyInPit = 0
    local hasSlayerNear = canSolo
    local designatedTank = nil
    local bestTankScore = -99999
    local hasOtherHealthierTank = false
    local seenSelf = false

    local function considerAlly(a)
        if not U.IsValidUnit(a) or not U.IsRealHero(a) or a:GetTeam() ~= team then return end
        local aHp = U.GetHealthPct(a)
        local dPit = U.Dist2D(a:GetLocation(), pitLoc)
        if dPit <= 1450 and aHp >= 0.42 then
            readyNearPit = readyNearPit + 1
            if FO.CanSoloRoshan(a) then hasSlayerNear = true end
        end
        if dPit <= 620 and aHp >= 0.42 then
            healthyInPit = healthyInPit + 1
            local tSc = computeRoshTankScore(a)
            if tSc > bestTankScore then
                bestTankScore = tSc
                designatedTank = a
            end
            if a ~= bot and aHp >= 0.50 then
                hasOtherHealthierTank = true
            end
        end
    end

    for i = 1, #allAllies do
        if allAllies[i] == bot then seenSelf = true end
        considerAlly(allAllies[i])
    end
    if not seenSelf then considerAlly(bot) end

    local roshValid = U.IsValidUnit(roshan)
    local roshHpPct = roshValid and U.GetHealthPct(roshan) or 1.0
    local rLoc = roshValid and roshan:GetLocation() or pitLoc
    local roshTarget = (roshValid and roshan.GetAttackTarget) and roshan:GetAttackTarget() or nil

    -- 1. EMERGENCY ANTI-DEATH ABORT: Never die to Roshan!
    if hpPct < 0.28 or (roshTarget == bot and hpPct < 0.40 and not hasOtherHealthierTank) then
        return {
            action      = "abort_low_hp",
            loc         = U.PointTowards(pitLoc, U.GetTeamFountain(team), 1200),
            tank        = designatedTank,
            readyAllies = readyNearPit,
            reason      = "abort_roshan_prevent_death",
        }
    end

    -- 2. PRO AGGRO-SWAP: Roshan is hitting us & we are low (or squishy support taking hits) while a healthier tank is here!
    local needSwap = (roshTarget == bot)
        and ((hpPct < 0.44) or (isSquishy and hpPct < 0.58 and designatedTank ~= nil and designatedTank ~= bot))
    if needSwap and hasOtherHealthierTank then
        return {
            action      = "pass_aggro",
            loc         = U.PointTowards(rLoc, mapCenter, 540), -- Step cleanly OUT toward river/entrance!
            tank        = designatedTank,
            readyAllies = readyNearPit,
            reason      = "roshan_pass_aggro_to_tank",
        }
    end

    -- 3. PRO TEAM ASSEMBLY STAGING: Do NOT enter pit alone 1-by-1 and die to Roshan!
    --    Require >= 3 healthy allies near pit (OR Solo-Rosh Slayer, OR >= 2 with Slayer, OR mid-burn < 72% HP with >= 2)!
    local squadReady = canSolo
        or (readyNearPit >= 3)
        or (readyNearPit >= 2 and hasSlayerNear)
        or (roshHpPct < 0.72 and readyNearPit >= 2)

    if not squadReady then
        return {
            action      = "stage_wait_team",
            loc         = stageLoc,
            tank        = designatedTank,
            readyAllies = readyNearPit,
            reason      = "wait_for_roshan_team_squad",
        }
    end

    -- 4. SQUISHY BACKLINE DISCIPLINE: Supports / ranged backliners wait 1 step back if no tank is inside melee yet,
    --    or attack from pit-edge valid range (<= 355u toward entrance) instead of walking onto Roshan's face!
    local distToRosh = U.Dist2D(bLoc, rLoc)
    if isSquishy and designatedTank ~= nil and designatedTank ~= bot and distToRosh < 210 and roshValid then
        return {
            action      = "reposition_ranged",
            loc         = U.PointTowards(rLoc, mapCenter, 325),
            tank        = designatedTank,
            readyAllies = readyNearPit,
            reason      = "ranged_support_avoid_melee_tank",
        }
    end

    return {
        action      = "attack_roshan",
        loc         = rLoc,
        tank        = designatedTank,
        readyAllies = readyNearPit,
        reason      = canSolo and "solo_slayer_roshan" or "team_squad_roshan",
    }
end

--------------------------------------------------------------------------------
-- 5. Secondary Objective Translator: Tormentor (15:00+), Shrines of Wisdom (7:00),
--    and Healing Lotus Pools (3:00)!
-- Returns: { active = bool, desire = number, kind = string, loc = Vector, reason = string }
--------------------------------------------------------------------------------
function FO.EvaluateObjectiveRoam(bot)
    local none = { active = false, desire = 0, kind = "none" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end

    local now = getNow()
    if now < 150 then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local st   = MS.GetState(team)

    -- Never roam for side objectives while our base is under attack or at low HP
    if st.posture == "DEFEND_BASE" or st.enemiesAtBase >= 2 or U.GetHealthPct(bot) < 0.55 then
        return none
    end

    -- A. SHRINE OF WISDOM (Every 7 minutes: 7:00, 14:00, 21:00, 28:00...)
    -- Claim window: 6:52 .. 7:35 (cycleMod in [412..420] or [0..35] after minute 7)
    local wisdomCycle = math.floor(now) % 420
    if now >= 410 and (wisdomCycle >= 410 or wisdomCycle <= 35) then
        local wLoc = (team == TEAM_RADIANT) and RADIANT_WISDOM or DIRE_WISDOM
        local dist = U.Dist2D(bLoc, wLoc)
        if dist <= 3200 then
            local fow = FS.GetLocationFoWDanger(team, wLoc)
            if not fow.isDangerZone or st.posture == "DOMINATING" then
                return {
                    active = true,
                    desire = 0.80,
                    kind   = "wisdom_shrine",
                    loc    = wLoc,
                    reason = "claim_7min_wisdom_xp",
                }
            end
        end
    end

    -- B. TORMENTOR (15:00+ and every 10 min window — 1400g Aghanim's Shard!)
    -- Trigger when >= 3 allies alive, team is EVEN/DOMINATING (or 2+ enemies dead), and close enough
    if now >= 900 then
        local tormMod = math.floor(now - 900) % 600
        if tormMod <= 120 and st.aliveAllies >= 3
            and (st.posture == "DOMINATING" or (st.aliveAllies - st.aliveEnemies >= 2) or st.posture == "EVEN") then
            local tLoc = FO.GetTormentorLocation()
            local dist = U.Dist2D(bLoc, tLoc)
            if dist <= 3800 then
                local fow = FS.GetLocationFoWDanger(team, tLoc)
                if not fow.isDangerZone or (st.aliveAllies - st.aliveEnemies >= 2) then
                    return {
                        active = true,
                        desire = (st.aliveAllies - st.aliveEnemies >= 2) and 0.84 or 0.76,
                        kind   = "tormentor",
                        loc    = tLoc,
                        reason = "claim_tormentor_shard",
                    }
                end
            end
        end
    end

    -- C. HEALING LOTUS POOL (Every 3:00 during early game 2:55..12:20!)
    if now >= 174 and now <= 740 then
        local lotusMod = math.floor(now) % 180
        if lotusMod >= 174 or lotusMod <= 18 then
            local dTop = U.Dist2D(bLoc, LOTUS_TOP)
            local dBot = U.Dist2D(bLoc, LOTUS_BOT)
            local lLoc = (dTop < dBot) and LOTUS_TOP or LOTUS_BOT
            local dist = math.min(dTop, dBot)
            if dist <= 1650 then
                local enemiesNear = bot:GetNearbyHeroes(900, true, BOT_MODE_NONE) or {}
                if #enemiesNear <= 1 then
                    return {
                        active = true,
                        desire = 0.72,
                        kind   = "lotus_pool",
                        loc    = lLoc,
                        reason = "claim_3min_lotus",
                    }
                end
            end
        end
    end

    return none
end

return FO
