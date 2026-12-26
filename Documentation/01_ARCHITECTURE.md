# 01 — Architecture and file-by-file reference

How the library is organised, what each file does, how the packages connect, and how each package
was mapped from Xonotic to Godot 4.

```
GdlPlayer (Character Controllers)            ← assembled character
 ├── GdlPlayerMovement  ← GdlMoveParams, GdlPhysics        (Physics)
 ├── GdlCameraController                                    (Character Controllers)
 ├── GdlCombatant ← GdlDamageInfo                           (Core Systems)
 ├── GdlWeaponSystem ← GdlWeaponDB/Def, GdlProjectile, GdlPhysics, GdlVfx, GdlAudioManager
 ├── GdlAnimDriver ← GdlAnimDriver clips / AnimationPlayer  (Animations)
 ├── GdlHud hooks                                           (UI & HUD)
 └── animation: shoot / melee / painone one-shots on fire and damage
GdlBotBrain (AI) drives the same GdlPlayer + GdlWaypointGraph.
GdlNetMovement (Networking) drives GdlPlayerMovement through make_command/predict/reconcile.
GdlVfx, GdlAudioManager, GdlHud are self-contained services.
```

## Core Systems

| File | Class | Role |
|---|---|---|
| `gdl_units.gd` | `GdlUnits` | Unit contract. `SCALE = 0.03125` (1 u = 1/32 m), `u2m`, `m2u`, `qvec` (Quake vector → Godot Vector3), player hull constants (`PLAYER_MINS/MAXS`, crouch hull, `VIEW_OFS`). Everything else converts through this file. |
| `gdl_damage_info.gd` | `GdlDamageInfo` | One damage event: `attacker`, `amount`, `damage_type`, `origin`, `direction`, `weapon_id`, `is_splash`, `is_self`. `create(...)` fills defaults. |
| `gdl_combatant.gd` | `GdlCombatant` | Health (0–100, limit 250), armor (0–100, limit 200, Xonotic **70 %** block → armor absorbs 70 % of the damage, health takes 30 %), `take_damage(info)` → `{health, armor, killed, ignored}`, `heal`, `add_armor`, `kill`, `is_alive`, signals `damaged`, `died`, `respawned`. `of(node)` finds the combatant owning a collider. |
| `gdl_weapon_def.gd` | `GdlWeaponDef` | Parsed weapon: `id`, `name`, `slot`, `type`, `primary`, `secondary`, `global` (`extra`), `color`, `model`, `sound`; helpers `has_secondary`, `uses_ammo`, `has_flag`. |
| `gdl_weapon_db.gd` | `GdlWeaponDB` | Loads `res://data/weapons.json`; `default_db()` static singleton, `load_from(path)`, `get_def(id)`, `ids()`. |

Data flow: `weapons.json` → `GdlWeaponDB` → `GdlWeaponDef` → `GdlWeaponSystem`.

## Character Controllers

| File | Class | Role |
|---|---|---|
| `gdl_move_params.gd` | `GdlMoveParams` | Tunable movement numbers. `xonotic()` = the extracted `physics.cfg` values converted with `GdlUnits` (gravity 25, max_speed 11.25, jump 8.125, friction 6, stop_speed 3.125, accelerate 10, air_accelerate 1.5, air_control 150, step_height 0.96875, eye_height 1.5625, hull 1.0×1.0×1.75). `from_xonotic_raw(dict)` converts any raw cvar table; `quake()` gives the pure-Q3 baseline. |
| `gdl_player_movement.gd` | `GdlPlayerMovement` (CharacterBody3D) | `SV_WalkMove` re-implementation on a capsule: `step(dt)` = crouch/uncrouch (with headroom test) → jump → ground friction + accelerate or air movement (PM_Accelerate + CPM air control) → gravity → `_fly_move` (4 clip planes) → `_try_step_up` → ground state/landing → footsteps. Public: `set_move_input(world_wish, jump, crouch)`, `set_forward_hint(dir)`, `teleport(pos, vel, grounded)`, `apply_knockback`, `get_eye_position`, signals `jumped`, `landed`, `footstep`. Sub-steps `max_substep_dt`. `debug_log` prints step-up traces. |
| `gdl_camera_controller.gd` | `GdlCameraController` | First-person camera child: yaw/pitch (`set_look`, `add_look`, `mouse_motion`), recoil (`add_punch`, `add_kick`), zoom (`set_zoom`, `zoom_fov`), `get_aim_dir`, `get_forward_flat`, `get_right_flat`, `get_camera_position`; smooths with `update(dt)`. |
| `gdl_player.gd` | `GdlPlayer` | Assembles a complete character: `GdlPlayerMovement` body + `GdlCameraController` + `GdlCombatant` + `GdlWeaponSystem` + optional `player_erebus.glb` visual + `GdlAnimDriver`. Human input (WASD, mouse, Space, Ctrl, LMB/RMB, 1–9, wheel) can be turned off (`human_control = false`) for bots/tests. `try_fire(alt)`, `respawn(pos)`, `get_eye_position`, syncs `global_position` with the body, relays damage → combatant, triggers the `shoot`/`melee`/`painone` clips. |

