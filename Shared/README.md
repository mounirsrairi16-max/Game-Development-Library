# Shared — multi-game systems

Game-neutral systems that more than one game uses. Nothing here references a game
package or loads a `res://Games/...` path (enforced by `Tests/Shared/run_shared_tests.gd`).

| Folder | Content |
|---|---|
| `Core/gdl_mission_state.gd` | `GdlMissionState`: timed deployment phase, ordered objectives, mission phases, extraction |
| `Core/gdl_progression.gd` | `GdlProgression`: credits, reputation curve, extraction banking, atomic JSON save |
| `Core/gdl_round_match.gd` | `GdlRoundMatch`: round-based match, halftime, win target, overtime |
| `Core/gdl_round_economy.gd` | `GdlRoundEconomy`: squad wallet, loss streak, caps, buy/eco thresholds |
| `Core/gdl_item_inventory.gd` | `GdlItemInventory`: capacity slots, stacking, value, transfer, find/has/count/remove by kind, to_dict/from_dict |
| `Core/gdl_quest_log.gd` | `GdlQuestLog`: quest flags, hidden/active/completed/failed objectives, sequential reveal, optional objectives, save/load |
| `Combat/gdl_weapon_build.gd` | `GdlWeaponBuild`: platform + attachments -> effective stats |
| `Menus/` | `GdlGameSettings`, `GdlInputBindings`, `GdlUiTheme`, `GdlMainMenu`, `GdlPauseMenu`, `GdlOptionsMenu`, `GdlSaveMenu` (see `Menus/README.md`) |
| `Save/` | `GdlSaveManager` (slots, metadata, thumbnails, world persistence), `GdlPersistNode` (see `Save/README.md`) |
| `SceneFlow/` | `GdlSceneFlow` (fade, threaded loading screen, connectors, `pending_connector`), `GdlSceneConnector` (Area3D trigger pads) |
| `Interaction/` | `GdlInteractable`, `GdlInteractor` (ray fan), `GdlDoor`, `GdlSwitch`, `GdlElevator`, `GdlPickup`, `GdlContainer`, `GdlInteractPrompt` |
| `Inventory/` | `GdlInventoryUI` (grid inventory window with optional second container panel) |
| `Input/` | `GdlGamepad` (joypad actions, analog move/look, deadzone, test overrides) |
| `Audio/` | `GdlFootsteps` (surface-aware footstep and landing sounds); the game audio manager stays in `Audio/` |
| `Physics/`, `Camera/`, `Animation/`, `AI/` | existing game systems that are already generic (`GdlPhysics`, `GdlBotBrain`, `GdlWaypointGraph`, `GdlCameraController`, ...) stay in their original folders to keep old paths working |

Game-specific data and adapters live under `Games/<Game>/`. See
`Documentation/OPERATION_STEEL_TIDE_INTEGRATION.md`,
`Games/OperationSteelTide/Documentation/SYSTEMS.md` and `Documentation/COGITO_INTEGRATION.md`
(menus, settings, save/load phase 1; scene flow, interaction, inventory UI, quests, gamepad, footsteps, ladders/slide phase 2).
