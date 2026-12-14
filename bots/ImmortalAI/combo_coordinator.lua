--------------------------------------------------------------------------------
-- ImmortalAI: Real-Time Team Combo, Chain-Stun & Wake-Up Layering Coordinator
-- Coordinates all 5 allied bots on a shared per-team tactical ledger:
--   1. Zero-Overlap Chain-Stunning (tracks both active modifiers AND in-flight
--      ally stun/hex projectiles so teammates chain disables frame-tight!)
--   2. Banish / Cyclone Wake-Up Timing (Eul's, Astral, Disruption, Song,
--      Bex Engorge -> frame-1 Lina LSA, SF Requiem, Leshrac Split Earth,
--      Jakiro Ice Path, Invoker Sun Strike/Meteor, Bex Cosmic Horrors)
--   3. Wombo-Combo Initiation Broadcast (RP, Black Hole, Ravage, Chrono,
--      Arena, Call, Echo Slam, Dream Coil, Howling Mass -> instant team follow-up)
--   4. Anti-Grief Protection (never Eul's/Astral/Disrupt an enemy inside
--      friendly Black Hole, Chrono, RP, Duel, or Fiend's Grip!)
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

local CC = {}

local teamLedgers = {}

local BANISH_MODIFIERS = {
    "modifier_eul_cyclone",
    "modifier_wind_waker",
    "modifier_obsidian_destroyer_astral_imprisonment_prison",
    "modifier_shadow_demon_disruption",
    "modifier_naga_siren_song_of_the_siren",
    "modifier_invoker_tornado",
    "modifier_bex_engorge",
    "modifier_bex_engorged",
}

local ALLY_LOCKDOWN_MODIFIERS = {
    "modifier_enigma_black_hole_pull",
    "modifier_faceless_void_chronosphere_freeze",
    "modifier_magnataur_reverse_polarity",
    "modifier_legion_commander_duel",
    "modifier_bane_fiends_grip",
    "modifier_axe_berserkers_call",
    "modifier_mars_arena_of_blood_leash",
    "modifier_puck_coiled",
    "modifier_shadow_shaman_shackles",
}

local function getLedger(team)
    if not teamLedgers[team] then
        teamLedgers[team] = {
            targets = {},     -- [targetKey] = { hardUntil, rootUntil, silenceUntil, banishUntil, banishLoc, setupLockUntil, lastCasterPid, lastImpactAt }
            initiations = {}, -- list of { tag, loc, radius, startedAt, expiresAt, initiatorPid }
        }
    end
    return teamLedgers[team]
end

local function targetKey(target)
    if not target then return nil end
    if target.GetPlayerID and target:IsHero() then
        return "hero_" .. tostring(target:GetPlayerID())
    end
    return tostring(target)
end

local function getEntry(team, target)
    local key = targetKey(target)
    if not key then return nil end
    local ledger = getLedger(team)
    if not ledger.targets[key] then
        ledger.targets[key] = {
            hardUntil = 0,
            rootUntil = 0,
            silenceUntil = 0,
            banishUntil = 0,
            banishLoc = nil,
            setupLockUntil = 0,
            lastCasterPid = -1,
            lastImpactAt = 0,
        }
    end
    return ledger.targets[key]
end

function CC.ResetForTest()
    teamLedgers = {}
end

--------------------------------------------------------------------------------
-- 1. Registering Disables, Banishes & Anti-Grief Setups
--------------------------------------------------------------------------------
function CC.RegisterDisable(bot, target, kind, duration, impactDelay)
    if not U.IsValidUnit(bot) or not target then return end
    local now = GameTime()
    local delay = impactDelay or 0.15
    local dur = duration or 1.5
    local endTime = now + delay + dur
    local entry = getEntry(bot:GetTeam(), target)
    if not entry then return end

    if kind == "stun" or kind == "hex" or kind == "taunt" then
        if endTime > entry.hardUntil then
            entry.hardUntil = endTime
            entry.lastCasterPid = bot:GetPlayerID()
            entry.lastImpactAt = now + delay
        end
    elseif kind == "root" then
        if endTime > entry.rootUntil then
            entry.rootUntil = endTime
        end
    elseif kind == "silence" then
        if endTime > entry.silenceUntil then
            entry.silenceUntil = endTime
        end
    elseif kind == "banish" then
        entry.banishUntil = math.max(entry.banishUntil, endTime)
        if target.GetLocation then
            entry.banishLoc = target:GetLocation()
        end
    end
end

function CC.MarkAllyLockdown(bot, target, duration)
    if not U.IsValidUnit(bot) or not target then return end
    local entry = getEntry(bot:GetTeam(), target)
    if entry then
        entry.setupLockUntil = math.max(entry.setupLockUntil, GameTime() + (duration or 2.5))
    end
end

--------------------------------------------------------------------------------
-- 2. Effective CC Remaining & Zero-Overlap Chain-Stun Arbitration
--------------------------------------------------------------------------------
function CC.GetEffectiveHardDisableRemaining(team, target)
    if not U.IsValidUnit(target) then return 0 end
    local now = GameTime()
    local modRem = U.GetRemainingHardDisable(target)
    local entry = getEntry(team, target)
    local ledgerRem = 0
    if entry and entry.hardUntil > now then
        ledgerRem = entry.hardUntil - now
    end
    return math.max(modRem, ledgerRem)
end

-- Returns true if `bot` should cast a hard disable (stun/hex) with `castPoint + travelTime`
-- right now to chain cleanly without overlapping an active or in-flight ally stun!
function CC.ShouldLayerHardDisable(bot, target, castPoint, travelTime)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) then return false end

    -- Always interrupt dangerous enemy channels immediately!
    if U.IsChannelingPrioritySpell(target) then
        return true
    end

    -- Never waste a single-target stun on an invulnerable/cycloned target
    local isBanished, banishRem = CC.GetBanishWakeUpTiming(bot:GetTeam(), target)
    if isBanished and banishRem > ((castPoint or 0.25) + (travelTime or 0) + 0.10) then
        return false
    end

    local totalLead = (castPoint or 0.25) + (travelTime or 0.0)
    local rem = CC.GetEffectiveHardDisableRemaining(bot:GetTeam(), target)

    if rem <= 0 then
        return true
    end

    -- Tight Immortal chain-stun window: fire so impact lands 0.05-0.18s before current stun expires!
    return rem <= (totalLead + 0.18)
