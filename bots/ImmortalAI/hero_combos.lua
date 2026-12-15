--------------------------------------------------------------------------------
-- ImmortalAI: Curated Hero Ability + Item Combos & Team Wombo-Combo Engine
-- Executes multi-step Immortal combos with ActionQueue layering, zero-overlap
-- chain-stunning, banish/Eul's frame-1 wake-up timing, and team initiation
-- synchronization across 28+ iconic heroes (including Patch 7.42a Bex & Bogg!).
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local M  = U
local TB = U
local CC = require(GetScriptDirectory() .. "/ImmortalAI/combo_coordinator")

local HO = {}
local overrides = {}

--------------------------------------------------------------------------------
-- Shared Combo Helpers
--------------------------------------------------------------------------------
local function findBlink(bot)
    return U.FindActiveItem(bot, "item_overwhelming_blink")
        or U.FindActiveItem(bot, "item_swift_blink")
        or U.FindActiveItem(bot, "item_arcane_blink")
        or U.FindActiveItem(bot, "item_blink")
end

local function findEuls(bot)
    return U.FindActiveItem(bot, "item_wind_waker")
        or U.FindActiveItem(bot, "item_cyclone")
end

local function findHex(bot)
    return U.FindActiveItem(bot, "item_sheepstick")
end

local function findAtosOrGleipnir(bot)
    return U.FindActiveItem(bot, "item_gungir")
        or U.FindActiveItem(bot, "item_rod_of_atos")
end

local function queueUse(bot, stepIndex, ab, castType, target)
    if stepIndex == 1 then
        if castType == "no_target" then
            bot:Action_UseAbility(ab)
        elseif castType == "entity" then
            bot:Action_UseAbilityOnEntity(ab, target)
        elseif castType == "location" then
            bot:Action_UseAbilityOnLocation(ab, target)
        end
    else
        if castType == "no_target" and bot.ActionQueue_UseAbility then
            bot:ActionQueue_UseAbility(ab)
        elseif castType == "entity" and bot.ActionQueue_UseAbilityOnEntity then
            bot:ActionQueue_UseAbilityOnEntity(ab, target)
        elseif castType == "location" and bot.ActionQueue_UseAbilityOnLocation then
            bot:ActionQueue_UseAbilityOnLocation(ab, target)
        end
    end
end

-- Executes a clean sequential combo step list: { {ab, type, target}, ... }
local function execSteps(bot, steps)
    if not steps or #steps == 0 then return false end
    for i = 1, #steps do
        local s = steps[i]
        if s and s[1] then
            queueUse(bot, i, s[1], s[2], s[3])
        end
    end
    return true
end

-- Finds the tightest cluster of real enemy heroes within `maxRange` and `radius`
local function findHeroCluster(bot, enemies, maxRange, radius)
    local bestLoc, bestCount, bestCaught = nil, 0, {}
    local bLoc = bot:GetLocation()
    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) and U.Dist2D(bLoc, e:GetLocation()) <= maxRange then
            local eLoc = e:GetLocation()
            local caught = {}
            local sx, sy = 0, 0
            for j = 1, #enemies do
                local other = enemies[j]
                if U.IsValidEnemy(other) and U.IsRealHero(other)
                    and U.Dist2D(eLoc, other:GetLocation()) <= radius then
                    table.insert(caught, other)
                    sx = sx + other:GetLocation().x
                    sy = sy + other:GetLocation().y
                end
            end
            if #caught > bestCount then
                bestCount = #caught
                bestCaught = caught
                bestLoc = Vector(sx / #caught, sy / #caught, eLoc.z or 128)
            end
        end
    end
    return bestLoc, bestCount, bestCaught
end

local function isInFight(bot)
    local m = bot:GetActiveMode()
    return m == BOT_MODE_ATTACK or m == BOT_MODE_TEAM_ROAM or m == BOT_MODE_ROAM
        or m == BOT_MODE_DEFEND_TOWER_TOP or m == BOT_MODE_DEFEND_TOWER_MID or m == BOT_MODE_DEFEND_TOWER_BOT
end

--------------------------------------------------------------------------------
-- 1. BEX & BOGG (Patch 7.42a — 128th Hero!)
-- Combos:
--  * Eldritch Grasp on initiating ally (or self during Howling Mass!)
--  * Cosmic Horrors on Eul's/banish wake-up or team initiation cluster
--  * Blink -> Howling Mass -> Self-Grasp -> No-Target Shriek -> Engorge + Force Staff!
--  * Aghanim's Scepter Tendril from Beyond onto fight epicenter
--------------------------------------------------------------------------------
overrides["npc_dota_hero_bex"] = function(bot, enemies, fight)
    local qHorrors = bot:GetAbilityByName("bex_cosmic_horrors")
    local wGrasp   = bot:GetAbilityByName("bex_eldritch_grasp")
    local eShriek  = bot:GetAbilityByName("bex_shriek")
    local rMass    = bot:GetAbilityByName("bex_howling_mass")
    local engorge  = bot:GetAbilityByName("bex_engorge")
    local tendril  = bot:GetAbilityByName("bex_tendril_from_beyond")
        or bot:GetAbilityByName("bex_tendril")

    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local allies = bot:GetNearbyHeroes(1100, false, BOT_MODE_NONE) or {}
    local inBlob = bot:HasModifier("modifier_bex_howling_mass")
        or (engorge and not engorge:IsHidden() and engorge:IsFullyCastable())

    -- A. WHILE IN THE HOWLING MASS: No-Target Shriek -> Self Eldritch Grasp -> Engorge + Force Staff!
    if inBlob then
        local closeEnemies = {}
        for i = 1, #enemies do
            if U.IsValidEnemy(enemies[i]) and U.IsRealHero(enemies[i])
                and GetUnitToUnitDistance(bot, enemies[i]) <= 520 then
                table.insert(closeEnemies, enemies[i])
            end
        end

        if #closeEnemies >= 1 then
            if eShriek and eShriek:IsFullyCastable() then
                -- During Howling Mass, Shriek becomes a No-Target 550-radius AoE scream!
                bot:Action_UseAbility(eShriek)
                return true
            end
            if wGrasp and wGrasp:IsFullyCastable() then
                bot:Action_UseAbilityOnEntity(wGrasp, bot)
                return true
            end
            if engorge and engorge:IsFullyCastable() then
                local veryClose = 0
                for i = 1, #closeEnemies do
                    if GetUnitToUnitDistance(bot, closeEnemies[i]) <= 340
                        and not CC.IsProtectedAllyComboTarget(team, closeEnemies[i]) then
                        veryClose = veryClose + 1
                    end
                end
                if veryClose >= 1 then
                    local steps = { { engorge, "no_target" } }
                    -- Signature 7.42a Bex & Bogg combo: Engorge + Force Staff drags swallowed enemies!
                    local force = U.FindActiveItem(bot, "item_force_staff")
                    if force then
                        table.insert(steps, { force, "entity", bot })
                    end
                    for i = 1, #closeEnemies do
                        CC.RegisterDisable(bot, closeEnemies[i], "banish", 2.0, 0.1)
                    end
                    return execSteps(bot, steps)
                end
            end
        end
    end

    -- B. AGHANIM'S SCEPTER: Drop Tendril from Beyond onto active teamfight cluster!
    if tendril and not tendril:IsHidden() and tendril:IsFullyCastable() then
        local init = CC.GetActiveTeamInitiation(team, bLoc, 1000)
        if init then
            bot:Action_UseAbilityOnLocation(tendril, init.loc)
            return true
        end
        local cloc, cnt = findHeroCluster(bot, enemies, 900, 450)
        if cnt >= 2 and cloc then
            bot:Action_UseAbilityOnLocation(tendril, cloc)
            return true
        end
    end

    -- C. COSMIC HORRORS (Q): Wake-up layering on cycloned/banished enemies OR team-init cluster!
    if qHorrors and qHorrors:IsFullyCastable() then
        for i = 1, #enemies do
            local e = enemies[i]
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 0.55)
            if castNow and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= 900 then
                bot:Action_UseAbilityOnLocation(qHorrors, wakeLoc)
                CC.RegisterDisable(bot, e, "root", 2.0, 0.4)
                return true
            end
        end

        local init = CC.GetActiveTeamInitiation(team, bLoc, 950)
        if init then
            bot:Action_UseAbilityOnLocation(qHorrors, init.loc)
            return true
        end

        local cloc, cnt, caught = findHeroCluster(bot, enemies, 900, 275)
        if cnt >= 2 and cloc then
            bot:Action_UseAbilityOnLocation(qHorrors, cloc)
            for i = 1, #caught do CC.RegisterDisable(bot, caught[i], "root", 2.0, 0.4) end
            return true
        elseif cnt == 1 and isInFight(bot) and CC.ShouldLayerSoftDisable(bot, caught[1], "root", 0.35) then
            bot:Action_UseAbilityOnLocation(qHorrors, caught[1]:GetExtrapolatedLocation(0.35))
            CC.RegisterDisable(bot, caught[1], "root", 2.0, 0.35)
            return true
        end
    end

    -- D. ELDRITCH GRASP (W): Latch onto initiating ally (Axe/Magnus/Centaur/Mars/etc.) when enemies are nearby!
    if wGrasp and wGrasp:IsFullyCastable() and #enemies >= 1 then
        local bestAlly, bestNear = nil, 0
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and GetUnitToUnitDistance(bot, a) <= 900 then
                local nearCnt = 0
                for j = 1, #enemies do
                    if U.IsValidEnemy(enemies[j]) and U.IsRealHero(enemies[j])
                        and GetUnitToUnitDistance(a, enemies[j]) <= 450 then
                        nearCnt = nearCnt + 1
                    end
                end
                if nearCnt > bestNear then
                    bestNear = nearCnt
                    bestAlly = a
                end
            end
        end
        if bestAlly and (bestNear >= 2 or (bestNear >= 1 and isInFight(bot))) then
            bot:Action_UseAbilityOnEntity(wGrasp, bestAlly)
            CC.RegisterTeamInitiation(bot, "eldritch_grasp", bestAlly:GetLocation(), 450, 3.0, enemies)
            return true
        end
    end

    -- E. BLINK -> THE HOWLING MASS (R) -> SHRIEK -> SELF-GRASP Initiation!
    if rMass and rMass:IsFullyCastable() and fight.ratio >= 0.85 then
        local blink = findBlink(bot)
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or 450, 400)
        if cnt >= 2 and cloc then
            local steps = {}
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            if bkb and cnt >= 3 then table.insert(steps, { bkb, "no_target" }) end
            if blink and U.Dist2D(bLoc, cloc) > 400 then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { rMass, "no_target" })
            if wGrasp and wGrasp:IsFullyCastable() then
                table.insert(steps, { wGrasp, "entity", bot })
            end
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva then table.insert(steps, { shiva, "no_target" }) end
            CC.RegisterTeamInitiation(bot, "howling_mass", cloc, 450, 4.0, caught)
            return execSteps(bot, steps)
        end
    end

    -- F. SHRIEK OF SHUGGOTH (E) Cone: Channel onto stunned/rooted/team-combo'd enemies!
    if eShriek and eShriek:IsFullyCastable() and not inBlob then
        local init = CC.GetActiveTeamInitiation(team, bLoc, 1050)
        if init then
            local steps = {}
            local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
            if glimmer then table.insert(steps, { glimmer, "entity", bot }) end
            table.insert(steps, { eShriek, "location", init.loc })
            return execSteps(bot, steps)
        end
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsMagicImmune()
                and GetUnitToUnitDistance(bot, e) <= 950
                and (U.IsDisabled(e) or e:IsRooted()) then
                bot:Action_UseAbilityOnLocation(eShriek, e:GetLocation())
                return true
            end
        end
    end

    return false
