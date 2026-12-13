--------------------------------------------------------------------------------
-- ImmortalAI + OpenHyperAI: Bex & Bogg (npc_dota_hero_bex, Patch 7.42a)
-- Full native BotLib implementation:
--   Q: bex_cosmic_horrors      (AoE delayed root + spawns Cosmic Horrors + Madness)
--   W: bex_eldritch_grasp      (Target ally/self/building; tethers & pulls after 3s)
--   E: bex_shriek              (Channeled cone; becomes No-Target 550 AoE in Howling Mass)
--   R: bex_howling_mass        (Rolling horror + 1800 barrier + unlocks bex_engorge)
--   D: bex_engorge             (Swallow enemies inside Howling Mass -> pair with Force Staff)
--   Aghs: bex_tendril_from_beyond
--------------------------------------------------------------------------------

local X = {}
local bot = GetBot()

local J = require( GetScriptDirectory()..'/FunLib/jmz_func' )
local Minion = dofile( GetScriptDirectory()..'/FunLib/aba_minion' )
local sTalentList = J.Skill.GetTalentList( bot )
local sAbilityList = J.Skill.GetAbilityList( bot )
local sRole = J.Item.GetRoleItemsBuyList( bot )

local tTalentTreeList = {
    { -- pos 4 / pos 5
        ['t25'] = {0, 10},
        ['t20'] = {10, 0},
        ['t15'] = {0, 10},
        ['t10'] = {10, 0},
    },
    { -- pos 3 / pos 2
        ['t25'] = {10, 0},
        ['t20'] = {0, 10},
        ['t15'] = {10, 0},
        ['t10'] = {0, 10},
    },
}

local tAllAbilityBuildList = {
    {1, 2, 1, 3, 1, 6, 1, 2, 2, 2, 6, 3, 3, 3, 6}, -- pos 4 / 5: Max Q -> W -> E
    {1, 3, 1, 2, 1, 6, 1, 3, 3, 3, 6, 2, 2, 2, 6}, -- pos 2 / 3: Max Q -> E -> W
}

local nAbilityBuildList
local nTalentBuildList
if sRole == "pos_2" or sRole == "pos_3" then
    nAbilityBuildList = tAllAbilityBuildList[2]
    nTalentBuildList  = J.Skill.GetTalentBuild(tTalentTreeList[2])
else
    nAbilityBuildList = tAllAbilityBuildList[1]
    nTalentBuildList  = J.Skill.GetTalentBuild(tTalentTreeList[1])
end

local sRoleItemsBuyList = {}

sRoleItemsBuyList['pos_4'] = {
    "item_tango",
    "item_enchanted_mango",
    "item_blood_grenade",
    "item_magic_wand",
    "item_arcane_boots",
    "item_force_staff",
    "item_blink",
    "item_glimmer_cape",
    "item_aghanims_shard",
    "item_ultimate_scepter",
    "item_shivas_guard",
    "item_sheepstick",
    "item_octarine_core",
    "item_ultimate_scepter_2",
}

sRoleItemsBuyList['pos_5'] = {
    "item_double_tango",
    "item_enchanted_mango",
    "item_blood_grenade",
    "item_magic_wand",
    "item_arcane_boots",
    "item_glimmer_cape",
    "item_force_staff",
    "item_guardian_greaves",
    "item_aghanims_shard",
    "item_ultimate_scepter",
    "item_sheepstick",
    "item_octarine_core",
    "item_ultimate_scepter_2",
}

sRoleItemsBuyList['pos_3'] = {
    "item_tango",
    "item_magic_wand",
    "item_arcane_boots",
    "item_veil_of_discord",
    "item_blink",
    "item_force_staff",
    "item_black_king_bar",
    "item_shivas_guard",
    "item_ultimate_scepter",
    "item_octarine_core",
    "item_sheepstick",
    "item_ultimate_scepter_2",
}

sRoleItemsBuyList['pos_2'] = {
    "item_tango",
    "item_bottle",
    "item_magic_wand",
    "item_arcane_boots",
    "item_kaya",
    "item_blink",
    "item_force_staff",
    "item_kaya_and_sange",
    "item_black_king_bar",
    "item_shivas_guard",
    "item_ultimate_scepter",
    "item_octarine_core",
    "item_sheepstick",
    "item_ultimate_scepter_2",
}

sRoleItemsBuyList['pos_1'] = sRoleItemsBuyList['pos_2']

X['sBuyList'] = sRoleItemsBuyList[sRole] or sRoleItemsBuyList['pos_4']
X['sSellList'] = {
    "item_magic_wand",
    "item_bottle",
    "item_blood_grenade",
}

nAbilityBuildList, nTalentBuildList, X['sBuyList'], X['sSellList'] =
    J.SetUserHeroInit( nAbilityBuildList, nTalentBuildList, X['sBuyList'], X['sSellList'] )

X['sSkillList'] = J.Skill.GetSkillList( sAbilityList, nAbilityBuildList, sTalentList, nTalentBuildList )
X['bDeafaultAbility'] = false
X['bDeafaultItem'] = false

function X.MinionThink(hMinionUnit)
    if Minion.IsValidUnit(hMinionUnit) then
        Minion.IllusionThink(hMinionUnit)
    end
end

