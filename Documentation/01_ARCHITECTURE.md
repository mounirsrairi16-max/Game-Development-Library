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
 └── GdlHud hooks                                           (UI & HUD)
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
| `gdl_player.gd` | `GdlPlayer` | Assembles a complete character: `GdlPlayerMovement` body + `GdlCameraController` + `GdlCombatant` + `GdlWeaponSystem` + optional `player_erebus.glb` visual + `GdlAnimDriver`. Human input (WASD, mouse, Space, Ctrl, LMB/RMB, 1–9, wheel) can be turned off (`human_control = false`) for bots/tests. `try_fire(alt)`, `respawn(pos)`, `get_eye_position`, syncs `global_position` with the body, relays damage → combatant. |

## Physics

| File | Class | Role |
|---|---|---|
| `gdl_physics.gd` | `GdlPhysics` | Pure functions from DarkPlaces `pmove`: `clip_velocity` (plane clip), `solve_ground_friction` (Quake friction with stop speed), `accelerate` (adds wish speed up to wishspeed), `pm_accelerate` (Q3 air accelerate + QW stretch), `cpm_aircontrol`, `ray_query(space, from, to, mask)` (hit world/players), `splash_query(space, origin, radius, mask)` (entity sphere query for splash damage), `gravity_ms2`, `toss_step`. Layer constants: `LAYER_WORLD 1`, `LAYER_PLAYER 2`, `LAYER_BOT 4`, `LAYER_PROJECTILE 8`, `LAYER_PICKUP 16`, `MASK_SOLID/SHOOTABLE 7`. |

## Weapons & Combat

| File | Class | Role |
|---|---|---|
| `gdl_weapon_system.gd` | `GdlWeaponSystem` | Full weapon logic. Ownership/ammo (`give_weapon`, `set_ammo`, `add_ammo`, `has_weapon`), switching (`select_weapon`, `next_weapon`, switch delay, raises/drops), cooldowns (`update(dt)`), `try_fire(alt)`: ammo check → dry fire → `_fire_cooldown` → `_execute`. `_archetype()` classifies each def into a firing behaviour: hitscan, shotgun pellets, melee, projectile, burst, combo, zoom, hook, porto, last-weapon, none. `_params(def, alt)` synthesises the missing primaries from `global` cvars (machinegun, arc, seeker, hook). `_fire_hitscan` (spread, damage falloff, knockback via `GdlDamageInfo`), `_fire_melee` (10-trace fan, 70 dmg at 2 m), `_spawn_projectile`, `_electro_combo` (detonates live bolts, 9.375 m combo radius), `_release_hook`, `_porto_teleport`, `_apply_spread`, sounds and muzzle VFX. Signals: `fired`, `weapon_changed`, `dry_fire`, `projectile_spawned`. `last_hit_result` = `{hits, damage, killed, first_hit}`. |
| `gdl_projectile.gd` | `GdlProjectile` (Node3D) | Moving projectile on top of `GdlPhysics`: `setup(def, alt, p, origin, dir, owner, relation)`; `simulate(dt)`: ray-move, bounce reflection (`v' = v − n(1+b)(v·n)` for `MOVETYPE_BOUNCE`), sticky mines, proximity mines (`_mine_check`), hook pull (`_pull_owner`), direct hit → `_hit_combatant`, life end → `_expire`; `detonate()` → `explode()` (splash via `GdlPhysics.splash_query` + edge damage + knockback + VFX + sound). `active`, `stuck`, `velocity`, signals `exploded`, `hit`. |

Archetypes covered: blaster (bolt + laser), shotgun (12 pellets × 4, melee secondary), machinegun (hitscan, sustained spread), vortex (80 dmg hitscan, armor pierce, zoom secondary), rifle (burst 4 shots secondary), electro (bolt that bounces, combo detonation; secondary 3 balls), devastator/mortar (rockets, splash, knockback), hagar, hlac, crylink (bouncing bolts), fireball, seeker, minelayer (sticky proximity mines), hook (pull + release), porto (teleport), vaporizer, arc (lightning beam), tuba (no fire).

## AI

| File | Class | Role |
|---|---|---|
| `gdl_waypoint_graph.gd` | `GdlWaypointGraph` | Navigation graph: `add_point`, `add_edge`, `connect_within(radius)` (auto-link), `nearest_index`, `find_path_indices` (A*), `find_path` (world points), `rectangle()` helper to build a grid. |
| `gdl_bot_brain.gd` | `GdlBotBrain` | Per-frame bot: `setup(player, graph)`; state machine ROAM → CHASE → ATTACK → RETREAT; `_find_target`, `_has_los` (`GdlPhysics.ray_query`), `_aim_angles` with turn speed, `_follow_waypoints`, strafing, fire through `player.try_fire`. |

## Animations, VFX, Audio, HUD, Networking, Adapter

