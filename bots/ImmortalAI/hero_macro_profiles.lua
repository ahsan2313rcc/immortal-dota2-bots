--------------------------------------------------------------------------------
-- ImmortalAI: Hero-Specific Macro Profiles & Item-Timing Power Spike Engine
-- Gives every hero distinct Immortal-level macro identity:
--   1. farmStyle   : "ancient_flash" | "elusive_split" | "tempo_battle" | "standard"
--   2. gankStyle   : "pickoff_hunter" | "ult_cd_playmaker" | "core_farmer"
--   3. defendStyle : "waveclear_defender" | "counter_init_defender" | "frontline_defender"
--   4. roshSlayer  : true for early-Roshan cores (Ursa, Huskar, TA, Troll, etc.)
--   5. Item-Timing Power Spikes:
--        - Detects completion of major spike items (BKB, Blink, Battle Fury,
--          Desolator, Orchid, Radiance, Aghs, Gleipnir, Manta, Hex, etc.) ->
--          opens a 90s Team Power-Spike Window to force fights & objectives!
--        - Detects Near-Timing Gold (within 650g of finishing next major core
--          item >= 1800g) -> holds off risky fights to finish the item first!
--   6. Ult-CD Tempo: ult_cd_playmaker heroes fight/smoke when ult is ready and
--      maximize gold/XP farming while ult is on long cooldown.
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

local HMP = {}

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

-- Farm archetypes
local ANCIENT_FLASH_HEROES = setOf({
    "npc_dota_hero_luna", "npc_dota_hero_sven", "npc_dota_hero_gyrocopter",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_medusa", "npc_dota_hero_alchemist",
    "npc_dota_hero_terrorblade", "npc_dota_hero_naga_siren", "npc_dota_hero_tiny",
    "npc_dota_hero_bristleback", "npc_dota_hero_axe", "npc_dota_hero_tidehunter",
    "npc_dota_hero_sand_king", "npc_dota_hero_batrider", "npc_dota_hero_leshrac",
    "npc_dota_hero_nevermore", "npc_dota_hero_storm_spirit", "npc_dota_hero_dragon_knight",
    "npc_dota_hero_magnataur", "npc_dota_hero_kunkka", "npc_dota_hero_primal_beast",
    "npc_dota_hero_troll_warlord", "npc_dota_hero_meepo", "npc_dota_hero_huskar",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_drow_ranger", "npc_dota_hero_sniper",
})

local ELUSIVE_SPLIT_HEROES = setOf({
    "npc_dota_hero_antimage", "npc_dota_hero_weaver", "npc_dota_hero_ember_spirit",
    "npc_dota_hero_void_spirit", "npc_dota_hero_puck", "npc_dota_hero_queenofpain",
    "npc_dota_hero_morphling", "npc_dota_hero_slark", "npc_dota_hero_clinkz",
    "npc_dota_hero_furion", "npc_dota_hero_lycan", "npc_dota_hero_arc_warden",
    "npc_dota_hero_broodmother", "npc_dota_hero_lone_druid", "npc_dota_hero_phantom_lancer",
    "npc_dota_hero_riki", "npc_dota_hero_bounty_hunter", "npc_dota_hero_spectre",
    "npc_dota_hero_tinker", "npc_dota_hero_monkey_king", "npc_dota_hero_windrunner",
    "npc_dota_hero_mirana", "npc_dota_hero_pangolier", "npc_dota_hero_kez",
})

local TEMPO_BATTLE_HEROES = setOf({
    "npc_dota_hero_ursa", "npc_dota_hero_huskar", "npc_dota_hero_slardar",
    "npc_dota_hero_night_stalker", "npc_dota_hero_spirit_breaker", "npc_dota_hero_legion_commander",
    "npc_dota_hero_axe", "npc_dota_hero_mars", "npc_dota_hero_centaur",
    "npc_dota_hero_tusk", "npc_dota_hero_primal_beast", "npc_dota_hero_dawnbreaker",
    "npc_dota_hero_marci", "npc_dota_hero_razor", "npc_dota_hero_viper",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_life_stealer", "npc_dota_hero_juggernaut",
    "npc_dota_hero_chaos_knight", "npc_dota_hero_visage", "npc_dota_hero_death_prophet",
    "npc_dota_hero_shredder", "npc_dota_hero_beastmaster", "npc_dota_hero_brewmaster",
    "npc_dota_hero_bex",
})

