--------------------------------------------------------------------------------
-- ImmortalAI: Self-Contained Sandbox-Safe Helpers (OpenHyperAI Add-on)
-- Zero external dependencies; safe for all Dota 2 Lua Bot API scopes.
--------------------------------------------------------------------------------

local H = {}

local INVULNERABLE_MODIFIERS = {
    "modifier_dazzle_shallow_grave",
    "modifier_oracle_false_promise_timer",
    "modifier_abaddon_borrowed_time",
    "modifier_skeleton_king_reincarnation_scepter_active",
    "modifier_troll_warlord_battle_trance",
    "modifier_ursa_enrage",
    "modifier_winter_wyvern_cold_embrace",
    "modifier_eul_cyclone",
    "modifier_wind_waker",
    "modifier_obsidian_destroyer_astral_imprisonment_prison",
    "modifier_shadow_demon_disruption",
    "modifier_puck_phase_shift",
    "modifier_juggernaut_omnislash",
    "modifier_dark_willow_shadow_realm_buff",
    "modifier_item_aeon_disk_buff",
    "modifier_nyx_assassin_spiked_carapace",
    "modifier_item_blade_mail_reflect",
    "modifier_bex_engorge",
    "modifier_bex_engorged",
}

local DISPELLABLE_DEBUFFS = {
    "modifier_orchid_malevolence_debuff",
    "modifier_bloodthorn_debuff",
    "modifier_rod_of_atos_debuff",
    "modifier_gungnir_debuff",
    "modifier_item_diffusal_blade_slow",
    "modifier_bounty_hunter_track",
    "modifier_slardar_amplify_damage",
    "modifier_silencer_global_silence",
    "modifier_silencer_last_word",
    "modifier_drow_ranger_wave_of_silence",
    "modifier_skywrath_mage_ancient_seal",
    "modifier_treant_overgrowth",
    "modifier_crystal_maiden_frostbite",
    "modifier_ember_spirit_searing_chains",
    "modifier_venomancer_venomous_gale",
    "modifier_item_spirit_vessel_damage",
    "modifier_bex_cosmic_horrors_root",
    "modifier_bex_madness",
    "modifier_bex_mouth_of_madness",
}

local PRIORITY_CHANNELS = {
    "enigma_black_hole",
    "bane_fiends_grip",
    "crystal_maiden_freezing_field",
    "witch_doctor_death_ward",
    "shadow_shaman_shackles",
    "pudge_dismember",
    "sandking_epicenter",
    "pugna_life_drain",
    "warlock_upheaval",
    "tinker_rearm",
    "bex_shriek",
    "item_tpscroll",
    "item_travel_boots",
    "item_travel_boots_2",
    "item_meteor_hammer",
}

local HARD_DISABLE_MODIFIERS = {
    "modifier_stunned",
    "modifier_sheepstick_debuff",
    "modifier_lion_voodoo",
    "modifier_shadow_shaman_voodoo",
    "modifier_bane_nightmare",
    "modifier_bane_fiends_grip",
    "modifier_enigma_black_hole_pull",
    "modifier_faceless_void_chronosphere_freeze",
    "modifier_magnataur_reverse_polarity",
    "modifier_axe_berserkers_call",
    "modifier_legion_commander_duel",
    "modifier_pudge_dismember",
    "modifier_winter_wyvern_winters_curse",
    "modifier_naga_siren_song_of_the_siren",
    "modifier_elder_titan_echo_stomp",
    "modifier_bashed",
}

local RADIANT_FOUNTAIN = Vector(-7160, -6680, 384)
local DIRE_FOUNTAIN    = Vector( 7030,  6450, 384)

function H.GetTeamFountain(team)
    if team == TEAM_RADIANT then return RADIANT_FOUNTAIN end
    return DIRE_FOUNTAIN
end

function H.Dist2D(a, b)
    if not a or not b then return 99999 end
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function H.PointTowards(from, to, dist)
    if not from or not to then return from end
    local dx = to.x - from.x
    local dy = to.y - from.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1e-4 then return Vector(from.x, from.y, from.z or 128) end
    return Vector(from.x + (dx / len) * dist, from.y + (dy / len) * dist, from.z or 128)
end

function H.IsValidUnit(u)
    return u ~= nil and not u:IsNull() and u:IsAlive()
end

function H.IsValidEnemy(u)
    return H.IsValidUnit(u) and u:CanBeSeen()
end

function H.IsRealHero(u)
    if not H.IsValidUnit(u) or not u:IsHero() then return false end
    -- Valve C++ API only permits IsIllusion() on teammates; on enemies check modifier_illusion!
    local myTeam = GetTeam and GetTeam() or nil
    if myTeam and u.GetTeam and u:GetTeam() ~= myTeam then
        if u.HasModifier and u:HasModifier("modifier_illusion") then
            return false
        end
        return true
    end
    return not (u.IsIllusion and u:IsIllusion())
end

