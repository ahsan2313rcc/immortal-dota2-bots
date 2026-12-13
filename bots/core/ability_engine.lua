--------------------------------------------------------------------------------
-- ImmortalAI: Introspective Generic Ability Engine (Supports ALL 126+ Heroes)
-- Dynamically inspects every hero's abilities through the Dota 2 Bot API:
-- handles hero-specific overrides first, then scores & casts unit-target,
-- point/AoE skillshots (with velocity lead prediction), no-target bursts/buffs,
-- toggles, orb-walking autocasts, ranged-creep securing, and wave/camp farming.
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/core/constants")
local U  = require(GetScriptDirectory() .. "/core/utils")
local M  = require(GetScriptDirectory() .. "/core/map_data")
local TB = require(GetScriptDirectory() .. "/core/team_brain")
local CC = require(GetScriptDirectory() .. "/core/combo_coordinator")
local HO = require(GetScriptDirectory() .. "/heroes/hero_overrides")

local AE = {}

-- Spells that should NEVER be blindly spammed by generic logic (e.g. suicide,
-- disruptive ally griefing, or complex multi-step sub-abilities)
local GENERIC_SKIP_ABILITIES = {
    generic_hidden = true,
    techies_minefield_sign = true,
    rubick_spell_steal = true,
    wisp_relocate = true,
    tiny_toss = true,
    naga_siren_song_of_the_siren_cancel = true,
    puck_ethereal_jaunt = true,
    ember_spirit_activate_fire_remnant = true,
    kunkka_return = true,
    phoenix_icarus_dive_stop = true,
    phoenix_sun_ray_stop = true,
    elder_titan_return_spirit = true,
    spectre_reality = true,
    dawnbreaker_converge = true,
    timber_chakram_return = true,
    bex_stop_shriek = true,
    bex_shriek_stop = true,
}

local function isDisableLike(ability)
    local name = string.lower(ability:GetName() or "")
    if string.find(name, "stun") or string.find(name, "hex") or string.find(name, "voodoo")
        or string.find(name, "shackle") or string.find(name, "spike") or string.find(name, "bolt")
        or string.find(name, "fissure") or string.find(name, "hoof") or string.find(name, "frostbite")
        or string.find(name, "burrow") or string.find(name, "ravage") or string.find(name, "chronosphere")
        or string.find(name, "black_hole") or string.find(name, "fiends_grip") or string.find(name, "root")
        or string.find(name, "ensnare") or string.find(name, "chains") or string.find(name, "silence")
        or string.find(name, "call") or string.find(name, "duel") or string.find(name, "spear")
        or string.find(name, "bash") or string.find(name, "grip") or string.find(name, "avalanche")
        or string.find(name, "split_earth") or string.find(name, "light_strike") or string.find(name, "ice_path")
        or string.find(name, "bushwhack") or string.find(name, "telekinesis") or string.find(name, "lasso") then
        return true
    end
    local stunDur = ability:GetSpecialValueFloat("stun_duration")
        or ability:GetSpecialValueFloat("duration")
        or 0
    return stunDur >= 0.8 and (ability:GetAbilityDamage() or 0) > 0
end

local function isMobilitySpell(ability)
    local name = string.lower(ability:GetName() or "")
    return string.find(name, "blink") ~= nil
        or string.find(name, "waveform") ~= nil
        or string.find(name, "time_walk") ~= nil
        or string.find(name, "pounce") ~= nil
        or string.find(name, "leap") ~= nil
        or string.find(name, "ball_lightning") ~= nil
        or string.find(name, "shukuchi") ~= nil
        or string.find(name, "skewer") ~= nil
        or string.find(name, "tree_dance") ~= nil
        or string.find(name, "swashbuckle") ~= nil
end

local function getEffectiveCastRange(bot, ability)
    local cr = ability:GetCastRange() or 0
    if cr <= 0 then
        cr = ability:GetAOERadius() or 0
    end
    if cr <= 0 then
        cr = (bot:GetAttackRange() or 350) + 150
    end
    return U.Clamp(cr, 175, 1600)
