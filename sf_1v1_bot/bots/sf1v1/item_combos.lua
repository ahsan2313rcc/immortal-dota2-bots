--------------------------------------------------------------------------------
-- OpenSF Master: Deep Late-Game Item Combos & Defensive Active Reflex Engine
--   - Blink / Arcane Blink / Swift Blink -> BKB -> Multi-Hero Requiem
--   - Eul's / Wind Waker -> Walk Under -> Frame-Perfect Requiem (Arcane-aware!)
--   - Silver Edge / Shadow Blade -> Stealth Walk-In -> Break / Point-Blank Requiem
--   - Scythe of Vyse (Hex) / Abyssal Blade / Bloodthorn / Orchid Lockdown Chains
--   - Refresher Orb -> Double BKB + Double Requiem + Double Hex
--   - Defensive Wind Waker steer, Manta dispel, Satanic turn, Hurricane Pike kite!
--------------------------------------------------------------------------------

local C = require(GetScriptDirectory() .. "/sf1v1/config")
local M = require(GetScriptDirectory() .. "/sf1v1/math_utils")

local IC = {}

local BLINK_ITEMS = { "item_arcane_blink", "item_swift_blink", "item_overwhelming_blink", "item_blink" }
local EULS_ITEMS  = { "item_wind_waker", "item_cyclone" }
local INVIS_ITEMS = { "item_silver_edge", "item_invis_sword" }

local state = {
    pendingBlinkLoc     = nil,
    pendingBlinkUntil   = -99,
    pendingReqAfterBlinkUntil = -99,
    eulsTarget          = nil,
    eulsComboUntil      = -99,
    pikeTarget          = nil,
    pikeBonusUntil      = -99,
    lastRefresherAt     = -99,
}

function IC.ResetForTest()
    state = {
        pendingBlinkLoc     = nil,
        pendingBlinkUntil   = -99,
        pendingReqAfterBlinkUntil = -99,
        eulsTarget          = nil,
        eulsComboUntil      = -99,
        pikeTarget          = nil,
        pikeBonusUntil      = -99,
        lastRefresherAt     = -99,
    }
end

local function isCycloned(u)
    if not M.IsValid(u) or not u.HasModifier then return false, 0 end
    if u:HasModifier("modifier_eul_cyclone") then
        return true, M.GetModifierRemaining(u, "modifier_eul_cyclone")
    end
    if u:HasModifier("modifier_wind_waker") then
        return true, M.GetModifierRemaining(u, "modifier_wind_waker")
    end
    return false, 0
end

local function isInvisStealthed(bot)
    if not M.IsValid(bot) or not bot.HasModifier then return false end
    return bot:HasModifier("modifier_item_silver_edge_windwalk")
        or bot:HasModifier("modifier_item_invisibility_edge_windwalk")
end

