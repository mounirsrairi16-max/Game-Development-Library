# Publication status

This GitHub repository is the **documentation stage** of the library (v1.0-docs).

| Part | Size | On GitHub | Where it lives |
|---|---|---|---|
| README, MASTER_INDEX.md, catalog.json, Documentation/*.md, Licenses | ~80 kB | **yes** | this repository |
| GDScript library (20 scripts + demo + tests) | ~200 kB text | no (not yet pushed) | full library folder (chat source) |
| data/*.json (weapons, effects, animations, manifest) | ~135 kB text | no (not yet pushed) | full library folder |
| Tools/*.py | ~60 kB text | no (not yet pushed) | full library folder |
| Assets (21 GLB, 57 textures, 12 env PNG, 183 sounds, originals) | ~330 MB | no (not yet pushed) | full library folder; also reproducible with `Tools/xonotic_extract.py` |

Why: this repository is filled through a single-file contents API that cannot carry the binary
assets nor bulk source files in this session. The complete folder — source, data, assets, tests,
originals — exists and passed the 202-check suite (`Tests/last_run.log`); the remaining part is a
straight upload of that folder at the repository root, keeping the same paths.

## Repository layout expected once the upload is complete

Copy the folder `Game-Development-Library/` over the repository root (`.gitignore` excludes
`.godot/` and `__pycache__/`). For binary assets larger than 50 MB in total, use Git LFS:

```
git lfs install
git lfs track "*.glb" "*.png" "*.ogg" "*.wav" "*.iqm" "*.md3"
git add . && git commit -m "feat: add complete library (code, data, assets, tests)"
git push
```
