# Operation Steel Tide audio — notices and provenance

These files come from the Operation Steel Tide repository
(https://github.com/AetherRadar/operation-steel-tide, commit
`d6a33b932e00fb9016dea407eca3f909aeaf2dcb`, `assets/audio/`), which is
released under the MIT License (Copyright (c) 2026 AetherRadar). They are kept
here unchanged so the shared audio manager (`GdlAudioManager`, library
`operation_steel_tide`) has a second, independent sound bank.

## Weapon reports (`weapons/<platform>/*.wav`)

- Recordings: **The Free Firearm Sound Library** by Ben Jaszczak, Brian Nelson,
  Kevin Heras and Matthew Nanney — https://opengameart.org/content/the-free-firearm-sound-library
- License: **CC0 1.0 Universal** (no rights reserved; credit kept as courtesy).
- Operation Steel Tide derived the near / world / enemy-distant variants from
  those CC0 recordings with `scripts/audio/prepare_free_firearm_sfx.py`.
  The derivatives are not relicensed as MIT.
- Platforms: ak74, awm, axmc, deserteagle, gsh18, m1911, m24, m3a1, m4a1,
  mp5a5, p226, scarl, vss (three files each).
- Platform-to-recording mapping and evidence:
  `docs/CONTENT_PROVENANCE.md` and `source_art/third_party/free_firearm_sound_library/LICENSE_EVIDENCE.md`
  in the upstream repository.

## Opening music (`music/steel_tide_opening_combat.wav`, `music/README.md`)

- Original project-authored procedural composition
  (`scripts/audio/build_opening_combat_theme.py`), no third-party samples.
- License: **MIT** (same as the repository root).
- The README file from upstream is kept unchanged next to the music file.

## What was not copied

Models, textures, UI and branding stay in the upstream repository; see
`Games/OperationSteelTide/Manifest/asset_manifest.json` for the path, SHA-256,
license note and decision of every asset.
