# Shared / Menus — settings, input bindings and menu screens

Game-neutral. No game names or game data (checked by `Tests/Shared/run_menu_save_tests.gd`).

| File | Class | Role |
|---|---|---|
| `gdl_game_settings.gd` | `GdlGameSettings` | 13 settings (gameplay, audio, video) saved in a ConfigFile; `apply()` sets audio buses, window, vsync, MSAA and UI scale |
| `gdl_input_bindings.gd` | `GdlInputBindings` | 15 actions; keyboard / mouse / gamepad; `rebind`, conflict removal, save/load in the same ConfigFile |
| `gdl_ui_theme.gd` | `GdlUiTheme` | Dark theme and widgets built in code |
| `gdl_main_menu.gd` | `GdlMainMenu` | Continue, New Game, Load Game, Options, Quit |
| `gdl_pause_menu.gd` | `GdlPauseMenu` | Pauses the tree; Resume, Save, Load, Options, Quit to Main Menu |
| `gdl_options_menu.gd` | `GdlOptionsMenu` | Tabs: Gameplay, Audio, Video, Controls (rebinding); Apply / Back / Reset Defaults |
| `gdl_save_menu.gd` | `GdlSaveMenu` | Slot list with date, scene, playtime and thumbnail; overwrite / delete confirmations |

Save slots and world persistence live in `Shared/Save/`.

Quick start:

```gdscript
var settings := GdlGameSettings.new()
var bindings := GdlInputBindings.new()
settings.load_settings(); settings.apply()
bindings.load_from(settings.config_path)

var menu := GdlMainMenu.new()
ui_layer.add_child(menu)
menu.setup(saves, settings, bindings)
```

Full flow and decisions: `Documentation/COGITO_INTEGRATION.md`. Runnable example:
`Examples/gdl_menus_demo/gdl_menus_demo.tscn`.
