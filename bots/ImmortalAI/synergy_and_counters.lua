--------------------------------------------------------------------------------
-- ImmortalAI: Cross-Hero Synergistic Combos & Reactive Counter-Combos
-- Executed inside AbilityUsageThink() via hero_combos.lua (pcall-guarded):
--
-- PART A — REACTIVE COUNTER-COMBOS (Highest Priority):
--   1. BKB-Piercing Channel Interrupts (vs Black Hole, Death Ward, Freezing
--      Field, Fiend's Grip, Dismember, Shackles, Bex Shriek, TP)
--   2. Anti-Save Execution (Axe Culling Blade through Grave / False Promise)
--   3. Proactive Ally-Save Combos (Dazzle Grave, Oracle False Promise, Abaddon
--      Shield, SD Disruption, Omni Repel/GA, Venge Swap, WW Cold Embrace)
--   4. Anti-Dive Counter-Initiation (Winter's Curse, Disruptor Glimpse)
--   5. Anti-Heal / Break / Buff-Strip (AA Ice Blast, Viper Break, SD Purge,
--      Nullifier vs Ghost/Aeon/Repel/Windrun/Overpower/Bex Howling Mass)
--   6. Defensive Reaction Items & Self-Dodges (Lotus Orb, Force Staff trap
--      rescue, Puck Phase Shift, Jugg Spin, Lifestealer Rage, Slark Dark Pact)
--
-- PART B — CROSS-HERO SYNERGISTIC COMBOS:
--   1. Grimstroke Soulbind -> Lion/Lina/Shaman/Doom/Bane/Lich/Necro 2-for-1!
--   2. Legion Commander Duel -> Skywrath/Invoker/AA/Snapfire/Zeus/Lion/Lina!
--   3. Cross-Hero Banish/Sleep Frame-1 Wake-Ups (Kunkka Torrent+Ship, Mirana
--      Arrow, Pudge Hook, AA Cold Feet, Lina, Leshrac, Jakiro, Invoker, Bex)
--   4. Chrono / Team Initiation AoE Sync (Lich, Snapfire, Phoenix, Zeus, AA,
--      Jakiro, WD, Skywrath)
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")

local SC = {}

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

local REGEN_TARGETS = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_necrophos", "npc_dota_hero_alchemist",
    "npc_dota_hero_morphling", "npc_dota_hero_shredder", "npc_dota_hero_bristleback",
    "npc_dota_hero_slark", "npc_dota_hero_abaddon", "npc_dota_hero_oracle",
    "npc_dota_hero_dazzle", "npc_dota_hero_lifestealer", "npc_dota_hero_wisp",
    "npc_dota_hero_largo", "npc_dota_hero_dragon_knight",
})

local PASSIVE_BREAK_TARGETS = setOf({
    "npc_dota_hero_bristleback", "npc_dota_hero_phantom_assassin", "npc_dota_hero_huskar",
    "npc_dota_hero_shredder", "npc_dota_hero_spectre", "npc_dota_hero_tidehunter",
    "npc_dota_hero_dragon_knight", "npc_dota_hero_enchantress", "npc_dota_hero_abaddon",
    "npc_dota_hero_slark", "npc_dota_hero_ursa", "npc_dota_hero_medusa",
})

local PURGEABLE_ENEMY_BUFFS = {
    "modifier_ghost_state",
    "modifier_item_ethereal_blade_ethereal",
    "modifier_necrolyte_sadist_active",
    "modifier_item_aeon_disk_buff",
    "modifier_omniknight_repel",
    "modifier_windrunner_windrun",
    "modifier_ursa_overpower",
    "modifier_pugna_decrepify",
    "modifier_bex_howling_mass",
    "modifier_item_glimmer_cape_fade",
    "modifier_eul_cyclone",
}

