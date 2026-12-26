# MASTER_INDEX — Game-Development-Library (GDL)

Central, reusable Godot 4 **multi-game** library. Sources: **Xonotic** (`https://github.com/xonotic/xonotic`,
code + data repo `xonotic-data.pk3dir`) and **Operation Steel Tide** (`https://github.com/AetherRadar/operation-steel-tide`).
All code was extracted, read and re-implemented in GDScript 4; all art was converted to Godot formats
and the originals are kept.

- Multi-game report: [`Documentation/OPERATION_STEEL_TIDE_INTEGRATION.md`](Documentation/OPERATION_STEEL_TIDE_INTEGRATION.md)
- Game packages: [`Games/Xonotic/`](Games/Xonotic/) · [`Games/OperationSteelTide/`](Games/OperationSteelTide/)
- Shared systems: [`Shared/README.md`](Shared/README.md)
- Menus / settings / save-and-load (Cogito phase 1) and scene flow, interaction, inventory UI, quests, gamepad, footsteps, ladders/slide (Cogito phase 2): [`Documentation/COGITO_INTEGRATION.md`](Documentation/COGITO_INTEGRATION.md)
- Test suites: 208 checks (`Tests/run_tests.gd`, Xonotic baseline) + 129 checks (`Tests/Shared/run_shared_tests.gd`) + 107 checks (`Tests/OperationSteelTide/run_ost_tests.gd`) + 254 checks (`Tests/Shared/run_menu_save_tests.gd`, menus/settings/save) + visual evidence in `Tests/Visual/menus/`

- Machine-readable index: [`catalog.json`](catalog.json)
- Provenance + licenses: [`Licenses/XONOTIC_GPL.md`](Licenses/XONOTIC_GPL.md), [`Documentation/03_PROVENANCE_AND_LICENSES.md`](Documentation/03_PROVENANCE_AND_LICENSES.md)
- Test report: [`Documentation/04_TEST_REPORT.md`](Documentation/04_TEST_REPORT.md), raw log [`Tests/last_run.log`](Tests/last_run.log)
- How to build a new game with the library: [`Documentation/05_USAGE_WORKFLOW.md`](Documentation/05_USAGE_WORKFLOW.md)
- Completeness audit (what is complete / partial / excluded): [`Documentation/07_COMPLETENESS_AUDIT.md`](Documentation/07_COMPLETENESS_AUDIT.md)
- Unified test statistics: [`Tests/test_stats.json`](Tests/test_stats.json) (208 checks, 178 static call sites, 6 loop-expanded sites)
- Published files and release assets: [`PUBLISH_STATUS.md`](PUBLISH_STATUS.md)

## 1. Quick start

```
# Godot 4.4+ (tested on 4.8 headless), open Game-Development-Library/ as a project
godot --path Game-Development-Library --import          # import assets
godot --path Game-Development-Library                   # run Examples/demo_arena (main scene)
godot --headless --fixed-fps 60 --path Game-Development-Library -s Tests/run_tests.gd   # 208 checks
godot --headless --path Game-Development-Library -s Tests/check_scripts.gd              # compile check (23 scripts)
godot --headless --path Game-Development-Library -s Tests/check_assets.gd               # asset audit (0 problems)
python Tools/verify_manifest.py                                                           # SHA-256 of 278 files
python Tools/make_test_stats.py                                                           # recount tests from the log
```

Unit convention: **1 Xonotic unit (u) = 1/32 m** (`GdlUnits.SCALE = 0.03125`). Godot is Y-up; the
horizontal plane is X/Z. Gravity 800 u → 25 m/s², max speed 360 u → 11.25 m/s, jump 260 u → 8.125 m/s,
step height 31 u → 0.96875 m, eye height 1.5625 m, player hull 1.0 × 1.0 × 1.75 m.

## 2. Folder map