end

--------------------------------------------------------------------------------
-- 2. AXE: Exact Culling Blade Execute + Blink -> Berserker's Call -> Blade Mail -> Shiva's
--------------------------------------------------------------------------------
overrides["npc_dota_hero_axe"] = function(bot, enemies, fight)
    local cull = bot:GetAbilityByName("axe_culling_blade")
    local call = bot:GetAbilityByName("axe_berserkers_call")

    if cull and cull:IsFullyCastable() then
        local threshold = cull:GetSpecialValueInt("damage") or 275
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and GetUnitToUnitDistance(bot, e) <= 320
                and e:GetHealth() <= threshold then
                bot:Action_UseAbilityOnEntity(cull, e)
                return true
            end
        end
    end

    if call and call:IsFullyCastable() then
        local radius = call:GetSpecialValueInt("radius") or 300
        local blink = findBlink(bot)
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or (radius - 20), radius - 25)
        if cnt >= 2 or (cnt == 1 and isInFight(bot) and fight.ratio >= 0.90) then
            local steps = {}
            if blink and U.Dist2D(bot:GetLocation(), cloc) > (radius - 20) then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { call, "no_target" })
            local bm = U.FindActiveItem(bot, "item_blade_mail")
            if bm then table.insert(steps, { bm, "no_target" }) end
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva then table.insert(steps, { shiva, "no_target" }) end
            CC.RegisterTeamInitiation(bot, "berserkers_call", cloc, radius, 3.0, caught)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 3. MAGNUS: BKB -> Blink -> Reverse Polarity -> Shockwave -> Skewer back to team!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_magnataur"] = function(bot, enemies, fight)
    local rp     = bot:GetAbilityByName("magnataur_reverse_polarity")
    local skewer = bot:GetAbilityByName("magnataur_skewer")
    local shock  = bot:GetAbilityByName("magnataur_shockwave")
    local blink  = findBlink(bot)
    local bLoc   = bot:GetLocation()
    local team   = bot:GetTeam()

    if rp and rp:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or 390, 380)
        if cnt >= 2 and (fight.allyCount >= 2 or cnt >= 3) then
            local steps = {}
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            if bkb and not bot:IsMagicImmune() then table.insert(steps, { bkb, "no_target" }) end
            if blink and U.Dist2D(bLoc, cloc) > 380 then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { rp, "no_target" })
            if shock and shock:IsFullyCastable() then
                table.insert(steps, { shock, "location", cloc })
            end
            if skewer and skewer:IsFullyCastable() then
                local pullBack = U.PointTowards(cloc, M.GetTeamFountain(team), 950)
                table.insert(steps, { skewer, "location", pullBack })
            end
            CC.RegisterTeamInitiation(bot, "reverse_polarity", cloc, 410, 3.5, caught)
            return execSteps(bot, steps)
        end
    end

    -- Refresher Orb: Double RP!
    local ref = U.FindActiveItem(bot, "item_refresher")
    if ref and rp and not rp:IsCooldownReady() then
        local _, cnt = findHeroCluster(bot, enemies, 420, 400)
        if cnt >= 2 then
            bot:Action_UseAbility(ref)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 4. ENIGMA: BKB -> Midnight Pulse -> Blink -> Black Hole -> Refresher!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_enigma"] = function(bot, enemies, fight)
    local pulse = bot:GetAbilityByName("enigma_midnight_pulse")
    local bh    = bot:GetAbilityByName("enigma_black_hole")
    local blink = findBlink(bot)

    if bh and bh:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1300 or 450, 400)
        if cnt >= 2 and (fight.allyCount >= 2 or cnt >= 3) then
            local steps = {}
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            if bkb and not bot:IsMagicImmune() then table.insert(steps, { bkb, "no_target" }) end
            if blink and U.Dist2D(bot:GetLocation(), cloc) > 350 then
                table.insert(steps, { blink, "location", U.PointTowards(cloc, bot:GetLocation(), 200) })
            end
            if pulse and pulse:IsFullyCastable() then
                table.insert(steps, { pulse, "location", cloc })
            end
            table.insert(steps, { bh, "location", cloc })
            CC.RegisterTeamInitiation(bot, "black_hole", cloc, 420, 4.0, caught)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 5. TIDEHUNTER: Blink -> Ravage -> Shiva's -> Anchor Smash -> Refresher!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_tidehunter"] = function(bot, enemies, fight)
    local ravage = bot:GetAbilityByName("tidehunter_ravage")
    local smash  = bot:GetAbilityByName("tidehunter_anchor_smash")
    local blink  = findBlink(bot)

    if ravage and ravage:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1250 or 1050, 950)
        local hasChanneler = false
        for i = 1, #enemies do
            if U.IsChannelingPrioritySpell(enemies[i]) and GetUnitToUnitDistance(bot, enemies[i]) <= 1100 then
                hasChanneler = true
            end
        end
        if (cnt >= 2 and fight.allyCount >= 2) or cnt >= 3 or hasChanneler then
            local steps = {}
            if blink and cloc and U.Dist2D(bot:GetLocation(), cloc) > 550 then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { ravage, "no_target" })
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva then table.insert(steps, { shiva, "no_target" }) end
            if smash and smash:IsFullyCastable() then table.insert(steps, { smash, "no_target" }) end
            CC.RegisterTeamInitiation(bot, "ravage", cloc or bot:GetLocation(), 1050, 2.8, caught)
            return execSteps(bot, steps)
        end
    end

    local ref = U.FindActiveItem(bot, "item_refresher")
    if ref and ravage and not ravage:IsCooldownReady() then
        local _, cnt = findHeroCluster(bot, enemies, 1000, 900)
        if cnt >= 2 and fight.allyCount >= 2 then
            bot:Action_UseAbility(ref)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 6. EARTHSHAKER: Blink -> Echo Slam -> Enchant Totem -> Fissure Chain!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_earthshaker"] = function(bot, enemies, fight)
    local echo    = bot:GetAbilityByName("earthshaker_echo_slam")
    local totem   = bot:GetAbilityByName("earthshaker_enchant_totem")
    local fissure = bot:GetAbilityByName("earthshaker_fissure")
    local blink   = findBlink(bot)

    if echo and echo:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or 550, 525)
        local creeps = bot:GetNearbyCreeps(550, true) or {}
        if cnt >= 2 or (cnt >= 1 and #creeps >= 4 and isInFight(bot)) then
            local steps = {}
            if blink and cloc and U.Dist2D(bot:GetLocation(), cloc) > 450 then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { echo, "no_target" })
            if totem and totem:IsFullyCastable() then
                table.insert(steps, { totem, "no_target" })
            end
            CC.RegisterTeamInitiation(bot, "echo_slam", cloc or bot:GetLocation(), 575, 2.6, caught)
            return execSteps(bot, steps)
        end
    end

    -- Chain-stun with Fissure cleanly!
    if fissure and fissure:IsFullyCastable() and #enemies >= 1 then
        local t = TB.SelectBestTarget(bot, 1300)
        if U.IsValidEnemy(t) and not t:IsMagicImmune() and CC.ShouldLayerHardDisable(bot, t, 0.69, 0) then
            bot:Action_UseAbilityOnLocation(fissure, t:GetExtrapolatedLocation(0.55))
            CC.RegisterDisable(bot, t, "stun", 1.5, 0.69)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 7. MARS: Blink -> Arena of Blood -> Spear onto Wall -> God's Rebuke!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_mars"] = function(bot, enemies, fight)
    local arena  = bot:GetAbilityByName("mars_arena_of_blood")
    local spear  = bot:GetAbilityByName("mars_spear")
    local rebuke = bot:GetAbilityByName("mars_gods_rebuke")
    local blink  = findBlink(bot)

    if arena and arena:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or 550, 480)
        if cnt >= 2 or (cnt == 1 and isInFight(bot) and fight.ratio >= 1.05) then
            local steps = {}
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            if bkb and cnt >= 2 then table.insert(steps, { bkb, "no_target" }) end
            if blink and U.Dist2D(bot:GetLocation(), cloc) > 520 then
                table.insert(steps, { blink, "location", U.PointTowards(cloc, bot:GetLocation(), 240) })
            end
            table.insert(steps, { arena, "location", cloc })
            if spear and spear:IsFullyCastable() then
                table.insert(steps, { spear, "location", cloc })
            end
            if rebuke and rebuke:IsFullyCastable() then
                table.insert(steps, { rebuke, "location", cloc })
            end
            CC.RegisterTeamInitiation(bot, "arena_of_blood", cloc, 550, 4.5, caught)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 8. CENTAUR WARRUNNER: Blink -> Hoof Stomp -> Double Edge -> Blade Mail + Stampede
