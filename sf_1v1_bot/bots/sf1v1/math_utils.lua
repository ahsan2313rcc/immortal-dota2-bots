--------------------------------------------------------------------------------
-- OpenSF 1v1: Precision Geometry, Velocity Tracking & Combat Damage Math
-- Zero-dependency, 30-Hz-safe math utilities for frame-perfect 1v1 SF play.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")

local M = {}

local RAD2DEG = 180.0 / math.pi
local DEG2RAD = math.pi / 180.0

-- Per-unit velocity tracking history for accurate Raze lead prediction
local velTrack = {} -- [key] = { x, y, t, vx, vy }

function M.ResetForTest()
    velTrack = {}
end

function M.Now()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

function M.IsValid(u)
    return u ~= nil and (not u.IsNull or not u:IsNull()) and (not u.IsAlive or u:IsAlive())
end

function M.IsValidEnemy(u)
    return M.IsValid(u) and (not u.CanBeSeen or u:CanBeSeen())
end

function M.Dist2D(a, b)
    if not a or not b then return 99999 end
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

function M.UnitDist(u1, u2)
    if not M.IsValid(u1) or not M.IsValid(u2) then return 99999 end
    return M.Dist2D(u1:GetLocation(), u2:GetLocation())
end

function M.PointTowards(fromLoc, toLoc, dist)
    if not fromLoc or not toLoc then return fromLoc end
    local dx = toLoc.x - fromLoc.x
    local dy = toLoc.y - fromLoc.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1e-4 then return Vector(fromLoc.x, fromLoc.y, fromLoc.z or 128) end
    local s = dist / len
    return Vector(fromLoc.x + dx * s, fromLoc.y + dy * s, fromLoc.z or 128)
end

function M.PointAlongFacing(origin, facingDeg, dist)
    local rad = (facingDeg or 0) * DEG2RAD
    return Vector(
        origin.x + math.cos(rad) * dist,
        origin.y + math.sin(rad) * dist,
        origin.z or 128
    )
end

function M.DesiredFacingDeg(fromLoc, toLoc)
    local dx = toLoc.x - fromLoc.x
    local dy = toLoc.y - fromLoc.y
    local deg = math.atan2(dy, dx) * RAD2DEG
    if deg < 0 then deg = deg + 360 end
    return deg
end

function M.AngleDiffDeg(a, b)
    local d = ((a - b + 180) % 360) - 180
    return math.abs(d)
end

function M.IsFacingPoint(bot, targetLoc, toleranceDeg)
    if not M.IsValid(bot) or not targetLoc then return false end
    local tol = toleranceDeg or 8.0
    -- Prefer Valve's exact C++ IsFacingLocation check when available (immune to angle-wrap mismatches!)
    if bot.IsFacingLocation then
        if not bot:IsFacingLocation(targetLoc, tol) then
            return false
        end
    end
    local f = (bot.GetFacing and bot:GetFacing()) or 0
    local want = M.DesiredFacingDeg(bot:GetLocation(), targetLoc)
    return M.AngleDiffDeg(f, want) <= tol
end

function M.HealthPct(u)
    if not M.IsValid(u) then return 0 end
    local maxHp = u:GetMaxHealth() or 1
    if maxHp <= 0 then return 0 end
    return (u:GetHealth() or 0) / maxHp
end

function M.ManaPct(u)
    if not M.IsValid(u) then return 0 end
    local maxMp = u:GetMaxMana() or 1
    if maxMp <= 0 then return 0 end
    return (u:GetMana() or 0) / maxMp
end

function M.GetModifierStacks(u, modName)
    if not M.IsValid(u) or not modName then return 0 end
    if u.GetModifierByName and u.GetModifierStackCount then
        local idx = u:GetModifierByName(modName)
        if type(idx) == "number" and idx >= 0 then
            return u:GetModifierStackCount(idx) or 0
        end
    end
    if u.HasModifier and u:HasModifier(modName) then
        return 1
    end
    return 0
end

function M.GetModifierRemaining(u, modName)
    if not M.IsValid(u) or not modName then return 0 end
    if u.GetModifierByName and u.GetModifierRemainingDuration then
        local idx = u:GetModifierByName(modName)
        if type(idx) == "number" and idx >= 0 then
            return u:GetModifierRemainingDuration(idx) or 0
        end
    end
    return 0
end

function M.GetSouls(sf)
    return M.GetModifierStacks(sf, "modifier_nevermore_necromastery")
end

function M.GetRazeStacks(unit)
    return M.GetModifierStacks(unit, "modifier_nevermore_shadowraze_debuff")
end

