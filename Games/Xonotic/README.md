# Xonotic (first source)

Xonotic was the first game extracted into GDL. Its systems, data, art, tests and
demo keep their original folders and `res://` paths (`Core Systems/`, `Audio/`,
`Character Controllers/`, `Examples/demo_arena/`, ...). Nothing was moved; three
files gained additive, backwards-compatible features for other games:

- `Audio/gdl_audio_manager.gd` — named sound libraries (default library unchanged)
- `Core Systems/gdl_combatant.gd` — optional flat armor model (default unchanged)
- `Core Systems/gdl_weapon_db.gd` — `add_library()` for other weapon databases

`Manifest/xonotic_manifest.json` maps every Xonotic component to its catalog id,
scope and change status.
