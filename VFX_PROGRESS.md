# VFX rework progress (Red Eclipse 2 inspired)

Branch: `integration/vfx` (merged into `main`) · Engine: Godot 4.8 · Status: **complete** (tests + capture pass; merged to `main`)

## Done

| Area | What was done | Where |
|---|---|---|
| Audit | Read the old `GdlVfx`: 13 presets from `data/effects.json`, no per-effect data file, no quality levels, explosions were a light + CPUParticles, no decals, no trails, the own player model blocked the first-person camera. | `VFX/gdl_vfx.gd`, `data/effects.json` |
| RE2 inventory | 254 Red Eclipse 2 effect definitions scanned from `redeclipse/base` configs (`re_base/config/fx/**`) → catalog with source, kind, sound-only flag, mapped Godot effect. | `Tools/re2_vfx_inventory.py`, `data/re2_vfx_catalog.json`, `Documentation/VFX_RE2_INVENTORY.md` |
| Licenses | RE2 code/config is Zlib; RE2 media is CC-BY-SA / mixed, so **no RE2 asset file was copied**. Effects are rebuilt procedurally (shaders + runtime decal masks). | `Licenses/RED_ECLIPSE_2.md` |
| Data-driven library | 35 named Godot effects, 162 emitters, 3 quality levels (`low`/`medium`/`high`), weapon → muzzle and weapon → trail tables. `data/vfx_library.json` holds the tables + `effects_split`, the effect bodies live in `data/vfx_effects_1.json` (explosions, muzzles, bullet impact) and `data/vfx_effects_2.json` (other impacts, smoke, fire, trails, beam, utility); `GdlVfx.load_library()` merges them in order. | `Tools/build_vfx_library.py`, `data/vfx_library.json`, `data/vfx_effects_1.json`, `data/vfx_effects_2.json` |
| Emitters (no C++ copied) | `GPUParticles3D` (additive + mix shaders), additive billboard flash, expanding ground shockwave, `OmniLight3D` fade, `Decal` (rounded / bullet hole / burn / splat masks generated at runtime), cylinder beam. | `VFX/gdl_vfx.gd`, `VFX/vfx_*.gdshader` |
| Name-based API | `play(name, pos, normal, dir, scale, tint)`, `attach_trail`, `weapon_muzzle`, `weapon_trail`, `set_quality_level`, `clear_all`; legacy `explode/impact/muzzle/sparks/beam/play_preset` kept working on the new emitters. RE2 names (`FX_P_ROCKET_DESTROY`, …) and old Xonotic aliases resolve through `resolve_name`. | `VFX/gdl_vfx.gd` |
| Quality levels | `low`: 0.4× particles, no lights/decals/shockwaves/trails/beams, max 48 live effects. `medium`: 0.75×, max 96. `high`: 1.0×, max 160. | `data/vfx_library.json`, `_build_*` in `gdl_vfx.gd` |
| Player body fix | `GdlPlayer` hides the own model from the first-person camera (`visible = false` + collision/render layers = 0 on every `VisualInstance3D`) and restores it when not human-controlled. | `Character Controllers/gdl_player.gd` |
| Gameplay wiring | Weapon system calls `vfx_muzzle_named` / `vfx_trail`; demo arena passes the per-weapon names from the library. | `Weapons & Combat/gdl_weapon_system.gd`, `Examples/demo_arena/demo_arena.gd` |
| Showcase | Lobby with labelled stations, camera focus, labels on/off, player first/third-person setup, auto-cycle. | `VFX/gdl_vfx_showcase.gd`, `VFX/vfx_showcase.tscn` |
| Visual verification | 17 screenshots in a real window (Xvfb + Vulkan mobile on llvmpipe), every one inspected; pixel stats + frame times recorded in a capture report. The 17 PNGs and the contact sheet were kept local (not pushed). | local capture script + `Tests/Visual/vfx/*.png` |
| Performance | Headless benchmark: ~0.37–0.40 ms per `play()` at high quality, 300 legacy calls ≈ 100 ms. | `Tests/vfx_benchmark.gd`, `Tests/vfx_benchmark.json` (results recorded locally) |
| Tests | Whole suite `Tests/run_tests.gd`: 222 pass / 0 fail. Of these 14 are `vfx_library` checks; the same 14 run standalone via `Tests/vfx_library_tests.gd` (14/14 pass, no asset dependency). The 222 number is the entire project suite, not VFX-only. | `Tests/run_tests.gd`, `Tests/vfx_library_tests.gd` |

