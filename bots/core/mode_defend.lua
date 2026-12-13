--------------------------------------------------------------------------------
-- ImmortalAI: Shared Lane & Base Defense Mode with Smart TP Rotations
-- TPs to threatened Tier 1/2/3 towers & Ancient, clears pushing creep waves
-- first to stop backdoor/siege, and coordinates team defense.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local D = {}

function D.GetDesire(lane)
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.30 then return C.DESIRE_NONE end

    local team = bot:GetTeam()
    local st = TB.GetState(team)
    local base = st.defendDesires[lane] or 0.0
    if base < 0.20 then return C.DESIRE_NONE end

    local tower, tier = M.GetFrontTower(team, lane)
    if not U.IsValidUnit(tower) then return C.DESIRE_NONE end

    local dist = U.Dist2D(bot:GetLocation(), tower:GetLocation())
    local hasTP = U.GetTPScroll(bot) ~= nil

    -- Always defend T3 / Ancient aggressively; for T1/T2 prefer closer heroes or TP holders
    if tier >= 3 then
        return U.Clamp(base + 0.08, C.DESIRE_NONE, C.DESIRE_VERYHIGH + 0.04)
    end

    if dist > 4500 and not hasTP then
        return base * 0.45
    end
    return U.Clamp(base, C.DESIRE_NONE, C.DESIRE_VERYHIGH)
end

function D.Think(lane)
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local team = bot:GetTeam()
    local tower = M.GetFrontTower(team, lane)
    if not U.IsValidUnit(tower) then return end

    local tLoc = tower:GetLocation()
    local bLoc = bot:GetLocation()
    local dist = U.Dist2D(bLoc, tLoc)

    -- 1. Smart TP Rotation when far from the threatened structure and safe to channel!
    if dist > 3200 then
        local tp = U.GetTPScroll(bot)
        local nearEnemies = bot:GetNearbyHeroes(950, true, BOT_MODE_NONE) or {}
        if tp and #nearEnemies == 0 then
            local tpSpot = U.PointTowards(tLoc, M.GetTeamFountain(team), 380)
            bot:Action_UseAbilityOnLocation(tp, tpSpot)
            return
        end
        bot:Action_MoveToLocation(tLoc)
        return
    end

    -- 2. Clear enemy creep wave pushing the tower (stops tower damage & triggers backdoor!)
    local enemyCreeps = bot:GetNearbyLaneCreeps(1300, true) or {}
    if #enemyCreeps > 0 then
        local best, closestDist = nil, 99999
        for i = 1, #enemyCreeps do
            local ec = enemyCreeps[i]
            if U.IsValidEnemy(ec) then
                local d = U.Dist2D(ec:GetLocation(), tLoc)
                if d < closestDist then
                    closestDist = d
                    best = ec
                end
            end
        end
        if best then
            bot:Action_AttackUnit(best, false)
            return
        end
    end

    -- 3. Engage enemy heroes besieging our tower if fight is winnable
    local fight = U.EvaluateLocalFight(bot, 1400)
    if fight.enemyCount > 0 and fight.ratio >= 0.85 then
        local target = TB.SelectBestTarget(bot, 1300)
        if U.IsValidEnemy(target) then
            bot:SetTarget(target)
            bot:Action_AttackUnit(target, false)
            return
        end
    end

    -- 4. Hold defensive highground/tower position behind the structure
    local holdLoc = U.PointTowards(tLoc, M.GetTeamFountain(team), 320)
    bot:Action_MoveToLocation(holdLoc)
end

return D