--------------------------------------------------------------------------------
overrides["npc_dota_hero_centaur"] = function(bot, enemies, fight)
    local stomp = bot:GetAbilityByName("centaur_hoof_stomp")
    local edge  = bot:GetAbilityByName("centaur_double_edge")
    local ult   = bot:GetAbilityByName("centaur_stampede")
    local blink = findBlink(bot)

    if stomp and stomp:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1200 or 320, 310)
        if cnt >= 2 or (cnt == 1 and isInFight(bot) and CC.ShouldLayerHardDisable(bot, caught[1], 0.5, 0)) then
            local steps = {}
            if blink and U.Dist2D(bot:GetLocation(), cloc) > 300 then
                table.insert(steps, { blink, "location", cloc })
            end
            table.insert(steps, { stomp, "no_target" })
            local bm = U.FindActiveItem(bot, "item_blade_mail")
            if bm then table.insert(steps, { bm, "no_target" }) end
            if edge and edge:IsFullyCastable() and caught[1] then
                table.insert(steps, { edge, "entity", caught[1] })
            end
            CC.RegisterTeamInitiation(bot, "hoof_stomp", cloc, 350, 2.5, caught)
            return execSteps(bot, steps)
        end
    end

    if ult and ult:IsFullyCastable() then
        if (bot:GetActiveMode() == BOT_MODE_RETREAT and U.GetHealthPct(bot) < 0.40 and #enemies >= 2)
            or (isInFight(bot) and #enemies >= 2 and fight.ratio >= 1.05) then
            bot:Action_UseAbility(ult)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 9. SAND KING: Blink -> Burrowstrike -> Sand Storm + Shiva's / Epicenter
--------------------------------------------------------------------------------
overrides["npc_dota_hero_sand_king"] = function(bot, enemies, fight)
    local burrow = bot:GetAbilityByName("sandking_burrowstrike")
    local storm  = bot:GetAbilityByName("sandking_sand_storm")
    local epi    = bot:GetAbilityByName("sandking_epicenter")
    local blink  = findBlink(bot)

    if burrow and burrow:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1400 or 650, 320)
        if cnt >= 2 or (cnt == 1 and isInFight(bot) and CC.ShouldLayerHardDisable(bot, caught[1], 0.2, 0.1)) then
            local steps = {}
            if blink and U.Dist2D(bot:GetLocation(), cloc) > 650 then
                table.insert(steps, { blink, "location", U.PointTowards(cloc, bot:GetLocation(), 400) })
            end
            table.insert(steps, { burrow, "location", cloc })
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva then table.insert(steps, { shiva, "no_target" }) end
            if storm and storm:IsFullyCastable() then table.insert(steps, { storm, "no_target" }) end
            CC.RegisterTeamInitiation(bot, "burrowstrike", cloc, 420, 2.2, caught)
            return execSteps(bot, steps)
        end
    end

    if epi and epi:IsFullyCastable() and #enemies >= 2 and isInFight(bot) and U.GetHealthPct(bot) > 0.55 then
        local bkb = U.FindActiveItem(bot, "item_black_king_bar")
        local steps = {}
        if bkb then table.insert(steps, { bkb, "no_target" }) end
        table.insert(steps, { epi, "no_target" })
        return execSteps(bot, steps)
    end
    return false
end

--------------------------------------------------------------------------------
-- 10. LEGION COMMANDER: Strong Dispel Allies + PTA -> Blade Mail -> BKB -> Blink -> Duel!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_legion_commander"] = function(bot, enemies, fight)
    local pta   = bot:GetAbilityByName("legion_commander_press_the_attack")
    local duel  = bot:GetAbilityByName("legion_commander_duel")
    local blink = findBlink(bot)

    -- Proactive Strong Dispel on stunned / Bex-Madness allies!
    if pta and pta:IsFullyCastable() then
        local allies = bot:GetNearbyHeroes(800, false, BOT_MODE_NONE) or {}
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and (U.IsHardDisabled(a) or a:HasModifier("modifier_bex_madness") or U.HasDispellableDebuff(a)) then
                bot:Action_UseAbilityOnEntity(pta, a)
                return true
            end
        end
    end

    if duel and duel:IsFullyCastable() and isInFight(bot) and fight.ratio >= 0.90 then
        local target = TB.SelectBestTarget(bot, blink and 1250 or 350)
        if U.IsValidEnemy(target) and not U.IsInvulnerableOrProtected(target)
            and (U.GetHealthPct(target) < 0.75 or fight.allyCount >= 2) then
            local steps = {}
            if pta and pta:IsFullyCastable() then table.insert(steps, { pta, "entity", bot }) end
            local bm = U.FindActiveItem(bot, "item_blade_mail")
            if bm then table.insert(steps, { bm, "no_target" }) end
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            if bkb and #enemies >= 2 then table.insert(steps, { bkb, "no_target" }) end
            if blink and GetUnitToUnitDistance(bot, target) > 250 then
                table.insert(steps, { blink, "location", target:GetLocation() })
            end
            table.insert(steps, { duel, "entity", target })
            CC.RegisterDuel(bot, target, 4.5)
            CC.RegisterTeamInitiation(bot, "duel", target:GetLocation(), 350, 4.5, { target })
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 11. FACELESS VOID: Ally-Safe Chronosphere (Never Traps Melee Teammates!)
--------------------------------------------------------------------------------
overrides["npc_dota_hero_faceless_void"] = function(bot, enemies, fight)
    local chrono   = bot:GetAbilityByName("faceless_void_chronosphere")
    local dilation = bot:GetAbilityByName("faceless_void_time_dilation")

    if chrono and chrono:IsFullyCastable() and isInFight(bot) then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, 650, 450)
        if cnt >= 2 or (cnt == 1 and U.GetHealthPct(caught[1]) < 0.70 and fight.ratio >= 0.95) then
            -- Verify NO allied melee heroes get griefed inside our Chronosphere!
            local allies = bot:GetNearbyHeroes(1000, false, BOT_MODE_NONE) or {}
            local allyTrapped = 0
            for i = 1, #allies do
                local a = allies[i]
                if a ~= bot and U.IsRealHero(a) and U.Dist2D(a:GetLocation(), cloc) <= 460 then
                    allyTrapped = allyTrapped + 1
                end
            end
            if allyTrapped == 0 then
                local steps = {}
                local bkb = U.FindActiveItem(bot, "item_black_king_bar")
                if bkb and #enemies >= 2 then table.insert(steps, { bkb, "no_target" }) end
                table.insert(steps, { chrono, "location", cloc })
                if dilation and dilation:IsFullyCastable() then table.insert(steps, { dilation, "no_target" }) end
                local mom = U.FindActiveItem(bot, "item_mask_of_madness")
                if mom then table.insert(steps, { mom, "no_target" }) end
                CC.RegisterTeamInitiation(bot, "chronosphere", cloc, 500, 4.5, caught)
                return execSteps(bot, steps)
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 12. LINA: Eul's -> Frame-1 Wake-Up Light Strike Array -> Dragon Slave -> Laguna Execute!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_lina"] = function(bot, enemies, fight)
    local slave  = bot:GetAbilityByName("lina_dragon_slave")
    local lsa    = bot:GetAbilityByName("lina_light_strike_array")
    local laguna = bot:GetAbilityByName("lina_laguna_blade")
    local euls   = findEuls(bot)
    local bLoc   = bot:GetLocation()
    local team   = bot:GetTeam()

    -- 1. Exact Laguna Blade Lethal Execute
    if laguna and laguna:IsFullyCastable() then
        local cr = laguna:GetCastRange() or 600
        local dmg = laguna:GetSpecialValueInt("damage") or 500
        local dmgType = laguna:GetDamageType() or DAMAGE_TYPE_MAGICAL
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not U.IsInvulnerableOrProtected(e)
                and GetUnitToUnitDistance(bot, e) <= cr then
                if dmgType == DAMAGE_TYPE_PURE or not e:IsMagicImmune() then
                    local actual = e:GetActualIncomingDamage(dmg, dmgType)
                    if e:GetHealth() <= actual * 1.05 or (isInFight(bot) and U.GetHealthPct(e) < 0.55) then
                        bot:Action_UseAbilityOnEntity(laguna, e)
                        return true
                    end
                end
            end
        end
    end

    -- 2. Frame-1 Wake-Up Light Strike Array (0.45s cast point + 0.50s delay = 0.95s total!)
    if lsa and lsa:IsFullyCastable() then
        local cr = lsa:GetCastRange() or 625
        for i = 1, #enemies do
            local e = enemies[i]
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 0.95)
            if castNow and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= cr then
                local steps = { { lsa, "location", wakeLoc } }
                if slave and slave:IsFullyCastable() then
                    table.insert(steps, { slave, "location", wakeLoc })
                end
                CC.RegisterDisable(bot, e, "stun", 2.0, 0.95)
                return execSteps(bot, steps)
            end
        end

        -- Layer LSA + Dragon Slave onto active Team Initiation!
        local init = CC.GetActiveTeamInitiation(team, bLoc, cr + 100)
        if init then
            local steps = { { lsa, "location", init.loc } }
            if slave and slave:IsFullyCastable() then table.insert(steps, { slave, "location", init.loc }) end
            return execSteps(bot, steps)
        end
    end

    -- 3. Eul's Setup -> guarantees free Light Strike Array combo!
    if euls and lsa and lsa:IsFullyCastable() and isInFight(bot) then
        local target = TB.SelectBestTarget(bot, 575)
        if U.IsValidEnemy(target) and not target:IsMagicImmune()
            and not U.IsHardDisabled(target)
            and not CC.IsProtectedAllyComboTarget(team, target) then
            bot:Action_UseAbilityOnEntity(euls, target)
            CC.RegisterDisable(bot, target, "banish", 2.5, 0.05)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 13. SHADOW FIEND: Eul's -> Timed Requiem of Souls + Exact Distance-Matched Razes!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_nevermore"] = function(bot, enemies, fight)
    local raze1   = bot:GetAbilityByName("nevermore_shadowraze1") -- 200 range
    local raze2   = bot:GetAbilityByName("nevermore_shadowraze2") -- 450 range
    local raze3   = bot:GetAbilityByName("nevermore_shadowraze3") -- 700 range
    local frenzy  = bot:GetAbilityByName("nevermore_frenzy")
    local req     = bot:GetAbilityByName("nevermore_requiem")
    local euls    = findEuls(bot)
    local blink   = findBlink(bot)
    local hex     = findHex(bot)
    local bkb     = U.FindActiveItem(bot, "item_black_king_bar")
    local satanic = U.FindActiveItem(bot, "item_satanic")
    local manta   = U.FindActiveItem(bot, "item_manta")
    local pike    = U.FindActiveItem(bot, "item_hurricane_pike")
    local abyssal = U.FindActiveItem(bot, "item_abyssal_blade")
    local blood   = U.FindActiveItem(bot, "item_bloodthorn") or U.FindActiveItem(bot, "item_orchid")
    local refresh = U.FindActiveItem(bot, "item_refresher")
    local bLoc    = bot:GetLocation()
    local team    = bot:GetTeam()
    local hpPct   = (bot:GetMaxHealth() or 1) > 0 and ((bot:GetHealth() or 0) / bot:GetMaxHealth()) or 1

    -- 0. Defensive Manta Dispel, Satanic Turnaround & Hurricane Pike Melee Kite!
    if manta and not bot:IsMagicImmune() and ((bot.IsSilenced and bot:IsSilenced()) or (bot.IsRooted and bot:IsRooted())) then
        bot:Action_UseAbility(manta)
        return true
    end
    if satanic and hpPct <= 0.48 and #enemies >= 1 then
        local nearE = TB.SelectBestTarget(bot, 700)
        if U.IsValidEnemy(nearE) then
            bot:Action_UseAbility(satanic)
            return true
        end
    end
    if pike and hpPct <= 0.72 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and not e:IsMagicImmune() and GetUnitToUnitDistance(bot, e) <= 360 then
                bot:Action_UseAbilityOnEntity(pike, e)
                return true
            end
        end
    end

    -- 1. Instant Lockdown Chains: Abyssal (vs BKB/Channel) -> Hex -> Bloodthorn/Orchid!
    if abyssal and isInFight(bot) then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and GetUnitToUnitDistance(bot, e) <= 200
                and ((e.IsChanneling and e:IsChanneling()) or e:IsMagicImmune()) then
                bot:Action_UseAbilityOnEntity(abyssal, e)
                return true
            end
        end
    end
    if hex and isInFight(bot) then
        local tgt = TB.SelectBestTarget(bot, 800)
        if U.IsValidEnemy(tgt) and not tgt:IsMagicImmune() and not (tgt.IsHexed and tgt:IsHexed()) then
            bot:Action_UseAbilityOnEntity(hex, tgt)
            CC.RegisterDisable(bot, tgt, "hex", 2.8, 0.0)
            return true
        end
    end
    if blood and isInFight(bot) then
        local tgt = TB.SelectBestTarget(bot, 900)
        if U.IsValidEnemy(tgt) and not tgt:IsMagicImmune() and not (tgt.IsSilenced and tgt:IsSilenced()) then
            bot:Action_UseAbilityOnEntity(blood, tgt)
            return true
        end
    end

    -- 2. Refresher Orb: Double BKB + Double Requiem reset in major 5v5 fights!
    if refresh and req and (req.GetLevel and req:GetLevel() > 0) and (not req:IsFullyCastable())
        and #enemies >= 2 and (bot:GetMana() or 0) >= 520 and hpPct >= 0.35 then
        bot:Action_UseAbility(refresh)
        return true
    end

    -- 3. Eul's / Wind Waker -> Walk Underneath -> Exact Timed Requiem (Arcane Blink aware!)
    local reqCastPt = (bot.HasModifier and bot:HasModifier("modifier_item_arcane_blink_buff")) and 0.92 or 1.67
    if req and req:IsFullyCastable() then
        for i = 1, #enemies do
            local e = enemies[i]
            local isBanished, rem, wakeLoc = CC.GetBanishWakeUpTiming(team, e)
            if isBanished and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= 1150 then
                local dW = U.Dist2D(bLoc, wakeLoc)
                if dW > 90 and rem > reqCastPt + 0.08 then
                    if blink and dW > 380 and dW <= 1150 then
                        bot:Action_UseAbilityOnLocation(blink, wakeLoc)
                    else
                        bot:Action_MoveToLocation(wakeLoc)
                    end
                    return true
                elseif rem <= reqCastPt + 0.10 and rem >= reqCastPt - 0.35 then
                    local steps = {}
                    if bkb and not bot:IsMagicImmune() then table.insert(steps, { bkb, "no_target" }) end
                    table.insert(steps, { req, "no_target" })
                    return execSteps(bot, steps)
                end
            end
        end

        -- 4. Multi-Hero Blink -> BKB -> Requiem Cluster Bomb (2+ enemies!)
        if blink and isInFight(bot) and hpPct >= 0.55 then
            local clLoc, clCnt = findHeroCluster(bot, enemies, 1150, 400)
            if clLoc and clCnt >= 2 and U.Dist2D(bLoc, clLoc) >= 200 then
                local steps = {}
                if bkb and not bot:IsMagicImmune() then table.insert(steps, { bkb, "no_target" }) end
                table.insert(steps, { blink, "location", clLoc })
                table.insert(steps, { req, "no_target" })
                return execSteps(bot, steps)
            end
        end

        -- 5. Trigger Eul's / Wind Waker setup on isolated target when Requiem is ready!
        if euls and isInFight(bot) then
            local target = TB.SelectBestTarget(bot, 575)
            if U.IsValidEnemy(target) and not target:IsMagicImmune()
                and not CC.IsProtectedAllyComboTarget(team, target) then
                bot:Action_UseAbilityOnEntity(euls, target)
                CC.RegisterDisable(bot, target, "banish", 2.5, 0.05)
                return true
            end
        end
    end

    -- 6. Feast of Souls (`nevermore_frenzy`) during active combat DPS!
    if frenzy and frenzy:IsFullyCastable() and isInFight(bot) and #enemies >= 1 then
        local target = TB.SelectBestTarget(bot, 680)
        if U.IsValidEnemy(target) then
            bot:Action_UseAbility(frenzy)
            return true
        end
    end

    -- 7. Strict-Facing Multi-Target & Single-Target Shadowraze (Action_MoveDirectly + 9-deg facing!)
    if #enemies >= 1 and (isInFight(bot) or bot:GetActiveMode() == BOT_MODE_LANING) then
        local razes = { [1] = raze1, [2] = raze2, [3] = raze3 }
        local rDists = { [1] = 200, [2] = 450, [3] = 700 }
        local target = TB.SelectBestTarget(bot, 880)
        if U.IsValidEnemy(target) and not target:IsMagicImmune() then
            local tLoc = target:GetLocation()
            local d = GetUnitToUnitDistance(bot, target)
            local chosenIdx = nil
            for idx = 1, 3 do
                if razes[idx] and razes[idx]:IsFullyCastable() and math.abs(d - rDists[idx]) <= 220 then
                    chosenIdx = idx
                    break
                end
            end
            if chosenIdx then
                if bot:IsFacingLocation(tLoc, 9.0) then
                    bot:Action_UseAbility(razes[chosenIdx])
                    return true
                elseif bot.Action_MoveDirectly then
                    local dx, dy = tLoc.x - bLoc.x, tLoc.y - bLoc.y
                    local len = math.sqrt(dx * dx + dy * dy)
                    if len > 1 then
                        bot:Action_MoveDirectly(Vector(bLoc.x + dx / len * 75, bLoc.y + dy / len * 75, bLoc.z or 128))
                        return true
                    end
                end
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 14. LESHRAC: Eul's -> Frame-1 Split Earth -> Diabolic Edict + Pulse Nova + Shiva's
--------------------------------------------------------------------------------
overrides["npc_dota_hero_leshrac"] = function(bot, enemies, fight)
    local split = bot:GetAbilityByName("leshrac_split_earth")
    local edict = bot:GetAbilityByName("leshrac_diabolic_edict")
    local euls  = findEuls(bot)
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()

    if split and split:IsFullyCastable() then
        local cr = split:GetCastRange() or 650
        for i = 1, #enemies do
            local e = enemies[i]
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 0.70)
            if castNow and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= cr then
                local steps = { { split, "location", wakeLoc } }
                if edict and edict:IsFullyCastable() then table.insert(steps, { edict, "no_target" }) end
                CC.RegisterDisable(bot, e, "stun", 2.0, 0.70)
                return execSteps(bot, steps)
            end
        end
        local init = CC.GetActiveTeamInitiation(team, bLoc, cr)
        if init then
            bot:Action_UseAbilityOnLocation(split, init.loc)
            return true
        end
    end

    if euls and split and split:IsFullyCastable() and isInFight(bot) then
        local target = TB.SelectBestTarget(bot, 575)
        if U.IsValidEnemy(target) and not target:IsMagicImmune()
            and not U.IsHardDisabled(target)
            and not CC.IsProtectedAllyComboTarget(team, target) then
            bot:Action_UseAbilityOnEntity(euls, target)
            CC.RegisterDisable(bot, target, "banish", 2.5, 0.05)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 15. PUCK: Phase Shift Projectile Dodge + Blink -> Waning Rift -> Dream Coil -> Shiva's