local ALLY_TRAP_MODIFIERS = {
    "modifier_riki_smoke_screen",
    "modifier_rattletrap_cog_push",
    "modifier_slark_pounce_leash",
    "modifier_disruptor_kinetic_field",
    "modifier_mars_arena_of_blood_leash",
    "modifier_bex_cosmic_horrors_root",
    "modifier_crystal_maiden_frostbite",
    "modifier_treant_overgrowth",
}

local ALLY_LETHAL_CONTROL = {
    "modifier_legion_commander_duel",
    "modifier_faceless_void_chronosphere_freeze",
    "modifier_enigma_black_hole_pull",
    "modifier_bane_fiends_grip",
    "modifier_necrolyte_reapers_scythe",
    "modifier_doom_bringer_doom",
    "modifier_pudge_dismember",
    "modifier_batrider_flaming_lasso",
    "modifier_bex_madness",
    "modifier_bex_mouth_of_madness",
}

local BEX_MADNESS_MODS = {
    "modifier_bex_madness",
    "modifier_bex_mouth_of_madness",
}

local function castReady(bot, abName)
    local ab = bot:GetAbilityByName(abName)
    if ab and ab:IsFullyCastable() and not ab:IsHidden() then
        return ab
    end
    return nil
end

--------------------------------------------------------------------------------
-- PART A: REACTIVE COUNTER-COMBOS
--------------------------------------------------------------------------------
local function tryBkbPiercingInterrupt(bot, enemies)
    local channeler = nil
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.IsChannelingPrioritySpell(e) then
            channeler = e
            break
        end
    end
    if not channeler then return false end

    local dist = U.Dist2D(bot:GetLocation(), channeler:GetLocation())
    local isBkb = channeler:IsMagicImmune()

    -- 1. Global / Long-Range BKB-Piercing Interrupts
    local globalSil = castReady(bot, "silencer_global_silence")
    if globalSil then
        bot:Action_UseAbility(globalSil)
        return true
    end

    local roar = castReady(bot, "beastmaster_primal_roar")
    if roar and dist <= (roar:GetCastRange() or 600) + 50 then
        bot:Action_UseAbilityOnEntity(roar, channeler)
        CC.RegisterDisable(bot, channeler, "stun", 3.5, 0.45)
        return true
    end

    local grip = castReady(bot, "bane_fiends_grip")
    if grip and dist <= (grip:GetCastRange() or 625) + 50 then
        bot:Action_UseAbilityOnEntity(grip, channeler)
        CC.RegisterDisable(bot, channeler, "stun", 4.5, 0.3)
        return true
    end

    local swap = castReady(bot, "vengefulspirit_nether_swap")
    if swap and dist <= (swap:GetCastRange() or 900) + 50 then
        bot:Action_UseAbilityOnEntity(swap, channeler)
        return true
    end

    local curse = castReady(bot, "winter_wyvern_winters_curse")
    if curse and dist <= (curse:GetCastRange() or 800) + 50 then
        bot:Action_UseAbilityOnEntity(curse, channeler)
        CC.RegisterDisable(bot, channeler, "stun", 4.0, 0.3)
        return true
    end

    local golem = castReady(bot, "warlock_rain_of_chaos")
    if golem and dist <= (golem:GetCastRange() or 1200) + 50 then
        bot:Action_UseAbilityOnLocation(golem, channeler:GetLocation())
        CC.RegisterDisable(bot, channeler, "stun", 1.0, 0.5)
        return true
    end

    local call = castReady(bot, "axe_berserkers_call")
    if call and dist <= 315 then
        bot:Action_UseAbility(call)
        CC.RegisterDisable(bot, channeler, "stun", 2.8, 0.35)
        return true
    end

    local dismember = castReady(bot, "pudge_dismember")
    if dismember and dist <= 220 then
        bot:Action_UseAbilityOnEntity(dismember, channeler)
        CC.RegisterDisable(bot, channeler, "stun", 3.0, 0.3)
        return true
    end

    local abyssal = U.FindActiveItem(bot, "item_abyssal_blade")
    if abyssal and dist <= 250 then
        bot:Action_UseAbilityOnEntity(abyssal, channeler)
        CC.RegisterDisable(bot, channeler, "stun", 2.0, 0.1)
        return true
    end

    -- 2. Non-BKB instant item interrupt (Hex / Orchid / Eul's if not BKB)
    if not isBkb then
        local hex = U.FindActiveItem(bot, "item_sheepstick")
        if hex and dist <= 800 then
            bot:Action_UseAbilityOnEntity(hex, channeler)
            CC.RegisterDisable(bot, channeler, "stun", 2.8, 0.1)
            return true
        end
        local euls = U.FindActiveItem(bot, "item_cyclone") or U.FindActiveItem(bot, "item_wind_waker")
        if euls and dist <= 575 and not CC.IsProtectedAllyComboTarget(bot:GetTeam(), channeler) then
            bot:Action_UseAbilityOnEntity(euls, channeler)
            CC.RegisterDisable(bot, channeler, "banish", 2.5, 0.1, channeler:GetLocation())
            return true
        end
    end
    return false
end

local function tryAxeAntiSaveExecute(bot, enemies)
    if bot:GetUnitName() ~= "npc_dota_hero_axe" then return false end
    local cull = castReady(bot, "axe_culling_blade")
    if not cull then return false end
    local lvl = cull:GetLevel() or 1
    local killThreshold = (lvl == 1 and 275) or (lvl == 2 and 375) or 475
    local bLoc = bot:GetLocation()

    for i = 1, #enemies do
        local e = enemies[i]
        -- Explicitly executes THROUGH Shallow Grave, False Promise, Cold Embrace!
        if U.IsValidEnemy(e) and U.IsRealHero(e)
            and (e:GetHealth() or 9999) <= killThreshold
            and U.Dist2D(bLoc, e:GetLocation()) <= 260 then
            bot:Action_UseAbilityOnEntity(cull, e)
            return true
        end
    end
    return false
end

local function tryProactiveAllySaves(bot, allies, enemies)
    local bLoc = bot:GetLocation()

    -- Find most endangered real hero ally
    local saveTarget, saveUrgency, isMad, isInHardUlt, saveCalc = nil, 0, false, false, nil
    for i = 1, #allies do
        local a = allies[i]
        if U.IsRealHero(a) then
            local hpPct = U.GetHealthPct(a)
            local mad = U.HasAnyModifier(a, BEX_MADNESS_MODS)
            local hardUlt = U.HasAnyModifier(a, ALLY_LETHAL_CONTROL)
            local calc = CM.EvaluateAllySaveUrgency(a, enemies, 2.0)
            local urgency = 0
            if mad then urgency = urgency + 85 end
            if hardUlt then urgency = urgency + 90 end
            if calc.urgentSave then
                urgency = urgency + 115 + math.min(60, math.floor(calc.lethalRatio * 40))
            elseif calc.needsSave then
                urgency = urgency + 62 + math.min(35, math.floor(calc.lethalRatio * 25))
            end
            if hpPct < 0.24 then urgency = urgency + 100
            elseif hpPct < 0.36 and #enemies >= 1 then urgency = urgency + 45 end
            if urgency > saveUrgency then
                saveUrgency = urgency
                saveTarget = a
                isMad = mad
                isInHardUlt = hardUlt
                saveCalc = calc
            end
        end
    end
    if not saveTarget or saveUrgency < 55 then return false end

    local dist = U.Dist2D(bLoc, saveTarget:GetLocation())
    local hpPct = U.GetHealthPct(saveTarget)
    local isLethalIncoming = (saveCalc ~= nil and saveCalc.urgentSave)

    -- Dazzle Shallow Grave (triggers on lethal incoming burst OR <26% HP!)
    local grave = castReady(bot, "dazzle_shallow_grave")
    if grave and (hpPct < 0.26 or (isLethalIncoming and hpPct < 0.42)) and dist <= (grave:GetCastRange() or 900) + 50 then
        bot:Action_UseAbilityOnEntity(grave, saveTarget)
        return true
    end

    -- Oracle False Promise (saves allies facing lethal burst AND strong-dispels Bex Madness / hard CC!)
    local fp = castReady(bot, "oracle_false_promise")
    if fp and (hpPct < 0.32 or isLethalIncoming or isMad or isInHardUlt) and dist <= (fp:GetCastRange() or 850) + 50 then
        bot:Action_UseAbilityOnEntity(fp, saveTarget)
        return true
    end

    -- Abaddon Aphotic Shield (strong-dispels Bex Madness, stuns, hexes, or blocks incoming burst!)
    local shield = castReady(bot, "abaddon_aphotic_shield")
    if shield and (isMad or isLethalIncoming or U.IsHardDisabled(saveTarget) or hpPct < 0.45) and dist <= (shield:GetCastRange() or 550) + 50 then
        bot:Action_UseAbilityOnEntity(shield, saveTarget)
        return true
    end

    -- Shadow Demon Disruption save (hides ally caught in Duel / Chrono / Scythe / Doom / lethal burst!)
    local disrupt = castReady(bot, "shadow_demon_disruption")
    if disrupt and (isInHardUlt or isLethalIncoming or hpPct < 0.24) and dist <= (disrupt:GetCastRange() or 650) + 50 then
        bot:Action_UseAbilityOnEntity(disrupt, saveTarget)
        return true
    end

    -- Vengeful Spirit Nether Swap save (pulls ally out of Black Hole / Chrono / Duel / lethal burst!)
    local swap = castReady(bot, "vengefulspirit_nether_swap")
    if swap and saveTarget ~= bot and (isInHardUlt or isLethalIncoming or hpPct < 0.22)
        and dist >= 350 and dist <= (swap:GetCastRange() or 900) + 50 then
        bot:Action_UseAbilityOnEntity(swap, saveTarget)
        return true
    end

    -- Winter Wyvern Cold Embrace (negates physical Duel / Chrono / lethal burst)
    local embrace = castReady(bot, "winter_wyvern_cold_embrace")
    if embrace and (hpPct < 0.32 or isLethalIncoming or saveTarget:HasModifier("modifier_legion_commander_duel")
        or saveTarget:HasModifier("modifier_faceless_void_chronosphere_freeze"))
        and dist <= (embrace:GetCastRange() or 1000) + 50 then
        bot:Action_UseAbilityOnEntity(embrace, saveTarget)
        return true
    end

    -- Omniknight Repel / Guardian Angel
    local repel = castReady(bot, "omniknight_martyr") or castReady(bot, "omniknight_repel")
    if repel and (isMad or isInHardUlt or isLethalIncoming or U.IsHardDisabled(saveTarget)) and dist <= 650 then
        bot:Action_UseAbilityOnEntity(repel, saveTarget)
        return true
    end
    local ga = castReady(bot, "omniknight_guardian_angel")
    if ga and (hpPct < 0.38 or isLethalIncoming) and #enemies >= 2 then
        if dist <= 650 then
            bot:Action_UseAbilityOnEntity(ga, saveTarget)
            return true
        end
    end

    -- Team Defensive Save Items (Guardian Greaves, Mekansm, Glimmer Cape, Solar Crest, Pavise)
    if saveCalc and saveCalc.needsSave then
        local greaves = U.FindActiveItem(bot, "item_guardian_greaves")
        if greaves and dist <= 1150 then
            bot:Action_UseAbility(greaves)
            return true
        end
        local mek = U.FindActiveItem(bot, "item_mekansm")
        if mek and dist <= 1150 then
            bot:Action_UseAbility(mek)
            return true
        end
        local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
        if glimmer and dist <= 625 and (isLethalIncoming or hpPct < 0.45) then
            bot:Action_UseAbilityOnEntity(glimmer, saveTarget)
            return true
        end
        local solar = U.FindActiveItem(bot, "item_solar_crest") or U.FindActiveItem(bot, "item_pavise")
        if solar and dist <= 950 then
            bot:Action_UseAbilityOnEntity(solar, saveTarget)
            return true
        end
    end

    return false
end

local function tryAntiDiveAndCounters(bot, allies, enemies)
    local bLoc = bot:GetLocation()

    -- 1. Winter Wyvern Counter-Initiation Curse onto enemy diving BKB carry with 2+ nearby enemy allies
    local curse = castReady(bot, "winter_wyvern_winters_curse")
    if curse and #enemies >= 3 then
        local cr = (curse:GetCastRange() or 800) + 50
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= cr then
                local nearbyFoes = 0
                for j = 1, #enemies do
                    if i ~= j and U.IsValidEnemy(enemies[j])
                        and U.Dist2D(e:GetLocation(), enemies[j]:GetLocation()) <= 500 then
                        nearbyFoes = nearbyFoes + 1
                    end
                end
                if nearbyFoes >= 2 then
                    bot:Action_UseAbilityOnEntity(curse, e)
                    CC.RegisterDisable(bot, e, "stun", 4.2, 0.3)
                    return true
                end
            end
        end
    end

    -- 2. Ancient Apparition Anti-Heal Ice Blast onto high-regen enemies or active team combo!
    local blast = castReady(bot, "ancient_apparition_ice_blast")
    if blast then
        -- Check active ally Duel / Chrono / RP / Black Hole first
        local init = CC.GetActiveTeamInitiation(bot:GetTeam(), bLoc, 3500)
        if init then
            bot:Action_UseAbilityOnLocation(blast, init.loc)
            return true
        end
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and REGEN_TARGETS[e:GetUnitName()]
                and U.GetHealthPct(e) < 0.80 and U.Dist2D(bLoc, e:GetLocation()) <= 2500 then
                bot:Action_UseAbilityOnLocation(blast, e:GetLocation())
                return true
            end
        end
    end

    -- 3. Viper Break Counter (Nethertoxin + Viper Strike onto passive-reliant enemies)
    if bot:GetUnitName() == "npc_dota_hero_viper" then
        local toxin = castReady(bot, "viper_nethertoxin")
        local strike = castReady(bot, "viper_viper_strike")
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and PASSIVE_BREAK_TARGETS[e:GetUnitName()] then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if toxin and d <= 900 then
                    bot:Action_UseAbilityOnLocation(toxin, e:GetLocation())
                    if strike and d <= 550 then
                        bot:ActionQueue_UseAbilityOnEntity(strike, e)
                    end
                    return true
                elseif strike and d <= 550 then
                    bot:Action_UseAbilityOnEntity(strike, e)
                    return true
                end
            end
        end
    end

    -- 4. Buff-Strip Counters: Shadow Demon Demonic Purge / Nullifier vs Ghost/Aeon/Repel/Windrun/Bex Howling Mass!
    local purge = castReady(bot, "shadow_demon_demonic_purge")
    local nullifier = U.FindActiveItem(bot, "item_nullifier")
    if purge or nullifier then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.HasAnyModifier(e, PURGEABLE_ENEMY_BUFFS) then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if purge and d <= 800 then
                    bot:Action_UseAbilityOnEntity(purge, e)
                    return true
                elseif nullifier and d <= 850 and not e:IsMagicImmune() then
                    bot:Action_UseAbilityOnEntity(nullifier, e)
                    return true
                end
            end
        end
    end

    -- 5. Defensive Reaction Items: Lotus Orb & Force Staff Trap Rescue
    local lotus = U.FindActiveItem(bot, "item_lotus_orb")
    if lotus then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 900 then
                local projDanger = U.GetIncomingProjectileDanger(a)
                if projDanger or U.HasDispellableDebuff(a) or U.HasAnyModifier(a, BEX_MADNESS_MODS) then
                    bot:Action_UseAbilityOnEntity(lotus, a)
                    return true
                end
            end
        end
    end

    local fs = U.FindActiveItem(bot, "item_force_staff") or U.FindActiveItem(bot, "item_hurricane_pike")
    if fs then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 550
                and U.HasAnyModifier(a, ALLY_TRAP_MODIFIERS) then
                bot:Action_UseAbilityOnEntity(fs, a)
                return true
            end
        end
    end

    -- 6. Self-Dodge / Spell-Immunity Counter-Play vs incoming spell projectiles or Bex Madness
    local projDanger = U.GetIncomingProjectileDanger(bot)
    local selfMad = U.HasAnyModifier(bot, BEX_MADNESS_MODS)
    if projDanger or selfMad then
        local phase = castReady(bot, "puck_phase_shift")
        if phase and projDanger then
            bot:Action_UseAbility(phase)
            return true
        end
        local spin = castReady(bot, "juggernaut_blade_fury")
        if spin and (selfMad or (projDanger and U.GetHealthPct(bot) < 0.70)) then
            bot:Action_UseAbility(spin)
            return true
        end
        local rage = castReady(bot, "life_stealer_rage")
        if rage then
            bot:Action_UseAbility(rage)
            return true
        end
        local darkPact = castReady(bot, "slark_dark_pact")
        if darkPact and (selfMad or U.HasDispellableDebuff(bot)) then
            bot:Action_UseAbility(darkPact)
            return true
        end
    end

    return false
end

--------------------------------------------------------------------------------
-- PART B: CROSS-HERO SYNERGISTIC COMBOS
--------------------------------------------------------------------------------
local function tryGrimstrokeSoulbindSynergy(bot, enemies)
    local bLoc = bot:GetLocation()
    local team = bot:GetTeam()

    -- 1. Grimstroke casts Soulbind on 2 clustered enemies and broadcasts to team!
    if bot:GetUnitName() == "npc_dota_hero_grimstroke" then
        local sb = castReady(bot, "grimstroke_soul_chain")
        if sb and #enemies >= 2 then
            local cr = (sb:GetCastRange() or 700) + 50
            for i = 1, #enemies do
                local e1 = enemies[i]
                if U.IsValidEnemy(e1) and U.IsRealHero(e1) and U.Dist2D(bLoc, e1:GetLocation()) <= cr then
                    for j = 1, #enemies do
                        if i ~= j and U.IsValidEnemy(enemies[j])
                            and U.Dist2D(e1:GetLocation(), enemies[j]:GetLocation()) <= 540 then
                            bot:Action_UseAbilityOnEntity(sb, e1)
                            CC.RegisterSoulbind(bot, e1, 6.0)
                            return true
                        end
                    end
                end
            end
        end
        return false
    end

    -- 2. Allies with huge single-target ultimates/disables immediately capitalize on Soulbind (2-for-1!)
    local sbTarget = CC.GetActiveSoulbind(team, bot, 1100)
    if not sbTarget or U.IsInvulnerableOrProtected(sbTarget) or sbTarget:IsMagicImmune() then
        return false
    end
    local dist = U.Dist2D(bLoc, sbTarget:GetLocation())

    local doubleCastSpells = {
        { name = "doom_bringer_doom",       range = 550, stun = 0 },
        { name = "lion_finger_of_death",    range = 900, stun = 0 },
        { name = "lina_laguna_blade",       range = 600, stun = 0 },
        { name = "necrolyte_reapers_scythe",range = 600, stun = 1.5 },
        { name = "lich_chain_frost",        range = 750, stun = 0 },
        { name = "bane_fiends_grip",        range = 625, stun = 4.5 },
        { name = "lion_voodoo",             range = 575, stun = 2.8 },
        { name = "shadow_shaman_voodoo",    range = 550, stun = 2.8 },
        { name = "pugna_decrepify",         range = 700, stun = 0 },
    }
    for i = 1, #doubleCastSpells do
        local sp = doubleCastSpells[i]
        local ab = castReady(bot, sp.name)
        if ab and dist <= ((ab:GetCastRange() or sp.range) + 50) then
            bot:Action_UseAbilityOnEntity(ab, sbTarget)
            if sp.stun > 0 then
                CC.RegisterDisable(bot, sbTarget, "stun", sp.stun, 0.2)
            end
            return true
        end
    end
    return false
end

local function tryDuelSynergy(bot, enemies)
    local duelTarget = CC.GetActiveDuel(bot:GetTeam(), bot, 1500)
    if not duelTarget or U.IsInvulnerableOrProtected(duelTarget) then return false end

    local bLoc = bot:GetLocation()
    local dLoc = duelTarget:GetLocation()
    local dist = U.Dist2D(bLoc, dLoc)

    -- Skywrath Ancient Seal + Mystic Flare onto Duel target!
    local flare = castReady(bot, "skywrath_mage_mystic_flare")
    if flare and dist <= 1200 and not duelTarget:IsMagicImmune() then
        local seal = castReady(bot, "skywrath_mage_ancient_seal")
        if seal and dist <= 750 then
            bot:Action_UseAbilityOnEntity(seal, duelTarget)
            bot:ActionQueue_UseAbilityOnLocation(flare, dLoc)
        else
            bot:Action_UseAbilityOnLocation(flare, dLoc)
        end
        return true
    end

    -- Invoker Sun Strike (global pure damage into Duel!)
    local ss = castReady(bot, "invoker_sun_strike")
    if ss then
        bot:Action_UseAbilityOnLocation(ss, dLoc)
        return true
    end

    -- Snapfire Mortimer Kisses into Duel!
    local kisses = castReady(bot, "snapfire_mortimer_kisses")
    if kisses and dist >= 600 and dist <= 2600 then
        bot:Action_UseAbilityOnLocation(kisses, dLoc)
        return true
    end

    -- Zeus Lightning Bolt / Thundergod's Wrath
    local bolt = castReady(bot, "zuus_lightning_bolt")
    if bolt and dist <= 850 and not duelTarget:IsMagicImmune() then
        bot:Action_UseAbilityOnEntity(bolt, duelTarget)
        return true
    end

    -- Lion Finger / Lina Laguna onto Duel target
    local finger = castReady(bot, "lion_finger_of_death")
    if finger and dist <= 900 and not duelTarget:IsMagicImmune() then
        bot:Action_UseAbilityOnEntity(finger, duelTarget)
        return true
    end
    local laguna = castReady(bot, "lina_laguna_blade")
    if laguna and dist <= 650 and not duelTarget:IsMagicImmune() then
        bot:Action_UseAbilityOnEntity(laguna, duelTarget)
        return true
    end

    return false
end

local function tryCrossHeroWakeUpAndSetupFollowUp(bot, enemies)
    local bLoc = bot:GetLocation()
    local team = bot:GetTeam()

    -- 1. Cross-Hero Banish / Cyclone / Nightmare Frame-1 Wake-Ups (Kunkka, Mirana, Pudge, AA)
    local torrent = castReady(bot, "kunkka_torrent")
    local ship    = castReady(bot, "kunkka_ghostship")
    local arrow   = castReady(bot, "mirana_arrow")
    local hook    = castReady(bot, "pudge_meat_hook")
    local coldFeet = castReady(bot, "ancient_apparition_cold_feet")

    if torrent or arrow or hook or coldFeet then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) then
                local dist = U.Dist2D(bLoc, e:GetLocation())
                if torrent and dist <= 1450 then
                    local ok, wLoc = CC.ShouldCastOnWakeUp(bot, e, 1.65)
                    if ok then
                        bot:Action_UseAbilityOnLocation(torrent, wLoc)
                        if ship and dist <= 1000 then
                            bot:ActionQueue_UseAbilityOnLocation(ship, wLoc)
                        end
                        CC.RegisterDisable(bot, e, "stun", 1.6, 1.65)
                        return true
                    end
                end
                if arrow and dist >= 350 and dist <= 1500 then
                    local delay = 0.35 + (dist / 950.0)
                    local ok, wLoc = CC.ShouldCastOnWakeUp(bot, e, delay)
                    if ok then
                        bot:Action_UseAbilityOnLocation(arrow, wLoc)
                        CC.RegisterDisable(bot, e, "stun", 3.5, delay)
                        return true
                    end
                end
                if hook and dist >= 250 and dist <= 1250 then
                    local delay = 0.25 + (dist / 1450.0)
                    local ok, wLoc = CC.ShouldCastOnWakeUp(bot, e, delay)
                    if ok then
                        bot:Action_UseAbilityOnLocation(hook, wLoc)
                        return true
                    end
                end
                if coldFeet and dist <= 900 then
                    local ok = CC.ShouldCastOnWakeUp(bot, e, 0.25)
                    if ok then
                        bot:Action_UseAbilityOnEntity(coldFeet, e)
                        return true
                    end
                end
            end
        end
    end

    -- 2. Chrono / RP / Black Hole / Arena / Bex Howling Mass AoE Ultimate Follow-Up
    local init = CC.GetActiveTeamInitiation(team, bLoc, 1600)
    if not init then
        -- Also detect live Chronosphere on enemies even if Void cast via native BotLib!
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and e:HasModifier("modifier_faceless_void_chronosphere_freeze") then
                init = { tag = "chrono", loc = e:GetLocation(), radius = 450 }
                break
            end
        end
    end

    if init then
        local dist = U.Dist2D(bLoc, init.loc)
        local chainFrost = castReady(bot, "lich_chain_frost")
        if chainFrost and dist <= 850 then
            for i = 1, #enemies do
                if U.IsValidEnemy(enemies[i]) and U.Dist2D(enemies[i]:GetLocation(), init.loc) <= 500 then
                    bot:Action_UseAbilityOnEntity(chainFrost, enemies[i])
                    return true
                end
            end
        end
        local kisses = castReady(bot, "snapfire_mortimer_kisses")
        if kisses and dist >= 600 and dist <= 2600 then
            bot:Action_UseAbilityOnLocation(kisses, init.loc)
            return true
        end
        local supernova = castReady(bot, "phoenix_supernova")
        if supernova and dist <= 800 then
            bot:Action_UseAbility(supernova)
            return true
        end
        local wrath = castReady(bot, "zuus_thundergods_wrath")
        if wrath and #enemies >= 2 then
            bot:Action_UseAbility(wrath)
            return true
        end
    end

    return false
