# 06 — Limits, honest status and roadmap

Scope of this phase (Xonotic as the first source): **what was extracted and re-implemented is
complete and tested; what was left out is listed explicitly with the reason** (see section 2 and
`07_COMPLETENESS_AUDIT.md`). Xonotic is a full game engine + game; copying all of it is not the goal.

## 1. Honest status per area

| Area | State |
|---|---|
| Movement, physics, camera | Complete, tested (values converted from `physics.cfg`) |
| Health/armor/damage/death/respawn | Complete, tested |
| 19 weapons | All fire and consume the right ammo (tested). All archetypes (hitscan, pellets, melee, burst, projectile, bounce, splash, mine, hook, porto, electro combo, zoom) tested. Per-weapon exotic sub-modes are excluded (section 2). |
| Projectiles | Tested (direct, splash, edge, knockback, bounce, lifetime, sticky/proximity mine) |
| AI | Waypoint A* + chase/aim/fire bot tested; no Xonotic `.waypoints` files imported, no jump-pad/rocket-jump pathing, no item pickup goals |
| Animation | 29 real clips play through the driver; `shoot` / `melee` / `painone` one-shots are triggered by `GdlPlayer` (tested); no upper-body overlay layers, no third-person weapon bone attachment from original tags |
| VFX | 13 presets loaded from Xonotic effect data; rendered with Godot primitives (mesh flash, particles, light) — the original Xonotic particle scripts are not converted 1:1 |
| Audio | 183 original sounds played through a pool; one-shot and looping playback (`loop=true`, tested); no Xonotic multi-channel/loop-fade mixing bus |
| HUD | Functional Canvas HUD; the Xonotic HUD skin/`.cfg` layout is not reproduced |
| Networking | Prediction + reconciliation math tested in one process; **no** ENet transport, snapshot delta compression, lag compensation or server browser |
| Maps / environments | Not extracted (Xonotic `.bsp`/`.map` maps are not converted). The demo arena is built at runtime. 6 environment materials only |
| Menus | Not built |
| Items / pickups / health packs / armor shards / powerups | Not implemented (sounds and textures exist) |
| Vehicles, CTF, Domination, Keyhunt | Not extracted |
| Godot versions | Tested on 4.8 only. Requires 4.x with typed GDScript (4.2+). |

## 2. Excluded systems and why (documented decision)

| Xonotic system | Why it is not in this library |
|---|---|
| Maps / BSP worlds, `func_*` entities, map scripts | Xonotic maps are compiled Quake BSP with DarkPlaces extensions and per-map entity logic. A faithful conversion needs a BSP + entity + lightmap pipeline; a partial converter would produce broken maps, so none was shipped. The demo arena builds its level at runtime from Godot primitives. |
| Game modes (DM variants, CTF, Domination, Keyhunt, Race, Onslaught, ...) | Game rules on top of the engine; the library ships the reusable systems (movement, weapons, combat, AI) and one DM-style demo, not every Xonotic mode. |
| Vehicles | Game-specific entity code tied to maps and models that were not extracted. |
| Pickups / items / powerups | Needs item models and map entity logic (excluded above); sounds and textures exist only as assets. |
| Menus / HUD skin (`.cfg` layout, `hud*.qc`) | Xonotic's menu and HUD skin system is tightly coupled to its own UI script runtime. The HUD component is a reusable Canvas HUD instead. |
| ENet transport, delta snapshots, lag compensation, server browser | The network protocol depends on Xonotic's engine. The library keeps the reusable part: deterministic input commands, prediction and reconciliation (tested). |
| Weapon exotic sub-modes (fireball secondary/charge, vortex charge, crylink link-join, arc overheat visuals, etc.) | Each is a small per-weapon rule in QuakeC. The library implements every firing archetype and all 19 weapons' primary/secondary fire paths; exotic extras were excluded to keep the weapon system testable and readable. |
| Xonotic map waypoint files (`.waypoints`) | Binary editor format tied to the map graph; the library ships its own waypoint graph (A*) that a project can fill from any source. |
| Upper-body animation layers, weapon bone attachment | Needs the view-model / player tag system of DarkPlaces; the baked clips and the one-shot logic are included. |
| Sound channel/loop-fade mixing from `sound.cfg` | Godot's mixer replaces the DarkPlaces sound engine; one-shot + loop are supported. |
| Other Xonotic player models, item/world models, map textures | Only the selected set was converted (Erebus + LOD2, 19 view models, 62 textures, 12 env textures, 183 sounds). More can be added with `Tools/xonotic_extract.py`; they were not needed for the tested systems. |

## 3. Known technical limits

- `GdlWeaponDB.get_def()` measures ~0.8 ms per lookup in the headless suite; acceptable now, should
  be cached per weapon in the future.
- Godot treats Variant-inference warnings as errors: keep explicit types on `var` when the right side
  is a Dictionary value.
- The networking test needs the server body in its own collision layer (a server and a client body
  must not collide with each other) — see `Tests/run_tests.gd` suite 10.
- Visual output was never rendered to a window in this environment (headless only): shaders, HUD and
  VFX need one visual pass in the editor.
- The headless log ends with `WARNING: N ObjectDB instances were leaked at exit` and `ERROR: 4
  resources still in use at exit`; these come from Godot's exit cleanup of static caches and did not
  accompany any SCRIPT ERROR line. `Tests/check_assets.gd` prints two harmless `Invalid comment in
  Ogg Vorbis file` warnings for the two Sony-encoded beam sounds; both streams load.
- Binary assets larger than the commit path limit live in the GitHub **Release** assets, not in the
  git tree: `3D Models & Assets/xonotic/models/` (GLBs + PNG copies) and
  `Materials & Textures/xonotic/` (62 textures + 12 env PNGs). Everything else (code, data, tools,
  tests, docs, audio, originals) is in the repository tree. `PUBLISH_STATUS.md` explains the layout.

## 4. Next steps (priority order)

1. Visual pass in the Godot editor (shaders, HUD, VFX, Erebus model/animations) with screenshots.
2. Extract and convert more player/weapon models, item models and textures from the data repo.
3. Implement pickups/items and the remaining weapon sub-modes from the `.qh` sources.
4. Third-person weapon attachment using the original tags; upper-body animation layers.
5. ENet multiplayer sample on top of `GdlNetMovement` (two processes) + snapshot delta.
6. Convert one Xonotic map to glTF/Godot (BSP → meshes/collision) and store it as an environment package.