--------------------------------------------------------------------------------
overrides["npc_dota_hero_puck"] = function(bot, enemies, fight)
    local phase = bot:GetAbilityByName("puck_phase_shift")
    local rift  = bot:GetAbilityByName("puck_waning_rift")
    local coil  = bot:GetAbilityByName("puck_dream_coil")
    local blink = findBlink(bot)

    -- Frame-perfect Phase Shift against incoming spell projectiles!
    if phase and phase:IsFullyCastable() then
        local dmg, proj = U.GetIncomingProjectileDanger(bot)
        if (proj and not proj.is_attack and U.Dist2D(bot:GetLocation(), proj.location) < 280)
            or (dmg > bot:GetHealth() * 0.40) then
            bot:Action_UseAbility(phase)
            return true
        end
    end

    if coil and coil:IsFullyCastable() then
        local cloc, cnt, caught = findHeroCluster(bot, enemies, blink and 1250 or 750, 380)
        if cnt >= 2 and (fight.allyCount >= 2 or cnt >= 3) then
            local steps = {}
            if blink and U.Dist2D(bot:GetLocation(), cloc) > 550 then
                table.insert(steps, { blink, "location", cloc })
            end
            if rift and rift:IsFullyCastable() then
                table.insert(steps, { rift, "location", cloc })
            end
            table.insert(steps, { coil, "location", cloc })
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva then table.insert(steps, { shiva, "no_target" }) end
            CC.RegisterTeamInitiation(bot, "dream_coil", cloc, 420, 4.0, caught)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 16. LION: Blink -> Instant Hex -> Chain Earth Spike -> Exact Finger Execute!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_lion"] = function(bot, enemies, fight)
    local spike  = bot:GetAbilityByName("lion_impale")
    local hex    = bot:GetAbilityByName("lion_voodoo")
    local finger = bot:GetAbilityByName("lion_finger_of_death")
    local blink  = findBlink(bot)

    -- 1. Instant Hex (with zero-overlap chain-stun discipline!)
    if hex and hex:IsFullyCastable() then
        local cr = hex:GetCastRange() or 575
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsMagicImmune() then
                local dist = GetUnitToUnitDistance(bot, e)
                if CC.ShouldLayerHardDisable(bot, e, 0.05, 0) then
                    if dist <= cr then
                        bot:Action_UseAbilityOnEntity(hex, e)
                        CC.RegisterDisable(bot, e, "hex", 2.8, 0.05)
                        return true
                    elseif blink and isInFight(bot) and fight.ratio >= 1.15 and dist <= 1150 then
                        local steps = {
                            { blink, "location", U.PointTowards(e:GetLocation(), bot:GetLocation(), 350) },
                            { hex, "entity", e },
                        }
                        CC.RegisterDisable(bot, e, "hex", 2.8, 0.10)
                        return execSteps(bot, steps)
                    end
                end
            end
        end
    end

    -- 2. Chain Earth Spike ONLY when Hex/stun is about to expire (or multi-hero line!)
    if spike and spike:IsFullyCastable() and #enemies >= 1 then
        local cr = spike:GetCastRange() or 650
        local t = TB.SelectBestTarget(bot, cr)
        if U.IsValidEnemy(t) and not t:IsMagicImmune() then
            local travel = GetUnitToUnitDistance(bot, t) / 1600.0
            if CC.ShouldLayerHardDisable(bot, t, 0.30, travel) then
                bot:Action_UseAbilityOnLocation(spike, t:GetExtrapolatedLocation(0.30 + travel))
                CC.RegisterDisable(bot, t, "stun", 2.0, 0.30 + travel)
                return true
            end
        end
    end

    -- 3. Exact Finger of Death Execute
    if finger and finger:IsFullyCastable() then
        local cr = finger:GetCastRange() or 900
        local dmg = finger:GetSpecialValueInt("damage") or 600
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) and not e:IsMagicImmune()
                and not U.IsInvulnerableOrProtected(e) and GetUnitToUnitDistance(bot, e) <= cr then
                local actual = e:GetActualIncomingDamage(dmg, DAMAGE_TYPE_MAGICAL)
                if e:GetHealth() <= actual * 1.15 then
                    bot:Action_UseAbilityOnEntity(finger, e)
                    return true
                end
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 17. SHADOW SHAMAN: Blink -> Instant Hex -> Serpent Ward Trap -> Glimmer + Chain Shackles!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_shadow_shaman"] = function(bot, enemies, fight)
    local hex     = bot:GetAbilityByName("shadow_shaman_voodoo")
    local shackle = bot:GetAbilityByName("shadow_shaman_shackles")
    local wards   = bot:GetAbilityByName("shadow_shaman_mass_serpent_ward")
    local blink   = findBlink(bot)

    local target = TB.SelectBestTarget(bot, blink and 1150 or 600)
    if not U.IsValidEnemy(target) or target:IsMagicImmune() then return false end
    local dist = GetUnitToUnitDistance(bot, target)

    if hex and hex:IsFullyCastable() and CC.ShouldLayerHardDisable(bot, target, 0.05, 0) then
        local steps = {}
        if blink and dist > 550 and isInFight(bot) and fight.ratio >= 1.05 then
            table.insert(steps, { blink, "location", U.PointTowards(target:GetLocation(), bot:GetLocation(), 320) })
        elseif dist > (hex:GetCastRange() or 550) then
            return false
        end
        table.insert(steps, { hex, "entity", target })
        if wards and wards:IsFullyCastable() and (fight.allyCount >= 2 or U.GetHealthPct(target) > 0.45) then
            table.insert(steps, { wards, "location", target:GetLocation() })
        end
        CC.RegisterDisable(bot, target, "hex", 2.6, 0.05)
        return execSteps(bot, steps)
    end

    if shackle and shackle:IsFullyCastable() and dist <= (shackle:GetCastRange() or 450)
        and CC.ShouldLayerHardDisable(bot, target, 0.30, 0) then
        local steps = {}
        local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
        if glimmer then table.insert(steps, { glimmer, "entity", bot }) end
        table.insert(steps, { shackle, "entity", target })
        CC.RegisterDisable(bot, target, "stun", 3.2, 0.30)
        CC.MarkAllyLockdown(bot, target, 3.2)
        return execSteps(bot, steps)
    end
    return false
