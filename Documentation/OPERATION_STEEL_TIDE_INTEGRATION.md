# Operation Steel Tide Integration

How the second game, **Operation Steel Tide**, joined the Game-Development-Library
(GDL), which systems were reused, extended, created or kept game-specific, which
assets were copied, and what was and was not verified.

Date: 2026-12-26. Branch: `integration/operation-steel-tide`.

## 1. Sources

| Role | Repository | Commit | License |
|---|---|---|---|
| Library | `https://github.com/mounirsrairi16-max/Game-Development-Library` | base of branch `integration/operation-steel-tide` | GPL-3.0-or-later |
| Second game | `https://github.com/AetherRadar/operation-steel-tide` | `d6a33b932e00fb9016dea407eca3f909aeaf2dcb` | MIT (code); assets carry their own licenses |

The second repository was cloned into a separate folder (`work/OST`) and was **not
modified or pushed**. All GDL changes are in the GDL repository only.

## 2. What Operation Steel Tide is (study result)

- Godot 4.6 Mono (.NET 8, C#), 176,338 lines of C# in `csharp/` (about 500 files),
  `project.godot` with a `SquadNetworkRuntime` autoload and a 41-action input map.
- Entry point: `main.tscn` → `ClientBootstrap` → `FreightTerminalWorld` (7,015-line
  composition root with many `partial` files). Everything is built in code.
- Gameplay: tactical extraction shooter (deployment zone → infiltration → disable
  relay / recover manifest → extraction), AI squadmates with orders and revives,
  loot with rarity grades, persistent operator profile (credits, reputation),
  demolition mode (MR12 with a round economy), vehicles, aircraft, Grenades,
  medical items, Chinese/English localization.
- Optional Go backend (`backend/`, go 1.26, HTTP missions/progression, 5 files),
  client keeps an offline fallback.
- Art: 499 model files (709 MB), 17 textures, 41 audio files, UI; Blender build
  scripts in `scripts/blender/`; provenance in `docs/CONTENT_PROVENANCE.md`.
- Verification of the upstream project itself (no change made):
  `dotnet build OperationSteelTide.csproj` → **0 warnings, 0 errors**;
  `godot --headless --path . -- --validate-demolition-rules` → `DEMOLITION_RULES_PASS valid=True`, exit 0
  (Godot 4.6-stable mono, .NET SDK 8.0.428).
- Not run upstream: Go backend tests (Go toolchain not installed here), other
  `--validate-*` diagnostics (each needs the 2.4 GB project imported; the import
  was done and one diagnostic run), rendering captures.

Detailed per-system notes: [`Games/OperationSteelTide/Documentation/SYSTEMS.md`](../Games/OperationSteelTide/Documentation/SYSTEMS.md).

## 3. GDL baseline before this work

Run on the clean branch before any change (Godot 4.8-stable headless):

```
godot --headless --path . --import                      exit 0
godot --headless --path . -s Tests/check_scripts.gd      ok=23 bad=0
godot --headless --fixed-fps 60 --path . -s Tests/run_tests.gd   208 passed / 0 failed
godot --headless --path . -s Tests/check_assets.gd       problems=0
python3 Tools/verify_manifest.py                         checked=278 problems=0
```

Note: a fresh clone has no GLB/PNG art (it lives in the GitHub release). Run
`python3 Tools/fetch_release_assets.py` once before the asset audit (it is the
documented step in `PUBLISH_STATUS.md`).

## 4. Decisions (A / B / C / D)

Every checked system got one decision. The machine-readable list with OST files,
GDL component, adapter, data and tests is
[`Games/OperationSteelTide/Manifest/operation_steel_tide_manifest.json`](../Games/OperationSteelTide/Manifest/operation_steel_tide_manifest.json)
(33 entries: 3 REUSE, 3 EXTEND, 5 NEW, 22 GAME_SPECIFIC).

| Decision | Meaning | Systems |
|---|---|---|
| **REUSE** | GDL system used as-is | movement profile (`GdlMoveParams` filled with tactical values), `GdlPhysics`, simple bot AI (`GdlBotBrain` + `GdlWaypointGraph`), 3D audio pool, `GdlDamageInfo`, `GdlCameraController`, `GdlProjectile`, `GdlNetMovement` (available, not wired into the C# game) |
| **EXTEND** | existing GDL system extended, old behavior kept | `GdlAudioManager` (named sound libraries), `GdlCombatant` (flat protection + durability armor model), `GdlWeaponDB` (second namespaced weapon database) |
| **NEW** | new shared system in `Shared/` (6 classes, 5 manifest entries) | `GdlMissionState`, `GdlProgression`, `GdlRoundMatch` + `GdlRoundEconomy` (demolition mode), `GdlItemInventory`, `GdlWeaponBuild` |
| **D — GAME_SPECIFIC** | stays in the OST package / upstream | tactical controller (sprint/crouch/prone/lean/stamina), tactical weapon runtime, AI (enemies, squadmates, orders, revive, navigation grid), grenades/melee/ballistics, loot runtime, medical runtime, loadout UI, ENet networking, HUD/UI/localization, animation, VFX, vehicles/aircraft, backend, diagnostics, asset pipeline |

Why the big C# systems were **not** copied into GDScript: the tactical controller,
weapon runtime and AI are tied to the OST composition root, HUD and authored art.
A blind port would duplicate systems and break the "do not force both games onto the
same rules" rule. Their *rules* that are game-neutral (mission phases, wallet,
round match, round economy, item container, attachment modifiers, armor model,
sound library, weapon data) are now shared systems with data in the OST package.

## 5. Extended shared systems (backwards compatible)

### 5.1 `Audio/gdl_audio_manager.gd` — named sound libraries
- New: `register_library(name, dirs, recursive=false)`, `set_library(name)`,
  `has_library`, `library_sound_count`, `list_libraries`, optional `library`
  argument on `get_stream/has_sound/play/play_at`.
- Default stays `xonotic` (182 base names indexed). Stream cache and `missing`
  are per library; default-library missing names keep their old plain form.
- OST uses library `operation_steel_tide` (40 sounds) from the copied audio. The two
  names never mix; Xonotic tests pass unchanged (208/0).

### 5.2 `Core Systems/gdl_combatant.gd` — flat armor model
- New: `ARMOR_MODEL_BLOCK_PERCENT` (0, default = Xonotic percentage rule),
  `ARMOR_MODEL_FLAT` (1), `set_flat_armor(protection, max_durability, min_factor, loss_per_damage)`,
  `armor_durability`, `armor_max_durability`.
- Flat model: `effective = protection * lerp(min_factor, 1, durability / max_durability)`,
  `health_damage = amount * (1 - effective)`, `durability -= amount * loss_per_damage`,
  the armor meter follows the durability ratio. The result dictionary gets a
  `durability` field in this mode.
- Default path is byte-for-byte the old percentage rule (existing combat tests unchanged).

### 5.3 `Core Systems/gdl_weapon_db.gd` — second weapon database
- New: `add_library(library, path)` loads another file in the `data/weapons.json`
  format; ids become `"<library>:<id>"`, metadata saved in `extra.library` / `extra.local_id`.
  `libraries` dictionary counts added weapons. The Xonotic ids and the default
  database are never changed; the name `xonotic` is reserved.

## 6. New shared systems (`Shared/`)

| File | Class | What it does | OST data | Tests |
|---|---|---|---|---|
| `Shared/Core/gdl_mission_state.gd` | `GdlMissionState` | Deployment timer + protection, ordered objectives, INFILTRATION → CONTACT → COMBAT → EXTRACTION → COMPLETE/FAILED, host state copy | `Data/mission.json` | `shared/mission`, `ost/rules` |
| `Shared/Core/gdl_progression.gd` | `GdlProgression` | Credits, lifetime value, reputation curve `factor*(level-1)^exponent`, `credit_extraction`, atomic JSON save (`.tmp` + rename), load with clamping | `Data/progression.json` | `shared/progression`, `ost/rules` |
| `Shared/Core/gdl_round_match.gd` | `GdlRoundMatch` | Round-based match: rounds per half, win target, halftime swap, overtime with lead requirement and block swaps, host state copy | `Data/demolition.json` | `shared/round_match` |
| `Shared/Core/gdl_round_economy.gd` | `GdlRoundEconomy` | Squad wallet: win reward, loss streak growth, objective bonus, caps, buy/eco thresholds, halftime swap | `Data/demolition.json` | `shared/round_economy` |
| `Shared/Core/gdl_item_inventory.gd` | `GdlItemInventory` | Capacity slots, stacking, unit/stack value, transfer, find by kind | `Data/items.json` (capacity rules) | `shared/inventory`, `ost/items` |
| `Shared/Combat/gdl_weapon_build.gd` | `GdlWeaponBuild` | One attachment per slot, additive/multiplicative modifiers and clamps, visual scale | `Data/weapons.json` | `shared/weapon_build`, `ost/weapons` |

`Shared/` contains no reference to Operation Steel Tide (the shared suite checks it).

## 7. Operation Steel Tide package

```
Games/OperationSteelTide/
  Adapters/gdl_ost_adapter.gd      GdlOstAdapter: the only bridge game data -> shared systems
  Data/weapons.json                13 platforms, 16 attachments, clamps
  Data/progression.json            wallet, reputation curve, offers, ammo pricing, threat levels
  Data/items.json                  loot grades, 13 equipment definitions, armor model, medical, plate repair
  Data/movement.json               walk/sprint/crouch/prone, gravity 22, jump 6.8, stamina
  Data/demolition.json             MR12 rules + squad economy
  Data/mission.json                phases, offline objectives, defaults, backend ids
  Data/input_actions.json          41 action names (none starts with gdl_)
  Assets/audio/**                  41 files copied from upstream (see section 8)
  Manifest/operation_steel_tide_manifest.json   33 systems + decisions + shared components
  Manifest/asset_manifest.json     712 upstream assets with path, sha256, license, decision
  Documentation/SYSTEMS.md         per-system study (function, files, dependencies, tests)
  Documentation/ASSET_ATTRIBUTION.md  credit and license notices for the copied audio
  Integration/README.md            practical usage guide
```

All data values were transcribed from the upstream C# at the pinned commit and
are re-checked by `python3 Tools/ost_verify_sources.py --ost <checkout>`
(328 checks, 0 problems).

`GdlOstAdapter` entry points: `register_audio`, `weapon_db`, `weapon_def`,
`weapon_build`, `weapon_stats`, `base_stats`, `attachment_catalog`,
`movement_params`, `apply_armor_model`, `backpack_capacity`, `ammo_price`,
`armor_plate_repair_fraction`, `loot_grade_index`, `mission_state`,
`round_match`, `round_economy`, `progression`, `asset_manifest`, `system_manifest`.

## 8. Assets

Policy: copy only assets with clear redistribution rights; keep a manifest entry
(path, SHA-256, license, decision) for every asset that was looked at.

| Group | Files | Size | Decision | Reason |
|---|---|---|---|---|
| `assets/audio/weapons/**` | 39 | 7.9 MB | **copied** | CC0 1.0 field recordings, The Free Firearm Sound Library (derivatives, not relicensed as MIT, credit kept) |
| `assets/audio/music/**` | 2 | 0.2 MB | **copied** | MIT project-authored theme + its README |
| `assets/models/**` | 499 | 709 MB | referenced only | mixed licenses (CC0, CC BY 3.0 with attribution, project-authored); too large to duplicate; upstream path + SHA-256 kept |
| `assets/textures/**` | 17 | 12 MB | referenced only | CC0 (Poly Haven) but not needed by any shared system |
| `assets/ui/**` | 5 | 6 MB | excluded | OST inventory UI art; no shared UI system consumes it |
| `assets/branding/**` | 1 | small | excluded | game logo |

Total scanned: 712 assets. Copied: 41 files, 8,104,256 bytes, all listed in
`Manifest/asset_manifest.json` and verified by
`python3 Tools/ost_import_manifest.py` (41 checked, 0 problems).
Notices: `Games/OperationSteelTide/Documentation/ASSET_ATTRIBUTION.md`.

## 9. Folder structure: target vs. actual

Applied incrementally:

- Created: `Shared/{Audio,Physics,Combat,Camera,Animation,AI,Core}` (new shared
  systems live in `Shared/Core` and `Shared/Combat`; the other folders are
  reserved for future shared systems and hold no placeholder files),
  `Games/Xonotic/Manifest/`, `Games/OperationSteelTide/{Adapters,Data,Assets,Manifest,Integration,Documentation}`,
  `Examples/operation_steel_tide_demo/`, `Tests/{Shared,Xonotic,OperationSteelTide}/`.
- **Not moved**: all existing Xonotic folders (`Core Systems/`, `Audio/`,
  `Character Controllers/`, ...) stay in place, because the Xonotic tests, demo
  and docs use their `res://` paths. Moving them would break working code without
  a functional gain. `Games/Xonotic/Manifest/xonotic_manifest.json` records the
  mapping instead.
- `Examples/demo_arena/` remains the Xonotic demo. `Tests/run_tests.gd`,
  `Tests/check_scripts.gd`, `Tests/check_assets.gd` remain the Xonotic + shared
  baseline suites; new suites live in `Tests/Shared/` and `Tests/OperationSteelTide/`.
- `project.godot` stays one GDL project (Godot 4.8, GDScript only). The OST
  `project.godot` / `.csproj` (Godot 4.6 Mono, .NET 8) are **not** merged.

## 10. Dependency map

```
Games/OperationSteelTide/Adapters/gdl_ost_adapter.gd
  ├── Data/*.json ─────────────► GdlProgression      (Shared/Core)
  │                              GdlMissionState     (Shared/Core)
  │                              GdlRoundMatch       (Shared/Core)
  │                              GdlRoundEconomy     (Shared/Core)
  │                              GdlWeaponBuild      (Shared/Combat)
  │                              GdlItemInventory    (Shared/Core)
  │                              GdlWeaponDB / GdlWeaponDef (Core Systems)  [ost:* ids]
  │                              GdlCombatant.set_flat_armor (Core Systems)
  │                              GdlMoveParams       (Character Controllers)
  └── Assets/audio/** ─────────► GdlAudioManager.register_library("operation_steel_tide")

Shared/*            -> no dependency on Games/*, Xonotic folders or OST
Xonotic systems     -> unchanged dependencies; nothing requires Games/OperationSteelTide
OST (upstream C#)   -> independent project; not modified; does not load GDL
```

No shared or Xonotic file loads a `res://Games/...` path (checked by the shared suite).

## 11. Tests and results (all run in this environment)

| Check | Command | Result |
|---|---|---|
| GDL import | `godot --headless --path . --import` | exit 0 |
| Compile check | `godot --headless --path . -s Tests/check_scripts.gd` | **ok=33 bad=0** (was 23; new scripts compile) |
| Xonotic baseline suite | `godot --headless --fixed-fps 60 --path . -s Tests/run_tests.gd` | **208 passed / 0 failed** (unchanged) |
| Shared suite | `godot --headless --path . -s Tests/Shared/run_shared_tests.gd` | **129 passed / 0 failed** |
| OST package suite | `godot --headless --path . -s Tests/OperationSteelTide/run_ost_tests.gd` | **107 passed / 0 failed** |
| Asset audit | `godot --headless --path . -s Tests/check_assets.gd` | problems=0 (21 GLB, 62 textures, 12 env, 183 sounds) |
| Xonotic manifest | `python3 Tools/verify_manifest.py` | checked=278 problems=0 |
| OST asset manifest | `python3 Tools/ost_import_manifest.py` | checked=41 problems=0 |
| OST data vs upstream source | `python3 Tools/ost_verify_sources.py --ost ../OST` | checks=328 problems=0 |
| OST build | `dotnet build OperationSteelTide.csproj` | 0 warnings, 0 errors |
| OST diagnostic | `godot --headless --path . -- --validate-demolition-rules` (Godot 4.6 mono) | `DEMOLITION_RULES_PASS valid=True`, exit 0 |

Logs: `Tests/last_run.log` (baseline suite), `Tests/Shared/last_run.log`,
`Tests/OperationSteelTide/last_run.log`.

New suites cover: shared mission phases/timers/objectives, progression curve and
atomic save, MR12 regulation and overtime, economy streak and caps, attachment
math and clamps, inventory stacking/transfer, flat armor math and the unchanged
percentage model, audio libraries and isolation, weapon database namespacing,
adapter data and rules, manifest integrity (existence + SHA-256), the demo, and
Xonotic non-regression.

### Not run / not verified

- Go backend tests (`go test ./...`): no Go toolchain in this environment.
- Other OST headless diagnostics and render captures: not run (time; each needs
  the imported 2.4 GB project). One diagnostic was run and passed.
- No rendered (window) check of the demo or any UI.
- The OST game itself was not changed to call GDL. The shared systems are
  GDScript (GDL project); the OST C# project keeps its own implementations of the
  game-specific systems. Wiring a C# game to these GDScript classes needs a
  GDScript bridge node in the OST project and was deliberately left out of this
  integration (do not modify the second repository).
- `Tests/check_scripts.gd` also compiles the new test scripts (count 23 → 33).

## 12. Known limits

- Language boundary: GDL systems are GDScript, OST is C#. Shared *rules* are
  available as GDScript classes and as JSON data; they are not a C# library.
- `GdlMissionState` is the phase/objective machine; the OST `MissionDirector`
  keeps backend session calls and network sync.
- `GdlProgression` replaces the pure wallet logic; the OST `OperatorProfileStore`
  keeps its C# JSON schema (field names are in `Data/progression.json` for a
  future port).
