--------------------------------------------------------------------------------
-- ImmortalAI: Immortal Retreat, Fog/Tree Juking & Clutch Survival
--
-- Replaces straight-line fountain retreats with threat-aware escape pathing
-- and combat-math / enemy-cooldown-driven clutch survival:
--   1. TryClutchSave(bot):
--      - Lethal-window instant saves: Cheese, Wand/Stick, Faerie Fire, Satanic
--      - Reactive BKB vs incoming projectiles or ready enemy disables (enemy_intel)
--      - Self-dispels: Manta, Lotus Orb, Guardian Greaves
--      - Glimmer self, Ghost Scepter vs physical, Eul's/Wind Waker dodge
--      - Escape Blink / Force Staff toward safe direction
--      - Smart BKB-TP or CD-aware TP out (when enemy interrupts are on CD!)
--   2. ComputeSmartRetreatLocation(bot):
--      - Scores running toward healthy allies / saving supports / friendly towers /
--        fountain / tree-line fog breaks, avoiding enemy centroids & threat zones.
--   3. ExecuteRetreat(bot):
--      - Runs TryClutchSave first, then moves to best computed escape vector.
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local SV = {}

local BLINK_ITEMS = {
    "item_blink",
    "item_overwhelming_blink",
    "item_swift_blink",
    "item_arcane_blink",
}

local function findAnyReadyItem(bot, names)
    for i = 1, #names do
        local it = U.FindActiveItem(bot, names[i])
        if it then return it, names[i] end
    end
    return nil, nil
end

local function isMostlyPhysicalThreat(enemies)
    local phys, magic = 0, 0
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local atk = (e.GetAttackDamage and e:GetAttackDamage()) or 70
            if atk >= 115 then phys = phys + 1 else magic = magic + 1 end
        end
    end
    return phys >= magic and phys >= 1
end

