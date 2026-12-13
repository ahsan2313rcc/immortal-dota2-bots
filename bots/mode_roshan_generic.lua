--------------------------------------------------------------------------------
-- ImmortalAI: Coordinated Patch 7.41 River Roshan Mode (`mode_roshan_generic.lua`)
-- Tracks Day (Bottom Pit) / Night (Top Pit) Roshan location, rallies team,
-- swaps tanking when low HP, and ensures Pos 1/2 picks up Aegis of the Immortal!
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local R  = require(GetScriptDirectory() .. "/core/roles")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local function findDroppedAegisOrDrop(bot)
    local drops = GetDroppedItemList and GetDroppedItemList() or {}
    local pit = M.GetRoshanLocation()
    for i = 1, #drops do
        local d = drops[i]
        if d and d.item and d.location and U.Dist2D(d.location, pit) < 900 then
            local name = d.item:GetName()
            if name == "item_aegis" or name == "item_cheese"
                or name == "item_refresher_shard" or name == "item_ultimate_scepter_2" then
                return d, name
            end
        end
    end
    return nil, nil
end

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.35 then return C.DESIRE_NONE end

    local team = bot:GetTeam()
    local st = TB.GetState(team)
    local pit = M.GetRoshanLocation()

    -- Urgent pickup if Aegis/Cheese/Refresher dropped in pit!
    local drop, dropName = findDroppedAegisOrDrop(bot)
    if drop then
        local isCarrier = (bot:GetPlayerID() == st.aegisCarrierPid) or R.IsCore(bot)
        if (dropName ~= "item_aegis" or isCarrier) and U.CountEmptyMainSlots(bot) >= 1
            and U.Dist2D(bot:GetLocation(), pit) < 1600 then
            return C.DESIRE_VERYHIGH + 0.04
        end
    end

    if not st.roshanCall then
        return C.DESIRE_NONE
    end

    -- Pos 5 can stay on highground outside pit to provide vision while cores + Pos 3/4 kill Rosh
    return U.Clamp(st.roshanDesire, C.DESIRE_NONE, C.DESIRE_HIGH + 0.12)
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local team = bot:GetTeam()
    local st = TB.GetState(team)
    local pit = M.GetRoshanLocation()
    local bLoc = bot:GetLocation()

    -- 1. Pick up Aegis (designated carrier Pos 1/2) or Cheese/Refresher Shard
    local drop, dropName = findDroppedAegisOrDrop(bot)
    if drop then
        local isCarrier = (bot:GetPlayerID() == st.aegisCarrierPid) or R.IsCore(bot)
        if (dropName ~= "item_aegis" or isCarrier) and U.CountEmptyMainSlots(bot) >= 1 then
            bot:Action_PickUpItem(drop.item)
            return
        end
    end

    local dist = U.Dist2D(bLoc, pit)
    if dist > 650 then
        bot:Action_MoveToLocation(pit)
        return
    end

    -- 2. Find Roshan inside the pit
    local neutrals = bot:GetNearbyNeutralCreeps(900) or {}
    local roshan = nil
    for i = 1, #neutrals do
        local n = neutrals[i]
        if U.IsValidUnit(n) and string.find(n:GetUnitName() or "", "roshan") then
            roshan = n
            break
        end
    end

    if roshan then
        -- Tank-swap discipline: if tanking Rosh below 45% HP and another healthy ally is inside, step back briefly!
        local allies = bot:GetNearbyHeroes(750, false, BOT_MODE_NONE) or {}
        if roshan:GetAttackTarget() == bot and U.GetHealthPct(bot) < 0.45 and #allies >= 2 then
            bot:Action_MoveToLocation(M.GetRoshanWaitLocation(team))
            return
        end
        bot:SetTarget(roshan)
        bot:Action_AttackUnit(roshan, false)
    else
        -- Wait at pit entrance for allies / vision
        bot:Action_MoveToLocation(pit)
    end
end
