--------------------------------------------------------------------------------
-- ImmortalAI: Coordinated Late-Game Buyback & Gold Discipline
--
-- 1. Buyback Gold Reserve (GetBuybackReserve):
--    Past 35:00 for cores (or 28:00 if highground/T3 is exposed), holds back
--    buyback gold so cores never die without buyback in game-deciding fights.
-- 2. Coordinated Buyback Execution (EvaluateBuyback / ExecuteBuyback):
--    - Always buyback to defend Ancient / Barracks / exposed T3 when fightable.
--    - Coordinate team buybacks to turn Roshan or Highground fights when
--      teammates are alive or just bought back.
--    - NEVER rage-buyback 1v5 into a lost fight outside the Ancient!
--------------------------------------------------------------------------------

local U  = require(GetScriptDirectory() .. "/ImmortalAI/helpers")
local EI = require(GetScriptDirectory() .. "/ImmortalAI/enemy_intel")

local BB = {}

local function getNow()
    if DotaTime then return DotaTime() end
    if GameTime then return GameTime() end
    return 0
end

local TEAMFIGHT_BUYBACK_HEROES = {
    npc_dota_hero_enigma = true,
    npc_dota_hero_tidehunter = true,
    npc_dota_hero_magnataur = true,
    npc_dota_hero_faceless_void = true,
    npc_dota_hero_earthshaker = true,
    npc_dota_hero_mars = true,
    npc_dota_hero_sand_king = true,
    npc_dota_hero_warlock = true,
    npc_dota_hero_silencer = true,
    npc_dota_hero_dazzle = true,
    npc_dota_hero_oracle = true,
    npc_dota_hero_bex = true,
}

-- Per-team buyback coordination log: teamLastBB[team] = { time = t, countRecent = n }
local teamLastBB = {}

function BB.ResetForTest()
    teamLastBB = {}
end

local function isHighgroundExposed(team)
    if not GetTower then return false end
    -- T3 tower IDs in Dota 2: TOP_3=2, MID_3=5, BOT_3=8; T4: BASE_1=9, BASE_2=10
    local t3Ids = { 2, 5, 8 }
    for i = 1, #t3Ids do
        local t = GetTower(team, t3Ids[i])
        if t == nil or not t:IsAlive() or (U.GetHealthPct(t) < 0.55) then
            return true
        end
    end
    local t4a = GetTower(team, 9)
    local t4b = GetTower(team, 10)
    if (t4a == nil or not t4a:IsAlive() or U.GetHealthPct(t4a) < 0.85)
        or (t4b == nil or not t4b:IsAlive() or U.GetHealthPct(t4b) < 0.85) then
        return true
    end
    return false
end

local function countAliveHeroes(team)
    local alive = 0
    if GetTeamPlayers and IsHeroAlive then
        local pids = GetTeamPlayers(team) or {}
        for i = 1, #pids do
            if IsHeroAlive(pids[i]) then alive = alive + 1 end
        end
        if #pids > 0 then return alive end
    end
    if GetUnitList then
        local list = GetUnitList(UNIT_LIST_ALLIED_HEROES) or {}
        for i = 1, #list do
            local h = list[i]
            if U.IsValidUnit(h) and U.IsRealHero(h) and h:GetTeam() == team then
                alive = alive + 1
            end
        end
    end
    return alive
end

local function countUnitsNear(listType, loc, radius, teamFilter)
    if not GetUnitList or not loc then return 0 end
    local units = GetUnitList(listType) or {}
    local n = 0
    for i = 1, #units do
        local u = units[i]
        if U.IsValidUnit(u) and U.IsRealHero(u) then
            if (not teamFilter or u:GetTeam() == teamFilter)
                and U.Dist2D(u:GetLocation(), loc) <= radius then
                n = n + 1
            end
        end
    end
    return n
end

local function getRoshanPitLoc()
    local now = getNow()
    -- Dota 2 7.33+ / 7.42a: day = bottom-right pit, night = top-left pit (5-min cycle)
    local isNight = (math.floor(math.max(0, now) / 300) % 2 == 1)
    if isNight then
        return Vector(-2950, 2350, 128)
    end
    return Vector(3050, -2350, 128)
end

--------------------------------------------------------------------------------
-- 1. Buyback Gold Reserve (called from item_purchase_generic.lua)
--------------------------------------------------------------------------------
function BB.GetBuybackReserve(bot, posRole)
    if not U.IsValidUnit(bot) or not U.IsRealHero(bot) then return 0 end
    if not bot:IsAlive() then return 0 end
    posRole = posRole or 3

    local now = getNow()
    local bbCd = bot.GetBuybackCooldown and bot:GetBuybackCooldown() or 0
    if bbCd > 15 then return 0 end

    local bbCost = bot.GetBuybackCost and bot:GetBuybackCost() or 0
    if bbCost <= 0 then return 0 end

    local team = bot:GetTeam()
    local hgExposed = isHighgroundExposed(team)
    local isCore = (posRole <= 3)

    -- Cores save buyback past 35:00, or past 28:00 if highground is already breached
    if isCore and (now >= 35 * 60 or (hgExposed and now >= 28 * 60)) then
        return bbCost + 150
    end

    -- Supports save buyback past 42:00 if highground is exposed
    if (not isCore) and hgExposed and now >= 42 * 60 then
        return bbCost + 100
    end

    return 0
end

