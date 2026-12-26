# Cogito integration — phase 1: menus, settings, save and load

Branch: `integration/cogito` (created from `main` at `aa128b5`, after the Operation Steel Tide merge).
Status: **ready for review — not pushed, not merged**. `main` and both existing games are untouched.

- Cogito source studied: `https://codeberg.org/Phazorknight/Cogito`, commit `710f418` (Cogito 1.2.1, MIT, Godot 4.6).
- Cogito files copied into GDL: **0** (code and assets). Everything here is new GDScript written for GDL
  after studying Cogito's menus, settings and save system. Cogito's MIT licence stays in its own repository.
- New code language: GDScript 4 only, no plugin, no external addon (Cogito needs `InputHelper`,
  `godot_state_charts` and its own autoloads; GDL stays plugin-free).
- Tested engine: Godot 4.8.stable, `gl_compatibility`, windowed 1280x720 (X11, llvmpipe).

## 1. What was discovered

### Current library (before this phase)

GDL had 27 catalog components: Xonotic systems and assets, the Operation Steel Tide data package,
six shared gameplay systems (`Shared/Core`, `Shared/Combat`) and the Xonotic demo arena.
There was **no menu system, no options/settings storage, no input rebinding and no save/load system**.
`UI & HUD/gdl_hud.gd` only draws the in-game HUD.

### Cogito (first-person immersive-sim template)

| Area | Cogito implementation | Needs | Verdict for GDL |
|---|---|---|---|
| Main / pause / options menu | `EasyMenus/Scenes/main_menu.tscn`, `PauseMenu.tscn`, `OptionsTabMenu.tscn` + scripts; `CogitoUiButton` tween theme | InputHelper, CogitoAudio, CogitoSceneManager, Localization tr() keys | **NEW** shared menus (phase 1) |
| Game settings | `Scripts/cogito_game_config.gd` + `options_constants.gd` (ConfigFile `user://options.cfg`, sections gameplay/audio/graphics/rebind) | — | **NEW** `GdlGameSettings` (phase 1) |
| Rebindable controls | `addons/input_helper` + `KbmBindButton` / `GamepadBindButton` / `RemapEntry` | InputHelper addon | **NEW** `GdlInputBindings` (phase 1, no addon) |
| Save slots | `SceneManagement/cogito_scene_manager.gd`: `user://saves/<slot>/`, `.res` resources, screenshots, index `saves.data`, temp slot, `saves.data` order | CogitoPlayerState / CogitoSceneState resources | **NEW** `GdlSaveManager` (phase 1, JSON, atomic) |
| World persistence | Group `"Persist"` nodes with `save()` + `"save_object_state"` nodes, scene re-instantiate | Cogito scene scripts | **NEW** `GdlPersistNode` + `capture_persist` / `restore_persist` (phase 1) |
| Scene transitions, loading screen, fade, connectors | `load_next_scene`, `LoadingScene`, `CogitoScene` connectors, music states | CogitoAudio, QuestManager | **Deferred** (phase 2) |
| Player controller (simple / state charts) | `cogito_player_*_state.gd` | State charts addon | Not needed: GDL has `GdlPlayerMovement`, `GdlCameraController`, OST movement profile |
| Player attributes + HUD meters | `player_hud_manager.gd`, attributes, stealth visibility, stamina | CogitoAttributes component tree | **Deferred** (extend `GdlCombatant` / `GdlHud` later) |
| Interaction system + interactables | `interaction_raycast/shapecast`, doors, drawers, carry, wheel, elevators, notes, keypads, light switches | component scripts on 3D nodes | **Deferred** (phase 2/3, biggest new area) |
| Inventory (grid) + containers + UI | `InventoryPD`: `InventoryDataPD`, `InventorySlotPD` resources, grid UI, containers, combinable items | UI scenes, item resources | **Deferred**: GDL already has `GdlItemInventory` (capacity + stacking); extend it, do not duplicate |
| NPC + perception + states | `CogitoNPC`: NavigationAgent, state machine, sight/hearing | — | **Deferred**: GDL has `GdlBotBrain`, `GdlWaypointGraph`; extend if Cogito adds behaviour |
| Quest system | `QuestSystem`: objectives, notifications | CogitoAudio, UI | **Deferred**: compare against `GdlMissionState` first |
| Wieldables / weapons | `Wieldables`, `cogito_wieldable.gd` | — | Not needed: GDL has `GdlWeaponSystem`, `GdlWeaponDB`, `GdlWeaponBuild` |
| Audio (music layers, states) | `cogito_audio.gd` | — | GDL has `GdlAudioManager` (named libraries); extend later only if needed |
| Demo scenes, prefabs, art, audio | 1100+ asset files, demo laboratory | — | **Not copied** (game content, no benefit for a shared library) |
| Addons | `input_helper`, `godot_state_charts`, `DebugLine` | external | **Not adopted** |