## Physics

| File | Class | Role |
|---|---|---|
| `gdl_physics.gd` | `GdlPhysics` | Pure functions from DarkPlaces `pmove`: `clip_velocity` (plane clip), `solve_ground_friction` (Quake friction with stop speed), `accelerate` (adds wish speed up to wishspeed), `pm_accelerate` (Q3 air accelerate + QW stretch), `cpm_aircontrol`, `ray_query(space, from, to, mask)` (hit world/players), `splash_query(space, origin, radius, mask)` (entity sphere query for splash damage), `gravity_ms2`, `toss_step`. Layer constants: `LAYER_WORLD 1`, `LAYER_PLAYER 2`, `LAYER_BOT 4`, `LAYER_PROJECTILE 8`, `LAYER_PICKUP 16`, `MASK_SOLID/SHOOTABLE 7`. |

## Weapons & Combat

| File | Class | Role |
|---|---|---|
| `gdl_weapon_system.gd` | `GdlWeaponSystem` | Full weapon logic. Ownership/ammo (`give_weapon`, `set_ammo`, `add_ammo`, `has_weapon`), switching (`select_weapon`, `next_weapon`, `prev_weapon`, switch delay, raises/drops), cooldowns (`update(dt)`), `try_fire(alt)`: ammo check → dry fire → `_fire_cooldown` → `_execute`. `_archetype()` classifies each def into a firing behaviour: hitscan, shotgun pellets, melee, projectile, burst, combo, zoom, hook, porto, last-weapon, none. `_params(def, alt)` synthesises the missing primaries from `global` cvars (machinegun, arc, seeker, hook). `_fire_hitscan` (spread, damage falloff, knockback via `GdlDamageInfo`), `_fire_melee` (10-trace fan, 70 dmg at 2 m), `_spawn_projectile`, `_electro_combo` (detonates live bolts, 9.375 m combo radius), `_release_hook`, `_porto_teleport`, `_apply_spread`, sounds and muzzle VFX. Signals: `fired`, `weapon_changed`, `dry_fire`, `projectile_spawned`. `last_hit_result` = `{hits, damage, killed, first_hit}`. |
| `gdl_projectile.gd` | `GdlProjectile` (Node3D) | Moving projectile on top of `GdlPhysics`: `setup(def, alt, p, origin, dir, owner, relation)`; `simulate(dt)`: ray-move, bounce reflection (`v' = v − n(1+b)(v·n)` for `MOVETYPE_BOUNCE`), sticky mines, proximity mines (`_mine_check`), hook pull (`_pull_owner`), direct hit → `_hit_combatant`, life end → `_expire`; `detonate()` → `explode()` (splash via `GdlPhysics.splash_query` + edge damage + knockback + VFX + sound). `active`, `stuck`, `velocity`, signals `exploded`, `hit`. |

Archetypes covered: blaster (bolt + combo-free laser), shotgun (12 pellets × 4, melee secondary), machinegun (hitscan, sustained spread), vortex (80 dmg hitscan, armor pierce, zoom secondary), rifle (burst 4 shots secondary), electro (bolt that sticks/bounces, combo detonation; secondary 3 balls), devastator/mortar (rockets, splash, knockback), hagar, hlac, crylink (bouncing bolts), fireball, seeker, minelayer (sticky proximity mines), hook (pull + release), porto (teleport), vaporizer, arc (lightning beam), tuba (no fire).

## AI

| File | Class | Role |
|---|---|---|
| `gdl_waypoint_graph.gd` | `GdlWaypointGraph` | Navigation graph: `add_point`, `add_edge`, `connect_within(radius)` (auto-link), `nearest_index`, `find_path_indices` (A*), `find_path` (world points), `rectangle()` helper to build a grid. |
| `gdl_bot_brain.gd` | `GdlBotBrain` | Per-frame bot: `setup(player, weapons, graph, target)`; state machine patrol → chase → attack → shoot; `_find_target`, `_has_los` (`GdlPhysics.ray_query`), `_aim_angles` with turn speed, `_follow_waypoints`, strafing, fire through `player.try_fire`, respawn-safe `dependent_sleep`. |

## Animations, VFX, Audio, HUD, Networking, Adapter

