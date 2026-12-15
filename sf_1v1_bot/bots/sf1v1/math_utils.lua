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

--------------------------------------------------------------------------------
-- Multi-Hero (5v5) Detection, Targeting, Threat & Item Helpers
--------------------------------------------------------------------------------
function M.GetEnemyTeam(bot)
    local t = (bot and bot.GetTeam and bot:GetTeam()) or TEAM_RADIANT
    return (t == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
end

-- Auto-detects 5v5 / multi-hero matches (>1 player on either team) vs pure 1v1!
function M.IsMultiHeroMode(bot)
    if C.FORCE_5V5_MODE then return true end
    if GetTeamPlayers then
        local myTeam = (bot and bot.GetTeam and bot:GetTeam()) or (GetTeam and GetTeam()) or TEAM_RADIANT
        local enTeam = (myTeam == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
        local myP = GetTeamPlayers(myTeam)
        local enP = GetTeamPlayers(enTeam)
        if (myP and #myP > 1) or (enP and #enP > 1) then
            return true
        end
    end
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local list = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        local realCnt = 0
        for i = 1, #list do
            local u = list[i]
            if u and (not u.IsNull or not u:IsNull()) and (not u.IsIllusion or not u:IsIllusion()) then
                realCnt = realCnt + 1
            end
        end
        if realCnt > 1 then return true end
    end
    return false
end

function M.GetAllEnemies(bot, maxRange)
    local out = {}
    local seen = {}
    local bLoc = M.IsValid(bot) and bot:GetLocation() or nil
    local function add(u)
        if not M.IsValidEnemy(u) then return end
        if u.IsIllusion and u:IsIllusion() then return end
        if seen[u] then return end
        if maxRange and bLoc and M.Dist2D(bLoc, u:GetLocation()) > maxRange then return end
        seen[u] = true
        out[#out + 1] = u
    end
    if M.IsValid(bot) and bot.GetNearbyHeroes then
        local near = bot:GetNearbyHeroes(math.min(maxRange or 1600, 1600), true, BOT_MODE_NONE) or {}
        for i = 1, #near do add(near[i]) end
    end
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then
        local all = GetUnitList(UNIT_LIST_ENEMY_HEROES) or {}
        for i = 1, #all do add(all[i]) end
    end
    return out
end

function M.GetAllAllies(bot, maxRange)
    local out = {}
    local seen = {}
    local bLoc = M.IsValid(bot) and bot:GetLocation() or nil
    local function add(u)
        if not M.IsValid(u) or u == bot then return end
        if u.IsIllusion and u:IsIllusion() then return end
        if seen[u] then return end
        if maxRange and bLoc and M.Dist2D(bLoc, u:GetLocation()) > maxRange then return end
        seen[u] = true
        out[#out + 1] = u
    end
    if M.IsValid(bot) and bot.GetNearbyHeroes then
        local near = bot:GetNearbyHeroes(math.min(maxRange or 1600, 1600), false, BOT_MODE_NONE) or {}
        for i = 1, #near do add(near[i]) end
    end
    if GetUnitList and UNIT_LIST_ALLIED_HEROES then
        local all = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
        for i = 1, #all do add(all[i]) end
    end
    return out
end

function M.CountNearbyHeroes(list, loc, radius)
    if not list or not loc then return 0 end
    local cnt = 0
    for i = 1, #list do
        local u = list[i]
        if M.IsValid(u) and M.Dist2D(u:GetLocation(), loc) <= radius then
            cnt = cnt + 1
        end
    end
    return cnt
end

-- Priority-weighted primary target selector (works identically for 1v1 and 5v5!)
function M.GetPrimaryEnemy(bot, enemies, maxRange)
    if not M.IsValid(bot) then return nil end
    enemies = enemies or M.GetAllEnemies(bot, maxRange or 1600)
    if #enemies == 0 then return nil end
    if #enemies == 1 then
        if not maxRange or M.UnitDist(bot, enemies[1]) <= maxRange then
            return enemies[1]
        end
        return nil
    end

    local bLoc = bot:GetLocation()
    local best, bestScore = nil, -99999
    for i = 1, #enemies do
        local e = enemies[i]
        if M.IsValidEnemy(e) then
            local d = M.Dist2D(bLoc, e:GetLocation())
            if (not maxRange) or d <= maxRange then
                local sc = 200 - d * 0.14
                local hpPct = M.HealthPct(e)
                local eHp = e:GetHealth() or 9999
                -- Huge focus-fire priority for channeling, low HP killable, or Raze-stacked targets!
                if e.IsChanneling and e:IsChanneling() then sc = sc + 140 end
                if hpPct < 0.35 then sc = sc + 120 elseif hpPct < 0.60 then sc = sc + 45 end
                if eHp <= M.EstimateAutoDamage(bot, e) * 3.0 then sc = sc + 95 end
                sc = sc + M.GetRazeStacks(e) * 40
                -- Prefer squishy high-DPS targets over full-HP armor tanks
                local armor = (e.GetArmor and e:GetArmor()) or 5
                sc = sc - math.max(0, armor - 10) * 3.0
                if e.IsInvulnerable and e:IsInvulnerable() then sc = sc - 180 end
                if sc > bestScore then
                    bestScore = sc
                    best = e
                end
            end
        end
    end
    return best
end

-- Dynamic effective attack range (accounts for Dragon Lance / Hurricane Pike / neutral range bonuses!)
function M.GetAttackRange(bot)
    if not M.IsValid(bot) then return C.ATTACK_RANGE end
    local r = (bot.GetAttackRange and bot:GetAttackRange()) or C.ATTACK_RANGE
    if r < 400 then r = C.ATTACK_RANGE end
    if M.FindItem(bot, "item_hurricane_pike", false) or M.FindItem(bot, "item_dragon_lance", false) then
        r = math.max(r, C.ATTACK_RANGE + 150)
    end
    return r
end

-- Requiem cast point accounting for Arcane Blink cast-point reduction!
function M.GetRequiemCastPoint(bot)
    if M.IsValid(bot) and bot.HasModifier and bot:HasModifier("modifier_item_arcane_blink_buff") then
        return C.REQUIEM_CAST_POINT * 0.55
    end
    return C.REQUIEM_CAST_POINT
end

function M.FindAnyReadyItem(bot, names)
    for i = 1, #names do
        local it, sl = M.FindReadyItem(bot, names[i])
        if it then return it, names[i], sl end
    end
    return nil, nil, -1
end

-- Detect whether SF currently suffers a dispellable debuff (triggers Manta / Satanic / Eul's / BKB!)
function M.HasDispellableDebuff(bot)
    if not M.IsValid(bot) then return false end
    if bot.IsSilenced and bot:IsSilenced() then return true end
    if bot.IsRooted and bot:IsRooted() then return true end
    if bot.IsDisarmed and bot:IsDisarmed() then return true end
    if bot.HasModifier then
        local badMods = {
            "modifier_item_spirit_vessel_damage",
            "modifier_item_urn_damage",
            "modifier_orchid_malevolence_debuff",
            "modifier_bloodthorn_debuff",
            "modifier_rod_of_atos_debuff",
            "modifier_gungnir_debuff",
            "modifier_skywrath_mage_ancient_seal",
            "modifier_silencer_global_silence",
            "modifier_silencer_last_word",
            "modifier_drowranger_wave_of_silence",
            "modifier_treant_overgrowth",
            "modifier_crystal_maiden_frostbite",
            "modifier_nevermore_shadowraze_debuff",
        }
        for i = 1, #badMods do
            if bot:HasModifier(badMods[i]) then return true end
        end
    end
    return false
end

-- Check if any enemy hero or item poses an invisibility threat (for Sentry / Dust!)
function M.HasInvisThreat(enemies)
    if not enemies then return false end
    for i = 1, #enemies do
        local e = enemies[i]
        if e and (not e.IsNull or not e:IsNull()) then
            local name = (e.GetUnitName and e:GetUnitName()) or ""
            if C.INVIS_HEROES[name] then return true end
            if e.FindItemSlot then
                if e:FindItemSlot("item_invis_sword") >= 0
                    or e:FindItemSlot("item_silver_edge") >= 0
                    or e:FindItemSlot("item_glimmer_cape") >= 0 then
                    return true
                end
            end
        end
    end
    return false
end

-- Find the optimal cluster point covering the most enemies within `radius` (for Blink->Requiem & multi-Raze!)
function M.FindEnemyClusterCenter(enemies, radius, maxFromLoc, maxFromDist)
    if not enemies or #enemies == 0 then return nil, 0 end
    local bestLoc, bestCnt = nil, 0
    for i = 1, #enemies do
        local ei = enemies[i]
        if M.IsValidEnemy(ei) and not (ei.IsInvulnerable and ei:IsInvulnerable()) then
            local li = ei:GetLocation()
            if (not maxFromLoc) or M.Dist2D(maxFromLoc, li) <= (maxFromDist or 1400) then
                local sumX, sumY, cnt = 0, 0, 0
                for j = 1, #enemies do
                    local ej = enemies[j]
                    if M.IsValidEnemy(ej) and M.Dist2D(li, ej:GetLocation()) <= radius then
                        local lj = ej:GetLocation()
                        sumX = sumX + lj.x
                        sumY = sumY + lj.y
                        cnt = cnt + 1
                    end
                end
                if cnt > bestCnt then
                    bestCnt = cnt
                    bestLoc = Vector(sumX / cnt, sumY / cnt, li.z or 128)
                end
            end
        end
    end
    return bestLoc, bestCnt
end

return M