| File | Class | Role |
|---|---|---|
| `Animations/gdl_anim_driver.gd` | `GdlAnimDriver` | `setup(anim_player)`; `has_clip`, `choose_clip(move_state)` (idle/run/jump/fall/crouch/dead/attack…), `_directional` (strafe naming), `set_clip`, `play_one_shot`, `update(dt, velocity, on_floor, crouched)`. Clips come from the GLB (29) and `data/animations.json` (31 framegroups incl. 2 dropped). |
| `VFX/gdl_vfx.gd` | `GdlVfx` | Loads `data/effects.json` (13 presets: rocket explosion, electro impact/combo, blaster impact, bullet spark, blood, gib, teleport, jump pad, …). `explode(pos, radius, color)`, `impact(pos, normal, color)`, `muzzle(pos, dir, color)`, `sparks`, `beam(a, b, color)`, `play_preset(name, pos, normal, scale)`, `_light` (short flash), pooled/`_autofree` nodes, `quality_scale` for low-end. |
| `Audio/gdl_audio_manager.gd` | `GdlAudioManager` | Scans `Audio/xonotic/{weapons,misc}` once, caches `AudioStream`, `play(name)` (2D) and `play_at(name, pos)` (3D) through a pool of `AudioStreamPlayer(3D)`; `play_ui`, `has_sound`, `active_players`. |
| `UI & HUD/gdl_hud.gd` | `GdlHud` (CanvasLayer) | Subscribes to a player's combatant and weapons: health/armor bars, ammo, weapon bar with slot numbers, dynamic crosshair (gap grows with spread/fire), damage flash, message line, `snapshot()` for tests/bots, `_draw_hud`. |
| `Networking/gdl_net_movement.gd` | `GdlNetMovement` | `make_command(dt, wish, jump, crouch, yaw, pitch)` → `{seq, dt, wish, jump, crouch, yaw, pitch}`; `apply_command(body, cmd)` shared by client/server; `server_step` → snapshot `{seq, pos, vel, on_ground, crouched}`; `predict(body, cmd)`; `reconcile(body, snapshot)` drops acked cmds, teleports to the authoritative state when error > `tolerance` (0.08 m) and replays pending commands (`reruns`, `reconciliations`, `last_error`). |
| `Godot Adapters/gdl_xonotic_adapter.gd` | `GdlXonoticAdapter` | `u/from_u`, `quake_to_godot/godot_to_quake`, `register_input_map()` (creates the `gdl_*` actions), `make_material(albedo, normal, emission)`, `load_model(name)`, `list_models()`, `env_texture(name, "albedo"/"normal")`, dir constants `MODELS_DIR`, `TEX_DIR`, `ENV_TEX_DIR`. |
| `Shaders & Lighting/*.gdshader` | — | `gdl_fresnel_glow` (rim/fresnel), `gdl_fullbright` (unlit team/tracer colours), `gdl_arena_grid` (procedural panel/grid floor), plus `xonotic_originals/` (8 original `.shader` scripts kept for reference). |
| `Examples/demo_arena/demo_arena.gd` | — | Builds the whole arena at runtime (floor shader, walls, crates, ramp, platform), spawns player + 2 bots with brains, wires VFX/audio/HUD, handles respawn and weapon switching; `run_automated(seconds)` runs headless and returns `{bot_shots, bot_states, effects, sounds, player_damage_taken, player_deaths, orphans, wall_ms_per_frame, ...}`. |

## Tools and data

| File | Role |
|---|---|
| `Tools/xonotic_extract.py` | End-to-end extractor: reads a Xonotic data checkout, parses balance/physics/weapon `.cfg/.qh`, framegroups, effect definitions, copies originals, converts units to metres, writes `data/*.json` and `data/extraction_manifest.json`, converts models through `model2gltf.py`. |
| `Tools/model2gltf.py` | Standalone MD3/IQM → glTF converter (`--skin`, `--framegroups`, `--scale`): parses mesh, skeleton, vertex weights and frames (`value = offs + scl·u`), writes GLB with materials, textures, skin and named animations. Needs only the Python standard library. |
| `Tools/make_catalog.py` | Regenerates `catalog.json` from the component table. |
| `data/weapons.json` | 19 weapons: `primary`, `secondary`, `global` in metres, raw blocks in original units, `player_balance_raw`, `source`. |
| `data/effects.json` | 13 VFX presets extracted from effectinfo definitions (colours, sizes, counts, lifetimes). |
| `data/animations.json` | 31 player framegroups (name, first_frame, num_frames, fps, loop) + source. |
| `data/extraction_manifest.json` | Every extracted model/texture/sound/env texture with source path, bytes and sha256; `provenance`. |
| `Tests/run_tests.gd` | 15 suites / 202 checks: units+data, combat, movement, camera, projectiles, weapons, animation, AI, VFX, audio, HUD, networking, assets, integration, performance. |
| `Tests/check_scripts.gd` | Loads and compiles all 20 library scripts. |
