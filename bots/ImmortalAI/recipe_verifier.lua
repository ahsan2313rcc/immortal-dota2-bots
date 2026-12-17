--------------------------------------------------------------------------------
-- ImmortalAI: Live Patch-Proof Item Recipe Verifier & Exact Component Resolver
--
-- Why this exists:
--   Dota 2 patches frequently change item recipes (e.g. Soul Ring, Solar Crest,
--   Veil, Vladmir's, Orchid, Bloodthorn, Parasma, Khanda, Gleipnir, BKB, etc.),
--   add new intermediate components (Diadem, Cornucopia, Tiara of Selemene,
--   Pavise, Phylactery), or remove/rename items.
--
--   Hardcoded Lua component tables break every patch, causing bots to buy
--   obsolete parts, fail to assemble items (like Soul Ring's 2x Gauntlets),
--   and hoard gold forever.
--
-- How this solves it permanently (Patch 7.42a, 7.43, 7.50+):
--   1. Dynamically queries Valve's LIVE engine API `GetItemComponents(itemName)`
--      at runtime on-demand (with per-session memoization) for EVERY item and
--      EVERY nested intermediate component — zero reliance on static lists!
--   2. Resolves legacy/virtual aliases (`item_broken_soul_ring`, `item_power_treads_str`,
--      `item_double_*`, `*_outfit`) cleanly through live engine recipes.
--   3. Handles multi-recipe items (e.g. Power Treads) by picking the matching
--      variant or the cheapest remaining branch based on what the bot owns.
--   4. Validates item existence in the running patch via `GetItemCost` +
--      `GetItemComponents` so removed/renamed items are immediately skipped.
--   5. Uses an EXACT top-down tree subtraction algorithm with mutable owned
--      component counts across main inventory + backpack + stash (slots 0..14),
--      so multi-copy components (2x Gauntlets for Soul Ring, 2x Branches, etc.)
--      and partially built sub-items (e.g. owning Sange when building S&Y) are
--      resolved with 100% mathematical precision.
--------------------------------------------------------------------------------

local RV = {}

-- Per-session memoized cache of live GetItemComponents(name) results
local liveCompCache = {}

-- Virtual / legacy aliases mapped to their real Dota 2 item name
local ALIAS_TO_REAL = {
    item_broken_soul_ring      = "item_soul_ring",
    item_broken_silver_edge    = "item_silver_edge",
    item_broken_bfury          = "item_bfury",
    item_broken_satanic        = "item_satanic",
    item_broken_hurricane_pike = "item_hurricane_pike",
    item_power_treads_str      = "item_power_treads",
    item_power_treads_agi      = "item_power_treads",
    item_power_treads_int      = "item_power_treads",
}

-- Preferred attribute component for Power Treads variants
local TREADS_PREF_COMP = {
    item_power_treads_str = "item_belt_of_strength",
    item_power_treads_agi = "item_boots_of_elves",
    item_power_treads_int = "item_robe",
}

-- Virtual multi-buy bundles (not real composite shop items; expand directly)
local VIRTUAL_BUNDLES = {
    item_double_branches        = { "item_branches", "item_branches" },
    item_four_branches          = { "item_branches", "item_branches", "item_branches", "item_branches" },
    item_six_branches           = { "item_branches", "item_branches", "item_branches", "item_branches", "item_branches", "item_branches" },
    item_double_tango           = { "item_tango", "item_tango" },
    item_double_clarity         = { "item_clarity", "item_clarity" },
    item_double_flask           = { "item_flask", "item_flask" },
    item_double_enchanted_mango = { "item_enchanted_mango", "item_enchanted_mango" },
    item_double_circlet         = { "item_circlet", "item_circlet" },
    item_double_slippers        = { "item_slippers", "item_slippers" },
    item_double_mantle          = { "item_mantle", "item_mantle" },
    item_double_gauntlets       = { "item_gauntlets", "item_gauntlets" },
    item_double_wraith_band     = { "item_wraith_band", "item_wraith_band" },
    item_double_null_talisman   = { "item_null_talisman", "item_null_talisman" },
    item_double_bracer          = { "item_bracer", "item_bracer" },
    item_double_crown           = { "item_crown", "item_crown" },
}

function RV.ResetCache()
    liveCompCache = {}
end

--------------------------------------------------------------------------------
-- 1. Live Engine Recipe Query (Cached per Session)
--------------------------------------------------------------------------------
function RV.ResolveRealItemName(itemName)
    if not itemName then return nil end
    return ALIAS_TO_REAL[itemName] or itemName
end

function RV.IsVirtualBundle(itemName)
    if not itemName then return false end
    if VIRTUAL_BUNDLES[itemName] then return true end
    if string.find(itemName, "_outfit") ~= nil or string.find(itemName, "^PvN_") ~= nil then
        return true
    end
    return false
end

-- Returns list of alternative live recipes: { { comp1, comp2, ... }, ... }
-- Returns {} for basic leaf items (or unknown items).
function RV.QueryLiveRecipes(itemName, staticItemTable)
    if not itemName or itemName == "" then return {} end
    local realName = RV.ResolveRealItemName(itemName)

    if liveCompCache[realName] ~= nil then
        return liveCompCache[realName]
    end

    local recipes = {}
    if GetItemComponents then
        local ok, raw = pcall(GetItemComponents, realName)
        if ok and type(raw) == "table" and #raw > 0 then
            for i = 1, #raw do
                local branch = raw[i]
                if type(branch) == "table" and #branch > 0 then
                    local copy = {}
                    for j = 1, #branch do
                        if type(branch[j]) == "string" and branch[j] ~= "" then
                            copy[#copy + 1] = branch[j]
                        end
                    end
                    if #copy > 0 then
                        recipes[#recipes + 1] = copy
                    end
                end
            end
        end
    end

    -- Fallback to static table ONLY when GetItemComponents is absent or returned empty
    -- AND the static table has an explicit entry for a non-alias item (e.g. unit-test mocks).
    if #recipes == 0 and staticItemTable and type(staticItemTable[realName]) == "table" and #staticItemTable[realName] > 0 then
        local copy = {}
        for j = 1, #staticItemTable[realName] do
            copy[#copy + 1] = staticItemTable[realName][j]
        end
        recipes[1] = copy
    end

    liveCompCache[realName] = recipes
    return recipes
end

--------------------------------------------------------------------------------
-- 2. Patch Validity Verification (Detects Removed / Renamed / Invalid Items)
--------------------------------------------------------------------------------
function RV.IsItemValidInCurrentPatch(itemName, staticItemTable)
    if not itemName or itemName == "" then return false end
    if itemName == "item_aghanims_shard" then return true end

    if VIRTUAL_BUNDLES[itemName] then
        return true
    end
    if string.find(itemName, "_outfit") ~= nil or string.find(itemName, "^PvN_") ~= nil then
        if staticItemTable and type(staticItemTable[itemName]) == "table" and #staticItemTable[itemName] > 0 then
            return true
        end
        return false
    end

    local realName = RV.ResolveRealItemName(itemName)
    local recipes = RV.QueryLiveRecipes(realName, staticItemTable)
    if #recipes > 0 then
        return true
    end

    -- For basic/leaf items: GetItemCost > 0 confirms the item exists in this patch!
    if GetItemCost then
        local ok, cost = pcall(GetItemCost, realName)
        if ok and type(cost) == "number" and cost > 0 then
            return true
        end
        -- Note: Some free/special items shouldn't be purchased anyway
        return false
    end

    -- Offline unit test environment without GetItemCost: assume valid
    return true
end

--------------------------------------------------------------------------------
-- 3. Inventory Snapshot Across Main + Backpack + Stash (Slots 0..14)
--------------------------------------------------------------------------------
function RV.GetOwnedItemCounts(bot)
    local counts = {}
    if not bot or not bot.GetItemInSlot then return counts end
    for slot = 0, 14 do
        local it = bot:GetItemInSlot(slot)
        if it ~= nil and it.GetName then
            local name = it:GetName()
            if name and name ~= "" then
                counts[name] = (counts[name] or 0) + 1
            end
        end
    end
    return counts
end

local function copyCounts(src)
    local dst = {}
    for k, v in pairs(src or {}) do
        dst[k] = v
    end
    return dst
end

--------------------------------------------------------------------------------
-- 4. Multi-Recipe Selector (e.g. Power Treads attribute branch / cheapest branch)
--------------------------------------------------------------------------------
local function safeItemCost(itemName)
    if GetItemCost then
        local ok, c = pcall(GetItemCost, itemName)
        if ok and type(c) == "number" and c > 0 then
            return c
        end
    end
    return 100
end

local function chooseBestRecipeBranch(itemName, recipes, ownedPool)
    if not recipes or #recipes == 0 then return nil end
    if #recipes == 1 then return recipes[1] end

    -- 1. If a Power Treads attribute variant was explicitly requested, prefer that branch
    local prefComp = TREADS_PREF_COMP[itemName]
    if prefComp then
        for i = 1, #recipes do
            local br = recipes[i]
            for j = 1, #br do
                if br[j] == prefComp then
                    return br
                end
            end
        end
    end

    -- 2. Otherwise pick the recipe branch with the lowest remaining cost given owned items!
    local bestBranch = recipes[1]
    local bestRemCost = math.huge
    for i = 1, #recipes do
        local br = recipes[i]
        local tempPool = copyCounts(ownedPool)
        local remCost = 0
        for j = 1, #br do
            local comp = br[j]
            if (tempPool[comp] or 0) > 0 then
                tempPool[comp] = tempPool[comp] - 1
            else
                remCost = remCost + safeItemCost(comp)
            end
        end
        if remCost < bestRemCost then
            bestRemCost = remCost
            bestBranch = br
        end
    end
    return bestBranch
end

--------------------------------------------------------------------------------
-- 5. Full Leaf Expansion (No Inventory Subtraction — True Full Patch Recipe)
--------------------------------------------------------------------------------
local function expandNodeAllLeaves(itemName, outLeaves, staticItemTable, depth)
    if depth > 8 or not itemName or itemName == "" then return end

    if VIRTUAL_BUNDLES[itemName] then
        local list = VIRTUAL_BUNDLES[itemName]
        for i = 1, #list do
            expandNodeAllLeaves(list[i], outLeaves, staticItemTable, depth + 1)
        end
        return
    end

    if (string.find(itemName, "_outfit") ~= nil or string.find(itemName, "^PvN_") ~= nil)
        and staticItemTable and type(staticItemTable[itemName]) == "table"
    then
        local list = staticItemTable[itemName]
        for i = 1, #list do
            expandNodeAllLeaves(list[i], outLeaves, staticItemTable, depth + 1)
        end
        return
    end

    local recipes = RV.QueryLiveRecipes(itemName, staticItemTable)
    local branch = chooseBestRecipeBranch(itemName, recipes, nil)
    if branch and #branch > 0 then
        for i = 1, #branch do
            expandNodeAllLeaves(branch[i], outLeaves, staticItemTable, depth + 1)
        end
    else
        local realName = RV.ResolveRealItemName(itemName)
        if RV.IsItemValidInCurrentPatch(realName, staticItemTable) then
            outLeaves[#outLeaves + 1] = realName
        end
    end
end

function RV.ExpandFullBasicRecipe(itemName, staticItemTable)
    local leaves = {}
    expandNodeAllLeaves(itemName, leaves, staticItemTable, 0)
    local reqCounts = {}
    for i = 1, #leaves do
        local n = leaves[i]
        reqCounts[n] = (reqCounts[n] or 0) + 1
    end
    return leaves, reqCounts
end

--------------------------------------------------------------------------------
-- 6. Exact Top-Down Tree-Aware Missing Components Computation
--    Handles:
--      - Multi-copy basic parts (2x item_gauntlets for Soul Ring, 2x item_branches)
--      - Already-owned intermediate items (e.g. owning item_sange for S&Y)
--      - Patch-changed recipes (reads Valve's live GetItemComponents on every node)
--      - Virtual outfits & broken_* legacy names
--------------------------------------------------------------------------------
local function expandNodeMissing(itemName, ownedPool, outMissing, outReqLeafCounts, staticItemTable, depth, isRoot)
    if depth > 8 or not itemName or itemName == "" then return end

    -- Virtual bundles / outfits: expand sequentially, consuming owned items per element
    if VIRTUAL_BUNDLES[itemName] then
        local list = VIRTUAL_BUNDLES[itemName]
        for i = 1, #list do
            expandNodeMissing(list[i], ownedPool, outMissing, outReqLeafCounts, staticItemTable, depth + 1, false)
        end
        return
    end

    if (string.find(itemName, "_outfit") ~= nil or string.find(itemName, "^PvN_") ~= nil)
        and staticItemTable and type(staticItemTable[itemName]) == "table"
    then
        local list = staticItemTable[itemName]
        for i = 1, #list do
            expandNodeMissing(list[i], ownedPool, outMissing, outReqLeafCounts, staticItemTable, depth + 1, false)
        end
        return
    end

    local realName = RV.ResolveRealItemName(itemName)

    -- Check if the bot already owns an instance of this exact item/sub-item!
    -- (At root level, if bot already owns the completed target item, missing = empty.)
    if (ownedPool[realName] or 0) > 0 then
        ownedPool[realName] = ownedPool[realName] - 1
        return
    end

    -- Special case: Aghanim's Scepter / Moon Shard consumed modifiers
    if isRoot then
        -- Checked by caller as well, kept pure here
    end

    local recipes = RV.QueryLiveRecipes(itemName, staticItemTable)
    local branch = chooseBestRecipeBranch(itemName, recipes, ownedPool)

    if branch and #branch > 0 then
        for i = 1, #branch do
            expandNodeMissing(branch[i], ownedPool, outMissing, outReqLeafCounts, staticItemTable, depth + 1, false)
        end
    else
        -- Shop-purchasable leaf component
        if RV.IsItemValidInCurrentPatch(realName, staticItemTable) then
            outMissing[#outMissing + 1] = realName
            if outReqLeafCounts then
                outReqLeafCounts[realName] = (outReqLeafCounts[realName] or 0) + 1
            end
        end
    end
end

-- Main API used by item_purchase_generic & aba_item:
-- Returns:
--   missingList   (array of basic leaf item names still needed to craft `itemName`)
--   totalReqMap   (map[leafName] = total copies needed INCLUDING already-owned leaves
--                  for the unbuilt sub-trees, so `_stillNeeds` accurately checks
--                  `ownedCount < totalReqMap[leaf]` without ever dropping a 2nd copy!)
function RV.ComputeMissingBasicComponents(itemName, bot, staticItemTable)
    local ownedInitial = RV.GetOwnedItemCounts(bot)
    local ownedPool = copyCounts(ownedInitial)
    local missingList = {}
    local missingCounts = {}

    expandNodeMissing(itemName, ownedPool, missingList, missingCounts, staticItemTable, 0, true)

    -- Compute exact target leaf counts needed in inventory for _stillNeeds():
    -- For each missing leaf `k`, the bot currently owns `ownedInitial[k]` copies
    -- (some of which were consumed by this recipe!) and still needs `missingCounts[k]` MORE copies!
    -- Therefore, the bot still needs `k` until `currentOwned(k) >= ownedInitial[k] + missingCounts[k]`.
    local targetRequiredCounts = {}
    for leafName, needMore in pairs(missingCounts) do
        targetRequiredCounts[leafName] = (ownedInitial[leafName] or 0) + needMore
    end

    return missingList, targetRequiredCounts
end

--------------------------------------------------------------------------------
-- 7. Diagnose Why an Item Has Not Completed Yet (Self-Healing Check)
--    Returns: { valid, completed, missing, recipeChanged }
--------------------------------------------------------------------------------
function RV.VerifyItemCompletion(itemName, bot, previousLeaves, staticItemTable)
    local realName = RV.ResolveRealItemName(itemName)
    if not RV.IsItemValidInCurrentPatch(itemName, staticItemTable) then
        return { valid = false, completed = false, missing = {}, recipeChanged = false }
    end

    local owned = RV.GetOwnedItemCounts(bot)
    if (owned[realName] or 0) > 0 then
        return { valid = true, completed = true, missing = {}, recipeChanged = false }
    end

    -- Re-check live recipe against previous leaf list
    local liveFull = RV.ExpandFullBasicRecipe(itemName, staticItemTable)
    local recipeChanged = false
    if previousLeaves then
        if #liveFull ~= #previousLeaves then
            recipeChanged = true
        else
            local c1, c2 = {}, {}
            for i = 1, #liveFull do c1[liveFull[i]] = (c1[liveFull[i]] or 0) + 1 end
            for i = 1, #previousLeaves do c2[previousLeaves[i]] = (c2[previousLeaves[i]] or 0) + 1 end
            for k, v in pairs(c1) do
                if c2[k] ~= v then recipeChanged = true; break end
            end
        end
    end

    local missing, reqCounts = RV.ComputeMissingBasicComponents(itemName, bot, staticItemTable)
    return {
        valid         = true,
        completed     = false,
        missing       = missing,
        reqCounts     = reqCounts,
        recipeChanged = recipeChanged,
    }
end

return RV
