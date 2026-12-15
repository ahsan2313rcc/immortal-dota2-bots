--------------------------------------------------------------------------------
-- OpenSF 1v1: Unified 30-Hz Decision Pipeline (Zero Mode Tug-of-War!)
--
-- Runs directly inside Valve's full-hero-takeover `bot_nevermore.lua` Think()
-- every ~0.033s with a clean, strict, non-conflicting priority order:
--   0. Non-blocking upkeep: Ability Leveling, Strict 1v1 Purchasing, Courier
--   1. Lethal-Death Prevention (2 kills = instant 1v1 loss!) & Safe Salve Hold
--   2. Anti-Raze / Anti-Requiem Animation & Facing Sidestep Dodge
--   3. Anti-Whiff & OpenAI Raze Pump-Fake Cancel (0% wasted mana!)
--   4. Clutch Consumables (Faerie Fire bait, Wand, Mango, BKB, Salve, Tango, Treads)
--   5. Frame-Perfect Eul's -> Requiem One-Shot Combo
--   6. OpenAI-Style Level-1 Mid Creep Block
--   7. Facing-First Shadowraze Mastery (Lethal, Double-Value CS+Hero, Stack Burst, Pump-Fake)
--   8. Frame-Exact CS/Deny + S-Key Cancel + Aggro Pull + T1 Siege + High-Ground Tether
--------------------------------------------------------------------------------

local C  = require(GetScriptDirectory() .. "/sf1v1/config")
local M  = require(GetScriptDirectory() .. "/sf1v1/math_utils")
local CB = require(GetScriptDirectory() .. "/sf1v1/creep_block")
local LM = require(GetScriptDirectory() .. "/sf1v1/laning_micro")
local RC = require(GetScriptDirectory() .. "/sf1v1/raze_and_combat")
local EC = require(GetScriptDirectory() .. "/sf1v1/economy")

local Brain = {}

function Brain.ResetForTest()
    M.ResetForTest()
    CB.ResetForTest()
    LM.ResetForTest()
    RC.ResetForTest()
    EC.ResetForTest()
end

-- Returns (actionTaken: bool, actionTag: string|nil)
function Brain.Think(bot)
    if not M.IsValid(bot) then return false, "invalid_bot" end
    if bot.IsIllusion and bot:IsIllusion() then return false, "illusion" end

    -- Step 0: Non-blocking upkeep (instant actions that never interrupt movement/casts!)
    pcall(EC.LevelUpAbilities, bot)
    pcall(EC.PurchaseThink, bot)

    local enemy = M.GetOpponentHero(bot)
    if M.IsValidEnemy(enemy) then
        M.UpdateAndGetVelocity(enemy)
    end
    pcall(EC.ManageCourier, bot, enemy)

    -- Skip action commands while stunned, hexed, cycloned, or channeling
    if (bot.IsStunned and bot:IsStunned()) or (bot.IsHexed and bot:IsHexed())
        or (bot.IsInvulnerable and bot:IsInvulnerable())
        or (bot.IsChanneling and bot:IsChanneling()) then
        return false, "disabled"
    end

    local team  = bot:GetTeam()
    local bLoc  = bot:GetLocation()
    local hpPct = M.HealthPct(bot)
    local mpPct = M.ManaPct(bot)
    local enemyCreeps = bot:GetNearbyLaneCreeps(1300, true) or {}
    local allyCreeps  = bot:GetNearbyLaneCreeps(1300, false) or {}

    -- Step 1: Respect active Healing Salve (NEVER walk into enemy Far Raze range while Salving!)
    if bot.HasModifier and bot:HasModifier("modifier_flask_healing") and hpPct < 0.88 then
        if M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) < 1060 then
            bot:Action_MoveToLocation(C.SAFE_SALVE_SPOT[team])
            return true, "protect_active_salve"
        end
    end

    -- Step 2: Anti-Raze / Anti-Requiem Animation & Facing Dodger (Top Combat Reflex!)
    local dodged, dodgeTag = RC.TryDodgeEnemyRazeOrRequiem(bot, enemy)
    if dodged then return true, dodgeTag end

    -- Step 3: Anti-Whiff & OpenAI Raze Pump-Fake Canceler (runs mid-castpoint!)
    local whiffed, whiffTag = RC.TryAntiWhiffOrPumpFakeCancel(bot, enemy, enemyCreeps)
    if whiffed then return true, whiffTag end

    -- Step 4: Clutch Survival & Tempo Items (Faerie Fire bait, Wand, Mango, BKB, Salve, Tango, Treads)
    local usedItem, itemTag = EC.UseClutchItems(bot, enemy)
    if usedItem then return true, itemTag end

    -- Step 5: Fountain Recovery / Critical <15% HP Survival (2 deaths = instant 1v1 loss!)
    if bot.HasModifier and bot:HasModifier("modifier_fountain_aura_buff") and (hpPct < 0.92 or mpPct < 0.88) then
        bot:Action_MoveToLocation(C.FOUNTAIN[team])
        return true, "fountain_heal_full"
    end
    local hasSalve = M.FindItem(bot, "item_flask", false) ~= nil
    if hpPct < 0.15 and M.IsValidEnemy(enemy) and M.UnitDist(bot, enemy) <= 1250 then
        -- Unless enemy is 1-hit lethal right in front of us, survive!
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

    -- Step 6: Frame-Perfect Eul's -> Requiem of Souls One-Shot Combo!
    local didEuls, eulsTag = RC.TryEulsRequiemCombo(bot, enemy, EC.SwitchTreads)
    if didEuls then return true, eulsTag end

    -- Step 7: OpenAI-Style Level-1 Mid Creep Block (0:00 -> high-ground hill!)
    local blocked, blockTag = CB.Execute(bot)
    if blocked then return true, blockTag end

    -- Step 8a: URGENT Lethal Kill / Salve-Cancel / Triple-Stack Shadowraze (beats CS!)
    local didUrgentRaze, urgentRazeTag = RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, EC.SwitchTreads, allyCreeps, true)
    if didUrgentRaze then return true, urgentRazeTag end

    -- Step 8b: IMMEDIATE Last-Hit, Deny & Close-Range CS Contest (ALWAYS beats pump-fakes & non-lethal harass!)
    local didCS, csTag = LM.ExecuteUrgentCSAndDeny(bot, enemy)
    if didCS then return true, csTag end

    -- Step 9: Full Shadowraze Combos, Double-Value CS+Hero Raze, Adaptive Pump-Fakes & Feast of Souls!
    local didRaze, razeTag = RC.TryShadowrazeAndFrenzy(bot, enemy, enemyCreeps, EC.SwitchTreads, allyCreeps, false)
    if didRaze then return true, razeTag end

    -- Step 10: Aggro Pull, T1 Tower Siege, Free CS-Window Harass & Forward Lane Pressure!
    local didLane, laneTag = LM.Execute(bot, enemy)
    if didLane then return true, laneTag end

    return false, "idle"
end

return Brain