## Capture notes (what the inspection found and what was fixed)

- First pass: additive colours clipped to white → intensities lowered (glow 1.35, additive particles 1.7, shockwave 1.7, beam 2.0) and gradients re-tuned.
- Lightning, flashes and shockwaves were driven by Tweens that ignored slow software frames; they are now driven in `GdlVfx._process` together with particles, and capture uses `GdlVfx.speed_scale` to freeze transient effects at the right phase.
- Flash quads were clipped by the wall plane → flash offset along the surface normal.
- Smoke was one round blob → more puffs, smaller start size, wider spread.
- Labels overlapped in the overview → labels kept only on floor stations.
- Third-person player framing moved closer; first-person shot confirms the body no longer blocks the view.

## Not done / limits

- Performance was measured headless (CPU-side spawn cost) and with software Vulkan (llvmpipe): **no real-GPU frame-time numbers**. The `frame_ms` values in `capture_report.json` are software-render timings, not FPS.
- No Red Eclipse 2 textures/sounds were imported (license and format reasons); RE2 effects are matched by name, role and tuning, not by identical bitmaps.
- 34 RE2 effect definitions are sound-only and are listed as `sound_only` in the catalog; they have no visual effect.
- Trails/beams are excluded at `low` quality by design.
- Shotgun/rifle muzzle and fire-burn close-ups still read as a bright core at the captured early frame; a second capture at +0.2 s was not taken.
- Before/after screenshots (17 each, 720x405) under `Tests/Visual/vfx_before/` and `Tests/Visual/vfx/` are kept **local** (not pushed, ~2.5 MB total); the capture script `Tests/Visual/vfx_capture.gd` and its report are pushed. The helper generators (`Tools/build_vfx_library.py`, `Tools/re2_vfx_inventory.py`) are also pushed. The 17 PNGs are software-rendered (llvmpipe); `frame_ms` are software timings, not GPU FPS.
- `data/re2_vfx_catalog.json` is stored as a slim alias table (name / type / mapped_effect); the full per-effect table (file, parent, parts, colours) is in `Documentation/VFX_RE2_INVENTORY.md`.

## Round 2 (distinct explosions, stronger smoke/muzzle, weapon in hand)

- Each explosion now emits an extra **debris** particle burst (larger chunks, heavy gravity) in addition to fire, sparks and smoke; `smoke` amounts/sizes/grow increased; `muzzle` flashes enlarged (1.4x size, 1.25x light) with more sparks and thicker smoke; additive/mix shader intensities raised.
- `GdlPlayer` now attaches a view model of the current weapon (`weapon_<id>.glb`) to the camera in first person and to the body otherwise, updating on `weapon_changed`, so the weapon is visible in hand.
- Before/after capture sets stored under `Tests/Visual/vfx_before/` and `Tests/Visual/vfx/` (17 shots each, 720x405) plus `capture_report.json` (local only, not pushed).
- Tests still pass: `run_tests.gd` 222/0, `vfx_library_tests.gd` 14/14.
- `data/vfx_library.json` (tables + aliases) was pushed; `data/vfx_effects_1.json` and `data/vfx_effects_2.json` remain local and can be regenerated with the pushed `Tools/build_vfx_library.py` (which now includes the debris emitter and strengthened smoke/muzzle).
