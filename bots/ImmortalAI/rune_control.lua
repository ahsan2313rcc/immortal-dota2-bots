--------------------------------------------------------------------------------
-- ImmortalAI: Mid Rune Control, Wave Shove & Power-Rune Gank Conversion
--
-- Implements Immortal mid + Pos 4 rune macro:
--   1. Mid Wave Shove at :42–:56 before even minutes (2:00/4:00 water runes,
--      6:00/8:00/10:00/12:00/14:00 power runes) so the wave hits enemy tower
--      before walking to river.
--   2. Pre-spawn river positioning at :53–:59 for Mid (Pos 2) & Pos 4 contest
--      (split coverage: Pos 2 top/nearest river, Pos 4 opposite river!).
--   3. Safety gate using enemy_intel threat at rune location.
--   4. Power Rune -> Sidelane Gank conversion (Haste / DD / Arcane / Invis / Shield)
--      targeting killable enemies whose escape/BKB is on cooldown.
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local RC = {}

local POWER_RUNE_MODIFIERS = {
    { mod = "modifier_rune_haste",        label = "haste",  bonus = 25 },
    { mod = "modifier_rune_doubledamage", label = "dd",     bonus = 22 },
    { mod = "modifier_rune_invis",        label = "invis",  bonus = 24 },
    { mod = "modifier_rune_arcane",       label = "arcane", bonus = 16 },
    { mod = "modifier_rune_shield",       label = "shield", bonus = 14 },
}

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local function isEvenMinuteComing(now)
    if now < 95 then return false, 0 end
    local nextEven = math.ceil(now / 120) * 120
    local timeToSpawn = nextEven - now
    return true, timeToSpawn, nextEven
end

local function getPowerRuneLocations()
    local r1 = (GetRuneSpawnLocation and RUNE_POWERUP_1) and GetRuneSpawnLocation(RUNE_POWERUP_1)
        or Vector(-1640, 1110, 128)
    local r2 = (GetRuneSpawnLocation and RUNE_POWERUP_2) and GetRuneSpawnLocation(RUNE_POWERUP_2)
        or Vector(1190, -1190, 128)
    return r1, r2
end

