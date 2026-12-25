# Game-Development-Library (GDL)

Reusable **Godot 4** game-development library built from one source: **Xonotic**
(`https://github.com/xonotic/xonotic`, data `xonotic-data.pk3dir`).

It contains re-implemented systems (GDScript 4), extracted game data (JSON, already converted to
metres), converted art (GLB models, PNG textures, OGG/WAV sound) and the original art files.
Every component is documented and indexed; every tested component was run in Godot 4.8 headless.

- Index: [`MASTER_INDEX.md`](MASTER_INDEX.md) · [`catalog.json`](catalog.json)
- Tests: **208 passed / 0 failed** in 7.6 s (`Tests/run_tests.gd`, log in `Tests/last_run.log`, statistics in `Tests/test_stats.json`)
- Assets: 21 GLB, 62 PNG textures, 12 env textures, 183 sounds audited in Godot 4.8 headless with **0 problems** (`Tests/check_assets.gd`, `Tests/asset_audit.json`)
- Release: **v1.0.0-xonotic** (binary asset zips) — layout in [`PUBLISH_STATUS.md`](PUBLISH_STATUS.md)
- License: **GPL-3.0-or-later** (Xonotic code and assets) — see [`LICENSE`](LICENSE) and [`Licenses/XONOTIC_GPL.md`](Licenses/XONOTIC_GPL.md)

## Use it

1. Copy this folder (or only the packages you need) into your Godot 4 project, or open it directly.
2. Run `godot --headless --path . --import` once so Godot imports the GLB/PNG/OGG assets.
3. Look up the system in `catalog.json`, read its `usage` and `files`.
4. Run `Tests/run_tests.gd` to confirm the package works in your Godot version.

Playable demo: `Examples/demo_arena/demo_arena.tscn` (WASD + mouse, LMB fire, RMB secondary,
1–9 weapons, Space jump, Ctrl crouch — a lobby arena with two bots, HUD, VFX and sound;
`run_automated(10.0)` runs the same arena headless and returns statistics).

## Commands

```
godot --path . --import                                          # import assets
godot --headless --fixed-fps 60 --path . -s Tests/run_tests.gd   # test suite
godot --headless --path . -s Tests/check_scripts.gd              # compile check (23 scripts)
godot --headless --path . -s Tests/check_assets.gd               # asset audit
python Tools/verify_manifest.py                                    # manifest SHA-256 check
python Tools/xonotic_extract.py --help                           # re-extract from a Xonotic checkout
```

## What is inside

| Area | Delivered |
|---|---|
| Core Systems | units (1 u = 1/32 m), damage info, health/armor (Xonotic armor 70 % block), weapon def + DB |
| Character Controllers | Quake/Xonotic PM_ movement (walk, run, friction, accelerate, jump, crouch, air control, air strafe, step-up), camera, player |
| Weapons & Combat | 19 weapons with primary/secondary, hitscan, pellets, melee swing, projectiles, bounce, explosions + splash + knockback, mines, hook, porto, electro combo, vortex zoom, rifle burst, dry fire |
| Physics | GdlPhysics: friction, accelerate, PM_Accelerate, CPM air control, splash query, ray query, layers |
| AI | waypoint graph with A*, bot brain (patrol, chase, aim, fire, LOS) |
| Animations | 29 named clips baked into `player_erebus.glb` (from Xonotic framegroups) + clip driver |
| 3D Models & Assets | 21 GLB (19 weapons, player Erebus, LOD2), skin textures, original MD3/IQM files |
| Materials & Textures | 62 weapon/player textures + 6 environment materials (albedo + normal) |
| Shaders & Lighting | 3 GDScript shaders + 8 original Xonotic shader scripts |
| VFX | 13 data-driven presets from `data/effects.json` |
| Audio | 183 sounds + pooled manager |
| UI & HUD | full drawn HUD bound to a player |
| Networking | prediction + reconciliation (machine-independent deterministic replay) |
| Godot Adapters | unit/angle conversion, input map, loaders |
| Documentation / Examples / Licenses / Tests | see the folders |

Status and excluded systems: [`Documentation/06_ROADMAP_AND_LIMITS.md`](Documentation/06_ROADMAP_AND_LIMITS.md) and [`Documentation/07_COMPLETENESS_AUDIT.md`](Documentation/07_COMPLETENESS_AUDIT.md).
