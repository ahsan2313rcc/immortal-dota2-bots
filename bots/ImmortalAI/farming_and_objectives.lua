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

    return math.max(0.0, math.min(0.84, d))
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
        local pullLoc = U.PointTowards(campLoc, fountain, 780)
        if sec <= 53 then
            return pullLoc, "aggro", firstValid
        end
        return pullLoc, "pull", firstValid
    end
    return nil, nil, nil
end

--------------------------------------------------------------------------------
-- 3b. Support / Passing-Hero Opportunistic Camp Stacking (:48-:58)
-- Uses live OHA camp table (guaranteed valid 7.42 camp coordinates!) so Pos 4/5
-- supports stack nearby Ancient/Large/Medium camps for their cores whenever safe!
-- Returns: { active = bool, desire = number, phase = "approach"|"aggro"|"pull",
--            campLoc = Vector, moveLoc = Vector, target = unit|nil, reason = string }
--------------------------------------------------------------------------------
function FO.EvaluateSupportStack(bot, pos, availableCamps)
    local none = { active = false, desire = 0, reason = "no_stack_window" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end
    if (pos or 5) < 4 then return none end -- Dedicated to Pos 4/5 supports (cores self-stack in mode_farm)

    local now = getNow()
    if now < 105 then return none end
    local sec = math.floor(now) % 60
    if sec < 48 or sec > 58 then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    if U.GetHealthPct(bot) < 0.50 then return none end

    local st = MS.GetState(team)
    if st.posture == "DEFEND_BASE" or st.enemiesAtBase >= 1 then return none end

    local nearEnemies = bot:GetNearbyHeroes(1150, true, BOT_MODE_NONE) or {}
    if #nearEnemies >= 1 then return none end

    local fountain = U.GetTeamFountain(team)
    local triLoc = (team == TEAM_RADIANT) and RADIANT_TRIANGLE_CENTER or DIRE_TRIANGLE_CENTER
    local bestCampLoc, bestScore = nil, -1e9

    if availableCamps and #availableCamps > 0 then
        for i = 1, #availableCamps do
            local c = availableCamps[i]
            if c and c.cattr and c.cattr.location then
                local cLoc = c.cattr.location
                local d = U.Dist2D(bLoc, cLoc)
                if d <= 1500 then
                    local fow = FS.GetLocationFoWDanger(team, cLoc)
                    if not fow.isDangerZone then
                        local sc = 120 - d * 0.06
                        if c.type == "ancient" or c.cattr.type == "ancient" or U.Dist2D(cLoc, triLoc) <= 1300 then
                            sc = sc + 45 -- Stacking Triangle Ancients is huge GPM for carry!
                        elseif c.type == "large" or c.cattr.type == "large" then
                            sc = sc + 25
                        end
                        if sc > bestScore then
                            bestScore = sc
                            bestCampLoc = cLoc
                        end
                    end
                end
            end
        end
    else
        -- Safe fallback triangle camps when live camp table isn't passed (e.g. unit tests)
        local dTri = U.Dist2D(bLoc, triLoc)
        if dTri <= 1500 then
            bestCampLoc = triLoc
        end
    end

    if not bestCampLoc then return none end

    local distCamp = U.Dist2D(bLoc, bestCampLoc)
    local pullLoc = U.PointTowards(bestCampLoc, fountain, 780)
    local neutrals = bot:GetNearbyNeutralCreeps(900) or {}

    if sec >= 54 then
        -- Pull phase (:54..:58): run straight out of spawn box so neutrals leash out at :00!
        if #neutrals >= 1 or distCamp <= 900 then
            return {
                active  = true,
                desire  = 0.76,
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
                desire  = 0.76,
                phase   = "aggro",
                campLoc = bestCampLoc,
                moveLoc = pullLoc,
                target  = neutrals[1],
                reason  = "support_stack_aggro_camp",
            }
        elseif distCamp > 380 then
            return {
                active  = true,
                desire  = 0.75,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "support_stack_approach",
            }
        end
        return none
    else
        -- Approach phase (:48..:52): arrive right beside camp in time for :53 aggro!
        if distCamp > 380 then
            return {
                active  = true,
                desire  = 0.74,
                phase   = "approach",
                campLoc = bestCampLoc,
                moveLoc = bestCampLoc,
                target  = nil,
                reason  = "support_stack_approach",
            }
        else
            -- Already at camp waiting 1-2s for :53!
            return {
                active  = true,
                desire  = 0.74,
                phase   = "wait",
                campLoc = bestCampLoc,
                moveLoc = U.PointTowards(bestCampLoc, fountain, 360),
                target  = nil,
                reason  = "support_stack_wait_53",
            }
        end
    end
end

--------------------------------------------------------------------------------
-- 4. Gold/XP -> Roshan Objective Translator (Hooks into mode_roshan_generic.lua)
--------------------------------------------------------------------------------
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
        return d
    end

    -- Low HP / outnumbered / active enemy contest at pit check
    if U.GetHealthPct(bot) < 0.45 or st.aliveAllies < 3 then
        return math.min(d, 0.25)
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

    -- CASE 1: Won a teamfight (2+ enemy deaths, 3+ allies alive) -> Immediately translate into Roshan!
    if (st.aliveAllies - st.aliveEnemies) >= 2 and st.aliveAllies >= 3 then
        d = math.max(d, 0.84)
        if not st.canSiegeHighGround then
            d = math.max(d, 0.88) -- Claim Aegis BEFORE sieging High Ground!
        end
    end

    -- CASE 2: Dominating without Aegis (enemies alive -> secure Aegis before pushing T3!)
    if st.posture == "DOMINATING" and not st.hasAegis and st.aliveAllies >= 4 and now >= 1200 then
        local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
        -- If at least one T2 is already down, Roshan is the #1 Immortal macro play!
        if st.enemyTowers <= 6 then
            d = math.max(d, 0.80)
        end
    end

    -- CASE 3: Early Roshan Slayer + Active Item-Timing Spike (e.g. Ursa Blink/BKB, TA Deso, Huskar Armlet)
    if hasSlayer and (timing.teamSpikeActive or timing.ownSpikeCount >= 2)
        and st.aliveAllies >= 3 and st.posture ~= "BEHIND" then
        d = math.max(d, 0.78)
    end

    return math.min(0.92, d)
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
