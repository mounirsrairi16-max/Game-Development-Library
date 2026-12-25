# 02 — Units, physics and conversion rules

## Unit contract

| Quantity | Xonotic (u) | Godot (m) |
|---|---|---|
| Length scale | 1 u | `GdlUnits.SCALE = 0.03125` (1/32 m) |
| Gravity | 800 u/s² | 25 m/s² |
| Max run speed | 360 u/s | 11.25 m/s |
| Jump velocity | 260 u/s | 8.125 m/s |
| Stop speed | 100 u/s | 3.125 m/s |
| Step height | 31 u | 0.96875 m |
| Eye height (standing) | 50 u | 1.5625 m |
| Player hull | 32 × 32 × 56 u | 1.0 × 1.0 × 1.75 m (capsule radius 0.45) |
| Crouch hull height | 32 u | 1.0 m |
| Axes | X forward, Y up, Z right (Quake) | Godot Y-up; horizontal = X/Z; `quake_to_godot(q) = (q.x, q.z, -q.y) * SCALE` |

Any field whose name contains `speed`, `radius`, `force`, `range`, `jumpvelocity`, `stopspeed`,
`maxspeed` or `stepheight` was multiplied by `0.03125` when written to `data/*.json`; damage, time,
health, angles and factors stay unchanged. The raw values are kept beside each converted block.

## Physics functions (`Physics/gdl_physics.gd`)

- `solve_ground_friction(v, friction, stopspeed, dt)` — Quake `SV_Friction`: control = max(v_xy, stopspeed),
  drop = control · friction · dt; the horizontal speed is reduced toward zero, clamped at 0 (it never
  reverses the velocity).
- `accelerate(v, wishdir, wishspeed, accel, dt)` — `SV_Accelerate`: adds `accel·wishspeed·dt` along
  `wishdir`, limited so the projection onto `wishdir` never exceeds `wishspeed`.
- `pm_accelerate(v, wishdir, wishspeed, wishspeed0, accel, accelqw, stretch, sidefric, …)` — the
  DarkPlaces air-accelerate family (Q3 mode, QW mode with `accelqw` stretch factor, sideways friction).
- `cpm_aircontrol(v, wishdir, wishspeed, movity, maxspeed, aircontrol, power, penalty, dt)` — CPMA
  air control used by Xonotic when `sv_aircontrol > 0`.
- `clip_velocity(v, normal)` — removes the velocity component that enters a plane.
- `ray_query(space, from, to, mask)` — `intersect_ray` wrapper returning `{}` or the hit dictionary;
  used by hitscan, melee, line-of-sight and projectiles.
- `splash_query(space, origin, radius, mask)` — `intersect_shape` sphere query; used by explosions.
- `toss_step(...)` — simple `MOVETYPE_TOSS` step for items/gibs.

Movement (`GdlPlayerMovement.step`) order per tick, as in `SV_WalkMove` + `PM_PlayerMove`:
crouch/uncrouch → jump → (ground) friction + accelerate / (air) PM_Accelerate + CPM air control →
gravity → collide & slide with up to 4 clip planes → if a wall was hit while walking: `_try_step_up`
(move up `step_height`, forward `v·dt + radius`, down, keep the higher floor) → ground state, landing
signal, footsteps.

## Godot collision layers

`LAYER_WORLD = 1`, `LAYER_PLAYER = 2`, `LAYER_BOT = 4`, `LAYER_PROJECTILE = 8`, `LAYER_PICKUP = 16`;
`MASK_SOLID = MASK_SHOOTABLE = 7` (world + players + bots). A movement body uses layer 2 and mask 7.

## Value equivalence checks in the suite

The test suite asserts the converted values directly: gravity 25, max speed 11.25, jump apex
≈ 1.32 m (v²/2g = 8.125²/50), acceleration to max speed in < 0.5 s, friction stop from 11.25 m/s in
≈ 0.6 s, step up 0.5 m onto a box (step height 0.97 m) and not 1.2 m, air-strafe speed gain on a
jump, wall collision stopping the body.