--------------------------------------------------------------------------------
-- 1. Mid Wave Shove Timing (called by laning_brain.lua)
--------------------------------------------------------------------------------
function RC.ShouldShoveMidForRune(bot, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false end
    local isMid = (posRole == 2) or (bot.GetAssignedLane and bot:GetAssignedLane() == LANE_MID)
    if not isMid then return false end

    local now = getNow()
    if now < 100 or now > 14 * 60 then return false end

    local ok, timeToSpawn, nextEven = isEvenMinuteComing(now)
    if not ok or nextEven < 120 then return false end

    -- Shove mid wave from :42 to :56 before water (2:00, 4:00) or power (6:00+) runes
    return (timeToSpawn >= 4 and timeToSpawn <= 18)
end

--------------------------------------------------------------------------------
-- 2. Rune Contest & Pre-Spawn Positioning Desire (for mode_rune_generic.lua)
--------------------------------------------------------------------------------
function RC.EvaluateRuneDesire(bot, posRole, baseDesire)
    baseDesire = baseDesire or 0
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return baseDesire, nil end

    local now = getNow()
    local hpPct = U.GetHealthPct(bot)
    if hpPct < 0.28 then return math.min(baseDesire, 0.25), nil end

    posRole = posRole or 3
    local isMid = (posRole == 2) or (bot.GetAssignedLane and bot:GetAssignedLane() == LANE_MID)
    local isPos4 = (posRole == 4)
    if not isMid and not isPos4 then
        return baseDesire, nil
    end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local r1, r2 = getPowerRuneLocations()

    -- Split coverage: Pos 2 prefers closer river spot (or top river), Pos 4 contests opposite spot!
    local preferredRuneLoc = (U.Dist2D(bLoc, r1) <= U.Dist2D(bLoc, r2)) and r1 or r2
    if isPos4 and now >= 5 * 60 + 45 then
        preferredRuneLoc = (U.Dist2D(bLoc, r1) <= U.Dist2D(bLoc, r2)) and r2 or r1
        if U.Dist2D(bLoc, preferredRuneLoc) > 2600 then
            preferredRuneLoc = (U.Dist2D(bLoc, r1) <= U.Dist2D(bLoc, r2)) and r1 or r2
        end
    end

    -- Safety gate: don't solo-walk into 3+ enemies with ready disables at the rune!
    local threat = EI.GetThreatAt(team, preferredRuneLoc, 1000)
    if threat.enemyCount >= 3 and threat.readyDisables >= 2 then
        return math.min(baseDesire, 0.20), nil
    end

    -- Case A: Power / Water rune is currently spawned and available nearby
    if GetRuneStatus and RUNE_POWERUP_1 and RUNE_POWERUP_2 then
        local s1 = GetRuneStatus(RUNE_POWERUP_1)
        local s2 = GetRuneStatus(RUNE_POWERUP_2)
        local availLoc = nil
        if s1 == RUNE_STATUS_AVAILABLE and s2 == RUNE_STATUS_AVAILABLE then
            availLoc = (U.Dist2D(bLoc, r1) <= U.Dist2D(bLoc, r2)) and r1 or r2
        elseif s1 == RUNE_STATUS_AVAILABLE then
            availLoc = r1
        elseif s2 == RUNE_STATUS_AVAILABLE then
            availLoc = r2
        end

        if availLoc and U.Dist2D(bLoc, availLoc) <= 2600 then
            local hasBottle = (bot.FindItemSlot and bot:FindItemSlot("item_bottle") >= 0) or false
            local boost = hasBottle and 0.88 or 0.84
            if isMid or (isPos4 and now >= 6 * 60) then
                return math.max(baseDesire, boost), availLoc
            end
        end
    end

    -- Case B: Pre-spawn river rotation (:52 to :59 before even minutes, 2:00..16:00)
    if now >= 110 and now <= 16 * 60 then
        local ok, timeToSpawn, nextEven = isEvenMinuteComing(now)
        if ok and timeToSpawn >= 1 and timeToSpawn <= 8 then
            local dist = U.Dist2D(bLoc, preferredRuneLoc)
            -- Mid contests 2:00/4:00 water + 6:00+ power; Pos 4 rotates for 6:00/8:00/10:00 power runes!
            if isMid and dist <= 2200 then
                return math.max(baseDesire, 0.80), preferredRuneLoc
            elseif isPos4 and nextEven >= 360 and nextEven <= 600 and dist <= 2600 then
                return math.max(baseDesire, 0.78), preferredRuneLoc
            end
        end
    end

    return baseDesire, nil
end

--------------------------------------------------------------------------------
-- 3. Power Rune -> Sidelane Gank Conversion (called by mode_roam_generic.lua)
--------------------------------------------------------------------------------
function RC.GetActivePowerRune(bot)
    if not U.IsValidUnit(bot) then return nil, 0 end
    for i = 1, #POWER_RUNE_MODIFIERS do
        local entry = POWER_RUNE_MODIFIERS[i]
        if bot:HasModifier(entry.mod) then
            return entry.label, entry.bonus
        end
    end
    return nil, 0
end

function RC.EvaluateRuneGank(bot, posRole)
    local none = { active = false, desire = 0, target = nil, loc = nil, reason = "no_power_rune" }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return none end

    local runeLabel, runeBonus = RC.GetActivePowerRune(bot)
    if not runeLabel then return none end

    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)
    if hpPct < 0.45 or mpPct < 0.25 then return none end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = (GetUnitList and GetUnitList(UNIT_LIST_ENEMY_HEROES)) or {}

    local bestEnemy = nil
    local bestScore = -1e9
    local bestReason = "power_rune_gank_" .. runeLabel

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local eLoc = e:GetLocation()
            local dist = U.Dist2D(bLoc, eLoc)
            if dist <= 4800 then
                local kw = EI.IsKillWindowOpen(e, team)
                local eHp = U.GetHealthPct(e)
                local score = runeBonus + (1.0 - eHp) * 45 + (4800 - dist) / 140
                if kw.open then
                    score = score + 30
                elseif kw.profile and kw.profile.hasEscapeReady then
                    score = score - 18
                end
                -- Prefer sidelane targets (closer to map edges)
                if math.abs(eLoc.x) > 2200 or math.abs(eLoc.y) > 2200 then
                    score = score + 14
                end
                -- Don't dive into 3+ enemy heroes alone
                local threat = EI.GetThreatAt(team, eLoc, 1000)
                if threat.enemyCount >= 3 then
                    score = score - 45
                end
                if score > bestScore then
                    bestScore = score
                    bestEnemy = e
                    if kw.open then
                        bestReason = "power_rune_gank_" .. runeLabel .. "_" .. kw.reason
                    end
                end
            end
        end
    end

    if bestEnemy and bestScore >= 32 then
        return {
            active = true,
            desire = 0.88,
            target = bestEnemy,
            loc    = bestEnemy:GetLocation(),
            reason = bestReason,
        }
    end

    return none
end

return RC
