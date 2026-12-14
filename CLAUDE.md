# Adaptive Siege — Tower Defense Game

Solo finals project for a computer engineering class. A 2D tower defense game made in
**Godot 4.7 (GDScript)** whose final boss, "The Amalgam", adapts to the player's strategy.
The developer is new to Godot. Explain Godot-specific concepts briefly when you use them,
and prefer simple, readable code over clever code.

## Game flow

1. `main_menu.tscn` is the startup scene (`run/main_scene` in `project.godot`). Start loads `main.tscn`.
2. `main.gd` `_ready()` resets `GameState` and `Telemetry`, so every run starts clean.
3. The player buys towers from the HUD shop and places them on grass tiles, then presses
   **Start Wave**. There are 10 hand-written waves (the `waves` array in `main.gd`), and
   enemies alternate between `TopLane` and `BottomLane`.
4. Enemy HP gets +15% every 3 waves (`GameState.enemy_hp_multiplier`). Clearing a wave pays
   `20 + 5 × wave` gold and emits `GameState.wave_completed`, which is when gold mines pay out.
5. After wave 10 the button becomes **Summon Boss**. The boss's route is chosen by
   threat-weighted A* (`threat_pathfinder.gd`); normal enemies still use the two hand-drawn lanes.
6. Win: the boss and all its minions are dead. Lose: the castle reaches 0 HP. Either way
   `GameState.game_over(won)` fires, the tree pauses, and `end_screen.gd` shows Restart / Exit.

Controls: left-click builds (with a shop button selected) or opens the tower menu on a placed
tower; right-click sells; Esc deselects the shop; **T** toggles the telemetry overlay.

## Folders

- `scenes/`: `.tscn` scene files (listed below).
- `scripts/`: one script per scene, plus data classes, autoloads and small helpers.
- `data/`: `.tres` resources holding all the stats. **Balance changes belong here, not in code.**
  - Towers (`TowerData`): `gunner`, `cannon`, `frost`, `tesla`, `goldmine`
  - Enemies (`EnemyData`): `slime`, `runner`, `armored`, `swarm`, `boss`
- `assets/`: sprites. The real ones are in `assets/assets/`, and the map tiles are in
  `assets/map1_assets/` and `assets/map_tileset.tres`. This nesting is old and every scene path
  depends on it, so don't move anything without updating all references.

## Scenes

| Scene | Root (script) | Notes |
|---|---|---|
| `main_menu.tscn` | `Control` (`main_menu.gd`) | Start / Exit; unpauses the tree on load |
| `main.tscn` | `Node2D` (`main.gd`) | Map: `Ground` and `Decor` TileMapLayers, `Portal`, `Castle`, `TopLane`/`BottomLane` (Path2D), `Ghost`, and `HUD` (CanvasLayer) containing `TowerMenu` and `EndScreen` |
| `tower.tscn` | `Node2D` (`tower.gd`) | `Sprite2D` base plus a rotating `Head` |
| `tesla_tower.tscn` | instance of `tower.tscn` (`tesla_tower.gd`) | |
| `gold_mine.tscn` | instance of `tower.tscn` (`gold_mine.gd`) | |
| `enemy.tscn` | `PathFollow2D` (`enemy.gd`) | `Sprite2D` + `HealthBar` |
| `boss.tscn` | instance of `enemy.tscn` (`boss.gd`) | Adds `StateLabel`; the exports `ability_cooldown`, `cast_time`, `force_ability` are set here |
| `projectile.tscn` | `Node2D` (`projectile.gd`) | |
| `tower_menu.tscn` | `PanelContainer` (`tower_menu.gd`) | Upgrade / sell / target-priority popup |

An **inherited scene** (an "instance" of another scene as its root) copies the parent's nodes
and can swap the script. That is how Boss reuses Enemy and how the special towers reuse Tower.

## Scripts

### Autoloads (global singletons, registered in `project.godot`)
- **GameState** (`game_state.gd`): `gold` (its setter emits `gold_changed`), `spend()`, wave
  counter, castle HP, `enemy_hp_multiplier`, the shop list `tower_types`, `selected_tower`, and
  `announce(text)` for the HUD banner. Signals: `game_over`, `gold_changed`, `wave_changed`,
  `castle_health_changed`, `announcement`, `wave_completed`.
- **Telemetry** (`telemetry.gd`): per-tower dictionaries of damage, kills, builds, upgrades,
  sells, gold spent and mine income; `leaks_by_enemy`; `total_damage()`, `dominant_tower()`,
  `investment_by_tower()` / `top_investment()` / `investment_share()` (gold in towers still
  standing), and `report()` for the T overlay. This is the data the boss adapts to. Boss decisions
  are stored twice through `record_boss_event()`: `boss_events` (Dictionaries) and `boss_log` (text).

