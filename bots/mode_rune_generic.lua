--------------------------------------------------------------------------------
-- ImmortalAI: Rune Control Mode (`mode_rune_generic.lua`)
-- Secures 0:00 Bounty Runes, 2:00/4:00 Water Runes, 6:00+ Power Runes (with
-- Mid Bottle priority!), and safe Bounty Runes every 3 minutes.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local U = require(GetScriptDirectory() .. "/core/utils")
local M = require(GetScriptDirectory() .. "/core/map_data")
local R = require(GetScriptDirectory() .. "/core/roles")

local chosenRune = {}

local function findBestRune(bot)
    local dt = DotaTime()
    local role = R.GetBotRole(bot)
    local bLoc = bot:GetLocation()
    local hasBottle = U.HasItemInInventory(bot, "item_bottle")
    local spots = M.GetAllRuneSpots()

    local best, bestScore = nil, 0

    for i = 1, #spots do
        local sp = spots[i]
        local status = GetRuneStatus(sp.id)
        local dist = U.Dist2D(bLoc, sp.location)

        -- Pre-spawn arrival window (arrive 8-12s before spawn!)
        local preSpawn = false
        if dt < 0 and not sp.isPower then
            preSpawn = (dt >= -25)
        elseif sp.isPower then
            if dt >= 105 and dt <= 125 then preSpawn = true end -- 2:00 Water
            if dt >= 225 and dt <= 245 then preSpawn = true end -- 4:00 Water
            if dt >= 345 and ((dt % C.POWER_RUNE_INTERVAL) >= 108 or (dt % C.POWER_RUNE_INTERVAL) <= 10) then
                preSpawn = true
            end
        else
            if dt >= 165 and ((dt % C.BOUNTY_RUNE_INTERVAL) >= 168 or (dt % C.BOUNTY_RUNE_INTERVAL) <= 10) then
                preSpawn = true
            end
        end

        local available = (status == RUNE_STATUS_AVAILABLE)
        local unknownSoon = (status == RUNE_STATUS_UNKNOWN and preSpawn)

        if (available or unknownSoon) and dist < 2400 then
            -- Never walk past a closer ally already heading for the same rune
            local closerAlly = false
            for m = 1, 5 do
                local ally = GetTeamMember(m)
                if ally and ally ~= bot and U.IsValidUnit(ally) then
                    local aDist = U.Dist2D(ally:GetLocation(), sp.location)
                    if aDist + 250 < dist and (not hasBottle or U.HasItemInInventory(ally, "item_bottle")) then
                        closerAlly = true
                        break
                    end
                end
            end

            if not closerAlly then
                local score = 0.78 - (dist / 3600.0)
                if available then score = score + 0.14 end
                if sp.isPower and (role == C.ROLE_MID or hasBottle) then
                    score = score + 0.18
                elseif not sp.isPower and R.IsSupport(bot) then
                    score = score + 0.10
                end
                if dt < 0 and not sp.isPower then
                    score = 0.72 - (dist / 6000.0)
                end

                if score > bestScore then
                    bestScore = score
                    best = sp
                end
            end
        end
    end

    return best, bestScore
end

function GetDesire()
    local bot = GetBot()
    if not U.IsValidUnit(bot) then return C.DESIRE_NONE end
    if U.GetHealthPct(bot) < 0.30 then return C.DESIRE_NONE end

    local fight = U.EvaluateLocalFight(bot, 1100)
    if fight.enemyCount >= 2 and fight.ratio < 0.85 then
        return C.DESIRE_NONE
    end

    local sp, score = findBestRune(bot)
    if sp and score > 0.35 then
        chosenRune[bot:GetPlayerID()] = sp
        return U.Clamp(score, C.DESIRE_NONE, C.DESIRE_HIGH + 0.08)
    end

    chosenRune[bot:GetPlayerID()] = nil
    return C.DESIRE_NONE
end

function Think()
    local bot = GetBot()
    if not U.IsValidUnit(bot) or U.IsUnableToAct(bot) then return end

    local sp = chosenRune[bot:GetPlayerID()]
    if not sp then return end

    local status = GetRuneStatus(sp.id)
    local dist = U.Dist2D(bot:GetLocation(), sp.location)

    if status == RUNE_STATUS_AVAILABLE and dist < 320 then
        bot:Action_PickUpRune(sp.id)
    else
        bot:Action_MoveToLocation(sp.location)
    end
end
