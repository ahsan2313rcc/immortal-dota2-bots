--------------------------------------------------------------------------------
-- ImmortalAI: Movement, Skillshot Dodging, Kiting & Playmaking Engine
-- Hooked safely into mode_roam_generic.lua via pcall:
--   1. Frame-tight Linear Skillshot Sidestepping (Hook, Arrow, Spear, Meteor...)
--   2. AoE Danger-Zone Avoidance (Macropyre, Chrono, Static Storm, Upheaval...)
--   3. Tower-Dive Counter-Gank TP Reactions (punishes enemy dives under T1/T2!)
--   4. Proactive Smoke of Deceit & Fog-Flanking Playmaking on isolated targets
--   5. Ranged Combat Kiting & Backline Spacing (stop face-tanking melee cores!)
--------------------------------------------------------------------------------

local U = require(GetScriptDirectory() .. "/ImmortalAI/helpers")

local PM = {}

local activePlay = {} -- [pid] = { kind, desire, loc, item, target, expires }

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

local function isEnemyProjectile(p, myTeam)
    if not p then return false end
    if p.playerid ~= nil and p.playerid >= 0 and GetTeamForPlayer then
        return GetTeamForPlayer(p.playerid) ~= myTeam
    end
    return true
end

--------------------------------------------------------------------------------
-- 1. Linear Skillshot Sidestepping
--------------------------------------------------------------------------------
function PM.FindSkillshotDodge(bot)
    if not U.IsValidUnit(bot) or not GetLinearProjectiles then return nil end
    local projs = GetLinearProjectiles()
    if not projs or #projs == 0 then return nil end

    local bLoc = bot:GetLocation()
    local myTeam = bot:GetTeam()
    local fountain = U.GetTeamFountain(myTeam)

    for i = 1, #projs do
        local p = projs[i]
        if p and p.location and p.velocity and isEnemyProjectile(p, myTeam) then
            local vx, vy = p.velocity.x or 0, p.velocity.y or 0
            local speed = math.sqrt(vx * vx + vy * vy)
            if speed > 150 then
                local dist = U.Dist2D(bLoc, p.location)
                if dist < 1300 then
                    local dx = bLoc.x - p.location.x
                    local dy = bLoc.y - p.location.y
                    local ux, uy = vx / speed, vy / speed
                    local along = dx * ux + dy * uy
                    if along >= -40 and along <= 1250 then
                        local closestX = p.location.x + ux * along
                        local closestY = p.location.y + uy * along
                        local perpDist = math.sqrt((bLoc.x - closestX)^2 + (bLoc.y - closestY)^2)
                        local rad = (p.radius or 100) + 115
                        if perpDist <= rad then
                            -- Pick the perpendicular side closer to our fountain (safer sidestep!)
                            local leftX, leftY   = bLoc.x - uy * 360, bLoc.y + ux * 360
                            local rightX, rightY = bLoc.x + uy * 360, bLoc.y - ux * 360
                            local leftLoc  = Vector(leftX, leftY, bLoc.z or 128)
                            local rightLoc = Vector(rightX, rightY, bLoc.z or 128)
                            local dodgeLoc = (U.Dist2D(leftLoc, fountain) <= U.Dist2D(rightLoc, fountain))
                                and leftLoc or rightLoc
                            return {
                                kind = "dodge_skillshot",
                                desire = 0.94,
                                loc = dodgeLoc,
                                proj = p,
                            }
                        end
                    end
                end
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 2. AoE Danger-Zone Avoidance
--------------------------------------------------------------------------------
function PM.FindAvoidanceZoneEscape(bot)
    if not U.IsValidUnit(bot) or not GetAvoidanceZones then return nil end
    local zones = GetAvoidanceZones()
    if not zones or #zones == 0 then return nil end

    local bLoc = bot:GetLocation()
    local myTeam = bot:GetTeam()
    local fountain = U.GetTeamFountain(myTeam)

    for i = 1, #zones do
        local z = zones[i]
        if z and z.location and z.radius and z.radius > 0 then
            local isEnemyZone = (z.caster == nil) or (z.caster:GetTeam() ~= myTeam)
            if isEnemyZone then
                local d = U.Dist2D(bLoc, z.location)
                if d <= (z.radius + 75) then
                    -- Step cleanly outside zone radius toward safety
                    local outDirX = bLoc.x - z.location.x
                    local outDirY = bLoc.y - z.location.y
                    local len = math.sqrt(outDirX * outDirX + outDirY * outDirY)
                    local escLoc
                    if len < 10 then
                        escLoc = U.PointTowards(bLoc, fountain, z.radius + 220)
                    else
                        escLoc = Vector(
                            z.location.x + (outDirX / len) * (z.radius + 200),
                            z.location.y + (outDirY / len) * (z.radius + 200),
                            bLoc.z or 128
                        )
                    end
                    return {
                        kind = "escape_aoe",
                        desire = 0.91,
                        loc = escLoc,
                    }
                end
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 3. Tower-Dive Counter-Gank TP Reaction
--------------------------------------------------------------------------------
local ALLIED_DEFEND_TOWERS = {
    TOWER_TOP_1, TOWER_MID_1, TOWER_BOT_1,
    TOWER_TOP_2, TOWER_MID_2, TOWER_BOT_2,
}