## 2. Decisions for this phase

- **REUSE**: none (Cogito code depends on its addons and autoloads; direct reuse would add a plugin dependency).
- **EXTEND**: none of the existing systems was changed. `GdlItemInventory`, `GdlMissionState`, `GdlAudioManager`,
  `GdlCombatant`, `GdlHud`, `GdlBotBrain`, `GdlPlayerMovement` are untouched by this phase.
- **NEW shared (game-neutral, `Shared/Menus`, `Shared/Save`)**: six systems, listed in section 3.
- **GAME_SPECIFIC / deferred**: Cogito's player, NPC, interactables, quests, inventory UI, demo content.

## 3. What was created

| Class | File | Role |
|---|---|---|
| `GdlGameSettings` | `Shared/Menus/gdl_game_settings.gd` | 13 typed, clamped settings (gameplay, audio, video) in a ConfigFile; applies audio buses, window, vsync, MSAA, UI scale; headless-safe |
| `GdlInputBindings` | `Shared/Menus/gdl_input_bindings.gd` | 15 actions with keyboard / mouse / gamepad defaults; `rebind`, conflict removal, JSON serialize, save/load in the same ConfigFile; never touches `ui_*` |
| `GdlUiTheme` | `Shared/Menus/gdl_ui_theme.gd` | Dark theme and small widgets built in code, no textures or fonts |
| `GdlMainMenu` | `Shared/Menus/gdl_main_menu.gd` | Continue / New Game / Load Game / Options / Quit; sub-screens; signals for the game (`new_game_requested`, `continue_requested`, `load_requested`, `quit_requested`) |
| `GdlPauseMenu` | `Shared/Menus/gdl_pause_menu.gd` | Pauses the tree; Resume / Save / Load / Options / Quit to Main Menu; screenshot thumbnail; `save_to_slot`, `load_from_slot`, signals |
| `GdlOptionsMenu` | `Shared/Menus/gdl_options_menu.gd` | Tabs Gameplay, Audio, Video, Controls; changes apply immediately, **Apply** saves, **Back** discards; key/mouse/gamepad capture with Esc cancel; Reset Defaults |
| `GdlSaveMenu` | `Shared/Menus/gdl_save_menu.gd` | Slot rows with number, date, scene, playtime, screenshot thumbnail; overwrite / delete confirmations; save and load modes |
| `GdlSaveManager` | `Shared/Save/gdl_save_manager.gd` | Slots under `user://…/slots/<slot>/`: `state.json`, `meta.json`, `thumbnail.png`; atomic write (`*.tmp` then rename); index with order and last slot; list / delete / overwrite / corrupt-file rejection; `capture_persist` / `restore_persist` |
| `GdlPersistNode` | `Shared/Save/gdl_persist_node.gd` | Base node for world objects saved with the world (`gdl_save_state` / `gdl_load_state`) |
| demo | `Examples/gdl_menus_demo/gdl_menus_demo.{gd,tscn}` | 3D arena demo of the whole flow; `run_automated()`, `capture_visuals(dir)`, `run_interactive_check()` |

