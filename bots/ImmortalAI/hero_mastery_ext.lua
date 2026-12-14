--------------------------------------------------------------------------------
-- ImmortalAI: Extended Signature Hero Mastery (+15 Heroes -> 21 Mastered Total)
--
-- Detailed pro mechanics & game-condition itemization across all 5 roles:
--   Pos 1 (3): Faceless Void, Phantom Assassin, Morphling
--   Pos 2 (3): Storm Spirit, Queen of Pain, Invoker
--   Pos 3 (3): Tidehunter, Legion Commander, Slardar
--   Pos 4 (3): Earthshaker, Lion, Rubick
--   Pos 5 (3): Dazzle, Shadow Shaman, Winter Wyvern
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")

local HME = {}

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

HME.MASTERED_HEROES = {
    npc_dota_hero_faceless_void    = { role = 1, label = "Faceless Void" },
    npc_dota_hero_phantom_assassin = { role = 1, label = "Phantom Assassin" },
    npc_dota_hero_morphling        = { role = 1, label = "Morphling" },
    npc_dota_hero_storm_spirit     = { role = 2, label = "Storm Spirit" },
    npc_dota_hero_queenofpain      = { role = 2, label = "Queen of Pain" },
    npc_dota_hero_invoker          = { role = 2, label = "Invoker" },
    npc_dota_hero_tidehunter       = { role = 3, label = "Tidehunter" },
    npc_dota_hero_legion_commander = { role = 3, label = "Legion Commander" },
    npc_dota_hero_slardar          = { role = 3, label = "Slardar" },
    npc_dota_hero_earthshaker      = { role = 4, label = "Earthshaker" },
    npc_dota_hero_lion             = { role = 4, label = "Lion" },
    npc_dota_hero_rubick           = { role = 4, label = "Rubick" },
    npc_dota_hero_dazzle           = { role = 5, label = "Dazzle" },
    npc_dota_hero_shadow_shaman    = { role = 5, label = "Shadow Shaman" },
    npc_dota_hero_winter_wyvern    = { role = 5, label = "Winter Wyvern" },
}

local HEAVY_MAGIC_ENEMIES = setOf({
    "npc_dota_hero_zuus", "npc_dota_hero_lina", "npc_dota_hero_leshrac",
    "npc_dota_hero_invoker", "npc_dota_hero_skywrath_mage", "npc_dota_hero_necrolyte",
    "npc_dota_hero_pugna", "npc_dota_hero_puck", "npc_dota_hero_queenofpain",
    "npc_dota_hero_sand_king", "npc_dota_hero_earthshaker", "npc_dota_hero_jakiro",
    "npc_dota_hero_death_prophet", "npc_dota_hero_storm_spirit", "npc_dota_hero_bex",
})

local ILLUSION_ZOO_ENEMIES = setOf({
    "npc_dota_hero_phantom_lancer", "npc_dota_hero_naga_siren", "npc_dota_hero_chaos_knight",
    "npc_dota_hero_terrorblade", "npc_dota_hero_furion", "npc_dota_hero_broodmother",
    "npc_dota_hero_lycan", "npc_dota_hero_meepo", "npc_dota_hero_chen",
})

local SILENCE_CATCH_ENEMIES = setOf({
    "npc_dota_hero_silencer", "npc_dota_hero_skywrath_mage", "npc_dota_hero_riki",
    "npc_dota_hero_night_stalker", "npc_dota_hero_death_prophet", "npc_dota_hero_drow_ranger",
    "npc_dota_hero_puck", "npc_dota_hero_doom_bringer", "npc_dota_hero_storm_spirit",
    "npc_dota_hero_queenofpain", "npc_dota_hero_clinkz", "npc_dota_hero_bex",
})

local PHYS_CARRIES = setOf({
    "npc_dota_hero_sniper", "npc_dota_hero_drow_ranger", "npc_dota_hero_medusa",
    "npc_dota_hero_muerta", "npc_dota_hero_templar_assassin", "npc_dota_hero_luna",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_ursa", "npc_dota_hero_troll_warlord",
    "npc_dota_hero_sven", "npc_dota_hero_terrorblade", "npc_dota_hero_juggernaut",
    "npc_dota_hero_slark", "npc_dota_hero_clinkz", "npc_dota_hero_windrunner",
    "npc_dota_hero_faceless_void", "npc_dota_hero_huskar", "npc_dota_hero_weaver",
})

local JUMP_ASSASSINS = setOf({
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_riki", "npc_dota_hero_storm_spirit",
    "npc_dota_hero_spectre", "npc_dota_hero_slark", "npc_dota_hero_void_spirit",
    "npc_dota_hero_nyx_assassin", "npc_dota_hero_clinkz", "npc_dota_hero_axe",
    "npc_dota_hero_night_stalker", "npc_dota_hero_faceless_void", "npc_dota_hero_marci",
})

local HEAL_HEROES = setOf({
    "npc_dota_hero_huskar", "npc_dota_hero_alchemist", "npc_dota_hero_morphling",
    "npc_dota_hero_necrolyte", "npc_dota_hero_oracle", "npc_dota_hero_dazzle",
    "npc_dota_hero_abaddon", "npc_dota_hero_death_prophet", "npc_dota_hero_shredder",
    "npc_dota_hero_bex",
})

local HIGH_STEAL_HEROES = setOf({
    "npc_dota_hero_enigma", "npc_dota_hero_tidehunter", "npc_dota_hero_magnataur",
    "npc_dota_hero_earthshaker", "npc_dota_hero_faceless_void", "npc_dota_hero_mars",
    "npc_dota_hero_bane", "npc_dota_hero_warlock", "npc_dota_hero_pudge",
    "npc_dota_hero_jakiro", "npc_dota_hero_lion", "npc_dota_hero_shadow_shaman",
    "npc_dota_hero_lina", "npc_dota_hero_winter_wyvern", "npc_dota_hero_doom_bringer",
    "npc_dota_hero_sand_king", "npc_dota_hero_bex",
})

local INVIS_HEROES = setOf({
    "npc_dota_hero_riki", "npc_dota_hero_clinkz", "npc_dota_hero_nyx_assassin",
    "npc_dota_hero_bounty_hunter", "npc_dota_hero_mirana", "npc_dota_hero_weaver",
    "npc_dota_hero_sand_king", "npc_dota_hero_invoker",
})

local SAVE_HEROES = setOf({
    "npc_dota_hero_oracle", "npc_dota_hero_dazzle", "npc_dota_hero_obsidian_destroyer",
    "npc_dota_hero_shadow_demon", "npc_dota_hero_winter_wyvern", "npc_dota_hero_omniknight",
    "npc_dota_hero_abaddon", "npc_dota_hero_pugna", "npc_dota_hero_necrolyte",
})

local extMem = {}

function HME.ResetForTest()
    extMem = {}
end

local function getMem(bot)
    local k = (bot.GetPlayerID and tostring(bot:GetPlayerID())) or (bot:GetUnitName() or "b")
    local m = extMem[k]
    if not m then
        m = { hpHist = {}, lastEchoAt = -999, lastHexTarget = nil, lastHexAt = -999, lastTornadoAt = -999, lastTornadoLoc = nil }
        extMem[k] = m
    end
    return m
end

local function getReadyAbility(bot, name)
    if not bot or not bot.GetAbilityByName then return nil end
    local ab = bot:GetAbilityByName(name)
    if ab and (not ab.GetLevel or ab:GetLevel() > 0) and ab.IsFullyCastable and ab:IsFullyCastable() then
        return ab
    end
    return nil
end

local function hasIncomingWindup(team, loc, radius)
    if not EI or not EI.GetThreatAt then return false end
    local th = EI.GetThreatAt(team, loc, radius or 1000)
    return th ~= nil and (th.windingUpDisables or 0) >= 1
