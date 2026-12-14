--------------------------------------------------------------------------------
-- ImmortalAI: Smart Hero Chasing & 5v5 Teamfight Focus Engine
-- Upgrades OHA's mode_team_roam_generic.lua with:
--   1. Anti-Overchase / Anti-Bait Brakes (never chase past T2/T3/fountain or
--      into dark enemy fog when behind / outnumbered!)
--   2. Intercept-Angle Chasing (cuts off enemy retreat toward enemy fountain
--      when speed/gap-closer guarantees a kill!)
--   3. Shared Teamfight Focus-Fire Target Calling (all 5 allies burst the same
--      high-value squishy support/channeler/carry instead of hitting tanks!)
--   4. Smart Avoidance of Blade Mail / Shallow Grave / Borrowed Time / Aeon Disk
--   5. Role-Based Teamfight Positioning (ranged backliners kite at optimal range)
--------------------------------------------------------------------------------

local U   = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local MS  = require(GetScriptDirectory() .. "/ImmortalAI/macro_strategy")
local CM  = require(GetScriptDirectory() .. "/ImmortalAI/combat_math")
local HMP = require(GetScriptDirectory() .. "/ImmortalAI/hero_macro_profiles")
local EI  = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local TFC = {}

local teamFocus = {} -- [team] = { target = unit, score = n, loc = Vector, updatedAt = t }

local HIGH_VALUE_BACKLINE = {
    npc_dota_hero_oracle = 55,
    npc_dota_hero_dazzle = 55,
    npc_dota_hero_wisp = 55,
    npc_dota_hero_shadow_demon = 45,
    npc_dota_hero_sniper = 52,
    npc_dota_hero_drow_ranger = 48,
    npc_dota_hero_lina = 46,
    npc_dota_hero_skywrath_mage = 48,
    npc_dota_hero_witch_doctor = 50,
    npc_dota_hero_enigma = 52,
    npc_dota_hero_crystal_maiden = 44,
    npc_dota_hero_lion = 44,
    npc_dota_hero_shadow_shaman = 44,
    npc_dota_hero_warlock = 44,
    npc_dota_hero_bex = 50,
    npc_dota_hero_zuus = 46,
    npc_dota_hero_tinker = 50,
    npc_dota_hero_pugna = 44,
    npc_dota_hero_silencer = 44,
    npc_dota_hero_largo = 44,
}

local LOW_PRIORITY_TANKS = {
    npc_dota_hero_bristleback = -45,
    npc_dota_hero_centaur = -35,
    npc_dota_hero_tidehunter = -35,
    npc_dota_hero_pudge = -30,
    npc_dota_hero_abyssal_underlord = -32,
    npc_dota_hero_shredder = -32,
    npc_dota_hero_primal_beast = -30,
    npc_dota_hero_dragon_knight = -28,
    npc_dota_hero_axe = -28,
}

local function getNow()
    if GameTime then return GameTime() end
    if DotaTime then return DotaTime() end
    return 0
end

local function isDangerousToHit(bot, target)
    if not U.IsValidEnemy(target) then return true end
    -- Axe can Culling Blade through Shallow Grave; everyone else should ignore Graved targets!
    if target:HasModifier("modifier_dazzle_shallow_grave") and bot:GetUnitName() ~= "npc_dota_hero_axe" then
        return true
    end
    if target:HasModifier("modifier_abaddon_borrowed_time")
        or target:HasModifier("modifier_oracle_false_promise_timer")
        or target:HasModifier("modifier_winter_wyvern_cold_embrace")
        or target:HasModifier("modifier_item_aeon_disk_buff")
        or target:HasModifier("modifier_troll_warlord_battle_trance")
        or target:IsInvulnerable() then
        return true
    end
    -- Don't suicide into Blade Mail reflect when we're not high HP / BKB!
    if target:HasModifier("modifier_item_blade_mail_reflect")
        and not bot:IsMagicImmune() and U.GetHealthPct(bot) < 0.72 then
        return true
    end
    return false
end

local function hasBlinkOrGapCloser(bot)
    if U.FindActiveItem(bot, "item_blink")
        or U.FindActiveItem(bot, "item_overwhelming_blink")
        or U.FindActiveItem(bot, "item_swift_blink")
        or U.FindActiveItem(bot, "item_arcane_blink")
        or U.FindActiveItem(bot, "item_force_staff") then
        return true
    end
    return false
end

