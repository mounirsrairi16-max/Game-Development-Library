# Publish status — Xonotic source phase

Last published: 2026-12-25.

- Repository: https://github.com/mounirsrairi16-max/Game-Development-Library (branch `main`)
- Release: https://github.com/mounirsrairi16-max/Game-Development-Library/releases/tag/v1.0.0-xonotic

## What is in the git repository (`main`)

Everything except the two large binary groups:

| Path | Content |
|---|---|
| `AI/`, `Animations/`, `Audio/` (incl. `Audio/xonotic/`), `Character Controllers/`, `Core Systems/`, `Godot Adapters/`, `Networking/`, `Physics/`, `Shaders & Lighting/`, `UI & HUD/`, `VFX/`, `Weapons & Combat/` | GDScript systems, shaders and adapters |
| `Examples/demo_arena/` | Playable demo scene and its script |
| `Tests/` | `run_tests.gd` (208 checks), `check_scripts.gd`, `check_assets.gd`, `last_run.log`, `test_stats.json`, `asset_audit.json`, `clean_project_check.log` |
| `Tools/` | Source extractors, converters, manifest/catalog generators, `fetch_release_assets.py` |
| `data/` | Weapons, effects, animations JSON and `extraction_manifest.json` (278 files + sizes + SHA-256) |
| `Documentation/`, `MASTER_INDEX.md`, `README.md`, `catalog.json`, `Licenses/`, `LICENSE` | Docs, index and license texts |
| `Audio/xonotic/` | 183 Ogg/WAV sounds (7 MB) |
| `3D Models & Assets/xonotic/original/` | 23 original model/skin files (8.5 MB) |
| `Materials & Textures/xonotic/shaders/` | 8 original Xonotic shader scripts |

## What is in the GitHub Release `v1.0.0-xonotic`

| Asset | Size | Content |
|---|---|---|
| `GDL_3D_models.zip` | 239,526,873 B (228.4 MB) | `3D Models & Assets/xonotic/models/` — 21 GLB models + their PNG texture copies |
| `GDL_materials_textures.zip` | 84,617,971 B (80.7 MB) | `Materials & Textures/xonotic/` — 62 textures + 12 environment textures |
| `SHA256SUMS.txt` | small | SHA-256 of the two zips |

SHA-256 of the zips:

```
660e29e11f2265a091856950547742cef002f51b35c2674cc3dae44a8c01d9e2  GDL_3D_models.zip
d35d145541a7ffda15068bb5cd7447312d441bd601d9452b29fb03c50e9eb3b6  GDL_materials_textures.zip
```

Why these two groups are not in git: `GDL_3D_models.zip` is 228 MB and the largest single GLB is about 15 MB.
GitHub rejects files above 100 MB per file, and committing ~330 MB of binary data in `main` makes every
clone heavy. They are stored as Release assets (the option the project owner allowed) and unpack to the exact
paths the library expects.

## How to get a complete working copy

```bash
git clone https://github.com/mounirsrairi16-max/Game-Development-Library
cd Game-Development-Library
python3 Tools/fetch_release_assets.py     # downloads the 2 release zips, checks SHA-256, extracts them in place
python3 Tools/fetch_release_assets.py --check   # prints ASSETS_READY when both folders exist
```

Then open the folder in Godot 4.8, or run headless checks:

```bash
godot --headless --path . --import
godot --headless --path . -s Tests/check_scripts.gd
godot --headless --fixed-fps 60 --path . -s Tests/run_tests.gd   # 208 PASS / 0 FAIL
godot --headless --path . -s Tests/check_assets.gd
python3 Tools/verify_manifest.py
```

A clone without the two release zips contains all code, data, tools, tests, docs, audio and originals, but
the asset checks and the demo arena will report the missing model/texture folders until
`Tools/fetch_release_assets.py` is run.

## Clean-project verification

`Tests/clean_project_check.log` contains the real transcript of a fresh clone of this repository
(commit `10ec60a`), the two Release assets downloaded from GitHub by `Tools/fetch_release_assets.py`
(SHA-256 verified), `--import`, `check_scripts.gd` (23 ok / 0 bad), `run_tests.gd` (208 PASS / 0 FAIL,
6.4 s), `check_assets.gd` (problems=0), the demo arena scene run for 600 frames headless, and
`verify_manifest.py` (278/278 ok). All steps exited with code 0.

The temporary publishing workflow used to move files into this repository was removed from `main` after
publishing.

## Excluded from the library (not published here)

Reasons are listed in `Documentation/06_ROADMAP_AND_LIMITS.md` and `Documentation/07_COMPLETENESS_AUDIT.md`.
In short: the ENet transport layer, Xonotic server/gameplay code that depends on QuakeC and the engine
(`progs/`), maps (`.bsp` require a BSP loader), and assets whose extraction was not implemented
(skyboxes, particles, fonts, music) are not part of this phase.