Defaults of the new settings: `invert_y=false`, `toggle_crouch=false`, `mouse_sensitivity=0.25`,
`gamepad_sensitivity=2.0`, `headbob=0.5`, `master_volume=0.8`, `sfx_volume=0.8`, `music_volume=0.6`,
`fullscreen=false`, `window_size=1280x720`, `vsync=true`, `msaa_3d=0`, `ui_scale=1.0`.
Values are clamped (volumes 0..1, sensitivities, UI scale 0.75..1.5, MSAA 0..3).

Isolation: `Shared/Menus/*` and `Shared/Save/*` contain no game names, no game data and no `res://Games/`
paths; the test suite checks this.

## 4. Files changed / added

Added (58 files):
- `Shared/Menus/`: 7 scripts + `.uid` files + `README.md`
- `Shared/Save/`: 2 scripts + `.uid` files + `README.md`
- `Examples/gdl_menus_demo/`: 2 files + `.uid`
- `Tests/Shared/run_menu_save_tests.gd` (+ `.uid`), `Tests/Shared/persist_probe.gd/.tscn`, `Tests/Shared/last_run_menus.log`
- `Tests/Visual/menus/`: 10 screenshots, `interactive_check.json`
- `Documentation/COGITO_INTEGRATION.md`, `Shared/README.md` (updated)

Modified: `README.md`, `MASTER_INDEX.md`, `Documentation/01_ARCHITECTURE.md`, `Tools/make_catalog.py`,
`catalog.json` (v1.2.0, 33 components), `Tests/check_scripts.gd` (class presence list only).

Not changed: any Xonotic or Operation Steel Tide file, any existing test, `project.godot`, main scene
(`Examples/demo_arena/demo_arena.tscn`), existing `Shared/Core` and `Shared/Combat` systems.

## 5. Tests and results

### Headless test suites (Godot 4.8.stable, `--headless`)

| Suite | Command | Result |
|---|---|---|
| New menus / save suite | `godot --headless --path . -s Tests/Shared/run_menu_save_tests.gd` | **254 passed / 0 failed** (0.6 s), log `Tests/Shared/last_run_menus.log` |
| Shared systems (existing) | `Tests/Shared/run_shared_tests.gd` | 129 passed / 0 failed |
| Xonotic baseline (existing) | `Tests/run_tests.gd` | **208 passed / 0 failed** |
| Operation Steel Tide (existing) | `Tests/OperationSteelTide/run_ost_tests.gd` | 107 passed / 0 failed |
| Script compile check | `Tests/check_scripts.gd` | ok=45 bad=0 (all classes present) |

New suite breakdown: settings 26, bindings 30, save manager 47, persist 11, main menu 18, options 27,
save menu 18, pause menu 21, demo 50, isolation 6.

What the suite covers: defaults and clamping; audio bus volume/mute and ConfigFile roundtrip;
rebinding, conflict removal, separate keyboard/gamepad bindings, bad JSON, options kept when bindings are
saved; slot files, metadata, 320x180 thumbnails, order/last slot, overwrite, corrupt files, delete, orphan
slots; persistence capture/restore and re-creation of a missing node from its scene path; every menu
signal, sub-screen, confirm dialog, apply/discard, tab switching, rebinding through the UI with key
events; pause tree state; the demo flow end to end.

Expected error lines in the log (`unknown action`, `invalid slot name`, `Parse JSON failed`) come from
negative tests that check that bad input is rejected.

### Visual check (real window, X11 + llvmpipe software OpenGL)

Command: `godot --rendering-driver opengl3 --path . res://Examples/gdl_menus_demo/gdl_menus_demo.tscn -- --visual-capture=<folder>`.
10 screenshots in `Tests/Visual/menus/`: main menu, options Gameplay / Audio / Video / Controls, empty
Load Game, gameplay arena with HUD, pause menu, pause Save list after saving slot 1 (thumbnail, date),
pause Load list (thumbnail, scene, description, Delete). All 10 were opened and reviewed.