-- Update & estimate smooth 2D velocity for any visible unit (works even if GetVelocity is unavailable)
function M.UpdateAndGetVelocity(unit)
    if not M.IsValid(unit) then return 0, 0 end
    if unit.GetVelocity then
        local v = unit:GetVelocity()
        if v and ((v.x or 0) ~= 0 or (v.y or 0) ~= 0) then
            return v.x or 0, v.y or 0
        end
    end
    local key = (unit.GetPlayerID and tostring(unit:GetPlayerID())) or tostring(unit)
    local loc = unit:GetLocation()
    local now = M.Now()
    local prev = velTrack[key]
    if prev and now > prev.t and (now - prev.t) <= 0.6 then
        local dt = now - prev.t
        local rawVx = (loc.x - prev.x) / dt
        local rawVy = (loc.y - prev.y) / dt
        -- Clamp implausible teleport spikes
        local spd = math.sqrt(rawVx * rawVx + rawVy * rawVy)
        if spd > 600 then rawVx, rawVy = 0, 0 end
        local vx = prev.vx * 0.45 + rawVx * 0.55
        local vy = prev.vy * 0.45 + rawVy * 0.55
        velTrack[key] = { x = loc.x, y = loc.y, t = now, vx = vx, vy = vy }
        return vx, vy
    end
    velTrack[key] = { x = loc.x, y = loc.y, t = now, vx = 0, vy = 0 }
    return 0, 0
end

function M.PredictLocation(unit, leadSeconds, maxLeadDist)
    if not M.IsValid(unit) then return nil end
    local loc = unit:GetLocation()
    if (leadSeconds or 0) <= 0 then return loc end
    if unit.IsRooted and unit:IsRooted() then return loc end
    if unit.IsStunned and unit:IsStunned() then return loc end
    local vx, vy = M.UpdateAndGetVelocity(unit)
    local dx = vx * leadSeconds
    local dy = vy * leadSeconds
    local cap = maxLeadDist or 125
    local d = math.sqrt(dx * dx + dy * dy)
    if d > cap and d > 0 then
        dx = dx * (cap / d)
        dy = dy * (cap / d)
    end
    return Vector(loc.x + dx, loc.y + dy, loc.z or 128)
end

-- Exact Dota 2 physical damage multiplier from armor: 1 - (0.06 * A) / (1 + 0.06 * |A|)
function M.ArmorMultiplier(armor)
    armor = armor or 0
    local red = (0.06 * armor) / (1.0 + 0.06 * math.abs(armor))
    return 1.0 - red
end

-- Exact auto-attack damage SF deals to a target (creep or hero)
function M.EstimateAutoDamage(attacker, target)
    if not M.IsValid(attacker) or not M.IsValid(target) then return 40 end
    local raw = (attacker.GetAttackDamage and attacker:GetAttackDamage()) or 48
    local armor = (target.GetArmor and target:GetArmor()) or 2
    local dmg = raw * M.ArmorMultiplier(armor)
    return math.max(1, dmg - 1.0)
end

-- Exact SF Shadowraze post-resistance magic damage onto a target (accounting for stacking debuff!)
function M.EstimateRazeDamage(sf, target, extraStacks)
    if not M.IsValid(sf) or not M.IsValid(target) then return 0 end
    local r1 = sf.GetAbilityByName and sf:GetAbilityByName("nevermore_shadowraze1") or nil
    local lvl = (r1 and r1.GetLevel and r1:GetLevel()) or 0
    if lvl <= 0 then return 0 end
    local base = C.RAZE_BASE_DMG[lvl] or 90
    local perStack = C.RAZE_STACK_BONUS[lvl] or 50
    local stacks = M.GetRazeStacks(target) + (extraStacks or 0)
    local raw = base + perStack * stacks
    local mres = (target.GetMagicResist and target:GetMagicResist()) or (target:IsHero() and 0.25 or 0.0)
    local block = 0
    if target:IsHero() and target.FindItemSlot and target:FindItemSlot("item_infused_raindrop") >= 0 then
        local sl = target:FindItemSlot("item_infused_raindrop")
        local it = target.GetItemInSlot and target:GetItemInSlot(sl) or nil
        if it and it.IsFullyCastable and it:IsFullyCastable() then
            block = 120
        end
    end
    return math.max(0, raw * (1.0 - mres) - block)
end

-- Total burst damage from landing N consecutive Razes (accounting for stacking!)
function M.EstimateMultiRazeDamage(sf, target, count)
    local total = 0
    for i = 0, (count or 1) - 1 do
        total = total + M.EstimateRazeDamage(sf, target, i)
    end
    return total
end