--------------------------------------------------------------------------------
-- 1. DEFENSIVE ACTIVE REFLEXES (Wind Waker/Eul's Dodge, Manta Dispel,
--    Satanic Lifesteal Turn, Hurricane Pike Push-Out, Reactive BKB, Invis Escape)
--------------------------------------------------------------------------------
function IC.ExecuteDefensiveActives(bot, enemies, allies)
    if not M.IsValid(bot) then return false, nil end
    local now   = M.Now()
    local bLoc  = bot:GetLocation()
    local team  = bot:GetTeam()
    local hp    = bot:GetHealth() or 1
    local hpPct = M.HealthPct(bot)
    local primary = M.GetPrimaryEnemy(bot, enemies, 1400)

    -- If currently self-cycloned with Wind Waker -> steer toward safety!
    if bot.HasModifier and bot:HasModifier("modifier_wind_waker") then
        local safe = C.FOUNTAIN[team]
        bot:Action_MoveToLocation(M.PointTowards(bLoc, safe, 450))
        return true, "wind_waker_steer_to_safety"
    end

    local nearbyEnemies = M.CountNearbyHeroes(enemies, bLoc, 850)
    local nearbyAllies  = M.CountNearbyHeroes(allies, bLoc, 950)
    local burst, hasProj = M.EstimateIncomingBurst(bot, primary)
    local bkbActive = bot.IsMagicImmune and bot:IsMagicImmune()

    -- A. Manta Style: Instant Dispel of Silence / Root / Disarm / Vessel or lethal projectile dodge!
    local manta = M.FindReadyItem(bot, "item_manta")
    if manta and (not bkbActive) then
        if M.HasDispellableDebuff(bot) and (nearbyEnemies >= 1 or hpPct < 0.85) then
            bot:Action_UseAbility(manta)
            return true, "manta_defensive_dispel"
        elseif hasProj and burst >= hp * 0.45 then
            bot:Action_UseAbility(manta)
            return true, "manta_projectile_dodge"
        end
    end

    -- B. Satanic: Unholy Rage clutch full-HP turnaround (+ basic dispel!) when fighting below 50% HP!
    local satanic = M.FindReadyItem(bot, "item_satanic")
    if satanic and hpPct <= 0.50 and M.IsValidEnemy(primary)
        and M.UnitDist(bot, primary) <= M.GetAttackRange(bot) + 120 then
        bot:Action_UseAbility(satanic)
        return true, "satanic_unholy_rage_turn"
    end

    -- C. Hurricane Pike: Defensive push-out vs melee gap-closers (Ursa, PA, Sven, Lifestealer, Jugg, etc.)!
    local pike = M.FindReadyItem(bot, "item_hurricane_pike")
    if pike and enemies and #enemies > 0 then
        for i = 1, #enemies do
            local e = enemies[i]
            if M.IsValidEnemy(e) and not (e.IsMagicImmune and e:IsMagicImmune()) then
                local d = M.Dist2D(bLoc, e:GetLocation())
                local nm = (e.GetUnitName and e:GetUnitName()) or ""
                local isDiver = C.MELEE_DIVER_HEROES[nm] or (d <= 290 and hpPct < 0.72)
                if d <= 380 and (isDiver or (hpPct < 0.55 and nearbyEnemies >= 2)) then
                    bot:Action_UseAbilityOnEntity(pike, e)
                    state.pikeTarget = e
                    state.pikeBonusUntil = now + 4.5
                    return true, "hurricane_pike_kite_push"
                end
            end
        end
    end

    -- D. Reactive BKB: Committed multi-hero fight, heavy burst/disables, or surrounded!
    local bkb = M.FindReadyItem(bot, "item_black_king_bar")
    if bkb and (not bkbActive) and nearbyEnemies >= 1 then
        local needBkb = (nearbyEnemies >= 2 and hpPct < 0.80)
            or (burst >= hp * 0.38)
            or (M.HasDispellableDebuff(bot) and nearbyEnemies >= 1 and hpPct < 0.75)
        if needBkb then
            bot:Action_UseAbility(bkb)
            return true, "bkb_reactive_teamfight"
        end
    end

    -- E. Defensive Self-Eul's / Wind Waker: Dodge lethal burst or point-blank enemy Requiem!
    local euls, eulsName = M.FindAnyReadyItem(bot, EULS_ITEMS)
    if euls and (not bkbActive) then
        local lethalIncoming = (burst >= hp * 0.82) or (hpPct < 0.24 and nearbyEnemies >= 1 and nearbyAllies >= 1)
        if lethalIncoming then
            bot:Action_UseAbilityOnEntity(euls, bot)
            return true, (eulsName == "item_wind_waker") and "wind_waker_self_save" or "euls_self_dodge"
        end
    end

    -- F. Emergency Shadow Blade / Silver Edge escape when critically low & outnumbered!
    local invis = M.FindAnyReadyItem(bot, INVIS_ITEMS)
    if invis and (not isInvisStealthed(bot)) and hpPct < 0.28 and nearbyEnemies >= 2 and nearbyEnemies > nearbyAllies then
        bot:Action_UseAbility(invis)
        return true, "invis_emergency_escape"
    end

    return false, nil
end

