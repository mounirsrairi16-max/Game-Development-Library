# 06 — Limits, honest status and roadmap

## Honest status per area

| Area | State |
|---|---|
| Movement, physics, camera | Complete, tested (values converted from `physics.cfg`) |
| Health/armor/damage/death/respawn | Complete, tested |
| 19 weapons | All fire and consume the right ammo (tested). All archetypes (hitscan, pellets, melee, burst, projectile, bounce, splash, mine, hook, porto, electro combo, zoom) tested. Per-weapon exotic sub-modes (e.g. fireball secondary BFG, vortex charge, crylink link-join) are **not** separately implemented/tested. |
| Projectiles | Tested (direct, splash, edge, knockback, bounce, lifetime, sticky/proximity mine) |
| AI | Waypoint A* + chase/aim/fire bot tested; **no** Xonotic waypoint files (`.waypoints`) imported, no jump-pad/rocket-jump pathing, no item pickup goals |
| Animation | 29 real clips play through the driver; **no** upper-body overlay/blending from the Xonotic animation config, no third-person weapon bone attachment from original tags |
| VFX | 13 presets loaded from Xonotic effect data; rendered with Godot primitives (mesh flash, particles, light) — the original Xonotic particle scripts are not converted 1:1 |
| Audio | 183 original sounds played through a pool; **no** looping/looping-with-fade handling of Xonotic sound channels |
| HUD | Functional Canvas HUD; the Xonotic HUD skin/`.cfg` layout is not reproduced |
| Networking | Prediction + reconciliation math tested in one process; **no** ENet transport, snapshot delta compression, lag compensation or server browser |
| Maps / environments | Not extracted (Xonotic `.bsp`/`.map` maps are not converted). The demo arena is built at runtime. 6 environment materials only |
| Menus | Not built |
| Items / pickups / health packs / armor shards / powerups | Not implemented (sounds and textures exist) |
| Vehicles, CTF, Domination, Keyhunt | Not extracted |
| Godot versions | Tested on 4.8 only. Requires 4.x with typed GDScript (4.2+). |

## Known technical limits

- `GdlWeaponDB.get_def()` measures ~0.8 ms per lookup in the headless suite; acceptable now, should
  be cached per weapon in the future.
- Godot treats Variant-inference warnings as errors: keep explicit types on `var` when the right side
  is a Dictionary value.
- The networking test needs the server body in its own collision layer (a server and a client body
  must not collide with each other) — see `Tests/run_tests.gd` suite 10.
- Visual output was never rendered to a window in this environment (headless only): shaders, HUD and
  VFX need one visual pass in the editor.

## Next steps (priority order)

1. Visual pass in the Godot editor (shaders, HUD, VFX, Erebus model/animations) with screenshots.
2. Extract and convert more player/weapon models, item models and textures from the data repo.
3. Implement pickups/items and the remaining weapon sub-modes from the `.qh` sources.
4. Third-person weapon attachment using the original tags; upper-body animation layers.
5. ENet multiplayer sample on top of `GdlNetMovement` (two processes) + snapshot delta.
6. Convert one Xonotic map to glTF/Godot (BSP → meshes/collision) and store it as an environment package.
