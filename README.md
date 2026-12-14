# ImmortalAI — Dota 2 Bot Script (Built on OpenHyperAI + Patch 7.42a Bex & Bogg + Team Combos)

**ImmortalAI** is built directly on top of the battle-tested, MIT-licensed **[OpenHyperAI](https://github.com/forest0xia/dota2bot-OpenHyperAI)** Dota 2 bot engine — guaranteeing reliable hero picking, lane assignments, movement, farming, itemization, and full 128-hero coverage out of the box — and upgrades it with:

1. **Hero #128: Bex & Bogg (`npc_dota_hero_bex`, Patch 7.42a)**
   - Full native BotLib implementation (`bots/BotLib/hero_bex.lua`) with role builds (Pos 2–5), skill/talent builds, and Bex & Bogg combos (`bex_eldritch_grasp` on frontline initiators, `bex_cosmic_horrors` AoE root, `bex_howling_mass` -> No-Target `bex_shriek` -> `bex_engorge` + `item_force_staff`, and Aghs `bex_tendril_from_beyond`).
   - Registered across `ts_libs/dota/heroes.lua`, `FunLib/aba_hero_pos_weights.lua`, `FunLib/aba_hero_roles_map.lua`, `FunLib/spell_list.lua`, `FunLib/aba_chat.lua`, and `FretBots/HeroNames.lua` (auto-excluded in Captain's Mode until Valve enables Bex in CM).
   - Proactive Abaddon (`abaddon_aphotic_shield`) & Oracle (`oracle_false_promise`) strong-dispel counters against Bex Madness.

2. **Real-Time Team Combo, Zero-Overlap Chain-Stun & Wake-Up Layering (`bots/ImmortalAI/combo_coordinator.lua`)**
   - **Zero-Overlap Chain-Stunning**: Shared per-team CC ledger tracks both active disable durations and in-flight ally stun/hex projectiles so teammates chain disables right as the previous stun expires.
   - **Banish / Cyclone Frame-1 Wake-Ups**: Times delayed spells (Lina LSA, SF Requiem, Leshrac Split Earth, Jakiro Ice Path, Invoker Meteor/Sun Strike, Bex Cosmic Horrors) to hit on the exact landing frame of Eul's, Wind Waker, Astral Imprisonment, Disruption, Tornado, Song of the Siren, and Bex Engorge.
   - **Team Wombo-Combo Sync**: Major initiators (Magnus RP, Enigma Black Hole, Tide Ravage, Axe Call, Mars Arena, Void Chrono, Earthshaker Echo, Centaur Stomp, Sand King Burrow, Puck Coil, Bex Howling Mass) broadcast their initiation epicenter so follow-up allies immediately layer AoE ultimates.
   - **Anti-Grief Protection**: Allies never Eul's/banish enemies trapped inside friendly Black Hole, Chronosphere, RP, Duel, or Fiend's Grip; Faceless Void refuses to trap melee allies inside Chronosphere.

3. **Immortal Competitive Drafting Engine (`bots/ImmortalAI/draft_engine.lua`)**
   - **Statistical + Curated Hard Counter-Picking**: Combines Dotabuff matchup data (weighted 1.35x–1.65x vs direct lane opponents), OpenHyperAI's previously-unused `HeroMatchups.IsCounter(cand, enemy)` lists, and tactical archetype counters (anti-illusion, anti-regen/heal, instant lockdown vs mobile spirits, long-range channel interrupts, and strong dispels vs Bex & Bogg).
   - **Team Synergy & Wombo-Combo Drafting**: Bidirectional synergy scoring plus curated wombo-combo pairings directly aligned with `hero_combos.lua` (Magnus+Sven/Enigma, Void+Ranged Chrono follow-up, Bex+Dive Initiators for `Eldritch Grasp`, LC+Global/Burst, Save Supports+Hyper-Carries).
   - **Lane Strength & Partner Chemistry**: Enforces Melee+Ranged sidelane balance, pairs greedy carries with strong babysitters (avoiding double-melee/double-greedy lanes), scores aggressive kill-lanes, adds sustain vs enemy poke, and protects Mid 1v1 matchups against lane dominators.
   - **Macro Completeness & Immortal Pick Order**: Balances ≥ 3 stuns, frontline initiation, tower push, damage types, and picks **Pos 5 → Pos 4 → Pos 3 → Pos 1 → Pos 2** so Carry & Mid always counter-pick last.

4. **Prior-Knowledge Warding & Dewarding Engine (`bots/ImmortalAI/ward_intel.lua`)**
   - **Enemy Inventory Ward-Drop Spy (FoW-Legal)**: Tracks visible enemy ward charges and deduces when/where an enemy support drops an Observer or Sentry so our supports immediately sweep & deward it.
   - **Compromised-Cliff Memory**: Detects when an allied Observer dies early (< 300s), marks that cliff compromised for 3 min (stops blindly re-feeding Observers), and dispatches a Sentry sweep.
   - **Habitual Enemy Cliff Sweeps & Immediate Ward Kills**: Remembers where enemy wards were previously spotted/killed, prioritizes active Day/Night Roshan river pit vision, and attacks visible enemy Observers/Sentries on sight.

5. **Immortal Movement, Dodging & Playmaking (`bots/ImmortalAI/playmaking.lua`)**
   - Frame-tight perpendicular sidestepping of incoming linear skillshots (Hook, Arrow, Spear, Meteor, etc.) and AoE danger-zone escape.
   - Tower-dive counter-gank TP reactions, Smoke of Deceit group rallies, fog-flanking intercept paths behind isolated enemies, and ranged combat kiting vs melee divers.

6. **45+ Synergistic Hero Combos & Reactive Counter-Combos (`bots/ImmortalAI/synergy_and_counters.lua`, `bots/ImmortalAI/hero_combos.lua`)**
   - **Cross-Hero Synergies**: Grimstroke Soulbind → 2-for-1 Lion/Lina/Doom/Bane/Lich/Necro ultimates; Legion Commander Duel → Skywrath/Invoker/AA/Snapfire/Zeus burst; cross-hero banish/sleep wake-ups (Kunkka Torrent+Ship, Mirana Arrow, Pudge Hook, Lina, Leshrac, Jakiro, Bex); Chrono/RP/Black Hole AoE sync.
   - **Reactive Counter-Combos**: BKB-piercing channel interrupts (Silencer, Beastmaster, Bane, Venge, Wyvern, Warlock, Axe, Pudge, Abyssal), Axe Culling Blade anti-save execute through Shallow Grave/False Promise, proactive saves (Dazzle, Oracle, Abaddon, SD Disruption, Omni, Venge Swap, WW Cold Embrace), AA anti-heal Ice Blast, Viper break, SD Purge/Nullifier buff-strip, Lotus Orb, Force Staff trap rescues, and self-dodges.

7. **Macro Strategy Brain — Playing From Advantage vs Behind (`bots/ImmortalAI/macro_strategy.lua`)**
   - Dynamically switches between **`DOMINATING`**, **`EVEN`**, **`BEHIND`**, and **`DEFEND_BASE`** using live tower score, level/networth edge, alive hero counts, and Aegis control.
   - **From Ahead**: Presses the unified rally lane after won fights while refusing to throw leads diving Tier 3 without Aegis or ≥ 2 enemy deaths.
   - **From Behind**: Suppresses reckless dark-map pushes when ≥ 3 enemies are missing, executes safe opposite-lane split-pushes when the enemy deathball shows across the map, and refuses bad open-field fights.

8. **Smart Chasing & 5v5 Teamfight Focus (`bots/ImmortalAI/teamfight_and_chase.lua`)**
   - **Anti-Overchase Brakes**: Stops chasing into enemy fountain, deep enemy towers, or fog bait when behind/outnumbered; cuts off retreat angles toward enemy fountain when a kill is secured.
   - **Shared 5v5 Focus-Fire**: Coordinates all 5 teammates onto high-value channelers and squishy backliners (Oracle, Dazzle, Sniper, Lina, Bex) while automatically skipping Shallow Graved, Borrowed Time, Blade Mail, Cold Embrace, and Aeon Disk targets.

9. **Coordinated Tower & High-Ground Defense (`bots/ImmortalAI/tower_defense.lua`)**
   - Abandons doomed `< 25%` HP Tier 1 towers instead of chain-feeding 1v3, triggers all-hands **Auto-TP** for Tier 3 / Barracks / Ancient sieges, holds **behind Tier 3 on High Ground** (never walking down the ramp), clears siege/lane creeps first to activate Backdoor Protection, and times Glyph cleanly.

10. **Strictly Fair Play + Clear `.Immortal` Bot Branding**
   - All bots appear with **`.Immortal`** names (e.g., `Yatoro.Immortal`, `Collapse.Immortal`) so you immediately know ImmortalAI is active in your lobby.

---

## 1-Click Installation (Windows / macOS / Linux)

1. Download the ZIP: https://github.com/ahsan2313rcc/immortal-dota2-bots/archive/refs/heads/main.zip
2. Extract it anywhere and run the installer for your OS:
   - **Windows**: Double-click **`install_windows.bat`**
   - **macOS**: Run `./install_mac.sh`
   - **Linux**: Run `./install_linux.sh`
   *(The installer automatically backs up any old `vscripts/bots` folder such as VUL-FT and copies `bots/` into the exact path Dota 2 expects.)*
3. Launch Dota 2 → **Play Dota → Custom Lobbies → Create → Edit**:
   - **IMPORTANT**: Do **NOT** use the quick "Play vs Bots" menu — `Local Dev Script` only appears inside **Custom Lobbies** when **Server Location** is set to **`Local Host`**!
   - **Server Location**: **`Local Host`**
   - **Fill Empty Slots With Bots**: Checked
   - **Radiant Bots / Dire Bots**: **`Local Dev Script`** *(make sure it does NOT say `VUL-FT`!)*
   - **Bot Difficulty**: **`Unfair`**
4. Start the match! Bots will auto-pick with **`.Immortal`** names.

---

## Verification

```bash
luajit tests/run_tests.lua
```

## Attribution & License

Built on top of **[forest0xia/dota2bot-OpenHyperAI](https://github.com/forest0xia/dota2bot-OpenHyperAI)** (MIT License — see `LICENSE`).