function H.GetHealthPct(u)
    if not H.IsValidUnit(u) then return 0 end
    local myTeam = GetTeam and GetTeam() or nil
    if myTeam and u.GetTeam and u:GetTeam() ~= myTeam and u.CanBeSeen and not u:CanBeSeen() then
        return 1.0
    end
    local maxHp = u:GetMaxHealth() or 1
    if maxHp <= 0 then return 0 end
    return (u:GetHealth() or 0) / maxHp
end

function H.GetManaPct(u)
    if not H.IsValidUnit(u) then return 0 end
    local maxMp = u:GetMaxMana() or 0
    if maxMp <= 0 then return 1.0 end
    return (u:GetMana() or 0) / maxMp
end

function H.HasAnyModifier(u, list)
    if not H.IsValidUnit(u) or not list then return false end
    for i = 1, #list do
        if u:HasModifier(list[i]) then
            return true, list[i]
        end
    end
    return false, nil
end

function H.IsInvulnerableOrProtected(u)
    if not H.IsValidUnit(u) then return true end
    if u:IsInvulnerable() then return true end
    return H.HasAnyModifier(u, INVULNERABLE_MODIFIERS)
end

function H.HasDispellableDebuff(u)
    return H.HasAnyModifier(u, DISPELLABLE_DEBUFFS)
end

function H.IsHardDisabled(u)
    if not H.IsValidUnit(u) then return false end
    return u:IsStunned() or u:IsHexed() or u:IsNightmared()
end

function H.IsDisabled(u)
    if not H.IsValidUnit(u) then return false end
    return H.IsHardDisabled(u) or u:IsRooted() or u:IsSilenced() or u:IsDisarmed()
end

function H.GetRemainingHardDisable(u)
    if not H.IsValidUnit(u) then return 0 end
    local maxRem = 0
    if u.GetModifierByName and u.GetModifierRemainingDuration then
        for i = 1, #HARD_DISABLE_MODIFIERS do
            local idx = u:GetModifierByName(HARD_DISABLE_MODIFIERS[i])
            if idx and idx >= 0 then
                local rem = u:GetModifierRemainingDuration(idx) or 0
                if rem > maxRem then maxRem = rem end
            end
        end
    end
    if maxRem == 0 and H.IsHardDisabled(u) then
        return 0.6
    end
    return maxRem
end

function H.IsChannelingPrioritySpell(u)
    if not H.IsValidUnit(u) or not u:IsChanneling() then return false end
    local ab = u:GetCurrentActiveAbility()
    if not ab then return true end
    local name = ab:GetName() or ""
    for i = 1, #PRIORITY_CHANNELS do
        if name == PRIORITY_CHANNELS[i] then
            return true
        end
    end
    return true
end

function H.FindActiveItem(bot, itemName)
    if not H.IsValidUnit(bot) then return nil end
    local slot = bot:FindItemSlot(itemName)
    if slot ~= nil and slot >= 0 and slot <= 5 then
        local it = bot:GetItemInSlot(slot)
        if it and it:IsFullyCastable() then
            return it
        end
    end
    return nil
end

function H.GetTPScroll(bot)
    if not H.IsValidUnit(bot) then return nil end
    local tp = bot:GetItemInSlot(15)
    if tp and tp:IsFullyCastable() then return tp end
    return H.FindActiveItem(bot, "item_travel_boots_2")
        or H.FindActiveItem(bot, "item_travel_boots")
        or H.FindActiveItem(bot, "item_tpscroll")
end

function H.GetIncomingProjectileDanger(bot)
    if not H.IsValidUnit(bot) or not bot.GetIncomingTrackingProjectiles then
        return false, nil
    end
    local projs = bot:GetIncomingTrackingProjectiles() or {}
    local bLoc = bot:GetLocation()
    for i = 1, #projs do
        local p = projs[i]
        if p and not p.is_attack and p.location and H.Dist2D(bLoc, p.location) < 550 then
            return true, p
        end
    end
    return false, nil
end

function H.SelectBestTarget(bot, radius)
    radius = math.min(radius or 1400, 1600)
    local enemies = bot:GetNearbyHeroes(radius, true, BOT_MODE_NONE) or {}
    if #enemies == 0 then return nil, 0 end

    local bestTarget, bestScore = nil, -9999
    local bLoc = bot:GetLocation()
    local allies = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}

    for i = 1, #enemies do
        local e = enemies[i]
        if H.IsValidEnemy(e) and H.IsRealHero(e) and not H.IsInvulnerableOrProtected(e) then
            local score = 100
            local hp = e:GetHealth() or 1000
            local hpPct = H.GetHealthPct(e)
            local dist = H.Dist2D(bLoc, e:GetLocation())

            score = score + (1.0 - hpPct) * 85
            if hp < 350 then score = score + 55 end
            if H.IsChannelingPrioritySpell(e) then score = score + 95 end
            if H.IsDisabled(e) then score = score + 40 end

            for a = 1, #allies do
                local ally = allies[a]
                if ally ~= bot and H.IsValidUnit(ally) then
                    local allyTarget = (ally.IsBot and ally:IsBot()) and ally:GetTarget() or nil
                    if allyTarget == e or ally:GetAttackTarget() == e then
                        score = score + 38
                    end
                end
            end

            local maxHp = e:GetMaxHealth() or 1000
            if maxHp < 1800 then score = score + 22 end
            score = score - (dist * 0.025)

            if score > bestScore then
                bestScore = score
                bestTarget = e
            end
        end
    end
    return bestTarget, bestScore
