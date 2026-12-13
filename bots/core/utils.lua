--------------------------------------------------------------------------------
-- ImmortalAI: Core Utilities, Vector Math, Combat Analytics & Unit Helpers
-- Compatible with Lua 5.1 / LuaJIT 2.1 (Dota 2 VScript Bot Engine)
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")

local U = {}

--------------------------------------------------------------------------------
-- Bitwise Compatibility (Dota 2 Bot Sandbox Safe — NO pcall / require / _G!)
--------------------------------------------------------------------------------
function U.BitAnd(a, b)
    if not a or not b then return 0 end
    if bit and bit.band then
        return bit.band(a, b)
    end
    local result, bitval = 0, 1
    local x, y = math.floor(a), math.floor(b)
    if x < 0 then x = x + 4294967296 end
    if y < 0 then y = y + 4294967296 end
    while x > 0 and y > 0 do
        if (x % 2 == 1) and (y % 2 == 1) then
            result = result + bitval
        end
        bitval = bitval * 2
        x = math.floor(x / 2)
        y = math.floor(y / 2)
    end
    return result
end

function U.HasFlag(mask, flag)
    if not mask or not flag or flag == 0 then return false end
    return U.BitAnd(mask, flag) ~= 0
end

--------------------------------------------------------------------------------
-- Math & Vector Geometry
--------------------------------------------------------------------------------
function U.Clamp(val, lo, hi)
    if val < lo then return lo end
    if val > hi then return hi end
    return val
end

function U.Lerp(a, b, t)
    return a + (b - a) * U.Clamp(t, 0, 1)
end

function U.Dist2D(a, b)
    if not a or not b then return 99999 end
    local dx = a.x - b.x
    local dy = a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

function U.Dist2DSqr(a, b)
    if not a or not b then return 999999999 end
    local dx = a.x - b.x
    local dy = a.y - b.y
    return dx * dx + dy * dy
end

function U.Direction2D(from, to)
    local dx = to.x - from.x
    local dy = to.y - from.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.0001 then
        return Vector(1, 0, 0)
    end
    return Vector(dx / len, dy / len, 0)
end

function U.PointTowards(from, to, dist)
    local dir = U.Direction2D(from, to)
    return Vector(from.x + dir.x * dist, from.y + dir.y * dist, from.z or 0)
end

function U.PointAwayFrom(from, threat, dist)
    local dir = U.Direction2D(threat, from)
    return Vector(from.x + dir.x * dist, from.y + dir.y * dist, from.z or 0)
end

