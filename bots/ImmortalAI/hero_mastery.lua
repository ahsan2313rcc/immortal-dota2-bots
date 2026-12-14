--------------------------------------------------------------------------------
-- ImmortalAI: Signature Hero Mastery Engine (Detailed Mechanics + Game-Condition Builds)
--
-- Masters 6 iconic high-skill Dota 2 heroes spanning all 5 positions with true
-- Immortal-level micro combos, defensive reactions, and game-condition itemization:
--   1. Juggernaut   (Pos 1): Spin-TP escape, reactive Spin-dispel/dodge, clean
--                            isolated Omnislash, safe backline Healing Ward;
--                            BF vs Maelstrom/Mjollnir, Nullifier, MKB, Linken's, Aghs.
--   2. Ember Spirit (Pos 2): Sleight->Chains instant root, Sleight projectile dodge,
--                            Safety-Remnant placement & escape, Flame Guard timing;
--                            Eul's/BKB vs silence, Mage Slayer/Gleipnir/Shiva's/Deso.
--   3. Puck         (Pos 2): 0.04s Phase Shift projectile/windup dodge, Phase->Blink
--                            escape, Blink->Waning Rift->Dream Coil + safety Orb;
--                            Witch Blade/Parasma, Eul's/Wind Waker vs silence, Aghs/Hex.
--   4. Mars         (Pos 3): BKB->Blink->Arena->Spear-into-Wall->God's Rebuke combo,
--                            Bulwark toggle vs ranged carries;
--                            Blink/BKB, Pipe vs magic, Crimson/Shiva vs phys, Refresher.
--   5. Axe          (Pos 3): Frame-tight Culling Blade threshold execute (pierces Grave!),
--                            Blink->Blade Mail->Berserker's Call on BKB carries & clusters;
--                            Blade Mail/Blink, Shroud/Pipe vs magic, Crimson/Shiva vs phys.
--   6. Oracle       (Pos 5): Lethal False Promise + 2x Purifying Flames heal stacking,
--                            Fate's Edict magic-save on allies & disarm on enemy carries,
--                            Fortune's End buff-purge / ally-dispel / anti-grief E->Q;
--                            Locket/Glimmer/Force, Aeon vs jump, Greaves, Lotus.
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local CM = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")
local MS = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")

local HM = {}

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

local MASTERED_HEROES = {
    npc_dota_hero_juggernaut   = { role = 1, label = "Juggernaut" },
    npc_dota_hero_ember_spirit = { role = 2, label = "Ember Spirit" },
    npc_dota_hero_puck         = { role = 2, label = "Puck" },
    npc_dota_hero_mars         = { role = 3, label = "Mars" },
    npc_dota_hero_axe          = { role = 3, label = "Axe" },
    npc_dota_hero_oracle       = { role = 5, label = "Oracle" },
}

-- BKB-piercing disables that can cancel Juggernaut Spin-TP!
local BKB_PIERCE_CANCEL_HEROES = setOf({
    "npc_dota_hero_beastmaster", "npc_dota_hero_bane", "npc_dota_hero_magnataur",
    "npc_dota_hero_enigma", "npc_dota_hero_faceless_void", "npc_dota_hero_legion_commander",
    "npc_dota_hero_axe", "npc_dota_hero_pudge", "npc_dota_hero_spirit_breaker",
    "npc_dota_hero_batrider", "npc_dota_hero_tusk", "npc_dota_hero_slardar",
    "npc_dota_hero_troll_warlord", "npc_dota_hero_primal_beast", "npc_dota_hero_doom_bringer",
})