### Data classes (`Resource` subclasses, edited in the Inspector)
- `TowerData` (`tower_data.gd`): base stats, per-level upgrade deltas, `upgrade_costs`
  (2 entries = levels 1→2→3), plus grouped fields for Frost (slow), Tesla (chain, `ignores_armor`)
  and Gold Mine (income). `scene` picks a special tower scene; if empty, `tower.tscn` is used.
- `EnemyData` (`enemy_data.gd`): HP, speed, armor, gold reward, castle damage.

### Gameplay
- `main.gd`: wave list and spawning, the boss fight, building (`_can_build` checks the
  `Ground` tile is grass/pad and the `Decor` tile is not tree/rock), selling, the placement
  ghost, and tower selection. Placed towers are stored in `occupied` (cell → tower).
- `enemy.gd`, class `Enemy`: follows its Path2D by increasing `progress`. `take_damage(amount,
  source, ignore_armor)` subtracts armor (min 1 damage), records damage/kills to Telemetry and
  pays gold on death. `apply_slow(factor, duration)`: factor 0 is a stun, followed by 2 s of
  stun immunity; `min_slow_factor` caps how slow it can get. Reaching the end calls
  `Telemetry.record_leak` and damages the castle.
- `boss.gd`, class `Boss` extends `Enemy`: see the section below.
- `tower.gd`, class `Tower`: `stats` holds the current numbers (the `TowerData` is shared by
  every tower of that type, so per-tower levels live in `stats`, built by `stats_at(level)`).
  Targeting by `Priority` (First, Last, Strongest, Weakest, Closest, Farthest), `upgrade()`,
  `sell_value()` (50% of everything spent), `disable(duration)`.
- `tesla_tower.gd`, class `TeslaTower` extends `Tower`: instant chain lightning to the nearest
  un-hit enemies within `chain_range`, ignoring armor.
- `gold_mine.gd`, class `GoldMine` extends `Tower`: never shoots; pays `stats["income"]` on
  `GameState.wave_completed`.