-- Gank archetypes
local PICKOFF_HUNTER_HEROES = setOf({
    "npc_dota_hero_storm_spirit", "npc_dota_hero_spirit_breaker", "npc_dota_hero_nyx_assassin",
    "npc_dota_hero_clinkz", "npc_dota_hero_riki", "npc_dota_hero_bounty_hunter",
    "npc_dota_hero_pudge", "npc_dota_hero_legion_commander", "npc_dota_hero_axe",
    "npc_dota_hero_tusk", "npc_dota_hero_earth_spirit", "npc_dota_hero_tiny",
    "npc_dota_hero_puck", "npc_dota_hero_queenofpain", "npc_dota_hero_ember_spirit",
    "npc_dota_hero_void_spirit", "npc_dota_hero_slark", "npc_dota_hero_slardar",
    "npc_dota_hero_night_stalker", "npc_dota_hero_batrider", "npc_dota_hero_lion",
    "npc_dota_hero_shadow_shaman", "npc_dota_hero_skywrath_mage", "npc_dota_hero_marci",
    "npc_dota_hero_hoodwink", "npc_dota_hero_primal_beast", "npc_dota_hero_bloodseeker",
    "npc_dota_hero_bex", "npc_dota_hero_muerta", "npc_dota_hero_ringmaster",
})

local ULT_CD_PLAYMAKER_HEROES = setOf({
    "npc_dota_hero_enigma", "npc_dota_hero_tidehunter", "npc_dota_hero_magnataur",
    "npc_dota_hero_faceless_void", "npc_dota_hero_warlock", "npc_dota_hero_mars",
    "npc_dota_hero_earthshaker", "npc_dota_hero_sand_king", "npc_dota_hero_phoenix",
    "npc_dota_hero_disruptor", "npc_dota_hero_witch_doctor", "npc_dota_hero_crystal_maiden",
    "npc_dota_hero_silencer", "npc_dota_hero_death_prophet", "npc_dota_hero_terrorblade",
    "npc_dota_hero_doom_bringer", "npc_dota_hero_beastmaster", "npc_dota_hero_brewmaster",
    "npc_dota_hero_elder_titan", "npc_dota_hero_winter_wyvern", "npc_dota_hero_treant",
    "npc_dota_hero_dark_seer", "npc_dota_hero_bex", "npc_dota_hero_largo",
})

-- Base / High-Ground Defense archetypes
local WAVECLEAR_DEFENDER_HEROES = setOf({
    "npc_dota_hero_keeper_of_the_light", "npc_dota_hero_jakiro", "npc_dota_hero_lina",
    "npc_dota_hero_sniper", "npc_dota_hero_zuus", "npc_dota_hero_tinker",
    "npc_dota_hero_leshrac", "npc_dota_hero_pugna", "npc_dota_hero_nevermore",
    "npc_dota_hero_medusa", "npc_dota_hero_luna", "npc_dota_hero_gyrocopter",
    "npc_dota_hero_abyssal_underlord", "npc_dota_hero_sand_king", "npc_dota_hero_storm_spirit",
    "npc_dota_hero_ember_spirit", "npc_dota_hero_death_prophet", "npc_dota_hero_grimstroke",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_crystal_maiden", "npc_dota_hero_hoodwink",
    "npc_dota_hero_snapfire", "npc_dota_hero_venomancer", "npc_dota_hero_techies",
    "npc_dota_hero_puck", "npc_dota_hero_kunkka", "npc_dota_hero_invoker",
    "npc_dota_hero_bex", "npc_dota_hero_drow_ranger",
})

local COUNTER_INIT_DEFENDER_HEROES = setOf({
    "npc_dota_hero_enigma", "npc_dota_hero_earthshaker", "npc_dota_hero_tidehunter",
    "npc_dota_hero_magnataur", "npc_dota_hero_axe", "npc_dota_hero_centaur",
    "npc_dota_hero_mars", "npc_dota_hero_sand_king", "npc_dota_hero_faceless_void",
    "npc_dota_hero_winter_wyvern", "npc_dota_hero_disruptor", "npc_dota_hero_warlock",
    "npc_dota_hero_treant", "npc_dota_hero_dark_seer", "npc_dota_hero_elder_titan",
    "npc_dota_hero_phoenix", "npc_dota_hero_rattletrap", "npc_dota_hero_primal_beast",
    "npc_dota_hero_largo", "npc_dota_hero_slardar", "npc_dota_hero_batrider",
})