--------------------------------------------------------------------------------
-- 2. OFFENSIVE LATE-GAME ITEM COMBOS ENGINE
--------------------------------------------------------------------------------
function IC.ExecuteOffensiveCombos(bot, enemies, allies, treadSwitchFn)
    if not M.IsValid(bot) or not enemies or #enemies == 0 then return false, nil end
    local now    = M.Now()
    local bLoc   = bot:GetLocation()
    local mp     = bot:GetMana() or 0
    local hpPct  = M.HealthPct(bot)
    local souls  = M.GetSouls(bot)
    local req    = M.GetReadyAbility(bot, "nevermore_requiem")
    local reqAb  = bot.GetAbilityByName and bot:GetAbilityByName("nevermore_requiem") or nil
    local blink, blinkName = M.FindAnyReadyItem(bot, BLINK_ITEMS)
    local euls, eulsName   = M.FindAnyReadyItem(bot, EULS_ITEMS)
    local bkb    = M.FindReadyItem(bot, "item_black_king_bar")
    local hex    = M.FindReadyItem(bot, "item_sheepstick")
    local abyssal = M.FindReadyItem(bot, "item_abyssal_blade")
    local silenceItem, silName = M.FindAnyReadyItem(bot, { "item_bloodthorn", "item_orchid" })
    local refresher = M.FindReadyItem(bot, "item_refresher")
    local invis, invisName = M.FindAnyReadyItem(bot, INVIS_ITEMS)
    local manta  = M.FindReadyItem(bot, "item_manta")

    local primary = M.GetPrimaryEnemy(bot, enemies, 1400)

    ----------------------------------------------------------------------------
    -- 2A. Finish Multi-Tick Pending Blink -> Requiem Sequence!
    ----------------------------------------------------------------------------
    if now < state.pendingReqAfterBlinkUntil and req then
        state.pendingReqAfterBlinkUntil = -99
        bot:Action_UseAbility(req)
        return true, "blink_bkb_requiem_unleash"
    end

    if now < state.pendingBlinkUntil and state.pendingBlinkLoc and blink and req then
        local loc = state.pendingBlinkLoc
        state.pendingBlinkLoc = nil
        state.pendingBlinkUntil = -99
        if M.Dist2D(bLoc, loc) <= 1200 then
            bot:Action_UseAbilityOnLocation(blink, loc)
            state.pendingReqAfterBlinkUntil = now + 0.65
            return true, "blink_into_requiem_pocket"
        end
    end

    ----------------------------------------------------------------------------
    -- 2B. Active Silver Edge / Shadow Blade Stealth Walk-In Execution!
    ----------------------------------------------------------------------------
    if isInvisStealthed(bot) and M.IsValidEnemy(primary) then
        local d = M.UnitDist(bot, primary)
        local pName = (primary.GetUnitName and primary:GetUnitName()) or ""
        local hasSilverEdge = M.FindItem(bot, "item_silver_edge", false) ~= nil

        -- Break passive tanks immediately on arrival!
        if hasSilverEdge and C.PASSIVE_BREAK_HEROES[pName] and d <= M.GetAttackRange(bot) + 60 then
            bot:Action_AttackUnit(primary, true)
            return true, "silver_edge_break_passive"
        end
        -- Point-blank stealth Requiem bomb!
        if req and souls >= 14 and not (primary.IsMagicImmune and primary:IsMagicImmune()) then
            if d <= 145 then
                bot:Action_UseAbility(req)
                return true, "stealth_point_blank_requiem"
            elseif d <= 750 and hpPct >= 0.45 then
                bot:Action_MoveToLocation(primary:GetLocation())
                return true, "stealth_walk_under_for_requiem"
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 2C. Frame-Perfect Eul's / Wind Waker -> Walk Under -> Requiem One-Shot!
    --     (Arcane Blink cast-point reduction aware + optional BKB in 5v5!)
    ----------------------------------------------------------------------------
    if req then
        local reqCastPt = M.GetRequiemCastPoint(bot)
        for i = 1, #enemies do
            local e = enemies[i]
            local cyc, rem = isCycloned(e)
            if cyc then
                local eLoc = e:GetLocation()
                local d = M.Dist2D(bLoc, eLoc)
                if d > 70 then
                    if blink and d > 380 and d <= 1180 and rem >= reqCastPt + 0.15 then
                        bot:Action_UseAbilityOnLocation(blink, eLoc)
                        return true, "blink_under_euls_requiem"
                    end
                    bot:Action_MoveToLocation(eLoc)
                    return true, "euls_requiem_walk_under"
                elseif rem <= reqCastPt + 0.09 then
                    -- In 5v5 with 2+ nearby enemies, pop BKB right before channeling Requiem if ready!
                    if bkb and M.CountNearbyHeroes(enemies, bLoc, 850) >= 2 and rem > reqCastPt + 0.02 then
                        bot:Action_UseAbility(bkb)
                        return true, "euls_bkb_shield_requiem"
                    end
                    bot:Action_UseAbility(req)
                    return true, "euls_requiem_frame_perfect_cast"
                else
                    bot:Action_MoveToLocation(eLoc)
                    return true, "euls_requiem_hold_timing"
                end
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 2D. Instant Hard-Lockdown Disables: Scythe of Vyse (Hex), Abyssal, Bloodthorn/Orchid!
    ----------------------------------------------------------------------------
    -- 1. Abyssal Blade: BKB-piercing stun vs magic-immune enemy carries or channeling ults!
    if abyssal then
        for i = 1, #enemies do
            local e = enemies[i]
            if M.IsValidEnemy(e) and not (e.IsStunned and e:IsStunned()) and not (e.IsInvulnerable and e:IsInvulnerable()) then
                local d = M.UnitDist(bot, e)
                local urgent = (e.IsChanneling and e:IsChanneling())
                    or (e.IsMagicImmune and e:IsMagicImmune())
                    or (e == primary and M.HealthPct(e) < 0.75)
                if d <= 200 and urgent then
                    bot:Action_UseAbilityOnEntity(abyssal, e)
                    return true, "abyssal_lockdown_stun"
                end
            end
        end
    end

    -- 2. Scythe of Vyse (Hex): Zero-cast-point instant disable (stops BKB, Blink, channels!)
    if hex then
        local hexTarget = nil
        for i = 1, #enemies do
            local e = enemies[i]
            if M.IsValidEnemy(e) and M.UnitDist(bot, e) <= 800
                and not (e.IsMagicImmune and e:IsMagicImmune())
                and not (e.IsHexed and e:IsHexed())
                and not (e.IsStunned and e:IsStunned())
                and not (e.IsInvulnerable and e:IsInvulnerable()) then
                if (e.IsChanneling and e:IsChanneling()) or e == primary then
                    hexTarget = e
                    break
                end
                if not hexTarget then hexTarget = e end
            end
        end
        if hexTarget then
            bot:Action_UseAbilityOnEntity(hex, hexTarget)
            return true, "hex_instant_lockdown"
        end
    end

    -- 3. Bloodthorn / Orchid: Instant Silence + True-Strike + 30% Amp on primary target!
    if silenceItem and M.IsValidEnemy(primary) and M.UnitDist(bot, primary) <= 900
        and not (primary.IsMagicImmune and primary:IsMagicImmune())
        and not (primary.IsSilenced and primary:IsSilenced())
        and not (primary.IsInvulnerable and primary:IsInvulnerable()) then
        bot:Action_UseAbilityOnEntity(silenceItem, primary)
        return true, (silName == "item_bloodthorn") and "bloodthorn_burst_amp" or "orchid_silence_burst"
    end

    ----------------------------------------------------------------------------
    -- 2E. Refresher Orb: Double Requiem + Double BKB + Double Hex Teamfight Reset!
    ----------------------------------------------------------------------------
    if refresher and (now - state.lastRefresherAt) >= 5.0 and mp >= 520 and hpPct >= 0.35 then
        local reqOnCd = reqAb and (reqAb.GetLevel and reqAb:GetLevel() > 0) and (not reqAb:IsFullyCastable())
        local nearbyFight = M.CountNearbyHeroes(enemies, bLoc, 950)
        local worthRefresh = reqOnCd and (nearbyFight >= 2 or (nearbyFight == 1 and M.IsValidEnemy(primary) and (primary:GetHealth() or 0) >= 650))
        if worthRefresh then
            bot:Action_UseAbility(refresher)
            state.lastRefresherAt = now
            return true, "refresher_double_requiem_reset"
        end
    end

    ----------------------------------------------------------------------------
    -- 2F. Multi-Hero Blink / Arcane Blink / Swift Blink -> BKB -> Requiem Initiation!
    ----------------------------------------------------------------------------
    if req and blink and souls >= 14 and mp >= 250 and hpPct >= 0.55 then
        local clusterLoc, clusterCnt = M.FindEnemyClusterCenter(enemies, 400, bLoc, 1180)
        local nearbyAllies = M.CountNearbyHeroes(allies, clusterLoc or bLoc, 1200)
        -- 5v5 Teamfight Bomb: 2+ enemies clustered (with allies nearby or BKB ready!)
        if clusterLoc and clusterCnt >= 2 and (bkb or (bot.IsMagicImmune and bot:IsMagicImmune()) or nearbyAllies >= 1) then
            local dC = M.Dist2D(bLoc, clusterLoc)
            if dC >= 200 and dC <= 1180 then
                if bkb and not (bot.IsMagicImmune and bot:IsMagicImmune()) then
                    bot:Action_UseAbility(bkb)
                    state.pendingBlinkLoc = clusterLoc
                    state.pendingBlinkUntil = now + 1.0
                    return true, "bkb_prep_blink_requiem_cluster"
                end
                bot:Action_UseAbilityOnLocation(blink, clusterLoc)
                state.pendingReqAfterBlinkUntil = now + 0.65
                return true, "blink_multi_hero_requiem"
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 2G. Initiate Eul's / Wind Waker -> Requiem (or Blink -> Eul's!)
    ----------------------------------------------------------------------------
    if req and euls and souls >= 12 and mp >= 320 and M.IsValidEnemy(primary)
        and not (primary.IsMagicImmune and primary:IsMagicImmune())
        and not (primary.IsInvulnerable and primary:IsInvulnerable()) then
        local d = M.UnitDist(bot, primary)
        local eLoc = primary:GetLocation()
        if d <= 575 then
            bot:Action_UseAbilityOnEntity(euls, primary)
            state.eulsTarget = primary
            state.eulsComboUntil = now + 3.0
            return true, "euls_requiem_initiate"
        elseif blink and d > 575 and d <= 1180 and hpPct >= 0.55
            and M.CountNearbyHeroes(enemies, eLoc, 700) <= M.CountNearbyHeroes(allies, eLoc, 1000) + 1 then
            bot:Action_UseAbilityOnLocation(blink, M.PointTowards(eLoc, bLoc, 150))
            return true, "blink_for_euls_requiem"
        end
    end

    ----------------------------------------------------------------------------
    -- 2H. Point-Blank Raw Requiem (enemy stunned/hexed/rooted or trapped < 220u!)
    ----------------------------------------------------------------------------
    if req and souls >= 12 and M.IsValidEnemy(primary) and not (primary.IsMagicImmune and primary:IsMagicImmune()) then
        local d = M.UnitDist(bot, primary)
        local locked = (primary.IsStunned and primary:IsStunned())
            or (primary.IsHexed and primary:IsHexed())
            or (primary.IsRooted and primary:IsRooted())
        local enemyHasEuls = primary.FindItemSlot and (primary:FindItemSlot("item_cyclone") >= 0 or primary:FindItemSlot("item_wind_waker") >= 0)
        if d <= 230 and hpPct >= 0.30 and (locked or (M.HealthPct(primary) <= 0.72 and not enemyHasEuls)) then
            bot:Action_UseAbility(req)
            return true, "point_blank_requiem"
        end
    end

    ----------------------------------------------------------------------------
    -- 2I. Silver Edge / Shadow Blade Offensive Flank Initiation!
    ----------------------------------------------------------------------------
    if invis and (not isInvisStealthed(bot)) and M.IsValidEnemy(primary) and hpPct >= 0.65 then
        local d = M.UnitDist(bot, primary)
        local pName = (primary.GetUnitName and primary:GetUnitName()) or ""
        local wantBreak = (invisName == "item_silver_edge") and C.PASSIVE_BREAK_HEROES[pName] and d <= 1100
        local wantStealthReq = req and souls >= 14 and d >= 650 and d <= 1350
            and M.CountNearbyHeroes(enemies, primary:GetLocation(), 700) <= 2
        if wantBreak or wantStealthReq then
            bot:Action_UseAbility(invis)
            return true, (invisName == "item_silver_edge") and "silver_edge_initiate" or "shadow_blade_initiate"
        end
    end

    ----------------------------------------------------------------------------
    -- 2J. Offensive Manta Style DPS Steroid + Hurricane Pike 4-Shot Follow-Up!
    ----------------------------------------------------------------------------
    if M.IsValidEnemy(state.pikeTarget) and now < state.pikeBonusUntil then
        local dP = M.UnitDist(bot, state.pikeTarget)
        if dP <= 1200 and not (state.pikeTarget.IsInvulnerable and state.pikeTarget:IsInvulnerable()) then
            bot:Action_AttackUnit(state.pikeTarget, true)
            return true, "hurricane_pike_rapid_shots"
        end
    end

    if manta and M.IsValidEnemy(primary) and M.UnitDist(bot, primary) <= M.GetAttackRange(bot) + 50 then
        local enemyDisabled = (primary.IsStunned and primary:IsStunned())
            or (primary.IsHexed and primary:IsHexed())
            or (primary.IsRooted and primary:IsRooted())
            or M.HealthPct(primary) < 0.55
        if enemyDisabled then
            bot:Action_UseAbility(manta)
            return true, "manta_offensive_dps"
        end
    end

    return false, nil
end

return IC