- `GdlWeaponBuild` does not reproduce the per-platform tier build recipes
  (`WeaponCatalog.Build`); callers pass explicit attachment ids.
- `GdlItemInventory` is a container only; loot tables, pickups and UI stay in OST.
- Copied audio uses OST file names (`m4a1_player_near` etc.); different weapon
  names from other games must not be registered in the same library name.
- `Tests/test_stats.json` still describes the original suite (208 checks).

## 13. Xonotic protection checklist

- No Xonotic file deleted or moved; no public GDL function renamed or removed.
- `Tests/run_tests.gd`: 208 / 0, same as before.
- `Tests/check_assets.gd`: 0 problems; all Xonotic GLB/PNG/OGG still load.
- Audio default library and `missing` behavior unchanged.
- Weapon DB default data unchanged; combatant default armor unchanged.
- Xonotic does not depend on `Games/OperationSteelTide` (shared suite isolation check).
- The Xonotic manifest and all `data/` files pass `Tools/verify_manifest.py`.

## 14. How to add a third game

1. Create `Games/<Game>/` with `Data/`, `Adapters/`, `Manifest/`, `Documentation/`, `Integration/`, optional `Assets/`.
2. Transcribe the game's neutral tables into `Data/*.json` with a `source` block (repository, commit, files).
3. Write `Adapters/gdl_<game>_adapter.gd` that reads the data and configures the shared classes
   (`GdlMissionState`, `GdlProgression`, `GdlRoundMatch`, `GdlRoundEconomy`, `GdlWeaponBuild`,
   `GdlItemInventory`, `GdlAudioManager.register_library`, `GdlCombatant.set_flat_armor`, `GdlMoveParams`).
   If a shared system lacks something, extend it additively in `Shared/` or its original folder and add tests to `Tests/Shared/`.
