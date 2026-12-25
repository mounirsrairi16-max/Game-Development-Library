# 07 — Completeness audit (Xonotic phase)

Audit date: 2026-12-25 · Engine: Godot 4.8.stable headless · Scope: the 21 components declared in
`catalog.json` and every extracted asset.

**Rules used:** a component is *complete* only when (a) every file it needs is in the library,
(b) its dependencies resolve inside the library (no external file, no file outside the library
folder), (c) it loads in a clean import of the project, and (d) a real check in
`Tests/run_tests.gd` executed it. Otherwise it is *partial* (with the missing item named).
Systems that Xonotic has and this phase did not extract are *excluded* and listed with reasons in
`06_ROADMAP_AND_LIMITS.md` §2.

## 1. Systems (code) — 21 components

| # | Component | Files | Dependencies (all inside the library) | Proof | Status |
|---|---|---|---|---|---|
| 1 | Units & unit contract | `Core Systems/gdl_units.gd` | — | suite `units/data` (13) | **complete** |
| 2 | Health / armor / damage / death | `gdl_damage_info.gd`, `gdl_combatant.gd` | units | suite `combat` (8) | **complete** |
| 3 | Weapon definitions + DB | `gdl_weapon_def.gd`, `gdl_weapon_db.gd`, `data/weapons.json` | units | `units/data`, `weapons` | **complete** |
| 4 | Physics | `Physics/gdl_physics.gd` | units | `movement`, `projectile`, `weapons` | **complete** |
| 5 | Player movement | `gdl_move_params.gd`, `gdl_player_movement.gd` | physics | suite `movement` (13) | **complete** |
| 6 | Camera | `gdl_camera_controller.gd` | units | suite `camera` (10) | **complete** |
| 7 | Player assembly | `gdl_player.gd` | 2,3,5,6,8,12,13,14 | `animation`, `integration` | **complete** |
| 8 | Weapon system (19 weapons) | `gdl_weapon_system.gd`, `data/weapons.json` | 2,3,4,5,6,9,10,12,13 | suite `weapons` (46) | **complete** (within scope; exotic sub-modes excluded) |
| 9 | Projectiles / explosions | `gdl_projectile.gd` | 4,2,10 | suite `projectile` (9) | **complete** |
| 10 | VFX | `gdl_vfx.gd`, `data/effects.json` | — | suite `vfx` (9) | **complete** (procedural visuals, not 1:1 Xonotic particles) |
| 11a | Waypoint graph (A*) | `gdl_waypoint_graph.gd` | — | suite `ai` (10) | **complete** |
| 11b | Bot brain | `gdl_bot_brain.gd` | 7,5,11a | `ai`, `integration` | **complete** |
| 12 | Audio | `gdl_audio_manager.gd`, `Audio/xonotic/**` (183 files) | — | `audio` (7), `assets`, `integration` | **complete** (one-shot + loop) |
| 13 | HUD | `gdl_hud.gd` | 2,3 | `hud` (8) | **complete** (own drawn HUD, not the Xonotic skin) |
| 14 | Animation driver | `gdl_anim_driver.gd`, `data/animations.json` | `player_erebus.glb` | suite `animation` (29) | **complete** (one-shots wired to fire/pain; upper-body layers excluded) |
| 15 | Networking | `gdl_net_movement.gd` | 5 | suite `networking` (9) | **partial** — prediction + reconciliation complete and tested; transport (ENet) excluded, see 06 §2 |
| 16 | Godot adapters | `gdl_xonotic_adapter.gd` | — | `assets`, `integration` | **complete** |
| 17 | Shaders | `Shaders & Lighting/*.gdshader` (3) | — | `assets` (load), demo arena | **partial** — loads as `Shader`; visual look NOT verified in a window (headless only) |
| 18 | 3D models | `3D Models & Assets/xonotic/**` | Godot glTF import | `assets`, `animation`, `check_assets` | **complete** for the selected set (21 GLB); more Xonotic models excluded |
| 19 | Textures & env materials | `Materials & Textures/xonotic/**` | Godot PNG import | `assets`, `check_assets` | **complete** for the selected set (62 + 12); more excluded |
| 20 | Demo arena | `Examples/demo_arena/*`, `project.godot` | all above | `integration` (13), `performance` (2) | **complete** (headless run; not visually played) |

The two *partial* rows are limits of this environment, not missing files: the shader code needs a
rendered frame to be judged, and the network transport was explicitly excluded from scope.