| File | Class | Role |
|---|---|---|
| `Animations/gdl_anim_driver.gd` | `GdlAnimDriver` | `setup(anim_player)`; `has_clip`, `choose_clip(move_state)` (idle/walk/run/jump/fall/crouch/dead/attack…), `_directional` (strafe naming), `set_clip`, `play_one_shot` (death cancels it), `update(...)`. `GdlPlayer` calls `play_one_shot("shoot" / "melee")` on weapon fire and `"painone"` on damage. Clips come from the GLB (29) and `data/animations.json` (31 framegroups incl. 2 dropped). |
| `VFX/gdl_vfx.gd` | `GdlVfx` | Loads `data/effects.json` (13 presets: rocket explosion, electro impact/combo, blaster impact, bullet spark, blood, gib, teleport, jump pad, …). `explode(pos, radius, preset)`, `impact(pos, normal, preset)`, `muzzle(pos, dir, color)`, `sparks`, `beam(a, b, color)`, `_light` (short flash); short-lived nodes are tracked by `weakref` and freed in `_process`, `quality_scale` for low-end. |
| `Audio/gdl_audio_manager.gd` | `GdlAudioManager` | Scans `Audio/xonotic/{weapons,misc}` once, caches `AudioStream`; `play(name, volume_db, pitch, loop)` (pooled `AudioStreamPlayer`) and `play_at(name, pos, volume_db, pitch, loop)` (pooled `AudioStreamPlayer3D`), `play_ui(name)`; `loop=true` plays a looping copy of the stream (OGG loop flag / WAV forward loop); `has_sound`, `missing`, `active_players`. |
| `UI & HUD/gdl_hud.gd` | `GdlHud` (CanvasLayer) | Subscribes to a player's combatant and weapons: health/armor bars, ammo, weapon bar with slot numbers, dynamic crosshair (gap grows with spread/fire), damage flash, kill feed, `snapshot()` for tests/bots, `_draw_hud`. |
| `Networking/gdl_net_movement.gd` | `GdlNetMovement` | `make_command(dt, wish, jump, crouch, yaw, pitch)` → `{seq, dt, wish, jump, crouch, yaw, pitch}`; `apply_command(body, cmd)` shared by client/server; `server_step` → snapshot `{seq, pos, vel, on_ground, crouched}`; `predict(body, cmd)`; `reconcile(body, snapshot)` drops acked cmds, teleports to the authoritative state when error > `tolerance` (0.08 m) and replays pending commands (`reruns`, `reconciliations`, `last_error`). |
| `Godot Adapters/gdl_xonotic_adapter.gd` | `GdlXonoticAdapter` | `u/from_u`, `quake_to_godot/godot_to_quake`, `register_input_map()` (creates the `gdl_*` actions), `make_material(albedo, normal, emission)`, `load_model(name)`, `list_models()`, `env_texture(name, "albedo"/"normal")`, dir constants `MODELS_DIR`, `TEX_DIR`, `ENV_TEX_DIR`. |
| `Shaders & Lighting/*.gdshader` | — | `gdl_fresnel_glow` (rim/fresnel), `gdl_fullbright` (unlit team/tracer colours), `gdl_arena_grid` (procedural panel/grid floor with roughness from the grid), plus `xonotic_originals/` (8 original `.shader` scripts kept for reference). |
| `Examples/demo_arena/demo_arena.gd` | — | Builds the whole arena at runtime (floor shader, walls, crates, ramp, platform), spawns player + 2 bots with brains, wires VFX/audio/HUD, handles respawn and weapon switching; `run_automated(seconds)` runs headless and returns `{shots, hits, effects, sounds, player_damage, player_deaths, wall_ms_per_frame}`. |

## Tools and data

