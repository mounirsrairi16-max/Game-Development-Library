# Visual test evidence

`menus/` holds the screenshots of the menus demo (`Examples/gdl_menus_demo/gdl_menus_demo.tscn`)
taken in a real window (Godot 4.8, X11, llvmpipe software OpenGL, 1280x720):

| File | Screen |
|---|---|
| `01_main_menu.png` | Main menu, no saves yet (Continue and Load disabled) |
| `02_options_gameplay.png` | Options, Gameplay tab |
| `03_options_audio.png` | Options, Audio tab |
| `04_options_video.png` | Options, Video tab |
| `05_options_controls.png` | Options, Controls tab (rebindable actions) |
| `06_load_empty.png` | Load Game, all slots empty |
| `07_gameplay.png` | Arena after New Game (score 1, HUD) |
| `08_pause_menu.png` | Pause menu over the arena |
| `09_pause_save_slots.png` | Pause -> Save Game after saving slot 1 (thumbnail, date) |
| `10_pause_load_slots.png` | Pause -> Load Game with slot 1 (thumbnail, scene, Delete) |
| `interactive_check.json` | Result of the real mouse/keyboard run (`-- --interactive-check`), 33 checks |

Regenerate the screenshots:
`godot --path . res://Examples/gdl_menus_demo/gdl_menus_demo.tscn -- --visual-capture=<folder>`