4. Never put game data or game names inside `Shared/`; keep game-only systems upstream or in the game package and mark them GAME_SPECIFIC.
5. Assets: copy only clearly licensed files, add notices, and generate `Manifest/asset_manifest.json` with a tool like `Tools/ost_import_manifest.py`.
6. Write `Manifest/<game>_manifest.json` (systems + decisions + tests) in the same schema.
7. Add `Examples/<game>_demo/` and `Tests/<Game>/`; run `Tests/Shared`, the baseline suite, compile check, asset audit and both manifests.
8. Update `catalog.json` (generator `Tools/make_catalog.py`), `MASTER_INDEX.md`, `README.md` and this architecture note.

## 15. Files changed

Added (GDL):
- `Shared/Core/gdl_mission_state.gd`, `gdl_progression.gd`, `gdl_round_match.gd`, `gdl_round_economy.gd`, `gdl_item_inventory.gd`
- `Shared/Combat/gdl_weapon_build.gd`
- `Shared/README.md`
- `Games/OperationSteelTide/Adapters/gdl_ost_adapter.gd`, `Data/*.json` (7), `Assets/audio/**` (41), `Manifest/*.json` (2)
- `Games/OperationSteelTide/Documentation/SYSTEMS.md`, `Documentation/ASSET_ATTRIBUTION.md`, `Integration/README.md`
- `Games/Xonotic/Manifest/xonotic_manifest.json`, `Games/Xonotic/README.md`
- `Examples/operation_steel_tide_demo/operation_steel_tide_demo.gd` + `.tscn`
- `Tests/Shared/run_shared_tests.gd`, `Tests/OperationSteelTide/run_ost_tests.gd`, `Tests/Xonotic/README.md`
- `Tools/ost_import_manifest.py`, `Tools/ost_verify_sources.py`
- `Documentation/OPERATION_STEEL_TIDE_INTEGRATION.md` (this file)

Modified (additive, backwards compatible):
- `Audio/gdl_audio_manager.gd`
- `Core Systems/gdl_combatant.gd`
- `Core Systems/gdl_weapon_db.gd`
- `Tools/make_catalog.py`, `catalog.json`
- `README.md`, `MASTER_INDEX.md`, `Documentation/01_ARCHITECTURE.md`
- `.gitignore` (`*.import`)
- `Tests/asset_audit.json` (refreshed by running the asset audit)