end

function CC.ShouldLayerSoftDisable(bot, target, kind, castPoint)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) then return false end
    local now = GameTime()
    local entry = getEntry(bot:GetTeam(), target)
    local lead = (castPoint or 0.25) + 0.15

    if kind == "root" then
        if target:IsRooted() then return false end
        if entry and (entry.rootUntil - now) > lead then return false end
        -- Also don't waste a root while hard-stunned for >1.0s
        if CC.GetEffectiveHardDisableRemaining(bot:GetTeam(), target) > (lead + 0.85) then
            return false
        end
        return true
    elseif kind == "silence" then
        if target:IsSilenced() then return false end
        if entry and (entry.silenceUntil - now) > lead then return false end
        -- Don't silence a target already hexed/stunned for >1.2s (wait to chain after stun!)
        if CC.GetEffectiveHardDisableRemaining(bot:GetTeam(), target) > (lead + 1.0) then
            return false
        end
        return true
    end
    return true
end

--------------------------------------------------------------------------------
-- 3. Banish / Cyclone Wake-Up Timing (Eul's, Astral, Disruption, Tornado, Engorge)
--------------------------------------------------------------------------------
function CC.GetBanishWakeUpTiming(team, target)
    if not U.IsValidUnit(target) then return false, 0, nil end
    local now = GameTime()
    local rem = 0
    local found = false

    -- Inspect live modifiers on the unit first
    local numMods = target:NumModifiers() or 0
    for i = 0, numMods - 1 do
        local mName = target:GetModifierName(i)
        if mName then
            for j = 1, #BANISH_MODIFIERS do
                if mName == BANISH_MODIFIERS[j] then
                    found = true
                    local r = target:GetModifierRemainingDuration(i) or 0
                    if r > rem then rem = r end
                end
            end
        end
    end

    -- Also consult team ledger in case banish was just cast by an ally
    local entry = getEntry(team, target)
    if entry and entry.banishUntil > now then
        found = true
        local lr = entry.banishUntil - now
        if lr > rem then rem = lr end
    end

    if found then
        local loc = (entry and entry.banishLoc) or target:GetLocation()
        return true, rem, loc
    end
    return false, 0, nil
end

-- Returns (shouldCast, targetLoc) when a delayed spell (castPoint + effectDelay)
-- should be pre-cast so it hits on the EXACT frame a banished/cycloned enemy lands!
function CC.ShouldCastOnWakeUp(bot, target, totalDelay)
    if not U.IsValidUnit(bot) or not target or not target:IsAlive() then
        return false, nil
    end
    local isBanished, rem, loc = CC.GetBanishWakeUpTiming(bot:GetTeam(), target)
    if not isBanished then return false, nil end
    if rem <= (totalDelay + 0.12) and rem >= math.max(0.0, totalDelay - 0.35) then
        return true, loc or target:GetLocation()
    end
    return false, nil
end

--------------------------------------------------------------------------------
-- 4. Anti-Grief Protection (Never Disrupt Ally Black Hole / Chrono / RP / Duel!)
--------------------------------------------------------------------------------
function CC.IsProtectedAllyComboTarget(team, target)
    if not U.IsValidUnit(target) then return false end
    local now = GameTime()
    local entry = getEntry(team, target)
    if entry and entry.setupLockUntil > now then
        return true
    end
    return U.HasAnyModifier(target, ALLY_LOCKDOWN_MODIFIERS)
end

--------------------------------------------------------------------------------
-- 5. Teamfight Wombo-Combo Initiation Broadcast & Follow-Up Sync
--------------------------------------------------------------------------------
function CC.RegisterTeamInitiation(bot, tag, loc, radius, duration, caughtEnemies)
    if not U.IsValidUnit(bot) or not loc then return end
    local now = GameTime()
    local dur = duration or 3.5
    local team = bot:GetTeam()
    local ledger = getLedger(team)

    -- Prune expired initiations
    local active = {}
    for i = 1, #ledger.initiations do
        if ledger.initiations[i].expiresAt > now then
            table.insert(active, ledger.initiations[i])
        end
    end

    table.insert(active, {
        tag = tag or "init",
        loc = loc,
        radius = radius or 450,
        startedAt = now,
        expiresAt = now + dur,
        initiatorPid = bot:GetPlayerID(),
    })
    ledger.initiations = active

    -- Protect all enemies caught inside this team combo from accidental ally Eul's/Astral!
    if caughtEnemies then
        for i = 1, #caughtEnemies do
            if U.IsValidEnemy(caughtEnemies[i]) then
                CC.MarkAllyLockdown(bot, caughtEnemies[i], dur)
                CC.RegisterDisable(bot, caughtEnemies[i], "stun", math.min(dur, 2.5), 0.1)
            end
        end
    end
end

function CC.GetActiveTeamInitiation(team, myLoc, maxDist)
    local now = GameTime()
    local ledger = getLedger(team)
    maxDist = maxDist or 1600
    local best = nil
    for i = 1, #ledger.initiations do
        local init = ledger.initiations[i]
        if init.expiresAt > now and U.Dist2D(myLoc, init.loc) <= maxDist then
            if not best or init.startedAt > best.startedAt then
                best = init
            end
        end
    end
    return best
end

--------------------------------------------------------------------------------
-- 6. Cross-Hero Soulbind & Duel Signal Broadcasts
--------------------------------------------------------------------------------
function CC.RegisterSoulbind(bot, target, duration)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) then return end
    local ledger = getLedger(bot:GetTeam())
    ledger.soulbind = {
        target    = target,
        expiresAt = GameTime() + (duration or 6.0),
        casterPid = bot:GetPlayerID(),
    }
