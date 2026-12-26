# Operation Steel Tide — system study

Study made on commit `d6a33b932e00fb9016dea407eca3f909aeaf2dcb` by reading the C#
sources, `project.godot`, `backend/` and the provenance docs. "State" is what was
observed in the source and, where noted, by running the project.

Legend: **R** = REUSE, **E** = EXTEND, **N** = NEW shared, **D** = GAME_SPECIFIC.
Machine-readable version: `../Manifest/operation_steel_tide_manifest.json`.

## Player and movement

| System | OST files | How it works | Depends on | GDL / decision | State |
|---|---|---|---|---|---|
| Tactical controller | `TacticalPlayer.cs` (3,039 lines), `TacticalPlayer.MovementInput.cs`, `.Traversal.cs`, `.WeaponInput.cs`, `.QuickSlots.cs` | Direct `CharacterBody3D` velocity control, stances, vault, ladders, weapon handling | HUD, weapons, art | D; `GdlMoveParams` profile via adapter (R) | complete in OST; numbers in `Data/movement.json` |
| Locomotion numbers | `TacticalPlayer.cs` lines 35–46 | walk 5.6, sprint 8.8, crouch 3.1, prone 1.65, gravity 22, jump 6.8, step 0.28, reload 2.45, stamina 100 / drain 21 / recover 14 / threshold 28 / delay 0.8 | — | R (`GdlMoveParams`), data | verified by `ost/weapons` |
| Camera / recoil view | `TacticalPlayer.cs`, `.RenderPresentation.cs` | yaw/pitch, ADS, lean, recoil kick | player | D | in OST |
| Physics queries | `PhysicsRaycast.cs`, `CombatTargetSpatialIndex.cs` | Godot physics raycasts and hit regions | Godot | D | in OST |

## Combat

| System | OST files | How it works | Depends on | GDL / decision | State |
|---|---|---|---|---|---|
| Weapon catalogue | `WeaponSystem.cs` `WeaponCatalog` | 13 platforms (damage, range, recoil, handling, fire interval, magazine, sound radius, receiver/barrel length), 16 attachments in 6 slots, stats = base + modifiers + clamps | `GameLocalization` | E (`GdlWeaponDB.add_library`, adapter) + N (`GdlWeaponBuild`) | data in `Data/weapons.json`; verified by `ost/weapons`, `shared/weapon_build` |
| Tier builds | `WeaponSystem.cs` `WeaponCatalog.Build`, `StarterWeapon` | Per-platform attachment sets for tier 0–2 | catalogue | D | in OST |
| Weapon runtime | `WeaponSystem.cs`, `TacticalPlayer.WeaponInput.cs`, `.Ammo.cs`, `.WeaponSlots.cs`, `.ReloadPresentation.cs` | Firing, cooldown, reload (2.45 s), semi/auto, ammo tiers, attachment cycling, ballistics | player, HUD, anim | D | in OST; `GdlWeaponSystem` is a different (Xonotic) model |
| Damage and armor | `TacticalPlayer.Damage.cs`, `TacticalPlayer.cs` `ApplyProtection` | Hit regions, headshots, gear protection × durability, durability loss 0.58 per damage | gear data | E (`GdlCombatant.set_flat_armor`), `GdlDamageInfo` R | verified by `shared/combatant_armor`, `ost/items` |
| Grenades / melee / barrels | `FragGrenade.cs`, `FlashbangGrenade.cs`, `SmokeGrenade.cs`, `IncendiaryGrenade.cs`, `MeleeSystem.cs`, `ExplosiveBarrel.cs` | Throwables, flash exposure, smoke, fire zone, knife combos | art, HUD | D | in OST |

## AI

| System | OST files | GDL / decision | State |
|---|---|---|---|
| Enemy operators | `EnemyOperator*.cs` (about 25 partial files, 2,298 lines in the main one), `HostileOperatorSquad.cs` | D | complete in OST (CSG view cones, suspicion, pursuit, cover, boss, vehicles) |
| Squadmates | `SquadMate*.cs` (1,524 lines main), `FreightTerminalWorld.Squad.cs` (4,698 lines), `SquadSystem.cs`, `SquadReviveRules.cs`, `SquadSustainment*.cs`, `SurvivorExtractionService.cs` | D | orders Follow/Hold/Move, roles, revive (one per operator per life), sustainment |
| Navigation | `SquadNavGrid.cs`, `SquadNavigationGraph.cs`, `FreightTerminalWorld.Squad.NavGrid.cs` | D | grid A* built from the world |
| Simple bot / waypoints | — | R: `GdlBotBrain`, `GdlWaypointGraph` remain available | tested by base suite |

## Gameplay

