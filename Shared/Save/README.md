# Shared / Save — save slots and world persistence

Game-neutral. No game names or game data (checked by `Tests/Shared/run_menu_save_tests.gd`).

| File | Class | Role |
|---|---|---|
| `gdl_save_manager.gd` | `GdlSaveManager` | Named slots, metadata, thumbnail, index, persistence helpers |
| `gdl_persist_node.gd` | `GdlPersistNode` | Base node for world objects saved with the world |

Files of one slot:

```
<save_dir>/slots/<slot>/state.json      game state dictionary (schema gdl.save/1)
<save_dir>/slots/<slot>/meta.json       slot, saved_at, saved_at_text, scene, extra keys
<save_dir>/slots/<slot>/thumbnail.png   optional 320x180 screenshot
<save_dir>/index.cfg                    save order + last used slot
```

- Writes go to a `.tmp` file and are renamed, so a broken write cannot damage an old save.
- Slot names must be plain file names (no `/`, `\`, `..`, `:`).
- `load_slot()` returns `{}` for missing, corrupt or unknown-schema files.

World objects: extend `GdlPersistNode` (or implement `gdl_save_state()` / `gdl_load_state(data)` on a node
in group `gdl_persist`). Save with `saves.capture_persist(root)`, restore with
`saves.restore_persist(root, data)`. A missing node is re-created from its scene path when possible.

Full flow and decisions: `Documentation/COGITO_INTEGRATION.md`.
