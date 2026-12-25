# 04 — Test report

Engine: **Godot 4.8.stable.official** (headless, Linux). Command:

```
godot --headless --fixed-fps 60 --path Game-Development-Library -s Tests/run_tests.gd
```

Last run: **202 passed, 0 failed**, 7.6 s, exit code 0, no script errors. Raw log: `Tests/last_run.log`.
Compile check (`-s Tests/check_scripts.gd`): 20 scripts, 20 ok, 0 failed.

| Suite | Checks | Verified results (numbers from `Tests/last_run.log`) |
|---|---:|---|
| `units/data` | 13 | 1 u = 0.03125 m; gravity 25 m/s²; maxspeed 11.25; eye height 1.5625; move params g=25, ms=11.25, jv=8.125; 19 weapons loaded; blaster speed 187.5 m/s, damage 20, refire 0.7 s; shotgun 12 pellets, melee range 3.75 m; machinegun sustained damage 6; electro combo radius 9.375 m |
| `combat` | 8 | 50 dmg → armor −35, health −15 (70 % armor block); result dict `{health, armor, killed, ignored}`; lethal clamps health to 0; `died` emitted once; `reset()` → 100/0; health cap 200; armor cap 200; heal ignores overflow |
| `movement` | 13 | Body rests at y≈0; run reaches 11.25 m/s (3 s → 33.4 m); friction stops in 23 frames; jump apex 1.254 m and lands; crouch flag + stand up; air-strafe 11.25 → 16.02 m/s over 37 frames; step up onto a 0.5 m box and stays on top (y=0.501); wall blocks the body (z=30.70, wall face 30.25) |
| `camera` | 10 | Yaw 0 = −Z, yaw −90° = +X; mouse motion turns the view; pitch clamped ±89°; punch set and decays; zoom FOV 35 and unzoom 90; normalized aim direction |
| `projectile` | 9 | Devastator spawns 1 rocket; direct hit 80 dmg (hp 20); nearby target takes 48.2 splash; knockback moves a body 0.27 m; mortar bounces (vy after 3.96); projectile expires after its lifetime; mine sticks to the floor; mine detonates when an enemy enters its proximity radius; mine explosion → hp 67.1 |
| `weapons` | 45 | blaster fires, refire blocks immediate second shot; shotgun uses 1 shell, pellets deal 8 dmg on this hit (≤ 48), melee 70 dmg at 2 m without shells; machinegun uses 1 bullet, 6 dmg first shot; vortex uses 6 cells, 80 dmg; rifle secondary = 4-hit burst, 80 dmg; blaster secondary returns to previous weapon; vortex secondary toggles zoom; electro bolt launched, second shot detonates it (combo detonated=1, exploded=1, cells 56→52, radius 9.375 m) and secondary launches 3 balls; ammo use per weapon fire (mortar 2, devastator 4, hagar 1, crylink 3, seeker 1, arc 6, hlac 1, vaporizer 10, minelayer 4, hook fuel 5); tuba has no fire mode; dry fire emits `dry_fire`; `next_weapon`; unowned weapon cannot be selected |
| `animation` | 26 | `player_erebus.glb` loads, has `AnimationPlayer` + `Skeleton3D`, 29 clips (incl. idle, run, jump, strafeleft/right, runbackwards, duckidle, dieone); driver maps state → clip (idle, run, runbackwards, strafes, jump, duckidle, duckwalk, dieone); `update()` plays run and crossfades to idle; `play_one_shot('painone')` returns to idle; death plays dieone |
| `ai` | 10 | Rectangle graph 17 waypoints; A* path 3 nodes / 39.6 m; `find_path` world points; nearest waypoint; bot acquires enemy, enters CHASE/ATTACK, fires 5 shots, moves 3.08 m, hits the enemy (hp 0, 1 death); 7 path replans |
| `vfx` | 9 | 13 presets loaded; `explode`, `impact` (flash + sparks), `muzzle`, `sparks` (12 particles), `beam`, `play_preset('laser_impact')`; unknown preset false; `effects_spawned` = 7 |
| `audio` | 5 | Bank indexes 182 sound streams; resolves first sound (`rocket_det`); `play()` → AudioStreamPlayer playing; `play_at()` → AudioStreamPlayer3D playing; unknown names reported in `missing` |
| `hud` | 8 | Binds to player; snapshot 100/0; shows blaster with ∞ ammo; crosshair gap 4 → 16.1 with movement; `notify()` queues a message; damage → health 70, flash 0.96 |
| `networking` | 9 | 30 predicted/simulated commands; client == server (err 0.00000 m); stale snapshot (seq 20) → correction, err 2.225 m; 10 unacknowledged commands replayed; client matches server again (0.00000 m); in-sync snapshot → no correction; pending buffer drained; diverged client (3 m) snapped back to 0.00000 m; reconciliation counter 2 |
| `assets` | 22 | 21 GLB present and all load; player 29 anims, 60 bones, skinned mesh; 12 env textures + resolver; 57 textures; 162 OGG sounds; 4 data files; originals kept; `load_model` returns a scaled visual with meshes; 21 input actions created (`gdl_forward` = W + Up); material builder; Quake→Godot axis conversion and round trip; 3 GDL shaders |
| `integration` | 13 | `demo_arena.tscn` loads; player + 2 bots with brains; HUD/VFX/audio present; animated Erebus attached; camera active; in an 8 s automated match: 78 effects, 40 sounds, bots fired 20 shots (both in ATTACK state), player took 360 dmg and died 3 times (respawn works), 132 nodes, 0 orphans; second round also 0 orphans |
| `performance` | 2 | `step()` 0.040 ms per 60 Hz tick (600 steps); `GdlWeaponDB.get_def` 0.83 ms/lookup (10 000 lookups) |

## Bugs found by the tests and fixed (real evidence the suite exercises the code)

- Movement was solved in the wrong plane and friction could reverse velocity → fixed (X/Z plane, clamp at 0).
- `GdlPlayer` moved the body twice per frame → the body is now the single source of truth.
- IQM animation decoding produced wrong poses → frame decoding rewritten (`value = offs + scl·u`) and DarkPlaces framegroups override the IQM clip list.
- Projectile bounce only slid along the surface → DarkPlaces reflection formula.
- Shotgun melee fan aimed upward → symmetric vertical arc around the crosshair.
- Electro bolts were not registered as electro → no gravity/bounce/combo.
- Rifle secondary was treated as a zoom → only vortex zooms.
- Step-up left the capsule on the ledge corner → the forward step adds one capsule radius.
- Networking test bodies collided with each other → server body moved to its own layer.

## What was NOT tested

- **Visual output in a window**: all runs are headless (`--headless`). Shaders, HUD drawing, VFX
  looks and textures were loaded and instantiated, but no frame was rendered to a screen.
- **Human play feel** (mouse sensitivity, recoil balance, fun).
- **Real networked play** (two processes over ENet): only prediction/reconciliation math was
  exercised in one process, with commands fed directly.
- **Godot versions other than 4.8.**
- **Per-weapon damage parity for every weapon**: every weapon fires and consumes its ammo, the
  main archetypes are numerically asserted (blaster 20, shotgun ≤ 48 + melee 70, vortex 80, rifle
  burst 80, electro combo, devastator 80 + splash), the others are covered by fire + ammo checks.
- **Mobile/low-end performance** and export templates.
