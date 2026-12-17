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
    "item_daedalus", "item_greater_crit", "item_butterfly", "item_heart", "item_assault",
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

    -- Wait until post-starting-items (~7:30+) unless forced (e.g. unit tests)
    if not force and now < 7.5 * 60 then
        return nil
    end

    local bKey = getBotKey(bot)
    local st = botState[bKey]
    if not st then
        st = { lastEval = -999, injected = {}, count = 0 }
        botState[bKey] = st
    end

    if not force and (now - st.lastEval) < 12.0 then
        return nil
    end
    st.lastEval = now

    -- Allow up to 4 adaptive game-condition & counter injections across early->mid->late!
    local maxAdapt = 4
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

            -- Insert cleanly BEHIND any active in-progress item (never overwrite rev[#rev] mid-purchase!)
            local hasActiveTop = (bot.currBuyingItemInPurchaseList ~= nil and rev[#rev] == bot.currBuyingItemInPurchaseList)
            local insertIdx = hasActiveTop and #rev or (#rev + 1)
            if now < 15 * 60 and #rev >= 2 then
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

return AI
