--------------------------------------------------------------------------------
-- ImmortalAI: Matchup-Adaptive Counter Itemization (Zero-Cheat / FoW-Legal)
--
-- Dynamically injects high-impact counter items into each bot's purchase queue
-- based on enemy draft (public scoreboard) and legally observed enemy items
-- (from enemy_intel.lua):
--   - MKB vs evasion (PA, WR, Brew, Butterfly, Radiance, Halberd)
--   - Silver Edge vs passives (Bristle, Huskar, Timber, Spectre, PA, Tide, DK)
--   - Spirit Vessel / Skadi / Shiva's vs healing/regen (Huskar, Alch, Morph, Necro, Oracle, Dazzle, Bex)
--   - Nullifier vs Ghost/Aeon/Glimmer/Force/Necro/WR/Pugna/Omni
--   - Pipe of Insight (team-unique) vs heavy magic drafts
--   - Crimson Guard (team-unique) vs illusions/summons/fast physical
--   - Early BKB / Lotus Orb / Manta / Linken's vs heavy CC, silences, BKB-pierce
--   - Heaven's Halberd vs right-click carries
--   - Gem of True Sight (team-unique) vs invis threats late-game
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local AI = {}

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local function setOf(list)
    local t = {}
    for i = 1, #list do t[list[i]] = true end
    return t
end

--------------------------------------------------------------------------------
-- 1. Threat Categorization Tables (Enemy Heroes & Observed Items)
--------------------------------------------------------------------------------
local EVASION_HEROES = setOf({
    "npc_dota_hero_phantom_assassin",
    "npc_dota_hero_windrunner",
    "npc_dota_hero_brewmaster",
    "npc_dota_hero_riki",
    "npc_dota_hero_arc_warden",
    "npc_dota_hero_tinker",
})

local PASSIVE_BREAK_HEROES = setOf({
    "npc_dota_hero_bristleback",
    "npc_dota_hero_huskar",
    "npc_dota_hero_shredder",
    "npc_dota_hero_spectre",
    "npc_dota_hero_phantom_assassin",
    "npc_dota_hero_tidehunter",
    "npc_dota_hero_dragon_knight",
    "npc_dota_hero_viper",
    "npc_dota_hero_abaddon",
    "npc_dota_hero_enchantress",
    "npc_dota_hero_mars",
})

local HEAL_REGEN_HEROES = setOf({
    "npc_dota_hero_huskar",
    "npc_dota_hero_alchemist",
    "npc_dota_hero_morphling",
    "npc_dota_hero_necrolyte",
    "npc_dota_hero_oracle",
    "npc_dota_hero_dazzle",
    "npc_dota_hero_wisp",
    "npc_dota_hero_abaddon",
    "npc_dota_hero_chen",
    "npc_dota_hero_enchantress",
    "npc_dota_hero_undying",
    "npc_dota_hero_death_prophet",
    "npc_dota_hero_bloodseeker",
    "npc_dota_hero_pugna",
    "npc_dota_hero_shredder",
    "npc_dota_hero_largo",
    "npc_dota_hero_bex",
})

local NULLIFIER_HEROES = setOf({
    "npc_dota_hero_necrolyte",
    "npc_dota_hero_windrunner",
    "npc_dota_hero_pugna",
    "npc_dota_hero_omniknight",
    "npc_dota_hero_oracle",
    "npc_dota_hero_ursa",
    "npc_dota_hero_monkey_king",
    "npc_dota_hero_abaddon",
    "npc_dota_hero_dark_seer",
})

local HEAVY_MAGIC_HEROES = setOf({
    "npc_dota_hero_zuus",
    "npc_dota_hero_leshrac",
    "npc_dota_hero_lina",
    "npc_dota_hero_invoker",
    "npc_dota_hero_skywrath_mage",
    "npc_dota_hero_sand_king",
    "npc_dota_hero_venomancer",
    "npc_dota_hero_jakiro",
    "npc_dota_hero_queenofpain",
    "npc_dota_hero_puck",
    "npc_dota_hero_earthshaker",
    "npc_dota_hero_pugna",
    "npc_dota_hero_necrolyte",
    "npc_dota_hero_phoenix",
    "npc_dota_hero_tinker",
    "npc_dota_hero_dark_seer",
    "npc_dota_hero_disruptor",
    "npc_dota_hero_death_prophet",
    "npc_dota_hero_storm_spirit",
    "npc_dota_hero_bex",
})

local ILLUSION_OR_SWARM_HEROES = setOf({
    "npc_dota_hero_phantom_lancer",
    "npc_dota_hero_lycan",
    "npc_dota_hero_broodmother",
    "npc_dota_hero_naga_siren",
    "npc_dota_hero_chaos_knight",
    "npc_dota_hero_gyrocopter",
    "npc_dota_hero_windrunner",
    "npc_dota_hero_weaver",
    "npc_dota_hero_terrorblade",
    "npc_dota_hero_visage",
    "npc_dota_hero_beastmaster",
    "npc_dota_hero_clinkz",
    "npc_dota_hero_luna",
    "npc_dota_hero_meepo",
})

