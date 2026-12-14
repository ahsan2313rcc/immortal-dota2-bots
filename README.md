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
   - Abandons doomed `< 25%` HP Tier 1 towers instead of chain-feeding 1v3, triggers all-hands **Auto-TP** for Tier 3 / Barracks / Ancient sieges, applies **hero-specific defense roles** (`waveclear_defender` holds deep behind T3 clearing waves to keep Backdoor Protection active; `counter_init_defender` holds an off-angle flank behind T3; `frontline_defender` anchors in front), and times Glyph cleanly.

10. **Combat Damage & Heal/Save Instance Calculator (`bots/ImmortalAI/combat_math.lua`)**
    - Calculates real physical + spell + active-item outgoing burst against enemy effective survival HP — accounting for **Magic Stick/Wand charges**, **Faerie Fire**, **Mekansm/Greaves**, **Cheese**, **Satanic**, **BKB/Aeon Disk**, and nearby **enemy save supports** (Dazzle, Oracle, Abaddon, Omniknight, Shadow Demon, Winter Wyvern, Io, Largo) BEFORE committing on any hero!
    - Calculates incoming enemy lethal burst on allies so Dazzle, Oracle, Abaddon, SD, Omni, Venge, WW, and Greaves/Mek/Glimmer/Solar Crest holders save teammates BEFORE burst kills them.

11. **Hero-Specific Macro Profiles & Item-Timing Power Spikes (`bots/ImmortalAI/hero_macro_profiles.lua`)**
    - Assigns every hero tailored `farmStyle` (`ancient_flash`, `elusive_split`, `tempo_battle`), `gankStyle` (`pickoff_hunter`, `ult_cd_playmaker`, `core_farmer`), `defendStyle`, and `roshSlayer` roles.
    - Tracks major item completions (**BKB, Blink, Battle Fury, Desolator, Orchid, Radiance, Aghs, Gleipnir, Manta, Hex, Satanic**, etc.) to open a **90-second Team Power-Spike Window** forcing fights & objectives, while holding off risky fights when a core is within **650g** of finishing a core timing item.

12. **FoW Danger Heatmap & Coordinated 3–4 Man Smoke Rally (`bots/ImmortalAI/fow_and_smoke.lua`)**
    - Strictly FoW-legal enemy last-seen tracker projects expanding gank-arrival threat rings so farming cores dodge ganks before missing enemies appear on vision.
    - 3-stage Smoke state machine (**`GATHERING` → `POP_SMOKE` → `MARCHING`**) rallies 3–4 allies in fog on item timings, ready ults, or comeback windows and marches them together onto the enemy carry or Roshan.

13. **Immortal Laning Brain (`bots/ImmortalAI/laning_brain.lua`)**
    - Priority Last-Hit (Ranged > Siege > Flagbearer > Melee) & Deny discipline (supports respect lane core CS), instant Tower Aggro shedding, FoW gank retreat, Combat-Math lethal kill-commit vs wave-safe harass (`<= 2` enemy creeps aggro) & immediate return-to-farm, melee core creep-aggro pulling, and Pos 4/5 **`:53–:55` neutral camp stacking**.

14. **Gold/XP Maximizer & Objective Translator (`bots/ImmortalAI/farming_and_objectives.lua`)**
    - Routes `ancient_flash` cores into Triangle Ancient loops + `:53` self-stacking, keeps cores FoW-safe when behind or near an item timing, and converts gold/XP/item-timing leads & won fights directly into **Roshan** (Day Bot / Night Top + early Roshan slayers), **Tormentor** (15:00+ Aghanim's Shard), **Shrines of Wisdom** (every 7:00), **Healing Lotus Pools** (every 3:00), **Towers**, and **Barracks**.

15. **Enemy Ability, Item & Cooldown Intelligence (`bots/ImmortalAI/enemy_intel.lua`)**
    - Strictly FoW-legal observation of every visible enemy hero's abilities, items, mana, cast ranges, and cooldowns — remembering exact countdown timers even after the enemy walks into Fog of War.
    - Drives **kill-window exploitation** in `combat_math.lua`, `teamfight_and_chase.lua`, `fow_and_smoke.lua`, and `laning_brain.lua` (focuses BKB-down & escape-down cores, punishes lane opponents when stuns are on CD, aborts fruitless chases against ready Blink/Time Walk/Leap, and pushes aggressively when ≥ 2 enemy teamfight ultimates are on cooldown).

16. **Matchup-Adaptive Counter Itemization (`bots/ImmortalAI/adaptive_items.lua`)**
    - Dynamically injects role-appropriate counter items based on enemy heroes and observed enemy items — **MKB** vs evasion/Butterfly, **Silver Edge** vs passives (Bristleback/Huskar/Timber/Spectre/PA/Tide), **Spirit Vessel / Skadi / Shiva's** vs regen/healers, **Nullifier** vs Ghost/Aeon/Glimmer/Force/Necro/WR, **Pipe** vs magic-heavy drafts, **Crimson Guard** vs illusions/summons, **early BKB / Linken's / Lotus / Manta** vs heavy CC/BKB-pierce/silences, **Halberd** vs right-clickers, and **Gem** vs invis — with team-wide deduplication so teammates never double-buy Pipe, Crimson, Vessel, Lotus, or Gem.

17. **Immortal Retreat, Fog/Tree Juking & Clutch Survival (`bots/ImmortalAI/survival.lua`)**
    - Replaces straight-line fountain retreats with threat-scored pathing toward healthy allies, friendly towers, and tree-line fog breaks away from flankers.
    - Combat-math + enemy-intel clutch survival: instant lethal **Cheese / Magic Wand / Faerie Fire / Satanic**, reactive **BKB** vs ready enemy disables & incoming projectiles, self-dispels (**Manta / Lotus / Greaves**), **Glimmer / Ghost Scepter / Eul's**, escape **Blink / Force Staff**, and **BKB-TP / cooldown-aware TP** out when enemy interrupts are on cooldown.

18. **Mid Rune Control, Wave Shove & Power-Rune Gank Conversion (`bots/ImmortalAI/rune_control.lua`)**
    - Mid shoves the wave at **`:42–:56`** before even-minute Water (2:00/4:00) and Power (6:00+) runes, pre-positions with split Pos 4 river coverage at **`:52–:59`**, and converts **Haste / Double Damage / Invis / Arcane / Shield** runes directly into sidelane ganks targeting enemies with open kill windows.

19. **Coordinated Late-Game Buyback & Mode Hysteresis (`bots/ImmortalAI/buyback_logic.lua`, `bots/ImmortalAI/helpers.lua`)**
    - Cores reserve buyback gold past 35:00 (or 28:00 when highground is exposed), coordinate team buybacks for Ancient defense, highground turns, and Roshan contests, and refuse 1v5 rage-buybacks.
    - `StickyDesire` mode-switch hysteresis prevents bots from stuttering between farm, push, roam, rune, and team-roam desires.

20. **Strictly Fair Play + Clear `.Immortal` Bot Branding**
    - Zero FoW cheats or unfair economy boosts; all bots appear with **`.Immortal`** names (e.g., `Yatoro.Immortal`, `Collapse.Immortal`).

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