-- Early Roshan Slayers (can claim Roshan cleanly at 14-20 min with +1/+2 allies)
local ROSH_SLAYER_HEROES = setOf({
    "npc_dota_hero_ursa", "npc_dota_hero_huskar", "npc_dota_hero_templar_assassin",
    "npc_dota_hero_troll_warlord", "npc_dota_hero_slardar", "npc_dota_hero_lycan",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_sven", "npc_dota_hero_juggernaut",
    "npc_dota_hero_life_stealer", "npc_dota_hero_drow_ranger", "npc_dota_hero_clinkz",
    "npc_dota_hero_sniper", "npc_dota_hero_meepo", "npc_dota_hero_lone_druid",
    "npc_dota_hero_alchemist", "npc_dota_hero_terrorblade", "npc_dota_hero_medusa",
    "npc_dota_hero_bloodseeker", "npc_dota_hero_monkey_king", "npc_dota_hero_visage",
    "npc_dota_hero_nevermore", "npc_dota_hero_dragon_knight", "npc_dota_hero_marci",
})

-- Major Power-Spike Items (weight determines fight/objective urgency)
local MAJOR_SPIKE_ITEMS = {
    item_black_king_bar      = { weight = 1.00, label = "BKB" },
    item_blink               = { weight = 0.90, label = "Blink" },
    item_overwhelming_blink  = { weight = 0.85, label = "Overwhelming Blink" },
    item_swift_blink         = { weight = 0.85, label = "Swift Blink" },
    item_arcane_blink        = { weight = 0.85, label = "Arcane Blink" },
    item_bfury               = { weight = 0.65, label = "Battle Fury" },
    item_desolator           = { weight = 0.90, label = "Desolator" },
    item_orchid              = { weight = 0.88, label = "Orchid" },
    item_bloodthorn          = { weight = 0.92, label = "Bloodthorn" },
    item_radiance            = { weight = 0.85, label = "Radiance" },
    item_maelstrom           = { weight = 0.60, label = "Maelstrom" },
    item_mjollnir            = { weight = 0.82, label = "Mjollnir" },
    item_gungir              = { weight = 0.85, label = "Gleipnir" },
    item_ultimate_scepter    = { weight = 0.85, label = "Aghs Scepter" },
    item_manta               = { weight = 0.80, label = "Manta Style" },
    item_echo_sabre          = { weight = 0.72, label = "Echo Sabre" },
    item_harpoon             = { weight = 0.82, label = "Harpoon" },
    item_armlet              = { weight = 0.85, label = "Armlet" },
    item_blade_mail          = { weight = 0.78, label = "Blade Mail" },
    item_invis_sword         = { weight = 0.78, label = "Shadow Blade" },
    item_silver_edge         = { weight = 0.86, label = "Silver Edge" },
    item_spirit_vessel       = { weight = 0.82, label = "Spirit Vessel" },
    item_mekansm             = { weight = 0.82, label = "Mekansm" },
    item_guardian_greaves    = { weight = 0.88, label = "Guardian Greaves" },
    item_pipe                = { weight = 0.85, label = "Pipe of Insight" },
    item_crimson_guard       = { weight = 0.82, label = "Crimson Guard" },
    item_diffusal_blade      = { weight = 0.80, label = "Diffusal Blade" },
    item_disperser           = { weight = 0.85, label = "Disperser" },
    item_butterfly           = { weight = 0.90, label = "Butterfly" },
    item_greater_crit        = { weight = 0.88, label = "Daedalus" },
    item_satanic             = { weight = 0.95, label = "Satanic" },
    item_sheepstick          = { weight = 0.95, label = "Scythe of Vyse" },
    item_abyssal_blade       = { weight = 0.92, label = "Abyssal Blade" },
    item_shivas_guard        = { weight = 0.85, label = "Shiva's Guard" },
    item_refresher           = { weight = 0.95, label = "Refresher Orb" },
    item_heart               = { weight = 0.85, label = "Heart of Tarrasque" },
    item_skadi               = { weight = 0.86, label = "Eye of Skadi" },
    item_hurricane_pike      = { weight = 0.76, label = "Hurricane Pike" },
    item_sange_and_yasha     = { weight = 0.78, label = "Sange & Yasha" },
    item_kaya_and_sange      = { weight = 0.78, label = "Kaya & Sange" },
    item_nullifier           = { weight = 0.86, label = "Nullifier" },
    item_assault             = { weight = 0.88, label = "Assault Cuirass" },
    item_monkey_king_bar     = { weight = 0.82, label = "MKB" },
    item_witch_blade         = { weight = 0.72, label = "Witch Blade" },
    item_devastator          = { weight = 0.85, label = "Parasma" },
    item_phylactery          = { weight = 0.70, label = "Phylactery" },
    item_angels_demise       = { weight = 0.82, label = "Khanda" },
}