### What was completed in this audit (started but unfinished before)

| Item | Before | Now |
|---|---|---|
| Previous-weapon input | `gdl_prev_weapon` called `next_weapon()` | `GdlWeaponSystem.prev_weapon()` + test |
| Animation one-shots on the real player | driver had `play_one_shot`, nobody called it | `GdlPlayer` plays `shoot`/`melee` on fire, `painone` on damage + 2 tests |
| Death while a one-shot is active | blocked `dieone` | one-shot cleared on death + test |
| Looping sounds | documented as supported, not implemented | `loop=true` on `play()`/`play_at()` + 2 tests |
| Weapon textures (mortar sight, vaporizer) | 2 GLB materials had no texture | shader-name aliases + 2 GLB re-converted + 5 PNG added |
| VFX cleanup | timer lambdas / freed-node errors | `weakref` + `_process` expiry, 0 script errors |
| Demo respawn timer | lambda fired after the arena was freed | child `Timer` node |
| Extraction manifest | stale sizes on 2 GLB, no hashes | size + SHA-256 for 278/278 files, verified |

## 2. Assets — every file inspected in Godot 4.8 (`Tests/check_assets.gd`, `Tests/asset_audit.json`)

| Group | Count | Integrity check | Result |
|---|---:|---|---|
| GLB models | 21 | load, instantiate, meshes/surfaces/vertices/triangles, skeleton, animations, every material has albedo | 0 problems |
| Weapon/player textures | 62 | load as Texture2D, dimensions 16–2048 px, 82.2 MB | 0 problems |
| Environment textures | 12 | load as Texture2D (6 albedo + 6 normal) | 0 problems |
| Sounds | 183 | load as AudioStream, length > 0, 362.0 s total (162 OGG + 21 WAV) | 0 problems (2 harmless Ogg comment warnings) |
| GDL shaders | 3 | load as Shader, non-empty code | 0 problems (visual look unverified) |
| Original shaders | 8 | non-empty text | 0 problems |
| Originals (MD3/IQM/skin) | 23 | valid magic: 7 IQM `INTERQUAKEMODEL` (5 of them under `.md3` names, as in Xonotic), 16 MD3 `IDP3`, 2 skin text files | 0 problems |
| Data files | 4 | JSON parsed: 19 weapons, 13 effect presets, 31 animation groups, manifest 278 entries | 0 problems |
| Manifest SHA-256 | 278 | `Tools/verify_manifest.py`: file exists, size equals manifest, SHA-256 equals manifest | 278/278 ok |

Original quality was kept: no model, texture or sound was simplified, downscaled or generated; the
two re-converted weapon GLBs now carry their real Xonotic textures; originals sit untouched in
`3D Models & Assets/xonotic/original/` and `Shaders & Lighting/xonotic_originals/`.

## 3. Import and reuse in a new Godot project — verified on the published copy

See `PUBLISH_STATUS.md` for the publication layout and `Tests/clean_project_check.log` for the
transcript of this verification, done on files downloaded from GitHub only:

1. Clone `https://github.com/mounirsrairi16-max/Game-Development-Library`.
2. `python3 Tools/fetch_release_assets.py` → downloads `GDL_3D_models.zip` and
   `GDL_materials_textures.zip` from the `v1.0.0-xonotic` release, checks their SHA-256 and extracts
   them into the clone root (prints `ASSETS_READY`).
3. `godot --headless --path <clone> --import` → exit 0.
4. `godot --headless --path <clone> -s Tests/check_scripts.gd` → 23 ok / 0 bad.
5. `godot --headless --fixed-fps 60 --path <clone> -s Tests/run_tests.gd` → 208 PASS / 0 FAIL, exit 0
   (the integration suite inside it runs the demo arena automated match: bots fire, effects and sounds
   play, 0 orphans, second round).
6. `godot --headless --path <clone> -s Tests/check_assets.gd` → 0 problems.
7. `godot --headless --fixed-fps 60 --path <clone> Examples/demo_arena/demo_arena.tscn --quit-after 600`
   → scene runs 600 frames headless, exit 0.
8. `python3 Tools/verify_manifest.py` → 278/278 ok.

Every `res://` path used by the code is inside the library folder (`data/*.json`, `Audio/xonotic/`,
`3D Models & Assets/xonotic/models/`, `Materials & Textures/xonotic/`, `Shaders & Lighting/`); no
file outside the library is required.