--------------------------------------------------------------------------------
-- 1. Smart Retreat Destination (Allies / Towers / Trees / Fountain)
--------------------------------------------------------------------------------
function SV.ComputeSmartRetreatLocation(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local fountain = U.GetTeamFountain(team)

    local enemies = bot:GetNearbyHeroes(1500, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1600, false, BOT_MODE_NONE) or {}
    local aTowers = bot:GetNearbyTowers(1600, false) or {}
    local eTowers = bot:GetNearbyTowers(1400, true) or {}

    -- No nearby enemies -> clean retreat straight toward fountain
    if #enemies == 0 then
        return { loc = fountain, reason = "clear_fountain_retreat" }
    end

    -- Collect weighted threat positions from visible enemies
    local threats = {}
    local cx, cy = 0, 0
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local prof = EI.GetEnemyProfile(e, team)
            local eLoc = e:GetLocation()
            local w = 0.7 + (prof.threatScore or 30) / 80.0
            threats[#threats + 1] = { loc = eLoc, weight = w }
            cx = cx + eLoc.x
            cy = cy + eLoc.y
        end
    end
    if #threats == 0 then
        return { loc = fountain, reason = "clear_fountain_retreat" }
    end
    cx = cx / #threats
    cy = cy / #threats

    -- Helper to score any candidate point ~650 units away
    local bestLoc = U.PointTowards(bLoc, fountain, 700)
    local bestScore = -1e9
    local bestReason = "fountain_vector"

    local function evalCandidate(pt, baseBonus, reason)
        local score = baseBonus or 0

        -- Distance away from every enemy threat (heavily penalized if walking INTO an enemy!)
        local minEnemyDist = 99999
        for i = 1, #threats do
            local d = U.Dist2D(pt, threats[i].loc)
            if d < minEnemyDist then minEnemyDist = d end
            score = score + math.min(1400, d) * 0.55 * threats[i].weight
            if d < 420 then
                score = score - (420 - d) * 2.2 * threats[i].weight
            end
        end

        -- Penalty for stepping into enemy tower range
        for i = 1, #eTowers do
            local et = eTowers[i]
            if et and et:IsAlive() then
                local dt = U.Dist2D(pt, et:GetLocation())
                if dt < 880 then
                    score = score - (880 - dt) * 1.8
                end
            end
        end

        -- Bonus for moving closer to fountain
        local dFntNow = U.Dist2D(bLoc, fountain)
        local dFntPt  = U.Dist2D(pt, fountain)
        score = score + (dFntNow - dFntPt) * 0.35

        -- Bonus for moving toward friendly towers
        for i = 1, #aTowers do
            local at = aTowers[i]
            if at and at:IsAlive() then
                local dNow = U.Dist2D(bLoc, at:GetLocation())
                local dPt  = U.Dist2D(pt, at:GetLocation())
                if dPt < dNow then
                    score = score + (dNow - dPt) * 0.45
                end
            end
        end

        -- Bonus for moving toward healthy allies (team peel/save!)
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and a ~= bot and U.IsRealHero(a) and U.GetHealthPct(a) > 0.50 then
                local dNow = U.Dist2D(bLoc, a:GetLocation())
                local dPt  = U.Dist2D(pt, a:GetLocation())
                if dPt < dNow then
                    score = score + (dNow - dPt) * 0.40
                end
            end
        end

        if score > bestScore then
            bestScore = score
            bestLoc = pt
            bestReason = reason
        end
    end

    -- Candidate 1: Fountain vector
    evalCandidate(U.PointTowards(bLoc, fountain, 700), 60, "fountain_vector")

    -- Candidate 2: Away from enemy centroid vector
    local awayX = bLoc.x - cx
    local awayY = bLoc.y - cy
    local awayLen = math.sqrt(awayX * awayX + awayY * awayY)
    if awayLen > 1 then
        local awayPt = Vector(bLoc.x + (awayX / awayLen) * 700, bLoc.y + (awayY / awayLen) * 700, bLoc.z)
        evalCandidate(awayPt, 75, "away_from_enemies")
    end

    -- Candidate 3: Nearest healthy ally (run TO peel/counter-initiation!)
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and a ~= bot and U.IsRealHero(a) and U.GetHealthPct(a) > 0.55 then
            local aLoc = a:GetLocation()
            local pt = U.PointTowards(bLoc, aLoc, math.min(700, U.Dist2D(bLoc, aLoc)))
            evalCandidate(pt, 120, "retreat_to_ally")
        end
    end

    -- Candidate 4: Nearest alive friendly tower
    for i = 1, #aTowers do
        local at = aTowers[i]
        if at and at:IsAlive() then
            local tLoc = at:GetLocation()
            local pt = U.PointTowards(bLoc, tLoc, math.min(700, U.Dist2D(bLoc, tLoc)))
            evalCandidate(pt, 110, "retreat_to_tower")
        end
    end

    -- Candidate 5: Radial flank / fog-juke angles (8 directions)
    for k = 0, 7 do
        local ang = k * (math.pi / 4)
        local pt = Vector(bLoc.x + math.cos(ang) * 650, bLoc.y + math.sin(ang) * 650, bLoc.z)
        evalCandidate(pt, 10, "angle_evade")
    end

    -- Candidate 6: Tree-line fog juke (step behind nearby trees away from enemies)
    if bot.GetNearbyTrees and GetTreeLocation then
        local trees = bot:GetNearbyTrees(750) or {}
        local limit = math.min(#trees, 6)
        for i = 1, limit do
            local tLoc = GetTreeLocation(trees[i])
            if tLoc then
                -- Step slightly past tree away from enemy centroid to break vision
                local dx = tLoc.x - cx
                local dy = tLoc.y - cy
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 1 then
                    local jukePt = Vector(tLoc.x + (dx / len) * 140, tLoc.y + (dy / len) * 140, bLoc.z)
                    evalCandidate(jukePt, 85, "tree_fog_juke")
                end
            end
        end
    end

    return { loc = bestLoc, reason = bestReason }
end

--------------------------------------------------------------------------------
-- 2. Clutch Defensive Item & Survival Usage (Combat-Math + Enemy-Intel Driven)
-- Returns: used (bool), actionName (string|nil)
--------------------------------------------------------------------------------
function SV.TryClutchSave(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if U.IsHardDisabled(bot) or bot:IsInvulnerable() then return false, nil end
    if bot:IsChanneling() then return false, nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local hasProj = U.GetIncomingProjectileDanger(bot)

    if #enemies == 0 and not hasProj then
        return false, nil
    end

    local urgency = CM.EvaluateAllySaveUrgency(bot, enemies, 2.0)
    local threat  = EI.GetThreatAt(team, bLoc, 1050)
    local isRetreating = (bot.GetActiveMode and bot:GetActiveMode() == BOT_MODE_RETREAT) or false

    -- 1. Instant lethal HP burst heals (zero castpoint, usable even while retreating/fighting)
    if urgency.urgentSave or (hpPct < 0.32 and (#enemies >= 1 or hasProj)) then
        local cheese = U.FindActiveItem(bot, "item_cheese")
        if cheese and hpPct < 0.38 then
            bot:Action_UseAbility(cheese)
            return true, "clutch_cheese"
        end

        local wand = U.FindActiveItem(bot, "item_magic_wand") or U.FindActiveItem(bot, "item_magic_stick")
        if wand then
            local charges = (wand.GetCurrentCharges and wand:GetCurrentCharges()) or 0
            if charges >= 3 then
                bot:Action_UseAbility(wand)
                return true, "clutch_wand"
            end
        end

        local faerie = U.FindActiveItem(bot, "item_faerie_fire")
        if faerie and (hpPct < 0.28 or urgency.urgentSave) then
            bot:Action_UseAbility(faerie)
            return true, "clutch_faerie_fire"
        end
    end

    -- 2. Satanic turn-around lifesteal when low HP and an enemy is in attack range
    if hpPct < 0.45 and (#enemies >= 1) and not bot:IsDisarmed() then
        local satanic = U.FindActiveItem(bot, "item_satanic")
        if satanic then
            local atkRange = (bot.GetAttackRange and bot:GetAttackRange()) or 150
            for i = 1, #enemies do
                if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= atkRange + 180 then
                    bot:Action_UseAbility(satanic)
                    return true, "clutch_satanic"
                end
            end
        end
    end

    -- 3. Reactive BKB vs ready enemy disables / incoming projectile / lethal burst
    if not bot:IsMagicImmune() then
        local bkb = U.FindActiveItem(bot, "item_black_king_bar")
        if bkb then
            local disableDanger = (threat.readyDisables >= 1)
                and (urgency.needsSave or isRetreating or threat.enemyCount >= 2 or hasProj)
            local lethalDanger = urgency.urgentSave and (#enemies >= 1)
            if disableDanger or lethalDanger then
                bot:Action_UseAbility(bkb)
                return true, "clutch_bkb"
            end
        end
    end

    -- 4. Self-Dispel (Manta / Lotus Orb / Guardian Greaves) vs silence/root/debuffs or dodge
    local needsDispel = U.HasDispellableDebuff(bot) or bot:IsSilenced() or bot:IsRooted()
    if needsDispel or (hasProj and hpPct < 0.45) then
        local manta = U.FindActiveItem(bot, "item_manta")
        if manta then
            bot:Action_UseAbility(manta)
            return true, "clutch_manta_dispel"
        end
        local greaves = U.FindActiveItem(bot, "item_guardian_greaves")
        if greaves then
            bot:Action_UseAbility(greaves)
            return true, "clutch_greaves_dispel"
        end
        local lotus = U.FindActiveItem(bot, "item_lotus_orb")
        if lotus and needsDispel then
            bot:Action_UseAbilityOnEntity(lotus, bot)
            return true, "clutch_lotus_dispel"
        end
    end

    -- 5. Defensive Self-Saves: Glimmer, Ghost Scepter, Eul's / Wind Waker, Mek / Crimson / Pipe
    if urgency.needsSave or (isRetreating and hpPct < 0.45) then
        local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
        if glimmer and not bot:IsInvisible() then
            bot:Action_UseAbilityOnEntity(glimmer, bot)
            return true, "clutch_glimmer_self"
        end

        local ghost = U.FindActiveItem(bot, "item_ghost")
        if ghost and isMostlyPhysicalThreat(enemies) and not bot:IsMagicImmune() then
            bot:Action_UseAbility(ghost)
            return true, "clutch_ghost_scepter"
        end

        if urgency.urgentSave or (hasProj and hpPct < 0.30) then
            local euls = U.FindActiveItem(bot, "item_wind_waker") or U.FindActiveItem(bot, "item_cyclone")
            if euls then
                bot:Action_UseAbilityOnEntity(euls, bot)
                return true, "clutch_euls_self"
            end
        end

        local mek = U.FindActiveItem(bot, "item_mekansm") or U.FindActiveItem(bot, "item_guardian_greaves")
        if mek and hpPct < 0.55 then
            bot:Action_UseAbility(mek)
            return true, "clutch_mek"
        end
    end

    -- 6. Escape Mobility (Blink / Force Staff) when retreating or urgently dying
    if (urgency.urgentSave or (isRetreating and hpPct < 0.58)) and #enemies >= 1 then
        local retreat = SV.ComputeSmartRetreatLocation(bot)
        local blink = findAnyReadyItem(bot, BLINK_ITEMS)
        if blink then
            local blinkLoc = U.PointTowards(bLoc, retreat.loc, 1100)
            bot:Action_UseAbilityOnLocation(blink, blinkLoc)
            return true, "clutch_blink_escape"
        end

        local force = U.FindActiveItem(bot, "item_force_staff") or U.FindActiveItem(bot, "item_hurricane_pike")
        if force then
            -- Only Force Staff self if not facing directly into the nearest enemy
            local nearestE = enemies[1]
            local facingEnemy = nearestE and bot.IsFacingLocation and bot:IsFacingLocation(nearestE:GetLocation(), 60)
            if not facingEnemy then
                bot:Action_UseAbilityOnEntity(force, bot)
                return true, "clutch_force_escape"
            end
        end
    end

    -- 7. Clutch BKB-TP or Cooldown-Aware Safe TP Out!
    --    If enemy has NO ready interrupt (either we're magic immune with 0 BKB-piercing disables,
    --    OR enemy_intel confirms all nearby disables are on CD!), TP straight home!
    if isRetreating and hpPct < 0.45 and #enemies >= 1 then
        local tp = U.GetTPScroll(bot)
        if tp then
            local safeBkbTP = bot:IsMagicImmune() and (threat.readyBkbPiercing == 0)
            local safeCdTP  = (threat.readyDisables == 0) and (not urgency.urgentSave)
            if safeBkbTP or safeCdTP then
                local fountain = U.GetTeamFountain(team)
                bot:Action_UseAbilityOnLocation(tp, fountain)
                return true, safeBkbTP and "clutch_bkb_tp_out" or "clutch_cd_aware_tp_out"
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Full Retreat Execution (for mode_retreat_generic.lua Think)
--------------------------------------------------------------------------------
function SV.ExecuteRetreat(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false end
    if bot:IsChanneling() then return true end

    local saved = SV.TryClutchSave(bot)
    if saved then return true end

    local plan = SV.ComputeSmartRetreatLocation(bot)
    if plan and plan.loc then
        bot:Action_MoveToLocation(plan.loc)
        return true
    end
    return false
end

return SV