| Folder | Content | Entry point |
|---|---|---|
| `Core Systems/` | Units, damage info, health/armor/combatant, weapon definition + database | `GdlUnits`, `GdlDamageInfo`, `GdlCombatant`, `GdlWeaponDef`, `GdlWeaponDB` |
| `Character Controllers/` | Quake/Xonotic PM_ player movement, move params, camera, assembled player | `GdlPlayerMovement`, `GdlMoveParams`, `GdlCameraController`, `GdlPlayer` |
| `Weapons & Combat/` | Weapon state machine (19 weapons, primary/secondary), projectiles, explosions, mines, hook, porto | `GdlWeaponSystem`, `GdlProjectile` |
| `Physics/` | Friction, accelerate, PM_Accelerate, CPM air control, splash + ray queries, layer constants | `GdlPhysics` |
| `AI/` | Waypoint graph (A*), bot brain (target, line of sight, aim, chase, fire) | `GdlWaypointGraph`, `GdlBotBrain` |
| `Animations/` | Clip selection and playback driver over Godot `AnimationPlayer` | `GdlAnimDriver` |
| `3D Models & Assets/` | 21 GLB (19 weapons + player Erebus + LOD2), skin textures, **originals** (MD3/IQM/skin) | `3D Models & Assets/xonotic/models/` |
| `Materials & Textures/` | 62 weapon/player textures (PNG) + 6 environment materials (albedo + normal) | `Materials & Textures/xonotic/` |
| `Shaders & Lighting/` | Fresnel glow, fullbright, arena grid + the 8 original Xonotic shader scripts | `gdl_*.gdshader`, `xonotic_originals/` |
| `VFX/` | Data-driven effect presets (13) built from `data/effects.json`; impact, explosion, muzzle, sparks, beams, lights | `GdlVfx` |
| `Audio/` | 183 sounds (weapons, footsteps, items, pickups) + pooled non-positional/positional manager | `GdlAudioManager` |
| `UI & HUD/` | Canvas HUD drawing health, armor, ammo, crosshair, weapon bar, damage flash, kill feed | `GdlHud` |
| `Networking/` | Client prediction + server reconciliation for the movement body | `GdlNetMovement` |
| `Godot Adapters/` | Unit conversion, Quake→Godot angle/input map, model/material/texture loaders | `GdlXonoticAdapter` |
| `Examples/` | Playable demo arena (player + 2 bots, full systems, automated stats run) | `Examples/demo_arena/demo_arena.tscn` |
| `data/` | Extracted, unit-converted game data (JSON) + extraction manifest | `weapons.json`, `effects.json`, `animations.json`, `extraction_manifest.json` |
| `Tools/` | Reproducible extraction and IQM/MD3 → GLB conversion, manifest verifier, test-statistics builder, catalog builder | `xonotic_extract.py`, `model2gltf.py`, `verify_manifest.py`, `make_test_stats.py`, `make_catalog.py` |
| `Tests/` | Headless test suite (208 checks), compile check (23 scripts), asset audit, last log, `test_stats.json`, `asset_audit.json` | `run_tests.gd` |
| `Documentation/` | Architecture, units, provenance, test report, usage workflow, limits | `Documentation/*.md` |
| `Licenses/` | Xonotic GPL-3.0-or-later notice and per-material notes | `Licenses/XONOTIC_GPL.md` |

## 2-bis. Multi-game layout (added 2026-12-26)

| Path | Content |
|---|---|
| `Shared/Core/` | `GdlMissionState`, `GdlProgression`, `GdlRoundMatch`, `GdlRoundEconomy`, `GdlItemInventory` (new shared systems, no game data) |
| `Shared/Combat/` | `GdlWeaponBuild` (platform + attachments -> stats) |
| `Games/OperationSteelTide/` | `Adapters/gdl_ost_adapter.gd`, `Data/*.json`, `Assets/audio/**` (41 copied files), `Manifest/` (system + asset manifests), `Documentation/`, `Integration/` |
| `Games/Xonotic/` | `Manifest/xonotic_manifest.json` mapping; original Xonotic folders stay in place |
| `Examples/operation_steel_tide_demo/` | headless demo of the shared systems with OST data |
| `Tests/Shared/`, `Tests/OperationSteelTide/` | new suites; `Tests/Xonotic/README.md` points to the original suite in `Tests/` |
| `Tools/ost_import_manifest.py`, `Tools/ost_verify_sources.py` | OST asset manifest and data-vs-source verification |

Catalog scopes: `xonotic-specific`, `shared-resource` (`GdlMoveParams`), `extended-shared` (`combatant`, `weapon_db`, `audio`), `shared` (six new systems).
Decision counts for Operation Steel Tide (33 studied systems): 3 REUSE, 3 EXTEND, 5 NEW (6 classes), 22 GAME_SPECIFIC.

## 3. Components (package = code + data + assets + tests)

Status legend: **tested** = exercised by `Tests/run_tests.gd` in Godot 4.8 headless (208/208 pass).
Nothing is marked tested unless the suite ran it.

