--------------------------------------------------------------------------------
-- ImmortalAI: Combat Damage & Heal/Save Instance Calculator
-- Computes real outgoing burst, physical/magical mitigation, item heals
-- (Stick/Wand/Faerie Fire/Mek/Greaves/Cheese/Satanic), and nearby enemy save
-- supports (Dazzle/Oracle/Abaddon/Omniknight/SD/WW/Largo/Io) BEFORE committing
-- on any enemy hero or casting a proactive ally-save!
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local CM = {}

-- Enemy supports that can deny a kill via instant save/massive heal
local HARD_SAVE_HEROES = {
    npc_dota_hero_dazzle        = { heal = 260, hardSave = true,  range = 1000 },
    npc_dota_hero_oracle        = { heal = 420, hardSave = true,  range = 1000 },
    npc_dota_hero_abaddon       = { heal = 300, hardSave = true,  range = 850  },
    npc_dota_hero_omniknight    = { heal = 340, hardSave = true,  range = 850  },
    npc_dota_hero_shadow_demon  = { heal = 180, hardSave = true,  range = 750  },
    npc_dota_hero_winter_wyvern = { heal = 360, hardSave = true,  range = 1050 },
    npc_dota_hero_wisp          = { heal = 280, hardSave = false, range = 900  },
    npc_dota_hero_warlock       = { heal = 240, hardSave = false, range = 900  },
    npc_dota_hero_chen          = { heal = 350, hardSave = false, range = 1600 },
    npc_dota_hero_largo         = { heal = 260, hardSave = false, range = 900  },
    npc_dota_hero_witch_doctor  = { heal = 200, hardSave = false, range = 650  },
    npc_dota_hero_treant        = { heal = 180, hardSave = false, range = 1600 },
    npc_dota_hero_undying       = { heal = 240, hardSave = false, range = 800  },
    npc_dota_hero_pugna         = { heal = 260, hardSave = false, range = 750  },
    npc_dota_hero_phoenix       = { heal = 220, hardSave = false, range = 1000 },
}

local function safeActualDamage(target, rawDmg, dmgType)
    if rawDmg <= 0 then return 0 end
    if dmgType == DAMAGE_TYPE_MAGICAL and target.IsMagicImmune and target:IsMagicImmune() then
        return 0
    end
    if target.GetActualIncomingDamage then
        local ok, val = pcall(target.GetActualIncomingDamage, target, rawDmg, dmgType or DAMAGE_TYPE_MAGICAL)
        if ok and type(val) == "number" and val >= 0 then
            return val
        end
    end
    -- Fallback mitigation estimate
    if dmgType == DAMAGE_TYPE_PHYSICAL then
        local armor = (target.GetArmor and target:GetArmor()) or 5
        local mult = 1.0 - (0.06 * armor) / (1.0 + 0.06 * math.abs(armor))
        return rawDmg * math.max(0.15, math.min(1.5, mult))
    elseif dmgType == DAMAGE_TYPE_PURE then
        return rawDmg
    else
        return rawDmg * 0.75
    end
end

local function findAnyItem(unit, itemName)
    if not U.IsValidUnit(unit) or not unit.FindItemSlot then return nil end
    local slot = unit:FindItemSlot(itemName)
    if slot ~= nil and slot >= 0 and slot <= 5 then
        return unit:GetItemInSlot(slot)
    end
    return nil
end

-- Valve wraps bot handles in Lua proxy tables (type == "table"), not userdata.
-- Only offline unit tests set rawget(obj, "_immortalMock") == true.
local function isEnemyLiveUserdata(unit, obj)
    if type(obj) == "table" and rawget(obj, "_immortalMock") == true then
        return false
    end
    local myTeam = GetTeam and GetTeam() or nil
    if myTeam and unit and unit.GetTeam and unit:GetTeam() ~= myTeam then
        return true
    end
    return false
end

