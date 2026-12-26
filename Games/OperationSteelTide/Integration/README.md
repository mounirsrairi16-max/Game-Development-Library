# Operation Steel Tide — integration guide

This package holds the Operation Steel Tide data, copied audio, manifests and the
GDScript adapter that connects them to the GDL shared systems. Upstream project:
https://github.com/AetherRadar/operation-steel-tide (commit `d6a33b9`, MIT code).

## Use it

```gdscript
# 1. Wallet, mission, demolition rules (shared systems + OST data)
var wallet := GdlOstAdapter.progression("user://operator_profile.json")
wallet.spend(GdlOstAdapter.ammo_price("uncommon", "rifle", 90, 60))   # ammo price rule
wallet.credit_extraction(2450)
print(wallet.credits, wallet.level())

var mission := GdlOstAdapter.mission_state({"spawn_protection_seconds": 12.0})
mission.start(); mission.exit_deployment_zone(); mission.report_gunshot(pos, 42.0)
mission.advance_objective()          # ... after the last objective: EXTRACTION
mission.complete(true)

var match := GdlOstAdapter.round_match()       # MR12
var eco := GdlOstAdapter.round_economy()       # 800 start, loss streak rewards
eco.record_round(false)                        # +1900

# 2. Weapons: base platform + attachments -> stats
var build := GdlOstAdapter.weapon_build("m4a1", {"Optic": "optic_scope", "Muzzle": "muzzle_suppressor"})
var stats := build.stats()                     # damage, effective_range, recoil, ...

# 3. Armor: flat protection with durability on the shared combatant
var body := GdlCombatant.new()
add_child(body)
GdlOstAdapter.apply_armor_model(body, "armor_carrier")   # 0.54 / 100 durability
body.take_damage(GdlDamageInfo.create(100.0))            # 46 health damage

# 4. Backpack container
var pack := GdlItemInventory.new()
pack.configure(GdlOstAdapter.backpack_capacity(8, "pack_assault"), 5)
pack.add({"kind": "medical", "grade": 0, "quantity": 2, "unit_value": 75, "stackable": true})

# 5. Audio: second library on the shared manager
var audio := GdlAudioManager.new()
add_child(audio)
GdlOstAdapter.register_audio(audio)            # 40 OST sounds
audio.set_library("operation_steel_tide")
audio.play_at("m4a1_player_near", global_position)
audio.set_library(GdlAudioManager.DEFAULT_LIBRARY)   # back to Xonotic

# 6. Movement profile for GdlPlayerMovement
var params := GdlOstAdapter.movement_params()  # walk 5.6, jump 6.8, gravity 22
```

Run the complete example: open `Examples/operation_steel_tide_demo/operation_steel_tide_demo.tscn`
or run the tests:

```
godot --headless --path . -s Tests/Shared/run_shared_tests.gd
godot --headless --path . -s Tests/OperationSteelTide/run_ost_tests.gd
```

## Rules

- `Shared/` and the Xonotic folders never import this package; only this adapter reads OST data.
- Do not edit `Data/*.json` by hand without running
  `python3 Tools/ost_verify_sources.py --ost <upstream checkout>` (checks the values against the C# source).
- Copied audio is listed with SHA-256 and license in `../Manifest/asset_manifest.json`;
  verify with `python3 Tools/ost_import_manifest.py`. Notices: `../Documentation/ASSET_ATTRIBUTION.md`.
- The upstream C# game is not modified; systems that stay game-specific are listed in
  `../Manifest/operation_steel_tide_manifest.json` and `../Documentation/SYSTEMS.md`.