--------------------------------------------------------------------------------
-- 2. Coordinated Buyback Decision (called from BuybackUsageComplement)
--------------------------------------------------------------------------------
function BB.EvaluateBuyback(bot, posRole)
    if not bot or bot:IsAlive() then
        return { shouldBuyback = false, reason = "alive_or_invalid" }
    end
    if bot.IsIllusion and bot:IsIllusion() then
        return { shouldBuyback = false, reason = "illusion" }
    end
    if not (bot.HasBuyback and bot:HasBuyback()) then
        return { shouldBuyback = false, reason = "cannot_afford_or_on_cd" }
    end

    local respawn = (bot.GetRespawnTime and bot:GetRespawnTime()) or 0
    if respawn < 18 then
        return { shouldBuyback = false, reason = "short_respawn" }
    end

    local now = getNow()
    local team = bot:GetTeam()
    posRole = posRole or 3
    local isCore = (posRole <= 3)
    local isBigUlt = TEAMFIGHT_BUYBACK_HEROES[bot:GetUnitName()] == true

    local ancient = GetAncient and GetAncient(team) or nil
    local ancientLoc = ancient and ancient:GetLocation() or U.GetTeamFountain(team)
    local ancientHp = ancient and U.GetHealthPct(ancient) or 1.0

    local enemiesAtBase = countUnitsNear(UNIT_LIST_ENEMY_HEROES, ancientLoc, 2600)
    local alliesAlive = countAliveHeroes(team)
    local alliesAtBase = countUnitsNear(UNIT_LIST_ALLIED_HEROES, ancientLoc, 2800, team)

    -- 1. CRITICAL BASE DEFENSE: Ancient actively threatened!
    if enemiesAtBase >= 1 and ancientHp < 0.72 and respawn >= 18 then
        return { shouldBuyback = true, reason = "defend_ancient_critical" }
    end

    -- 2. HIGHGROUND / BARRACKS DEFENSE (only if we won't just die 1v5 with no help)
    if enemiesAtBase >= 2 and respawn >= 25 then
        local recentAllyBB = teamLastBB[team] and (now - teamLastBB[team].time <= 12)
        if alliesAlive >= 2 or recentAllyBB or enemiesAtBase <= 3 or ancientHp < 0.85 then
            return { shouldBuyback = true, reason = "defend_highground_coordinated" }
        end
        -- 4-5 enemies at base while we have 0-1 allies alive & Ancient is still healthy:
        -- don't feed a pointless solo 1v5 buyback!
        return { shouldBuyback = false, reason = "no_rage_buyback_1v5" }
    end

    -- Past early game check for non-base buybacks
    if now < 26 * 60 or respawn < 35 then
        return { shouldBuyback = false, reason = "too_early_or_short_respawn" }
    end

    -- 3. ROSHAN CONTEST BUYBACK: enemy visibly at Roshan pit and allies can fight
    local roshLoc = getRoshanPitLoc()
    local enemiesAtRosh = countUnitsNear(UNIT_LIST_ENEMY_HEROES, roshLoc, 1600)
    local alliesNearRosh = countUnitsNear(UNIT_LIST_ALLIED_HEROES, roshLoc, 2400, team)
    if enemiesAtRosh >= 2 and alliesNearRosh >= 2 and (isCore or isBigUlt) then
        return { shouldBuyback = true, reason = "contest_roshan_teamfight" }
    end

    -- 4. COORDINATED TEAMFIGHT TURN (mid/late game):
    --    Allies are actively fighting >=2 enemies AND either allies are alive to fight
    --    with us OR a teammate just bought back to turn the fight!
    if (isCore or isBigUlt) and respawn >= 42 then
        local visEnemies = (GetUnitList and GetUnitList(UNIT_LIST_ENEMY_HEROES)) or {}
        local fightEnemies = 0
        local fightCenter = nil
        for i = 1, #visEnemies do
            local e = visEnemies[i]
            if U.IsValidEnemy(e) and U.IsRealHero(e) then
                local nearAllies = countUnitsNear(UNIT_LIST_ALLIED_HEROES, e:GetLocation(), 1600, team)
                if nearAllies >= 2 then
                    fightEnemies = fightEnemies + 1
                    fightCenter = fightCenter or e:GetLocation()
                end
            end
        end

        local recentAllyBB = teamLastBB[team] and (now - teamLastBB[team].time <= 10)
        -- Never 1v5 rage-buyback when everyone is dead
        if fightEnemies >= 4 and alliesAlive <= 1 and not recentAllyBB then
            return { shouldBuyback = false, reason = "no_rage_buyback_1v5" }
        end

        if fightCenter and fightEnemies >= 2 and (alliesAlive >= 2 or recentAllyBB) then
            -- Extra check: if enemy big teamfight ults are already on CD, turning with BB is HUGE!
            local ults = EI.CountEnemyTeamfightUlts(team)
            if ults.down >= 1 or recentAllyBB or alliesAlive >= 3 then
                return { shouldBuyback = true, reason = "turn_teamfight_coordinated" }
            end
        end
    end

    return { shouldBuyback = false, reason = "save_buyback" }
end

function BB.ExecuteBuyback(bot, posRole)
    local dec = BB.EvaluateBuyback(bot, posRole)
    if not dec.shouldBuyback then
        return false, dec.reason
    end

    local team = bot:GetTeam()
    local now = getNow()
    teamLastBB[team] = { time = now }

    if bot.ActionImmediate_Buyback then
        bot:ActionImmediate_Buyback()
        return true, dec.reason
    end
    return false, "no_api"
end

return BB