function U.Midpoint(a, b)
    return Vector((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, ((a.z or 0) + (b.z or 0)) * 0.5)
end

function U.Centroid(points)
    if not points or #points == 0 then return Vector(0, 0, 0) end
    local sx, sy, sz = 0, 0, 0
    for i = 1, #points do
        sx = sx + points[i].x
        sy = sy + points[i].y
        sz = sz + (points[i].z or 0)
    end
    local n = #points
    return Vector(sx / n, sy / n, sz / n)
end

function U.AngleDiffDegrees(a, b)
    local d = (b - a + 180) % 360 - 180
    return math.abs(d)
end

function U.FacingAngleToLocation(unit, loc)
    if not U.IsValidUnit(unit) or not loc then return 180 end
    local uLoc = unit:GetLocation()
    local targetAngle = math.deg(math.atan2(loc.y - uLoc.y, loc.x - uLoc.x))
    if targetAngle < 0 then targetAngle = targetAngle + 360 end
    return U.AngleDiffDegrees(unit:GetFacing(), targetAngle)
end

-- Approximate turn time in seconds (Dota average turn rate ~0.6 rad per 0.03s)
function U.EstimateTurnTime(unit, loc)
    local deg = U.FacingAngleToLocation(unit, loc)
    if deg <= 11.5 then return 0.0 end
    return (deg / 360.0) * 0.30
end

--------------------------------------------------------------------------------
-- Unit Validation & Filtering
--------------------------------------------------------------------------------
function U.IsValidUnit(unit)
    if unit == nil then return false end
    if unit.IsNull and unit:IsNull() then return false end
    return unit:IsAlive()
end

function U.IsValidEnemy(unit)
    if not U.IsValidUnit(unit) then return false end
    if unit.CanBeSeen and not unit:CanBeSeen() then return false end
    return true
end

function U.IsRealHero(unit)
    if not U.IsValidUnit(unit) then return false end
    if not unit:IsHero() then return false end
    if unit:IsIllusion() then return false end
    -- Filter Spirit Bear / Tempest Double edge checks while allowing targeting
    return true
end

function U.IsRanged(unit)
    if not U.IsValidUnit(unit) then return false end
    return unit:GetAttackRange() > 260
end

function U.GetHealthPct(unit)
    if not U.IsValidUnit(unit) then return 0 end
    local maxHp = unit:GetMaxHealth()
    if maxHp <= 0 then return 0 end
    return unit:GetHealth() / maxHp
end

function U.GetManaPct(unit)
    if not U.IsValidUnit(unit) then return 0 end
    local maxMp = unit:GetMaxMana()
    if maxMp <= 0 then return 1.0 end
    return unit:GetMana() / maxMp
end

function U.IsDisabled(unit)
    if not U.IsValidUnit(unit) then return false end
    return unit:IsStunned() or unit:IsHexed() or unit:IsNightmared() or unit:IsRooted()
end

function U.IsHardDisabled(unit)
    if not U.IsValidUnit(unit) then return false end
    return unit:IsStunned() or unit:IsHexed() or unit:IsNightmared()
end

function U.IsUnableToAct(bot)
    if not U.IsValidUnit(bot) then return true end
    return bot:IsStunned()
        or bot:IsHexed()
        or bot:IsNightmared()
        or bot:IsInvulnerable()
        or bot:IsChanneling()
        or bot:IsUsingAbility()
        or bot:IsCastingAbility()
end

function U.HasAnyModifier(unit, modList)
    if not U.IsValidUnit(unit) or not modList then return false end
    for i = 1, #modList do
        if unit:HasModifier(modList[i]) then
            return true
        end
    end
    return false
end

function U.IsInvulnerableOrProtected(unit)
    if not U.IsValidUnit(unit) then return true end
    if unit:IsInvulnerable() then return true end
    return U.HasAnyModifier(unit, C.INVULNERABLE_MODIFIERS)
end

function U.HasDispellableDebuff(unit)
    if not U.IsValidUnit(unit) then return false end
    if unit:IsSilenced() or unit:IsRooted() then return true end
    return U.HasAnyModifier(unit, C.DISPELLABLE_DEBUFFS)
end

-- Check remaining stun/hex duration on target for Immortal chain-stun discipline
function U.GetRemainingHardDisable(unit)
    if not U.IsValidUnit(unit) then return 0 end
    if not U.IsHardDisabled(unit) then return 0 end
    local maxRem = 0
    local numMods = unit:NumModifiers() or 0
    for i = 0, numMods - 1 do
        local name = unit:GetModifierName(i)
        if name and (
            string.find(name, "stun")
            or string.find(name, "hex")
            or string.find(name, "sheep")
            or string.find(name, "bash")
            or string.find(name, "shackle")
            or string.find(name, "black_hole")
            or string.find(name, "fiends_grip")
            or string.find(name, "chronosphere")
            or string.find(name, "ravage")
            or string.find(name, "sleep")
            or string.find(name, "nightmare")
            or string.find(name, "cyclone")
            or string.find(name, "eul")
            or string.find(name, "telekinesis")
            or string.find(name, "lasso")
            or string.find(name, "dismember")
        ) then
            local rem = unit:GetModifierRemainingDuration(i) or 0
            if rem > maxRem then maxRem = rem end
        end
    end
    return maxRem
end

function U.ShouldChainDisable(target, castPoint)
    if not U.IsValidEnemy(target) then return false end
    local rem = U.GetRemainingHardDisable(target)
    if rem <= 0 then return true end
    return rem <= ((castPoint or 0.25) + C.CHAIN_STUN_BUFFER)
end

function U.IsChannelingPrioritySpell(unit)
    if not U.IsValidEnemy(unit) then return false end
    if not unit:IsChanneling() then return false end
    local active = unit:GetCurrentActiveAbility()
    if active then
        local name = active:GetName()
        for i = 1, #C.PRIORITY_CHANNELS do
            if name == C.PRIORITY_CHANNELS[i] then
                return true
            end
        end
    end
    return true -- Any enemy channel is worth interrupting
end

--------------------------------------------------------------------------------
-- Damage, Armor, EHP & Projectile Timing Math
--------------------------------------------------------------------------------
function U.PhysicalDamageMultiplier(armor)
    local a = armor or 0
    local mult = 1.0 - ((0.06 * a) / (1.0 + 0.06 * math.abs(a)))
    return U.Clamp(mult, 0.05, 2.0)
end

function U.EstimatePhysicalDamage(attacker, target)
    if not U.IsValidUnit(attacker) or not U.IsValidUnit(target) then return 0 end
    local raw = attacker:GetAttackDamage() or 50
    -- Quelling Blade bonus against non-hero creeps
    if attacker:IsHero() and not target:IsHero() and not target:IsBuilding() then
        local qbSlot = attacker:FindItemSlot("item_quelling_blade")
        local bfSlot = attacker:FindItemSlot("item_bfury")
        if bfSlot >= 0 and bfSlot <= 5 then
            raw = raw + (U.IsRanged(attacker) and 6 or 12)
        elseif qbSlot >= 0 and qbSlot <= 5 then
            raw = raw + (U.IsRanged(attacker) and 4 or 8)
        end
    end
    local mult = U.PhysicalDamageMultiplier(target:GetArmor())
    if attacker.GetAttackCombatProficiency then
        local prof = attacker:GetAttackCombatProficiency(target)
        if prof and prof > 0 then mult = mult * prof end
    end
    if target.GetDefendCombatProficiency then
        local dprof = target:GetDefendCombatProficiency(attacker)
        if dprof and dprof > 0 then mult = mult * dprof end
    end
    return raw * mult
end

function U.GetTimeToHit(attacker, target)
    if not U.IsValidUnit(attacker) or not U.IsValidUnit(target) then return 0.5 end
    local atkPoint = attacker:GetAttackPoint() or 0.35
    local atkSpeed = attacker:GetAttackSpeed() or 1.0
    -- In Dota 2 API, GetAttackSpeed returns multiplier (~1.0 at 100 AS) or raw AS (>10)
    if atkSpeed > 10 then
        atkSpeed = atkSpeed / 100.0
    end
    atkSpeed = math.max(0.2, atkSpeed)
    local swingTime = atkPoint / atkSpeed

    local travelTime = 0.0
    local dist = GetUnitToUnitDistance(attacker, target)
    local effRange = (attacker:GetAttackRange() or 150) + (target:GetBoundingRadius() or 24)
    local walkTime = 0.0
    if dist > effRange then
        local ms = math.max(100, attacker:GetCurrentMovementSpeed() or 300)
        walkTime = (dist - effRange) / ms
    end

    if U.IsRanged(attacker) then
        local projSpeed = attacker:GetAttackProjectileSpeed() or 900
        if projSpeed > 0 then
            travelTime = math.min(dist, effRange) / projSpeed
        end
    end

    local turnTime = U.EstimateTurnTime(attacker, target:GetLocation())
    return walkTime + turnTime + swingTime + travelTime
end

-- Predicts a creep's HP after `horizon` seconds accounting for incoming tracking
-- projectiles AND nearby attacking creeps / towers!
function U.PredictUnitHealth(unit, horizon, nearbyAllies, nearbyEnemies, nearbyTowers)
    if not U.IsValidUnit(unit) then return 0 end
    local hp = unit:GetHealth()
    local regen = (unit:GetHealthRegen() or 0) * horizon
    local incomingDmg = 0
    local uLoc = unit:GetLocation()

    -- 1. Account for every incoming tracking projectile (ranged creeps, towers, heroes)
    local projectiles = unit:GetIncomingTrackingProjectiles()
    if projectiles then
        for i = 1, #projectiles do
            local p = projectiles[i]
            if p and p.location and p.is_attack then
                local dist = U.Dist2D(p.location, uLoc)
                local speed = 900
                local dmg = 24
                if p.caster and U.IsValidUnit(p.caster) then
                    speed = p.caster:GetAttackProjectileSpeed() or 900
                    if speed <= 0 then speed = 900 end
                    dmg = U.EstimatePhysicalDamage(p.caster, unit)
                end
                local eta = dist / speed
                if eta <= horizon + 0.05 then
                    incomingDmg = incomingDmg + dmg
                end
            end
        end
    end

    -- 2. Account for melee/ranged attackers currently swinging at this unit
    local function addAttackers(list)
        if not list then return end
        for i = 1, #list do
            local a = list[i]
            if U.IsValidUnit(a) and a:GetTeam() ~= unit:GetTeam() then
                local atkTarget = a:GetAttackTarget()
                if atkTarget == unit then
                    local spa = a:GetSecondsPerAttack() or 1.0
                    local lastAtk = a:GetLastAttackTime() or 0
                    local now = GameTime()
                    local nextHit = (lastAtk + spa) - now
                    if nextHit < 0 then
                        nextHit = a:GetAttackPoint() or 0.35
                    end
                    if nextHit <= horizon then
                        local hits = 1 + math.floor((horizon - nextHit) / math.max(0.3, spa))
                        -- Ranged projectiles already in flight are counted above, so cap melee cleanly
                        if U.IsRanged(a) then
                            hits = math.max(0, hits - 1)
                        end
                        incomingDmg = incomingDmg + hits * U.EstimatePhysicalDamage(a, unit)
                    end
                end
            end
        end
    end

    addAttackers(nearbyAllies)
    addAttackers(nearbyEnemies)
    addAttackers(nearbyTowers)

    return hp + regen - incomingDmg
end

function U.GetIncomingProjectileDanger(bot)
    if not U.IsValidUnit(bot) then return 0, nil end
    local projectiles = bot:GetIncomingTrackingProjectiles()
    if not projectiles or #projectiles == 0 then return 0, nil end

    local totalDmg = 0
    local closest = nil
    local minDist = 99999
    local bLoc = bot:GetLocation()

    for i = 1, #projectiles do
        local p = projectiles[i]
        if p and p.location then
            local d = U.Dist2D(p.location, bLoc)
            if d < minDist then
                minDist = d
                closest = p
            end
            if not p.is_attack then
                -- Spell projectile (stun/nuke) -> treat as high threat
                totalDmg = totalDmg + 220
            elseif p.caster and U.IsValidUnit(p.caster) then
                if p.caster:IsTower() then
                    totalDmg = totalDmg + 110
                elseif p.caster:IsHero() then
                    totalDmg = totalDmg + U.EstimatePhysicalDamage(p.caster, bot)
                else
                    totalDmg = totalDmg + 22
                end
            else
                totalDmg = totalDmg + 50
            end
        end
    end

    return totalDmg, closest
end

--------------------------------------------------------------------------------
-- Combat Power & Fight Evaluation
--------------------------------------------------------------------------------
function U.GetHeroCombatPower(hero)
    if not U.IsValidUnit(hero) then return 0 end
    local hpPct = U.GetHealthPct(hero)
    local mpPct = U.GetManaPct(hero)
    local lvl = hero:GetLevel() or 1
    local rawPower = hero:GetRawOffensivePower() or (100 + lvl * 25)
    local ehp = hero:GetHealth() * (1.0 + math.max(0, hero:GetArmor() or 0) * 0.06)
    local score = (rawPower * 0.65 + ehp * 0.25) * (0.45 + 0.55 * hpPct) * (0.75 + 0.25 * mpPct)
    if U.IsHardDisabled(hero) then
        score = score * 0.55
    end
    return score
end

function U.EvaluateLocalFight(bot, radius)
    radius = radius or 1300
    local allies = bot:GetNearbyHeroes(radius, false, BOT_MODE_NONE) or {}
    local enemies = bot:GetNearbyHeroes(radius, true, BOT_MODE_NONE) or {}
    local enemyTowers = bot:GetNearbyTowers(math.min(radius, 1100), true) or {}
    local allyTowers = bot:GetNearbyTowers(math.min(radius, 1100), false) or {}

    local allyPower = 0
    local allyCount = 0
    for i = 1, #allies do
        if U.IsRealHero(allies[i]) then
            allyPower = allyPower + U.GetHeroCombatPower(allies[i])
            allyCount = allyCount + 1
        end
    end

    local enemyPower = 0
    local enemyCount = 0
    for i = 1, #enemies do
        if U.IsRealHero(enemies[i]) and enemies[i]:CanBeSeen() then
            enemyPower = enemyPower + U.GetHeroCombatPower(enemies[i])
            enemyCount = enemyCount + 1
        end
    end

    -- Tower influence (huge early game, diminishes late game)
    local towerWeight = U.Clamp(600 - DotaTime() * 0.2, 160, 600)
    enemyPower = enemyPower + #enemyTowers * towerWeight
    allyPower  = allyPower  + #allyTowers  * (towerWeight * 0.75)

    local ratio = 2.0
    if enemyPower > 0 then
        ratio = allyPower / enemyPower
    end

    return {
        allyPower = allyPower,
        enemyPower = enemyPower,
        allyCount = allyCount,
        enemyCount = enemyCount,
        ratio = ratio,
        allies = allies,
        enemies = enemies,
        enemyTowers = enemyTowers,
        allyTowers = allyTowers,
    }
end

--------------------------------------------------------------------------------
-- Item & Inventory Helpers
--------------------------------------------------------------------------------
function U.FindActiveItem(bot, itemName)
    if not U.IsValidUnit(bot) then return nil end
    local slot = bot:FindItemSlot(itemName)
    if slot >= C.SLOT_MAIN_FIRST and slot <= C.SLOT_MAIN_LAST then
        local item = bot:GetItemInSlot(slot)
        if item and item:IsFullyCastable() then
            return item
        end
    end
    return nil
end

function U.FindAnyItem(bot, itemName)
    if not U.IsValidUnit(bot) then return nil, -1 end
    local slot = bot:FindItemSlot(itemName)
    if slot >= 0 then
        return bot:GetItemInSlot(slot), slot
    end
    return nil, -1
end

function U.HasItemInInventory(bot, itemName)
    if not U.IsValidUnit(bot) then return false end
    local slot = bot:FindItemSlot(itemName)
    return slot >= C.SLOT_MAIN_FIRST and slot <= C.SLOT_BACKPACK_LAST
end

function U.HasItemAnywhere(bot, itemName)
    if not U.IsValidUnit(bot) then return false end
    return bot:FindItemSlot(itemName) >= 0
end

function U.CountEmptyMainSlots(bot)
    local count = 0
    for s = C.SLOT_MAIN_FIRST, C.SLOT_MAIN_LAST do
        if bot:GetItemInSlot(s) == nil then
            count = count + 1
        end
    end
    return count
end

function U.CountEmptyInventorySlots(bot)
    local count = 0
    for s = C.SLOT_MAIN_FIRST, C.SLOT_BACKPACK_LAST do
        if bot:GetItemInSlot(s) == nil then
            count = count + 1
        end
    end
    return count
end

function U.GetTPScroll(bot)
    if not U.IsValidUnit(bot) then return nil end
    -- Check Boots of Travel first
    local bot2 = U.FindActiveItem(bot, "item_travel_boots_2")
    if bot2 then return bot2 end
    local bot1 = U.FindActiveItem(bot, "item_travel_boots")
    if bot1 then return bot1 end
    -- Dedicated TP slot (slot 15)
    local tp = bot:GetItemInSlot(C.SLOT_TP)
    if tp and tp:IsFullyCastable() then
        return tp
    end
    return U.FindActiveItem(bot, "item_tpscroll")
end

function U.GetShortHeroName(unitName)
    if not unitName then return "" end
    return string.gsub(unitName, "^npc_dota_hero_", "")
end

--------------------------------------------------------------------------------
-- Safe Avoidance & Projectile Dodging
--------------------------------------------------------------------------------
function U.IsLocationInDangerZone(loc)
    if not loc or not GetAvoidanceZones then return false, nil end
    local zones = GetAvoidanceZones()
    if zones then
        for i = 1, #zones do
            local z = zones[i]
            if z and z.location and z.radius then
                if U.Dist2D(loc, z.location) <= (z.radius + 75) then
                    return true, z
                end
            end
        end
    end
    return false, nil
end

function U.FindLinearProjectileThreat(bot)
    if not U.IsValidUnit(bot) or not GetLinearProjectiles then return nil end
    local projs = GetLinearProjectiles()
    if not projs then return nil end
    local bLoc = bot:GetLocation()

    for i = 1, #projs do
        local p = projs[i]
        if p and p.location and p.velocity and p.playerid and p.playerid >= 0 then
            if GetTeamForPlayer(p.playerid) ~= bot:GetTeam() then
                local vx, vy = p.velocity.x or 0, p.velocity.y or 0
                local speed = math.sqrt(vx * vx + vy * vy)
                if speed > 50 then
                    local dx = bLoc.x - p.location.x
                    local dy = bLoc.y - p.location.y
                    local dist = math.sqrt(dx * dx + dy * dy)
                    if dist < 1100 then
                        local dot = (dx * vx + dy * vy) / speed
                        if dot > 0 and dot < 1000 then
                            -- Closest perpendicular approach
                            local px = p.location.x + (vx / speed) * dot
                            local py = p.location.y + (vy / speed) * dot
                            local perp = math.sqrt((bLoc.x - px) ^ 2 + (bLoc.y - py) ^ 2)
                            local rad = (p.radius or 100) + (bot:GetBoundingRadius() or 24) + 55
                            if perp <= rad then
                                -- Compute sidestep vector perpendicular to projectile velocity
                                local nx = -vy / speed
                                local ny =  vx / speed
                                -- Pick the side we're already slightly on
                                local side = ((bLoc.x - px) * nx + (bLoc.y - py) * ny) >= 0 and 1 or -1
                                local dodgeLoc = Vector(
                                    bLoc.x + nx * side * 260,
                                    bLoc.y + ny * side * 260,
                                    bLoc.z or 0
                                )
                                return {
                                    projectile = p,
                                    eta = dot / speed,
                                    dodgeLoc = dodgeLoc,
                                }
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- Helper to get enemy tower threatening a location
function U.IsUnderEnemyTower(bot, loc)
    loc = loc or bot:GetLocation()
    local towers = bot:GetNearbyTowers(1200, true) or {}
    for i = 1, #towers do
        local t = towers[i]
        if U.IsValidUnit(t) and U.Dist2D(loc, t:GetLocation()) <= C.TOWER_ATTACK_RANGE then
            return true, t
        end
    end
    return false, nil
end

return U