function PM.FindCounterGankTP(bot)
    if not U.IsValidUnit(bot) or not GetUnitList or not GetTower then return nil end
    if U.GetHealthPct(bot) < 0.62 or U.GetManaPct(bot) < 0.35 then return nil end
    local tp = U.GetTPScroll(bot)
    if not tp then return nil end

    -- Don't TP while enemies are right on top of us
    local immediateEnemies = bot:GetNearbyHeroes(1100, true, BOT_MODE_NONE) or {}
    if #immediateEnemies >= 1 then return nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local allies = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
    local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    if #enemies == 0 then return nil end

    for ti = 1, #ALLIED_DEFEND_TOWERS do
        local tower = GetTower(team, ALLIED_DEFEND_TOWERS[ti])
        if U.IsValidUnit(tower) then
            local tLoc = tower:GetLocation()
            if U.Dist2D(bLoc, tLoc) >= 2600 then
                -- Check if an ally is being dived by 2+ enemies right next to this tower!
                local endangeredAlly = nil
                for ai = 1, #allies do
                    local a = allies[ai]
                    if a ~= bot and U.IsRealHero(a) and U.GetHealthPct(a) < 0.72
                        and U.Dist2D(a:GetLocation(), tLoc) <= 1050 then
                        endangeredAlly = a
                        break
                    end
                end
                if endangeredAlly then
                    local divers = 0
                    for ei = 1, #enemies do
                        local e = enemies[ei]
                        if U.IsValidEnemy(e) and U.IsRealHero(e)
                            and U.Dist2D(e:GetLocation(), tLoc) <= 1150 then
                            divers = divers + 1
                        end
                    end
                    if divers >= 2 then
                        local tpLoc = U.PointTowards(tLoc, U.GetTeamFountain(team), 240)
                        return {
                            kind = "counter_gank_tp",
                            desire = 0.86,
                            item = tp,
                            loc = tpLoc,
                        }
                    end
                end
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 4. Smoke of Deceit & Fog-Flanking Playmaking
--------------------------------------------------------------------------------
function PM.FindSmokeOrFlankPlay(bot, posRole)
    if not U.IsValidUnit(bot) or not GetUnitList then return nil end
    if (DotaTime and DotaTime() or 0) < 360 then return nil end
    if U.GetHealthPct(bot) < 0.65 or U.GetManaPct(bot) < 0.35 then return nil end

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local enemies = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
    if #enemies == 0 then return nil end

    -- 4A. Proactive Smoke of Deceit when 2+ allies are grouped and no enemy sees us
    local smoke = U.FindActiveItem(bot, "item_smoke_of_deceit")
    if smoke and not bot:HasModifier("modifier_smoke_of_deceit") then
        local nearAllies = bot:GetNearbyHeroes(900, false, BOT_MODE_NONE) or {}
        local nearEnemies = bot:GetNearbyHeroes(1250, true, BOT_MODE_NONE) or {}
        if #nearAllies >= 2 and #nearEnemies == 0 then
            return {
                kind = "use_smoke",
                desire = 0.80,
                item = smoke,
            }
        end
    end

    -- 4B. Fog-Flanking Intercept on isolated overextended enemy (for Pos 2/3/4 or Smoked heroes!)
    local isSmoked = bot:HasModifier("modifier_smoke_of_deceit")
    local hasBlink = U.FindActiveItem(bot, "item_blink")
        or U.FindActiveItem(bot, "item_overwhelming_blink")
        or U.FindActiveItem(bot, "item_swift_blink")
        or U.FindActiveItem(bot, "item_arcane_blink")
    if not (isSmoked or hasBlink or posRole == 2 or posRole == 3 or posRole == 4) then
        return nil
    end

    local enemyFountain = U.GetTeamFountain(team == TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT)
    local bestTarget, bestScore = nil, 0

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local eLoc = e:GetLocation()
            local dist = U.Dist2D(bLoc, eLoc)
            if dist >= 750 and dist <= (isSmoked and 4200 or 2600) then
                -- Count nearby enemy backup vs nearby allied help
                local eBackup = 0
                for j = 1, #enemies do
                    if i ~= j and U.IsValidEnemy(enemies[j]) and U.Dist2D(eLoc, enemies[j]:GetLocation()) <= 1500 then
                        eBackup = eBackup + 1
                    end
                end
                if eBackup <= 1 then
                    local score = 60 + (1.0 - U.GetHealthPct(e)) * 45 - (dist / 65.0)
                    if isSmoked then score = score + 25 end
                    if hasBlink then score = score + 15 end
                    if score > bestScore then
                        bestScore = score
                        bestTarget = e
                    end
                end
            end
        end
    end

    if bestTarget and bestScore >= 42 then
        -- Compute angled flanking intercept behind the target's escape route (cuts off retreat!)
        local eLoc = bestTarget:GetLocation()
        local cutOffPoint = U.PointTowards(eLoc, enemyFountain, 420)
        return {
            kind = "flank_gank",
            desire = isSmoked and 0.78 or 0.66,
            loc = cutOffPoint,
            target = bestTarget,
        }
    end
    return nil