| File | Role |
|---|---|
| `Tools/xonotic_extract.py` | End-to-end extractor: reads a Xonotic data checkout, parses balance/physics/weapon `.cfg/.qh`, framegroups, effect definitions, copies originals, converts units to metres, writes `data/*.json` and `data/extraction_manifest.json`, converts models through `model2gltf.py`. |
| `Tools/model2gltf.py` | Standalone MD3/IQM → glTF converter (`--skin`, `--framegroups`, `--scale`): parses mesh, skeleton, vertex weights and frames (`value = offs + scl·u`), writes GLB with materials, textures, skin and named animations. Needs only the Python standard library. |
| `data/weapons.json` | 19 weapons: `primary`, `secondary`, `global` in metres, `raw` blocks in original units, `player_balance_raw`, `source`. |
| `data/effects.json` | 13 VFX presets extracted from effectinfo definitions (colours, sizes, counts, lifetimes). |
| `data/animations.json` | 31 player framegroups (name, first_frame, num_frames, fps, loop) + source. |
| `data/extraction_manifest.json` | Every extracted model/texture/sound/env texture with source path, bytes and sha256; `provenance`. |
| `Tests/run_tests.gd` | 15 suites / 208 checks: units+data, combat, movement, camera, projectiles, weapons, animation, AI, VFX+audio+HUD, networking, assets, integration, performance. Statistics are recounted from the source + log by `Tools/make_test_stats.py` into `Tests/test_stats.json`. |
| `Tests/check_assets.gd` | Loads every extracted asset in Godot 4.8 (21 GLB, 62 textures, 12 env PNG, 183 sounds, 3 shaders, 8 original shaders, 23 originals, 4 JSON, manifest SHA-256) and writes `Tests/asset_audit.json`; exit 0 only when problems = 0. |
| `Tools/verify_manifest.py` | Checks (or with `--write` refreshes) size + SHA-256 of the 278 files listed in `data/extraction_manifest.json`. |
| `Tools/make_test_stats.py` | Builds the canonical test statistics: static `_check` call sites, loop-expanded checks, PASS/FAIL recount, integration run stats. |
| `Tests/check_scripts.gd` | Loads and compiles all 23 library + test scripts and verifies the 20 `Gdl*` class names. |


## Multi-game layer (added 2026-12-26, Operation Steel Tide)

The library now serves two games. Xonotic folders are unchanged (same paths, same tests);
the new layer is additive:

```
Games/OperationSteelTide/Adapters/gdl_ost_adapter.gd   (only bridge: OST data -> shared systems)
  ├── Data/*.json  -> GdlMissionState, GdlProgression, GdlRoundMatch, GdlRoundEconomy,
  │                   GdlItemInventory, GdlWeaponBuild, GdlWeaponDef/GdlWeaponDB (ost:* ids),
  │                   GdlCombatant.set_flat_armor, GdlMoveParams
  └── Assets/audio -> GdlAudioManager library "operation_steel_tide" (40 sounds)
Shared/Core|Combat/*   game-neutral systems, never reference a game package
Games/Xonotic/Manifest/xonotic_manifest.json   maps the existing Xonotic components
```

- `Audio/gdl_audio_manager.gd`: named libraries (`register_library`, `set_library`); default `xonotic` unchanged.
- `Core Systems/gdl_combatant.gd`: `ARMOR_MODEL_FLAT` + `set_flat_armor` (protection scaled by durability); default percentage rule unchanged.
- `Core Systems/gdl_weapon_db.gd`: `add_library(library, path)` namespaced second database; default unchanged.
- New tests: `Tests/Shared/run_shared_tests.gd` (129 checks), `Tests/OperationSteelTide/run_ost_tests.gd` (107 checks); `Tests/run_tests.gd` still 208 / 0.
- `catalog.json` v1.1.0: each component has `scope` (`xonotic-specific`, `shared-resource`, `extended-shared`, `shared`) and `games`; top-level `games` and `multi_game` sections describe both games.

Full report: [`OPERATION_STEEL_TIDE_INTEGRATION.md`](OPERATION_STEEL_TIDE_INTEGRATION.md).


## Menus, settings and save/load layer (Cogito phase 1, 2026-12-26)

Additive layer on `integration/cogito`; no existing file was modified by it.

```
Shared/Menus/  GdlGameSettings (ConfigFile options -> AudioServer/window)
               GdlInputBindings (15 actions, rebind, same ConfigFile)
               GdlUiTheme + GdlMainMenu / GdlPauseMenu / GdlOptionsMenu / GdlSaveMenu
Shared/Save/   GdlSaveManager (slots: state.json + meta.json + thumbnail.png, atomic writes)
               GdlPersistNode (group gdl_persist, capture_persist / restore_persist)
Examples/gdl_menus_demo/   arena + full menu flow (run_automated, capture_visuals, run_interactive_check)
```

- Menus are plain `Control` scenes built in code; the game connects signals
  (`new_game_requested`, `load_requested`, ...) and supplies a state provider to the pause menu.
- The pause menu pauses the scene tree; all menus use `PROCESS_MODE_ALWAYS`.
- Saves are game-neutral JSON with a schema tag (`gdl.save/1`); thumbnails are 320x180 PNG.
- Tests: `Tests/Shared/run_menu_save_tests.gd` (254 checks); visual evidence in `Tests/Visual/menus/`.
- Catalog v1.2.0: six new shared components (`game_settings`, `input_bindings`, `save_manager`,
  `persist_node`, `menus_ui`, `menus_demo`).

Full report: [`COGITO_INTEGRATION.md`](COGITO_INTEGRATION.md).