end

--------------------------------------------------------------------------------
-- 18. SKYWRATH MAGE: Atos/Gleipnir -> Ancient Seal (Amp FIRST!) -> Concussive -> Mystic Flare!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_skywrath_mage"] = function(bot, enemies, fight)
    local bolt   = bot:GetAbilityByName("skywrath_mage_arcane_bolt")
    local shot   = bot:GetAbilityByName("skywrath_mage_concussive_shot")
    local seal   = bot:GetAbilityByName("skywrath_mage_ancient_seal")
    local flare  = bot:GetAbilityByName("skywrath_mage_mystic_flare")
    local atos   = findAtosOrGleipnir(bot)
    local bLoc   = bot:GetLocation()
    local team   = bot:GetTeam()

    if flare and flare:IsFullyCastable() and isInFight(bot) then
        -- Priority 1: Dump full combo into active Team Initiation!
        local init = CC.GetActiveTeamInitiation(team, bLoc, 1200)
        local target = TB.SelectBestTarget(bot, 1150)

        if U.IsValidEnemy(target) and not target:IsMagicImmune() and not U.IsInvulnerableOrProtected(target) then
            local canLock = U.IsDisabled(target) or target:IsRooted() or atos ~= nil or init ~= nil
            if canLock then
                local steps = {}
                if atos and not target:IsRooted() and not U.IsHardDisabled(target) then
                    if atos:GetName() == "item_gungir" then
                        table.insert(steps, { atos, "location", target:GetLocation() })
                    else
                        table.insert(steps, { atos, "entity", target })
                    end
                    CC.RegisterDisable(bot, target, "root", 2.0, 0.25)
                end
                if seal and seal:IsFullyCastable() then
                    table.insert(steps, { seal, "entity", target })
                    CC.RegisterDisable(bot, target, "silence", 4.0, 0.10)
                end
                if shot and shot:IsFullyCastable() then
                    table.insert(steps, { shot, "no_target" })
                end
                table.insert(steps, { flare, "location", init and init.loc or target:GetLocation() })
                if bolt and bolt:IsFullyCastable() then
                    table.insert(steps, { bolt, "entity", target })
                end
                return execSteps(bot, steps)
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 19. WITCH DOCTOR: Paralyzing Cask -> Maledict (BEFORE Burst!) -> Glimmer -> Death Ward!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_witch_doctor"] = function(bot, enemies, fight)
    local cask = bot:GetAbilityByName("witch_doctor_paralyzing_cask")
    local male = bot:GetAbilityByName("witch_doctor_maledict")
    local ward = bot:GetAbilityByName("witch_doctor_death_ward")
    local bLoc = bot:GetLocation()
    local team = bot:GetTeam()

    local init = CC.GetActiveTeamInitiation(team, bLoc, 900)
    local cloc, cnt, caught = findHeroCluster(bot, enemies, 650, 400)

    if init or (cnt >= 2 and isInFight(bot)) or (cnt == 1 and isInFight(bot) and ward and ward:IsFullyCastable()) then
        local targetLoc = init and init.loc or cloc
        if targetLoc then
            local steps = {}
            if cask and cask:IsFullyCastable() and caught[1] then
                table.insert(steps, { cask, "entity", caught[1] })
            end
            if male and male:IsFullyCastable() and U.Dist2D(bLoc, targetLoc) <= 600 then
                table.insert(steps, { male, "location", targetLoc })
            end
            if ward and ward:IsFullyCastable() and U.Dist2D(bLoc, targetLoc) <= 650 then
                local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
                if glimmer then table.insert(steps, { glimmer, "entity", bot }) end
                local bkb = U.FindActiveItem(bot, "item_black_king_bar")
                if bkb and cnt >= 2 then table.insert(steps, { bkb, "no_target" }) end
                table.insert(steps, { ward, "location", U.PointTowards(targetLoc, bLoc, 150) })
            end
            if #steps > 0 then
                return execSteps(bot, steps)
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 20. CRYSTAL MAIDEN: Frostbite -> Crystal Nova -> Glimmer/BKB -> Freezing Field!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_crystal_maiden"] = function(bot, enemies, fight)
    local nova  = bot:GetAbilityByName("crystal_maiden_crystal_nova")
    local frost = bot:GetAbilityByName("crystal_maiden_frostbite")
    local field = bot:GetAbilityByName("crystal_maiden_freezing_field")
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()

    if field and field:IsFullyCastable() then
        local init = CC.GetActiveTeamInitiation(team, bLoc, 700)
        local _, cnt = findHeroCluster(bot, enemies, 700, 700)
        if init or (cnt >= 2 and isInFight(bot)) then
            local steps = {}
            local bkb = U.FindActiveItem(bot, "item_black_king_bar")
            local glimmer = U.FindActiveItem(bot, "item_glimmer_cape")
            if bkb then table.insert(steps, { bkb, "no_target" })
            elseif glimmer then table.insert(steps, { glimmer, "entity", bot }) end
            table.insert(steps, { field, "no_target" })
            return execSteps(bot, steps)
        end
    end

    if frost and frost:IsFullyCastable() and #enemies >= 1 then
        local t = TB.SelectBestTarget(bot, 600)
        if U.IsValidEnemy(t) and not t:IsMagicImmune() and CC.ShouldLayerSoftDisable(bot, t, "root", 0.30) then
            local steps = { { frost, "entity", t } }
            if nova and nova:IsFullyCastable() then table.insert(steps, { nova, "location", t:GetLocation() }) end
            CC.RegisterDisable(bot, t, "root", 2.0, 0.30)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 21. JAKIRO: Eul's / Team Init -> Ice Path -> Macropyre -> Dual Breath!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_jakiro"] = function(bot, enemies, fight)
    local dual  = bot:GetAbilityByName("jakiro_dual_breath")
    local ice   = bot:GetAbilityByName("jakiro_ice_path")
    local macro = bot:GetAbilityByName("jakiro_macropyre")
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()

    if ice and ice:IsFullyCastable() then
        -- Frame-1 wake-up Ice Path (0.65s cast point + 0.50s formation = 1.15s!)
        for i = 1, #enemies do
            local e = enemies[i]
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 1.15)
            if castNow and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= 1200 then
                local steps = { { ice, "location", wakeLoc } }
                if macro and macro:IsFullyCastable() then table.insert(steps, { macro, "location", wakeLoc }) end
                if dual and dual:IsFullyCastable() then table.insert(steps, { dual, "location", wakeLoc }) end
                CC.RegisterDisable(bot, e, "stun", 2.2, 1.15)
                return execSteps(bot, steps)
            end
        end

        local init = CC.GetActiveTeamInitiation(team, bLoc, 1200)
        if init then
            local steps = { { ice, "location", init.loc } }
            if macro and macro:IsFullyCastable() then table.insert(steps, { macro, "location", init.loc }) end
            if dual and dual:IsFullyCastable() then table.insert(steps, { dual, "location", init.loc }) end
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 22. DISRUPTOR: Kinetic Field -> Static Storm on Clustered or Team-Init Enemies!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_disruptor"] = function(bot, enemies, fight)
    local field = bot:GetAbilityByName("disruptor_kinetic_field")
    local storm = bot:GetAbilityByName("disruptor_static_storm")
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()

    if storm and storm:IsFullyCastable() then
        local init = CC.GetActiveTeamInitiation(team, bLoc, 900)
        local cloc, cnt, caught = findHeroCluster(bot, enemies, 850, 420)
        local loc = init and init.loc or (cnt >= 2 and cloc or nil)
        if loc then
            local steps = {}
            if field and field:IsFullyCastable() then
                table.insert(steps, { field, "location", loc })
            end
            table.insert(steps, { storm, "location", loc })
            CC.RegisterTeamInitiation(bot, "static_storm", loc, 450, 5.0, caught)
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 23. QUEEN OF PAIN: Blink (Safe Flank) -> Shiva's -> Scream of Pain -> Sonic Wave!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_queenofpain"] = function(bot, enemies, fight)
    local scream = bot:GetAbilityByName("queenofpain_scream_of_pain")
    local sonic  = bot:GetAbilityByName("queenofpain_sonic_wave")
    local bLoc   = bot:GetLocation()
    local team   = bot:GetTeam()

    if sonic and sonic:IsFullyCastable() then
        local init = CC.GetActiveTeamInitiation(team, bLoc, 950)
        local cloc, cnt = findHeroCluster(bot, enemies, 900, 400)
        local loc = init and init.loc or (cnt >= 2 and cloc or nil)
        if loc then
            local steps = {}
            local shiva = U.FindActiveItem(bot, "item_shivas_guard")
            if shiva and U.Dist2D(bLoc, loc) < 650 then table.insert(steps, { shiva, "no_target" }) end
            if scream and scream:IsFullyCastable() and U.Dist2D(bLoc, loc) < 500 then
                table.insert(steps, { scream, "no_target" })
            end
            table.insert(steps, { sonic, "location", loc })
            return execSteps(bot, steps)
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 24. JUGGERNAUT: Blade Fury Magic Dodge / Spin-TP + Healing Ward + Isolated Omnislash
--------------------------------------------------------------------------------
overrides["npc_dota_hero_juggernaut"] = function(bot, enemies, fight)
    local spin = bot:GetAbilityByName("juggernaut_blade_fury")
    local ward = bot:GetAbilityByName("juggernaut_healing_ward")
    local omni = bot:GetAbilityByName("juggernaut_omni_slash")

    local _, proj = U.GetIncomingProjectileDanger(bot)
    if spin and spin:IsFullyCastable() then
        if (proj and not proj.is_attack)
            or (bot:GetActiveMode() == BOT_MODE_RETREAT and U.GetHealthPct(bot) < 0.45 and #enemies >= 1)
            or (U.HasDispellableDebuff(bot) and #enemies >= 1) then
            local steps = { { spin, "no_target" } }
            -- Signature Spin-TP escape ONLY when critically low, outnumbered & far from fountain!
            if bot:GetActiveMode() == BOT_MODE_RETREAT and U.GetHealthPct(bot) < 0.25 and #enemies >= 2
                and (not bot.DistanceFromFountain or bot:DistanceFromFountain() > 3000) then
                local tp = U.GetTPScroll(bot)
                if tp then table.insert(steps, { tp, "location", M.GetTeamFountain(bot:GetTeam()) }) end
            end
            return execSteps(bot, steps)
        end
    end

    if ward and ward:IsFullyCastable() and U.GetHealthPct(bot) < 0.65 then
        local safeLoc = U.PointTowards(bot:GetLocation(), M.GetTeamFountain(bot:GetTeam()), 250)
        bot:Action_UseAbilityOnLocation(ward, safeLoc)
        return true
    end

    if omni and omni:IsFullyCastable() and isInFight(bot) then
        local target = TB.SelectBestTarget(bot, 450)
        if U.IsValidEnemy(target) and not U.IsInvulnerableOrProtected(target) then
            local allEnemyCreeps = bot:GetNearbyCreeps(1100, true) or {}
            local nearCount = 0
            local tLoc = target:GetLocation()
            for ci = 1, #allEnemyCreeps do
                if U.IsValidUnit(allEnemyCreeps[ci]) and U.Dist2D(tLoc, allEnemyCreeps[ci]:GetLocation()) <= 450 then
                    nearCount = nearCount + 1
                end
            end
            if nearCount <= 2 or U.GetHealthPct(bot) < 0.40 then
                bot:Action_UseAbilityOnEntity(omni, target)
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 25. SVEN: God's Strength + BKB + Warcry -> Blink -> Storm Hammer (Registers In-Flight Stun!)
--------------------------------------------------------------------------------
overrides["npc_dota_hero_sven"] = function(bot, enemies, fight)
    local hammer = bot:GetAbilityByName("sven_storm_bolt")
    local warcry = bot:GetAbilityByName("sven_warcry")
    local gs     = bot:GetAbilityByName("sven_gods_strength")
    local blink  = findBlink(bot)

    if isInFight(bot) and #enemies >= 1 then
        local target = TB.SelectBestTarget(bot, blink and 1200 or 650)
        if U.IsValidEnemy(target) then
            local dist = GetUnitToUnitDistance(bot, target)
            if hammer and hammer:IsFullyCastable() and not target:IsMagicImmune() then
                local travel = math.min(dist, 600) / 1000.0
                if CC.ShouldLayerHardDisable(bot, target, 0.25, travel) then
                    local steps = {}
                    if gs and gs:IsFullyCastable() and fight.ratio >= 0.85 then table.insert(steps, { gs, "no_target" }) end
                    if warcry and warcry:IsFullyCastable() then table.insert(steps, { warcry, "no_target" }) end
                    local bkb = U.FindActiveItem(bot, "item_black_king_bar")
                    if bkb and #enemies >= 2 then table.insert(steps, { bkb, "no_target" }) end
                    if blink and dist > 600 and fight.ratio >= 1.0 then
                        table.insert(steps, { blink, "location", U.PointTowards(target:GetLocation(), bot:GetLocation(), 180) })
                        travel = 0.18
                    elseif dist > 620 then
                        return false
                    end
                    table.insert(steps, { hammer, "entity", target })
                    -- Register in-flight projectile stun so teammates DON'T overlap!
                    CC.RegisterDisable(bot, target, "stun", 1.8, 0.25 + travel)
                    return execSteps(bot, steps)
                end
            elseif gs and gs:IsFullyCastable() and dist <= 700 and fight.ratio >= 0.85 then
                bot:Action_UseAbility(gs)
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 26. STORM SPIRIT: Ball Lightning -> Hex/Orchid -> Chain Electric Vortex -> Remnant
--------------------------------------------------------------------------------
overrides["npc_dota_hero_storm_spirit"] = function(bot, enemies, fight)
    local rem    = bot:GetAbilityByName("storm_spirit_static_remnant")
    local vortex = bot:GetAbilityByName("storm_spirit_electric_vortex")
    local ball   = bot:GetAbilityByName("storm_spirit_ball_lightning")

    if isInFight(bot) and #enemies >= 1 and U.GetManaPct(bot) > 0.30 then
        local target = TB.SelectBestTarget(bot, 1100)
        if U.IsValidEnemy(target) and not target:IsMagicImmune() then
            local dist = GetUnitToUnitDistance(bot, target)
            if vortex and vortex:IsFullyCastable() and CC.ShouldLayerHardDisable(bot, target, 0.30, 0) then
                local steps = {}
                if ball and ball:IsFullyCastable() and dist > 350 and dist <= 1050 and fight.ratio >= 1.0 then
                    table.insert(steps, { ball, "location", U.PointTowards(target:GetLocation(), bot:GetLocation(), 150) })
                elseif dist > 360 then
                    return false
                end
                local orchid = U.FindActiveItem(bot, "item_bloodthorn") or U.FindActiveItem(bot, "item_orchid")
                if orchid and not target:IsSilenced() then table.insert(steps, { orchid, "entity", target }) end
                table.insert(steps, { vortex, "entity", target })
                if rem and rem:IsFullyCastable() then table.insert(steps, { rem, "no_target" }) end
                CC.RegisterDisable(bot, target, "stun", 2.0, 0.30)
                return execSteps(bot, steps)
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 27. ABADDON & ORACLE: Strong-Dispel Allies Hit by Bex & Bogg Madness / Hard CC!
--------------------------------------------------------------------------------
overrides["npc_dota_hero_abaddon"] = function(bot, enemies, fight)
    local shield = bot:GetAbilityByName("abaddon_aphotic_shield")
    if shield and shield:IsFullyCastable() then
        local allies = bot:GetNearbyHeroes(650, false, BOT_MODE_NONE) or {}
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and (U.IsHardDisabled(a) or a:HasModifier("modifier_bex_madness")
                or a:HasModifier("modifier_bex_mouth_of_madness") or U.HasDispellableDebuff(a)) then
                bot:Action_UseAbilityOnEntity(shield, a)
                return true
            end
        end
    end
    return false
end

overrides["npc_dota_hero_oracle"] = function(bot, enemies, fight)
    local fp = bot:GetAbilityByName("oracle_false_promise")
    if fp and fp:IsFullyCastable() then
        local allies = bot:GetNearbyHeroes(900, false, BOT_MODE_NONE) or {}
        for i = 1, #allies do
            local a = allies[i]
            if U.IsRealHero(a) and ((U.GetHealthPct(a) < 0.32 and a:WasRecentlyDamagedByAnyHero(2.0))
                or a:HasModifier("modifier_bex_madness")) then
                bot:Action_UseAbilityOnEntity(fp, a)
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 28. INVOKER: Tornado Wake-Up Layering (EMP -> Chaos Meteor -> Deafening Blast)
--------------------------------------------------------------------------------
overrides["npc_dota_hero_invoker"] = function(bot, enemies, fight)
    local emp    = bot:GetAbilityByName("invoker_emp")
    local meteor = bot:GetAbilityByName("invoker_chaos_meteor")
    local blast  = bot:GetAbilityByName("invoker_deafening_blast")
    local sun    = bot:GetAbilityByName("invoker_sun_strike")
    local bLoc   = bot:GetLocation()
    local team   = bot:GetTeam()

    -- Layer Meteor / EMP / Sun Strike on Tornado / Eul's / Team Initiation wake-ups!
    for i = 1, #enemies do
        local e = enemies[i]
        if meteor and not meteor:IsHidden() and meteor:IsFullyCastable() then
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 1.35)
            if castNow and wakeLoc and U.Dist2D(bLoc, wakeLoc) <= 750 then
                local steps = { { meteor, "location", wakeLoc } }
                if blast and not blast:IsHidden() and blast:IsFullyCastable() then
                    table.insert(steps, { blast, "location", wakeLoc })
                end
                return execSteps(bot, steps)
            end
        end
        if sun and not sun:IsHidden() and sun:IsFullyCastable() then
            local castNow, wakeLoc = CC.ShouldCastOnWakeUp(bot, e, 1.70)
            if castNow and wakeLoc then
                bot:Action_UseAbilityOnLocation(sun, wakeLoc)
                return true
            end
        end
    end

    local init = CC.GetActiveTeamInitiation(team, bLoc, 1000)
    if init then
        local steps = {}
        if emp and not emp:IsHidden() and emp:IsFullyCastable() then
            table.insert(steps, { emp, "location", init.loc })
        end
        if meteor and not meteor:IsHidden() and meteor:IsFullyCastable() and U.Dist2D(bLoc, init.loc) <= 750 then
            table.insert(steps, { meteor, "location", init.loc })
        end
        if blast and not blast:IsHidden() and blast:IsFullyCastable() then
            table.insert(steps, { blast, "location", init.loc })
        end
        if #steps > 0 then return execSteps(bot, steps) end
    end
    return false
end

--------------------------------------------------------------------------------
-- Public Dispatcher
--------------------------------------------------------------------------------
function HO.TryHeroOverride(bot, enemies, fight)
    local fn = overrides[bot:GetUnitName()]
    if fn then
        return fn(bot, enemies, fight)
    end
    return false
end

function HO.HasOverride(heroName)
    return overrides[heroName] ~= nil
end

local okSC, SC = pcall(require, GetScriptDirectory() .. "/ImmortalAI/synergy_and_counters")
if not okSC then SC = nil end

--------------------------------------------------------------------------------
-- Top-Level OpenHyperAI Hook Entrypoint
--------------------------------------------------------------------------------
function HO.Think(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return false end
    if bot:IsChanneling() or bot:IsUsingAbility() or bot:IsCastingAbility() then return false end
    if bot:IsStunned() or bot:IsHexed() or bot:IsSilenced() or bot:IsNightmared() then return false end
    local enemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
    if #enemies == 0 then return false end

    -- 1. Cross-hero reactive counter-combos & synergistic team combos first!
    if SC and SC.Think then
        local okDid, used = pcall(SC.Think, bot, enemies)
        if okDid and used then return true end
    end

    -- 2. Hero-specific multi-step ability+item combos
    local fight = U.EvaluateLocalFight(bot, 1450)
    return HO.TryHeroOverride(bot, enemies, fight)
end

return HO