-- Effective attack point scaled accurately by attack speed (SF BAT = 1.7s, base AP = 0.50s)
function M.GetEffectiveAttackPoint(unit)
    if not M.IsValid(unit) then return C.BASE_ATTACK_POINT end
    local baseAp = (unit.GetAttackPoint and unit:GetAttackPoint()) or C.BASE_ATTACK_POINT
    if baseAp <= 0.05 then baseAp = C.BASE_ATTACK_POINT end
    if unit.GetSecondsPerAttack then
        local spa = unit:GetSecondsPerAttack()
        if spa and spa > 0.15 and spa < 1.65 then
            return math.max(0.14, baseAp * (spa / 1.70))
        end
    end
    return baseAp
end

-- Exact time (seconds) until our auto-attack projectile hits `target`
function M.TimeToHit(attacker, target)
    local ap = M.GetEffectiveAttackPoint(attacker)
    local dist = M.UnitDist(attacker, target)
    return ap + (dist / C.PROJECTILE_SPEED)
end

function M.GetReadyAbility(bot, name)
    if not M.IsValid(bot) or not bot.GetAbilityByName then return nil end
    local ab = bot:GetAbilityByName(name)
    if ab and (not ab.GetLevel or ab:GetLevel() > 0) and ab.IsFullyCastable and ab:IsFullyCastable() then
        return ab
    end
    return nil
end

function M.FindItem(bot, itemName, includeBackpack)
    if not M.IsValid(bot) or not bot.FindItemSlot then return nil, -1 end
    local sl = bot:FindItemSlot(itemName)
    local maxSlot = includeBackpack and 8 or 5
    if sl ~= nil and sl >= 0 and sl <= maxSlot then
        return bot:GetItemInSlot(sl), sl
    end
    return nil, -1
end

function M.FindReadyItem(bot, itemName)
    local it, sl = M.FindItem(bot, itemName, false)
    if it and it.IsFullyCastable and it:IsFullyCastable() then
        return it, sl
    end
    return nil, -1
end

-- Find the enemy Shadow Fiend (or 1v1 mid opponent hero)
function M.GetOpponentHero(bot)
    local enemies = bot:GetNearbyHeroes(1600, true, BOT_MODE_NONE) or {}
    for i = 1, #enemies do
        local e = enemies[i]
        if M.IsValidEnemy(e) and (not e.IsIllusion or not e:IsIllusion()) then
            return e
        end
    end
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local all = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #all do
            local e = all[i]
            if M.IsValidEnemy(e) and (not e.IsIllusion or not e:IsIllusion()) then
                return e
            end
        end
    end
    return nil
end

function M.GetMidT1(team)
    if GetTower and TOWER_MID_1 then
        local t = GetTower(team, TOWER_MID_1)
        if M.IsValid(t) then return t end
    end
    return nil
end

-- Estimate immediate lethal incoming damage over the next ~0.65s (tracking projectiles + active enemy Raze!)
function M.EstimateIncomingBurst(bot, enemy)
    if not M.IsValid(bot) then return 0, false end
    local burst = 0
    local hasProj = false
    local bLoc = bot:GetLocation()

    -- 1. Incoming tracking projectiles (enemy SF auto-attacks, tower shots, ranged creeps!)
    if bot.GetIncomingTrackingProjectiles then
        local projs = bot:GetIncomingTrackingProjectiles() or {}
        for i = 1, #projs do
            local p = projs[i]
            if p and p.location and M.Dist2D(bLoc, p.location) <= 750 then
                hasProj = true
                if p.caster and M.IsValid(p.caster) then
                    if p.caster:IsHero() then
                        burst = burst + M.EstimateAutoDamage(p.caster, bot)
                    elseif p.caster:IsTower() then
                        burst = burst + 90 * M.ArmorMultiplier(bot:GetArmor() or 2)
                    else
                        burst = burst + 22
                    end
                else
                    burst = burst + 55
                end
            end
        end
    end

    -- 2. Enemy SF currently winding up a Shadowraze aimed at us!
    if M.IsValidEnemy(enemy) and enemy.GetCurrentActiveAbility then
        local curAb = enemy:GetCurrentActiveAbility()
        if curAb and curAb.GetName then
            local an = curAb:GetName() or ""
            for idx = 1, 3 do
                if an == C.RAZE_NAMES[idx] then
                    local center = M.PointAlongFacing(enemy:GetLocation(), enemy:GetFacing() or 0, C.RAZE_DIST[idx])
                    if M.Dist2D(bLoc, center) <= C.RAZE_RADIUS + 35 then
                        burst = burst + M.EstimateRazeDamage(enemy, bot, 0)
                    end
                end
            end
        end
    end

    return burst, hasProj
end

return M