end

local function canHitTargetWithMagicImmunity(ability, target)
    if not target:IsMagicImmune() then return true end
    local flags = ability:GetTargetFlags() or 0
    if DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES
        and U.HasFlag(flags, DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES) then
        return true
    end
    local dmgType = ability:GetDamageType() or DAMAGE_TYPE_MAGICAL
    return dmgType == DAMAGE_TYPE_PHYSICAL
end

local function estimateSpellDamage(ability, target)
    local raw = ability:GetAbilityDamage() or 0
    if raw <= 0 then
        raw = ability:GetSpecialValueInt("damage")
            or ability:GetSpecialValueInt("abilitydamage")
            or ability:GetSpecialValueInt("bonus_damage")
            or 0
    end
    if raw <= 0 then return 0 end
    local dmgType = ability:GetDamageType() or DAMAGE_TYPE_MAGICAL
    if target and U.IsValidUnit(target) and target.GetActualIncomingDamage then
        return target:GetActualIncomingDamage(raw, dmgType)
    end
    return raw * 0.75
end

--------------------------------------------------------------------------------
-- Evaluate a Single Ability & Return { desire, castType, target }
--------------------------------------------------------------------------------
local function evaluateAbility(bot, ab, enemies, allies, creeps, fight)
    local name = ab:GetName() or ""
    if GENERIC_SKIP_ABILITIES[name] then return nil end
    if ab:IsHidden() or ab:IsPassive() or ab:IsTalent() or ab:IsItem() then return nil end
    if not ab:IsFullyCastable() then return nil end

    local beh = ab:GetBehavior() or 0
    local targetTeam = ab:GetTargetTeam() or 0
    local targetType = ab:GetTargetType() or 0
    local castRange = getEffectiveCastRange(bot, ab)
    local radius = ab:GetAOERadius() or ab:GetSpecialValueInt("radius") or 275
    if radius <= 0 then radius = 275 end
    local castPoint = ab:GetCastPoint() or 0.30
    local isUlt = ab:IsUltimate()
    local isDisable = isDisableLike(ab)
    local mode = bot:GetActiveMode()
    local mpPct = U.GetManaPct(bot)
    local hpPct = U.GetHealthPct(bot)

    -- 1. AUTOCAST ORBS (Drow Frost Arrows, Viper Poison Attack, Clinkz, OD, Silencer, etc.)
    if ab.GetAutoCastState and DOTA_ABILITY_BEHAVIOR_AUTOCAST
        and U.HasFlag(beh, DOTA_ABILITY_BEHAVIOR_AUTOCAST) then
        local wantAuto = (mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROSHAN) and mpPct > 0.25
        if ab:GetAutoCastState() ~= wantAuto then
            ab:ToggleAutoCast()
        end
        return nil
    end

    -- 2. TOGGLE ABILITIES (Medusa Mana Shield, Leshrac Pulse Nova, Pudge Rot, Voodoo Restoration)
    if ab:IsToggle() or (DOTA_ABILITY_BEHAVIOR_TOGGLE and U.HasFlag(beh, DOTA_ABILITY_BEHAVIOR_TOGGLE)) then
        local state = ab:GetToggleState()
        local isSelfHarm = string.find(name, "rot") ~= nil
        local shouldBeOn = false
        if string.find(name, "mana_shield") then
            shouldBeOn = mpPct > 0.10
        elseif isSelfHarm then
            shouldBeOn = (#enemies >= 1 and GetUnitToUnitDistance(bot, enemies[1]) < 320 and hpPct > 0.28)
        else
            shouldBeOn = (#enemies >= 1 and GetUnitToUnitDistance(bot, enemies[1]) <= (radius + 100) and mpPct > 0.20)
        end
        if state ~= shouldBeOn then
            return { desire = 0.65, castType = "no_target", ability = ab }
        end
        return nil
    end

    -- Helper flags
    local isUnitTarget  = DOTA_ABILITY_BEHAVIOR_UNIT_TARGET and U.HasFlag(beh, DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)
    local isPointTarget = DOTA_ABILITY_BEHAVIOR_POINT       and U.HasFlag(beh, DOTA_ABILITY_BEHAVIOR_POINT)
    local isNoTarget    = DOTA_ABILITY_BEHAVIOR_NO_TARGET   and U.HasFlag(beh, DOTA_ABILITY_BEHAVIOR_NO_TARGET)
    local targetsEnemy  = DOTA_UNIT_TARGET_TEAM_ENEMY       and U.HasFlag(targetTeam, DOTA_UNIT_TARGET_TEAM_ENEMY)
    local targetsAlly   = DOTA_UNIT_TARGET_TEAM_FRIENDLY    and U.HasFlag(targetTeam, DOTA_UNIT_TARGET_TEAM_FRIENDLY)
    local targetsHero   = (targetType == 0) or (DOTA_UNIT_TARGET_HERO and U.HasFlag(targetType, DOTA_UNIT_TARGET_HERO))
    local targetsCreep  = DOTA_UNIT_TARGET_CREEP            and U.HasFlag(targetType, DOTA_UNIT_TARGET_CREEP)
    local targetsTree   = DOTA_UNIT_TARGET_TREE             and U.HasFlag(targetType, DOTA_UNIT_TARGET_TREE)

    if targetsTree and not targetsHero then
        return nil -- Tree-only spells skipped by generic pass
    end

    -- 3. MOBILITY SPELLS (Blink / Waveform / Time Walk / Leap)
    if isMobilitySpell(ab) and isPointTarget then
        local bLoc = bot:GetLocation()
        if mode == BOT_MODE_RETREAT and hpPct < 0.58 and #enemies >= 1 then
            local escLoc = U.PointTowards(bLoc, M.GetTeamFountain(bot:GetTeam()), math.min(castRange, 1000))
            return { desire = 0.88, castType = "location", target = escLoc, ability = ab }
        elseif mode == BOT_MODE_ATTACK and #enemies >= 1 and fight.ratio >= 1.15 then
            local target = TB.SelectBestTarget(bot, castRange + 250)
            if U.IsValidEnemy(target) and GetUnitToUnitDistance(bot, target) > 450
                and not U.IsUnderEnemyTower(bot, target:GetLocation()) then
                local gapLoc = U.PointTowards(target:GetLocation(), bLoc, U.IsRanged(bot) and 380 or 120)
                return { desire = 0.72, castType = "location", target = gapLoc, ability = ab }
            end
        end
        return nil
    end

    -- 4. FRIENDLY-TARGET BUFFS / HEALS / SAVES
    if targetsAlly and not targetsEnemy and isUnitTarget then
        local bestAlly, bestDesire = nil, 0
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= castRange then
                local aHp = U.GetHealthPct(a)
                local d = 0
                if aHp < 0.45 and (#enemies >= 1 or a:WasRecentlyDamagedByAnyHero(2.5)) then
                    d = 0.86
                elseif aHp < 0.72 and mpPct > 0.45 then
                    d = 0.56
                elseif mode == BOT_MODE_ATTACK and #enemies >= 1 and not isUlt then
                    d = 0.50
                end
                if d > bestDesire then
                    bestDesire = d
                    bestAlly = a
                end
            end
        end
        if bestAlly then
            return { desire = bestDesire, castType = "entity", target = bestAlly, ability = ab }
        end
        return nil
    end

    -- 5. ENEMY UNIT-TARGET ABILITIES (Stuns, Hexes, Nukes, Slows, Debuffs)
    if isUnitTarget and targetsEnemy and targetsHero then
        local bestTarget, bestDesire = nil, 0
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
                and canHitTargetWithMagicImmunity(ab, e)
                and GetUnitToUnitDistance(bot, e) <= castRange then

                local dmg = estimateSpellDamage(ab, e)
                local travel = GetUnitToUnitDistance(bot, e) / 1200.0
                local d = 0

                -- Priority A: Interrupt channeling!
                if isDisable and U.IsChannelingPrioritySpell(e) then
                    d = 0.96
                -- Priority B: Exact kill secure!
                elseif dmg > 0 and e:GetHealth() <= dmg * 1.05 then
                    d = isUlt and 0.88 or 0.92
                -- Priority C: Active teamfight / kill commit (with zero-overlap chain-stun discipline!)
                elseif mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM then
                    if isDisable then
                        if CC.ShouldLayerHardDisable(bot, e, castPoint, travel) then
                            d = isUlt and 0.78 or 0.82
                        end
                    else
                        if not isUlt or U.GetHealthPct(e) < 0.78 or #enemies >= 2 then
                            d = isUlt and 0.74 or 0.72
                        end
                    end
                -- Priority D: Self-peel while retreating!
                elseif mode == BOT_MODE_RETREAT and isDisable and GetUnitToUnitDistance(bot, e) < 550 then
                    if CC.ShouldLayerHardDisable(bot, e, castPoint, travel) then
                        d = 0.84
                    end
                -- Priority E: Lane harass when high mana (non-ult only)
                elseif mode == BOT_MODE_LANING and not isUlt and mpPct > 0.65 and not isDisable then
                    d = 0.48
                end

                if d > bestDesire then
                    bestDesire = d
                    bestTarget = e
                end
            end
        end

        if bestTarget then
            return {
                desire = bestDesire, castType = "entity", target = bestTarget,
                ability = ab, isDisable = isDisable, castPoint = castPoint,
            }
        end

        -- Laning ranged-creep secure with cheap single-target nuke!
        if not isUlt and not isDisable and targetsCreep and mode == BOT_MODE_LANING and mpPct > 0.45 then
            for i = 1, #creeps do
                local c = creeps[i]
                if U.IsValidEnemy(c) and U.IsRanged(c) and GetUnitToUnitDistance(bot, c) <= castRange then
                    local dmg = estimateSpellDamage(ab, c)
                    if dmg > 0 and c:GetHealth() <= dmg and #enemies >= 1 then
                        return { desire = 0.58, castType = "entity", target = c, ability = ab }
                    end
                end
            end
        end
        return nil
    end

    -- 6. POINT / AOE TARGET ABILITIES (Skillshots, Ground Stuns, Teamfight Ults, Waveclear)
    if isPointTarget then
        -- Priority 0: Instant Wombo-Combo follow-up onto active ally Team Initiation!
        local activeInit = CC.GetActiveTeamInitiation(bot:GetTeam(), bot:GetLocation(), castRange + 100)
        if activeInit and targetsEnemy then
            local loc = activeInit.loc
            if U.Dist2D(bot:GetLocation(), loc) > castRange then
                loc = U.PointTowards(bot:GetLocation(), loc, castRange - 20)
            end
            return {
                desire = isUlt and 0.93 or 0.85,
                castType = "location",
                target = loc,
                ability = ab,
                isDisable = isDisable,
                castPoint = castPoint,
            }
        end

        -- Priority 1: Frame-1 Banish/Cyclone Wake-Up Layering for ANY hero's AoE stun/nuke!
        if targetsEnemy and #enemies >= 1 then
            for i = 1, #enemies do
                local e = enemies[i]
                local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, castPoint + 0.25)
                if castNow and wakeLoc and U.Dist2D(bot:GetLocation(), wakeLoc) <= castRange then
                    return {
                        desire = isDisable and 0.91 or 0.84,
                        castType = "location",
                        target = wakeLoc,
                        ability = ab,
                        isDisable = isDisable,
                        castPoint = castPoint,
                        trackedTarget = e,
                    }
                end
            end
        end

        -- Priority 2: Optimal multi-hero AoE placement
        if #enemies >= 1 then
            local aoe = bot:FindAoELocation(true, true, bot:GetLocation(), castRange, radius, castPoint + 0.15, 0)
            if aoe and aoe.count and aoe.count >= 2 then
                local d = isUlt and 0.88 or 0.80
                if mode == BOT_MODE_ATTACK or mode == BOT_MODE_DEFEND_TOWER_TOP
                    or mode == BOT_MODE_DEFEND_TOWER_MID or mode == BOT_MODE_DEFEND_TOWER_BOT
                    or aoe.count >= 3 then
                    return {
                        desire = d, castType = "location", target = aoe.targetloc,
                        ability = ab, isDisable = isDisable, castPoint = castPoint,
                    }
                end
            end

            -- Single-target velocity-extrapolated skillshot!
            local target = TB.SelectBestTarget(bot, castRange)
            if U.IsValidEnemy(target) and not U.IsInvulnerableOrProtected(target)
                and canHitTargetWithMagicImmunity(ab, target) then
                local dist = GetUnitToUnitDistance(bot, target)
                local travel = dist / 1300.0
                local leadTime = castPoint + travel
                local predLoc = target:GetExtrapolatedLocation(leadTime)
                if U.Dist2D(bot:GetLocation(), predLoc) > castRange then
                    predLoc = U.PointTowards(bot:GetLocation(), predLoc, castRange - 25)
                end

                local dmg = estimateSpellDamage(ab, target)
                if isDisable and U.IsChannelingPrioritySpell(target) then
                    return { desire = 0.94, castType = "location", target = target:GetLocation(), ability = ab, isDisable = true, castPoint = castPoint, trackedTarget = target }
                elseif dmg > 0 and target:GetHealth() <= dmg * 1.05 and (not isUlt or U.GetHealthPct(target) < 0.45) then
                    return { desire = 0.88, castType = "location", target = predLoc, ability = ab }
                elseif (mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM) and not isUlt then
                    if not isDisable or CC.ShouldLayerHardDisable(bot, target, castPoint, travel) then
                        return { desire = 0.72, castType = "location", target = predLoc, ability = ab, isDisable = isDisable, castPoint = castPoint, trackedTarget = target }
                    end
                elseif mode == BOT_MODE_RETREAT and isDisable and dist < 600 then
                    return { desire = 0.80, castType = "location", target = predLoc, ability = ab, isDisable = true, castPoint = castPoint, trackedTarget = target }
                elseif mode == BOT_MODE_LANING and not isUlt and mpPct > 0.62 and not isDisable then
                    return { desire = 0.46, castType = "location", target = predLoc, ability = ab }
                end
            end
        end

        -- Waveclear / Jungle Farm Acceleration / Ranged Creep Secure (non-ult AoE!)
        if not isUlt and not isDisable and #creeps >= 3 and mpPct > 0.52
            and (mode == BOT_MODE_FARM or mode == BOT_MODE_PUSH_TOWER_TOP
                or mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT
                or mode == BOT_MODE_DEFEND_TOWER_TOP or mode == BOT_MODE_DEFEND_TOWER_MID
                or mode == BOT_MODE_DEFEND_TOWER_BOT) then
            local aoe = bot:FindAoELocation(true, false, bot:GetLocation(), castRange, radius, castPoint, 0)
            if aoe and aoe.count and aoe.count >= 3 then
                return { desire = 0.45, castType = "location", target = aoe.targetloc, ability = ab }
            end
        end
        return nil
    end

    -- 7. NO-TARGET ABILITIES (Self-Buffs, AoE Stomps/Slams/Screams, Summons, Channeled Ults)
    if isNoTarget then
        local closeEnemies = 0
        local hasChanneler = false
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and GetUnitToUnitDistance(bot, e) <= math.max(radius, 420) then
                closeEnemies = closeEnemies + 1
                if U.IsChannelingPrioritySpell(e) then hasChanneler = true end
            end
        end

        -- Layer AoE Ultimates / Bursts into nearby active Team Initiation!
        local activeInit = CC.GetActiveTeamInitiation(bot:GetTeam(), bot:GetLocation(), math.max(radius, 520))
        if activeInit and isUlt and closeEnemies >= 1 then
            return { desire = 0.90, castType = "no_target", ability = ab, isDisable = isDisable, castPoint = castPoint }
        end

        if isDisable and (hasChanneler or (closeEnemies >= 2 and isUlt) or (closeEnemies >= 1 and not isUlt and (mode == BOT_MODE_ATTACK or mode == BOT_MODE_RETREAT))) then
            return { desire = isUlt and 0.85 or 0.76, castType = "no_target", ability = ab, isDisable = true, castPoint = castPoint }
        end

        -- Offensive/defensive self-buffs & AoE bursts during fights
        if mode == BOT_MODE_ATTACK and #enemies >= 1 then
            local nearDist = GetUnitToUnitDistance(bot, enemies[1])
            if (not isUlt and nearDist <= math.max(radius, 650))
                or (isUlt and (closeEnemies >= 2 or (nearDist <= 600 and fight.ratio >= 0.85))) then
                return { desire = isUlt and 0.76 or 0.66, castType = "no_target", ability = ab }
            end
        end

        -- Retreat defensive buffs / invisibility / speed boosts
        if mode == BOT_MODE_RETREAT and hpPct < 0.55 and #enemies >= 1 and not isUlt then
            if (ab:GetAbilityDamage() or 0) == 0 then
                return { desire = 0.70, castType = "no_target", ability = ab }
            end
        end

        -- Farm / Push AoE nukes or summons when high mana
        if not isUlt and #creeps >= 3 and mpPct > 0.58
            and (mode == BOT_MODE_FARM or mode == BOT_MODE_ROSHAN
                or mode == BOT_MODE_PUSH_TOWER_TOP or mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT) then
            return { desire = 0.42, castType = "no_target", ability = ab }
        end
    end

    return nil
end

--------------------------------------------------------------------------------
-- Public Ability Think Entry Points
--------------------------------------------------------------------------------
function AE.ThinkHeroCombo(bot)
    if not U.IsValidUnit(bot) or bot:IsIllusion() then return false end
    if U.IsUnableToAct(bot) or bot:IsSilenced() then return false end
    local enemies = bot:GetNearbyHeroes(1500, true, BOT_MODE_NONE) or {}
    local fight   = U.EvaluateLocalFight(bot, 1350)
    return HO.TryHeroOverride(bot, enemies, fight)
end

function AE.ThinkGeneric(bot)
    if not U.IsValidUnit(bot) or bot:IsIllusion() then return false end
    if U.IsUnableToAct(bot) or bot:IsSilenced() then return false end

    local enemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1250, false, BOT_MODE_NONE) or {}
    local creeps  = bot:GetNearbyCreeps(1100, true) or {}
    local fight   = U.EvaluateLocalFight(bot, 1300)

    local bestAction = nil
    for slot = 0, 5 do
        local ab = bot:GetAbilityInSlot(slot)
        if ab then
            local cand = evaluateAbility(bot, ab, enemies, allies, creeps, fight)
            if cand and (not bestAction or cand.desire > bestAction.desire) then
                bestAction = cand
            end
        end
    end

    if bestAction and bestAction.desire >= 0.40 then
        -- Register cast disables onto shared Team CC Ledger for zero-overlap chain-stunning!
        if bestAction.isDisable then
            local dur = bestAction.ability:GetSpecialValueFloat("stun_duration")
                or bestAction.ability:GetSpecialValueFloat("duration")
                or 1.6
            if dur <= 0 then dur = 1.6 end
            local t = (bestAction.castType == "entity" and bestAction.target) or bestAction.trackedTarget
            if t then
                CC.RegisterDisable(bot, t, "stun", dur, (bestAction.castPoint or 0.3) + 0.15)
            end
        end

        if bestAction.castType == "no_target" then
            bot:Action_UseAbility(bestAction.ability)
            return true
        elseif bestAction.castType == "entity" and bestAction.target then
            bot:Action_UseAbilityOnEntity(bestAction.ability, bestAction.target)
            return true
        elseif bestAction.castType == "location" and bestAction.target then
            bot:Action_UseAbilityOnLocation(bestAction.ability, bestAction.target)
            return true
        end
    end

    return false
end

function AE.Think(bot)
    if AE.ThinkHeroCombo(bot) then
        return true
    end
    return AE.ThinkGeneric(bot)
end

return AE
