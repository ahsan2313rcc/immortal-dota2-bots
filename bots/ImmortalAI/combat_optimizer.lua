--------------------------------------------------------------------------------
-- ImmortalAI: Farming, Teamfight & Ability/Item Execution Optimizer
--
-- Zero movement hijacks! Runs cleanly inside ItemUsageThink and AbilityUsageThink:
--   1. OptimizeCombatItems(bot):
--      - Zero-overlap instant Hex / Abyssal on channelers & BKB/escape-ready cores
--      - Orchid / Bloodthorn on elusive spirits, casters & save supports
--      - Nullifier on active Ghost / Aeon / Glimmer / Windrun / Necro / Pugna / GA
--      - Spirit Vessel on high-regen/healing heroes (Huskar, Alch, Morph, Necro, Bex)
--      - Teamfight auras: Pipe, Crimson Guard, Shiva's Guard, Solar Crest
--      - Heaven's Halberd disarm on enemy right-click carries
--      - Refresher Orb right after major teamfight ults are cast!
--      - Hand of Midas on highest-XP neutral/siege creep while farming
--   2. OptimizeCombatAndFarmSpells(bot):
--      - Universal low-HP kill-secure nuke across all 128 heroes (skips Grave/Aeon)
--      - Fast AoE farming spell usage on >=3 clustered creeps (or >=2 Ancients)
--        when safely farming/pushing with >=52% mana and 0 nearby enemy heroes!
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local CO = {}

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

--------------------------------------------------------------------------------
-- 1. Classifications for Offensive Items & Safe Farming Spells
--------------------------------------------------------------------------------
local SILENCE_PRIORITY_HEROES = setOf({
    "npc_dota_hero_storm_spirit", "npc_dota_hero_puck", "npc_dota_hero_ember_spirit",
    "npc_dota_hero_void_spirit", "npc_dota_hero_antimage", "npc_dota_hero_queenofpain",
    "npc_dota_hero_slark", "npc_dota_hero_weaver", "npc_dota_hero_morphling",
    "npc_dota_hero_invoker", "npc_dota_hero_dazzle", "npc_dota_hero_oracle",
    "npc_dota_hero_abaddon", "npc_dota_hero_enigma", "npc_dota_hero_bex",
    "npc_dota_hero_faceless_void", "npc_dota_hero_tinker", "npc_dota_hero_leshrac",
})

local VESSEL_PRIORITY_HEROES = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_alchemist", "npc_dota_hero_morphling",
    "npc_dota_hero_necrolyte", "npc_dota_hero_shredder", "npc_dota_hero_death_prophet",
    "npc_dota_hero_abaddon", "npc_dota_hero_oracle", "npc_dota_hero_dazzle",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_undying", "npc_dota_hero_pudge",
    "npc_dota_hero_bex", "npc_dota_hero_largo", "npc_dota_hero_wisp",
})

local HALBERD_PRIORITY_HEROES = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_ursa", "npc_dota_hero_troll_warlord",
    "npc_dota_hero_sven", "npc_dota_hero_phantom_assassin", "npc_dota_hero_sniper",
    "npc_dota_hero_drow_ranger", "npc_dota_hero_medusa", "npc_dota_hero_slark",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_clinkz", "npc_dota_hero_muerta",
    "npc_dota_hero_terrorblade", "npc_dota_hero_luna", "npc_dota_hero_gyrocopter",
    "npc_dota_hero_windrunner", "npc_dota_hero_weaver", "npc_dota_hero_monkey_king",
})

local NULLIFIER_BUFFS = {
    "modifier_item_ghost_state",
    "modifier_item_aeon_disk_buff",
    "modifier_item_glimmer_cape_fade",
    "modifier_windrunner_windrun",
    "modifier_necrolyte_sadist_active",
    "modifier_pugna_decrepify",
    "modifier_omniknight_guardian_angel",
    "modifier_ursa_enrage",
    "modifier_monkey_king_quadruple_tap_bonuses",
    "modifier_item_crimson_guard_extra",
    "modifier_item_solar_crest_armor_addition",
}

