--------------------------------------------------------------------------------
-- ImmortalAI: FoW Enemy Danger Heatmap & Coordinated 3-4 Man Smoke Rally
-- Strictly FoW-legal (zero cheats):
--   1. FoW Danger Heatmap: tracks every enemy hero's last-seen position and
--      timestamp via live vision + GetHeroLastSeenInfo(), projecting expanding
--      gank-arrival threat rings so farming cores dodge ganks before enemies
--      appear on vision.
--   2. Coordinated 3-4 Man Smoke-Gank Rally:
--        GATHERING -> POP_SMOKE -> MARCHING
--      Triggers on item-timing power spikes (BKB/Blink/Deso/Orchid), ready
--      teamfight ults, or comeback pickoff windows; rallies 3-4 allies to a
--      safe fog staging point, pops Smoke cleanly with 0 enemies in 1150u,
--      and marches together onto the enemy carry's farming zone or Roshan!
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
local EI  = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local FS = {}

local fowMemory  = {} -- [team] = { updatedAt = t, enemies = { [pid] = { loc, time, heroName, isGanker, visible } } }
local smokePlans = {} -- [team] = { state, carrierPid, stageLoc, targetLoc, startedAt, marchUntil, reason }
local smokeCooldownUntil = {} -- [team] = timestamp

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

local function isDangerousGanker(heroName)
    local p = HMP.GetProfile(heroName)
    return p.gankStyle == "pickoff_hunter" or p.gankStyle == "ult_cd_playmaker"
end

function FS.ResetForTest()
    fowMemory  = {}
    smokePlans = {}
    smokeCooldownUntil = {}
end