end

--------------------------------------------------------------------------------
-- Public Entrypoint (Called by hero_combos.lua before per-hero overrides)
--------------------------------------------------------------------------------
function SC.Think(bot, enemies)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false end
    if not enemies or #enemies == 0 then return false end

    local allies = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    -- Always include self in allies list for self-saves / Lotus / Force Staff
    local hasSelf = false
    for i = 1, #allies do
        if allies[i] == bot then hasSelf = true; break end
    end
    if not hasSelf then table.insert(allies, bot) end

    -- Part A: Reactive Counter-Combos (interrupts, executes, ally saves, anti-dive, dispels)
    if tryBkbPiercingInterrupt(bot, enemies) then return true end
    if tryAxeAntiSaveExecute(bot, enemies) then return true end
    if tryProactiveAllySaves(bot, allies, enemies) then return true end
    if tryAntiDiveAndCounters(bot, allies, enemies) then return true end

    -- Part B: Cross-Hero Synergistic Combos (Soulbind, Duel, Wake-Ups, Team Setup Sync)
    if tryGrimstrokeSoulbindSynergy(bot, enemies) then return true end
    if tryDuelSynergy(bot, enemies) then return true end
    if tryCrossHeroWakeUpAndSetupFollowUp(bot, enemies) then return true end

    return false
end

return SC