end

function H.EvaluateLocalFight(bot, radius)
    radius = math.min(radius or 1400, 1600)
    local allies = bot:GetNearbyHeroes(radius, false, BOT_MODE_NONE) or {}
    local enemies = bot:GetNearbyHeroes(radius, true, BOT_MODE_NONE) or {}
    local allyPow, enemyPow = 0, 0
    for i = 1, #allies do
        if H.IsRealHero(allies[i]) then
            allyPow = allyPow + (allies[i]:GetLevel() or 1) * (0.4 + 0.6 * H.GetHealthPct(allies[i]))
        end
    end
    for i = 1, #enemies do
        if H.IsValidEnemy(enemies[i]) and H.IsRealHero(enemies[i]) then
            enemyPow = enemyPow + (enemies[i]:GetLevel() or 1) * (0.4 + 0.6 * H.GetHealthPct(enemies[i]))
        end
    end
    local ratio = (enemyPow > 0) and (allyPow / enemyPow) or 2.5
    return {
        allyCount = #allies,
        enemyCount = #enemies,
        ratio = ratio,
    }
end

--------------------------------------------------------------------------------
-- Mode-Switch Hysteresis (prevents farm / push / roam / team_roam stuttering)
--------------------------------------------------------------------------------
local stickyState = {} -- [botKey] = { modeKey = str, since = t, lastSeen = t }

function H.ResetStickyForTest()
    stickyState = {}
end

function H.StickyDesire(bot, modeKey, desire, minCommitSec)
    if not H.IsValidUnit(bot) or type(desire) ~= "number" then return desire end
    if desire <= 0.05 then return desire end

    local now = (DotaTime and DotaTime()) or (GameTime and GameTime()) or 0
    minCommitSec = minCommitSec or 2.5
    local bKey = (bot.GetPlayerID and bot:GetPlayerID()) or bot:GetUnitName()
    local st = stickyState[bKey]

    -- Detect current active mode matches this modeKey OR previous winning commitment
    local activeMode = bot.GetActiveMode and bot:GetActiveMode() or nil
    local matchesActive = false
    if activeMode ~= nil then
        if modeKey == "farm" and activeMode == BOT_MODE_FARM then matchesActive = true
        elseif modeKey == "roam" and activeMode == BOT_MODE_ROAM then matchesActive = true
        elseif modeKey == "team_roam" and activeMode == BOT_MODE_TEAM_ROAM then matchesActive = true
        elseif modeKey == "rune" and activeMode == BOT_MODE_RUNE then matchesActive = true
        elseif modeKey == "push" and (activeMode == BOT_MODE_PUSH_TOWER_TOP
            or activeMode == BOT_MODE_PUSH_TOWER_MID
            or activeMode == BOT_MODE_PUSH_TOWER_BOT) then
            matchesActive = true
        end
    end

    if matchesActive then
        if not st or st.modeKey ~= modeKey then
            stickyState[bKey] = { modeKey = modeKey, since = now, lastSeen = now }
            st = stickyState[bKey]
        else
            st.lastSeen = now
        end
    end

    -- Apply small stickiness bonus while committed (capped at 0.90 so emergencies always override)
    if st and st.modeKey == modeKey
        and (now - st.lastSeen) <= 1.2
        and (now - st.since) <= minCommitSec
        and desire >= 0.35
    then
        return math.min(0.90, desire + 0.06)
    end

    return desire
end

--------------------------------------------------------------------------------
-- Per-Frame Shared Unit List Cache (eliminates redundant GetUnitList calls!)
--------------------------------------------------------------------------------
local unitListCache = {} -- [cacheKey] = { bucket = int, list = table }

function H.ResetCacheForTest()
    unitListCache = {}
end

function H.GetCachedUnitList(listType)
    if not GetUnitList or not listType then return {} end
    local now = (DotaTime and DotaTime()) or (GameTime and GameTime()) or 0
    local bucket = math.floor(now * 10) -- 0.10s quantization
    local team = (GetTeam and GetTeam()) or 2
    local key = tostring(team) .. ":" .. tostring(listType)
    local entry = unitListCache[key]
    if entry and entry.bucket == bucket then
        return entry.list
    end
    local list = GetUnitList(listType) or {}
    unitListCache[key] = { bucket = bucket, list = list }
    return list
end

return H
