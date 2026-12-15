--------------------------------------------------------------------------------
-- OpenSF Master: Proactive Observer Warding, Sentry Dewarding & Anti-Invis Vision
--   - 1v1 Mode: Places free (0g) Mid High-Ground Uphill Ward (stops 25% uphill
--     miss + exposes enemy SF Raze windups in fog/night!) + dewards enemy wards!
--   - 5v5 Mode: Phase-aware Observer warding (Mid Uphill -> River/Rune Gank
--     Protection -> Roshan -> Offensive Triangle/T2 -> Defensive High-Ground),
--     plus Sentry/Dust vs invis heroes (Riki/BH/Clinkz/Shadow Blade/Silver Edge)!
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local W = {}

local state = {
    lastObsPlacedAt  = -999,
    lastSenPlacedAt  = -999,
    lastDustAt       = -999,
    placedObsSpots   = {}, -- { { loc, expiresAt } }
    placedSenSpots   = {},
}

function W.ResetForTest()
    state = {
        lastObsPlacedAt = -999,
        lastSenPlacedAt = -999,
        lastDustAt      = -999,
        placedObsSpots  = {},
        placedSenSpots  = {},
    }
end

local function hasAlliedWardNear(loc, radius, wardType)
    local now = M.Now()
    -- 1. Check live game ward list if available
    if GetUnitList and UNIT_LIST_ALLIED_WARDS then
        local wards = GetUnitList(UNIT_LIST_ALLIED_WARDS) or {}
        for i = 1, #wards do
            local w = wards[i]
            if M.IsValid(w) and M.Dist2D(w:GetLocation(), loc) <= radius then
                local nm = (w.GetUnitName and w:GetUnitName()) or ""
                if wardType == "obs" and string.find(nm, "observer") then return true end
                if wardType == "sen" and string.find(nm, "sentry") then return true end
                if not wardType then return true end
            end
        end
    end
    -- 2. Check our own placement memory (covers test mocks & ward-spawn frame delay)
    local list = (wardType == "sen") and state.placedSenSpots or state.placedObsSpots
    for i = #list, 1, -1 do
        if list[i].expiresAt < now then
            table.remove(list, i)
        elseif M.Dist2D(list[i].loc, loc) <= radius then
            return true
        end
    end
    return false
end

local function findWardItem(bot, wantType)
    -- Direct Observer / Sentry items first
    local directName = (wantType == "sen") and "item_ward_sentry" or "item_ward_observer"
    local it = M.FindReadyItem(bot, directName)
    if it then return it, false end

    -- Combined Observer+Sentry Ward Dispenser (`item_ward_dispenser`)
    local disp = M.FindReadyItem(bot, "item_ward_dispenser")
    if disp then
        -- Valve API: GetToggleState() == false -> Observer active, true -> Sentry active
        local isSentryActive = disp.GetToggleState and disp:GetToggleState() or false
        local primary = (disp.GetCurrentCharges and disp:GetCurrentCharges()) or 1
        local secondary = (disp.GetSecondaryCharges and disp:GetSecondaryCharges()) or 0
        if wantType == "obs" then
            if (not isSentryActive) and primary > 0 then return disp, false end
            if isSentryActive and secondary > 0 then return disp, true end -- needs toggle!
        else
            if isSentryActive and primary > 0 then return disp, false end
            if (not isSentryActive) and secondary > 0 then return disp, true end -- needs toggle!
        end
    end
    return nil, false
end

-- 1. Immediate Dewarding: Right-click any visible enemy Observer/Sentry ward in range!
function W.TryAttackVisibleEnemyWard(bot, enemies)
    if not M.IsValid(bot) or not GetUnitList or not UNIT_LIST_ENEMY_WARDS then return false, nil end
    local bLoc = bot:GetLocation()
    local atkRange = M.GetAttackRange(bot)
    local wards = GetUnitList(UNIT_LIST_ENEMY_WARDS) or {}
    local bestWard, bestDist = nil, 99999
    for i = 1, #wards do
        local w = wards[i]
        if M.IsValidEnemy(w) then
            local d = M.Dist2D(bLoc, w:GetLocation())
            if d <= atkRange + 120 and d < bestDist then
                bestDist = d
                bestWard = w
            end
        end
    end
    if bestWard then
        -- Don't suicide into 2+ enemies to hit a ward
        if M.CountNearbyHeroes(enemies, bestWard:GetLocation(), 650) >= 2 and M.HealthPct(bot) < 0.70 then
            return false, nil
        end
        bot:Action_AttackUnit(bestWard, true)
        return true, "deward_enemy_ward"
    end
    return false, nil