local function isItemReady(item, ownerUnit)
    if not item then return false end
    -- Valve forbids IsFullyCastable / GetCooldownTimeRemaining on enemy items;
    -- assume observed enemy combat item is ready unless tracked on CD elsewhere.
    if isEnemyLiveUserdata(ownerUnit, item) then return true end
    if item.IsFullyCastable then
        local ok, r = pcall(item.IsFullyCastable, item)
        if ok then return r end
    end
    if item.GetCooldownTimeRemaining then
        local ok, cd = pcall(item.GetCooldownTimeRemaining, item)
        if ok then return (cd or 0) <= 0.5 end
    end
    return true
end

--------------------------------------------------------------------------------
-- 1. Estimate Total Outgoing Burst Damage a Single Unit Deals Over `windowSec`
--------------------------------------------------------------------------------
function CM.EstimateUnitBurst(unit, target, windowSec)
    if not U.IsValidUnit(unit) or not U.IsValidUnit(target) then return 0 end
    windowSec = windowSec or 2.8

    local dist = U.Dist2D(unit:GetLocation(), target:GetLocation())
    local atkRange = (unit.GetAttackRange and unit:GetAttackRange()) or 150
    local ms = (unit.GetCurrentMovementSpeed and unit:GetCurrentMovementSpeed()) or 320

    -- Reduce effective attack time by travel time needed to get into range
    local travelTime = math.max(0, (dist - atkRange) / math.max(250, ms))
    local atkWindow = math.max(0, windowSec - travelTime)

    -- 1. Physical Right-Click DPS
    local atkDmg = (unit.GetAttackDamage and unit:GetAttackDamage()) or 65
    local aps = (unit.GetAttacksPerSecond and unit:GetAttacksPerSecond()) or 0.85
    if aps <= 0 or aps > 8 then aps = 0.85 end
    local numHits = math.floor(atkWindow * aps + 0.45)
    if dist <= atkRange + 120 and numHits < 1 and atkWindow > 0.2 then
        numHits = 1
    end
    local physTotal = 0
    if not (target.IsAttackImmune and target:IsAttackImmune()) then
        physTotal = safeActualDamage(target, atkDmg * numHits, DAMAGE_TYPE_PHYSICAL)
    end

    -- 2. Ready Offensive Abilities (slots 0..5)
    local spellTotal = 0
    local hasMana = (unit.GetMana and unit:GetMana()) or 300
    local manaBudget = hasMana
    if unit.GetAbilityInSlot then
        for slot = 0, 5 do
            local ab = unit:GetAbilityInSlot(slot)
            if ab and (not ab.IsNull or not ab:IsNull()) then
                local okPassive, isPassive = pcall(ab.IsPassive, ab)
                local okHidden, isHidden = pcall(ab.IsHidden, ab)
                local isCastable = true
                if isEnemyLiveUserdata(unit, ab) then
                    local okLvl, lvl = pcall(ab.GetLevel, ab)
                    isCastable = (okLvl and (lvl or 0) > 0) and true or false
                else
                    local okCast, rCast = pcall(ab.IsFullyCastable, ab)
                    isCastable = (okCast and rCast) and true or false
                end
                if (not okPassive or not isPassive) and (not okHidden or not isHidden) and isCastable then
                    local okCost, mCost = pcall(ab.GetManaCost, ab)
                    mCost = (okCost and mCost) or 0
                    if mCost <= manaBudget then
                        local okRange, cRange = pcall(ab.GetCastRange, ab)
                        cRange = (okRange and cRange and cRange > 0) and cRange or 600
                        -- Check reachability within window
                        if dist <= cRange + ms * math.min(1.5, windowSec * 0.5) then
                            local okDmg, dmg = pcall(ab.GetAbilityDamage, ab)
                            dmg = (okDmg and dmg) or 0
                            if dmg <= 0 and ab.GetSpecialValueInt then
                                local okS, sDmg = pcall(ab.GetSpecialValueInt, ab, "damage")
                                if okS and sDmg and sDmg > 0 then dmg = sDmg end
                            end
                            if dmg > 0 then
                                local okType, dType = pcall(ab.GetDamageType, ab)
                                dType = (okType and dType) or DAMAGE_TYPE_MAGICAL
                                spellTotal = spellTotal + safeActualDamage(target, dmg, dType)
                                manaBudget = manaBudget - mCost
                            end
                        end
                    end
                end
            end
        end
    end

    -- 3. Active Offensive Damage Items (Dagon, Shiva's, Spirit Vessel, Diffusal, Orchid/Bloodthorn)
    local itemTotal = 0
    local ampMult = 1.0
    if dist <= 900 then
        for lvl = 5, 1, -1 do
            local dName = (lvl == 1) and "item_dagon" or ("item_dagon_" .. lvl)
            local dagon = findAnyItem(unit, dName)
            if dagon and isItemReady(dagon, unit) then
                itemTotal = itemTotal + safeActualDamage(target, 300 + lvl * 100, DAMAGE_TYPE_MAGICAL)
                break
            end
        end
        local shivas = findAnyItem(unit, "item_shivas_guard")
        if shivas and isItemReady(shivas, unit) and dist <= 750 then
            itemTotal = itemTotal + safeActualDamage(target, 200, DAMAGE_TYPE_MAGICAL)
        end
        if (findAnyItem(unit, "item_orchid") and isItemReady(findAnyItem(unit, "item_orchid"), unit))
            or (findAnyItem(unit, "item_bloodthorn") and isItemReady(findAnyItem(unit, "item_bloodthorn"), unit)) then
            ampMult = 1.28
        end
    end

    return (physTotal + spellTotal + itemTotal) * ampMult
end

--------------------------------------------------------------------------------
-- 2. Estimate Enemy Effective Survival HP (Raw HP + Heals/Items + Nearby Saves)
--------------------------------------------------------------------------------
function CM.EstimateEnemySurvivalHP(target, enemyAllies, windowSec)
    if not U.IsValidUnit(target) then
        return {
            ehp = 99999, rawHp = 99999, itemHeal = 0, supportHeal = 0,
            hardSaveHero = nil, hasBKB = false, hasAeonDisk = false,
        }
    end
    windowSec = windowSec or 2.8

    local rawHp = target:GetHealth() or 1000
    local maxHp = (target.CanBeSeen and not target:CanBeSeen()) and rawHp or (target:GetMaxHealth() or rawHp)
    local regen = ((target.GetHealthRegen and target:GetHealthRegen()) or 3) * windowSec

    local itemHeal = 0
    local hasBKB = false
    local hasAeonDisk = false

    -- Magic Stick / Magic Wand / Holy Locket charges!
    local wand = findAnyItem(target, "item_holy_locket")
        or findAnyItem(target, "item_magic_wand")
        or findAnyItem(target, "item_magic_stick")
    if wand and isItemReady(wand, target) and wand.GetCurrentCharges then
        local ok, ch = pcall(wand.GetCurrentCharges, wand)
        ch = (ok and ch) or 0
        if ch > 0 then
            local perCharge = (wand:GetName() == "item_holy_locket") and 19.5 or 15
            itemHeal = itemHeal + ch * perCharge
        end
    end

    -- Faerie Fire (+85 instant HP)
    local ff = findAnyItem(target, "item_faerie_fire")
    if ff and isItemReady(ff, target) then
        itemHeal = itemHeal + 85
    end

    -- Mekansm / Guardian Greaves
    local greaves = findAnyItem(target, "item_guardian_greaves")
    local mek = findAnyItem(target, "item_mekansm")
    if greaves and isItemReady(greaves, target) then
        itemHeal = itemHeal + 350
    elseif mek and isItemReady(mek, target) then
        itemHeal = itemHeal + 275
    end

    -- Cheese (+2500 HP!)
    local cheese = findAnyItem(target, "item_cheese")
    if cheese and isItemReady(cheese, target) then
        itemHeal = itemHeal + 2500
    end

    -- Satanic active lifesteal burst
    local satanic = findAnyItem(target, "item_satanic")
    if satanic and isItemReady(satanic, target) and not U.IsHardDisabled(target) then
        itemHeal = itemHeal + math.min(850, maxHp * 0.42)
    end

    -- BKB / Aeon Disk readiness
    local bkb = findAnyItem(target, "item_black_king_bar")
    if bkb and isItemReady(bkb, target) and not U.IsHardDisabled(target) then
        hasBKB = true
    end
    local aeon = findAnyItem(target, "item_aeon_disk")
    if aeon and isItemReady(aeon, target) then
        hasAeonDisk = true
        itemHeal = itemHeal + 450 -- Aeon Disk absorbs burst and forces a 2.5s stall
    end

    -- Active heal-over-time modifiers
    if target:HasModifier("modifier_flask_healing") then itemHeal = itemHeal + 120 end
    if target:HasModifier("modifier_bottle_regeneration") then itemHeal = itemHeal + 110 end
    if target:HasModifier("modifier_tango_heal") then itemHeal = itemHeal + 35 end

    -- Nearby Enemy Save / Heal Supports!
    local supportHeal = 0
    local hardSaveHero = nil
    local tLoc = target:GetLocation()

    if enemyAllies then
        for i = 1, #enemyAllies do
            local ea = enemyAllies[i]
            if U.IsValidUnit(ea) and ea ~= target and U.IsRealHero(ea)
                and not U.IsHardDisabled(ea) and not ea:IsSilenced() then
                local dist = U.Dist2D(ea:GetLocation(), tLoc)
                local eName = ea:GetUnitName() or ""
                local info = HARD_SAVE_HEROES[eName]
                if info and dist <= info.range then
                    supportHeal = supportHeal + info.heal
                    if info.hardSave and not hardSaveHero then
                        hardSaveHero = ea
                    end
                end
                -- Nearby ally Mekansm / Greaves
                if dist <= 1100 then
                    local aGreaves = findAnyItem(ea, "item_guardian_greaves")
                    local aMek = findAnyItem(ea, "item_mekansm")
                    if aGreaves and isItemReady(aGreaves, ea) then
                        supportHeal = supportHeal + 320
                    elseif aMek and isItemReady(aMek, ea) then
                        supportHeal = supportHeal + 250
                    end
                end
            end
        end
    end

    -- Cap itemHeal + supportHeal realistically against maxHp (except hard saves / Cheese)
    local effectiveHeal = math.min(itemHeal + supportHeal, maxHp * 1.15)
    local ehp = rawHp + regen + effectiveHeal

    return {
        ehp          = ehp,
        rawHp        = rawHp,
        itemHeal     = itemHeal,
        supportHeal  = supportHeal,
        hardSaveHero = hardSaveHero,
        hasBKB       = hasBKB,
        hasAeonDisk  = hasAeonDisk,
    }
end

--------------------------------------------------------------------------------
-- 3. Evaluate Kill Commit vs Harass-and-Back-to-Farm
-- Returns: {
--   shouldCommit = bool,
--   isLethal     = bool,
--   totalDamage  = number,
--   enemyEHP     = number,
--   killRatio    = number,
--   saveThreat   = bool,
--   saveSupport  = unit|nil,
--   reason       = string,
-- }
--------------------------------------------------------------------------------
function CM.EvaluateKillCommit(bot, target, allies, enemyAllies, windowSec)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) or not U.IsRealHero(target) then
        return {
            shouldCommit = false, isLethal = false, totalDamage = 0,
            enemyEHP = 99999, killRatio = 0, saveThreat = false,
            saveSupport = nil, reason = "invalid_target",
        }
    end

    windowSec = windowSec or 2.8

    -- Never commit onto an already-protected / unkillable hero (except Axe vs Shallow Grave!)
    if target:HasModifier("modifier_dazzle_shallow_grave") and bot:GetUnitName() ~= "npc_dota_hero_axe" then
        return {
            shouldCommit = false, isLethal = false, totalDamage = 0,
            enemyEHP = 99999, killRatio = 0, saveThreat = true,
            saveSupport = nil, reason = "shallow_grave_active",
        }
    end
    if U.IsInvulnerableOrProtected(target)
        and not (bot:GetUnitName() == "npc_dota_hero_axe" and target:HasModifier("modifier_dazzle_shallow_grave")) then
        return {
            shouldCommit = false, isLethal = false, totalDamage = 0,
            enemyEHP = 99999, killRatio = 0, saveThreat = true,
            saveSupport = nil, reason = "target_protected",
        }
    end

    local tLoc = target:GetLocation()
    local totalDamage = CM.EstimateUnitBurst(bot, target, windowSec)

    if allies then
        for i = 1, #allies do
            local a = allies[i]
            if U.IsValidUnit(a) and a ~= bot and U.IsRealHero(a) and not U.IsHardDisabled(a) then
                local dist = U.Dist2D(a:GetLocation(), tLoc)
                if dist <= 1250 then
                    local weight = (dist <= 650) and 0.90 or 0.65
                    totalDamage = totalDamage + CM.EstimateUnitBurst(a, target, windowSec) * weight
                end
            end
        end
    end

    local survival = CM.EstimateEnemySurvivalHP(target, enemyAllies, windowSec)
    local enemyEHP = math.max(1, survival.ehp)
    local killRatio = totalDamage / enemyEHP
    local saveThreat = (survival.hardSaveHero ~= nil) or survival.hasAeonDisk

    -- If target is disabled, damage is much more reliable to land cleanly
    if U.IsDisabled(target) then
        killRatio = killRatio * 1.15
    end

    -- Enemy Cooldown Awareness (enemy_intel): exploit BKB/escape/ult on cooldown!
    local kw = EI.IsKillWindowOpen(target, bot:GetTeam())
    if kw and kw.multiplier then
        killRatio = killRatio * kw.multiplier
    end

    -- Hard save support nearby requires either huge overkill OR switching focus onto the save support!
    if survival.hardSaveHero and not U.IsHardDisabled(target) and bot:GetUnitName() ~= "npc_dota_hero_axe" then
        if killRatio < 1.45 then
            return {
                shouldCommit = false,
                isLethal     = false,
                totalDamage  = totalDamage,
                enemyEHP     = enemyEHP,
                killRatio    = killRatio,
                saveThreat   = true,
                saveSupport  = survival.hardSaveHero,
                killWindow   = kw,
                reason       = "enemy_save_support_ready",
            }
        end
    end

    -- If target has ready BKB and isn't stunned/silenced, magic-heavy burst might be negated
    if survival.hasBKB and not U.IsHardDisabled(target) and not target:IsSilenced() and killRatio < 1.30 then
        return {
            shouldCommit = false,
            isLethal     = false,
            totalDamage  = totalDamage,
            enemyEHP     = enemyEHP,
            killRatio    = killRatio,
            saveThreat   = true,
            saveSupport  = nil,
            killWindow   = kw,
            reason       = "enemy_bkb_ready",
        }
    end

    local isLethal = (killRatio >= 1.05)
    local shouldCommit = isLethal or (killRatio >= 0.88 and U.IsDisabled(target))

    return {
        shouldCommit = shouldCommit,
        isLethal     = isLethal,
        totalDamage  = totalDamage,
        enemyEHP     = enemyEHP,
        killRatio    = killRatio,
        saveThreat   = saveThreat,
        saveSupport  = survival.hardSaveHero,
        killWindow   = kw,
        reason       = isLethal and "lethal_damage_confirmed" or (shouldCommit and "cc_kill_confirmed" or "insufficient_damage_harass_only"),
    }