| System | OST files | How it works | GDL / decision | State |
|---|---|---|---|---|
| Mission phases and objectives | `MissionDirector.cs`, `MissionPhaseNames.cs` | `DEPLOYMENT` (12 s protection) → `INFILTRATION` (leave zone) → `CONTACT` (gunshot) → `COMBAT` (alarm) → objectives → `EXTRACTION` → `COMPLETE`/`FAILED`; host state copy | N `GdlMissionState`, data `Data/mission.json` | verified by `shared/mission`, `ost/rules` |
| Backend sessions | `BackendClient.cs`, `backend/**` (Go 1.26, HTTP, JSON persistence) | Optional local service `127.0.0.1:8787`; offline fallback | D | Go tests not run (no Go toolchain) |
| Progression | `OperatorProgression.cs` | Credits 18000; points = 4000·(L−1)², max level 12; perks at 3/5/7; atomic `user://operator_profile.json`; `credit_extraction` banks value; reputation gates exist but are disabled (`DeploymentAccessPolicy`) | N `GdlProgression`, data `Data/progression.json`; offer catalogue stays OST | verified by `shared/progression`, `ost/rules` |
| Loadouts / economy | `OperatorProgression.cs` `DeploymentCatalog`, `ThreatLevels`; `CombatHUD.Deployment.cs` | 7 weapon offers, 4 armor kits, 5 presets, ammo packs 30/60/90/180, ammo price by grade × caliber × quantity (rounded to 50), threat levels | D (data extracted, price rule in adapter `ammo_price`) | verified by `ost/items` |
| Loot / backpack | `LootSystem.cs`, `GradedLootPickup.cs`, `DeferredLootSource.cs`, `ValuableLootSystem.cs`, `LootInteractionPolicy.cs`, backpack in `TacticalPlayer` / HUD | Rarity Common..Legendary (base value 40..1600), unit value per kind, capacity = base + pack bonus | N `GdlItemInventory` (container), data `Data/items.json`; runtime stays OST | verified by `shared/inventory`, `ost/items` |
| Equipment | `WeaponSystem.cs` `EquipmentCatalog` | 13 definitions (Helmet/BodyArmor/Backpack) with protection, durability, capacity bonus | data; E `GdlCombatant` | verified |
| Medical | `MedicalSystem.cs`, `TacticalPlayer.Medical.cs` | Bandage 1.15 s / +32, Medkit 2.35 s / +72, Adrenaline 0.85 s / +12 + stamina; armor plate repair 0.26..0.82 by grade | D (data in `Data/items.json`), `GdlCombatant.heal` R | data verified |
| Demolition | `DemolitionMatchState.cs`, `DemolitionEconomy.cs`, `DemolitionBuyCatalog.cs`, `DemolitionArena*` | MR12: 12 rounds/half, 13 wins, 2-round overtime lead, swap every 4; economy 800 start, 9000 cap, win 3000, loss 1900 + 500×streak (max 4), objective +300, full buy 4400, eco < 2000 | N `GdlRoundMatch`, `GdlRoundEconomy`, data `Data/demolition.json` | verified by `shared/round_*`, `ost/rules`; OST diagnostic `--validate-demolition-rules` passed |
| Extraction / downed | `FreightTerminalWorld.Extraction.cs`, `ExtractionAircraft.cs`, `SurvivorExtractionService.cs` | Objective gate, countdown reset, boarding, second down fails offline extraction | phase rule in `GdlMissionState`; runtime D | in OST |

## Multiplayer

| System | OST files | GDL / decision | State |
|---|---|---|---|
| ENet listen server | `SquadNetwork*.cs` (555 lines + partials), `SquadNetworkRuntime.cs` | D: UDP 28960, host authoritative world | in OST |
| LAN discovery | `LanRoomDiscovery.cs` | D: UDP 28961, protocol version 1, room lifetime 3.2 s | in OST |
| Prediction / reconciliation | — | R: `GdlNetMovement` available for other games | tested in base suite; not used by OST |

## Presentation

| System | OST files | GDL / decision | State |
|---|---|---|---|
| Audio | `assets/audio/**` (41 files), `OpeningMusicController.cs`, `SoundLab*.cs`, `EnemyOperator.Audio.cs` | E `GdlAudioManager` named libraries; 40 sounds copied to `Assets/audio` | verified by `shared/audio`, `ost/audio` |
| Animation | `AuthoredOperatorAnimator.cs`, `AuthoredUpperBodyActionPlayer.cs`, `AuthoredLocomotionSpeeds.cs`, `FirstPerson*Pose*.cs` | D | in OST |
| VFX / models / textures | `CombatModelLibrary*.cs`, `FirstPersonMeshFactory.cs`, `assets/models/**`, `assets/textures/**` | D; assets referenced only | manifest |
| HUD / UI / localization | `CombatHUD*.cs` (about 14 partial files), `ui/*.tscn`, `GameLocalization.cs` (923 lines, zh-CN/en) | D | in OST |
| Vehicles / aircraft | `DriveableVehicle*.cs`, `ExtractionAircraft*.cs`, `DestructibleAircraft.cs`, `AircraftShell.cs`, `AircraftSupplyDrop.cs` | D | in OST |

## Tools and infrastructure

| System | OST files | GDL / decision | State |
|---|---|---|---|
| Diagnostics | `FreightTerminalWorld.RuntimeDiagnostics.cs`, `*.Diagnostics.cs`, README command list | D | one diagnostic run and passed here |
| Build | `OperationSteelTide.csproj` (Godot.NET.Sdk 4.6.3, net8.0), `OperationSteelTide.sln`, `.github/workflows/build.yml`, `START_GAME.bat` | D (not merged) | `dotnet build`: 0 warnings, 0 errors |
| Asset pipeline | `scripts/blender/*`, `scripts/audio/*`, `docs/CONTENT_PROVENANCE.md`, `assets/models/LICENSE.md` | D; GDL adds `Tools/ost_import_manifest.py` | manifest verified |
| Input map | `GameInputActions.cs`, `project.godot` | D; names in `Data/input_actions.json` | verified no `gdl_` collision |