end

local function hasLinkensReady(unit)
    if not unit then return false end
    if unit.HasModifier and unit:HasModifier("modifier_item_sphere_target") then return true end
    if unit.FindItemSlot then
        local sl = unit:FindItemSlot("item_sphere")
        if sl and sl >= 0 and sl <= 5 then
            local it = unit:GetItemInSlot(sl)
            if it and it.IsFullyCastable and it:IsFullyCastable() then return true end
        end
    end
    return false
end

local function findBestCluster(units, radius, maxRange, origin)
    local bestLoc, bestCnt, bestList = nil, 0, {}
    for i = 1, #units do
        local u = units[i]
        if U.IsValidEnemy(u) and U.IsRealHero(u) then
            local loc = u:GetLocation()
            if (not origin) or U.Dist2D(origin, loc) <= maxRange then
                local sx, sy, cnt, members = 0, 0, 0, {}
                for j = 1, #units do
                    local v = units[j]
                    if U.IsValidEnemy(v) and U.IsRealHero(v) and U.Dist2D(loc, v:GetLocation()) <= radius then
                        local vl = v:GetLocation()
                        sx, sy, cnt = sx + vl.x, sy + vl.y, cnt + 1
                        table.insert(members, v)
                    end
                end
                if cnt > bestCnt then
                    bestCnt = cnt
                    bestLoc = Vector(sx / cnt, sy / cnt, loc.z or 128)
                    bestList = members
                end
            end
        end
    end
    return bestLoc, bestCnt, bestList
end

--------------------------------------------------------------------------------
-- PART 1: Game-Condition Itemization for All 15 Extended Mastered Heroes
--------------------------------------------------------------------------------
function HME.EvaluateMasteryItems(bot, posRole, enemyHeroes, itemCounts)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return {} end
    local name = bot:GetUnitName() or ""
    if not HME.MASTERED_HEROES[name] then return {} end

    local team = bot:GetTeam()
    local st = MS.GetState(team)
    local posture = (st and st.posture) or "EVEN"
    local now = getNow()

    enemyHeroes = enemyHeroes or {}
    itemCounts  = itemCounts  or {}

    local function countSet(s)
        local n = 0
        for h, _ in pairs(enemyHeroes) do if s[h] then n = n + 1 end end
        return n
    end

    local nMagic    = countSet(HEAVY_MAGIC_ENEMIES)
    local nIllusion = countSet(ILLUSION_ZOO_ENEMIES)
    local nSilence  = countSet(SILENCE_CATCH_ENEMIES) + (itemCounts["item_orchid"] or 0) + (itemCounts["item_bloodthorn"] or 0)
    local nPhys     = countSet(PHYS_CARRIES)
    local nJump     = countSet(JUMP_ASSASSINS)
    local nHeal     = countSet(HEAL_HEROES)
    local nSave     = countSet(SAVE_HEROES) + (itemCounts["item_ghost"] or 0) + (itemCounts["item_glimmer_cape"] or 0) + (itemCounts["item_aeon_disk"] or 0)
    local hasSingleLock = enemyHeroes["npc_dota_hero_doom_bringer"] or enemyHeroes["npc_dota_hero_legion_commander"]
        or enemyHeroes["npc_dota_hero_beastmaster"] or enemyHeroes["npc_dota_hero_bane"]

    local recs = {}
    local function add(item, priority, reason)
        table.insert(recs, { item = item, priority = priority, reason = reason })
    end

    -- 1. FACELESS VOID (Pos 1)
    if name == "npc_dota_hero_faceless_void" then
        add("item_mjollnir", 97, "void_mjollnir_chrono_attack_speed")
        add("item_black_king_bar", 96, "void_bkb_uninterruptible_chrono")
        if nSilence >= 1 then add("item_manta", 94, "void_manta_dispel_silence") end
        if nHeal >= 1 or posture == "BEHIND" then add("item_skadi", 91, "void_skadi_stats_antiheal") end
        if nSave >= 1 then add("item_nullifier", 92, "void_nullifier_vs_chrono_saves") end
        if now >= 1600 then add("item_refresher", 93, "void_refresher_double_chrono") end

    -- 2. PHANTOM ASSASSIN (Pos 1)
    elseif name == "npc_dota_hero_phantom_assassin" then
        if nIllusion >= 1 or posture ~= "BEHIND" then
            add("item_bfury", 98, "pa_bfury_farm_cleave_core")
        else
            add("item_desolator", 98, "pa_deso_fast_tempo_from_behind")
        end
        add("item_black_king_bar", 97, "pa_bkb_mandatory_teamfight")
        if nSave >= 1 then add("item_nullifier", 95, "pa_nullifier_vs_ghost_glimmer") end
        if posture == "DOMINATING" then add("item_desolator", 93, "pa_deso_crit_burst") end
        add("item_abyssal_blade", 90, "pa_abyssal_bkb_pierce_lock")

    -- 3. MORPHLING (Pos 1)
    elseif name == "npc_dota_hero_morphling" then
        if nSilence >= 1 then add("item_manta", 98, "morph_manta_dispel_silence_to_shift") end
        if hasSingleLock then add("item_sphere", 97, "morph_linkens_prevent_instant_lock") end
        add("item_black_king_bar", 95, "morph_bkb_safe_agility_burst")
        if nHeal >= 1 or nPhys >= 2 then add("item_skadi", 93, "morph_skadi_all_stats") end
        add("item_butterfly", 91, "morph_butterfly_agi_evasion")

    -- 4. STORM SPIRIT (Pos 2)
    elseif name == "npc_dota_hero_storm_spirit" then
        if nSilence >= 1 or nMagic >= 2 then
            add("item_black_king_bar", 97, "storm_bkb_survive_silence_lock")
        end
        if hasSingleLock then add("item_sphere", 96, "storm_linkens_vs_instant_lock") end
        if posture == "DOMINATING" or nSilence == 0 then
            add("item_orchid", 95, "storm_orchid_pickoff_snowball")
        end
        add("item_kaya_and_sange", 94, "storm_kns_mana_regen_status_res")
        if nHeal >= 1 or nPhys >= 2 then add("item_shivas_guard", 91, "storm_shivas_flying_vision_armor") end
        if now >= 1500 then add("item_sheepstick", 92, "storm_hex_zip_pickoff") end

    -- 5. QUEEN OF PAIN (Pos 2)
    elseif name == "npc_dota_hero_queenofpain" then
        if nSilence >= 1 then
            add("item_cyclone", 97, "qop_euls_dispel_silence_to_blink")
            add("item_black_king_bar", 95, "qop_bkb_teamfight_safety")
        else
            add("item_orchid", 95, "qop_orchid_tempo_pickoff")
        end
        add("item_kaya_and_sange", 94, "qop_kns_spell_amp_tank")
        if nPhys >= 2 or nHeal >= 1 then add("item_shivas_guard", 93, "qop_shivas_blink_scream_armor") end
        if posture == "DOMINATING" then add("item_ultimate_scepter", 91, "qop_aghs_aoe_shadow_strike") end

    -- 6. INVOKER (Pos 2)
    elseif name == "npc_dota_hero_invoker" then
        if nHeal >= 1 or posture ~= "BEHIND" then
            add("item_spirit_vessel", 96, "invoker_vessel_cold_snap_proc")
        end
        add("item_black_king_bar", 95, "invoker_bkb_uninterrupted_combos")
        if nSilence >= 1 or nJump >= 2 then add("item_cyclone", 94, "invoker_euls_defensive_setup") end
        if posture == "DOMINATING" then add("item_ultimate_scepter", 93, "invoker_aghs_cataclysm_combo") end
        add("item_sheepstick", 92, "invoker_hex_instant_combo_lock")
        if now >= 1650 then add("item_refresher", 91, "invoker_refresher_double_combo") end

    -- 7. TIDEHUNTER (Pos 3)
    elseif name == "npc_dota_hero_tidehunter" then
        add("item_blink", 98, "tide_blink_ravage_initiation")
        if nMagic >= 2 then add("item_pipe", 97, "tide_pipe_vs_heavy_magic")
        elseif nPhys >= 2 or nIllusion >= 1 then add("item_crimson_guard", 96, "tide_crimson_vs_phys_swarm") end
        add("item_shivas_guard", 94, "tide_shivas_armor_antiheal")
        if now >= 1500 then add("item_refresher", 95, "tide_refresher_double_ravage") end

    -- 8. LEGION COMMANDER (Pos 3)
    elseif name == "npc_dota_hero_legion_commander" then
        add("item_blade_mail", 99, "lc_blademail_duel_core")
        add("item_blink", 98, "lc_blink_duel_core")
        add("item_black_king_bar", 96, "lc_bkb_prevent_duel_disruption")
        if nSave >= 1 then add("item_nullifier", 93, "lc_nullifier_purge_duel_saves") end
        if nPhys >= 2 then add("item_heavens_halberd", 92, "lc_halberd_break_linkens_and_disarm") end
        if now >= 1500 then add("item_ultimate_scepter", 91, "lc_aghs_debuff_immune_duel") end

    -- 9. SLARDAR (Pos 3)
    elseif name == "npc_dota_hero_slardar" then
        add("item_blink", 99, "slardar_blink_crush_core")
        add("item_black_king_bar", 97, "slardar_bkb_frontline_bash")
        if nMagic >= 2 then add("item_pipe", 93, "slardar_pipe_vs_magic")
        elseif posture == "DOMINATING" then add("item_harpoon", 94, "slardar_harpoon_stick_and_bash") end
        add("item_ultimate_scepter", 92, "slardar_aghs_puddle_armor_regen")
        add("item_assault", 91, "slardar_ac_minus_armor_synergy")

    -- 10. EARTHSHAKER (Pos 4)
    elseif name == "npc_dota_hero_earthshaker" then
        add("item_blink", 99, "es_blink_echo_slam_mandatory")
        if nSilence >= 1 or nJump >= 2 then add("item_cyclone", 94, "es_euls_survive_and_reblink") end
        if nMagic >= 2 or posture == "DOMINATING" then add("item_black_king_bar", 93, "es_bkb_clean_echo_chain") end
        add("item_force_staff", 92, "es_force_mobility_save")
        add("item_ultimate_scepter", 91, "es_aghs_totem_leap_mobility")
        if now >= 1650 then add("item_refresher", 94, "es_refresher_double_echo") end

    -- 11. LION (Pos 4)
    elseif name == "npc_dota_hero_lion" then
        add("item_blink", 98, "lion_blink_instant_hex_initiation")
        add("item_aether_lens", 95, "lion_aether_long_range_hex_spike")
        if nJump >= 1 or posture == "BEHIND" then
            add("item_glimmer_cape", 96, "lion_glimmer_survive_and_save")
        else
            add("item_force_staff", 93, "lion_force_positioning")
        end
        if now >= 1500 and posture == "DOMINATING" then add("item_ultimate_scepter", 91, "lion_aghs_aoe_finger") end

    -- 12. RUBICK (Pos 4)
    elseif name == "npc_dota_hero_rubick" then
        add("item_aether_lens", 98, "rubick_aether_long_range_lift_steal")
        add("item_blink", 97, "rubick_blink_stolen_ult_initiate")
        if nJump >= 1 or posture == "BEHIND" then
            add("item_glimmer_cape", 95, "rubick_glimmer_survive_backline")
        end
        add("item_force_staff", 93, "rubick_force_save")
        if now >= 1350 then add("item_ultimate_scepter", 94, "rubick_aghs_dual_stolen_spells") end

    -- 13. DAZZLE (Pos 5)
    elseif name == "npc_dota_hero_dazzle" then
        if nJump >= 1 or posture == "BEHIND" then
            add("item_glimmer_cape", 98, "dazzle_glimmer_stay_alive_for_grave")
            add("item_aeon_disk", 95, "dazzle_aeon_never_die_before_grave")
        else
            add("item_holy_locket", 96, "dazzle_locket_heal_amp_grave_save")
            add("item_glimmer_cape", 95, "dazzle_glimmer_save")
        end
        add("item_force_staff", 94, "dazzle_force_reposition_graved_ally")
        add("item_guardian_greaves", 92, "dazzle_greaves_aoe_dispel_heal")

    -- 14. SHADOW SHAMAN (Pos 5)
    elseif name == "npc_dota_hero_shadow_shaman" then
        add("item_blink", 98, "shaman_blink_instant_hex_shackles")
        add("item_aether_lens", 96, "shaman_aether_safe_shackles_range")
        add("item_glimmer_cape", 95, "shaman_glimmer_during_shackles_channel")
        if nJump >= 1 or posture == "BEHIND" then add("item_force_staff", 93, "shaman_force_escape") end
        if now >= 1500 then add("item_ultimate_scepter", 92, "shaman_aghs_split_serpent_wards") end

    -- 15. WINTER WYVERN (Pos 5)
    elseif name == "npc_dota_hero_winter_wyvern" then
        add("item_glimmer_cape", 97, "ww_glimmer_protect_cold_embrace_from_magic")
        add("item_aether_lens", 96, "ww_aether_safe_curse_embrace_range")
        add("item_force_staff", 94, "ww_force_kite_and_save")
        if hasSingleLock or nSilence >= 1 then add("item_lotus_orb", 93, "ww_lotus_dispel_and_reflect") end
        if nPhys >= 2 then add("item_solar_crest", 91, "ww_solar_armor_and_barrier") end
    end

    return recs