end

--------------------------------------------------------------------------------
-- 4. Evaluate Ally Save Urgency (Incoming Damage vs Ally HP & Self-Heals)
-- Used by Dazzle, Oracle, Abaddon, Omniknight, Shadow Demon, WW, Venge,
-- Mek/Greaves/Glimmer/Lotus/Solar Crest BEFORE ally dies to burst!
--------------------------------------------------------------------------------
local LETHAL_DOT_OR_ULT_MODS = {
    "modifier_necrolyte_reapers_scythe",
    "modifier_legion_commander_duel",
    "modifier_faceless_void_chronosphere_freeze",
    "modifier_enigma_black_hole_pull",
    "modifier_bane_fiends_grip",
    "modifier_doom_bringer_doom",
    "modifier_pudge_dismember",
    "modifier_batrider_flaming_lasso",
    "modifier_bex_madness",
    "modifier_bex_mouth_of_madness",
    "modifier_ice_blast",
    "modifier_huskar_burning_spear_debuff",
}

function CM.EvaluateAllySaveUrgency(ally, enemies, windowSec)
    if not U.IsValidUnit(ally) or not U.IsRealHero(ally) then
        return {
            needsSave = false, urgentSave = false, incomingDamage = 0,
            allyEHP = 99999, lethalRatio = 0, lethalInSec = 99, reason = "invalid",
        }
    end
    windowSec = windowSec or 2.0

    local aLoc = ally:GetLocation()
    local rawHp = ally:GetHealth() or 1000
    local hpPct = U.GetHealthPct(ally)
    local selfSurv = CM.EstimateEnemySurvivalHP(ally, nil, windowSec)
    -- Don't double-count huge Cheese/Satanic if ally is hard-disabled and can't press items!
    local allyEHP = U.IsHardDisabled(ally) and (rawHp + ((ally.GetHealthRegen and ally:GetHealthRegen()) or 2) * windowSec)
        or selfSurv.ehp
    allyEHP = math.max(1, allyEHP)

    local incomingDamage = 0
    local activeAttackers = 0

    if enemies then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsHardDisabled(e) then
                local dist = U.Dist2D(e:GetLocation(), aLoc)
                if dist <= 1100 then
                    local weight = 0.55
                    local atkTarget = e.GetAttackTarget and e:GetAttackTarget() or nil
                    if atkTarget == ally then
                        weight = 1.10
                        activeAttackers = activeAttackers + 1
                    elseif dist <= ((e.GetAttackRange and e:GetAttackRange()) or 150) + 250 then
                        weight = 0.85
                        activeAttackers = activeAttackers + 1
                    end
                    incomingDamage = incomingDamage + CM.EstimateUnitBurst(e, ally, windowSec) * weight
                end
            end
        end
    end

    -- Incoming non-attack spell projectiles heading directly at this ally
    local hasProj = U.GetIncomingProjectileDanger(ally)
    if hasProj then
        incomingDamage = incomingDamage + 240
    end

    -- Active lethal control / execute debuffs on the ally
    local hasLethalDebuff = U.HasAnyModifier(ally, LETHAL_DOT_OR_ULT_MODS)
    if hasLethalDebuff then
        incomingDamage = incomingDamage + 320
    end

    local lethalRatio = incomingDamage / allyEHP
    local dps = math.max(1, incomingDamage / windowSec)
    local lethalInSec = allyEHP / dps

    -- Urgent save: ally will die within ~2.0s OR critically low under fire OR locked in lethal ult!
    local urgentSave = (lethalRatio >= 0.85 and (activeAttackers >= 1 or hasProj or hasLethalDebuff))
        or (hpPct < 0.24 and (activeAttackers >= 1 or hasProj or hasLethalDebuff))
        or (hasLethalDebuff and hpPct < 0.62)

    -- Proactive heal / shield / glimmer: incoming burst exceeds 55% of ally EHP or ally < 45% under fire
    local needsSave = urgentSave
        or (lethalRatio >= 0.58 and activeAttackers >= 1)
        or (hpPct < 0.45 and activeAttackers >= 1)

    return {
        needsSave      = needsSave,
        urgentSave     = urgentSave,
        incomingDamage = incomingDamage,
        allyEHP        = allyEHP,
        lethalRatio    = lethalRatio,
        lethalInSec    = lethalInSec,
        activeAttackers = activeAttackers,
        hasLethalDebuff = hasLethalDebuff,
        reason         = urgentSave and "incoming_lethal_burst"
            or (needsSave and "heavy_incoming_damage" or "ally_safe"),
    }
end

return CM
