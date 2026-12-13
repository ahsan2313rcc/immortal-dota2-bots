--------------------------------------------------------------------------------
-- ImmortalAI: Map Objectives & Roaming Mode (`mode_roam_generic.lua`)
-- Orchestrates Patch 7.41 objectives & proactive rotations:
--  1. Shrines of Wisdom (every 7:00 - stand within 300u uncontested for 3s)
--  2. Lotus Pools (every 3:00 - stand uncontested in sidelanes)
--  3. Tormentor Rallies (15:00+ Day Bottom / Night Top for free Shard!)
--  4. Isolated Enemy Pickoffs / Smoke Ganks
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local R  = require(GetScriptDirectory() .. "/core/roles")
local TB = require(GetScriptDirectory() .. "/core/team_brain")

local activeTask = {} -- [pid] = { kind="wisdom"|"lotus"|"tormentor"|"gank", loc=Vector, target=unit }

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.42 then return C.DESIRE_NONE end

    local team = bot:GetTeam()
    local role = R.GetBotRole(bot)
    local pid  = bot:GetPlayerID()
    local bLoc = bot:GetLocation()
    local st   = TB.GetState(team)

    -- 1. Shrine of Wisdom (7:00, 14:00, 21:00...): Pos 4 & Pos 5 secure our Shrine!
    if st.wisdomCall and R.IsSupport(bot) then
        local wLoc = M.GetTeamWisdomShrine(team)
        if U.Dist2D(bLoc, wLoc) < 4200 then
            activeTask[pid] = { kind = "wisdom", loc = wLoc }
            return C.DESIRE_HIGH + 0.04
        end
    end

    -- 2. Lotus Pool (3:00, 6:00, 9:00...): Sidelane supports/cores grab free Lotuses
    local lane = bot:GetAssignedLane()
    if not lane or lane == LANE_NONE or lane == 0 then
        lane = R.GetRoleLane(team, role)
    end
    if (lane == LANE_TOP or lane == LANE_BOT) and st.lotusCall[lane] then
        local lLoc = M.GetLaneLotusPool(lane)
        if lLoc and U.Dist2D(bLoc, lLoc) < 1800 then
            activeTask[pid] = { kind = "lotus", loc = lLoc }
            return C.DESIRE_MODERATE + 0.16
        end
    end

    -- 3. Tormentor Rally (15:00+ Patch 7.41: Day Bottom / Night Top)
    if st.tormentorCall and U.GetHealthPct(bot) > 0.65 then
        local tLoc = M.GetTormentorLocation()
        if U.Dist2D(bLoc, tLoc) < 5500 or role >= C.ROLE_OFFLANE then
            activeTask[pid] = { kind = "tormentor", loc = tLoc }
            return C.DESIRE_HIGH - 0.04
        end
    end

    -- 4. Proactive Pickoff / Smoke Gank on isolated overextended enemy
    if st.roamTarget and U.IsValidEnemy(st.roamTarget) and st.roamDesire >= 0.50 then
        local isSmoked = bot:HasModifier("modifier_smoke_of_deceit")
        local dist = U.Dist2D(bLoc, st.roamTarget:GetLocation())
        if isSmoked or (role == C.ROLE_ROAM and dist < 3800) or (role == C.ROLE_MID and dist < 3000) then
            activeTask[pid] = { kind = "gank", loc = st.roamTarget:GetLocation(), target = st.roamTarget }
            return U.Clamp(isSmoked and 0.78 or st.roamDesire, C.DESIRE_NONE, C.DESIRE_HIGH + 0.05)
        end
    end

    activeTask[pid] = nil
    return C.DESIRE_NONE
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local pid = bot:GetPlayerID()
    local task = activeTask[pid]
    if not task then return end

    local bLoc = bot:GetLocation()

    -- Shrine of Wisdom / Lotus Pool: stand inside 250u radius uncontested for 3s!
    if task.kind == "wisdom" or task.kind == "lotus" then
        local nearEnemies = bot:GetNearbyHeroes(600, true, BOT_MODE_NONE) or {}
        if #nearEnemies > 0 then
            local fight = U.EvaluateLocalFight(bot, 900)
            if fight.ratio >= 0.95 then
                bot:Action_AttackUnit(nearEnemies[1], false)
                return
            end
        end
        if U.Dist2D(bLoc, task.loc) > 140 then
            bot:Action_MoveToLocation(task.loc)
        else
            bot:Action_MoveToLocation(task.loc) -- Hold inside Shrine/Pool capture circle
        end
        return
    end

    -- Tormentor Rally: wait for >=3 allies before engaging so reflect damage never kills solo hero!
    if task.kind == "tormentor" then
        local dist = U.Dist2D(bLoc, task.loc)
        if dist > 650 then
            bot:Action_MoveToLocation(task.loc)
            return
        end
        local neutrals = bot:GetNearbyNeutralCreeps(850) or {}
        local tormentor = nil
        for i = 1, #neutrals do
            local n = neutrals[i]
            if U.IsValidUnit(n) and string.find(n:GetUnitName() or "", "miniboss") then
                tormentor = n
                break
            end
        end
        if tormentor then
            local allies = bot:GetNearbyHeroes(900, false, BOT_MODE_NONE) or {}
            if #allies >= 3 then
                bot:Action_AttackUnit(tormentor, false)
            else
                -- Wait safely outside Tormentor leash until teammates arrive
                bot:Action_MoveToLocation(U.PointTowards(task.loc, M.GetTeamFountain(bot:GetTeam()), 520))
            end
        else
            -- Tormentor already dead! Mark done in TeamBrain
            local st = TB.GetState(bot:GetTeam())
            st.tormentorLastDone = DotaTime()
            st.tormentorCall = false
        end
        return
    end

    -- Gank / Pickoff rotation
    if task.kind == "gank" then
        if U.IsValidEnemy(task.target) then
            local dist = GetUnitToUnitDistance(bot, task.target)
            if dist <= 1100 then
                bot:SetTarget(task.target)
                bot:Action_AttackUnit(task.target, false)
            else
                bot:Action_MoveToLocation(task.target:GetExtrapolatedLocation(1.0))
            end
        elseif task.loc then
            bot:Action_MoveToLocation(task.loc)
        end
    end
end