-- Per-hero seen spike items & per-team active power-spike window
local knownHeroItems = {} -- [heroKey] = { [itemName] = true }
local teamSpikeState = {} -- [team] = { untilTime, heroName, itemName, weight, startedAt }

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

function HMP.ResetForTest()
    knownHeroItems = {}
    teamSpikeState = {}
end

--------------------------------------------------------------------------------
-- 1. Hero Macro Profile Lookup
--------------------------------------------------------------------------------
function HMP.GetProfile(heroOrName)
    local name = heroOrName
    if type(heroOrName) ~= "string" then
        name = (heroOrName and heroOrName.GetUnitName and heroOrName:GetUnitName()) or ""
    end

    -- Prefer the hero's dedicated playstyle file (`ImmortalAI/heroes/<key>.lua`)!
    local okHPE, HPE = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
    if okHPE and HPE and HPE.GetHeroProfile then
        local okHp, hp = pcall(HPE.GetHeroProfile, name)
        if okHp and hp then
            return {
                heroName     = hp.heroName or name,
                farmStyle    = hp.farmStyle or "standard",
                gankStyle    = hp.gankStyle or "core_farmer",
                defendStyle  = hp.defendStyle or "frontline_defender",
                roshSlayer   = hp.roshSlayer == true,
                towerMelter  = hp.towerMelter == true,
                waveClear    = hp.waveClear == true,
                ultDependent = hp.ultDependent == true,
                archetype    = hp.archetype,
                powerCurve   = hp.powerCurve,
            }
        end
    end

    local farmStyle = "standard"
    if ANCIENT_FLASH_HEROES[name] then
        farmStyle = "ancient_flash"
    elseif ELUSIVE_SPLIT_HEROES[name] then
        farmStyle = "elusive_split"
    elseif TEMPO_BATTLE_HEROES[name] then
        farmStyle = "tempo_battle"
    end

    local gankStyle = "core_farmer"
    if ULT_CD_PLAYMAKER_HEROES[name] then
        gankStyle = "ult_cd_playmaker"
    elseif PICKOFF_HUNTER_HEROES[name] then
        gankStyle = "pickoff_hunter"
    end

    local defendStyle = "frontline_defender"
    if WAVECLEAR_DEFENDER_HEROES[name] then
        defendStyle = "waveclear_defender"
    elseif COUNTER_INIT_DEFENDER_HEROES[name] then
        defendStyle = "counter_init_defender"
    end

    return {
        heroName    = name,
        farmStyle   = farmStyle,
        gankStyle   = gankStyle,
        defendStyle = defendStyle,
        roshSlayer  = ROSH_SLAYER_HEROES[name] == true,
    }
end

--------------------------------------------------------------------------------
-- 2. Ultimate-Cooldown Tempo Helper
-- Returns: (isReadyOrSoon: bool, cooldownRemaining: number)
--------------------------------------------------------------------------------
function HMP.IsKeyUltReady(bot)
    if not U.IsValidUnit(bot) or not bot.GetAbilityInSlot then return true, 0 end
    -- Standard Dota 2 ultimate lives in slot 5 (or slot 3 if 4-ability layout; check highest trained ult)
    local bestUlt = nil
    for _, slot in ipairs({ 5, 3, 4 }) do
        local ab = bot:GetAbilityInSlot(slot)
        if ab and (not ab.IsNull or not ab:IsNull()) then
            local okU, isUlt = pcall(ab.IsUltimate, ab)
            if okU and isUlt then
                bestUlt = ab
                break
            end
        end
    end
    if not bestUlt then return true, 0 end

    local okLvl, lvl = pcall(bestUlt.GetLevel, bestUlt)
    if not okLvl or (lvl or 0) <= 0 then
        return false, 999
    end
    local okPas, isPas = pcall(bestUlt.IsPassive, bestUlt)
    if okPas and isPas then
        return true, 0
    end
    local okCast, castable = pcall(bestUlt.IsFullyCastable, bestUlt)
    if okCast and castable then
        return true, 0
    end
    local okCd, cd = pcall(bestUlt.GetCooldownTimeRemaining, bestUlt)
    cd = (okCd and cd) or 0
    return cd <= 6.0, cd
end