local SINGLE_TARGET_LOCK_HEROES = setOf({
    "npc_dota_hero_legion_commander",
    "npc_dota_hero_doom_bringer",
    "npc_dota_hero_batrider",
    "npc_dota_hero_bane",
    "npc_dota_hero_beastmaster",
    "npc_dota_hero_spirit_breaker",
    "npc_dota_hero_bloodseeker",
    "npc_dota_hero_bex",
})

local SILENCE_OR_DEBUFF_HEROES = setOf({
    "npc_dota_hero_silencer",
    "npc_dota_hero_drow_ranger",
    "npc_dota_hero_skywrath_mage",
    "npc_dota_hero_death_prophet",
    "npc_dota_hero_riki",
    "npc_dota_hero_night_stalker",
    "npc_dota_hero_puck",
    "npc_dota_hero_bounty_hunter",
    "npc_dota_hero_slardar",
    "npc_dota_hero_treant",
    "npc_dota_hero_bex",
})

local INVIS_HEROES = setOf({
    "npc_dota_hero_riki",
    "npc_dota_hero_clinkz",
    "npc_dota_hero_nyx_assassin",
    "npc_dota_hero_bounty_hunter",
    "npc_dota_hero_mirana",
    "npc_dota_hero_weaver",
    "npc_dota_hero_sand_king",
    "npc_dota_hero_treant",
    "npc_dota_hero_invoker",
})

local RIGHT_CLICK_THREATS = setOf({
    "npc_dota_hero_huskar",
    "npc_dota_hero_ursa",
    "npc_dota_hero_troll_warlord",
    "npc_dota_hero_sven",
    "npc_dota_hero_phantom_assassin",
    "npc_dota_hero_sniper",
    "npc_dota_hero_drow_ranger",
    "npc_dota_hero_medusa",
    "npc_dota_hero_slark",
    "npc_dota_hero_templar_assassin",
    "npc_dota_hero_clinkz",
    "npc_dota_hero_muerta",
    "npc_dota_hero_terrorblade",
})

local TEAM_UNIQUE_ITEMS = setOf({
    "item_pipe",
    "item_crimson_guard",
    "item_spirit_vessel",
    "item_lotus_orb",
    "item_gem",
    "item_shivas_guard",
})

local RIGHT_CLICK_CARRIES = setOf({
    "npc_dota_hero_antimage", "npc_dota_hero_bloodseeker", "npc_dota_hero_chaos_knight",
    "npc_dota_hero_clinkz", "npc_dota_hero_drow_ranger", "npc_dota_hero_faceless_void",
    "npc_dota_hero_gyrocopter", "npc_dota_hero_juggernaut", "npc_dota_hero_life_stealer",
    "npc_dota_hero_luna", "npc_dota_hero_medusa", "npc_dota_hero_monkey_king",
    "npc_dota_hero_morphling", "npc_dota_hero_muerta", "npc_dota_hero_naga_siren",
    "npc_dota_hero_phantom_assassin", "npc_dota_hero_phantom_lancer", "npc_dota_hero_razor",
    "npc_dota_hero_riki", "npc_dota_hero_shadow_fiend", "npc_dota_hero_slark",
    "npc_dota_hero_sniper", "npc_dota_hero_spectre", "npc_dota_hero_sven",
    "npc_dota_hero_templar_assassin", "npc_dota_hero_terrorblade", "npc_dota_hero_troll_warlord",
    "npc_dota_hero_ursa", "npc_dota_hero_weaver", "npc_dota_hero_windrunner",
    "npc_dota_hero_wraith_king", "npc_dota_hero_skeleton_king", "npc_dota_hero_dragon_knight",
    "npc_dota_hero_lina", "npc_dota_hero_alchemist", "npc_dota_hero_marci",
})

--------------------------------------------------------------------------------
-- 2. State (per-team reservations & per-bot injection tracking)
--------------------------------------------------------------------------------
local teamReserved = {}  -- teamReserved[team][itemName] = botKey
local botState     = {}  -- botState[botKey] = { lastEval = -999, injected = {}, count = 0 }

function AI.ResetForTest()
    teamReserved = {}
    botState = {}
end

local function getBotKey(bot)
    local pid = bot.GetPlayerID and bot:GetPlayerID() or nil
    if pid ~= nil then return "pid_" .. tostring(pid) end
    return bot:GetUnitName()
end