end

-- 2. Reactive Anti-Invis Dust / Sentry in Combat!
function W.TryRevealInvisEnemies(bot, enemies)
    if not M.IsValid(bot) or not enemies or #enemies == 0 then return false, nil end
    local now = M.Now()
    local bLoc = bot:GetLocation()

    local needReveal = false
    local nearInvisLoc = nil
    for i = 1, #enemies do
        local e = enemies[i]
        if M.IsValid(e) then
            local eLoc = e:GetLocation()
            local d = M.Dist2D(bLoc, eLoc)
            local name = (e.GetUnitName and e:GetUnitName()) or ""
            local isInvisHero = C.INVIS_HEROES[name]
            local isStealthed = (e.IsInvisible and e:IsInvisible())
                or (e.HasModifier and (e:HasModifier("modifier_item_invisibility_edge_windwalk")
                    or e:HasModifier("modifier_item_silver_edge_windwalk")
                    or e:HasModifier("modifier_item_glimmer_cape_fade")))
            local lowEscape = isInvisHero and M.HealthPct(e) < 0.55 and d <= 900
            if (isStealthed or lowEscape) and d <= 1000 then
                needReveal = true
                nearInvisLoc = eLoc
                break
            end
        end
    end

    if not needReveal then return false, nil end

    -- Prefer Dust of Appearance (instant 1050u AoE + slow!)
    local dust = M.FindReadyItem(bot, "item_dust")
    if dust and (now - state.lastDustAt) >= 4.0 then
        bot:Action_UseAbility(dust)
        state.lastDustAt = now
        return true, "use_dust_anti_invis"
    end

    -- Fallback: Drop Sentry Ward right in the fight pocket!
    local sen, needsToggle = findWardItem(bot, "sen")
    if sen and (now - state.lastSenPlacedAt) >= 3.0 and not hasAlliedWardNear(bLoc, 750, "sen") then
        if needsToggle then
            bot:Action_UseAbilityOnEntity(sen, bot)
            return true, "toggle_ward_dispenser_sentry"
        end
        local placeLoc = nearInvisLoc and M.PointTowards(bLoc, nearInvisLoc, math.min(450, M.Dist2D(bLoc, nearInvisLoc))) or bLoc
        bot:Action_UseAbilityOnLocation(sen, placeLoc)
        state.lastSenPlacedAt = now
        state.placedSenSpots[#state.placedSenSpots + 1] = { loc = placeLoc, expiresAt = now + 420 }
        return true, "place_combat_anti_invis_sentry"
    end

    return false, nil
end

-- Pick the highest-value Observer Ward location for current mode, game clock & map state
function W.ChooseBestObserverSpot(bot, isMultiHero, enemies)
    local team = bot:GetTeam()
    local now  = M.Now()
    local bLoc = bot:GetLocation()

    -- A. 1v1 Mode: Only Mid High-Ground Uphill Ward (if enabled)!
    if not isMultiHero then
        if not C.ALLOW_1V1_MID_WARD then return nil, nil end
        local spot = C.MID_UPHILL_WARD[team]
        if spot and not hasAlliedWardNear(spot, 800, "obs") then
            return spot, "ward_1v1_mid_uphill"
        end
        return nil, nil
    end

    -- B. 5v5 Mode: Dynamic Phase-Aware Warding Candidates
    local candidates = {}

    -- Early laning (0:00 - 11:00): Mid uphill vision first, then River gank protection!
    if now < 660 then
        candidates[#candidates + 1] = { loc = C.MID_UPHILL_WARD[team], tag = "ward_5v5_mid_uphill", prio = 100 }
        local river = C.RIVER_WARDS[team] or {}
        for i = 1, #river do
            candidates[#candidates + 1] = { loc = river[i], tag = "ward_5v5_river_gank", prio = 88 - i * 4 }
        end
    else
        -- Mid/Late Game (11:00+): Roshan vision, Offensive Push/Triangle, or Defensive T2/Base!
        local myT1 = M.GetMidT1(team)
        local enT1 = M.GetMidT1(M.GetEnemyTeam(bot))
        local behind = (not M.IsValid(myT1)) and M.IsValid(enT1)

        candidates[#candidates + 1] = { loc = C.ROSHAN_WARD, tag = "ward_5v5_roshan", prio = 95 }
        if behind then
            local def = C.DEFENSIVE_WARDS[team] or {}
            for i = 1, #def do
                candidates[#candidates + 1] = { loc = def[i], tag = "ward_5v5_defensive", prio = 92 - i * 4 }
            end
        else
            local off = C.OFFENSIVE_WARDS[team] or {}
            for i = 1, #off do
                candidates[#candidates + 1] = { loc = off[i], tag = "ward_5v5_offensive", prio = 90 - i * 4 }
            end
        end
        local river = C.RIVER_WARDS[team] or {}
        for i = 1, #river do
            candidates[#candidates + 1] = { loc = river[i], tag = "ward_5v5_river_control", prio = 78 - i * 4 }
        end
    end

    local bestSpot, bestTag, bestScore = nil, nil, -99999
    for i = 1, #candidates do
        local c = candidates[i]
        if c.loc and not hasAlliedWardNear(c.loc, 950, "obs") then
            local d = M.Dist2D(bLoc, c.loc)
            local danger = M.CountNearbyHeroes(enemies, c.loc, 850)
            -- Never walk blindly into 2+ visible enemies to ward!
            if danger < 2 and d <= 2600 then
                local sc = c.prio - d * 0.025 - danger * 35
                if sc > bestScore then
                    bestScore = sc
                    bestSpot  = c.loc
                    bestTag   = c.tag
                end
            end
        end
    end

    return bestSpot, bestTag
end

-- 3. Proactive Observer Placement & Mid-Hill Sentry Dewarding
function W.Execute(bot, enemies, isMultiHero)
    if not M.IsValid(bot) then return false, nil end
    local now  = M.Now()
    local bLoc = bot:GetLocation()
    local team = bot:GetTeam()

    -- A. Always pop Dust/Sentry immediately vs active invis threats!
    local rev, revTag = W.TryRevealInvisEnemies(bot, enemies)
    if rev then return true, revTag end

    -- B. Attack visible enemy wards for free gold & vision denial!
    local dew, dewTag = W.TryAttackVisibleEnemyWard(bot, enemies)
    if dew then return true, dewTag end

    -- Don't place wards mid-fight when low HP or taking heavy hero aggro!
    if M.HealthPct(bot) < 0.40 or M.CountNearbyHeroes(enemies, bLoc, 600) >= 2 then
        return false, nil
    end

    -- C. Place Observer Ward on optimal spot!
    local obs, obsNeedsToggle = findWardItem(bot, "obs")
    if obs and (now - state.lastObsPlacedAt) >= 4.0 and now >= -10 then
        local spot, tag = W.ChooseBestObserverSpot(bot, isMultiHero, enemies)
        if spot then
            local d = M.Dist2D(bLoc, spot)
            if d <= 500 then
                if obsNeedsToggle then
                    bot:Action_UseAbilityOnEntity(obs, bot)
                    return true, "toggle_ward_dispenser_obs"
                end
                bot:Action_UseAbilityOnLocation(obs, spot)
                state.lastObsPlacedAt = now
                state.placedObsSpots[#state.placedObsSpots + 1] = { loc = spot, expiresAt = now + 355 }
                return true, tag
            elseif d <= (isMultiHero and 1600 or 1150) then
                -- Walk safely toward ward spot (never walk through enemy T1!)
                local enT1 = M.GetMidT1(M.GetEnemyTeam(bot))
                if (not M.IsValid(enT1)) or M.Dist2D(spot, enT1:GetLocation()) > 760 then
                    bot:Action_MoveToLocation(spot)
                    return true, tag .. "_approach"
                end
            end
        end
    end

    -- D. Proactive Mid-Hill Sentry Dewarding (5v5 or when carrying a Sentry near our mid ramp!)
    local sen, senNeedsToggle = findWardItem(bot, "sen")
    if sen and (now - state.lastSenPlacedAt) >= 6.0 and now >= 30 then
        local senSpot = C.MID_DEWARD_SENTRY[team]
        if senSpot and not hasAlliedWardNear(senSpot, 850, "sen") then
            local d = M.Dist2D(bLoc, senSpot)
            if d <= 500 then
                if senNeedsToggle then
                    bot:Action_UseAbilityOnEntity(sen, bot)
                    return true, "toggle_ward_dispenser_sentry"
                end
                bot:Action_UseAbilityOnLocation(sen, senSpot)
                state.lastSenPlacedAt = now
                state.placedSenSpots[#state.placedSenSpots + 1] = { loc = senSpot, expiresAt = now + 420 }
                return true, "place_mid_deward_sentry"
            end
        end
    end

    return false, nil
end

return W