--------------------------------------------------------------------------------
-- 3. Item-Timing Power Spike & Near-Timing Hold Tracker
-- Call regularly for bots; updates team-wide 90s power-spike window when any
-- teammate completes a major timing item (BKB, Blink, Deso, Orchid, Aghs, etc.)
--------------------------------------------------------------------------------
function HMP.UpdateAndGetTimingState(bot)
    local now = getNow()
    local empty = {
        teamSpikeActive = false,
        spikeItem       = nil,
        spikeHero       = nil,
        spikeWeight     = 0,
        spikeRemaining  = 0,
        holdForTiming   = false,
        goldToTiming    = 99999,
        ownSpikeCount   = 0,
        ultReady        = true,
        ultCooldown     = 0,
    }
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return empty end

    local team = bot:GetTeam()
    local heroName = bot:GetUnitName() or "unknown"
    local pid = (bot.GetPlayerID and bot:GetPlayerID()) or heroName
    local key = tostring(team) .. ":" .. tostring(pid)

    local seen = knownHeroItems[key]
    local isFirstScan = (seen == nil)
    if not seen then
        seen = {}
        knownHeroItems[key] = seen
    end

    local ownSpikeCount = 0
    local bestNewItem, bestNewWeight = nil, 0

    for slot = 0, 5 do
        local it = bot.GetItemInSlot and bot:GetItemInSlot(slot) or nil
        if it and (not it.IsNull or not it:IsNull()) then
            local iName = it:GetName() or ""
            local spec = MAJOR_SPIKE_ITEMS[iName]
            if spec then
                ownSpikeCount = ownSpikeCount + 1
                if not seen[iName] then
                    seen[iName] = true
                    -- Trigger a live 90-second power-spike window!
                    -- Allow first-scan trigger only if DotaTime > 120 (real mid-game pickup) OR tests explicitly set GameTime > 0
                    if (not isFirstScan) or (now >= 300) then
                        if spec.weight > bestNewWeight then
                            bestNewWeight = spec.weight
                            bestNewItem = iName
                        end
                    end
                end
            end
        end
    end

    -- Update team spike window if a new high-impact timing just finished
    if bestNewItem then
        local cur = teamSpikeState[team]
        if (not cur) or (now >= (cur.untilTime or 0)) or (bestNewWeight >= (cur.weight or 0)) then
            teamSpikeState[team] = {
                untilTime = now + 90.0,
                startedAt = now,
                heroName  = heroName,
                itemName  = bestNewItem,
                weight    = bestNewWeight,
            }
        end
    end

    -- Check active team power-spike window
    local ts = teamSpikeState[team]
    local teamSpikeActive = false
    local spikeRemaining = 0
    if ts and now < (ts.untilTime or 0) then
        teamSpikeActive = true
        spikeRemaining = ts.untilTime - now
    end

    -- Check Near-Timing Gold Hold: if bot is within 650g of buying its next major item (>= 1800g)
    local holdForTiming = false
    local goldToTiming = 99999
    if bot.GetGold and bot.GetNextItemPurchaseValue then
        local gold = bot:GetGold() or 0
        local nextVal = bot:GetNextItemPurchaseValue() or 0
        if nextVal >= 1800 then
            goldToTiming = math.max(0, nextVal - gold)
            -- Within 650g of completing a core item (and not already sitting on enough gold to buy it)
            if goldToTiming > 0 and goldToTiming <= 650 then
                holdForTiming = true
            end
        end
    end

    local ultReady, ultCd = HMP.IsKeyUltReady(bot)

    return {
        teamSpikeActive = teamSpikeActive,
        spikeItem       = teamSpikeActive and ts.itemName or nil,
        spikeHero       = teamSpikeActive and ts.heroName or nil,
        spikeWeight     = teamSpikeActive and ts.weight or 0,
        spikeRemaining  = spikeRemaining,
        holdForTiming   = holdForTiming,
        goldToTiming    = goldToTiming,
        ownSpikeCount   = ownSpikeCount,
        ultReady        = ultReady,
        ultCooldown     = ultCd,
    }
end

--------------------------------------------------------------------------------
-- 4. Read-Only Team Power Spike Query (safe to call from macro_strategy / roshan)
--------------------------------------------------------------------------------
function HMP.GetTeamSpikeState(team)
    local now = getNow()
    local ts = teamSpikeState[team]
    if ts and now < (ts.untilTime or 0) then
        return {
            active    = true,
            itemName  = ts.itemName,
            heroName  = ts.heroName,
            weight    = ts.weight,
            remaining = ts.untilTime - now,
        }
    end
    return { active = false, itemName = nil, heroName = nil, weight = 0, remaining = 0 }
end

return HMP