| # | Package | Files | Depends on | Tested in suite | Status |
|---|---|---|---|---|---|
| 1 | Units & data contract | `Core Systems/gdl_units.gd` | — | `units_and_data`, `assets` | tested |
| 2 | Health / armor / death | `gdl_damage_info.gd`, `gdl_combatant.gd` | Units | `combat` | tested |
| 3 | Weapon definitions + DB | `gdl_weapon_def.gd`, `gdl_weapon_db.gd`, `data/weapons.json` | Units | `units_and_data`, `weapons` | tested |
| 4 | Physics core | `Physics/gdl_physics.gd` | Units | `movement`, `projectiles`, `weapons` | tested |
| 5 | Player movement | `gdl_move_params.gd`, `gdl_player_movement.gd` | Physics | `movement` | tested |
| 6 | Camera | `gdl_camera_controller.gd` | Movement | `camera`, `weapons` (zoom) | tested |
| 7 | Player assembly | `gdl_player.gd` | 2,3,5,6,8,10,12,13,14 | `weapons`, `animation`, `ai`, `vfx_audio_hud`, `integration` | tested |
| 8 | Weapon system | `gdl_weapon_system.gd`, `data/weapons.json` | 2,3,4,5,6,9,10,12 | `weapons` | tested |
| 9 | Projectiles / explosions | `gdl_projectile.gd` | 4,2,10 | `projectiles`, `weapons` | tested |
| 10 | VFX | `gdl_vfx.gd`, `data/effects.json` | — | `vfx_audio_hud`, `integration` | tested |
| 11 | Waypoint graph + bot AI | `gdl_waypoint_graph.gd`, `gdl_bot_brain.gd` | 7,5 | `ai`, `integration` | tested |
| 12 | Audio | `gdl_audio_manager.gd`, `Audio/xonotic/**` | — | `vfx_audio_hud`, `assets`, `integration` | tested |
| 13 | HUD | `gdl_hud.gd` | 2,3 | `vfx_audio_hud`, `integration` | tested |
| 14 | Animation driver | `gdl_anim_driver.gd`, `data/animations.json` | player GLB | `animation`, `assets` | tested |
| 15 | Networking | `gdl_net_movement.gd` | 5 | `networking` | tested |
| 16 | Godot adapters | `gdl_xonotic_adapter.gd` | — | `assets`, `integration` | tested |
| 17 | Shaders | `Shaders & Lighting/*.gdshader` | — | `assets` (load), demo arena (visual, **not viewed**) | loaded, visual unverified |
| 18 | 3D models | `3D Models & Assets/xonotic/**` | Godot glTF import | `assets`, `animation` | tested (load/skeleton/anims) |
| 19 | Textures & env materials | `Materials & Textures/xonotic/**` | Godot PNG import | `assets` | tested (load) |
| 20 | Demo arena (Xonotic) | `Examples/demo_arena/*` | all above | `integration`, `performance` | tested headless |
| 21 | Mission state machine | `Shared/Core/gdl_mission_state.gd` | — | `shared/mission`, `ost/rules` | tested |
| 22 | Progression wallet | `Shared/Core/gdl_progression.gd` | — | `shared/progression`, `ost/rules` | tested |
| 23 | Round match / round economy | `Shared/Core/gdl_round_match.gd`, `gdl_round_economy.gd` | — | `shared/round_match`, `shared/round_economy`, `ost/rules` | tested |
| 24 | Item inventory | `Shared/Core/gdl_item_inventory.gd` | — | `shared/inventory`, `ost/items` | tested |
| 25 | Weapon build (attachments) | `Shared/Combat/gdl_weapon_build.gd` | — | `shared/weapon_build`, `ost/weapons` | tested |
| 26 | Operation Steel Tide package | `Games/OperationSteelTide/**`, `Examples/operation_steel_tide_demo/*` | 7, 8, 12, 21-25 | `ost/*` | tested |
| 27 | User settings | `Shared/Menus/gdl_game_settings.gd` | — | `menus/settings` | tested |
| 28 | Rebindable input actions | `Shared/Menus/gdl_input_bindings.gd` | 27 | `menus/bindings` | tested |
| 29 | Save slots + world persistence | `Shared/Save/gdl_save_manager.gd`, `gdl_persist_node.gd` | — | `menus/save_manager`, `menus/persist` | tested |
| 30 | Menus (main, pause, options, slots) | `Shared/Menus/gdl_{ui_theme,main_menu,pause_menu,options_menu,save_menu}.gd` | 26, 27, 28 | `menus/main_menu`, `menus/options`, `menus/save_menu`, `menus/pause_menu` | tested headless + visual + interactive |
| 31 | Menus demo | `Examples/gdl_menus_demo/*` | 26-29 | `menus/demo` | tested headless + visual + interactive |

## 4. Where each system lives — how to reach it

- **Move a character in a new game**: add `GdlPlayerMovement`, set `params = GdlMoveParams.xonotic()`,
  call `set_move_input(world_wish, jump, crouch)` every tick. Or use `GdlPlayer` (body + camera +
  weapons + combatant + HUD hooks).
- **Add a weapon**: copy its entry of `data/weapons.json` (already in metres) or add a
  `GdlWeaponDef` and call `weapon_system.give_weapon(id)`.
- **Explosion / impact effects**: `GdlVfx.play_preset("rocket_explode", position, normal)`.
- **Sound**: `GdlAudioManager.play("weapons/rocket_fire.ogg", position)`.
- **Bot**: `GdlBotBrain.setup(body, weapons, graph, target)`.
- **Network**: `GdlNetMovement.make_command/predict/reconcile` with `GdlPlayerMovement.step(dt)`.
- **Rebuild assets from Xonotic**: `python Tools/xonotic_extract.py --help`.

Per-file explanations, dependency notes and readiness are in `catalog.json` and `Documentation/01_ARCHITECTURE.md`.