local function isUnderEnemyTower(bot, loc)
    if not U.IsValidUnit(bot) or not loc then return false end
    local towers = bot:GetNearbyTowers(1300, true) or {}
    for i = 1, #towers do
        if U.IsValidUnit(towers[i]) and U.Dist2D(loc, towers[i]:GetLocation()) <= 860 then
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 1. Smart Hero Chasing Evaluation (When to Commit & Cut Off vs When to Stop!)
-- Returns: { action = "chase"|"abort"|"none", target = unit, moveLoc = Vector, desire = number, reason = string }
--------------------------------------------------------------------------------
function TFC.EvaluateChase(bot, target)
    if not U.IsValidUnit(bot) or not U.IsValidEnemy(target) or not U.IsRealHero(target) then
        return { action = "none", desire = 0, reason = "no_target" }
    end

    local team = bot:GetTeam()
    local enemyTeam = (team == TEAM_RADIANT) and TEAM_DIRE or TEAM_RADIANT
    local enemyFountain = U.GetTeamFountain(enemyTeam)
    local bLoc = bot:GetLocation()
    local tLoc = target:GetLocation()
    local dist = U.Dist2D(bLoc, tLoc)
    local myHp = U.GetHealthPct(bot)
    local tHp  = U.GetHealthPct(target)
    local tAbsHp = target:GetHealth() or 1000
    local st = MS.GetState(team)

    -- HARD BRAKE 1: Never chase into enemy fountain!
    if U.Dist2D(tLoc, enemyFountain) <= 1550 then
        return { action = "abort", desire = 0, reason = "near_enemy_fountain" }
    end

    -- HARD BRAKE 2: Never chase protected / unkillable hero!
    if isDangerousToHit(bot, target) then
        return { action = "abort", desire = 0, reason = "target_protected" }
    end

    -- Count local allies & enemies
    local nearAllies  = bot:GetNearbyHeroes(1350, false, BOT_MODE_NONE) or {}
    local nearEnemies = bot:GetNearbyHeroes(1350, true, BOT_MODE_NONE) or {}
    local allyCount   = math.max(1, #nearAllies)
    local enemyCount  = math.max(1, #nearEnemies)

    -- HARD BRAKE 3: Anti-Dive Under Enemy Tower (unless guaranteed 1-hit kill & healthy!)
    if isUnderEnemyTower(bot, tLoc) then
        local guaranteedOneHit = (tAbsHp <= 240 and dist <= (bot:GetAttackRange() or 150) + 220 and myHp >= 0.55)
        if not guaranteedOneHit and allyCount <= enemyCount then
            return { action = "abort", desire = 0, reason = "enemy_tower_dive_trap" }
        end
    end

    -- HARD BRAKE 4: Anti-Bait When Behind / Enemies Missing in Fog!
    local deepInEnemyHalf = (team == TEAM_RADIANT and (tLoc.x + tLoc.y) > 1200)
        or (team == TEAM_DIRE and (tLoc.x + tLoc.y) < -1200)
    if deepInEnemyHalf and st.missingAliveEnemies >= 3 and allyCount <= 2 then
        if st.posture == "BEHIND" or st.posture == "DEFEND_BASE" or tHp > 0.25 then
            return { action = "abort", desire = 0, reason = "fog_bait_when_behind" }
        end
    end

    -- HARD BRAKE 5: Outnumbered or Low HP!
    if myHp < 0.28 and tAbsHp > 260 then
        return { action = "abort", desire = 0, reason = "bot_too_low_hp" }
    end
    if enemyCount >= allyCount + 2 and st.posture ~= "DOMINATING" then
        return { action = "abort", desire = 0, reason = "outnumbered" }
    end

    -- Speed / Reach Feasibility Check: don't pointlessly chase a faster hero 900u away!
    local myMS = (bot.GetCurrentMovementSpeed and bot:GetCurrentMovementSpeed()) or 320
    local tMS  = (target.GetCurrentMovementSpeed and target:GetCurrentMovementSpeed()) or 320
    local atkRange = bot:GetAttackRange() or 150
    local hasGap = hasBlinkOrGapCloser(bot)

    if dist > (atkRange + 420) and (tMS > myMS + 25) and not hasGap and not U.IsDisabled(target) then
        return { action = "abort", desire = 0, reason = "target_too_fast" }
    end
    if dist > 1350 and not hasGap then
        return { action = "abort", desire = 0, reason = "target_too_far" }
    end

    -- COMBAT DAMAGE / HEAL INSTANCE CHECK: calculate real burst vs Wand/Faerie/Mek/Save Supports!
    local commit = CM.EvaluateKillCommit(bot, target, nearAllies, nearEnemies, 4.5)
    local timing = HMP.UpdateAndGetTimingState(bot)
    local eProf  = EI.GetEnemyProfile(target, team)
    local kw     = EI.IsKillWindowOpen(target, team)

    -- Enemy Cooldown Check: don't pointlessly chase an elusive hero whose Blink/Time Walk/Leap is READY!
    if eProf.known and eProf.hasEscapeReady and not U.IsDisabled(target)
        and not commit.isLethal and dist > atkRange + 280 and not hasGap then
        return { action = "abort", desire = 0, reason = "enemy_escape_ready" }
    end

    -- Abort bad chases ONLY when target has real heal/save threat OR >35% HP and we lack lethal damage!
    if not commit.shouldCommit and commit.killRatio < 0.62 and (commit.saveThreat or tHp > 0.35)
        and dist > atkRange + 260 and allyCount <= enemyCount then
        return { action = "abort", desire = 0, reason = "insufficient_damage_vs_heals_" .. commit.reason }
    end
    -- Near-timing hold: don't chase low-probability kills when within 650g of finishing BKB/Blink!
    if timing.holdForTiming and not commit.isLethal and tHp > 0.30 and dist > atkRange + 300 and st.posture ~= "DOMINATING" then
        return { action = "abort", desire = 0, reason = "hold_for_item_timing" }
    end

    -- COMMIT TO CHASE: Cut off the enemy's retreat angle toward enemy fountain!
    local cutOffLoc = U.PointTowards(tLoc, enemyFountain, math.min(260, dist * 0.35))
    local desire = 0.72 + (1.0 - tHp) * 0.20
    if commit.isLethal then desire = desire + 0.06 end
    if kw and kw.open then desire = desire + 0.06 end
    if st.posture == "DOMINATING" or timing.teamSpikeActive then desire = desire + 0.05 end
    if U.IsDisabled(target) then desire = desire + 0.06 end

    return {
        action  = "chase",
        target  = target,
        moveLoc = cutOffLoc,
        desire  = math.min(0.94, desire),
        reason  = commit.isLethal and "kill_secured_intercept" or "pressure_intercept",
        math    = commit,
    }
end

--------------------------------------------------------------------------------
-- 2. Shared 5v5 Teamfight Focus-Fire Target Calling & Role Spacing
--------------------------------------------------------------------------------
function TFC.SelectTeamfightFocus(bot, enemies, allies)
    if not U.IsValidUnit(bot) or not enemies or #enemies == 0 then return nil, 0 end
    local team = bot:GetTeam()
    local bLoc = bot:GetLocation()
    local now  = getNow()
    local prev = teamFocus[team]
    local prevValid = prev and (now - prev.updatedAt) < 2.2
        and U.IsValidEnemy(prev.target) and not isDangerousToHit(bot, prev.target)

    local bestTarget, bestScore = nil, -9999

    for i = 1, #enemies do
        local e = enemies[i]
        if U.IsValidEnemy(e) and U.IsRealHero(e) then
            if isDangerousToHit(bot, e) then
                -- Skip Shallow Graved / Borrowed Time / Blade Mail / Aeon Disk targets!
            else
                local name = e:GetUnitName() or ""
                local dist = U.Dist2D(bLoc, e:GetLocation())
                local hpPct = U.GetHealthPct(e)
                local score = 100

                -- 1. Priority channelers (Black Hole, Death Ward, Freezing Field, Bex Shriek)
                if U.IsChannelingPrioritySpell(e) then
                    score = score + 110
                end

                -- 2. Backline save supports & glass cannons (Oracle, Dazzle, Sniper, Lina, Bex)
                score = score + (HIGH_VALUE_BACKLINE[name] or 0)
                score = score + (LOW_PRIORITY_TANKS[name] or 0)

                -- 3. Combat-Math Killability & Enemy Heal/Save Instance Awareness!
                local commit = CM.EvaluateKillCommit(bot, e, allies, enemies, 2.8)
                if commit.isLethal then
                    score = score + 48 -- Guaranteed burst kill!
                elseif commit.saveThreat and commit.saveSupport and commit.saveSupport ~= e then
                    score = score - 22 -- Nearby Dazzle/Oracle can save this hero -> prioritize killing the save support!
                end

                -- 3b. Enemy Ability & Cooldown Awareness (enemy_intel):
                --     Punish cores with BKB/escape on CD; burst key ult holders before they cast!
                local eProf = EI.GetEnemyProfile(e, team)
                if eProf.known then
                    if eProf.hasBKB and not eProf.hasBKBReady then
                        score = score + 42
                    end
                    if eProf.hasAnyEscape and not eProf.hasEscapeReady then
                        score = score + 28
                    end
                    if eProf.hasTeamfightUltReady then
                        score = score + 30
                    end
                end

                -- 4. Finish low-HP targets immediately
                score = score + (1.0 - hpPct) * 85
                if (e:GetHealth() or 9999) < 380 then score = score + 50 end

                -- 5. Focus targets locked in CC / Chrono / RP / Duel / Soulbind
                if U.IsDisabled(e) then score = score + 45 end
                if e:HasModifier("modifier_grimstroke_soul_chain")
                    or e:HasModifier("modifier_legion_commander_duel")
                    or e:HasModifier("modifier_faceless_void_chronosphere_freeze") then
                    score = score + 55
                end

                -- 6. Team Focus Stickiness: coordinate all 5 bots onto the SAME enemy!
                if prevValid and prev.target == e then
                    score = score + 36
                end

                -- Distance decay (heavier for melee cores so they don't walk past 4 heroes needlessly)
                local distPenalty = ((bot:GetAttackRange() or 150) < 350) and 0.045 or 0.022
                score = score - dist * distPenalty

                if score > bestScore then
                    bestScore = score
                    bestTarget = e
                end
            end
        end
    end

    if bestTarget then
        teamFocus[team] = {
            target    = bestTarget,
            score     = bestScore,
            loc       = bestTarget:GetLocation(),
            updatedAt = now,
        }
    end
    return bestTarget, bestScore
end

-- Decides optimal teamfight action: commit focus fire, reposition backline, or disengage!
function TFC.EvaluateTeamfight(bot)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then
        return { action = "none", desire = 0 }
    end

    local enemies = bot:GetNearbyHeroes(1450, true, BOT_MODE_NONE) or {}
    if #enemies == 0 then
        return { action = "none", desire = 0 }
    end
    local allies = bot:GetNearbyHeroes(1450, false, BOT_MODE_NONE) or {}
    local st = MS.GetState(bot:GetTeam())

    -- Teamfight Commit Gate:
    -- When BEHIND, refuse bad open-field fights unless we have a numbers edge OR are near our tower/high ground!
    local nearAlliedTower = false
    local allyTowers = bot:GetNearbyTowers(1200, false) or {}
    if #allyTowers > 0 then nearAlliedTower = true end

    local allyCnt  = math.max(1, #allies)
    local enemyCnt = #enemies
    if (st.posture == "BEHIND" or st.posture == "DEFEND_BASE") and not nearAlliedTower then
        if enemyCnt >= allyCnt and enemyCnt >= 2 then
            return {
                action  = "disengage",
                desire  = 0.84,
                moveLoc = U.PointTowards(bot:GetLocation(), U.GetTeamFountain(bot:GetTeam()), 650),
                reason  = "avoid_bad_fight_when_behind",
            }
        end
    end

    -- Select coordinated Teamfight Focus Target
    local focusTarget = TFC.SelectTeamfightFocus(bot, enemies, allies)
    if not focusTarget then
        return { action = "none", desire = 0 }
    end

    -- DECISIVE OUT-OF-POSITION PUNISH: If an enemy hero is isolated or outnumbered nearby
    -- (and not safely under their own tower), jump and burst them immediately!
    local fLoc = focusTarget:GetLocation()
    if (enemyCnt == 1 or allyCnt >= enemyCnt + 1)
        and U.GetHealthPct(bot) >= 0.40
        and not isUnderEnemyTower(bot, fLoc) then
        return {
            action = "focus_attack",
            target = focusTarget,
            desire = 0.86,
            reason = "punish_enemy_out_of_position",
        }
    end

    -- If single isolated enemy under tower or low HP bot -> use Smart Chase safety check!
    if enemyCnt == 1 and U.Dist2D(bot:GetLocation(), fLoc) > (bot:GetAttackRange() or 150) + 120 then
        return TFC.EvaluateChase(bot, focusTarget)
    end

    -- Ranged backline spacing during 5v5 teamfights: maintain clean range if melee threat is on top of us!
    local atkRange = bot:GetAttackRange() or 150
    local bLoc = bot:GetLocation()
    if atkRange >= 450 and U.GetHealthPct(bot) < 0.65 then
        for i = 1, #enemies do
            local e = enemies[i]
            if U.IsValidEnemy(e) and (e:GetAttackRange() or 150) <= 300
                and U.Dist2D(bLoc, e:GetLocation()) < 310 then
                local safeSpot = U.PointTowards(bLoc, U.GetTeamFountain(bot:GetTeam()), 340)
                return {
                    action  = "reposition",
                    target  = focusTarget,
                    moveLoc = safeSpot,
                    desire  = 0.80,
                    reason  = "backline_spacing",
                }
            end
        end
    end

    return {
        action = "focus_attack",
        target = focusTarget,
        desire = (enemyCnt >= 2) and 0.84 or 0.76,
        reason = "team_focus_fire",
    }
end

function TFC.ResetForTest()
    teamFocus = {}
end

return TFC
