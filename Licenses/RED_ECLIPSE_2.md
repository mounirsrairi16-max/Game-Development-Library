# Red Eclipse 2 - reference and license note

Source: `https://github.com/redeclipse/base` (inspected at `re_base/config/fx/**` and
`re_base/src/game` for effect names only).

## What was used

- **Effect names, categories and tuning numbers** (counts, sizes, durations, colours, velocities)
  read from the RE2 config files and summarised in `data/re2_vfx_catalog.json` and
  `data/vfx_library.json`. These are facts/parameters, not copied source code.
- No C++ source file from RE2 was copied. `VFX/gdl_vfx.gd` and the shaders are original GDScript /
  Godot shading language written for this library.
- **No RE2 media asset** (texture, particle bitmap, decal, sound) is included in this repository.

## License of Red Eclipse 2

- Game code and configuration: **Zlib license** (permissive, allows reuse with attribution;
  "This software is provided 'as-is' ..."). See the `LICENSE` / `license.txt` files in the
  `redeclipse/base` repository.
- Game media (textures, models, sounds, particle bitmaps): the RE2 project distributes them under
  **CC BY-SA 4.0** and other licenses depending on the asset (see
  `https://www.redeclipse.net/license` and the `license.txt` files in the data repository).
  Because individual particle bitmaps have mixed/unclear provenance and CC BY-SA would force a
  share-alike obligation on derived art, this library does not copy them. All VFX shapes are
  procedural: gradient/halo shaders plus decal masks generated at runtime (`_decal_texture`).

## Consequences for this library

- The GDL VFX system remains under the repository license (see `Licenses/XONOTIC_GPL.md`).
- If you later import RE2 textures or sounds, keep the original `license.txt`, credit
  "Red Eclipse team" and follow CC BY-SA 4.0 for those files.