- `threat_pathfinder.gd` (a RefCounted helper, not a node; no `class_name`, `main.gd` preloads
  it as the constant `ThreatPathfinder`): builds an
  `AStarGrid2D` over `Ground` where only path tiles (atlas `(1, 0)`) are walkable, no diagonals.
  Each path cell's `weight_scale` is `1 + DPS of towers in range × THREAT_WEIGHT` (live
  `stats`, Tesla DPS × (1 + chain), mines skipped). A* runs from the Portal's cell to the path
  cell nearest the Castle. The result becomes a `BossRoute` Path2D (corners only, ending at the
  lanes' end point). It also logs a `"route"` event with each lane's cost and threat, announces
  the route, and draws a fading purple line. `main.gd` falls back to a random lane if it returns null.
  On this map the bottom route is 12 tiles shorter, so it wins when there are no towers.
- `projectile.gd`: homes in on its target, deals splash or single-target damage, applies slow.
- `castle.gd`: castle HP (`max_health` export, 20); emits a loss at 0. In the group `"castle"`.

### UI and helpers
- `hud.gd`: labels, builds the shop buttons from `GameState.tower_types`, banner animation,
  telemetry overlay (T).
- `tower_menu.gd`: shows current → next-level stats, cycles priority, emits `sell_requested`.
- `end_screen.gd`: uses `PROCESS_MODE_ALWAYS` so its buttons work while the game is paused.
  Builds the "How the boss adapted to you" report in `%ReportLabel` (a scrolling RichTextLabel)
  from Telemetry: strategy, what the boss did, and up to 5 "why" lines taken from `boss_events`.
- `ghost.gd`: placement preview, green when buildable and red when not, with range circle.
- `health_bar.gd` (`HealthBar`), `damage_number.gd` (`DamageNumber.spawn(...)`, a static
  helper for floating numbers).

## The adaptive boss (`scripts/boss.gd`)
- State machine: ENTERING (2 s) → ADVANCING ⇄ CASTING → PHASE_TRANSITION (1.5 s, invulnerable)
  → ENRAGED in phase 3 (1.5× speed, cooldown halved). Phases change at 66% and 33% HP. DEAD
  fades out instead of vanishing. The boss does not get the per-wave HP multiplier.
- When the cooldown ends it enters CASTING, picks the ability immediately, swells for
  `cast_time` as a warning, then uses it. The pick is the highest score; the ability used last
  has its score halved; ties go to the first in order summon, speed_burst, disable_towers, resist.
  - `summon` = 1 + 2 × Gunner damage share (+1 if mine income ≥ 200). Spawns `3 + phase`
    minions (+2 if mine income ≥ 200), each a weighted random counter-pick: Gunner → Armored,
    Cannon/Tesla → Runners, Frost → Swarm, plus whatever leaked most.
  - `speed_burst` = 1 + 3 × Frost share + 2 × Runner leak share (+1.5 while slowed). 2× speed for 3 s.
  - `disable_towers` = 1 + 0.4 × attacking towers within 160 px. Jams the `phase` nearest towers for 4 s.
  - `resist` = 1 + 4 × (top attacker's share − 0.4), never below 1; 0 while already active.
    Takes 50% damage from that tower for 6 s and shows a purple ring.
- "Share" for summon and speed_burst is whole-game damage (`Telemetry.damage_by_tower`).
  `resist` uses damage taken in this boss fight (`damage_taken`), falling back to the
  whole-game share until 30 damage has been taken.
- `force_ability` (an export on `boss.tscn`) forces one ability, for testing.
- Scores are built from "terms" (`_ability_terms`, `_summon_terms`): one number per player
  behaviour. The biggest term becomes the entry's `cause`, and `_ability_reason` / `_summon_reason`
  turn it into a "behaviour -> response" sentence. Change a weight in the terms function and the
  scoring and the report stay in step.
- Every decision is a Dictionary passed to `_record()`, with `phase`, `type` ("ability", "summon"
  or "resist"), `choice`, `cause`, `reason` and `text`. Abilities also have `scores` and `used`
  (false if a phase change cancelled the cast); summons have `count`, `greedy`, `mine_income`.
  `_record` stores it in Telemetry and prints `text` with the `[Boss]` prefix. The pathfinder adds
  one `"route"` entry (with `routes`: cost and threat per lane) when the boss spawns.

## Conventions
- **Tower and enemy name strings matter.** Telemetry keys are the display names: "Gunner",
  "Cannon", "Frost Tower", "Tesla", "Gold Mine", and enemies "Slime", "Runner", "Armored",
  "Swarm". Renaming one in its `.tres` file breaks the boss scoring and summon pool.
- Groups: towers are in `"towers"`, enemies (boss included) in `"enemies"`, the castle in `"castle"`.
  Code finds things through groups and `GameState` signals rather than node paths across scenes.
- Damage always goes through `take_damage(amount, source)` with the tower's `tower_name` as
  `source`, so Telemetry sees it. Gold always changes through `GameState.gold` / `spend()` so
  the HUD updates.
- New tower behaviour = a script that `extends Tower` plus an inherited scene, assigned via
  the `scene` field of its `TowerData`. New stats go in `TowerData` and `stats_at()`.
- Timers use `get_tree().create_timer(t, false)` (the `false` means it pauses with the game).
  Short animations use tweens.
- Section comments look like `# ---------------- combat ----------------`; inline comments
  explain *why*.
- Pixel-art filtering is nearest (`default_texture_filter=0`); the viewport is 640 px tall and
  `tower_menu.gd` assumes a 960 px wide map.

## Current balance (from `data/`)
- Starting gold 100 (`GameState.STARTING_GOLD`); castle HP 20.
- Gunner 50g · Cannon 80g (splash 48) · Frost 60g (slow 50%; level 3 reaches a stun, which the
  boss caps at a 50% slow) · Tesla 100g (chain 3, ignores armor) · Gold Mine 125g.
- Gold mine: income 30 (+20 per level), upgrades [100, 175]. It pays only when a wave is
  cleared, so the Income Interval field is unused.
- Boss: 400 HP, armor 1, speed 30, 20 castle damage.

## Known issues (found while documenting, not yet fixed)
- `tesla.tres` points its `texture` at a file inside `.godot/imported/`, which is gitignored,
  so a fresh clone may lose it. Re-assign `assets/assets/Tesla_Tower.png` in the Inspector.
- In `boss.gd`, a phase change during CASTING cancels the pending ability, but the cooldown and
  the last-ability halving still apply.
- `main.tscn`'s `WaveLabel` placeholder text says "0 / 5"; the HUD overwrites it with 10 at runtime.

## Working rules
- Don't edit anything in `.godot/` (it's a cache and is gitignored). Keep the `.gd.uid` files.
- Prefer editing scripts and `.tres` files. If you have to edit a `.tscn` by hand, keep the
  changes small and tell the developer, so they can check the scene in the Godot editor.
- After changing something, say what to test in-game (for example "set `force_ability` to
  `resist` on the boss and check that the purple ring appears").
- Commit only when asked, with clear messages.