local REFRESHER_KEY_ULTS = {
    "enigma_black_hole", "tidehunter_ravage", "magnataur_reverse_polarity",
    "faceless_void_chronosphere", "earthshaker_echo_slam", "mars_arena_of_blood",
    "warlock_rain_of_chaos", "silencer_global_silence", "zeus_thundergods_wrath",
    "death_prophet_exorcism", "sandking_epicenter", "treant_overgrowth",
    "doom_bringer_doom", "razor_eye_of_the_storm", "bex_howling_mass",
}

-- Safe AoE wave/camp-clearing spells for rapid farming (castType: "point"|"no_target"|"unit")
local FARM_AOE_SPELLS = {
    -- Point / Ground AoE
    lina_dragon_slave            = { kind = "point", radius = 275, minCreeps = 3 },
    lina_light_strike_array      = { kind = "point", radius = 250, minCreeps = 3 },
    death_prophet_carrion_swarm  = { kind = "point", radius = 300, minCreeps = 3 },
    dragon_knight_breathe_fire   = { kind = "point", radius = 250, minCreeps = 3 },
    magnataur_shockwave          = { kind = "point", radius = 250, minCreeps = 3 },
    jakiro_dual_breath           = { kind = "point", radius = 250, minCreeps = 3 },
    crystal_maiden_crystal_nova  = { kind = "point", radius = 350, minCreeps = 3 },
    puck_illusory_orb            = { kind = "point", radius = 225, minCreeps = 3 },
    grimstroke_dark_artistry     = { kind = "point", radius = 220, minCreeps = 3 },
    mars_gods_rebuke             = { kind = "point", radius = 350, minCreeps = 3 },
    alchemist_acid_spray         = { kind = "point", radius = 450, minCreeps = 3 },
    snapfire_scatterblast        = { kind = "point", radius = 275, minCreeps = 3 },
    hoodwink_acorn_shot          = { kind = "point", radius = 325, minCreeps = 3 },
    ember_spirit_sleight_of_fist = { kind = "point", radius = 350, minCreeps = 3 },
    bex_cosmic_horrors           = { kind = "point", radius = 300, minCreeps = 3 },
    leshrac_split_earth          = { kind = "point", radius = 225, minCreeps = 3 },
    tiny_avalanche               = { kind = "point", radius = 325, minCreeps = 3 },
    kunkka_torrent               = { kind = "point", radius = 225, minCreeps = 3 },
    -- Self / No-Target AoE (hero must be close to cluster)
    queenofpain_scream_of_pain   = { kind = "no_target", radius = 480, minCreeps = 3 },
    tidehunter_anchor_smash      = { kind = "no_target", radius = 375, minCreeps = 2 },
    slardar_slithereen_crush     = { kind = "no_target", radius = 350, minCreeps = 3 },
    storm_spirit_static_remnant  = { kind = "no_target", radius = 260, minCreeps = 2 },
    void_spirit_resonant_pulse   = { kind = "no_target", radius = 450, minCreeps = 3 },
    shredder_whirling_death      = { kind = "no_target", radius = 325, minCreeps = 2 },
    bristleback_quill_spray      = { kind = "no_target", radius = 625, minCreeps = 2 },
    gyrocopter_flak_cannon       = { kind = "no_target", radius = 850, minCreeps = 3 },
    primal_beast_trample         = { kind = "no_target", radius = 325, minCreeps = 3 },
    -- Unit-target bounce / AoE
    zuus_arc_lightning           = { kind = "unit", radius = 350, minCreeps = 3 },
    medusa_mystic_snake          = { kind = "unit", radius = 400, minCreeps = 3 },
    dazzle_shadow_wave           = { kind = "unit", radius = 250, minCreeps = 3 },
    centaur_double_edge          = { kind = "unit", radius = 220, minCreeps = 3, minHpPct = 0.65 },
}

