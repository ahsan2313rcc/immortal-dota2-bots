--------------------------------------------------------------------------------
-- ImmortalAI: Shared Disciplined Lane Push & Highground Siege Module
-- Respects Backdoor Protection (waits for creeps), sheds tower aggro cleanly,
-- targets Barracks -> Towers -> Ancient, and avoids reckless 1v5 highground dives.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local P = {}

function P.GetDesire(lane)
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.35 then return C.DESIRE_NONE end

    local team = bot:GetTeam()
    local st = TB.GetState(team)
    local base = st.pushDesires[lane] or 0.0

    -- Scale by proximity so bots push the lane they're near or group on strong calls
    local frontLoc = GetLaneFrontLocation(team, lane, 0)
    local dist = U.Dist2D(bot:GetLocation(), frontLoc)
    local distFactor = U.Clamp(1.0 - (dist / 14000.0), 0.35, 1.0)

    local desire = base * distFactor
    -- Highground discipline: don't push T3 alone against 4+ alive enemies
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local _, eTier = M.GetFrontTower(enemyTeam, lane)
    if eTier >= 3 and st.enemyAlive >= 4 then
        local nearbyAllies = bot:GetNearbyHeroes(1500, false, BOT_MODE_NONE) or {}
        if #nearbyAllies < 3 then
            desire = desire * 0.45
        end
    end

    return U.Clamp(desire, C.DESIRE_NONE, C.DESIRE_HIGH + 0.12)
end

function P.Think(lane)
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local bLoc = bot:GetLocation()
    local fountain = M.GetTeamFountain(team)

    local enemyCreeps = bot:GetNearbyLaneCreeps(1200, true) or {}
    local allyCreeps  = bot:GetNearbyLaneCreeps(1100, false) or {}
    local enemyTowers = bot:GetNearbyTowers(1100, true) or {}
    local enemyRax    = bot:GetNearbyBarracks(1000, true) or {}

    -- 1. Drop tower aggro immediately onto our creeps!
    if #enemyTowers > 0 and (bot:TimeSinceDamagedByTower() < 1.5 or enemyTowers[1]:GetAttackTarget() == bot) then
        for i = 1, #allyCreeps do
            if U.IsValidUnit(allyCreeps[i])
                and U.Dist2D(allyCreeps[i]:GetLocation(), enemyTowers[1]:GetLocation()) < C.TOWER_ATTACK_RANGE then
                bot:Action_AttackUnit(allyCreeps[i], true)
                return
            end
        end
        bot:Action_MoveToLocation(U.PointAwayFrom(bLoc, enemyTowers[1]:GetLocation(), 480))
        return
    end

    -- 2. Clear enemy creep wave first so our creeps reach the tower
    if #enemyCreeps > 0 then
        local best, lowest = nil, 99999
        for i = 1, #enemyCreeps do
            if U.IsValidEnemy(enemyCreeps[i]) and enemyCreeps[i]:GetHealth() < lowest then
                lowest = enemyCreeps[i]:GetHealth()
                best = enemyCreeps[i]
            end
        end
        if best then
            bot:Action_AttackUnit(best, false)
            return
        end
    end

    -- 3. Attack exposed enemy Ancient -> Barracks -> Tower (ONLY when creeps tanking or tower low HP!)
    local enemyAncient = GetAncient(enemyTeam)
    if U.IsValidUnit(enemyAncient) and U.Dist2D(bLoc, enemyAncient:GetLocation()) < 1300
        and not enemyAncient:IsInvulnerable() then
        bot:Action_AttackUnit(enemyAncient, false)
        return
    end

    for i = 1, #enemyRax do
        local r = enemyRax[i]
        if U.IsValidUnit(r) and not r:IsInvulnerable() then
            bot:Action_AttackUnit(r, false)
            return
        end
    end

    for i = 1, #enemyTowers do
        local t = enemyTowers[i]
        if U.IsValidUnit(t) and not t:IsInvulnerable() then
            local creepsAtTower = 0
            for j = 1, #allyCreeps do
                if U.IsValidUnit(allyCreeps[j])
                    and U.Dist2D(allyCreeps[j]:GetLocation(), t:GetLocation()) < C.TOWER_ATTACK_RANGE then
                    creepsAtTower = creepsAtTower + 1
                end
            end
            if creepsAtTower >= 1 or U.GetHealthPct(t) < 0.14 then
                bot:Action_AttackUnit(t, false)
                return
            else
                -- Wait safely outside tower range for our creep wave!
                bot:Action_MoveToLocation(U.PointTowards(t:GetLocation(), fountain, C.TOWER_ATTACK_RANGE + 140))
                return
            end
        end
    end

    -- 4. Escort the wave toward the enemy objective
    local frontLoc = GetLaneFrontLocation(team, lane, -180)
    bot:Action_MoveToLocation(frontLoc)
end

return P
