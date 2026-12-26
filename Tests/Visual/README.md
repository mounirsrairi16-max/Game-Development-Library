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

`phase2/` holds the screenshots of the phase 2 demo (`Examples/gdl_phase2_demo/phase2_demo.tscn`),
same setup (Godot 4.8, X11, llvmpipe, 1280x720):

| File | Screen |
|---|---|
| `01_room_a_start.png` | Room A start: quest log, HUD, security door, pickups |
| `02_pickup_prompt.png` | Interaction prompt on the keycard (`[E] Pick up Keycard (1)`) |
| `03_inventory_container.png` | Inventory window: player grid and supply crate (Medkit x2, Bullets x4) |
| `04_door_locked.png` | Security door prompt: `[E] Locked — keycard required` |
| `05_door_open.png` | Security door sliding open after using the keycard |
| `06_switch_and_vault.png` | Vault switch used from across the room; vault door opens |
| `07_elevator_deck.png` | Upper deck after the elevator ride (quest notice "Upper deck reached") |
| `08_ladder.png` | Ladder at the ladder wall from the floor |
| `09_exit_pad.png` | Exit pad on the upper deck before the transition |
| `10_loading_screen.png` | Loading screen during the transition to room B |
| `11_room_b.png` | Room B after arrival at the `from_a` connector (core pickup, return pad) |
| `interactive_check.json` | Result of the real key/mouse run (`-- --interactive-check`), 23 checks, all true |

Regenerate the screenshots:
`godot --path . res://Examples/gdl_phase2_demo/phase2_demo.tscn -- --visual-capture=<folder>`
