# ImmortalAI — Native Dota 2 Lua Bot Script (Patch 7.42a)

**ImmortalAI** is a clean, modular, strictly fair (zero-cheat) Dota 2 bot script built from scratch for Valve's native Lua Bot Scripting API (`vscripts/bots`). It supports **all 128 Dota 2 heroes** (including **Bex & Bogg**, **Largo**, **Kez**, and **Ringmaster**) through a role-based framework, real-time team combo & chain-stun coordination, 28+ curated multi-step hero ability/item combos, and Patch 7.41–7.42a map objective macro.

---

## Core Systems & Immortal-Level Mechanics

1. **Frame-Accurate Laning (`bots/mode_laning_generic.lua`)**
   - Tracks incoming tracking projectiles (`GetIncomingTrackingProjectiles`) and melee/tower swing timers to predict exact creep HP at `attack_point + turn_time + projectile_travel_time`.
   - Prioritizes **Ranged Creeps > Siege Creeps > Melee Creeps** and denies allied creeps below 50% HP (Pos 4/5 respect their lane core's last hits while denying, harassing, and stacking).
   - **Creep Aggro Manipulation** (melee cores pull enemy melee creeps toward their ranged creep on a 3s cooldown) and **Instant Tower Aggro Shedding** (A-clicking friendly creeps under tower).
   - **Support Camp Stacking** (`:53–:55`) and linear projectile/AoE avoidance sidestepping.

2. **Full 128-Hero Pool & Balanced Drafting (`bots/data/hero_db.lua`, `bots/hero_selection.lua`, `bots/core/roles.lua`)**
   - All **128 heroes** (through Patch 7.42a **Bex & Bogg** — `npc_dota_hero_bex`) mapped to Pos 1–5 role affinities, primary attributes, build archetypes, and enemy threat tags.
   - Guarantees competitive team compositions (Pos 1–5, minimum stun/initiation coverage) across All Pick, Captain's Mode, Turbo, and 1v1 Mid.
   - Supports human player chat role overrides: type `!pos 1` through `!pos 5` during hero pick.

3. **Real-Time Team Combo, Chain-Stun & Layering Coordinator (`bots/core/combo_coordinator.lua`)**
   - **Zero-Overlap Chain-Stunning**: Shared per-team CC ledger tracks both live modifiers and in-flight ally stun/hex projectiles so teammates fire the next disable right as the previous stun ends (`<= castPoint + travel + 0.18s`).
   - **Banish / Cyclone Frame-1 Wake-Up Layering**: Tracks Eul's, Astral Imprisonment, Disruption, Tornado, Song of the Siren, and Bex Engorge durations so delayed spells (Lina LSA, SF Requiem, Leshrac Split Earth, Jakiro Ice Path, Invoker Meteor/Sun Strike, Bex Cosmic Horrors) hit on the exact landing frame.
   - **Team Wombo-Combo Synchronization**: Initiators (Magnus RP, Enigma Black Hole, Tide Ravage, Axe Call, Mars Arena, Void Chrono, Earthshaker Echo, Centaur Stomp, Sand King Burrow, Puck Coil, Bex Howling Mass / Eldritch Grasp) broadcast an initiation epicenter so follow-up allies immediately layer AoE ultimates & spells.
   - **Anti-Grief Protection**: Allies never cast Eul's/banishes on enemies locked inside friendly Black Hole, Chronosphere, RP, Duel, or Fiend's Grip; Faceless Void refuses to trap melee allies inside Chrono.

4. **28+ Curated Hero Ability+Item Combos & 128-Hero Generic Engine (`bots/heroes/hero_overrides.lua`, `bots/core/ability_engine.lua`)**
   - Full multi-step ActionQueue combos for **Bex & Bogg** (Eldritch Grasp on initiators, Cosmic Horrors wake-up, Blink -> Howling Mass -> No-Target Shriek -> Engorge + Force Staff, Tendril from Beyond), **Magnus**, **Enigma**, **Axe**, **Tidehunter**, **Earthshaker**, **Mars**, **Centaur**, **Sand King**, **Legion Commander**, **Faceless Void**, **Lina**, **Shadow Fiend**, **Leshrac**, **Puck**, **Storm Spirit**, **Queen of Pain**, **Invoker**, **Lion**, **Shadow Shaman**, **Skywrath Mage**, **Witch Doctor**, **Crystal Maiden**, **Jakiro**, **Disruptor**, **Juggernaut**, **Sven**, plus **Abaddon / Oracle** proactive Strong Dispels against Bex & Bogg Madness and hard CC.
   - Introspective generic engine covers all remaining heroes with chain-stun registration, wake-up layering, and automatic Patch 7.42a-safe ability & talent leveling (`bots/core/skill_builds.lua`).

5. **Shared Team Brain & Patch 7.41–7.42a Macro (`bots/core/team_brain.lua`, `bots/team_desires.lua`, `bots/core/map_data.lua`)**
   - Real-time per-team tactical blackboard: FoW-respecting enemy last-seen danger heatmap, coordinated **Focus-Fire Target Calling**, and local combat power ratio evaluation (`ally_power / enemy_power`).
   - **Map Objectives**: River Roshan (Day Bottom / Night Top) with tank-swapping and Pos 1/2 Aegis pickup, Tormentor (15:00+, Day Bottom / Night Top), Shrines of Wisdom (every 7:00), Lotus Pools (every 3:00), Water/Power/Bounty Runes, smart Glyph, and late-game Buybacks.

6. **Adaptive Counter-Itemization, 40+ Active Items & Courier Micro (`bots/core/item_builds.lua`, `bots/core/item_usage.lua`, `bots/core/courier_manager.lua`)**
   - Automatically counters enemy drafts: **MKB** vs evasion, **Silver Edge** vs passive tanks, **Skadi / Spirit Vessel / Shiva's** vs high-regen, **Pipe** vs heavy magic, **Orchid / Hex** vs mobile spirits, and **Dust + Sentries** on supports vs invisibility.
   - Uses Dota 2's native `GetItemComponents()` recursively so recipes never break across patches.
   - Active item engine handles clutch Stick/Wand/Faerie Fire, BKB/Manta/Lotus/Eul's projectile reactions, Blink initiation & escape, Hex/Abyssal/Orchid/Nullifier/Atos/Gleipnir, Force Staff/Hurricane Pike, Glimmer Cape, Smoke of Deceit, Dust, Bottle, and safe Courier Secret Shop automation.

---

## Installation in Dota 2 (Local Dev Script)

1. Locate your Dota 2 `vscripts` folder (Steam Library → Right-click **Dota 2** → **Manage** → **Browse local files**):
   - **Windows**: `C:\Program Files (x86)\Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts\`
   - **Linux**: `~/.steam/steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts/`
   - **macOS**: `~/Library/Application Support/Steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts/`
2. **Delete or rename** any existing `bots` folder inside `scripts/vscripts/` first (do not merge with old Workshop/VUL-FT files).
3. Copy the `bots/` folder from this repository into `scripts/vscripts/bots/` so that **`hero_selection.lua` sits directly at**:
   - `.../game/dota/scripts/vscripts/bots/hero_selection.lua` *(NOT `bots/bots/hero_selection.lua`!)*
4. Launch Dota 2 → **Play Dota → Custom Lobbies → Create → Edit**:
   - **IMPORTANT**: Do **NOT** use the quick "Play vs Bots" menu — `Local Dev Script` only appears inside **Custom Lobbies** when **Server Location** is set to **`Local Host`**!
   - **Server Location**: `Local Host`
   - **Fill Empty Slots With Bots**: Checked
   - **Radiant Bots / Dire Bots**: Select **`Local Dev Script`**
   - **Bot Difficulty**: `Unfair` *(never `None`)*
5. Start the match! Bots will appear with `Immortal.*` and `Nemesis.*` names and print `[ImmortalAI] Loaded 1.1.0-Immortal (Patch 7.42a)` to the Dota 2 console (`-console`).

---

## Running the Automated LuaJIT Test Suite

```bash
luajit tests/run_tests.lua
```