Defects found and fixed during the visual check:
- Video tab showed "Interface scale 67 %" for the default 1.0. The label now shows 100 %.
### Practical / interactive check (real mouse clicks and key presses)

Command: `godot --rendering-driver opengl3 --path . res://Examples/gdl_menus_demo/gdl_menus_demo.tscn -- --interactive-check`.
Result in `Tests/Visual/menus/interactive_check.json`: **33 checks, all true**.
Flow: click **New Game** -> hold **W** (player moves forward) -> **Esc** (pause menu opens, thumbnail captured)
-> click **Save Game** -> click **Save here** (slot 1 saved with PNG thumbnail) -> click **Resume** ->
move player elsewhere -> **Esc** -> click **Load Game** -> click **Load** (position restored, pause closed)
-> **Esc** -> click **Quit to Main Menu** -> click **Options** -> click **Audio** tab -> click **Back** ->
click **Continue** (save restored).

Defect found and fixed by this check: the empty sub-screen container of `GdlMainMenu` / `GdlPauseMenu`
covered the buttons and swallowed mouse clicks (`mouse_filter` was STOP). It is now IGNORE, and the
click-through flow passes.

### Not run

- No test on a physical GPU or on Windows/macOS; fullscreen mode and real audio output were not verified
  (the test machine uses the dummy audio driver and software GL).
- Keyboard/gamepad rebinding was tested with synthetic input events; a physical gamepad was not used.
- The demo uses its own files (`user://gdl_menus_demo_options.cfg`, `user://gdl_menus_demo_saves/`); the
  `Tests/Visual/menus` captures were made with that demo.

## 6. How to use it in a game

```gdscript
# Once, for example in the game's main scene or autoload.
var settings := GdlGameSettings.new()            # user://gdl_options.cfg
var bindings := GdlInputBindings.new()
settings.load_settings(); settings.apply()
bindings.load_from(settings.config_path)

var saves := GdlSaveManager.new("user://my_game_saves/")
add_child(saves)

# Main menu
var menu := GdlMainMenu.new()
ui_layer.add_child(menu)
menu.setup(saves, settings, bindings)
menu.new_game_requested.connect(start_new_game)
menu.continue_requested.connect(load_game)
menu.load_requested.connect(load_game)

# Pause menu (Esc): the game supplies get_state() and applies the loaded state
var pause := GdlPauseMenu.new()
ui_layer.add_child(pause)
pause.open(saves, settings, bindings, current_slot, get_state, GdlPauseMenu.grab_thumbnail(self))
pause.load_requested.connect(load_game)

# World objects: extend GdlPersistNode; saves.capture_persist(arena) / saves.restore_persist(arena, data)
```

The application of settings (mouse sensitivity, headbob, toggle crouch) is up to the game controller:
read `settings.get_value("mouse_sensitivity")` etc. Volume, window, vsync, MSAA and UI scale are applied
by `settings.apply()`.

## 7. Proposal for the next phases (after approval)

1. **Scene management** (from Cogito `SceneManagement`): scene transitions with fade, loading screen,
   named connectors, music state hand-over, `save_temp_on_enter` — new shared `GdlSceneFlow`.
2. **Interaction system**: raycast interactor, interaction prompts, toggleable/door/drawer/switch
   components — new shared `Shared/Interaction`.
3. **Inventory UI and containers**: extend `GdlItemInventory` with slot grid, resources, drag/drop,
   external containers; do not add a second inventory model.
4. **Extend only where Cogito adds value**: `GdlCombatant` attributes (stamina, visibility) and
   `GdlHud` meters; `GdlBotBrain` with sight/hearing if needed; `GdlMissionState` with quest
   notifications. Nothing is duplicated from existing GDL systems.

Each phase stays on its own branch, keeps the four game suites green and is reported before merge.
