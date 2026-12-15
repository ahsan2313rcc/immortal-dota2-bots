--------------------------------------------------------------------------------
-- OpenSF Master Brain: 30-Hz Unified 1v1 + Auto-Detected 5v5 Shadow Fiend AI
--   - 1v1 Mode: Strict standard 1v1 SF rules + Mid Uphill Ward + Late-Game Scaling
--   - 5v5 Mode: Full Warding/Dewarding, Multi-Hero Teamfights, Item Combos,
--               Gank Radar, River Runes, Roshan, Jungle Stacking & TP Defense!
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/sf1v1/config")
local M  = require(GetScriptDirectory() .. "/sf1v1/math_utils")
local CB = require(GetScriptDirectory() .. "/sf1v1/creep_block")
local LM = require(GetScriptDirectory() .. "/sf1v1/laning_micro")
local RC = require(GetScriptDirectory() .. "/sf1v1/raze_and_combat")
local EC = require(GetScriptDirectory() .. "/sf1v1/economy")
local W  = require(GetScriptDirectory() .. "/sf1v1/warding")
local IC = require(GetScriptDirectory() .. "/sf1v1/item_combos")
local MH = require(GetScriptDirectory() .. "/sf1v1/multi_hero")

local Brain = {}

function Brain.ResetForTest()
    M.ResetForTest()
    CB.ResetForTest()
    LM.ResetForTest()
    RC.ResetForTest()
    EC.ResetForTest()
    W.ResetForTest()
    IC.ResetForTest()
    MH.ResetForTest()
end