local function getAbilitySafe(primaryName, fallbackIdx)
    local ab = bot:GetAbilityByName(primaryName)
    if ab == nil and fallbackIdx and sAbilityList[fallbackIdx] then
        ab = bot:GetAbilityByName(sAbilityList[fallbackIdx])
    end
    return ab
end

function X.SkillsComplement()
    if J.CanNotUseAbility(bot) then return end

    local CosmicHorrors = getAbilitySafe('bex_cosmic_horrors', 1)
    local EldritchGrasp = getAbilitySafe('bex_eldritch_grasp', 2)
    local Shriek        = getAbilitySafe('bex_shriek', 3)
    local HowlingMass   = getAbilitySafe('bex_howling_mass', 6)
    local Engorge       = bot:GetAbilityByName('bex_engorge')
    local Tendril       = bot:GetAbilityByName('bex_tendril_from_beyond')

    local enemies = bot:GetNearbyHeroes(1300, true, BOT_MODE_NONE) or {}
    local allies  = bot:GetNearbyHeroes(1100, false, BOT_MODE_NONE) or {}
    local inHowling = bot:HasModifier('modifier_bex_howling_mass')

    -- 1. Inside Howling Mass: Engorge + Force Staff kidnapping combo + No-Target Shriek!
    if inHowling then
        if Engorge and Engorge:IsFullyCastable() and not Engorge:IsHidden() then
            local nearCount = 0
            for _, e in ipairs(enemies) do
                if J.IsValidHero(e) and GetUnitToUnitDistance(bot, e) <= 360 then
                    nearCount = nearCount + 1
                end
            end
            if nearCount >= 1 then
                bot:Action_UseAbility(Engorge)
                local fs = J.GetItem(bot, 'item_force_staff')
                if fs and fs:IsFullyCastable() then
                    bot:ActionQueue_UseAbilityOnEntity(fs, bot)
                end
                return
            end
        end
        if Shriek and Shriek:IsFullyCastable() then
            for _, e in ipairs(enemies) do
                if J.IsValidHero(e) and GetUnitToUnitDistance(bot, e) <= 520 then
                    bot:Action_UseAbility(Shriek)
                    return
                end
            end
        end
    end

    -- 2. Eldritch Grasp (W): cast on frontline initiator ally or self near enemies
    if EldritchGrasp and EldritchGrasp:IsFullyCastable() and #enemies >= 1 then
        local castRange = EldritchGrasp:GetCastRange() or 700
        local bestTarget, bestNearby = nil, 0
        for _, a in ipairs(allies) do
            if J.IsValidHero(a) and GetUnitToUnitDistance(bot, a) <= castRange then
                local cnt = 0
                for _, e in ipairs(enemies) do
                    if J.IsValidHero(e) and GetUnitToUnitDistance(a, e) <= 550 then
                        cnt = cnt + 1
                    end
                end
                if cnt > bestNearby then
                    bestNearby = cnt
                    bestTarget = a
                end
            end
        end
        if bestTarget and bestNearby >= 1 then
            bot:Action_UseAbilityOnEntity(EldritchGrasp, bestTarget)
            return
        end
    end

    -- 3. Howling Mass (R): engage on 2+ enemies or clutch survival when low HP in fight
    if HowlingMass and HowlingMass:IsFullyCastable() and not inHowling then
        local closeEnemies = 0
        for _, e in ipairs(enemies) do
            if J.IsValidHero(e) and GetUnitToUnitDistance(bot, e) <= 650 then
                closeEnemies = closeEnemies + 1
            end
        end
        if closeEnemies >= 2 or (closeEnemies >= 1 and J.GetHP(bot) < 0.42 and J.IsGoingOnSomeone(bot)) then
            bot:Action_UseAbility(HowlingMass)
            return
        end
    end

    -- 4. Cosmic Horrors (Q): AoE root + Madness setup
    if CosmicHorrors and CosmicHorrors:IsFullyCastable() and #enemies >= 1 then
        local castRange = CosmicHorrors:GetCastRange() or 800
        local aoe = bot:FindAoELocation(true, true, bot:GetLocation(), castRange, 320, 0.4, 0)
        if aoe and aoe.count >= 2 then
            bot:Action_UseAbilityOnLocation(CosmicHorrors, aoe.targetloc)
            return
        end
        local target = J.GetProperTarget(bot)
        if J.IsValidHero(target) and J.IsInRange(bot, target, castRange) and J.CanCastOnNonMagicImmune(target) then
            bot:Action_UseAbilityOnLocation(CosmicHorrors, target:GetExtrapolatedLocation(0.45))
            return
        end
    end

    -- 5. Aghs Tendril from Beyond
    if Tendril and Tendril:IsFullyCastable() and not Tendril:IsHidden() and #enemies >= 1 then
        local target = J.GetProperTarget(bot) or enemies[1]
        if J.IsValidHero(target) and J.IsInRange(bot, target, Tendril:GetCastRange() or 900) then
            bot:Action_UseAbilityOnLocation(Tendril, target:GetLocation())
            return
        end
    end

    -- 6. Shriek (E): cone nuke when safe and not retreating
    if Shriek and Shriek:IsFullyCastable() and not inHowling and J.IsGoingOnSomeone(bot) then
        local target = J.GetProperTarget(bot)
        if J.IsValidHero(target) and J.IsInRange(bot, target, 650) and J.CanCastOnNonMagicImmune(target) then
            bot:Action_UseAbilityOnLocation(Shriek, target:GetLocation())
            return
        end
    end
end

return X