end

--------------------------------------------------------------------------------
-- 5. Ranged Combat Kiting & Backline Spacing
--------------------------------------------------------------------------------
function PM.FindKiteStep(bot)
    if not U.IsValidUnit(bot) then return nil end
    local atkRange = bot:GetAttackRange() or 150
    if atkRange < 420 then return nil end -- Ranged heroes & ranged supports only

    local enemies = bot:GetNearbyHeroes(650, true, BOT_MODE_NONE) or {}
    if #enemies == 0 then return nil end

    local bLoc = bot:GetLocation()
    local fountain = U.GetTeamFountain(bot:GetTeam())

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            local eAtkRange = e:GetAttackRange() or 150
            local dist = U.Dist2D(bLoc, e:GetLocation())
            -- Enemy melee core is right in our face while we are squishy / low HP!
            if eAtkRange <= 300 and dist < 330 and U.GetHealthPct(bot) < 0.72 then
                local awayX = bLoc.x - e:GetLocation().x
                local awayY = bLoc.y - e:GetLocation().y
                local len = math.sqrt(awayX * awayX + awayY * awayY)
                local kiteLoc
                if len < 10 then
                    kiteLoc = U.PointTowards(bLoc, fountain, 380)
                else
                    local rawAway = Vector(bLoc.x + (awayX / len) * 320, bLoc.y + (awayY / len) * 320, bLoc.z or 128)
                    -- Blend away-from-enemy with toward-fountain so we kite back into allies!
                    kiteLoc = U.PointTowards(rawAway, fountain, 140)
                end
                return {
                    kind = "kite_back",
                    desire = 0.76,
                    loc = kiteLoc,
                }
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- Unified Evaluation & Execution Entry Points (for mode_roam_generic.lua)
--------------------------------------------------------------------------------
function PM.Evaluate(bot, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return 0, nil end
    if bot:IsChanneling() or bot:IsStunned() or bot:IsHexed() or bot:IsRooted() then
        return 0, nil
    end

    -- Only trigger instant high-value reactive micro (sidestep skillshots & exit lethal AoE zones).
    -- Avoids wandering flanks, kite-move loops, and unnecessary counter-gank TP spam!
    local play = PM.FindSkillshotDodge(bot)
        or PM.FindAvoidanceZoneEscape(bot)

    local pid = bot:GetPlayerID()
    if play then
        play.expires = getNow() + 0.6
        activePlay[pid] = play
        return play.desire, play
    end
    activePlay[pid] = nil
    return 0, nil
end

function PM.Execute(bot)
    if not U.IsValidUnit(bot) then return false end
    local pid = bot:GetPlayerID()
    local play = activePlay[pid]
    if not play or getNow() > (play.expires or 0) then
        activePlay[pid] = nil
        return false
    end

    if play.kind == "dodge_skillshot" or play.kind == "escape_aoe" or play.kind == "kite_back" or play.kind == "flank_gank" then
        if play.loc then
            bot:Action_MoveToLocation(play.loc)
            return true
        end
    elseif play.kind == "counter_gank_tp" and play.item and play.loc then
        if play.item:IsFullyCastable() then
            bot:Action_UseAbilityOnLocation(play.item, play.loc)
            return true
        end
    elseif play.kind == "use_smoke" and play.item then
        if play.item:IsFullyCastable() then
            bot:Action_UseAbility(play.item)
            return true
        end
    end
    return false
end

return PM