local HIGH_ARMOR_OR_TEMPO_ENEMIES = setOf({
    "npc_dota_hero_terrorblade", "npc_dota_hero_shredder", "npc_dota_hero_dragon_knight",
    "npc_dota_hero_sven", "npc_dota_hero_axe", "npc_dota_hero_morphling",
    "npc_dota_hero_huskar", "npc_dota_hero_razor", "npc_dota_hero_templar_assassin",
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

local JUMP_ASSASSIN_ENEMIES = setOf({
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_riki", "npc_dota_hero_storm_spirit",
    "npc_dota_hero_spectre", "npc_dota_hero_slark", "npc_dota_hero_void_spirit",
    "npc_dota_hero_nyx_assassin", "npc_dota_hero_clinkz", "npc_dota_hero_axe",
    "npc_dota_hero_night_stalker", "npc_dota_hero_faceless_void", "npc_dota_hero_marci",
})

local RANGED_PHYS_CARRIES = setOf({
    "npc_dota_hero_sniper", "npc_dota_hero_drow_ranger", "npc_dota_hero_medusa",
    "npc_dota_hero_muerta", "npc_dota_hero_templar_assassin", "npc_dota_hero_luna",
    "npc_dota_hero_gyrocopter", "npc_dota_hero_clinkz", "npc_dota_hero_windrunner",
    "npc_dota_hero_weaver", "npc_dota_hero_terrorblade", "npc_dota_hero_lina",
})

local HEAVY_MAGIC_ENEMIES = setOf({
    "npc_dota_hero_zuus", "npc_dota_hero_lina", "npc_dota_hero_leshrac",
    "npc_dota_hero_invoker", "npc_dota_hero_skywrath_mage", "npc_dota_hero_necrolyte",
    "npc_dota_hero_pugna", "npc_dota_hero_puck", "npc_dota_hero_queenofpain",
    "npc_dota_hero_sand_king", "npc_dota_hero_earthshaker", "npc_dota_hero_jakiro",
    "npc_dota_hero_death_prophet", "npc_dota_hero_storm_spirit", "npc_dota_hero_bex",
})

local HIGH_MOBILITY_COIL_TARGETS = setOf({
    "npc_dota_hero_antimage", "npc_dota_hero_storm_spirit", "npc_dota_hero_ember_spirit",
    "npc_dota_hero_void_spirit", "npc_dota_hero_queenofpain", "npc_dota_hero_slark",
    "npc_dota_hero_weaver", "npc_dota_hero_faceless_void", "npc_dota_hero_morphling",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_puck", "npc_dota_hero_pangolier",
})

local PURGEABLE_ENEMY_BUFFS = {
    "modifier_item_ghost_state", "modifier_necrolyte_sadist_active", "modifier_pugna_decrepify",
    "modifier_windrunner_windrun", "modifier_omniknight_guardian_angel", "modifier_dark_seer_surge",
    "modifier_dark_seer_ion_shell", "modifier_ursa_overpower", "modifier_item_glimmer_cape_fade",
    "modifier_oracle_purifying_flames", "modifier_rune_haste", "modifier_rune_doubledamage",
}

local PURGEABLE_ALLY_DEBUFFS = {
    "modifier_orchid_malevolence_debuff", "modifier_bloodthorn_debuff",
    "modifier_silencer_global_silence", "modifier_item_spirit_vessel_damage",
    "modifier_rod_of_atos_debuff", "modifier_gungnir_debuff",
    "modifier_bounty_hunter_track", "modifier_slardar_amplify_damage",
    "modifier_skywrath_mage_ancient_seal", "modifier_drowranger_wave_of_silence",
    "modifier_frostbite", "modifier_ember_spirit_searing_chains",
}

local masteryMem = {} -- per-bot short-term combo state (e.g. spinTP time, arena center, remnant time)

function HM.ResetForTest()
    masteryMem = {}
end

local function getMem(bot)
    local k = (bot.GetPlayerID and tostring(bot:GetPlayerID())) or (bot:GetUnitName() or "b")
    local m = masteryMem[k]
    if not m then
        m = {
            spinTpUntil = -999,
            safetyRemnantAt = -999,
            arenaCenter = nil,
            arenaUntil = -999,
            orbEscapeAt = -999,
            lastFlamesTarget = nil,
            lastFlamesAt = -999,
        }
        masteryMem[k] = m
    end
    return m
end

function HM.IsMasteredHero(heroName)
    return MASTERED_HEROES[heroName] ~= nil
end

function HM.GetMasteredHeroes()
    return MASTERED_HEROES
end

local function getReadyAbility(bot, name)
    if not bot or not bot.GetAbilityByName then return nil end
    local ab = bot:GetAbilityByName(name)
    if ab and (not ab.GetLevel or ab:GetLevel() > 0) and ab.IsFullyCastable and ab:IsFullyCastable() then
        return ab
    end
    return nil
end

local function findBestCluster(units, radius, maxRangeFromLoc, originLoc)
    local bestLoc, bestCnt, bestList = nil, 0, {}
    for i = 1, #units do
        local u = units[i]
        if U.IsValidEnemy(u) and U.IsRealHero(u) then
            local loc = u:GetLocation()
            if (not originLoc) or U.Dist2D(originLoc, loc) <= maxRangeFromLoc then
                local sx, sy, cnt = 0, 0, 0
                local members = {}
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

local function hasAnyModifier(unit, modList)
    if not unit or not unit.HasModifier then return false end
    for i = 1, #modList do
        if unit:HasModifier(modList[i]) then return true end
    end
    return false
end

local function hasIncomingEnemyWindup(team, loc, radius)
    if not EI or not EI.GetThreatAt then return false end
    local th = EI.GetThreatAt(team, loc, radius or 1000)
    return th ~= nil and (th.windingUpDisables or 0) >= 1
end

local function hasBkbPierceCancelNearby(team, loc, enemies)
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(loc, e:GetLocation()) <= 950 then
            if BKB_PIERCE_CANCEL_HEROES[e:GetUnitName() or ""] then
                return true
            end
            if e.FindItemSlot and (e:FindItemSlot("item_abyssal_blade") >= 0 or e:FindItemSlot("item_basher") >= 0) then
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- PART 1: Game-Condition-Driven Conditional Itemization for Mastered Heroes
-- Called by adaptive_items.lua -> returns prioritized item recommendations:
--   { { item = string, priority = number, reason = string }, ... }
--------------------------------------------------------------------------------
function HM.EvaluateMasteryItems(bot, posRole, enemyHeroes, itemCounts)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return {} end
    local name = bot:GetUnitName() or ""
    if not MASTERED_HEROES[name] then return {} end

    local team = bot:GetTeam()
    local st = MS.GetState(team)
    local posture = (st and st.posture) or "EVEN"
    local now = getNow()

    enemyHeroes = enemyHeroes or {}
    itemCounts  = itemCounts  or {}

    local function countSet(setTbl)
        local n = 0
        for h, _ in pairs(enemyHeroes) do
            if setTbl[h] then n = n + 1 end
        end
        return n
    end

    local nMagic      = countSet(HEAVY_MAGIC_ENEMIES)
    local nIllusion   = countSet(ILLUSION_ZOO_ENEMIES)
    local nHighArmor  = countSet(HIGH_ARMOR_OR_TEMPO_ENEMIES)
    local nSilence    = countSet(SILENCE_CATCH_ENEMIES) + (itemCounts["item_orchid"] or 0) + (itemCounts["item_bloodthorn"] or 0)
    local nJump       = countSet(JUMP_ASSASSIN_ENEMIES)
    local nRangedPhys = countSet(RANGED_PHYS_CARRIES)
    local nSaves      = (itemCounts["item_ghost"] or 0) + (itemCounts["item_glimmer_cape"] or 0)
                      + (itemCounts["item_aeon_disk"] or 0) + (itemCounts["item_cyclone"] or 0)
    if enemyHeroes["npc_dota_hero_necrolyte"] or enemyHeroes["npc_dota_hero_pugna"]
        or enemyHeroes["npc_dota_hero_windrunner"] or enemyHeroes["npc_dota_hero_omniknight"] then
        nSaves = nSaves + 1
    end

    local recs = {}
    local function add(item, priority, reason)
        table.insert(recs, { item = item, priority = priority, reason = reason })
    end

    -- 1. JUGGERNAUT (Pos 1 Carry)
    if name == "npc_dota_hero_juggernaut" then
        if nIllusion >= 1 or (posture ~= "BEHIND" and nHighArmor == 0) then
            add("item_bfury", 96, "jugg_bfury_vs_zoo_or_scaling")
        else
            add("item_mjollnir", 96, "jugg_mjollnir_vs_armor_or_tempo")
        end
        if nSilence >= 1 or nMagic >= 2 then
            add("item_manta", 94, "jugg_manta_dispel_silence")
        end
        if nSaves >= 1 then
            add("item_nullifier", 95, "jugg_nullifier_vs_ghost_glimmer_saves")
        end
        if enemyHeroes["npc_dota_hero_doom_bringer"] or enemyHeroes["npc_dota_hero_legion_commander"]
            or enemyHeroes["npc_dota_hero_beastmaster"] or enemyHeroes["npc_dota_hero_bane"] then
            add("item_sphere", 92, "jugg_linkens_vs_bkb_pierce_lock")
        end
        if posture == "DOMINATING" and now >= 1200 then
            add("item_ultimate_scepter", 88, "jugg_aghs_swiftslash_snowball")
        elseif posture == "BEHIND" then
            add("item_skadi", 89, "jugg_skadi_survivability_from_behind")
        end

    -- 2. EMBER SPIRIT (Pos 2 Mid)
    elseif name == "npc_dota_hero_ember_spirit" then
        if nSilence >= 1 then
            add("item_cyclone", 98, "ember_euls_dispel_silence_roots")
            add("item_black_king_bar", 93, "ember_bkb_vs_chain_lockdown")
        end
        if nMagic >= 2 then
            add("item_mage_slayer", 95, "ember_mage_slayer_vs_magic_burst")
            add("item_shivas_guard", 88, "ember_shivas_teamfight_armor")
        end
        if posture == "DOMINATING" and nSilence == 0 then
            add("item_desolator", 92, "ember_deso_sleight_snowball")
            add("item_ultimate_scepter", 89, "ember_aghs_long_range_remnant")
        else
            add("item_gungnir", 90, "ember_gleipnir_sleight_catch_farm")
        end

    -- 3. PUCK (Pos 2 Mid)
    elseif name == "npc_dota_hero_puck" then
        add("item_blink", 97, "puck_blink_phase_shift_escape_and_initiate")
        if nSilence >= 1 or nJump >= 2 then
            add("item_cyclone", 96, "puck_euls_survive_silence_jump")
        end
        if enemyHeroes["npc_dota_hero_doom_bringer"] or enemyHeroes["npc_dota_hero_legion_commander"] then
            add("item_sphere", 94, "puck_linkens_vs_instant_lock")
        end
        if posture == "DOMINATING" and now >= 1200 then
            add("item_ultimate_scepter", 92, "puck_aghs_dream_coil_rapid_fire")
            add("item_sheepstick", 90, "puck_hex_late_pickoff")
        elseif nMagic >= 2 or nIllusion >= 1 then
            add("item_shivas_guard", 89, "puck_shivas_aoe_control")
        else
            add("item_devastator", 91, "puck_parasma_burst_tempo")
        end

    -- 4. MARS (Pos 3 Offlane)
    elseif name == "npc_dota_hero_mars" then
        add("item_blink", 99, "mars_blink_arena_spear_core")
        add("item_black_king_bar", 96, "mars_bkb_uninterruptible_arena")
        if nMagic >= 2 then
            add("item_pipe", 92, "mars_pipe_vs_heavy_magic")
        elseif nRangedPhys >= 2 or nIllusion >= 1 then
            add("item_crimson_guard", 91, "mars_crimson_vs_phys_illusions")
        elseif posture == "DOMINATING" then
            add("item_desolator", 90, "mars_deso_rebuke_snowball")
        end
        if now >= 1500 then
            add("item_refresher", 93, "mars_refresher_double_arena")
        end

    -- 5. AXE (Pos 3 Offlane)
    elseif name == "npc_dota_hero_axe" then
        add("item_blade_mail", 99, "axe_blademail_call_core")
        add("item_blink", 98, "axe_blink_call_initiation")
        if nMagic >= 2 then
            add("item_eternal_shroud", 94, "axe_shroud_vs_magic_burst")
            add("item_black_king_bar", 93, "axe_bkb_clean_call_and_dunk")
        elseif nRangedPhys >= 2 or nIllusion >= 1 then
            add("item_crimson_guard", 92, "axe_crimson_vs_phys_swarm")
            add("item_shivas_guard", 89, "axe_shivas_armor_antiheal")
        else
            add("item_black_king_bar", 93, "axe_bkb_midgame_teamfight")
        end
        if now >= 1500 then
            add("item_ultimate_scepter", 88, "axe_aghs_manta_call_armor")
        end

    -- 6. ORACLE (Pos 4/5 Master Support)
    elseif name == "npc_dota_hero_oracle" then
        if nJump >= 1 or posture == "BEHIND" then
            add("item_glimmer_cape", 98, "oracle_glimmer_survive_and_save")
            add("item_aeon_disk", 95, "oracle_aeon_never_die_before_false_promise")
        else
            add("item_holy_locket", 96, "oracle_locket_2x_false_promise_heal")
            add("item_glimmer_cape", 94, "oracle_glimmer_save_core")
        end
        add("item_force_staff", 93, "oracle_force_reposition_save")
        if enemyHeroes["npc_dota_hero_doom_bringer"] or enemyHeroes["npc_dota_hero_legion_commander"]
            or enemyHeroes["npc_dota_hero_bane"] or enemyHeroes["npc_dota_hero_beastmaster"] then
            add("item_lotus_orb", 92, "oracle_lotus_reflect_single_target")
        else
            add("item_aether_lens", 90, "oracle_aether_backline_false_promise_range")
        end
    end

    return recs
end

--------------------------------------------------------------------------------
-- PART 2: Hero-Specific Pro-Level Combat & Survival Mechanics
-- Returns: used (bool), actionTag (string|nil)
--------------------------------------------------------------------------------

-- 1. JUGGERNAUT MASTERY: Spin-TP, Reactive Spin-Dispel, Isolated Omnislash, Safe Healing Ward
local function executeJuggernaut(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local now = getNow()
    local mem = getMem(bot)

    local enemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1100, false, BOT_MODE_NONE) or {}
    local spin    = getReadyAbility(bot, "juggernaut_blade_fury")
    local ward    = getReadyAbility(bot, "juggernaut_healing_ward")
    local omni    = getReadyAbility(bot, "juggernaut_omni_slash")
    local tp      = U.GetTPScroll(bot)

    -- A. Spin-TP Step 2: if we JUST popped Spin for Spin-TP, IMMEDIATELY channel TP to Fountain!
    if now < mem.spinTpUntil and bot:HasModifier("modifier_juggernaut_blade_fury") and tp then
        mem.spinTpUntil = -999
        bot:Action_UseAbilityOnLocation(tp, U.GetTeamFountain(team))
        return true, "jugg_spin_tp_channel"
    end

    -- B. Spin-TP Step 1: Under threat (<48% HP or outnumbered 1v2+) AND NO BKB-piercing cancel nearby!
    if spin and tp and #enemies >= 1 and (hpPct < 0.48 or (#enemies >= 2 and #allies <= 1)) then
        if not hasBkbPierceCancelNearby(team, bLoc, enemies) then
            mem.spinTpUntil = now + 1.5
            bot:Action_UseAbility(spin)
            return true, "jugg_spin_tp_initiate"
        end
    end

    -- C. Reactive Spin-Dispel / Projectile Dodge (silence, root, Vessel, or incoming spell windup!)
    if spin and #enemies >= 1 then
        local incomingWindup = hasIncomingEnemyWindup(team, bLoc, 1050)
        local projDanger = U.GetIncomingProjectileDanger(bot)
        local hasBadDebuff = bot:IsSilenced() or (bot.IsRooted and bot:IsRooted())
            or hasAnyModifier(bot, PURGEABLE_ALLY_DEBUFFS)
        if hasBadDebuff or (projDanger and hpPct < 0.65)
            or (incomingWindup and hpPct < 0.78) then
            bot:Action_UseAbility(spin)
            return true, "jugg_reactive_spin_dispel_dodge"
        end
    end

    -- D. Pro Omnislash Discipline: clean isolated priority target (<= 2 enemy creeps near target, no Ghost/Aeon/Grave!)
    if omni and #enemies >= 1 and not bot:HasModifier("modifier_juggernaut_blade_fury") then
        local eCreeps = bot:GetNearbyLaneCreeps(1000, true) or {}
        local bestT, bestScore = nil, -9999
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 420
            and not hasAnyModifier(e, { "modifier_item_ghost_state", "modifier_item_aeon_disk_buff", "modifier_necrolyte_sadist_active", "modifier_pugna_decrepify" }) then
                -- Count creeps near target (too many creeps steals Omnislash bounces!)
                local nearC = 0
                for ci = 1, #eCreeps do
                    if U.IsValidEnemy(eCreeps[ci]) and U.Dist2D(e:GetLocation(), eCreeps[ci]:GetLocation()) <= 450 then
                        nearC = nearC + 1
                    end
                end
                local eHpPct = U.GetHealthPct(e)
                local cleanTarget = (nearC <= 2) or (eHpPct < 0.25)
                if cleanTarget then
                    local sc = 120 - nearC * 28 + (1.0 - eHpPct) * 55
                    if hpPct < 0.38 then sc = sc + 45 end -- Clutch invulnerable Omnislash turn!
                    if sc > bestScore then bestScore = sc; bestT = e end
                end
            end
        end
        if bestT and (hpPct < 0.40 or U.GetHealthPct(bestT) < 0.78 or #enemies >= 2) then
            bot:Action_UseAbilityOnEntity(omni, bestT)
            return true, "jugg_clean_isolated_omnislash"
        end
    end

    -- E. Safe Backline Healing Ward (dropped behind team away from enemies so it doesn't get 1-shotted!)
    if ward and (bot:GetMana() or 0) >= 140 then
        local injuredAllies = 0
        for i = 1, #allies do
            if U.IsValidUnit(allies[i]) and U.GetHealthPct(allies[i]) < 0.72 then
                injuredAllies = injuredAllies + 1
            end
        end
        if hpPct < 0.65 or injuredAllies >= 2 then
            local safeWardLoc = U.PointTowards(bLoc, U.GetTeamFountain(team), 300)
            bot:Action_UseAbilityOnLocation(ward, safeWardLoc)
            return true, "jugg_safe_backline_healing_ward"
        end
    end

    return false, nil
end

-- 2. EMBER SPIRIT MASTERY: Sleight->Chains Combo, Sleight Dodge, Safety Remnant Escape, Flame Guard
local function executeEmberSpirit(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local now = getNow()
    local mem = getMem(bot)

    local enemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1100, false, BOT_MODE_NONE) or {}
    local chains  = getReadyAbility(bot, "ember_spirit_searing_chains")
    local sleight = getReadyAbility(bot, "ember_spirit_sleight_of_fist")
    local guard   = getReadyAbility(bot, "ember_spirit_flame_guard")
    local fireRem = getReadyAbility(bot, "ember_spirit_fire_remnant")
    local actRem  = getReadyAbility(bot, "ember_spirit_activate_fire_remnant")

    -- A. Mid-Sleight Instant Searing Chains (W -> Q guaranteed long-range root!)
    if chains and bot:HasModifier("modifier_ember_spirit_sleight_of_fist_caster") then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 420 then
                bot:Action_UseAbility(chains)
                return true, "ember_sleight_chains_combo"
            end
        end
    end

    -- B. Safety Remnant Emergency Escape (when low HP or outnumbered with active remnant!)
    local hasActiveRemnant = bot:HasModifier("modifier_ember_spirit_fire_remnant_timer") or (now - mem.safetyRemnantAt) < 40
    if actRem and hasActiveRemnant and #enemies >= 1 and (hpPct < 0.34 or (hpPct < 0.48 and #enemies >= #allies + 2)) then
        bot:Action_UseAbilityOnLocation(actRem, U.GetTeamFountain(team))
        mem.safetyRemnantAt = -999
        return true, "ember_safety_remnant_escape"
    end

    -- C. Sleight-of-Fist Projectile Dodge (invulnerability frames against incoming stuns/nukes!)
    if sleight and (U.GetIncomingProjectileDanger(bot) or hasIncomingEnemyWindup(team, bLoc, 900)) and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.Dist2D(bLoc, e:GetLocation()) <= 720 then
                bot:Action_UseAbilityOnLocation(sleight, e:GetLocation())
                return true, "ember_sleight_projectile_dodge"
            end
        end
    end

    -- D. Proactive Safety Remnant behind the fight before diving in!
    if fireRem and (not hasActiveRemnant) and #enemies >= 2 and hpPct >= 0.45 and hpPct <= 0.85 then
        local charges = (fireRem.GetCurrentCharges and fireRem:GetCurrentCharges()) or 1
        if charges >= 2 then
            local safeBack = U.PointTowards(bLoc, U.GetTeamFountain(team), 1200)
            mem.safetyRemnantAt = now
            bot:Action_UseAbilityOnLocation(fireRem, safeBack)
            return true, "ember_drop_safety_remnant"
        end
    end

    -- E. Sleight -> Chains Initiation onto high-value enemy (starts W when Q is also ready!)
    if sleight and chains and #enemies >= 1 and hpPct >= 0.45 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 720 then
                bot:Action_UseAbilityOnLocation(sleight, e:GetLocation())
                return true, "ember_sleight_initiate_for_chains"
            end
        end
    end

    -- F. Reactive Flame Guard vs magic burst
    if guard and #enemies >= 1 and (hpPct < 0.82 or hasIncomingEnemyWindup(team, bLoc, 1000)) then
        bot:Action_UseAbility(guard)
        return true, "ember_reactive_flame_guard"
    end

    return false, nil
end

-- 3. PUCK MASTERY: 0.04s Phase Shift Dodge, Phase->Blink Escape, Blink->Rift->Coil + Safety Orb
local function executePuck(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local now = getNow()
    local mem = getMem(bot)

    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local orb     = getReadyAbility(bot, "puck_illusory_orb")
    local rift    = getReadyAbility(bot, "puck_waning_rift")
    local phase   = getReadyAbility(bot, "puck_phase_shift")
    local jaunt   = getReadyAbility(bot, "puck_ethereal_jaunt")
    local coil    = getReadyAbility(bot, "puck_dream_coil")
    local blink   = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_arcane_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")

    -- A. Phase Shift -> Instant Blink Out! (Pro Puck untouchable escape!)
    if bot:HasModifier("modifier_puck_phase_shift") then
        if blink and (hpPct < 0.55 or #enemies >= 2) then
            local safeBlink = U.PointTowards(bLoc, U.GetTeamFountain(team), 1150)
            bot:Action_UseAbilityOnLocation(blink, safeBlink)
            return true, "puck_phase_shift_blink_escape"
        end
        if jaunt and (now - mem.orbEscapeAt) <= 3.0 and (now - mem.orbEscapeAt) >= 0.8 then
            bot:Action_UseAbility(jaunt)
            mem.orbEscapeAt = -999
            return true, "puck_phase_shift_jaunt_escape"
        end
        return false, nil
    end

    -- B. 0.04s Frame-Tight Phase Shift Dodge (incoming targeted projectile OR enemy spell windup!)
    if phase and #enemies >= 1 then
        local projDanger = U.GetIncomingProjectileDanger(bot)
        if projDanger or hasIncomingEnemyWindup(team, bLoc, 1000) then
            bot:Action_UseAbility(phase)
            return true, "puck_instant_phase_shift_dodge"
        end
    end

    -- C. Blink -> Waning Rift (instant AoE silence!) -> Dream Coil Initiation on >=2 enemies or mobile core!
    if coil and rift and #enemies >= 1 and hpPct >= 0.55 and (#allies >= 2 or #enemies == 1) then
        local cLoc, cCnt, cList = findBestCluster(enemies, 400, 1200, bLoc)
        local highMobTarget = nil
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and HIGH_MOBILITY_COIL_TARGETS[e:GetUnitName() or ""]
            and not U.IsInvulnerableOrProtected(e) and U.Dist2D(bLoc, e:GetLocation()) <= 1150 then
                highMobTarget = e
                break
            end
        end

        local targetLoc = (cCnt >= 2 and cLoc) or (highMobTarget and highMobTarget:GetLocation()) or nil
        if targetLoc then
            local distT = U.Dist2D(bLoc, targetLoc)
            -- Step 1: Blink right into the cluster if out of Waning Rift range
            if blink and distT > 420 and distT <= 1180 then
                bot:Action_UseAbilityOnLocation(blink, targetLoc)
                return true, "puck_blink_initiate_combo"
            end
            -- Step 2: Waning Rift FIRST (instant silence so enemies can't press BKB!)
            if distT <= 420 then
                bot:Action_UseAbilityOnLocation(rift, targetLoc)
                return true, "puck_waning_rift_silence_setup"
            end
        end
    end

    -- D. Dream Coil follow-up immediately after Waning Rift (or on >=2 clustered enemies in cast range 750!)
    if coil and #enemies >= 1 then
        local cLoc, cCnt, cList = findBestCluster(enemies, 400, 760, bLoc)
        if cCnt >= 2 and cLoc then
            bot:Action_UseAbilityOnLocation(coil, cLoc)
            CC.RegisterDisable(bot, cList[1], "root", 4.0, 0.1)
            return true, "puck_multi_dream_coil"
        elseif #enemies == 1 and U.IsValidEnemy(enemies[1]) and HIGH_MOBILITY_COIL_TARGETS[enemies[1]:GetUnitName() or ""]
            and U.Dist2D(bLoc, enemies[1]:GetLocation()) <= 750 and #allies >= 2 then
            bot:Action_UseAbilityOnLocation(coil, enemies[1]:GetLocation())
            CC.RegisterDisable(bot, enemies[1], "root", 4.0, 0.1)
            return true, "puck_mobility_lock_dream_coil"
        end
    end

    -- E. Throw Escape Illusory Orb toward safety when low HP / surrounded (sets up Phase -> Jaunt!)
    if orb and #enemies >= 2 and hpPct < 0.48 then
        local escLoc = U.PointTowards(bLoc, U.GetTeamFountain(team), 1200)
        mem.orbEscapeAt = now
        bot:Action_UseAbilityOnLocation(orb, escLoc)
        return true, "puck_safety_orb_out"
    end

    return false, nil
end

-- 4. MARS MASTERY: BKB->Blink->Arena->Spear-into-Wall->God's Rebuke + Bulwark Toggle
local function executeMars(bot)
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)
    local now = getNow()
    local mem = getMem(bot)

    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local spear   = getReadyAbility(bot, "mars_spear")
    local rebuke  = getReadyAbility(bot, "mars_gods_rebuke")
    local arena   = getReadyAbility(bot, "mars_arena_of_blood")
    local bulwark = bot.GetAbilityByName and bot:GetAbilityByName("mars_bulwark") or nil
    local blink   = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")
    local bkb     = U.FindActiveItem(bot, "item_black_king_bar")

    -- A. Arena-Active Spear-Into-Wall Pin! (Guarantees 2.8s Spear stun onto Arena wall!)
    if spear and mem.arenaCenter and now < mem.arenaUntil and #enemies >= 1 then
        local bestPinTarget = nil
        local bestDist = 9999
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(e:GetLocation(), mem.arenaCenter) <= 560 then
                local d = U.Dist2D(bLoc, e:GetLocation())
                if d <= 900 and d < bestDist then
                    bestDist = d
                    bestPinTarget = e
                end
            end
        end
        if bestPinTarget then
            -- Aim Spear straight through target outward toward Arena rim so it ALWAYS pins to the wall!
            local tLoc = bestPinTarget:GetLocation()
            local dx = tLoc.x - mem.arenaCenter.x
            local dy = tLoc.y - mem.arenaCenter.y
            local len = math.sqrt(dx * dx + dy * dy)
            local aimLoc = (len >= 20)
                and Vector(tLoc.x + (dx / len) * 280, tLoc.y + (dy / len) * 280, tLoc.z)
                or tLoc
            bot:Action_UseAbilityOnLocation(spear, aimLoc)
            CC.RegisterDisable(bot, bestPinTarget, "stun", 2.6, 0.25)
            return true, "mars_arena_spear_wall_pin"
        end
    end

    -- B. BKB -> Blink -> Arena of Blood Initiation onto >=2 enemies (or isolated non-BKB core!)
    if arena and #enemies >= 1 and hpPct >= 0.45 and (#allies >= 2 or #enemies >= 2) then
        local cLoc, cCnt, cList = findBestCluster(enemies, 480, 1250, bLoc)
        if cCnt >= 2 and cLoc then
            local distC = U.Dist2D(bLoc, cLoc)
            -- Pre-pop BKB if enemy has ready instant disable at cluster
            local threat = EI.GetThreatAt(team, cLoc, 900)
            if bkb and threat and threat.readyDisables >= 1 and distC <= 1200 and not bot:HasModifier("modifier_black_king_bar_immune") then
                bot:Action_UseAbility(bkb)
                return true, "mars_bkb_before_arena"
            end
            if blink and distC > 480 and distC <= 1180 then
                bot:Action_UseAbilityOnLocation(blink, cLoc)
                return true, "mars_blink_for_arena"
            end
            if distC <= 520 then
                mem.arenaCenter = cLoc
                mem.arenaUntil  = now + 6.5
                bot:Action_UseAbilityOnLocation(arena, cLoc)
                return true, "mars_arena_of_blood_initiate"
            end
        end
    end

    -- C. Instant God's Rebuke burst inside Arena / onto stunned enemies
    if rebuke and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= 480 then
                bot:Action_UseAbilityOnLocation(rebuke, e:GetLocation())
                return true, "mars_gods_rebuke_combo"
            end
        end
    end

    -- D. Smart Bulwark Toggle (ON when tanking ranged phys carries while low/retreating; OFF when attacking!)
    if bulwark and (not bulwark.GetLevel or bulwark:GetLevel() > 0) and bulwark.GetToggleState then
        local isOn = bulwark:GetToggleState()
        local rangedCarryNear = false
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and RANGED_PHYS_CARRIES[enemies[i]:GetUnitName() or ""]
            and U.Dist2D(bLoc, enemies[i]:GetLocation()) <= 950 then
                rangedCarryNear = true
                break
            end
        end
        local shouldToggleOn = rangedCarryNear and hpPct < 0.45 and (#enemies >= #allies)
        if shouldToggleOn and not isOn then
            bot:Action_UseAbility(bulwark)
            return true, "mars_bulwark_on_vs_ranged"
        elseif (not shouldToggleOn) and isOn then
            bot:Action_UseAbility(bulwark)
            return true, "mars_bulwark_off_for_dps"
        end
    end

    return false, nil
end

-- 5. AXE MASTERY: Frame-Tight Culling Blade Execute (Pierces Grave!) + Blink->Blade Mail->Call
local function executeAxe(bot)
    local bLoc = bot:GetLocation()
    local hpPct = U.GetHealthPct(bot)

    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1200, false, BOT_MODE_NONE) or {}
    local call    = getReadyAbility(bot, "axe_berserkers_call")
    local hunger  = getReadyAbility(bot, "axe_battle_hunger")
    local cull    = getReadyAbility(bot, "axe_culling_blade")
    local blink   = U.FindActiveItem(bot, "item_blink") or U.FindActiveItem(bot, "item_overwhelming_blink")
    local bm      = U.FindActiveItem(bot, "item_blade_mail")

    -- A. Frame-Tight Culling Blade Execute! (Pierces Shallow Grave, False Promise & BKB!)
    if cull and #enemies >= 1 then
        local lvl = (cull.GetLevel and cull:GetLevel()) or 1
        local thresh = (lvl >= 3 and 450) or (lvl == 2 and 350) or 250
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and (e:GetHealth() or 9999) <= thresh
            and U.Dist2D(bLoc, e:GetLocation()) <= 450 then
                bot:Action_UseAbilityOnEntity(cull, e)
                return true, "axe_culling_blade_execute"
            end
        end
    end

    -- B. Blink -> Blade Mail -> Berserker's Call Combo (loves BKB-active carries & >=2 clusters!)
    if call and #enemies >= 1 and hpPct >= 0.42 then
        -- Check if we already have >=2 enemies OR a BKB-active enemy carry in Call radius (310u)!
        local inCallCnt = 0
        local bkbCarryInCall = false
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsInvulnerable()
            and U.Dist2D(bLoc, e:GetLocation()) <= 310 then
                inCallCnt = inCallCnt + 1
                if e:HasModifier("modifier_black_king_bar_immune") then
                    bkbCarryInCall = true
                end
            end
        end
        if inCallCnt >= 2 or bkbCarryInCall or (inCallCnt >= 1 and #allies >= 2) then
            if bm then
                bot:Action_UseAbility(bm) -- Pop Blade Mail first (0 castpoint!)
            end
            bot:Action_UseAbility(call)
            return true, "axe_blademail_berserkers_call"
        end

        -- Blink onto >=2 clustered enemies or isolated enemy core within Blink range!
        if blink and (#allies >= 2 or #enemies == 1) then
            local cLoc, cCnt = findBestCluster(enemies, 290, 1180, bLoc)
            local blinkTarget = (cCnt >= 2 and cLoc) or nil
            if not blinkTarget then
                for i = 1, #enemies do
                    local e = enemies[i]
                    if U.IsValidEnemy(e) and U.IsRealHero(e) and e:HasModifier("modifier_black_king_bar_immune")
                    and U.Dist2D(bLoc, e:GetLocation()) <= 1180 then
                        blinkTarget = e:GetLocation()
                        break
                    end
                end
            end
            if blinkTarget and U.Dist2D(bLoc, blinkTarget) > 310 then
                if bm then bot:Action_UseAbility(bm) end
                bot:Action_UseAbilityOnLocation(blink, blinkTarget)
                return true, "axe_blink_initiate_call"
            end
        end
    end

    -- C. Battle Hunger on fleeing / low-HP enemy hero
    if hunger and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:HasModifier("modifier_axe_battle_hunger")
            and U.Dist2D(bLoc, e:GetLocation()) <= 750 and U.GetHealthPct(e) < 0.70 then
                bot:Action_UseAbilityOnEntity(hunger, e)
                return true, "axe_battle_hunger_chase"
            end
        end
    end

    return false, nil
end

-- 6. ORACLE MASTERY: Lethal False Promise + 2x Heal Stacking, Fate's Edict Save/Disarm, Anti-Grief E->Q Purge
local function executeOracle(bot)
    local bLoc = bot:GetLocation()
    local now = getNow()
    local mem = getMem(bot)

    local allies  = bot:GetNearbyHeroes(1300, false, BOT_MODE_NONE) or {}
    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local qPurge  = getReadyAbility(bot, "oracle_fortunes_end")
    local wEdict  = getReadyAbility(bot, "oracle_fates_edict")
    local eFlames = getReadyAbility(bot, "oracle_purifying_flames")
    local rProm   = getReadyAbility(bot, "oracle_false_promise")
    local locket  = U.FindActiveItem(bot, "item_holy_locket")
    local greaves = U.FindActiveItem(bot, "item_guardian_greaves") or U.FindActiveItem(bot, "item_mekansm")

    -- A. PRIORITY 1: Stack 2x Heals (Purifying Flames + Locket/Greaves) onto ANY False-Promised ally!
    for i = 1, #allies do
        local a = allies[i]
        if U.IsValidUnit(a) and U.IsRealHero(a) and a:HasModifier("modifier_oracle_false_promise_timer") then
            if eFlames and U.Dist2D(bLoc, a:GetLocation()) <= 900 then
                bot:Action_UseAbilityOnEntity(eFlames, a)
                return true, "oracle_false_promise_2x_flames_heal"
            end
            if locket and U.Dist2D(bLoc, a:GetLocation()) <= 550 then
                bot:Action_UseAbilityOnEntity(locket, a)
                return true, "oracle_false_promise_locket_heal"
            end
            if greaves and U.Dist2D(bLoc, a:GetLocation()) <= 1050 then
                bot:Action_UseAbility(greaves)
                return true, "oracle_false_promise_greaves_heal"
            end
        end
    end

    -- B. PRIORITY 2: Clutch Lethal False Promise Save (combat_math urgency -> never wasted on full-HP allies!)
    if rProm and #enemies >= 1 then
        local bestSave, bestUrg = nil, 0
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 1050
            and not a:HasModifier("modifier_oracle_false_promise_timer")
            and not a:HasModifier("modifier_dazzle_shallow_grave") then
                local aHp = U.GetHealthPct(a)
                local urg = CM.EvaluateAllySaveUrgency(a, enemies, 2.5)
                if urg.urgentSave or aHp < 0.30 or (aHp < 0.42 and U.IsHardDisabled(a)) then
                    local sc = (1.0 - aHp) * 100 + (urg.urgentSave and 60 or 0) + ((a ~= bot) and 25 or 0)
                    if sc > bestUrg then bestUrg = sc; bestSave = a end
                end
            end
        end
        if bestSave then
            bot:Action_UseAbilityOnEntity(rProm, bestSave)
            return true, "oracle_clutch_false_promise_save"
        end
    end

    -- C. PRIORITY 3: Purifying Flames Kill-Secure on low-HP enemies (NEVER heals full-HP enemies!)
    if eFlames and #enemies >= 1 then
        local lvl = (eFlames.GetLevel and eFlames:GetLevel()) or 1
        local dmg = (lvl * 90) * 0.72 -- after base 25% magic resist
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and (e:GetHealth() or 9999) <= dmg
            and U.Dist2D(bLoc, e:GetLocation()) <= 850 then
                bot:Action_UseAbilityOnEntity(eFlames, e)
                return true, "oracle_flames_kill_secure"
            end
        end
    end

    -- D. PRIORITY 4: Fortune's End -> Purge Enemy Buffs / Purge Recent Flames HoT / Dispel Silenced Ally!
    if qPurge then
        -- 1. Dispel a silenced/rooted/Vesseled ally core!
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.Dist2D(bLoc, a:GetLocation()) <= 850
            and (a:IsSilenced() or hasAnyModifier(a, PURGEABLE_ALLY_DEBUFFS)) then
                bot:Action_UseAbilityOnEntity(qPurge, a)
                return true, "oracle_fortunes_end_dispel_ally"
            end
        end
        -- 2. Purge key enemy buffs (Ghost, Windrun, Guardian Angel, Surge, Overpower, Flames HoT!)
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= 850
            and (hasAnyModifier(e, PURGEABLE_ENEMY_BUFFS) or (mem.lastFlamesTarget == e and (now - mem.lastFlamesAt) <= 2.5)) then
                bot:Action_UseAbilityOnEntity(qPurge, e)
                mem.lastFlamesTarget = nil
                return true, "oracle_fortunes_end_purge_enemy_buff"
            end
        end
    end

    -- E. PRIORITY 5: Fate's Edict -> 100% Magic Resistance on threatened ally OR Disarm enemy right-click carry!
    if wEdict and #enemies >= 1 then
        -- Disarm active enemy right-click carry in fight!
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 800
            and (RANGED_PHYS_CARRIES[e:GetUnitName() or ""] or (e.GetAttackDamage and e:GetAttackDamage() >= 135)) then
                bot:Action_UseAbilityOnEntity(wEdict, e)
                return true, "oracle_fates_edict_disarm_carry"
            end
        end
        -- Magic-shield an ally targeted by magic nukers!
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) and U.GetHealthPct(a) < 0.65
            and U.Dist2D(bLoc, a:GetLocation()) <= 800 then
                bot:Action_UseAbilityOnEntity(wEdict, a)
                return true, "oracle_fates_edict_magic_save_ally"
            end
        end
    end

    -- F. PRIORITY 6: Anti-Grief E -> Q Burst Combo (ONLY cast Flames on non-lethal enemy when Q is ready to purge!)
    if eFlames and qPurge and #enemies >= 1 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
            and U.Dist2D(bLoc, e:GetLocation()) <= 820 and U.GetHealthPct(e) < 0.72 then
                mem.lastFlamesTarget = e
                mem.lastFlamesAt = now
                bot:Action_UseAbilityOnEntity(eFlames, e)
                return true, "oracle_flames_into_purge_burst"
            end
        end
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- Public Entrypoint: Execute Signature Hero Mastery Mechanics (0.04s combat tick)
--------------------------------------------------------------------------------
function HM.ExecuteMasteryMechanics(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false, nil end
    if U.IsHardDisabled(bot) or (bot.IsChanneling and bot:IsChanneling()) then return false, nil end

    local name = bot:GetUnitName() or ""
    if name == "npc_dota_hero_juggernaut" then
        return executeJuggernaut(bot)
    elseif name == "npc_dota_hero_ember_spirit" then
        return executeEmberSpirit(bot)
    elseif name == "npc_dota_hero_puck" then
        return executePuck(bot)
    elseif name == "npc_dota_hero_mars" then
        return executeMars(bot)
    elseif name == "npc_dota_hero_axe" then
        return executeAxe(bot)
    elseif name == "npc_dota_hero_oracle" then
        return executeOracle(bot)
    end
    return false, nil
end

return HM