end

--------------------------------------------------------------------------------
-- PART 2: Pro-Level Mechanics for All 15 Extended Mastered Heroes
--------------------------------------------------------------------------------

-- 1. FACELESS VOID: 2s Burst-Undo Time Walk + Anti-Grief Chronosphere (avoids melee allies!) + BKB-before-Chrono
local function executeFacelessVoid(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hp = bot:GetHealth() or 1
    local maxHp = math.max(1, bot:GetMaxHealth() or 1)
    local hpPct = hp / maxHp
    local now = getNow()
    local mem = getMem(bot)

    -- Track 2-second HP history for true Time Walk burst-undo!
    table.insert(mem.hpHist, { t = now, hp = hp })
    while #mem.hpHist > 1 and (now - mem.hpHist[1].t) > 2.0 do
        table.remove(mem.hpHist, 1)
    end
    local hp2sAgo = mem.hpHist[1] and mem.hpHist[1].hp or hp
    local burstTaken = hp2sAgo - hp

    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}
    local twalk   = getReadyAbility(bot, "faceless_void_time_walk")
    local dilate  = getReadyAbility(bot, "faceless_void_time_dilation")
    local chrono  = getReadyAbility(bot, "faceless_void_chronosphere")
    local bkb     = U.FindActiveItem(bot, "item_black_king_bar")

    -- A. Clutch Burst-Undo Time Walk (undo >= 28% max HP burst taken in last 2s or escape lethal!)
    if twalk and #enemies >= 1 and (burstTaken >= maxHp * 0.28 or hpPct < 0.35) then
        local safeLoc = U.PointTowards(bLoc, U.GetTeamFountain(team), 650)
        bot:Action_UseAbilityOnLocation(twalk, safeLoc)
        return true, "void_time_walk_burst_undo"
    end

    -- B. Anti-Grief Chronosphere: finds best enemy cluster while MINIMIZING trapped melee allies!
    if chrono and #enemies >= 1 and hpPct >= 0.45 then
        local bestLoc, bestScore = nil, -9999
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and U.Dist2D(bLoc, e:GetLocation()) <= 850 then
                local eLoc = e:GetLocation()
                -- Test slightly offset centers to exclude melee allies from the 450u Chrono dome!
                local offsets = { {0,0}, {140,0}, {-140,0}, {0,140}, {0,-140} }
                for oi = 1, #offsets do
                    local cLoc = Vector(eLoc.x + offsets[oi][1], eLoc.y + offsets[oi][2], eLoc.z or 128)
                    if U.Dist2D(bLoc, cLoc) <= 650 then
                        local eCnt, trappedMeleeAllies = 0, 0
                        for j = 1, #enemies do
                            if U.IsValidEnemy(enemies[j]) and U.IsRealHero(enemies[j]) and U.Dist2D(cLoc, enemies[j]:GetLocation()) <= 430 then
                                eCnt = eCnt + 1
                            end
                        end
                        for j = 1, #allies do
                            local a = allies[j]
                            if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a)
                            and ((a.GetAttackRange and a:GetAttackRange()) or 150) < 350
                            and U.Dist2D(cLoc, a:GetLocation()) <= 440 then
                                trappedMeleeAllies = trappedMeleeAllies + 1
                            end
                        end
                        if eCnt >= 2 or (eCnt == 1 and U.GetHealthPct(e) < 0.65 and #enemies <= 2) then
                            local sc = eCnt * 60 - trappedMeleeAllies * 85
                            if sc > bestScore then bestScore = sc; bestLoc = cLoc end
                        end
                    end
                end
            end
        end
        if bestLoc and bestScore >= 40 then
            local th = EI.GetThreatAt(team, bestLoc, 950)
            if bkb and th and th.readyDisables >= 1 and not bot:HasModifier("modifier_black_king_bar_immune") then
                bot:Action_UseAbility(bkb)
                return true, "void_bkb_before_chrono"
            end
            bot:Action_UseAbilityOnLocation(chrono, bestLoc)
            CC.RegisterDisable(bot, enemies[1], "stun", 4.0, 0.35)
            return true, "void_antigrief_chronosphere"
        end
    end

    -- C. Time Dilation onto >=2 enemies in fight
    if dilate and #enemies >= 2 then
        local inRad = 0
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 750 then inRad = inRad + 1 end
        end
        if inRad >= 2 then
            bot:Action_UseAbility(dilate)
            return true, "void_time_dilation_aoe"
        end
    end
    return false, nil
end

-- 2. PHANTOM ASSASSIN: Blur Pre-Engage + BKB-Before-Strike + Dagger->Phantom Strike Burst
local function executePhantomAssassin(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}

    local dagger = getReadyAbility(bot, "phantom_assassin_stifling_dagger")
    local strike = getReadyAbility(bot, "phantom_assassin_phantom_strike")
    local blur   = getReadyAbility(bot, "phantom_assassin_blur")
    local bkb    = U.FindActiveItem(bot, "item_black_king_bar")

    -- A. Blur Stealth Farm/Approach when no enemy hero within 700u
    if blur and not bot:HasModifier("modifier_phantom_assassin_blur_active") then
        local closeE = false
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 700 then closeE = true break end
        end
        if (not closeE) and (#enemies >= 1 or hpPct < 0.70) then
            bot:Action_UseAbility(blur)
            return true, "pa_blur_stealth_approach"
        end
    end

    -- B. Dagger -> BKB (if disables ready) -> Phantom Strike onto priority squishy backliner!
    if #enemies >= 1 and hpPct >= 0.45 then
        local bestT, bestSc = nil, -9999
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 1050 then
                local sc = (1.0 - U.GetHealthPct(e)) * 80 + (1600 - math.min(1600, e:GetHealth() or 1200)) * 0.05
                if sc > bestSc then bestSc = sc; bestT = e end
            end
        end
        if bestT then
            local d = U.Dist2D(bLoc, bestT:GetLocation())
            if dagger and d <= 1000 then
                bot:Action_UseAbilityOnEntity(dagger, bestT)
                return true, "pa_dagger_before_strike"
            end
            if strike and d <= 980 and (#allies >= #enemies or U.GetHealthPct(bestT) < 0.50) then
                local th = EI.GetThreatAt(team, bestT:GetLocation(), 850)
                if bkb and th and th.readyDisables >= 1 and not bot:HasModifier("modifier_black_king_bar_immune") then
                    bot:Action_UseAbility(bkb)
                    return true, "pa_bkb_before_phantom_strike"
                end
                bot:Action_UseAbilityOnEntity(strike, bestT)
                return true, "pa_phantom_strike_assassinate"
            end
        end
    end
    return false, nil
end

-- 3. MORPHLING: Clutch Attribute Shift (STR save vs AGI DPS!) + Waveform Dodge + Adaptive Strike
local function executeMorphling(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
    local wave    = getReadyAbility(bot, "morphling_waveform")
    local agiStk  = getReadyAbility(bot, "morphling_adaptive_strike_agi")
    local strStk  = getReadyAbility(bot, "morphling_adaptive_strike_str")
    local morphStr = bot.GetAbilityByName and bot:GetAbilityByName("morphling_morph_str") or nil
    local morphAgi = bot.GetAbilityByName and bot:GetAbilityByName("morphling_morph_agi") or nil

    -- A. Clutch STR Attribute Shift when low HP, stunned-risk, or incoming projectile/windup!
    if morphStr and (not morphStr.GetLevel or morphStr:GetLevel() > 0) and morphStr.GetToggleState then
        local strOn = morphStr:GetToggleState()
        local danger = #enemies >= 1 and (hpPct < 0.45 or U.GetIncomingProjectileDanger(bot) or hasIncomingWindup(team, bLoc, 900))
        if danger and not strOn then
            bot:Action_UseAbility(morphStr)
            return true, "morph_clutch_shift_str_on"
        elseif (not danger) and strOn and hpPct > 0.72 then
            bot:Action_UseAbility(morphStr)
            return true, "morph_shift_str_off"
        end
    end
    -- Turn off AGI shift immediately if taking danger!
    if morphAgi and (not morphAgi.GetLevel or morphAgi:GetLevel() > 0) and morphAgi.GetToggleState then
        if morphAgi:GetToggleState() and #enemies >= 1 and hpPct < 0.60 then
            bot:Action_UseAbility(morphAgi)
            return true, "morph_cancel_agi_shift_danger"
        end
    end

    -- B. Waveform Projectile Dodge / Emergency Escape
    if wave and #enemies >= 1 and (U.GetIncomingProjectileDanger(bot) or hpPct < 0.32) then
        bot:Action_UseAbilityOnLocation(wave, U.PointTowards(bLoc, U.GetTeamFountain(team), 950))
        return true, "morph_waveform_dodge_escape"
    end

    -- C. Adaptive Strike AGI Kill-Secure / STR Channel Interrupt
    if #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 850 then
                if strStk and e.IsChanneling and e:IsChanneling() then
                    bot:Action_UseAbilityOnEntity(strStk, e)
                    return true, "morph_adaptive_str_interrupt"
                end
                if agiStk and U.GetHealthPct(e) < 0.35 then
                    bot:Action_UseAbilityOnEntity(agiStk, e)
                    return true, "morph_adaptive_agi_nuke"
                end
            end
        end
    end
    return false, nil
end

-- 4. STORM SPIRIT: Ball Lightning Dodge, Mana-Disciplined Kill Zip + Electric Vortex Interrupt
local function executeStormSpirit(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}

    local rem    = getReadyAbility(bot, "storm_spirit_static_remnant")
    local vortex = getReadyAbility(bot, "storm_spirit_electric_vortex")
    local ball   = getReadyAbility(bot, "storm_spirit_ball_lightning")
    local orchid = U.FindActiveItem(bot, "item_orchid") or U.FindActiveItem(bot, "item_bloodthorn")

    -- A. Ball Lightning Projectile Dodge / Low-HP Escape (only if enough mana!)
    if ball and mpPct >= 0.18 and #enemies >= 1 and (U.GetIncomingProjectileDanger(bot) or hpPct < 0.34) then
        local escDist = (hpPct < 0.34) and 900 or 260
        bot:Action_UseAbilityOnLocation(ball, U.PointTowards(bLoc, U.GetTeamFountain(team), escDist))
        return true, "storm_ball_dodge_or_escape"
    end

    -- B. Electric Vortex Instant Interrupt / Zero-Overlap Lockdown
    if vortex and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 420
            and CC.ShouldLayerHardDisable(bot, e, 0.05, 0.0) then
                if orchid then bot:Action_UseAbilityOnEntity(orchid, e) end
                bot:Action_UseAbilityOnEntity(vortex, e)
                CC.RegisterDisable(bot, e, "stun", 1.8, 0.05)
                return true, "storm_vortex_lockdown"
            end
        end
    end

    -- C. Short-Zip Overload Weave & Mana-Disciplined Kill Zip (never dry-zip with <32% mana!)
    if ball and mpPct >= 0.35 and hpPct >= 0.50 and #enemies >= 1 and not bot:HasModifier("modifier_storm_spirit_overload") then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e) then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if d <= 900 and (#allies >= #enemies or U.GetHealthPct(e) < 0.40) then
                    local zipPt = (d <= 450)
                        and U.PointTowards(bLoc, e:GetLocation(), 160) -- Short Overload-refresh zip!
                        or e:GetLocation()
                    bot:Action_UseAbilityOnLocation(ball, zipPt)
                    return true, "storm_overload_zip_weave"
                end
            end
        end
    end

    -- D. Point-Blank Static Remnant
    if rem and #enemies >= 1 then
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 260 then
                bot:Action_UseAbility(rem)
                return true, "storm_remnant_burst"
            end
        end
    end
    return false, nil
end

-- 5. QUEEN OF PAIN: Reactive Blink Escape + Blink->Scream->Sonic Wave Cluster Burst
local function executeQueenOfPain(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}

    local qBlink = getReadyAbility(bot, "queenofpain_blink")
    local scream = getReadyAbility(bot, "queenofpain_scream_of_pain")
    local sonic  = getReadyAbility(bot, "queenofpain_sonic_wave")

    -- A. Reactive Blink Escape vs Lethal / Incoming Projectiles
    if qBlink and #enemies >= 1 and (hpPct < 0.34 or (U.GetIncomingProjectileDanger(bot) and hpPct < 0.55)) then
        bot:Action_UseAbilityOnLocation(qBlink, U.PointTowards(bLoc, U.GetTeamFountain(team), 1150))
        return true, "qop_reactive_blink_escape"
    end

    -- B. Sonic Wave (Pure Damage, Pierces BKB!) onto >=2 enemies or lethal isolated core!
    if sonic and #enemies >= 1 then
        local cLoc, cCnt = findBestCluster(enemies, 380, 950, bLoc)
        if cCnt >= 2 and cLoc then
            bot:Action_UseAbilityOnLocation(sonic, cLoc)
            return true, "qop_multi_sonic_wave"
        elseif #enemies >= 1 and U.IsValidEnemy(enemies[1]) and U.GetHealthPct(enemies[1]) < 0.35
            and U.Dist2D(bLoc, enemies[1]:GetLocation()) <= 950 then
            bot:Action_UseAbilityOnLocation(sonic, enemies[1]:GetLocation())
            return true, "qop_sonic_wave_execute"
        end
    end

    -- C. Scream of Pain instant AoE burst
    if scream and #enemies >= 1 then
        local inRad = 0
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 520 then inRad = inRad + 1 end
        end
        if inRad >= 1 then
            bot:Action_UseAbility(scream)
            return true, "qop_scream_burst"
        end
    end

    -- D. Aggressive Finish Blink only when safe (#allies >= #enemies) & enemy low HP
    if qBlink and scream and hpPct >= 0.60 and #allies >= #enemies then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.GetHealthPct(e) < 0.38 then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if d > 520 and d <= 1150 then
                    bot:Action_UseAbilityOnLocation(qBlink, e:GetLocation())
                    return true, "qop_blink_finish_burst"
                end
            end
        end
    end
    return false, nil
end

-- 6. INVOKER: Global Sun Strike on Stunned Enemies, Ghost Walk Escape, Deafening Blast Disarm, Tornado->EMP/Meteor
local function executeInvoker(bot)
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local now = getNow()
    local mem = getMem(bot)

    local enemies   = bot:GetNearbyHeroes(1400, true, BOT_MODE_NONE) or {}
    local sunStrike = getReadyAbility(bot, "invoker_sun_strike")
    local ghostWalk = getReadyAbility(bot, "invoker_ghost_walk")
    local blast     = getReadyAbility(bot, "invoker_deafening_blast")
    local emp       = getReadyAbility(bot, "invoker_emp")
    local meteor    = getReadyAbility(bot, "invoker_chaos_meteor")
    local tornado   = getReadyAbility(bot, "invoker_tornado")
    local coldSnap  = getReadyAbility(bot, "invoker_cold_snap")

    -- A. Clutch Ghost Walk Escape when low HP and surrounded!
    if ghostWalk and #enemies >= 1 and hpPct < 0.32 then
        bot:Action_UseAbility(ghostWalk)
        return true, "invoker_clutch_ghost_walk_escape"
    end

    -- B. Global Sun Strike onto ANY currently stunned/rooted enemy hero on the map!
    if sunStrike then
        local allEnemies = U.GetCachedUnitList(UNIT_LIST_ENEMY_HEROES)
        for i = 1, #allEnemies do
            local e = allEnemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and (U.IsHardDisabled(e) or (e.IsRooted and e:IsRooted()))
            and U.GetHealthPct(e) < 0.65 then
                bot:Action_UseAbilityOnLocation(sunStrike, e:GetLocation())
                return true, "invoker_global_sun_strike_stunned"
            end
        end
    end

    -- C. Tornado -> EMP / Chaos Meteor Follow-Up Combo!
    if mem.lastTornadoLoc and (now - mem.lastTornadoAt) <= 1.8 then
        if emp and U.Dist2D(bLoc, mem.lastTornadoLoc) <= 950 then
            bot:Action_UseAbilityOnLocation(emp, mem.lastTornadoLoc)
            mem.lastTornadoLoc = nil
            return true, "invoker_tornado_emp_combo"
        elseif meteor and U.Dist2D(bLoc, mem.lastTornadoLoc) <= 750 then
            bot:Action_UseAbilityOnLocation(meteor, mem.lastTornadoLoc)
            mem.lastTornadoLoc = nil
            return true, "invoker_tornado_meteor_combo"
        end
    end

    -- D. Initiate Tornado onto >=2 clustered enemies when EMP or Meteor is ready!
    if tornado and (emp or meteor) and #enemies >= 2 then
        local cLoc, cCnt = findBestCluster(enemies, 260, 1300, bLoc)
        if cCnt >= 2 and cLoc then
            mem.lastTornadoLoc = cLoc
            mem.lastTornadoAt  = now
            bot:Action_UseAbilityOnLocation(tornado, cLoc)
            return true, "invoker_tornado_cluster_setup"
        end
    end

    -- E. Deafening Blast Disarm onto enemy right-click carry or >=2 enemies!
    if blast and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 900
            and (PHYS_CARRIES[e:GetUnitName() or ""] or #enemies >= 2) then
                bot:Action_UseAbilityOnLocation(blast, e:GetLocation())
                return true, "invoker_deafening_blast_disarm"
            end
        end
    end

    -- F. Cold Snap onto casting/fleeing enemy
    if coldSnap and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 950 then
                bot:Action_UseAbilityOnEntity(coldSnap, e)
                return true, "invoker_cold_snap_lock"
            end
        end
    end
    return false, nil
end

-- 7. TIDEHUNTER: Blink -> Ravage (Zero-Overlap!) + Anchor Smash Right-Click Carry Neutering
local function executeTidehunter(bot)
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1400, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1300, false, BOT_MODE_NONE) or {}

    local ravage = getReadyAbility(bot, "tidehunter_ravage")
    local smash  = getReadyAbility(bot, "tidehunter_anchor_smash")
    local blink  = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")

    -- A. Blink -> Ravage onto >=2 enemies (or counter-initiate when >=2 allies nearby!)
    if ravage and #enemies >= 2 and (#allies >= 2 or hpPct < 0.35) then
        local inRavage = 0
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.IsRealHero(enemies[i]) and not U.IsInvulnerableOrProtected(enemies[i])
            and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 1100 then
                inRavage = inRavage + 1
            end
        end
        if inRavage >= 2 then
            bot:Action_UseAbility(ravage)
            CC.RegisterDisable(bot, enemies[1], "stun", 2.4, 0.35)
            return true, "tide_multi_ravage"
        elseif blink then
            local cLoc, cCnt = findBestCluster(enemies, 900, 1180, bLoc)
            if cCnt >= 2 and cLoc then
                bot:Action_UseAbilityOnLocation(blink, cLoc)
                return true, "tide_blink_for_ravage"
            end
        end
    end

    -- B. Anchor Smash right next to physical carries (cuts 60% base damage!)
    if smash and #enemies >= 1 then
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 375 then
                bot:Action_UseAbility(smash)
                return true, "tide_anchor_smash_debuff"
            end
        end
    end
    return false, nil
end

-- 8. LEGION COMMANDER: Full Pro Duel Combo (PTA -> Blade Mail -> BKB -> Blink -> Duel, breaks Linken's!)
local function executeLegionCommander(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}

    local odds  = getReadyAbility(bot, "legion_commander_overwhelming_odds")
    local pta   = getReadyAbility(bot, "legion_commander_press_the_attack")
    local duel  = getReadyAbility(bot, "legion_commander_duel")
    local blink = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")
    local bm    = U.FindActiveItem(bot, "item_blade_mail")
    local bkb   = U.FindActiveItem(bot, "item_black_king_bar")
    local halb  = U.FindActiveItem(bot, "item_heavens_halberd")

    if duel and #enemies >= 1 and hpPct >= 0.50 then
        -- Pick best winnable Duel target (low HP / squishy / isolated; prioritize save supports first if present!)
        local bestT, bestSc = nil, -9999
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and not e:HasModifier("modifier_dazzle_shallow_grave")
            and not e:HasModifier("modifier_oracle_false_promise_timer") then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if d <= (blink and 1200 or 320) then
                    local sc = (1.0 - U.GetHealthPct(e)) * 90 + (#allies - #enemies) * 20
                    if SAVE_HEROES[e:GetUnitName() or ""] then sc = sc + 30 end -- Duel Oracle/Dazzle first so they can't save!
                    if sc > bestSc then bestSc = sc; bestT = e end
                end
            end
        end

        if bestT then
            local d = U.Dist2D(bLoc, bestT:GetLocation())
            -- Break Linken's Sphere with Halberd before Dueling!
            if hasLinkensReady(bestT) and halb and d <= 600 then
                bot:Action_UseAbilityOnEntity(halb, bestT)
                return true, "lc_break_linkens_before_duel"
            end
            -- Step 1: Pre-buff Press the Attack before Blink-Duel!
            if pta and not bot:HasModifier("modifier_legion_commander_press_the_attack") then
                bot:Action_UseAbilityOnEntity(pta, bot)
                return true, "lc_pta_before_duel"
            end
            -- Step 2: Pop Blade Mail (0 castpoint!) + optional BKB if enemy disables nearby
            if bm and not bot:HasModifier("modifier_item_blade_mail_reflect") then
                bot:Action_UseAbility(bm)
                return true, "lc_blademail_before_duel"
            end
            local th = EI.GetThreatAt(team, bestT:GetLocation(), 900)
            if bkb and th and th.readyDisables >= 1 and not bot:HasModifier("modifier_black_king_bar_immune") then
                bot:Action_UseAbility(bkb)
                return true, "lc_bkb_before_duel"
            end
            -- Step 3: Blink in if out of Duel range!
            if blink and d > 260 and d <= 1180 then
                bot:Action_UseAbilityOnLocation(blink, bestT:GetLocation())
                return true, "lc_blink_for_duel"
            end
            -- Step 4: Execute Duel!
            if d <= 320 then
                bot:Action_UseAbilityOnEntity(duel, bestT)
                CC.RegisterDisable(bot, bestT, "stun", 4.0, 0.2)
                return true, "lc_execute_duel_combo"
            end
        end
    end

    -- Strong-dispel stunned/silenced ally OR self when rooted/low HP!
    if pta then
        for i = 1, #allies do
            local a = allies[i]
            if a ~= bot and U.IsValidUnit(a) and U.IsRealHero(a)
            and U.Dist2D(bLoc, a:GetLocation()) <= 700
            and (U.IsHardDisabled(a) or (a.IsSilenced and a:IsSilenced())) then
                bot:Action_UseAbilityOnEntity(pta, a)
                return true, "lc_pta_strong_dispel_ally"
            end
        end
        if (bot.IsRooted and bot:IsRooted()) or hpPct < 0.55 then
            bot:Action_UseAbilityOnEntity(pta, bot)
            return true, "lc_pta_self_dispel_heal"
        end
    end
    if odds and #enemies >= 2 then
        local cLoc, cCnt = findBestCluster(enemies, 320, 450, bLoc)
        if cCnt >= 2 then bot:Action_UseAbility(odds); return true, "lc_odds_aoe" end
    end
    return false, nil
end

-- 9. SLARDAR: Corrosive Haze on Roshan & Priority/Invis Heroes + Blink -> Slithereen Crush
local function executeSlardar(bot)
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}

    local crush = getReadyAbility(bot, "slardar_slithereen_crush")
    local haze  = getReadyAbility(bot, "slardar_amplify_damage")
    local blink = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")

    -- A. Corrosive Haze ALWAYS on Roshan (massive -20 armor melts Roshan!)
    if haze then
        local neutrals = (bot.GetNearbyNeutralCreeps and bot:GetNearbyNeutralCreeps(900)) or {}
        for i = 1, #neutrals do
            local n = neutrals[i]
            if U.IsValidUnit(n) and n:GetUnitName() == "npc_dota_roshan" and not n:HasModifier("modifier_slardar_amplify_damage") then
                bot:Action_UseAbilityOnEntity(haze, n)
                return true, "slardar_haze_roshan"
            end
        end
        -- Corrosive Haze on priority / invis enemy heroes!
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:HasModifier("modifier_slardar_amplify_damage")
            and U.Dist2D(bLoc, e:GetLocation()) <= 900 then
                if INVIS_HEROES[e:GetUnitName() or ""] or U.GetHealthPct(e) < 0.85 or #allies >= 2 then
                    bot:Action_UseAbilityOnEntity(haze, e)
                    return true, "slardar_corrosive_haze_target"
                end
            end
        end
    end

    -- B. Blink -> Slithereen Crush onto >=2 enemies or zero-overlap priority target!
    if crush and #enemies >= 1 and hpPct >= 0.42 then
        local inRad = 0
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.IsRealHero(enemies[i]) and not U.IsInvulnerableOrProtected(enemies[i])
            and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 340 then
                inRad = inRad + 1
            end
        end
        if inRad >= 2 or (inRad >= 1 and CC.ShouldLayerHardDisable(bot, enemies[1], 0.25, 0.0)) then
            bot:Action_UseAbility(crush)
            CC.RegisterDisable(bot, enemies[1], "stun", 1.3, 0.25)
            return true, "slardar_slithereen_crush_stun"
        elseif blink and #allies >= 2 then
            local cLoc, cCnt = findBestCluster(enemies, 320, 1180, bLoc)
            if cCnt >= 2 and cLoc then
                bot:Action_UseAbilityOnLocation(blink, cLoc)
                return true, "slardar_blink_for_crush"
            end
        end
    end
    return false, nil
end

-- 10. EARTHSHAKER: Blink -> Echo Slam (loves creeps/illusions!) + Zero-Overlap Totem -> Fissure Chain
local function executeEarthshaker(bot)
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local enemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1350, false, BOT_MODE_NONE) or {}
    local eCreeps = bot:GetNearbyLaneCreeps(1300, true) or {}

    local fissure = getReadyAbility(bot, "earthshaker_fissure")
    local totem   = getReadyAbility(bot, "earthshaker_enchant_totem")
    local echo    = getReadyAbility(bot, "earthshaker_echo_slam")
    local blink   = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")

    -- A. Blink -> Echo Slam onto >=2 enemy heroes (or 1 core + >=4 creeps/illusions!)
    if echo and #enemies >= 1 and hpPct >= 0.35 then
        local inEchoH, inEchoU = 0, 0
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 560 then
                inEchoH = inEchoH + 1; inEchoU = inEchoU + 1
            end
        end
        for i = 1, #eCreeps do
            if U.IsValidEnemy(eCreeps[i]) and U.Dist2D(bLoc, eCreeps[i]:GetLocation()) <= 560 then inEchoU = inEchoU + 1 end
        end
        if inEchoH >= 2 or (inEchoH >= 1 and inEchoU >= 5) then
            bot:Action_UseAbility(echo)
            CC.RegisterDisable(bot, enemies[1], "stun", 1.5, 0.05)
            return true, "es_echo_slam_execute"
        elseif blink and (#allies >= 2 or #enemies >= 3) then
            local cLoc, cCnt = findBestCluster(enemies, 480, 1180, bLoc)
            if cCnt >= 2 and cLoc then
                bot:Action_UseAbilityOnLocation(blink, cLoc)
                return true, "es_blink_for_echo_slam"
            end
        end
    end

    -- B. Aftershock Zero-Overlap Enchant Totem Chain-Stun!
    if totem and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 300
            and CC.ShouldLayerHardDisable(bot, e, 0.5, 0.0) then
                bot:Action_UseAbility(totem)
                CC.RegisterDisable(bot, e, "stun", 1.2, 0.5)
                return true, "es_totem_aftershock_chain"
            end
        end
    end

    -- C. Long-Range Fissure Channel Interrupt / Chain Stun
    if fissure and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 1350
            and ((e.IsChanneling and e:IsChanneling()) or CC.ShouldLayerHardDisable(bot, e, 0.6, 0.0)) then
                bot:Action_UseAbilityOnLocation(fissure, e:GetLocation())
                CC.RegisterDisable(bot, e, "stun", 1.5, 0.6)
                return true, "es_fissure_stun_interrupt"
            end
        end
    end
    return false, nil
end

-- 11. LION: Mana Drain Linken-Break -> Instant 0-Castpoint Hex -> Zero-Overlap Earth Spike -> Finger Execute
local function executeLion(bot)
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
    local spike  = getReadyAbility(bot, "lion_impale")
    local hex    = getReadyAbility(bot, "lion_voodoo")
    local drain  = getReadyAbility(bot, "lion_mana_drain")
    local finger = getReadyAbility(bot, "lion_finger_of_death")

    if #enemies == 0 then return false, nil end

    -- A. Break Linken's Sphere with Mana Drain before burning Hex or Finger!
    if drain and (hex or finger) then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and hasLinkensReady(e) and U.Dist2D(bLoc, e:GetLocation()) <= 850 then
                bot:Action_UseAbilityOnEntity(drain, e)
                return true, "lion_mana_drain_break_linkens"
            end
        end
    end

    -- B. Instant 0-Castpoint Hex FIRST (beats enemy BKB/Blink!) with zero-overlap!
    if hex then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and not hasLinkensReady(e) and U.Dist2D(bLoc, e:GetLocation()) <= 650
            and CC.ShouldLayerHardDisable(bot, e, 0.05, 0.0) then
                bot:Action_UseAbilityOnEntity(hex, e)
                CC.RegisterDisable(bot, e, "hex", 3.0, 0.05)
                return true, "lion_instant_hex_first"
            end
        end
    end

    -- C. Zero-Overlap Earth Spike (chains right as Hex expires!)
    if spike then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 750
            and CC.ShouldLayerHardDisable(bot, e, 0.35, 0.0) then
                bot:Action_UseAbilityOnLocation(spike, e:GetLocation())
                CC.RegisterDisable(bot, e, "stun", 2.0, 0.35)
                return true, "lion_zero_overlap_earth_spike"
            end
        end
    end

    -- D. Finger of Death Kill-Secure (never wasted on Shallow Grave / Aeon Disk / Linken's!)
    if finger then
        local lvl = (finger.GetLevel and finger:GetLevel()) or 1
        local dmg = (lvl >= 3 and 850 or (lvl == 2 and 725 or 600)) * 0.75
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and not hasLinkensReady(e) and U.Dist2D(bLoc, e:GetLocation()) <= 900
            and (e:GetHealth() or 9999) <= dmg then
                bot:Action_UseAbilityOnEntity(finger, e)
                return true, "lion_finger_of_death_execute"
            end
        end
    end
    return false, nil
end

-- 12. RUBICK: Instant Telekinesis Counter-Init/Interrupt + High-Value Spell Steal + Fade Bolt Carry Debuff
local function executeRubick(bot)
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local lift  = getReadyAbility(bot, "rubick_telekinesis")
    local bolt  = getReadyAbility(bot, "rubick_fade_bolt")
    local steal = getReadyAbility(bot, "rubick_spell_steal")

    if #enemies == 0 then return false, nil end

    -- A. Instant 0.1s Telekinesis Interrupt / Zero-Overlap Counter-Initiation!
    if lift then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 680
            and ((e.IsChanneling and e:IsChanneling()) or CC.ShouldLayerHardDisable(bot, e, 0.1, 0.0)) then
                bot:Action_UseAbilityOnEntity(lift, e)
                CC.RegisterDisable(bot, e, "stun", 1.5, 0.1)
                return true, "rubick_instant_telekinesis"
            end
        end
    end

    -- B. High-Priority Spell Steal from Teamfight Ult Heroes (Enigma/Tide/Magnus/ES/Void/Mars/Lion/Bex)
    if steal then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and HIGH_STEAL_HEROES[e:GetUnitName() or ""]
            and U.Dist2D(bLoc, e:GetLocation()) <= 1150 then
                bot:Action_UseAbilityOnEntity(steal, e)
                return true, "rubick_high_value_spell_steal"
            end
        end
    end

    -- C. Fade Bolt onto right-click carries / clusters to cut their attack damage!
    if bolt then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 850
            and (PHYS_CARRIES[e:GetUnitName() or ""] or #enemies >= 2) then
                bot:Action_UseAbilityOnEntity(bolt, e)
                return true, "rubick_fade_bolt_debuff"
            end
        end
    end
    return false, nil
end

-- 13. DAZZLE: Combat-Math Lethal Shallow Grave + Immediate Shadow Wave Heal Follow-Up
local function executeDazzle(bot)
    local bLoc = bot:GetLocation()
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local grave = getReadyAbility(bot, "dazzle_shallow_grave")
    local wave  = getReadyAbility(bot, "dazzle_shadow_wave")

    -- A. Clutch Lethal Shallow Grave (combat_math urgency -> NEVER wasted on 70% HP allies!)
    if grave and #enemies >= 1 then
        local bestA, bestSc = nil, 0
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 950
            and not a:HasModifier("modifier_dazzle_shallow_grave")
            and not a:HasModifier("modifier_oracle_false_promise_timer") then
                local aHp = U.GetHealthPct(a)
                local urg = CM.EvaluateAllySaveUrgency(a, enemies, 2.0)
                if urg.urgentSave or aHp < 0.26 or (aHp < 0.36 and U.IsHardDisabled(a)) then
                    local sc = (1.0 - aHp) * 100 + (urg.urgentSave and 60 or 0) + ((a ~= bot) and 20 or 0)
                    if sc > bestSc then bestSc = sc; bestA = a end
                end
            end
        end
        if bestA then
            bot:Action_UseAbilityOnEntity(grave, bestA)
            return true, "dazzle_clutch_shallow_grave"
        end
    end

    -- B. Immediate Shadow Wave heal onto Graved / low-HP ally!
    if wave then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 900
            and (a:HasModifier("modifier_dazzle_shallow_grave") or U.GetHealthPct(a) < 0.55) then
                bot:Action_UseAbilityOnEntity(wave, a)
                return true, "dazzle_shadow_wave_save_heal"
            end
        end
    end
    return false, nil
end

-- 14. SHADOW SHAMAN: Zero-Overlap Hex (0 castpoint!) -> Shackles + Serpent Wards on Towers/Roshan/Trapped Core
local function executeShadowShaman(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}
    local hex     = getReadyAbility(bot, "shadow_shaman_voodoo")
    local shackle = getReadyAbility(bot, "shadow_shaman_shackles")
    local wards   = getReadyAbility(bot, "shadow_shaman_mass_serpent_ward")
    local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")

    -- A. Instant 0-Castpoint Hex FIRST!
    if hex and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 600
            and CC.ShouldLayerHardDisable(bot, e, 0.05, 0.0) then
                bot:Action_UseAbilityOnEntity(hex, e)
                CC.RegisterDisable(bot, e, "hex", 2.8, 0.05)
                return true, "shaman_instant_hex_first"
            end
        end
    end

    -- B. Mass Serpent Wards onto Enemy Tower (melts towers fast!) OR trapped/disabled enemy core!
    if wards then
        local eTowers = bot:GetNearbyTowers(750, true) or {}
        if #eTowers >= 1 and U.IsValidUnit(eTowers[1]) and not eTowers[1]:IsInvulnerable() then
            bot:Action_UseAbilityOnLocation(wards, eTowers[1]:GetLocation())
            return true, "shaman_serpent_wards_melt_tower"
        end
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.IsHardDisabled(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 650 and #allies >= 2 then
                bot:Action_UseAbilityOnLocation(wards, e:GetLocation())
                return true, "shaman_serpent_wards_trap_core"
            end
        end
    end

    -- C. Zero-Overlap Shackles (self-Glimmer first if enemies can interrupt!)
    if shackle and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 520
            and CC.ShouldLayerHardDisable(bot, e, 0.25, 0.0) then
                local th = EI.GetThreatAt(team, bLoc, 1000)
                if glimmer and th and th.readyDisables >= 1 then
                    bot:Action_UseAbilityOnEntity(glimmer, bot)
                end
                bot:Action_UseAbilityOnEntity(shackle, e)
                CC.RegisterDisable(bot, e, "stun", 3.5, 0.25)
                return true, "shaman_zero_overlap_shackles"
            end
        end
    end
    return false, nil
end

-- 15. WINTER WYVERN: Anti-Grief Winter's Curse (only when >=2 enemies near target!) + Smart Physical Cold Embrace
local function executeWinterWyvern(bot)
    local bLoc = bot:GetLocation()
    local allies  = bot:GetNearbyHeroes(1300, false, BOT_MODE_NONE) or {}
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local embrace = getReadyAbility(bot, "winter_wyvern_cold_embrace")
    local curse   = getReadyAbility(bot, "winter_wyvern_winters_curse")
    local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")

    -- A. Anti-Grief Cold Embrace: saves low-HP ally vs PHYSICAL threat (and protects with Glimmer if magic nearby!)
    if embrace and #enemies >= 1 then
        local physNearby, magicNearby = 0, 0
        for i = 1, #enemies do
            local en = enemies[i]:GetUnitName() or ""
            if PHYS_CARRIES[en] then physNearby = physNearby + 1 end
            if HEAVY_MAGIC_ENEMIES[en] then magicNearby = magicNearby + 1 end
        end
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 1000 then
                local aHp = U.GetHealthPct(a)
                -- Don't root a 50% HP ally in front of 2 magic nukers! Only freeze vs physical OR truly lethal (<25%)!
                if (aHp < 0.38 and physNearby >= 1) or aHp < 0.24 then
                    if glimmer and magicNearby >= 1 and U.Dist2D(bLoc, a:GetLocation()) <= 650 then
                        bot:Action_UseAbilityOnEntity(glimmer, a)
                    end
                    bot:Action_UseAbilityOnEntity(embrace, a)
                    return true, "ww_smart_cold_embrace_save"
                end
            end
        end
    end

    -- B. Anti-Grief Winter's Curse: pierces BKB! Cast on priority target surrounded by >=2 OTHER enemies
    -- (so enemy carries kill their own ally, instead of griefing our team's burst onto an isolated enemy!)
    if curse and #enemies >= 2 then
        local bestT, bestOther = nil, 0
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and U.Dist2D(bLoc, e:GetLocation()) <= 850 then
                local others = 0
                local hasPhysHitter = false
                for j = 1, #enemies do
                    if j ~= i and U.IsValidEnemy(enemies[j]) and U.IsRealHero(enemies[j])
                    and U.Dist2D(e:GetLocation(), enemies[j]:GetLocation()) <= 520 then
                        others = others + 1
                        if PHYS_CARRIES[enemies[j]:GetUnitName() or ""] then hasPhysHitter = true end
                    end
                end
                local score = others * 40 + (hasPhysHitter and 35 or 0) + (SAVE_HEROES[e:GetUnitName() or ""] and 25 or 0)
                if others >= 2 or (others >= 1 and hasPhysHitter) then
                    if score > bestOther then bestOther = score; bestT = e end
                end
            end
        end
        if bestT then
            bot:Action_UseAbilityOnEntity(curse, bestT)
            CC.RegisterDisable(bot, bestT, "stun", 4.5, 0.3)
            return true, "ww_antigrief_winters_curse"
        end
    end
    return false, nil
end

local EXECUTORS = {
    npc_dota_hero_faceless_void    = executeFacelessVoid,
    npc_dota_hero_phantom_assassin = executePhantomAssassin,
    npc_dota_hero_morphling        = executeMorphling,
    npc_dota_hero_storm_spirit     = executeStormSpirit,
    npc_dota_hero_queenofpain      = executeQueenOfPain,
    npc_dota_hero_invoker          = executeInvoker,
    npc_dota_hero_tidehunter       = executeTidehunter,
    npc_dota_hero_legion_commander = executeLegionCommander,
    npc_dota_hero_slardar          = executeSlardar,
    npc_dota_hero_earthshaker      = executeEarthshaker,
    npc_dota_hero_lion             = executeLion,
    npc_dota_hero_rubick           = executeRubick,
    npc_dota_hero_dazzle           = executeDazzle,
    npc_dota_hero_shadow_shaman    = executeShadowShaman,
    npc_dota_hero_winter_wyvern    = executeWinterWyvern,
}

function HME.ExecuteMasteryMechanics(bot)
    local fn = EXECUTORS[bot:GetUnitName() or ""]
    if fn then return fn(bot) end
    return false, nil
end

return HME