-- Clean point/unit single-target kill-secure nukes (no big teamfight ults wasted on 100 HP support!)
local KILL_SECURE_SPELLS = setOf({
    "zuus_lightning_bolt", "zuus_arc_lightning",
    "lina_dragon_slave", "queenofpain_scream_of_pain",
    "luna_lucent_beam", "skywrath_mage_arcane_bolt",
    "tinker_laser", "ogre_magi_fireblast", "ogre_magi_ignite",
    "lion_impale", "shadow_shaman_ether_shock",
    "crystal_maiden_crystal_nova", "lich_frost_nova",
    "vengefulspirit_magic_missile", "sven_storm_bolt",
    "skeleton_king_hellfire_blast", "chaos_knight_chaos_bolt",
    "phantom_assassin_stifling_dagger", "phantom_lancer_spirit_lance",
    "dragon_knight_breathe_fire", "death_prophet_carrion_swarm",
    "magnataur_shockwave", "rubick_fade_bolt",
    "oracle_purifying_flames", "snapfire_scatterblast",
    "muerta_dead_shot", "hoodwink_acorn_shot",
    "mars_gods_rebuke", "tidehunter_gush", "visage_soul_assumption",
    "bounty_hunter_shuriken_toss", "leshrac_lightning_storm",
    "necrolyte_death_pulse", "pugna_nether_blast",
    "bex_cosmic_horrors",
})

local function hasFlag(behavior, flag)
    if not behavior or not flag then return false end
    if bit and bit.band then
        return bit.band(behavior, flag) ~= 0
    end
    return (behavior % (flag * 2)) >= flag
end

local function isLinkensActive(u)
    if not U.IsValidEnemy(u) then return false end
    local p = EI.GetEnemyProfile(u)
    return (p and p.hasLinkensReady) or u:HasModifier("modifier_item_sphere_target")
end

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

--------------------------------------------------------------------------------
-- 1b. Pump-Faking & Anti-Whiff Cast-Point Canceling (Action_ClearActions)
--------------------------------------------------------------------------------
local ANTI_WHIFF_SPELLS = {
    magnataur_reverse_polarity = { range = 430,  pumpFake = true },
    tidehunter_ravage          = { range = 1200, pumpFake = false },
    enigma_black_hole          = { range = 700,  pumpFake = false },
    faceless_void_chronosphere = { range = 1050, pumpFake = false },
    mars_arena_of_blood        = { range = 950,  pumpFake = false },
    earthshaker_fissure        = { range = 1400, pumpFake = true },
    lina_light_strike_array    = { range = 875,  pumpFake = true },
    leshrac_split_earth        = { range = 825,  pumpFake = true },
    jakiro_ice_path            = { range = 1350, pumpFake = true },
    kunkka_torrent             = { range = 1500, pumpFake = true },
    pudge_meat_hook            = { range = 1350, pumpFake = true },
    mars_spear                 = { range = 1350, pumpFake = true },
    nevermore_requiem          = { range = 950,  pumpFake = true },
    bex_howling_mass           = { range = 900,  pumpFake = true },
    bex_cosmic_horrors         = { range = 950,  pumpFake = true },
}

local BKB_BEFORE_CHANNEL_ULTS = {
    "enigma_black_hole", "crystal_maiden_freezing_field", "witch_doctor_death_ward",
    "shadow_shaman_shackles", "sandking_epicenter", "bane_fiends_grip",
    "bex_howling_mass", "bex_shriek",
}

local lastPumpFake = {} -- [botKey..":"..abName] = timestamp

function CO.ResetForTest()
    lastPumpFake = {}
end