function Brain.Think(bot)
    if not M.IsValid(bot) then return false, "dead_or_invalid" end

    local team  = bot:GetTeam()
    local bLoc  = bot:GetLocation()
    local hpPct = M.HealthPct(bot)
    local mpPct = M.ManaPct(bot)

    -- Detect 1v1 vs 5v5 Multi-Hero automatically!
    local isMultiHero = M.IsMultiHeroMode(bot)
    local enemies     = M.GetAllEnemies(bot, 1600)
    local allies      = isMultiHero and M.GetAllAllies(bot, 1600) or {}
    local enemy       = M.GetPrimaryEnemy(bot, enemies, 1600) or M.GetOpponentHero(bot)

    -- Step 0: Zero-Cost Immediate Economy, Leveling, Ward Buying, Courier & Vision Tracking
    EC.LevelUpAbilities(bot)
    EC.PurchaseThink(bot, isMultiHero, enemies)
    EC.ManageCourier(bot, enemy)
    if isMultiHero then
        MH.UpdateEnemyVision(bot, enemies)
    end

    -- Wait cleanly if stunned, hexed, or channeling (except Requiem/Raze anti-whiff handled below)
    if (bot.IsStunned and bot:IsStunned()) or (bot.IsHexed and bot:IsHexed()) then
        return false, "disabled"
    end

    -- Update smooth velocity tracking on visible enemy heroes every tick
    for i = 1, #enemies do
        M.UpdateAndGetVelocity(enemies[i])
    end

    local enemyCreeps = bot.GetNearbyLaneCreeps and (bot:GetNearbyLaneCreeps(1300, true) or {}) or {}
    local allyCreeps  = bot.GetNearbyLaneCreeps and (bot:GetNearbyLaneCreeps(1300, false) or {}) or {}

    -- Step 1: Anti-Raze & Anti-Requiem Dodger (Sidestep enemy Razes; Eul's enemy Requiem!)
    local dodged, dodgeTag = RC.TryDodgeEnemyRazeOrRequiem(bot, enemy)
    if dodged then return true, dodgeTag end

    -- Step 2: Anti-Whiff & Adaptive OpenAI Raze Pump-Fake Canceler (runs mid-castpoint!)
    local whiffed, whiffTag = RC.TryAntiWhiffOrPumpFakeCancel(bot, enemy, enemyCreeps)
    if whiffed then return true, whiffTag end

    -- Step 3: Defensive Item Actives (Wind Waker steer, Manta dispel, Satanic turn, Hurricane Pike kite, BKB!)
    local defAct, defTag = IC.ExecuteDefensiveActives(bot, enemies, allies)
    if defAct then return true, defTag end

    -- Step 4: Clutch Survival & Tempo Consumables (Faerie Fire bait, Wand, Bottle, Mango, Salve, Tango, Treads)
    local usedItem, itemTag = EC.UseClutchItems(bot, enemy)
    if usedItem then return true, itemTag end

    -- Step 5: Instant Anti-Invis Dust / Combat Sentry vs Stealthed Enemies
    if isMultiHero then
        local rev, revTag = W.TryRevealInvisEnemies(bot, enemies)
        if rev then return true, revTag end
    end

    -- Step 6: Fountain Recovery, Critical <15% HP Survival & 5v5 Outnumbered Retreat
    if bot.HasModifier and bot:HasModifier("modifier_fountain_aura_buff") and (hpPct < 0.92 or mpPct < 0.88) then
        bot:Action_MoveToLocation(C.FOUNTAIN[team])
        return true, "fountain_heal_full"
    end
    local hasSalve = M.FindItem(bot, "item_flask", false) ~= nil
    if hpPct < 0.15 and M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) <= 1250 then
        local eHp = enemy:GetHealth() or 9999
        if eHp > M.EstimateAutoDamage(bot, enemy) * 1.1 then
            local escLoc = hasSalve and C.SAFE_SALVE_SPOT[team] or C.FOUNTAIN[team]
            bot:Action_MoveToLocation(escLoc)
            return true, "critical_15pct_survive_retreat"
        end
    elseif hpPct < 0.22 and (not hasSalve) and M.Dist2D(bLoc, C.FOUNTAIN[team]) > 900 then
        bot:Action_MoveToLocation(C.FOUNTAIN[team])
        return true, "low_hp_no_regen_fountain"
    end

    if isMultiHero then
        local outRet, outTag = MH.TryOutnumberedRetreat(bot, enemies, allies)
        if outRet then return true, outTag end
    end

    -- Step 7: Deep Late-Game Item Combos (Blink/Arcane/Swift->BKB->Requiem, Eul's/Wind Waker->Requiem,
    --         Silver Edge Break/Stealth Requiem, Hex, Abyssal, Bloodthorn, Refresher Double-Requiem!)
    local didCombo, comboTag = IC.ExecuteOffensiveCombos(bot, enemies, allies, EC.SwitchTreads)
    if didCombo then return true, comboTag end

    -- Step 8: OpenAI-Style Level-1 Mid Creep Block (0:00 -> high-ground hill!)
    local blocked, blockTag = CB.Execute(bot)
    if blocked then return true, blockTag end

    -- Step 9a: URGENT Lethal Kill / Salve-Cancel / Triple-Stack Shadowraze (beats CS!)
    local didUrgentRaze, urgentRazeTag = RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, EC.SwitchTreads, allyCreeps, true)
    if didUrgentRaze then return true, urgentRazeTag end

    -- Step 9b: 5v5 Active Teamfight Multi-Hero Raze, Kiting & Focus-Fire!
    if isMultiHero then
        local didTF, tfTag = MH.ExecuteTeamfight(bot, enemies, allies)
        if didTF then return true, tfTag end
    end

    -- Step 9c: IMMEDIATE Last-Hit, Deny & Close-Range CS Contest (ALWAYS beats pump-fakes & non-lethal harass!)
    local didCS, csTag = LM.ExecuteUrgentCSAndDeny(bot, enemy)
    if didCS then return true, csTag end

    -- Step 10: Proactive Observer Warding, Mid Uphill Vision & Dewarding!
    local didWard, wardTag = W.Execute(bot, enemies, isMultiHero)
    if didWard then return true, wardTag end

    -- Step 11: Full Shadowraze Combos, Double-Value CS+Hero Raze, Adaptive Pump-Fakes & Feast of Souls!
    local didRaze, razeTag = RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, EC.SwitchTreads, allyCreeps, false)
    if didRaze then return true, razeTag end

    -- Step 12: 5v5 Macro Engine (Defensive TP, Roshan, River Runes, :53 Jungle Stacking & Flash-Farming!)
    if isMultiHero then
        local didMacro, macroTag = MH.ExecuteMacro5v5(bot, enemies, allies, enemyCreeps)
        if didMacro then return true, macroTag end
    end

    -- Step 13: Aggro Pull, T1/T2 Siege, Free CS-Window Harass & Forward Lane Pressure!
    local didLane, laneTag = LM.Execute(bot, enemy)
    if didLane then return true, laneTag end

    return false, "idle"
end

return Brain