end

function CC.GetActiveSoulbind(team, bot, maxRange)
    local now = GameTime()
    local ledger = getLedger(team)
    local sb = ledger.soulbind
    if sb and sb.expiresAt > now and U.IsValidEnemy(sb.target) then
        if not bot or U.Dist2D(bot:GetLocation(), sb.target:GetLocation()) <= (maxRange or 1200) then
            return sb.target
        end
    end
    -- Also detect live modifier_grimstroke_soul_chain on any visible nearby enemy!
    if bot then
        local enemies = bot:GetNearbyHeroes(math.min(maxRange or 1200, 1600), true, BOT_MODE_NONE) or {}
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and e:HasModifier("modifier_grimstroke_soul_chain") then
                return e
            end
        end
    end
    return nil
end

function CC.RegisterDuel(bot, target, duration)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) then return end
    local ledger = getLedger(bot:GetTeam())
    ledger.duel = {
        caster    = bot,
        target    = target,
        expiresAt = GameTime() + (duration or 5.0),
    }
    CC.MarkAllyLockdown(bot, target, duration or 5.0)
end

function CC.GetActiveDuel(team, bot, maxRange)
    local now = GameTime()
    local ledger = getLedger(team)
    local d = ledger.duel
    if d and d.expiresAt > now and U.IsValidEnemy(d.target) then
        if not bot or U.Dist2D(bot:GetLocation(), d.target:GetLocation()) <= (maxRange or 1600) then
            return d.target, d.caster
        end
    end
    -- Also detect live modifier_legion_commander_duel on visible nearby enemies
    if bot then
        local enemies = bot:GetNearbyHeroes(math.min(maxRange or 1500, 1600), true, BOT_MODE_NONE) or {}
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and e:HasModifier("modifier_legion_commander_duel") then
                return e, nil
            end
        end
    end
    return nil, nil
end

return CC
