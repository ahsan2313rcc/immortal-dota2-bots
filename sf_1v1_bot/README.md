# OpenSF 1v1 — Standalone Local-Lua 1v1 Shadow Fiend Bot

A **100% standalone, zero-dependency, local-Lua** Dota 2 1v1 Shadow Fiend bot built around Valve's full-hero-takeover (`bot_nevermore.lua`) 30-Hz loop, implementing OpenAI TI7-style 1v1 SF mechanics under **standard 1v1 SF rules**.

## Standard 1v1 Rules Enforced (`bots/sf1v1/config.lua`)
- **Strict 1v1 SF Rules (`STRICT_1V1_RULES = true`, default)**:
  - **NO jungling** (never leaves mid lane)
  - **NO river/bounty runes**
  - **NO Bottle, NO Infused Raindrops, NO Soul Ring**
  - Pure mechanical 1v1 SF skill (win by **2 kills** or **destroying Mid Tier 1 tower**)
- Set `C.STRICT_1V1_RULES = false` in `bots/sf1v1/config.lua` if you want TI7 OpenAI exhibition rules (allows Bottle / Runes / Raindrops).

## Signature OpenAI-Style 1v1 SF Mechanics
1. **Level-1 Mid Creep Block** (`sf1v1/creep_block.lua`): pre-positions before `0:00`, body-blocks the leading mid melee creep along the mid-lane axis, and releases right before T1 range to pin the wave on our high-ground hill.
2. **Frame-Exact Last-Hitting, Denying & S-Key Attack Canceling** (`sf1v1/laning_micro.lua`): predicts creep HP at `attackPoint + dist / 1200` using live creep/tower incoming DPS, cancels too-early windups via `Action_ClearActions(true)`, and prioritizes Ranged Denies / CS for early Necromastery snowball.
3. **Creep-Aggro Pulling & High-Ground Abuse** (`sf1v1/laning_micro.lua`): triggers 3s-CD creep-aggro pulls whenever the wave sits on the enemy hill, sheds enemy tower aggro by A-clicking allied creeps, and safely sieges enemy Mid T1 whenever the opponent retreats or dies.
4. **Facing-First Shadowraze Mastery & Anti-Whiff / Pump-Faking** (`sf1v1/raze_and_combat.lua`): turns directly onto the velocity-predicted target (`<= 14°`) before casting Near (`200`), Medium (`450`), or Far (`700`) Raze; prioritizes **Double-Value Razes** (creep CS + hero hit), **Salve Cancels**, and **Stacking Double/Triple-Raze Lethal Bursts**; cancels mid-castpoint if the enemy steps out (0% wasted mana) and executes deliberate zoning pump-fakes.
5. **Anti-Raze & Anti-Requiem Animation Dodging** (`sf1v1/raze_and_combat.lua`): reads the enemy SF's live active ability + facing vector every `0.033s`, projects the exact `250u` Raze circle, and sidesteps cleanly out.
6. **Frame-Perfect Eul's → Requiem One-Shot Combo** (`sf1v1/raze_and_combat.lua`): Blink/Eul's → walks directly underneath the cyclone → casts `1.67s` Requiem at `<= 1.75s` remaining.
7. **Relentless 1v1 Consumable Economy, Courier & Power Treads Switching** (`sf1v1/economy.lua`): ferries Salves, Mangoes, Magic Wand, 2× Wraith Band, Power Treads, Blight Stone, Eul's, Blink, Dragon Lance, and BKB via personal courier; switches Treads (`INT` before spells, `STR` under burst, `AGI` for CS/healing); pops clutch Faerie Fire / Wand on exact lethal frames.

## How to Install & Play in Dota 2
1. Copy the contents of **`sf_1v1_bot/bots/`** into your Dota 2 local bots folder:
   - Windows: `<Steam>/steamapps/common/dota 2 beta/game/dota/scripts/vscripts/bots/`
   - Linux: `~/.local/share/Steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts/bots/`
   - macOS: `~/Library/Application Support/Steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts/bots/`
2. In Dota 2, click **Create Lobby** → Edit Settings:
   - **Game Mode**: `1v1 Solo Mid` (or `All Pick` with 1 human vs 1 bot, or 1 bot vs 1 bot)
   - **Fill Empty Slots With Bots**: Checked (or assign 1 Bot on Radiant/Dire)
   - **Bot Difficulty**: **Local Dev Script**
3. Start the match — pick Shadow Fiend and head Mid!
