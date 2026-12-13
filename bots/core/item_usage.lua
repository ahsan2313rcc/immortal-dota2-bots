--------------------------------------------------------------------------------
-- ImmortalAI: Immortal-Grade Active Item Usage & Defensive Reaction Engine
-- Covers 40+ active items: clutch Stick/Wand/Faerie, projectile dodging with
-- Manta/Eul/BKB/Lotus, Blink initiation & escape, Hex/Orchid/Abyssal/Atos
-- chain-disabling, Force/Glimmer saves, Dust/Smoke, Bottle, and Armlet micro.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")
local CC = require(GetScriptDirectory() .. "/core/combo_coordinator")

local IU = {}

local function isRetreating(bot)
    return bot:GetActiveMode() == BOT_MODE_RETREAT and bot:GetActiveModeDesire() >= C.DESIRE_MODERATE
end

local function isAttacking(bot)
    local mode = bot:GetActiveMode()
    return mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM
end

--------------------------------------------------------------------------------
-- 1. Clutch Survival & Defensive Dispel/Save Reactions
--------------------------------------------------------------------------------
local function considerDefensiveItems(bot, enemies, allies, incomingDmg, closestProj)
    local hp = bot:GetHealth()
    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)
    local retreating = isRetreating(bot)
    local recentlyHit = bot:WasRecentlyDamagedByAnyHero(2.0)

    -- Faerie Fire: clutch save when about to die
    local ff = U.FindActiveItem(bot, "item_faerie_fire")
    if ff and (hpPct < 0.24 or (incomingDmg > 0 and hp - incomingDmg < 120)) and #enemies > 0 then
        bot:Action_UseAbility(ff)
        return true
    end

    -- Magic Stick / Magic Wand / Holy Locket: burst heal in danger or lethal projectile
    local wand = U.FindActiveItem(bot, "item_holy_locket")
        or U.FindActiveItem(bot, "item_magic_wand")
        or U.FindActiveItem(bot, "item_magic_stick")
    if wand then
        local charges = wand:GetCurrentCharges() or 0
        if charges >= 3 then
            local urgent = (hpPct < 0.35 and (#enemies > 0 or recentlyHit))
                or (incomingDmg > 0 and hp - incomingDmg < 180)
                or (charges >= 10 and (hpPct < 0.55 or mpPct < 0.25) and #enemies > 0)
            if urgent then
                bot:Action_UseAbility(wand)
                return true
            end
        end
    end

    -- Black King Bar: pop when committing into 2+ enemies, stunned threats, or spell projectile
    local bkb = U.FindActiveItem(bot, "item_black_king_bar")
    if bkb and not bot:IsMagicImmune() then
        local spellThreat = closestProj and not closestProj.is_attack
        local fightCommit = isAttacking(bot) and #enemies >= 2 and hpPct < 0.85
        local escapeNeed  = retreating and #enemies >= 2 and hpPct < 0.55 and recentlyHit
        if spellThreat or fightCommit or escapeNeed then
            bot:Action_UseAbility(bkb)
            return true
        end
    end

    -- Manta Style: dispel silences/roots, dodge incoming projectiles, or boost DPS in fights
    local manta = U.FindActiveItem(bot, "item_manta")
    if manta then
        local projClose = closestProj and U.Dist2D(bot:GetLocation(), closestProj.location) < 260
        if U.HasDispellableDebuff(bot) or projClose or (isAttacking(bot) and #enemies >= 1 and U.Dist2D(bot:GetLocation(), enemies[1]:GetLocation()) < 550) then
            bot:Action_UseAbility(manta)
            return true
        end
    end

    -- Satanic: pop when fighting below 55% HP and actively in attack range
    local satanic = U.FindActiveItem(bot, "item_satanic")
    if satanic and hpPct < 0.55 and #enemies >= 1 and not bot:IsDisarmed() then
        local target = bot:GetAttackTarget() or enemies[1]
        if U.IsValidEnemy(target) and GetUnitToUnitDistance(bot, target) <= (bot:GetAttackRange() + 180) then
            bot:Action_UseAbility(satanic)
            return true
        end
    end

    -- Blade Mail: reflect burst damage when focused by enemy heroes
    local bm = U.FindActiveItem(bot, "item_blade_mail")
    if bm and #enemies >= 1 and (recentlyHit or incomingDmg > 160) and hpPct < 0.88 then
        bot:Action_UseAbility(bm)
        return true
    end

    -- Lotus Orb: dispel/reflect on self or focused ally
    local lotus = U.FindActiveItem(bot, "item_lotus_orb")
    if lotus then
        if U.HasDispellableDebuff(bot) or (closestProj and not closestProj.is_attack) then
            bot:Action_UseAbilityOnEntity(lotus, bot)
            return true
        end
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= 900
                and (U.HasDispellableDebuff(a) or (U.GetHealthPct(a) < 0.55 and a:WasRecentlyDamagedByAnyHero(1.5))) then
                bot:Action_UseAbilityOnEntity(lotus, a)
                return true
            end
        end
    end

    -- Glimmer Cape: save low-HP ally or self from magic/focus fire
    local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
    if glimmer then
        if (retreating and hpPct < 0.55 and #enemies >= 1) or (bot:IsChanneling() and #enemies >= 1) then
            bot:Action_UseAbilityOnEntity(glimmer, bot)
            return true
        end
        for i = 1, #allies do
            local a = allies[i]
            if a ~= bot and U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= 650
                and U.GetHealthPct(a) < 0.45 and a:WasRecentlyDamagedByAnyHero(2.0) then
                bot:Action_UseAbilityOnEntity(glimmer, a)
                return true
            end
        end
    end

    -- Team Aura Defensives: Mekansm / Guardian Greaves / Pipe / Crimson Guard
    local greaves = U.FindActiveItem(bot, "item_guardian_greaves") or U.FindActiveItem(bot, "item_mekansm")
    if greaves then
        local injuredAllies = 0
        for i = 1, #allies do
            if U.IsRealHero(allies[i]) and GetUnitToUnitDistance(bot, allies[i]) <= 1150
                and U.GetHealthPct(allies[i]) < 0.65 then
                injuredAllies = injuredAllies + 1
            end
        end
        if injuredAllies >= 2 or (hpPct < 0.42 and #enemies >= 1) or (greaves:GetName() == "item_guardian_greaves" and U.HasDispellableDebuff(bot)) then
            bot:Action_UseAbility(greaves)
            return true
        end
    end

    local pipe = U.FindActiveItem(bot, "item_pipe")
    if pipe and #enemies >= 2 and (recentlyHit or isAttacking(bot)) then
        bot:Action_UseAbility(pipe)
        return true
    end

    local crimson = U.FindActiveItem(bot, "item_crimson_guard")
    if crimson and #enemies >= 2 and (recentlyHit or isAttacking(bot)) then
        bot:Action_UseAbility(crimson)
        return true
    end

    -- Solar Crest / Pavise: shield focused ally or self
    local solar = U.FindActiveItem(bot, "item_solar_crest") or U.FindActiveItem(bot, "item_pavise")
    if solar and #enemies >= 1 then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= 950
                and U.GetHealthPct(a) < 0.60 and a:WasRecentlyDamagedByAnyHero(2.0) then
                bot:Action_UseAbilityOnEntity(solar, a)
                return true
            end
        end
    end

    -- Ghost Scepter: survive physical right-click burst when retreating
    local ghost = U.FindActiveItem(bot, "item_ghost")
    if ghost and retreating and hpPct < 0.40 and #enemies >= 1 and recentlyHit then
        bot:Action_UseAbility(ghost)
        return true
    end

    -- Force Staff / Hurricane Pike: push self or ally away from melee threat / fountainwards
    local force = U.FindActiveItem(bot, "item_hurricane_pike") or U.FindActiveItem(bot, "item_force_staff")
    if force then
        if force:GetName() == "item_hurricane_pike" and #enemies >= 1 then
            local closestEnemy = enemies[1]
            if U.IsValidEnemy(closestEnemy) and GetUnitToUnitDistance(bot, closestEnemy) < 350 and hpPct < 0.72 then
                bot:Action_UseAbilityOnEntity(force, closestEnemy)
                return true
            end
        end
        if retreating and hpPct < 0.55 and #enemies >= 1 then
            local fountain = M.GetTeamFountain(bot:GetTeam())
            if bot:IsFacingLocation(fountain, 45) then
                bot:Action_UseAbilityOnEntity(force, bot)
                return true
            end
        end
    end

    -- Arcane Boots: restore team mana
    local arcane = U.FindActiveItem(bot, "item_arcane_boots")
    if arcane then
        local manaNeed = (mpPct < 0.65) and 1 or 0
        for i = 1, #allies do
            if allies[i] ~= bot and U.IsRealHero(allies[i])
                and GetUnitToUnitDistance(bot, allies[i]) <= 1150
                and U.GetManaPct(allies[i]) < 0.65 then
                manaNeed = manaNeed + 1
            end
        end
        if manaNeed >= 2 or mpPct < 0.45 then
            bot:Action_UseAbility(arcane)
            return true
        end
    end

    -- Boots of Bearing / Drum of Endurance: teamfight speed boost
    local drum = U.FindActiveItem(bot, "item_boots_of_bearing") or U.FindActiveItem(bot, "item_ancient_janggo")
    if drum and ((isAttacking(bot) and #enemies >= 2) or (retreating and #enemies >= 2 and hpPct < 0.50)) then
        bot:Action_UseAbility(drum)
        return true
    end

    return false
end

--------------------------------------------------------------------------------
-- 2. Offensive Playmaking, Disables & Mobility Items
--------------------------------------------------------------------------------
local function considerOffensiveItems(bot, enemies, fight)
    if #enemies == 0 then return false end
    local target = TB.SelectBestTarget(bot, 1250) or enemies[1]
    if not U.IsValidEnemy(target) or U.IsInvulnerableOrProtected(target) then
        return false
    end

    local dist = GetUnitToUnitDistance(bot, target)
    local bLoc = bot:GetLocation()
    local tLoc = target:GetLocation()

    -- Blink Dagger (and upgraded Blinks): Escape when retreating OR initiate on winning fight!
    local blink = U.FindActiveItem(bot, "item_overwhelming_blink")
        or U.FindActiveItem(bot, "item_swift_blink")
        or U.FindActiveItem(bot, "item_arcane_blink")
        or U.FindActiveItem(bot, "item_blink")
    if blink then
        if isRetreating(bot) and U.GetHealthPct(bot) < 0.60 and #enemies >= 1 then
            local fountain = M.GetTeamFountain(bot:GetTeam())
            local blinkLoc = U.PointTowards(bLoc, fountain, 1150)
            bot:Action_UseAbilityOnLocation(blink, blinkLoc)
            return true
        elseif isAttacking(bot) and dist > 480 and dist <= 1250 and fight.ratio >= 1.05
            and not U.IsUnderEnemyTower(bot, tLoc) then
            local landDist = U.IsRanged(bot) and 420 or 140
            local blinkLoc = U.PointTowards(tLoc, bLoc, landDist)
            bot:Action_UseAbilityOnLocation(blink, blinkLoc)
            return true
        end
    end

    -- Scythe of Vyse: Instant Hex with zero-overlap chain-stun discipline!
    local hex = U.FindActiveItem(bot, "item_sheepstick")
    if hex and dist <= 820 and not target:IsMagicImmune() then
        if U.IsChannelingPrioritySpell(target) or (isAttacking(bot) and CC.ShouldLayerHardDisable(bot, target, 0.05, 0)) then
            bot:Action_UseAbilityOnEntity(hex, target)
            CC.RegisterDisable(bot, target, "hex", 2.8, 0.05)
            return true
        end
    end

    -- Abyssal Blade: BKB-piercing stun with chain-stun discipline!
    local abyssal = U.FindActiveItem(bot, "item_abyssal_blade")
    if abyssal and dist <= 220 then
        if U.IsChannelingPrioritySpell(target) or (isAttacking(bot) and CC.ShouldLayerHardDisable(bot, target, 0.05, 0)) then
            bot:Action_UseAbilityOnEntity(abyssal, target)
            CC.RegisterDisable(bot, target, "stun", 2.0, 0.05)
            return true
        end
    end

    -- Orchid Malevolence / Bloodthorn: Silence mobile/caster targets (no overlap!)
    local orchid = U.FindActiveItem(bot, "item_bloodthorn") or U.FindActiveItem(bot, "item_orchid")
    if orchid and dist <= 920 and not target:IsMagicImmune()
        and isAttacking(bot) and CC.ShouldLayerSoftDisable(bot, target, "silence", 0.05) then
        bot:Action_UseAbilityOnEntity(orchid, target)
        CC.RegisterDisable(bot, target, "silence", 5.0, 0.05)
        return true
    end

    -- Nullifier: Purge defensive buffs (Ghost, Glimmer, Aeon, Force, Eul) on kill target
    local nullifier = U.FindActiveItem(bot, "item_nullifier")
    if nullifier and dist <= 900 and isAttacking(bot) and not target:IsMagicImmune() then
        bot:Action_UseAbilityOnEntity(nullifier, target)
        return true
    end

    -- Rod of Atos / Gleipnir: Root mobile/fleeing target (no overlap with active root/stun!)
    local gleipnir = U.FindActiveItem(bot, "item_gungir")
    if gleipnir and dist <= 1100 and not target:IsMagicImmune()
        and isAttacking(bot) and CC.ShouldLayerSoftDisable(bot, target, "root", 0.25) then
        local leadLoc = target:GetExtrapolatedLocation(0.35)
        bot:Action_UseAbilityOnLocation(gleipnir, leadLoc)
        CC.RegisterDisable(bot, target, "root", 2.0, 0.30)
        return true
    end
    local atos = U.FindActiveItem(bot, "item_rod_of_atos")
    if atos and dist <= 1100 and not target:IsMagicImmune()
        and isAttacking(bot) and CC.ShouldLayerSoftDisable(bot, target, "root", 0.25) then
        bot:Action_UseAbilityOnEntity(atos, target)
        CC.RegisterDisable(bot, target, "root", 2.0, 0.25)
        return true
    end

    -- Eul's / Wind Waker: Interrupt channeling OR self-dodge (NEVER grief ally Chrono/RP/Black Hole/Duel!)
    local euls = U.FindActiveItem(bot, "item_wind_waker") or U.FindActiveItem(bot, "item_cyclone")
    if euls then
        if U.IsChannelingPrioritySpell(target) and dist <= 580 and not target:IsMagicImmune()
            and not CC.IsProtectedAllyComboTarget(bot:GetTeam(), target) then
            bot:Action_UseAbilityOnEntity(euls, target)
            CC.RegisterDisable(bot, target, "banish", 2.5, 0.05)
            return true
        end
        if isRetreating(bot) and U.GetHealthPct(bot) < 0.25 and #enemies >= 1 then
            bot:Action_UseAbilityOnEntity(euls, bot)
            return true
        end
    end

    -- Harpoon: Pull enemy into melee range
    local harpoon = U.FindActiveItem(bot, "item_harpoon")
    if harpoon and isAttacking(bot) and dist > 260 and dist <= 700 and not target:IsMagicImmune() then
        bot:Action_UseAbilityOnEntity(harpoon, target)
        return true
    end

    -- Diffusal Blade / Disperser
    local disp = U.FindActiveItem(bot, "item_disperser") or U.FindActiveItem(bot, "item_diffusal_blade")
    if disp and isAttacking(bot) then
        if disp:GetName() == "item_disperser" and U.HasDispellableDebuff(bot) then
            bot:Action_UseAbilityOnEntity(disp, bot)
            return true
        elseif dist <= 620 and not target:IsMagicImmune() and not U.IsDisabled(target) then
            bot:Action_UseAbilityOnEntity(disp, target)
            return true
        end
    end

    -- Spirit Vessel / Urn of Shadows: Anti-heal burst on enemies or heal wounded allies
    local vessel = U.FindActiveItem(bot, "item_spirit_vessel") or U.FindActiveItem(bot, "item_urn_of_shadows")
    if vessel and (vessel:GetCurrentCharges() or 0) > 0 then
        if isAttacking(bot) and dist <= 950 and not target:IsMagicImmune()
            and not target:HasModifier("modifier_item_spirit_vessel_damage")
            and not target:HasModifier("modifier_item_urn_damage") then
            bot:Action_UseAbilityOnEntity(vessel, target)
            return true
        end
    end

    -- Shiva's Guard: AoE damage + slow + anti-heal in teamfight
    local shiva = U.FindActiveItem(bot, "item_shivas_guard")
    if shiva and dist <= 750 and (isAttacking(bot) or isRetreating(bot)) then
        bot:Action_UseAbility(shiva)
        return true
    end

    -- Veil of Discord
    local veil = U.FindActiveItem(bot, "item_veil_of_discord")
    if veil and dist <= 650 and isAttacking(bot) then
        bot:Action_UseAbility(veil)
        return true
    end

    -- Dagon: Instant burst / lethal execute
    local dagon = U.FindActiveItem(bot, "item_dagon_5")
        or U.FindActiveItem(bot, "item_dagon_4")
        or U.FindActiveItem(bot, "item_dagon_3")
        or U.FindActiveItem(bot, "item_dagon_2")
        or U.FindActiveItem(bot, "item_dagon")
    if dagon and dist <= (dagon:GetCastRange() or 700) and not target:IsMagicImmune() then
        local dmg = dagon:GetSpecialValueInt("damage") or 400
        local actual = target:GetActualIncomingDamage(dmg, DAMAGE_TYPE_MAGICAL)
        if target:GetHealth() <= actual * 1.15 or (isAttacking(bot) and U.GetHealthPct(target) < 0.70) then
            bot:Action_UseAbilityOnEntity(dagon, target)
            return true
        end
    end

    -- Blood Grenade: Early kill secure
    local grenade = U.FindActiveItem(bot, "item_blood_grenade")
    if grenade and isAttacking(bot) and dist <= 850 and U.GetHealthPct(target) < 0.65 and not target:IsMagicImmune() then
        bot:Action_UseAbilityOnLocation(grenade, target:GetExtrapolatedLocation(0.3))
        return true
    end

    return false
end

--------------------------------------------------------------------------------
-- 3. Consumables, Sustain, Vision (Dust/Smoke), Phase Boots & Midas
--------------------------------------------------------------------------------
local function considerUtilityAndSustain(bot, enemies, allies)
    local hpPct = U.GetHealthPct(bot)
    local mpPct = U.GetManaPct(bot)

    -- Dust of Appearance: instantly reveal nearby invisible enemies!
    local dust = U.FindActiveItem(bot, "item_dust")
    if dust then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidUnit(e) and GetUnitToUnitDistance(bot, e) < 950
                and (e:IsInvisible() or e:HasModifier("modifier_invisible") or e:HasModifier("modifier_item_glimmer_cape_fade")) then
                bot:Action_UseAbility(dust)
                return true
            end
        end
    end

    -- Smoke of Deceit: pop when 2+ allies grouped & safe from reveal radius (1025)
    local smoke = U.FindActiveItem(bot, "item_smoke_of_deceit")
    if smoke and DotaTime() > 480 and #enemies == 0 and not bot:HasModifier("modifier_smoke_of_deceit") then
        local groupedAllies = 0
        for i = 1, #allies do
            if allies[i] ~= bot and U.IsRealHero(allies[i])
                and GetUnitToUnitDistance(bot, allies[i]) < 900 then
                groupedAllies = groupedAllies + 1
            end
        end
        if groupedAllies >= 2 and bot:DistanceFromFountain() > 2600 then
            bot:Action_UseAbility(smoke)
            return true
        end
    end

    -- Phase Boots: activate whenever chasing, retreating, or rotating
    local phase = U.FindActiveItem(bot, "item_phase_boots")
    if phase and (isAttacking(bot) or isRetreating(bot) or bot:GetActiveMode() == BOT_MODE_ROAM) then
        bot:Action_UseAbility(phase)
        return true
    end

    -- Bottle: sip when injured/low mana and not taking hero damage
    local bottle = U.FindActiveItem(bot, "item_bottle")
    if bottle and (bottle:GetCurrentCharges() or 0) > 0 then
        if not bot:HasModifier("modifier_bottle_regeneration")
            and not bot:WasRecentlyDamagedByAnyHero(2.5)
            and (hpPct < 0.72 or mpPct < 0.55) then
            bot:Action_UseAbility(bottle)
            return true
        end
    end

    -- Tango: eat safest nearby tree when missing >140 HP and no tango buff active
    local tango = U.FindActiveItem(bot, "item_tango") or U.FindActiveItem(bot, "item_tango_single")
    if tango and not bot:HasModifier("modifier_tango_heal")
        and (bot:GetMaxHealth() - bot:GetHealth()) >= 140 then
        local trees = bot:GetNearbyTrees(450) or {}
        if #trees > 0 then
            local bestTree = nil
            local bestScore = -99999
            local bLoc = bot:GetLocation()
            for i = 1, #trees do
                local tLoc = GetTreeLocation(trees[i])
                local score = -U.Dist2D(bLoc, tLoc)
                -- Never walk toward an enemy hero just to eat a tree!
                for j = 1, #enemies do
                    if U.IsValidEnemy(enemies[j]) and U.Dist2D(tLoc, enemies[j]:GetLocation()) < 500 then
                        score = score - 1000
                    end
                end
                if score > bestScore then
                    bestScore = score
                    bestTree = trees[i]
                end
            end
            if bestTree and bestScore > -800 then
                bot:Action_UseAbilityOnTree(tango, bestTree)
                return true
            end
        end
    end

    -- Healing Salve / Clarity: only when safely out of enemy hero range
    local flask = U.FindActiveItem(bot, "item_flask")
    if flask and hpPct < 0.52 and #enemies == 0 and not bot:WasRecentlyDamagedByAnyHero(4.0)
        and not bot:HasModifier("modifier_flask_healing") then
        bot:Action_UseAbilityOnEntity(flask, bot)
        return true
    end

    local clarity = U.FindActiveItem(bot, "item_clarity")
    if clarity and mpPct < 0.45 and #enemies == 0 and not bot:WasRecentlyDamagedByAnyHero(4.0)
        and not bot:HasModifier("modifier_clarity_potion") then
        bot:Action_UseAbilityOnEntity(clarity, bot)
        return true
    end

    -- Hand of Midas: transmute highest XP/level non-ancient creep
    local midas = U.FindActiveItem(bot, "item_hand_of_midas")
    if midas then
        local creeps = bot:GetNearbyCreeps(700, true) or {}
        local bestCreep, bestLevel = nil, 0
        for i = 1, #creeps do
            local c = creeps[i]
            if U.IsValidEnemy(c) and not c:IsAncientCreep() and (c:GetLevel() or 1) > bestLevel then
                bestLevel = c:GetLevel() or 1
                bestCreep = c
            end
        end
        if bestCreep then
            bot:Action_UseAbilityOnEntity(midas, bestCreep)
            return true
        end
    end

    -- Urn / Vessel out-of-combat heal on injured ally
    local vessel = U.FindActiveItem(bot, "item_spirit_vessel") or U.FindActiveItem(bot, "item_urn_of_shadows")
    if vessel and (vessel:GetCurrentCharges() or 0) > 0 and #enemies == 0 then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= 950
                and U.GetHealthPct(a) < 0.65 and not a:WasRecentlyDamagedByAnyHero(3.5)
                and not a:HasModifier("modifier_item_spirit_vessel_heal")
                and not a:HasModifier("modifier_item_urn_heal") then
                bot:Action_UseAbilityOnEntity(vessel, a)
                return true
            end
        end
    end

    return false
end

--------------------------------------------------------------------------------
-- Public Think Entry Points
--------------------------------------------------------------------------------
-- Runs ONLY clutch defensive/survival items (fires before hero offensive combos)
function IU.ThinkDefensive(bot)
    if not U.IsValidUnit(bot) or bot:IsIllusion() then return false end
    if bot:IsStunned() or bot:IsHexed() or bot:IsMuted() or bot:IsInvulnerable() then
        return false
    end
    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local incomingDmg, closestProj = U.GetIncomingProjectileDanger(bot)
    return considerDefensiveItems(bot, enemies, allies, incomingDmg, closestProj)
end

function IU.Think(bot)
    if not U.IsValidUnit(bot) or bot:IsIllusion() then return false end
    if bot:IsStunned() or bot:IsHexed() or bot:IsMuted() or bot:IsInvulnerable() then
        return false
    end

    local enemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local incomingDmg, closestProj = U.GetIncomingProjectileDanger(bot)

    -- Always allow clutch defensives (even briefly during channeling for Glimmer!)
    if considerDefensiveItems(bot, enemies, allies, incomingDmg, closestProj) then
        return true
    end

    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then
        return false
    end

    local fight = U.EvaluateLocalFight(bot, 1300)
    if considerOffensiveItems(bot, enemies, fight) then
        return true
    end

    if considerUtilityAndSustain(bot, enemies, allies) then
        return true
    end

    return false
end

return IU
