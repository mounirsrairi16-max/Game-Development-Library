# 03 — Provenance, extraction pipeline, de-duplication, quality rules

## Source

| | |
|---|---|
| Game | Xonotic — `https://github.com/xonotic/xonotic` |
| Data repository | `https://github.com/xonotic/xonotic-data.pk3dir` (models, textures, sounds, `.cfg`, `.qh`, `.shader`) |
| License | GPL-3.0-or-later (code and data) — see `Licenses/XONOTIC_GPL.md` |
| Extraction date | 2026-12-25, from the master branches |
| No other source | No other engine, game, marketplace or generated asset is used. |

## Pipeline (`Tools/`)

1. `xonotic_extract.py`
   - reads `bal-wep-xonotic.cfg`, `balance-xonotic.cfg`, `physics.cfg` and the weapon `.qh` files;
   - parses every `g_balance_<weapon>_*` cvar and the `ATTRIB`/`MODEL`/`SOUND` tables into
     `data/weapons.json` (raw values + converted values in metres, `NaN` normalised to `0.0`);
   - parses effectinfo definitions → `data/effects.json` (13 presets);
   - parses player framegroups → `data/animations.json` (31 groups, with fps and loop flag);
   - copies the original files (MD3, IQM, skin, shader scripts) to `.../xonotic/original/` and
     `Shaders & Lighting/xonotic_originals/`;
   - copies the 62 textures and 6 environment materials (albedo + normal) and the 183 sound files;
   - calls `model2gltf.py` for the 19 weapon view models and the Erebus player model + LOD2 with the
     matching skin and framegroups;
   - writes `data/extraction_manifest.json` (source path, output path, bytes and SHA-256 of every extracted file; check with `python Tools/verify_manifest.py`).
   - Material-name aliases map Xonotic shader names to textures (`scripts/mnex.shader` → `mnex`, `scripts/gl.shader` → `glsight01`, ...). Xonotic stores 5 view models as IQM data under a `.md3` name; the converter accepts both magics.
2. `model2gltf.py`
   - MD3: tags, surfaces, shaders, UVs, triangles → glTF primitives with materials.
   - IQM: mesh, joints, weights, poses → glTF skin + skeleton. DarkPlaces frames are unpacked with
     `value = offs + scl·u` (u = 16-bit channel, channel base per pose); the script asserts that the
     sum of popcounts equals `num_framechannels`.
   - With `--framegroups FILE` the DarkPlaces framegroup list overrides the IQM animation list, so
     Godot gets the real Xonotic clip names (29 for the player) instead of raw IQM ranges.
   - Unit scale is 1 u → 1/32 m; axis conversion Quake → Godot (Y-up).

Resulting assets: **21 GLB** (19 weapons + `player_erebus.glb` 4 228 verts / 6 892 tris / 60 joints /
29 clips + `player_erebus_lod2.glb`), **62 textures**, **12 environment PNG**, **183 sounds**
(162 OGG + WAV), **8 original shader scripts**, **23 original model files**.

## De-duplication and quality rules applied

- One component per concept: e.g. damage rules exist only in `GdlCombatant`/`GdlDamageInfo`; physics
  only in `GdlPhysics`; no copied code between packages.
- The real Xonotic assets are used. No generated or simplified replacement was made for anything
  that was convertible. Originals are preserved untouched.
- LOD is kept (`player_erebus_lod2.glb`), the skeleton, weights, textures, normal/glow maps and the
  original shader sources are kept.
- Only real problems are reported as limits (see `06_ROADMAP_AND_LIMITS.md`).
- A component is marked **tested** only when a check in `Tests/run_tests.gd` executed it.

## GPL compliance

- `LICENSE` = GNU GPL v3.
- `Licenses/XONOTIC_GPL.md` lists every material, its original path and its license.
- `data/extraction_manifest.json` carries the per-file provenance, size and SHA-256 (278 files, verified).
- Anyone who ships a game with these files must ship it under GPL-3.0-or-later with the notices.