function CO.TryCancelWhiffOrPumpFake(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if bot:IsChanneling() or U.IsHardDisabled(bot) then return false, nil end

    local isCasting = (bot.IsCastingAbility and bot:IsCastingAbility())
        or (bot.IsUsingAbility and bot:IsUsingAbility())
    if not isCasting then return false, nil end

    local ab = bot.GetCurrentActiveAbility and bot:GetCurrentActiveAbility() or nil
    if not ab or not ab.GetName then return false, nil end
    local abName = ab:GetName()
    local spec = ANTI_WHIFF_SPELLS[abName]
    if not spec then return false, nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(math.min(1600, spec.range + 150), true, BOT_MODE_NONE) or {}

    local validTargets = 0
    local hasDisabledOrLow = false
    local hasDodgeReadyEnemy = false

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
            local d = U.Dist2D(bLoc, e:GetLocation())
            if d <= spec.range + 100 then
                validTargets = validTargets + 1
                if U.IsDisabled(e) or U.GetHealthPct(e) < 0.35 then
                    hasDisabledOrLow = true
                end
                local prof = EI.GetEnemyProfile(e, team)
                if prof.known and (prof.hasBKBReady or prof.hasEscapeReady) then
                    hasDodgeReadyEnemy = true
                end
            end
        end
    end

    -- Rule A: Anti-Whiff Cancel — EVERY enemy blinked out / went invulnerable / died mid-cast!
    if validTargets == 0 then
        if bot.Action_ClearActions then
            bot:Action_ClearActions(true)
            return true, "anti_whiff_" .. abName
        end
    end

    -- Rule B: Intentional Offensive Pump-Fake (bait enemy BKB / Phase Shift / Manta / Rage!)
    -- Never cancels a guaranteed follow-up on a stunned/low-HP enemy; max once per 14s per spell!
    if spec.pumpFake and hasDodgeReadyEnemy and (not hasDisabledOrLow) and U.GetHealthPct(bot) >= 0.45 then
        local now = getNow()
        local bKey = tostring((bot.GetPlayerID and bot:GetPlayerID()) or bot:GetUnitName()) .. ":" .. abName
        if (now - (lastPumpFake[bKey] or -999)) >= 14.0 then
            lastPumpFake[bKey] = now
            if bot.Action_ClearActions then
                bot:Action_ClearActions(true)
                return true, "pump_fake_" .. abName
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 2. Offensive, BKB-Before-Channel & Farming Item Usage Optimizer (ItemUsageThink)
--------------------------------------------------------------------------------
function CO.OptimizeCombatItems(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if U.IsHardDisabled(bot) or bot:IsChanneling() or bot:IsMuted() or bot:IsInvulnerable() then
        return false, nil
    end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local mode    = (bot.GetActiveMode and bot:GetActiveMode()) or 0
    local isFarmOrPush = (mode == BOT_MODE_FARM)
        or (mode == BOT_MODE_PUSH_TOWER_TOP)
        or (mode == BOT_MODE_PUSH_TOWER_MID)
        or (mode == BOT_MODE_PUSH_TOWER_BOT)

    -- A. FARMING OPTIMIZATION (when 0 enemy heroes nearby):
    --    Midas on highest-XP creep + Soul Ring + Manta farming + Clarity + Power Treads INT
    if #enemies == 0 then
        local creeps = bot:GetNearbyCreeps(850, true) or {}

        local midas = U.FindActiveItem(bot, "item_hand_of_midas")
        if midas and #creeps >= 1 then
            local bestCreep, bestScore = nil, -1
            for i = 1, #creeps do
                local c = creeps[i]
                if U.IsValidEnemy(c) and not (c.IsAncientCreep and c:IsAncientCreep()) and not c:IsMagicImmune() then
                    local lvl = (c.GetLevel and c:GetLevel()) or 1
                    local maxHp = (c.GetMaxHealth and c:GetMaxHealth()) or 300
                    local sc = lvl * 100 + maxHp * 0.1
                    if sc > bestScore then
                        bestScore = sc
                        bestCreep = c
                    end
                end
            end
            if bestCreep then
                bot:Action_UseAbilityOnEntity(midas, bestCreep)
                return true, "farm_midas"
            end
        end

        if isFarmOrPush then
            -- Soul Ring for free farming mana when healthy
            local soulRing = U.FindActiveItem(bot, "item_soul_ring")
            if soulRing and U.GetHealthPct(bot) >= 0.68 and U.GetManaPct(bot) < 0.72 and #creeps >= 2 then
                bot:Action_UseAbility(soulRing)
                return true, "farm_soul_ring"
            end

            -- Manta illusions accelerate wave & ancient clearing when completely safe
            local manta = U.FindActiveItem(bot, "item_manta")
            if manta and #creeps >= 3 and U.GetManaPct(bot) >= 0.40 then
                bot:Action_UseAbility(manta)
                return true, "farm_manta"
            end

            -- Clarity while jungling safely at low mana
            local clarity = U.FindActiveItem(bot, "item_clarity")
            if clarity and U.GetManaPct(bot) < 0.48
                and not bot:HasModifier("modifier_clarity_potion")
                and ((bot.TimeSinceDamagedByAnyHero and bot:TimeSinceDamagedByAnyHero()) or 99) > 5.0 then
                bot:Action_UseAbilityOnEntity(clarity, bot)
                return true, "farm_clarity"
            end

            -- Power Treads smart switch to INT while safely farming with <65% mana (if API supported)
            local treads = U.FindActiveItem(bot, "item_power_treads")
            if treads and treads.GetPowerTreadsStat and U.GetManaPct(bot) < 0.65 then
                local okStat, stat = pcall(treads.GetPowerTreadsStat, treads)
                if okStat and stat ~= nil and ATTRIBUTE_INTELLECT ~= nil and stat ~= ATTRIBUTE_INTELLECT then
                    bot:Action_UseAbility(treads)
                    return true, "farm_treads_int"
                end
            end
        end
        return false, nil
    end

    -- B. TEAMFIGHT / SKIRMISH OFFENSIVE & AURA ITEMS (#enemies >= 1)

    -- 0. BKB-Before-Channel: Pop BKB before channeling Black Hole / Freezing Field / Death Ward / Bex!
    if not bot:IsMagicImmune() and #enemies >= 2 then
        local bkb = U.FindActiveItem(bot, "item_black_king_bar")
        if bkb then
            local threat = EI.GetThreatAt(team, bLoc, 1100)
            if (threat.readyDisables or 0) >= 1 then
                for i = 1, #BKB_BEFORE_CHANNEL_ULTS do
                    local chUlt = bot:GetAbilityByName(BKB_BEFORE_CHANNEL_ULTS[i])
                    if chUlt and chUlt:IsFullyCastable() then
                        bot:Action_UseAbility(bkb)
                        return true, "combat_bkb_before_channel"
                    end
                end
            end
        end
    end

    -- 1. Instant Hard Lockdown (Hex / Abyssal): Channelers first, then BKB/escape-ready cores!
    local hex     = U.FindActiveItem(bot, "item_sheepstick")
    local abyssal = U.FindActiveItem(bot, "item_abyssal_blade")
    if hex or abyssal then
        local bestTarget, bestPrio, useAbyssal = nil, -1, false
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
                local dist = U.Dist2D(bLoc, e:GetLocation())
                local isChan = U.IsChannelingPrioritySpell(e)
                local canLayer = isChan or CC.ShouldLayerHardDisable(bot, e, 0.05, 0.0)
                if canLayer then
                    local prof = EI.GetEnemyProfile(e, team)
                    local prio = 0
                    if isChan then
                        prio = 200
                    elseif prof.known and (prof.hasBKBReady or prof.hasTeamfightUltReady or prof.hasEscapeReady) then
                        prio = 130 + (prof.threatScore or 30)
                    elseif U.GetHealthPct(e) < 0.65 then
                        prio = 90
                    end

                    -- Abyssal pierces BKB! Prefer Abyssal vs magic-immune channelers/cores
                    if abyssal and dist <= 260 and prio >= 90 and not isLinkensActive(e) then
                        if e:IsMagicImmune() then prio = prio + 40 end
                        if prio > bestPrio then
                            bestPrio = prio
                            bestTarget = e
                            useAbyssal = true
                        end
                    end
                    if hex and dist <= 820 and not e:IsMagicImmune() and prio >= 90 and not isLinkensActive(e) then
                        if prio > bestPrio then
                            bestPrio = prio
                            bestTarget = e
                            useAbyssal = false
                        end
                    end
                end
            end
        end

        if bestTarget then
            if useAbyssal and abyssal then
                bot:Action_UseAbilityOnEntity(abyssal, bestTarget)
                CC.RegisterDisable(bot, bestTarget, "stun", 2.0, 0.05)
                return true, "combat_abyssal"
            elseif hex then
                bot:Action_UseAbilityOnEntity(hex, bestTarget)
                CC.RegisterDisable(bot, bestTarget, "hex", 2.8, 0.05)
                return true, "combat_hex"
            end
        end
    end

    -- 2. Nullifier: Instantly strip active Ghost / Aeon / Glimmer / Windrun / Necro / Pugna / GA!
    local nullifier = U.FindActiveItem(bot, "item_nullifier")
    if nullifier then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsMagicImmune()
                and U.Dist2D(bLoc, e:GetLocation()) <= 900
                and U.HasAnyModifier(e, NULLIFIER_BUFFS) then
                bot:Action_UseAbilityOnEntity(nullifier, e)
                return true, "combat_nullifier"
            end
        end
    end

    -- 3. Orchid / Bloodthorn: Silence elusive spirits, casters & save supports before they act!
    local silenceItem = U.FindActiveItem(bot, "item_bloodthorn") or U.FindActiveItem(bot, "item_orchid")
    if silenceItem then
        local bestSil, bestSilScore = nil, -1
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:IsSilenced() and not U.IsInvulnerableOrProtected(e)
                and not isLinkensActive(e)
                and U.Dist2D(bLoc, e:GetLocation()) <= 920 then
                local sc = 0
                local prof = EI.GetEnemyProfile(e, team)
                if SILENCE_PRIORITY_HEROES[e:GetUnitName()] then sc = sc + 75 end
                if prof.known and (prof.hasEscapeReady or prof.hasSaveReady or prof.hasTeamfightUltReady) then
                    sc = sc + 60
                end
                if U.GetHealthPct(e) < 0.70 then sc = sc + 30 end
                if sc >= 70 and sc > bestSilScore then
                    bestSilScore = sc
                    bestSil = e
                end
            end
        end
        if bestSil then
            bot:Action_UseAbilityOnEntity(silenceItem, bestSil)
            return true, "combat_silence_item"
        end
    end

    -- 4. Spirit Vessel: Shut down Huskar / Alch / Morph / Necro / Bex / Timbersaw healing!
    local vessel = U.FindActiveItem(bot, "item_spirit_vessel")
    if vessel and ((vessel.GetCurrentCharges and vessel:GetCurrentCharges()) or 0) >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:HasModifier("modifier_item_spirit_vessel_damage")
                and U.Dist2D(bLoc, e:GetLocation()) <= 950 then
                if VESSEL_PRIORITY_HEROES[e:GetUnitName()] or U.GetHealthPct(e) < 0.55 then
                    bot:Action_UseAbilityOnEntity(vessel, e)
                    return true, "combat_spirit_vessel"
                end
            end
        end
    end

    -- 5. Heaven's Halberd: Disarm enemy right-click carries during fights!
    local halberd = U.FindActiveItem(bot, "item_heavens_halberd")
    if halberd then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e)
                and not e:IsMagicImmune() and not e:IsDisarmed() and not U.IsHardDisabled(e)
                and not isLinkensActive(e)
                and U.Dist2D(bLoc, e:GetLocation()) <= 650 then
                if HALBERD_PRIORITY_HEROES[e:GetUnitName()] or ((e.GetAttackDamage and e:GetAttackDamage()) or 0) >= 165 then
                    bot:Action_UseAbilityOnEntity(halberd, e)
                    return true, "combat_halberd_disarm"
                end
            end
        end
    end

    -- 6. Teamfight Auras (Pipe of Insight, Crimson Guard, Shiva's Guard)
    local closeEnemies = 0
    local healThreatClose = false
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= 950 then
            closeEnemies = closeEnemies + 1
            if VESSEL_PRIORITY_HEROES[e:GetUnitName()] then healThreatClose = true end
        end
    end

    if closeEnemies >= 2 or (closeEnemies >= 1 and #allies >= 2) then
        local pipe = U.FindActiveItem(bot, "item_pipe")
        if pipe and #allies >= 2 and closeEnemies >= 2 then
            bot:Action_UseAbility(pipe)
            return true, "combat_pipe_aura"
        end

        local crimson = U.FindActiveItem(bot, "item_crimson_guard")
        if crimson and #allies >= 2 and closeEnemies >= 2 then
            bot:Action_UseAbility(crimson)
            return true, "combat_crimson_aura"
        end

        local shivas = U.FindActiveItem(bot, "item_shivas_guard")
        if shivas and (closeEnemies >= 2 or healThreatClose) then
            bot:Action_UseAbility(shivas)
            return true, "combat_shivas"
        end
    end

    -- 7. Refresher Orb: Immediately refresh after spending a major teamfight ultimate while fight is live!
    local refresher = U.FindActiveItem(bot, "item_refresher")
    if refresher and closeEnemies >= 2 and U.GetManaPct(bot) >= 0.40 then
        for i = 1, #REFRESHER_KEY_ULTS do
            local ult = bot:GetAbilityByName(REFRESHER_KEY_ULTS[i])
            if ult and (ult:GetLevel() or 0) > 0 and not ult:IsCooldownReady() then
                local cdRem = (ult.GetCooldownTimeRemaining and ult:GetCooldownTimeRemaining()) or 50
                if cdRem >= 25 then
                    bot:Action_UseAbility(refresher)
                    return true, "combat_refresher"
                end
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 3. Universal Kill-Secure & Fast AoE Farming Spell Optimizer (AbilityUsageThink)
--------------------------------------------------------------------------------
function CO.OptimizeCombatAndFarmSpells(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then return false, nil end
    if U.IsHardDisabled(bot) or bot:IsSilenced() or bot:IsInvulnerable() then return false, nil end

    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}

    -- A. UNIVERSAL KILL-SECURE NUKE (works across all 128 heroes!)
    if #enemies >= 1 and bot.GetAbilityInSlot then
        for s = 0, 5 do
            local ab = bot:GetAbilityInSlot(s)
            if ab and ab:IsFullyCastable() and not ab:IsPassive() and not ab:IsHidden() then
                local abName = ab:GetName()
                if KILL_SECURE_SPELLS[abName] then
                    local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                    if rawDmg < 60 and ab.GetSpecialValueInt then
                        rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                    end
                    if rawDmg >= 90 then
                        local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                        if castRange <= 0 then castRange = 450 end
                        local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                        local isNoTarget = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
                        local isPoint    = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT)
                        local isUnit     = hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)

                        for i = 1, #enemies do
                            local e = enemies[i]
                            if U.IsValidEnemy(e) and U.IsRealHero(e)
                                and not e:IsMagicImmune() and not U.IsInvulnerableOrProtected(e) then
                                local dist = U.Dist2D(bLoc, e:GetLocation())
                                if dist <= castRange then
                                    local dmgType = (ab.GetDamageType and ab:GetDamageType()) or DAMAGE_TYPE_MAGICAL
                                    local effDmg = (e.GetActualIncomingDamage and e:GetActualIncomingDamage(rawDmg, dmgType))
                                        or (rawDmg * 0.75)
                                    local eHp = e:GetHealth() or 9999
                                    if eHp > 0 and eHp <= effDmg * 0.92 then
                                        if isNoTarget then
                                            bot:Action_UseAbility(ab)
                                            return true, "kill_secure_" .. abName
                                        elseif isUnit then
                                            bot:Action_UseAbilityOnEntity(ab, e)
                                            return true, "kill_secure_" .. abName
                                        elseif isPoint then
                                            bot:Action_UseAbilityOnLocation(ab, e:GetLocation())
                                            return true, "kill_secure_" .. abName
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- B. FAST AOE FARMING / WAVECLEAR SPELL ACCELERATION
    --    Only when safely farming or pushing (0 enemy heroes nearby, mana >= 52%, >= 3 creeps or >= 2 Ancients)
    local mode = bot.GetActiveMode and bot:GetActiveMode() or 0
    local isFarmOrPush = (mode == BOT_MODE_FARM)
        or (mode == BOT_MODE_PUSH_TOWER_TOP)
        or (mode == BOT_MODE_PUSH_TOWER_MID)
        or (mode == BOT_MODE_PUSH_TOWER_BOT)

    if isFarmOrPush and #enemies == 0 and U.GetManaPct(bot) >= 0.52 and bot.GetAbilityInSlot then
        local creeps = bot:GetNearbyCreeps(900, true) or {}
        if #creeps >= 2 then
            for s = 0, 5 do
                local ab = bot:GetAbilityInSlot(s)
                if ab and ab:IsFullyCastable() and not ab:IsPassive() and not ab:IsHidden() then
                    local abName = ab:GetName()
                    local spec = FARM_AOE_SPELLS[abName]
                    if spec then
                        if (not spec.minHpPct) or (U.GetHealthPct(bot) >= spec.minHpPct) then
                            local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                            if spec.kind == "no_target" then
                                castRange = spec.radius
                            elseif castRange <= 0 then
                                castRange = 600
                            end

                            -- Find densest creep cluster within castRange
                            local bestCreep, bestCount, hasAncient = nil, 0, false
                            for i = 1, #creeps do
                                local c = creeps[i]
                                if U.IsValidEnemy(c) and not c:IsMagicImmune() then
                                    local cLoc = c:GetLocation()
                                    if U.Dist2D(bLoc, cLoc) <= castRange then
                                        local cnt = 0
                                        local anc = false
                                        local refLoc = (spec.kind == "no_target") and bLoc or cLoc
                                        for j = 1, #creeps do
                                            local c2 = creeps[j]
                                            if U.IsValidEnemy(c2) and U.Dist2D(refLoc, c2:GetLocation()) <= spec.radius then
                                                cnt = cnt + 1
                                                if c2.IsAncientCreep and c2:IsAncientCreep() then anc = true end
                                            end
                                        end
                                        if cnt > bestCount then
                                            bestCount = cnt
                                            bestCreep = c
                                            hasAncient = anc
                                        end
                                    end
                                end
                            end

                            local reqCreeps = hasAncient and math.min(2, spec.minCreeps) or spec.minCreeps
                            if bestCreep and bestCount >= reqCreeps then
                                if spec.kind == "no_target" then
                                    bot:Action_UseAbility(ab)
                                    return true, "farm_spell_" .. abName
                                elseif spec.kind == "point" then
                                    bot:Action_UseAbilityOnLocation(ab, bestCreep:GetLocation())
                                    return true, "farm_spell_" .. abName
                                elseif spec.kind == "unit" then
                                    bot:Action_UseAbilityOnEntity(ab, bestCreep)
                                    return true, "farm_spell_" .. abName
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- C. LANE RANGED-CREEP SPELL SECURE (zero movement hijack!)
    --    During laning, secure contested ranged creeps when an enemy hero is in deny range!
    if mode == BOT_MODE_LANING and #enemies >= 1 and U.GetManaPct(bot) >= 0.45 and bot.GetAbilityInSlot then
        local laneCreeps = bot:GetNearbyLaneCreeps(950, true) or {}
        local contestedRanged = nil
        for i = 1, #laneCreeps do
            local c = laneCreeps[i]
            if U.IsValidEnemy(c) and string.find(c:GetUnitName() or "", "ranged") and U.GetHealthPct(c) <= 0.42 then
                for ei = 1, #enemies do
                    if U.IsValidEnemy(enemies[ei]) and U.Dist2D(enemies[ei]:GetLocation(), c:GetLocation()) <= 640 then
                        contestedRanged = c
                        break
                    end
                end
                if contestedRanged then break end
            end
        end

        if contestedRanged then
            local cLoc = contestedRanged:GetLocation()
            local cHp  = contestedRanged:GetHealth() or 999
            for s = 0, 5 do
                local ab = bot:GetAbilityInSlot(s)
                if ab and ab:IsFullyCastable() and not ab:IsPassive() and not ab:IsHidden() then
                    local abName = ab:GetName()
                    if KILL_SECURE_SPELLS[abName] then
                        local rawDmg = (ab.GetAbilityDamage and ab:GetAbilityDamage()) or 0
                        if rawDmg < 60 and ab.GetSpecialValueInt then
                            rawDmg = math.max(rawDmg, ab:GetSpecialValueInt("damage") or 0)
                        end
                        local castRange = (ab.GetCastRange and ab:GetCastRange()) or 600
                        if castRange <= 0 then castRange = 450 end
                        if rawDmg >= 75 and U.Dist2D(bLoc, cLoc) <= castRange then
                            local effDmg = rawDmg * 0.90
                            if cHp > 0 and cHp <= effDmg then
                                local beh = (ab.GetBehavior and ab:GetBehavior()) or 0
                                if hasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET) then
                                    bot:Action_UseAbilityOnEntity(ab, contestedRanged)
                                    return true, "lane_secure_ranged_" .. abName
                                elseif hasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT) then
                                    bot:Action_UseAbilityOnLocation(ab, cLoc)
                                    return true, "lane_secure_ranged_" .. abName
                                elseif hasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET) and U.Dist2D(bLoc, cLoc) <= 450 then
                                    bot:Action_UseAbility(ab)
                                    return true, "lane_secure_ranged_" .. abName
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return false, nil
end

return CO
