--------------------------------------------------------------------------------
-- ImmortalAI: Patch-Proof Automatic Ability & Talent Leveling Engine
-- Works cleanly for all 126+ heroes (including Patch 7.41 innate abilities),
-- prioritizing ultimates, value points, primary active skills, and talents.
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/core/constants")
local U = require(GetScriptDirectory() .. "/core/utils")

local SB = {}

local lastLevelThink = {}

local function isLearnableBasicOrUlt(ability)
    if not ability then return false end
    if ability:IsHidden() then return false end
    if ability:IsTalent() then return false end
    if ability:IsItem() then return false end
    local name = ability:GetName() or ""
    if name == "" or name == "generic_hidden" or string.find(name, "special_bonus_") then
        return false
    end
    local beh = ability:GetBehavior() or 0
    if C.BEHAVIOR_NOT_LEARNABLE and U.HasFlag(beh, C.BEHAVIOR_NOT_LEARNABLE) then
        return false
    end
    return ability:CanAbilityBeUpgraded()
end

-- Scores a learnable ability so the bot naturally maxes its best nuke/disable
-- first, takes 1 value point in each basic spell early, and always levels Ult!
local function scoreAbilityForUpgrade(bot, ability, slotIndex)
    local score = 0
    local lvl = ability:GetLevel() or 0

    -- 1. Ultimate is almost always top priority at 6 / 12 / 18
    if ability:IsUltimate() then
        return 1000 - lvl * 10
    end

    local isPassive = ability:IsPassive()
    local dmg = ability:GetAbilityDamage() or 0
    local manaCost = ability:GetManaCost() or 0

    -- 2. Value point in every basic spell early (levels 1-4)
    if lvl == 0 then
        score = score + 220
        -- Slightly prefer active spell at level 1 over pure passive
        if not isPassive then
            score = score + 60
        end
    else
        -- 3. Max primary active damage/control spell first!
        score = score + lvl * 45
        if not isPassive then
            score = score + 80
        end
        if dmg > 0 or manaCost > 0 then
            score = score + 35
        end
    end

    -- Slot 0 (Q) is traditionally the primary laning/nuke skill in Dota 2
    score = score + (4 - math.min(slotIndex, 4)) * 12
    return score
end

local function findBestTalent(bot)
    local bestTalent = nil
    local bestScore = -1
    -- Scan standard talent slots (typically slots 10..23)
    for slot = 0, 23 do
        local ab = bot:GetAbilityInSlot(slot)
        if ab and ab:IsTalent() and ab:CanAbilityBeUpgraded() then
            local name = string.lower(ab:GetName() or "")
            local score = 50
            -- Favor universally strong Immortal stat/CDR/damage/cast-range talents
            if string.find(name, "cooldown") or string.find(name, "cast_range")
                or string.find(name, "attack_speed") or string.find(name, "damage")
                or string.find(name, "hp") or string.find(name, "all_stats")
                or string.find(name, "movement") or string.find(name, "armor")
                or string.find(name, "magic_resistance") or string.find(name, "lifesteal") then
                score = score + 25
            end
            if score > bestScore then
                bestScore = score
                bestTalent = ab
            end
        end
    end
    return bestTalent
end

function SB.Think(bot)
    if not bot or bot:IsIllusion() then return end
    local pts = bot:GetAbilityPoints() or 0
    if pts <= 0 then return end

    local pid = bot:GetPlayerID()
    local now = GameTime()
    if lastLevelThink[pid] and (now - lastLevelThink[pid]) < 0.5 then
        return
    end
    lastLevelThink[pid] = now

    -- 1. Check for Ultimate first
    local bestAb = nil
    local bestScore = -1
    for slot = 0, 9 do
        local ab = bot:GetAbilityInSlot(slot)
        if isLearnableBasicOrUlt(ab) then
            local s = scoreAbilityForUpgrade(bot, ab, slot)
            if s > bestScore then
                bestScore = s
                bestAb = ab
            end
        end
    end

    if bestAb and bestAb:IsUltimate() then
        bot:ActionImmediate_LevelAbility(bestAb:GetName())
        return
    end

    -- 2. Take talents promptly at levels 10, 15, 20, 25+
    local heroLevel = bot:GetLevel() or 1
    if heroLevel >= 10 then
        local talent = findBestTalent(bot)
        if talent then
            bot:ActionImmediate_LevelAbility(talent:GetName())
            return
        end
    end

    -- 3. Level best basic ability
    if bestAb then
        bot:ActionImmediate_LevelAbility(bestAb:GetName())
        return
    end

    -- 4. Fallback: attribute bonus (`special_bonus_attributes`)
    local attrBonus = bot:GetAbilityByName("special_bonus_attributes")
    if attrBonus and attrBonus:CanAbilityBeUpgraded() then
        bot:ActionImmediate_LevelAbility("special_bonus_attributes")
    end
end

return SB