local function getEnemyTeamRosterAndItems(team)
    local enemyHeroes = {}
    local itemCounts = {}

    -- Public scoreboard enemy roster (100% fair)
    if GetTeamPlayers and GetOpposingTeam and GetSelectedHeroName then
        local opp = GetOpposingTeam()
        local pids = GetTeamPlayers(opp) or {}
        for i = 1, #pids do
            local hName = GetSelectedHeroName(pids[i])
            if hName and hName ~= "" then
                enemyHeroes[hName] = true
            end
        end
    end

    -- Legally observed enemy heroes & items from enemy_intel
    local intel = EI.GetAllKnownEnemyIntel(team)
    for hName, _ in pairs(intel.heroes) do
        enemyHeroes[hName] = true
    end
    for itName, cnt in pairs(intel.itemCounts) do
        itemCounts[itName] = cnt
    end

    -- Also check currently visible enemy heroes directly (in case Update wasn't called yet)
    if GetUnitList then
        local vis = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #vis do
            local e = vis[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) then
                enemyHeroes[e:GetUnitName()] = true
            end
        end
    end

    return enemyHeroes, itemCounts
end

local function countMatching(setA, setB)
    local n = 0
    for k, _ in pairs(setA) do
        if setB[k] then n = n + 1 end
    end
    return n
end

local function botAlreadyHasOrQueued(bot, itemName)
    if bot.FindItemSlot and bot:FindItemSlot(itemName) >= 0 then
        return true
    end
    if bot.currBuyingItemInPurchaseList == itemName then
        return true
    end
    local rev = bot.purchaseListInReverseOrder
    if rev then
        for i = 1, #rev do
            if rev[i] == itemName then return true end
        end
    end
    return false
end

local function teamAlreadyHasOrReserved(team, botKey, itemName)
    if teamReserved[team] and teamReserved[team][itemName] and teamReserved[team][itemName] ~= botKey then
        return true
    end
    if GetUnitList then
        local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and U.IsRealHero(a) then
                if a.FindItemSlot and a:FindItemSlot(itemName) >= 0 then
                    return true
                end
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 3. Recommend Counter Items for This Hero + Role + Matchup
-- Returns ordered list of { item = "item_...", priority = number, reason = string }
--------------------------------------------------------------------------------
function AI.RecommendCounterItems(bot, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return {} end

    local team = bot:GetTeam()
    local bKey = getBotKey(bot)
    local hName = bot:GetUnitName()
    posRole = posRole or 3
    local now = getNow()

    local enemyHeroes, enemyItems = getEnemyTeamRosterAndItems(team)
    local recs = {}
    local isCore = (posRole <= 3)
    local isCarry = (posRole == 1 or posRole == 2 or RIGHT_CLICK_CARRIES[hName])

    local function consider(itemName, priority, reason)
        if botAlreadyHasOrQueued(bot, itemName) then return end
        if TEAM_UNIQUE_ITEMS[itemName] and teamAlreadyHasOrReserved(team, bKey, itemName) then
            return
        end
        recs[#recs + 1] = { item = itemName, priority = priority, reason = reason }
    end

    -- 1. True Strike (MKB) vs Evasion
    local evasionCount = countMatching(enemyHeroes, EVASION_HEROES)
    local evasionItems = (enemyItems["item_butterfly"] or 0)
        + (enemyItems["item_radiance"] or 0)
        + (enemyItems["item_heavens_halberd"] or 0)
    if isCarry and (evasionCount >= 1 or evasionItems >= 1) then
        consider("item_monkey_king_bar", 98 + evasionCount * 6 + evasionItems * 8, "counter_evasion")
    end

    -- 2. Break (Silver Edge) vs High-Impact Passives
    local breakCount = countMatching(enemyHeroes, PASSIVE_BREAK_HEROES)
    if isCore and breakCount >= 1 and (isCarry or posRole == 3) then
        consider("item_silver_edge", 86 + breakCount * 5, "counter_passives_break")
    end

    -- 3. Anti-Heal (Spirit Vessel / Skadi / Shiva's Guard)
    local healCount = countMatching(enemyHeroes, HEAL_REGEN_HEROES)
    local healItems = (enemyItems["item_satanic"] or 0) + (enemyItems["item_heart"] or 0)
    if healCount >= 1 or healItems >= 1 then
        if posRole == 3 or posRole == 4 then
            consider("item_spirit_vessel", 92 + healCount * 5, "counter_heal_vessel")
        elseif isCarry then
            consider("item_skadi", 86 + healCount * 5, "counter_heal_skadi")
        elseif posRole == 2 then
            consider("item_shivas_guard", 84 + healCount * 5, "counter_heal_shiva")
        end
    end

    -- 4. Nullifier vs Save/Ghost/Aeon/Glimmer/Force
    local nullHeroCount = countMatching(enemyHeroes, NULLIFIER_HEROES)
    local nullItemCount = (enemyItems["item_ghost"] or 0)
        + (enemyItems["item_aeon_disk"] or 0)
        + (enemyItems["item_glimmer_cape"] or 0)
        + (enemyItems["item_force_staff"] or 0)
        + (enemyItems["item_cyclone"] or 0)
        + (enemyItems["item_ethereal_blade"] or 0)
    if isCarry and (now >= 18 * 60 or nullItemCount >= 1) and (nullHeroCount >= 1 or nullItemCount >= 2) then
        consider("item_nullifier", 85 + nullItemCount * 6 + nullHeroCount * 4, "counter_defensive_buffs")
    end

    -- 5. Pipe of Insight vs Heavy Magic Draft (Team-unique, Pos 3/4/5)
    local magicCount = countMatching(enemyHeroes, HEAVY_MAGIC_HEROES)
    if (posRole == 3 or posRole == 4 or posRole == 5) and magicCount >= 2 then
        consider("item_pipe", 90 + magicCount * 4, "counter_heavy_magic")
    end

    -- 6. Crimson Guard vs Illusions / Summons / Fast Physical (Team-unique, Pos 3)
    local swarmCount = countMatching(enemyHeroes, ILLUSION_OR_SWARM_HEROES)
    if posRole == 3 and swarmCount >= 1 then
        consider("item_crimson_guard", 89 + swarmCount * 5, "counter_physical_swarm")
    end

    -- 7. Early BKB vs Heavy Magic + Disables (Pos 1/2/3)
    if isCore and magicCount >= 3 then
        consider("item_black_king_bar", 98, "counter_heavy_cc_magic")
    end

    -- 8. Linken's Sphere vs BKB-Piercing Single-Target Lock (Duel, Doom, Lasso, Bex)
    local lockCount = countMatching(enemyHeroes, SINGLE_TARGET_LOCK_HEROES)
    if (posRole == 1 or posRole == 2) and lockCount >= 1 then
        consider("item_sphere", 87 + lockCount * 5, "counter_bkb_pierce_single_target")
    end

    -- 9. Dispel: Lotus Orb (Pos 3/4) or Manta Style (Agi/Core) vs Silences & Debuffs
    local silCount = countMatching(enemyHeroes, SILENCE_OR_DEBUFF_HEROES)
    local orchidCount = (enemyItems["item_orchid"] or 0) + (enemyItems["item_bloodthorn"] or 0)
    if silCount >= 1 or orchidCount >= 1 then
        if posRole == 3 or posRole == 4 then
            consider("item_lotus_orb", 84 + silCount * 4 + orchidCount * 6, "counter_silence_debuffs_lotus")
        elseif isCarry then
            consider("item_manta", 83 + silCount * 4 + orchidCount * 8, "counter_silence_manta")
        end
    end

    -- 10. Heaven's Halberd vs Right-Click Carry (Pos 3/4)
    local rcCount = countMatching(enemyHeroes, RIGHT_CLICK_THREATS)
    if (posRole == 3 or posRole == 4) and rcCount >= 2 then
        consider("item_heavens_halberd", 82 + rcCount * 3, "counter_right_click_disarm")
    end

    -- 11. Gem of True Sight vs Invis Threats (past 20:00, Pos 3/4/5, team-unique)
    local invisCount = countMatching(enemyHeroes, INVIS_HEROES)
    local invisItems = (enemyItems["item_invis_sword"] or 0)
        + (enemyItems["item_silver_edge"] or 0)
        + (enemyItems["item_glimmer_cape"] or 0)
    if (posRole == 3 or posRole == 4 or posRole == 5) and now >= 20 * 60 and (invisCount >= 1 or invisItems >= 2) then
        consider("item_gem", 86 + invisCount * 5, "counter_invis_gem")
    end

    -- 12. Signature Hero Mastery Game-Condition Itemization (21 mastered heroes)
    local okHM, HM = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_mastery")
    if okHM and HM and HM.EvaluateMasteryItems then
        local mRecs = HM.EvaluateMasteryItems(bot, posRole, enemyHeroes, enemyItems)
        for i = 1, #mRecs do
            consider(mRecs[i].item, mRecs[i].priority, mRecs[i].reason)
        end
    end

    -- 13. Dedicated Per-Hero Role & Game-Condition Itemization (ALL 129 heroes!)
    local okHPE, HPE = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
    if okHPE and HPE and HPE.EvaluateHeroItems then
        local okRecs, hRecs = pcall(HPE.EvaluateHeroItems, bot, posRole, enemyHeroes, enemyItems)
        if okRecs and hRecs then
            for i = 1, #hRecs do
                consider(hRecs[i].item, hRecs[i].priority, hRecs[i].reason)
            end
        end
    end

    table.sort(recs, function(a, b) return a.priority > b.priority end)
    return recs
end

--------------------------------------------------------------------------------
-- 4. Inject Top Counter Item Into bot.purchaseListInReverseOrder Safely
-- Remember: OHA pops items from the END (#list) of purchaseListInReverseOrder!
--------------------------------------------------------------------------------
local REPLACEABLE_LUXURY_ITEMS = setOf({
    "item_greater_crit", "item_butterfly", "item_heart", "item_assault",
    "item_desolator", "item_mjollnir", "item_bloodthorn", "item_satanic",
    "item_skadi", "item_monkey_king_bar", "item_radiance", "item_rapier",
    "item_sange_and_yasha", "item_moon_shard",
})

local STARTING_SKIP_ITEMS = setOf({
    "item_tango", "item_flask", "item_clarity", "item_faerie_fire",
    "item_enchanted_mango", "item_blood_grenade", "item_branches",
    "item_quelling_blade", "item_magic_stick", "item_circlet",
    "item_slippers", "item_gauntlets", "item_mantle", "item_wind_lace",
    "item_ring_of_protection", "item_ring_of_basilius",
})

-- If a hero was assigned an off-role (e.g. Pos 4 Lina, Pos 1 Abaddon, Pos 2 Earthshaker),
-- smoothly swap its remaining mid/late purchase queue once to its dedicated role build
-- WITHOUT clobbering any active in-progress item or re-buying starting items!
function AI.SyncRoleBuildIfOffRole(bot, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) or not posRole then return false end
    local bKey = getBotKey(bot)
    local st = botState[bKey]
    if not st then
        st = { lastEval = -999, injected = {}, count = 0, syncedRole = false }
        botState[bKey] = st
    end
    if st.syncedRole then return false end
    st.syncedRole = true

    local okHPE, HPE = pcall(require, GetScriptDirectory() .. "/ImmortalAI/hero_playstyle_engine")
    if not (okHPE and HPE and HPE.GetHeroProfile and HPE.BuildRolePurchaseList) then return false end
    local okP, prof = pcall(HPE.GetHeroProfile, bot)
    if not okP or not prof or prof.primaryRole == posRole then return false end

    local okL, newList = pcall(HPE.BuildRolePurchaseList, bot, posRole, "EVEN")
    if okL and newList and #newList >= 4 then
        local filtered = {}
        for i = 1, #newList do
            local it = newList[i]
            local alreadyOwned = bot.FindItemSlot and (bot:FindItemSlot(it) >= 0) or false
            if not STARTING_SKIP_ITEMS[it] and not alreadyOwned then
                filtered[#filtered + 1] = it
            end
        end
        if #filtered >= 3 then
            local rev = {}
            for i = 1, #filtered do
                rev[i] = filtered[#filtered - i + 1]
            end
            -- Preserve any currently-buying item on top so item_purchase_generic finishes cleanly!
            if bot.currBuyingItemInPurchaseList then
                rev[#rev + 1] = bot.currBuyingItemInPurchaseList
            end
            bot.purchaseListInReverseOrder = rev
            return true
        end
    end
    return false
end

function AI.AdaptPurchaseList(bot, posRole, force)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return nil end
    if not bot.purchaseListInReverseOrder or #bot.purchaseListInReverseOrder == 0 then
        return nil
    end

    local now = getNow()
    -- Sync off-role build once after hero role assignments settle (0:15+)
    if now >= 15 and now <= 180 and posRole then
        AI.SyncRoleBuildIfOffRole(bot, posRole)
    end

    -- Protect core scaling timings! Wait until after 1st core timing (~13:00+ and >=4200 NW for cores,
    -- or 11:00+ for supports) unless forced (e.g. unit tests) so bots NEVER delay Boots + 1st core!
    local nw = (bot.GetNetWorth and bot:GetNetWorth()) or 0
    local minAdaptTime = (posRole and posRole >= 4) and (11.0 * 60) or (13.0 * 60)
    if not force and (now < minAdaptTime or ((posRole or 3) <= 3 and nw < 4200)) then
        return nil
    end

    local bKey = getBotKey(bot)
    local st = botState[bKey]
    if not st then
        st = { lastEval = -999, injected = {}, count = 0 }
        botState[bKey] = st
    end

    if not force and (now - st.lastEval) < 18.0 then
        return nil
    end
    st.lastEval = now

    -- Cap adaptive counter injections to at most 2 high-impact counter items per game so core
    -- scaling progression is never bloated or derailed!
    local maxAdapt = 2
    if st.count >= maxAdapt then
        return nil
    end

    local recs = AI.RecommendCounterItems(bot, posRole)
    if #recs == 0 then return nil end

    local team = bot:GetTeam()
    for i = 1, #recs do
        local pick = recs[i]
        if not st.injected[pick.item] then
            local rev = bot.purchaseListInReverseOrder
            -- Slot replacement: if >=4 items remain, drop the latest luxury item (closest to index 1)
            local replacedItem = nil
            if #rev >= 4 then
                for ri = 1, #rev - 1 do
                    local cand = rev[ri]
                    if REPLACEABLE_LUXURY_ITEMS[cand] and cand ~= pick.item and not st.injected[cand] then
                        replacedItem = cand
                        table.remove(rev, ri)
                        break
                    end
                end
            end

            -- Insert cleanly BEHIND any active in-progress item AND behind early core scaling items
            -- (before 20:00, place behind top 2 queued items if >=3 remain so 1st core is NEVER delayed!)
            local hasActiveTop = (bot.currBuyingItemInPurchaseList ~= nil and rev[#rev] == bot.currBuyingItemInPurchaseList)
            local insertIdx = hasActiveTop and #rev or (#rev + 1)
            if (not force) and now < 20 * 60 and #rev >= 3 then
                insertIdx = math.min(insertIdx, #rev - 1)
            elseif now < 15 * 60 and #rev >= 2 then
                insertIdx = math.min(insertIdx, #rev)
            end
            table.insert(rev, insertIdx, pick.item)

            st.injected[pick.item] = true
            st.count = st.count + 1
            if TEAM_UNIQUE_ITEMS[pick.item] then
                teamReserved[team] = teamReserved[team] or {}
                teamReserved[team][pick.item] = bKey
            end
            pick.replaced = replacedItem
            return pick
        end
    end

    return nil
end

--------------------------------------------------------------------------------
-- 5. Pro Lane Sustain Itemization (Zero Small-Item Bloat!)
--    Mimics pro Dota 2 players in laning (0-10 min) WITHOUT delaying core timings:
--      1. Build-Path Sustain Acceleration (ZERO wasted gold!): checks the hero's
--         next 3 planned items in `purchaseListInReverseOrder` and buys their own
--         sustain component early (Ring of Health, Helm of Iron Will, Ring of Regen,
--         Morbid Mask, Ring of Protection, Sobi Mask).
--      2. Strict Off-Build Lane Mitigation Cap: at most ONE cheap matchup item
--         (<= 225g) per game — Magic Stick vs true spell-spammers (ONLY if Wand/Stick
--         is NOT already queued!) OR Raindrop vs magic burst OR Ring of Protection
--         on Pos 3/4/5 vs physical bullies. Pos 1/2 carries NEVER buy random off-build
--         rings that delay Boots / Battle Fury / Maelstrom!
--      3. Smart Consumable Cap: max 2 extra lane consumables total (emergency Salve
--         <35% HP or 1 extra Tango <60% HP before 6:30) — NO endless consumable drain!
--
-- Returns: nil OR { item = string, reason = string, isBuildPath = bool, isSecret = bool }
--------------------------------------------------------------------------------
local SPELL_SPAM_LANERS = setOf({
    "npc_dota_hero_bristleback", "npc_dota_hero_batrider", "npc_dota_hero_zuus",
    "npc_dota_hero_skywrath_mage", "npc_dota_hero_phantom_assassin", "npc_dota_hero_lina",
    "npc_dota_hero_shredder", "npc_dota_hero_leshrac", "npc_dota_hero_undying",
    "npc_dota_hero_venomancer", "npc_dota_hero_pugna", "npc_dota_hero_warlock",
    "npc_dota_hero_necrolyte", "npc_dota_hero_shadow_demon", "npc_dota_hero_silencer",
    "npc_dota_hero_bex",
})

local PHYSICAL_HARASS_LANERS = setOf({
    "npc_dota_hero_drow_ranger", "npc_dota_hero_sniper", "npc_dota_hero_templar_assassin",
    "npc_dota_hero_weaver", "npc_dota_hero_clinkz", "npc_dota_hero_windrunner",
    "npc_dota_hero_huskar", "npc_dota_hero_viper", "npc_dota_hero_ursa",
    "npc_dota_hero_monkey_king", "npc_dota_hero_furion", "npc_dota_hero_slardar",
    "npc_dota_hero_vengefulspirit", "npc_dota_hero_hoodwink", "npc_dota_hero_snapfire",
    "npc_dota_hero_muerta", "npc_dota_hero_razor", "npc_dota_hero_marci",
    "npc_dota_hero_dawnbreaker", "npc_dota_hero_phantom_assassin",
})

-- Ordered by lane sustain impact when already present in the hero's upcoming build
local BUILD_PATH_SUSTAIN_PARTS = {
    { item = "item_ring_of_health",     kind = "hp",    maxHpPct = 0.78, secret = true  },
    { item = "item_helm_of_iron_will",  kind = "hp",    maxHpPct = 0.78, secret = false },
    { item = "item_ring_of_regen",      kind = "hp",    maxHpPct = 0.76, secret = false },
    { item = "item_lifesteal",          kind = "hp",    maxHpPct = 0.74, secret = false },
    { item = "item_ring_of_protection", kind = "armor", maxHpPct = 0.76, secret = false },
    { item = "item_sobi_mask",          kind = "mp",    maxMpPct = 0.40, secret = false },
    { item = "item_ring_of_basilius",   kind = "mp",    maxMpPct = 0.40, secret = false },
}

local function safeCost(itemName)
    if GetItemCost then
        local ok, c = pcall(GetItemCost, itemName)
        if ok and type(c) == "number" and c > 0 then return c end
    end
    local fallback = {
        item_ring_of_health = 700, item_helm_of_iron_will = 975,
        item_ring_of_regen = 175, item_lifesteal = 900,
        item_ring_of_protection = 175, item_sobi_mask = 175,
        item_ring_of_basilius = 425, item_magic_stick = 200,
        item_infused_raindrop = 225, item_tango = 90,
        item_flask = 110, item_clarity = 50,
    }
    return fallback[itemName] or 200
end

local function ownsAnySlot(bot, itemName)
    if not bot or not bot.GetItemInSlot then return false end
    for slot = 0, 14 do
        local it = bot:GetItemInSlot(slot)
        if it ~= nil and it.GetName and it:GetName() == itemName then
            return true
        end
    end
    return false
end

local function collectUpcomingBasicComponents(bot, staticItemTable)
    local needed = {}
    local rev = bot and bot.purchaseListInReverseOrder or nil
    if not rev or #rev == 0 then return needed end

    local okRV, RV = pcall(require, GetScriptDirectory() .. "/ImmortalAI/recipe_verifier")
    -- Scan ONLY next 3 upcoming items so we accelerate immediate build path, not 35-min luxury items!
    local startIdx = #rev
    local endIdx = math.max(1, #rev - 2)
    for i = startIdx, endIdx, -1 do
        local target = rev[i]
        if target then
            needed[target] = true
            if okRV and RV and RV.ExpandFullBasicRecipe then
                local leaves = RV.ExpandFullBasicRecipe(target, staticItemTable)
                for j = 1, #leaves do
                    needed[leaves[j]] = true
                end
            end
        end
    end
    return needed
end

function AI.EvaluateProLaneSustain(bot, posRole, staticItemTable)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return nil end

    local now = getNow()
    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)
    local gold = (bot.GetGold and bot:GetGold()) or 0
    local hpRegen = (bot.GetHealthRegen and bot:GetHealthRegen()) or 2.5

    local hasBottleCharges = false
    if ownsAnySlot(bot, "item_bottle") and bot.FindItemSlot then
        local sl = bot:FindItemSlot("item_bottle")
        if sl and sl >= 0 then
            local bIt = bot:GetItemInSlot(sl)
            if bIt and bIt.GetCurrentCharges and (bIt:GetCurrentCharges() or 0) > 0 then
                hasBottleCharges = true
            end
        end
    end

    -- Detect nearby lane enemy archetypes (1600u visible lane opponents)
    local nearEnemies = (bot.GetNearbyHeroes and bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE)) or {}
    local hasSpellSpammer, hasPhysHarasser = false, false
    for i = 1, #nearEnemies do
        local e = nearEnemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local en = e:GetUnitName() or ""
            if SPELL_SPAM_LANERS[en] then hasSpellSpammer = true end
            if PHYSICAL_HARASS_LANERS[en] then hasPhysHarasser = true end
        end
    end

    -- 1. PRO BUILD-PATH SUSTAIN ACCELERATION (Zero wasted gold — buys sustain part from our own next 3 items!)
    local upcomingParts = collectUpcomingBasicComponents(bot, staticItemTable)
    for i = 1, #BUILD_PATH_SUSTAIN_PARTS do
        local spec = BUILD_PATH_SUSTAIN_PARTS[i]
        if upcomingParts[spec.item] and not ownsAnySlot(bot, spec.item) then
            local wantIt = false
            if spec.kind == "hp" and hpPct < spec.maxHpPct and hpRegen <= 11 then
                wantIt = true
            elseif spec.kind == "armor" and (hasPhysHarasser or hpPct < 0.72) then
                wantIt = true
            elseif spec.kind == "mp" and mpPct < spec.maxMpPct then
                wantIt = true
            end
            local c = safeCost(spec.item)
            if wantIt and gold >= c then
                local isSec = spec.secret
                if IsItemPurchasedFromSecretShop then
                    local okS, sRes = pcall(IsItemPurchasedFromSecretShop, spec.item)
                    if okS and type(sRes) == "boolean" then isSec = sRes end
                end
                return {
                    item = spec.item,
                    reason = "build_path_sustain_" .. spec.item,
                    isBuildPath = true,
                    isSecret = isSec,
                }
            end
        end
    end

    -- 2. STRICTLY CAPPED MATCHUP LANE MITIGATION (MAX 1 off-build small item per game!)
    --    Never stack Stick + Raindrop + Ring of Protection + Ring of Regen off-build and stall scaling!
    local offBuildUsed = bot._immortalOffBuildLaneBuys or 0
    if offBuildUsed < 1 then
        -- 2a. Magic Stick vs spell spammers in lane (ONLY if Magic Stick/Wand isn't already owned or queued!)
        if hasSpellSpammer
            and not ownsAnySlot(bot, "item_magic_stick")
            and not ownsAnySlot(bot, "item_magic_wand")
            and not upcomingParts["item_magic_stick"]
            and not upcomingParts["item_magic_wand"]
        then
            local c = safeCost("item_magic_stick")
            if gold >= c and hpPct < 0.78 then
                return { item = "item_magic_stick", reason = "lane_counter_spell_spam_stick", isBuildPath = false, isSecret = false }
            end
        end

        -- 2b. Infused Raindrop at 3:00+ vs spell harass / burst nukers (225g)
        if hasSpellSpammer and now >= 180 and now <= 9 * 60 and not ownsAnySlot(bot, "item_infused_raindrop") then
            local stockOk = true
            if GetItemStockCount then
                local okSt, cnt = pcall(GetItemStockCount, "item_infused_raindrop")
                if okSt and type(cnt) == "number" and cnt <= 0 then stockOk = false end
            end
            if stockOk and gold >= safeCost("item_infused_raindrop") and hpPct < 0.72 then
                return { item = "item_infused_raindrop", reason = "lane_counter_magic_raindrop", isBuildPath = false, isSecret = false }
            end
        end

        -- 2c. Ring of Protection (+2 Armor, 175g) vs physical harass (only when genuinely pressured <70% HP;
        --     never on Pos 2 mids who rush Bottle/Boots/Core!)
        if hasPhysHarasser and (posRole or 3) ~= 2 and now <= 8 * 60
            and not ownsAnySlot(bot, "item_ring_of_protection")
            and not ownsAnySlot(bot, "item_buckler")
            and not ownsAnySlot(bot, "item_vladmir")
            and not ownsAnySlot(bot, "item_soul_ring")
            and hpPct < 0.70 and gold >= safeCost("item_ring_of_protection") then
            return { item = "item_ring_of_protection", reason = "lane_counter_physical_armor", isBuildPath = false, isSecret = false }
        end

        -- 2d. Ring of Regen (175g) ONLY on Pos 4/5 supports taking heavy harass (never delay Pos 1/2/3 core!)
        local hasRegenItem = ownsAnySlot(bot, "item_ring_of_regen") or ownsAnySlot(bot, "item_ring_of_health")
            or ownsAnySlot(bot, "item_headdress") or ownsAnySlot(bot, "item_helm_of_iron_will")
            or ownsAnySlot(bot, "item_tranquil_boots") or hasBottleCharges
        if (posRole == 4 or posRole == 5) and now >= 90 and now <= 7 * 60
            and (not hasRegenItem) and hpPct < 0.62 and hpRegen <= 7.0 and gold >= safeCost("item_ring_of_regen") then
            return { item = "item_ring_of_regen", reason = "lane_sustained_hp_regen", isBuildPath = false, isSecret = false }
        end
    end

    -- 3. STRICTLY CAPPED CONSUMABLE FALLBACK (Max 2 extra lane consumables total — zero gold drain!)
    if hasBottleCharges then return nil end
    local extraConsUsed = bot._immortalExtraConsumables or 0
    if extraConsUsed >= 2 then return nil end

    local hasFlask = ownsAnySlot(bot, "item_flask")
    local hasTango = ownsAnySlot(bot, "item_tango")

    -- Emergency Salve ONLY when critically low (<36% HP)
    if now < 8.5 * 60 and hpPct < 0.36 and not hasFlask and hpRegen <= 11 and gold >= safeCost("item_flask") then
        return { item = "item_flask", reason = "emergency_low_hp_salve", isBuildPath = false, isSecret = false, isConsumable = true }
    end

    -- Single extra Tango set ONLY for heavy early chip (<62% HP before 6:30)
    if now < 6.5 * 60 and hpPct < 0.62 and not hasTango and not hasFlask
        and not (bot.HasModifier and bot:HasModifier("modifier_tango_heal"))
        and hpRegen <= 8.5 and gold >= safeCost("item_tango") then
        return { item = "item_tango", reason = "lane_chip_tango_sustain", isBuildPath = false, isSecret = false, isConsumable = true }
    end

    return nil
end

return AI