--------------------------------------------------------------------------------
-- 1. FoW-Legal Enemy Last-Seen Memory & Danger Heatmap
--------------------------------------------------------------------------------
function FS.UpdateFoW(team, forceRefresh)
    local now = getNow()
    local mem = fowMemory[team]
    if mem and not forceRefresh and (now - mem.updatedAt) < 0.35 then
        return mem
    end
    if not mem then
        mem = { updatedAt = 0, enemies = {} }
        fowMemory[team] = mem
    end
    mem.updatedAt = now

    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local visibleByPid = {}

    -- A. Record all currently visible enemy heroes
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local eList = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #eList do
            local e = eList[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and e:GetTeam() == enemyTeam then
                local pid = (e.GetPlayerID and e:GetPlayerID()) or (e:GetUnitName() or ("e" .. i))
                local hName = e:GetUnitName() or ""
                visibleByPid[pid] = true
                mem.enemies[pid] = {
                    loc      = e:GetLocation(),
                    time     = now,
                    heroName = hName,
                    isGanker = isDangerousGanker(hName),
                    visible  = true,
                }
            end
        end
    end

    -- B. Pull official FoW-legal GetHeroLastSeenInfo() for unseen alive enemies
    if GetTeamPlayers then
        local pids = GetTeamPlayers(enemyTeam) or {}
        for _, pid in pairs(pids) do
            if not visibleByPid[pid] then
                local alive = (not IsHeroAlive) or IsHeroAlive(pid)
                local hName = (GetSelectedHeroName and GetSelectedHeroName(pid)) or ""
                local entry = mem.enemies[pid]
                if not alive then
                    -- Dead enemy poses zero FoW gank threat!
                    if entry then
                        entry.visible = false
                        entry.dead = true
                    end
                else
                    local lsLoc, lsTime = nil, nil
                    if GetHeroLastSeenInfo then
                        local ok, info = pcall(GetHeroLastSeenInfo, pid)
                        if ok and info and info[1] and info[1].location then
                            lsLoc = info[1].location
                            lsTime = now - (info[1].time_since_seen or 0)
                        end
                    end
                    if lsLoc then
                        mem.enemies[pid] = {
                            loc      = lsLoc,
                            time     = lsTime or now,
                            heroName = hName ~= "" and hName or (entry and entry.heroName or ""),
                            isGanker = isDangerousGanker(hName ~= "" and hName or (entry and entry.heroName or "")),
                            visible  = false,
                            dead     = false,
                        }
                    elseif entry then
                        entry.visible = false
                        entry.dead = false
                    else
                        mem.enemies[pid] = {
                            loc      = nil,
                            time     = now - 15.0,
                            heroName = hName,
                            isGanker = isDangerousGanker(hName),
                            visible  = false,
                            dead     = false,
                        }
                    end
                end
            end
        end
    end

    return mem
end

--------------------------------------------------------------------------------
-- Query FoW Gank Danger Score at Any Map Location (0 .. 100)
-- Returns: { danger, missingEnemies, missingGankers, isDangerZone, nearestGhostDist }
--------------------------------------------------------------------------------
function FS.GetLocationFoWDanger(team, loc)
    if not loc then
        return { danger = 0, missingEnemies = 0, missingGankers = 0, isDangerZone = false, nearestGhostDist = 99999 }
    end

    local mem = FS.UpdateFoW(team)
    local now = getNow()
    local danger = 0
    local missingEnemies = 0
    local missingGankers = 0
    local nearestGhostDist = 99999

    -- Is this location deep in enemy half of the map?
    local deepEnemySide = (team == TEAM_RADIANT and (loc.x + loc.y) > 900)
        or (team == TEAM_DIRE and (loc.x + loc.y) < -900)
    local midRiverOrFurther = (team == TEAM_RADIANT and (loc.x + loc.y) > -600)
        or (team == TEAM_DIRE and (loc.x + loc.y) < 600)

    for _, e in pairs(mem.enemies) do
        if not e.dead then
            if e.visible and e.loc then
                -- Currently visible enemy close to our farming spot
                local d = U.Dist2D(e.loc, loc)
                if d < 1850 then
                    danger = danger + (1.0 - d / 1950) * (e.isGanker and 36 or 24)
                end
            else
                -- Alive enemy missing in Fog of War!
                missingEnemies = missingEnemies + 1
                if e.isGanker then missingGankers = missingGankers + 1 end

                local dt = math.max(0, now - (e.time or (now - 10)))
                if e.loc and dt >= 1.0 and dt <= 28.0 then
                    local dist = U.Dist2D(e.loc, loc)
                    if dist < nearestGhostDist then nearestGhostDist = dist end
                    local maxReach = dt * (e.isGanker and 440 or 350) + 750
                    if dist <= maxReach then
                        local proximity = math.max(0.15, 1.0 - (dist / (maxReach + 800)))
                        -- Peak gank arrival danger between 3s and 16s after vanishing!
                        local timeFade = (dt <= 16.0) and 1.0 or math.max(0.35, 1.0 - (dt - 16.0) / 18.0)
                        local gankerMult = e.isGanker and 1.50 or 1.00
                        danger = danger + 26.0 * proximity * timeFade * gankerMult
                    end
                elseif dt > 10.0 and dt <= 60.0 then
                    -- Long-missing enemy in dark fog: dangerous if farming past the river
                    if deepEnemySide then
                        danger = danger + (e.isGanker and 20 or 12)
                    elseif midRiverOrFurther then
                        danger = danger + (e.isGanker and 11 or 6)
                    end
                end
            end
        end
    end

    -- Extra darkness multiplier when 3+ enemies vanish simultaneously (likely Smoke gank!)
    if missingEnemies >= 3 and midRiverOrFurther then
        danger = danger + 18
        if deepEnemySide then danger = danger + 16 end
    end

    danger = math.max(0, math.min(100, danger))
    return {
        danger           = danger,
        missingEnemies   = missingEnemies,
        missingGankers   = missingGankers,
        isDangerZone     = (danger >= 45),
        nearestGhostDist = nearestGhostDist,
    }
end

--------------------------------------------------------------------------------
-- 2. Coordinated 3-4 Man Smoke-Gank Rally State Machine
--------------------------------------------------------------------------------
local function findSmokeCarrier(team)
    if not GetUnitList or not UNIT_LIST_ALLIED_HEROES then return nil, nil end
    local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team then
            local smoke = U.FindActiveItem(a, "item_smoke_of_deceit")
            if smoke then
                return a, smoke
            end
        end
    end
    return nil, nil
end

local function pickSmokeHuntTarget(team)
    local mem = FS.UpdateFoW(team)
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local now = getNow()

    -- 1. Hunt the most recently seen enemy hero (prefer farming cores / backliners!)
    local bestLoc, bestScore = nil, -9999
    for _, e in pairs(mem.enemies) do
        if not e.dead and e.loc then
            local dt = math.max(0, now - (e.time or now))
            if dt <= 22.0 then
                local sc = 100 - dt * 3.0
                local prof = HMP.GetProfile(e.heroName)
                if prof.farmStyle == "ancient_flash" or prof.farmStyle == "elusive_split" then
                    sc = sc + 30 -- Priority gank onto enemy scaling carry!
                end
                local kw = EI.IsKillWindowOpen(e.heroName, team)
                if kw and kw.open then
                    sc = sc + 38 -- Exploit enemy BKB / escape on cooldown!
                end
                if U.Dist2D(e.loc, U.GetTeamFountain(enemyTeam)) < 2600 then
                    sc = sc - 80 -- Don't smoke straight into enemy fountain!
                end
                if sc > bestScore then
                    bestScore = sc
                    bestLoc = e.loc
                end
            end
        end
    end
    if bestLoc then return bestLoc end

    -- 2. Fallback: invade enemy triangle / main jungle!
    if team == TEAM_RADIANT then
        return Vector(2600, 1200, 256) -- Dire jungle / triangle entrance
    else
        return Vector(-2600, -1400, 256) -- Radiant jungle / triangle entrance
    end
end

local function pickSafeStagingLoc(team, carrier)
    local cLoc = carrier:GetLocation()
    local fountain = U.GetTeamFountain(team)
    -- Stage slightly back toward our side of the map so enemies can't spot the smoke pop!
    return U.PointTowards(cLoc, fountain, 260)
end

local function countAlliesNear(team, loc, radius)
    if not GetUnitList or not UNIT_LIST_ALLIED_HEROES then return 0, {} end
    local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
    local list = {}
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:GetTeam() == team
            and U.Dist2D(a:GetLocation(), loc) <= radius then
            list[#list + 1] = a
        end
    end
    return #list, list
end

local function countVisibleEnemiesNear(loc, radius)
    if not GetUnitList or not UNIT_LIST_ENEMY_HEROES then return 0 end
    local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    local cnt = 0
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(e:GetLocation(), loc) <= radius then
            cnt = cnt + 1
        end
    end
    return cnt
end

function FS.UpdateSmokePlan(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return nil end
    local team = bot:GetTeam()
    local now = getNow()
    local st = MS.GetState(team)
    local plan = smokePlans[team]

    -- Abort smoke plans immediately if our base is under siege!
    if st.posture == "DEFEND_BASE" or st.enemiesAtBase >= 2 then
        smokePlans[team] = nil
        return nil
    end

    -- Handle active MARCHING phase
    if plan and plan.state == "MARCHING" then
        -- Refresh hunt target if a good enemy target just appeared on vision
        local freshTarget = pickSmokeHuntTarget(team)
        if freshTarget then plan.targetLoc = freshTarget end

        -- Check if anyone is still smoked OR within grace time
        local anySmoked = false
        if GetUnitList and UNIT_LIST_ALLIED_HEROES then
            local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
            for i = 1, #allies do
                if U.IsValidUnit(allies[i]) and allies[i]:GetTeam() == team
                    and allies[i]:HasModifier("modifier_smoke_of_deceit") then
                    anySmoked = true
                    break
                end
            end
        end
        if (not anySmoked and now > (plan.startedAt + 3.0)) or now >= (plan.marchUntil or 0) then
            smokePlans[team] = nil
            smokeCooldownUntil[team] = now + 75.0
            return nil
        end
        return plan
    end

    -- Handle active GATHERING / POP_SMOKE phase
    if plan and (plan.state == "GATHERING" or plan.state == "POP_SMOKE") then
        -- Timeout after 10s if teammates couldn't gather cleanly (prevents aimless wandering!)
        if now - plan.startedAt > 10.0 then
            smokePlans[team] = nil
            smokeCooldownUntil[team] = now + 75.0
            return nil
        end
        local carrier, smokeItem = findSmokeCarrier(team)
        if not carrier or not smokeItem then
            -- Smoke was popped! Transition to MARCHING!
            plan.state = "MARCHING"
            plan.marchUntil = now + 24.0
            plan.targetLoc = pickSmokeHuntTarget(team)
            return plan
        end
        plan.carrier = carrier
        plan.smokeItem = smokeItem
        local cLoc = carrier:GetLocation()
        local nearAllyCount = countAlliesNear(team, cLoc, 800)
        local nearEnemyCount = countVisibleEnemiesNear(cLoc, 1150)

        -- Ready to pop Smoke when >= 3 allies are grouped (or >= 2 after 5s wait) and NO enemy within 1150u!
        local needed = (now - plan.startedAt >= 5.0) and 2 or 3
        if nearAllyCount >= needed and nearEnemyCount == 0 then
            plan.state = "POP_SMOKE"
        else
            plan.state = "GATHERING"
            plan.stageLoc = cLoc
        end
        return plan
    end

    -- Evaluate starting a NEW Smoke Rally (respecting 75s team cooldown!)
    if now < 420.0 or now < (smokeCooldownUntil[team] or 0) or st.aliveAllies < 3 or st.aliveEnemies < 2 then
        return nil
    end

    local carrier, smokeItem = findSmokeCarrier(team)
    if not carrier or not smokeItem then return nil end

    -- Don't start a smoke right next to visible enemies OR if allies are split far across the map!
    local cLoc = carrier:GetLocation()
    if countVisibleEnemiesNear(cLoc, 1200) > 0 then
        return nil
    end
    if countAlliesNear(team, cLoc, 2200) < 2 then
        return nil
    end

    -- Check strategic Smoke Triggers:
    local spike = HMP.GetTeamSpikeState(team)
    local reason = nil
    if spike.active then
        reason = "item_timing_spike_" .. (spike.itemName or "core")
    elseif st.posture == "BEHIND" and st.aliveAllies >= 4 then
        reason = "comeback_pickoff_smoke"
    else
        -- Trigger if a playmaker/ult-CD hero has key ult ready!
        local prof = HMP.GetProfile(bot)
        local ultReady = HMP.IsKeyUltReady(bot)
        if (prof.gankStyle == "pickoff_hunter" or prof.gankStyle == "ult_cd_playmaker") and ultReady then
            reason = "playmaker_ult_smoke"
        end
    end

    if not reason then return nil end

    plan = {
        state      = "GATHERING",
        carrier    = carrier,
        carrierPid = carrier.GetPlayerID and carrier:GetPlayerID() or nil,
        smokeItem  = smokeItem,
        stageLoc   = pickSafeStagingLoc(team, carrier),
        targetLoc  = pickSmokeHuntTarget(team),
        startedAt  = now,
        marchUntil = now + 35.0,
        reason     = reason,
    }
    smokePlans[team] = plan
    return plan
end

--------------------------------------------------------------------------------
-- Public API: Get Smoke Rally Directive for This Bot
-- Returns: { active = bool, desire = number, action = "pop_smoke"|"gather"|"march", loc = Vector, item = item, reason = string }
--------------------------------------------------------------------------------
function FS.GetSmokeDirective(bot)
    local none = { active = false, desire = 0, action = "none" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end

    local plan = FS.UpdateSmokePlan(bot)
    if not plan then return none end

    local timing = HMP.UpdateAndGetTimingState(bot)
    local prof   = HMP.GetProfile(bot)
    local bLoc   = bot:GetLocation()

    -- If this bot is the Smoke Carrier and we're ready to POP_SMOKE -> pop immediately!
    if plan.state == "POP_SMOKE" and plan.carrier == bot and plan.smokeItem and plan.smokeItem:IsFullyCastable() then
        return {
            active = true,
            desire = 0.80,
            action = "pop_smoke",
            item   = plan.smokeItem,
            loc    = plan.targetLoc,
            reason = plan.reason,
        }
    end

    -- MARCHING phase: all smoked allies march together onto targetLoc!
    if plan.state == "MARCHING" then
        if bot:HasModifier("modifier_smoke_of_deceit") then
            return {
                active = true,
                desire = 0.80,
                action = "march",
                loc    = plan.targetLoc,
                reason = plan.reason,
            }
        end
        return none
    end

    -- GATHERING phase: pull ONLY nearby allies within 2400u (never pull Pos 1 farming across the map!)
    if plan.state == "GATHERING" or plan.state == "POP_SMOKE" then
        -- Don't pull a hard carry who is <650g away from finishing a core item (unless they're the carrier)
        if plan.carrier ~= bot and timing.holdForTiming and prof.gankStyle == "core_farmer" then
            return none
        end
        -- Don't pull low-HP/low-mana heroes into a Smoke gank
        if U.GetHealthPct(bot) < 0.62 or U.GetManaPct(bot) < 0.35 then
            return none
        end
        local distToStage = U.Dist2D(bLoc, plan.stageLoc)
        if distToStage <= 2400 then
            return {
                active = true,
                desire = (plan.carrier == bot) and 0.76 or 0.74,
                action = "gather",
                loc    = plan.stageLoc,
                reason = plan.reason,
            }
        end
    end

    return none
end

--------------------------------------------------------------------------------
-- Public API: Execute a Smoke Directive
--------------------------------------------------------------------------------
function FS.ExecuteSmokeDirective(bot, dir)
    if not U.IsValidUnit(bot) or not dir or not dir.active then return false end
    local team = bot:GetTeam()

    if dir.action == "pop_smoke" and dir.item and dir.item:IsFullyCastable() then
        bot:Action_UseAbility(dir.item)
        local plan = smokePlans[team]
        if plan then
            plan.state = "MARCHING"
            plan.marchUntil = getNow() + 26.0
        end
        return true
    elseif dir.action == "gather" and dir.loc then
        bot:Action_MoveToLocation(dir.loc)
        return true
    elseif dir.action == "march" and dir.loc then
        bot:Action_MoveToLocation(dir.loc)
        return true
    end
    return false
end

--------------------------------------------------------------------------------
-- 6. Pro Smoke of Deceit Trigger (Fixes OHA's `or` -> `and` safety bug and
--    lets supports reliably pop Smoke with grouped allies for ganks/Roshan/invades!)
--------------------------------------------------------------------------------
function FS.ShouldPopSmokeNow(bot)
    if not bot or not bot.IsAlive or not bot:IsAlive() then return false, "dead" end
    if bot.HasModifier and bot:HasModifier("modifier_smoke_of_deceit") then
        return false, "already_smoked"
    end

    local SAFE_RADIUS = 1200
    local SMOKE_AOE = 1050

    -- Strict safety: BOTH 0 visible enemy heroes AND 0 enemy towers within 1200u!
    local nearEnemies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(SAFE_RADIUS, true, BOT_MODE_NONE)) or {}
    local nearTowers = (bot.GetNearbyTowers and bot:GetNearbyTowers(SAFE_RADIUS, true)) or {}
    if #nearEnemies > 0 or #nearTowers > 0 then
        return false, "enemy_or_tower_nearby"
    end

    -- Collect healthy non-illusion allies within Smoke AoE (1050u)
    local nearAllies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(SMOKE_AOE, false, BOT_MODE_NONE)) or {}
    local groupedCount = 0
    for i = 1, #nearAllies do
        local a = nearAllies[i]
        if a ~= nil and a ~= bot and a.IsAlive and a:IsAlive()
            and (not a.IsIllusion or not a:IsIllusion())
            and (not a.HasModifier or not a:HasModifier("modifier_smoke_of_deceit"))
        then
            local aEnemies = (a.GetNearbyHeroes and a:GetNearbyHeroes(SAFE_RADIUS, true, BOT_MODE_NONE)) or {}
            local aTowers = (a.GetNearbyTowers and a:GetNearbyTowers(SAFE_RADIUS, true)) or {}
            if #aEnemies > 0 or #aTowers > 0 then
                return false, "ally_near_enemy_or_tower"
            end
            local aMax = (a.GetMaxHealth and a:GetMaxHealth()) or 1
            local aHpPct = (a.GetHealth and a:GetHealth() / math.max(1, aMax)) or 1.0
            if aHpPct >= 0.50 then
                groupedCount = groupedCount + 1
            end
        end
    end

    local now = getNow()

    -- Pre-game smoke out of fountain (-55..-15) with >= 2 teammates for deep ward / rune contest
    if now < -10 and now > -58 and groupedCount >= 2 then
        return true, "pregame_group_smoke"
    end

    -- Need at least 2 nearby healthy allies (>= 3 heroes total smoked together!)
    if groupedCount < 2 then
        return false, "not_enough_allies"
    end

    -- Do not waste smoke while defending own base/ancient
    if GetAncient and bot.GetTeam then
        local ownAnc = GetAncient(bot:GetTeam())
        if ownAnc and U.Dist2D(bot:GetLocation(), ownAnc:GetLocation()) < 2600 then
            -- Allow only if leaving fountain for a coordinated smoke plan or Roshan!
            local mode = (bot.GetActiveMode and bot:GetActiveMode()) or 0
            local dir = FS.GetSmokeDirective(bot)
            if mode ~= BOT_MODE_ROSHAN and not (dir and dir.action == "pop_smoke") then
                return false, "inside_base"
            end
        end
    end

    -- 1. Active ImmortalAI Smoke Rally plan ready to pop
    local dir = FS.GetSmokeDirective(bot)
    if dir and dir.action == "pop_smoke" then
        return true, "smoke_plan_rally"
    end

    local mode = (bot.GetActiveMode and bot:GetActiveMode()) or 0

    -- 2. Heading to Roshan with >= 3 heroes (far enough from pit that smoke conceals approach)
    if mode == BOT_MODE_ROSHAN then
        return true, "roshan_approach_smoke"
    end

    -- 3. Grouped hunting / roaming / invading past 7:00
    if now >= 7 * 60 and (
        mode == BOT_MODE_ROAM
        or mode == BOT_MODE_TEAM_ROAM
        or mode == BOT_MODE_GANK
        or mode == BOT_MODE_ATTACK
        or (now >= 12 * 60 and (
            mode == BOT_MODE_PUSH_TOWER_TOP
            or mode == BOT_MODE_PUSH_TOWER_MID
            or mode == BOT_MODE_PUSH_TOWER_BOT
        ))
    ) then
        return true, "grouped_hunt_smoke"
    end

    -- 4. Grouped >= 4 heroes past 14:00 moving together outside base
    if now >= 14 * 60 and groupedCount >= 3 then
        return true, "grouped_team_smoke"
    end

    return false, "no_window"
end

return FS

