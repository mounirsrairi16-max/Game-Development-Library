# Licenses and provenance

## 1. Xonotic — GPL-3.0-or-later (code and assets)

Source project: Xonotic — `https://github.com/xonotic/xonotic` (engine, DarkPlaces, and the data
repository `https://github.com/xonotic/xonotic-data.pk3dir`).

Xonotic releases its game code under the **GNU GPL v3 or later**; the game data (models, textures,
sounds, shaders, balance configuration, animations) is released under the same **GPL-3.0-or-later**
by the Xonotic team. Xonotic's own statement: "Xonotic is free software; you can redistribute it
and/or modify it under the terms of the GNU General Public License as published by the Free Software
Foundation; either version 3 of the License, or (at your option) any later version."

Consequences for this library:

- Every re-implemented system (GDScript), every converted asset (GLB, PNG, OGG/WAV), every
  extracted data table (JSON) and every original file kept here is a derivative of Xonotic and is
  therefore distributed under **GPL-3.0-or-later**.
- The full license text is the repository `LICENSE` file (GNU GPL v3).
- If you reuse any part in a game, that game must also be distributed under GPL-3.0-or-later and
  must keep the copyright/license notices.
- No material from other engines or games was used. Nothing is published here that is not covered
  by the Xonotic GPL.

## 2. Per-material record

| Material | Original file(s) in Xonotic data repo | Kept original here | Converted here | License |
|---|---|---|---|---|
| Weapon view models (19) | `models/weapons/*.md3` | `3D Models & Assets/xonotic/original/*.md3` | `models/weapon_*.glb` | GPL-3.0-or-later |
| Player model Erebus + LOD2 | `models/player/erebus.iqm`, `erebus_lod2.iqm`, `*.skin` | `original/player_erebus*.iqm`, `*.skin` | `models/player_erebus*.glb` | GPL-3.0-or-later |
| Player animation framegroups | `models/player/erebus*.framegroups` | — (baked into GLB) | `data/animations.json` | GPL-3.0-or-later |
| Weapon skin textures (62 PNG) | `textures/*`, `models/weapons/mnex*.tga` | — | `Materials & Textures/xonotic/textures/`, copied next to GLBs | GPL-3.0-or-later |
| Environment materials (6 × albedo + normal) | `textures/*` | — | `Materials & Textures/xonotic/env/` | GPL-3.0-or-later |
| Sounds (183) | `sound/weapons/*`, `sound/misc/*` | — | `Audio/xonotic/weapons/`, `Audio/xonotic/misc/` | GPL-3.0-or-later |
| Shader scripts (8) | `scripts/*.shader` | `Shaders & Lighting/xonotic_originals/` | — (reference) | GPL-3.0-or-later |
| Balance / physics data | `bal-wep-xonotic.cfg`, `balance-xonotic.cfg`, `physics.cfg`, `weapons/*.qh` | — | `data/weapons.json` | GPL-3.0-or-later |
| Effect definitions | `effectinfo.qh`/`effects*.cfg` | — | `data/effects.json` | GPL-3.0-or-later |

`data/extraction_manifest.json` lists every extracted file with its source path, size and SHA-256 (278 entries, verified by `Tools/verify_manifest.py`).

## 3. What was verified before publishing

- The Xonotic repositories' license files (`COPYING`, data `LICENSE`) state GPL-3.0-or-later for
  code and data.
- No asset from any other game, marketplace or AI generator is present in this library.
- Originals are kept unmodified next to the converted versions; converted files record their
  source in the manifest.
- Xonotic is a trademark of its team; this library is not an official Xonotic product.
