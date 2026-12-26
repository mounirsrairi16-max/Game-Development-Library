extends Node3D
## Operation Steel Tide demo: uses the library shared systems with OST data only.
##
## It shows how a second game reuses GDL without changing the library:
##   - GdlOstAdapter loads Games/OperationSteelTide/Data/*.json
##   - GdlProgression      wallet: buy a deployment loadout, bank the extracted value
##   - GdlWeaponBuild      base platform + attachments -> effective stats
##   - GdlCombatant        flat-protection armor model (GdlOstAdapter.apply_armor_model)
##   - GdlItemInventory    backpack capacity from the equipped pack, stack value
##   - GdlMissionState     DEPLOYMENT -> INFILTRATION -> CONTACT -> COMBAT -> EXTRACTION -> COMPLETE
##   - GdlRoundMatch + GdlRoundEconomy   MR12 demolition match and squad wallet
##   - GdlAudioManager     second sound library (OST audio, separate from Xonotic sounds)
##   - GdlMoveParams       tactical ground movement profile for GdlPlayerMovement
##
## Run the scene, or call run_automated() from a test. No rendering is required.

var audio: GdlAudioManager
## Statistics of the last run (also read by Tests/OperationSteelTide/run_ost_tests.gd).
var last_stats: Dictionary = {}


func _ready() -> void:
	last_stats = run_automated()
	print("OST_DEMO_DONE ", last_stats)


## Run the whole demonstration and return statistics (also used by the test suite).
func run_automated() -> Dictionary:
	var stats: Dictionary = {
		"phases": [],
		"loadout_cost": 0,
		"credits_after_extraction": 0,
		"reputation_level": 0,
		"base_damage": 0.0,
		"build_damage": 0.0,
		"build_magazine": 0,
		"armor_first_hit_health": 0.0,
		"armor_second_hit_health": 0.0,
		"backpack_slots": 0,
		"backpack_value": 0,
		"rounds_played": 0,
		"round_winner": "",
		"economy_funds": 0,
		"audio_played": false,
		"audio_library_sounds": 0,
	}

	# 1. Wallet and deployment purchase (progression.json + weapons.json pricing).
	var wallet: GdlProgression = GdlOstAdapter.progression()
	var weapon_offer: Dictionary = {}
	for offer in GdlOstAdapter.progression_data().get("deployment", {}).get("weapons", []):
		if str(offer.get("id", "")) == "m4a1":
			weapon_offer = offer
	var armor_kit: Dictionary = {}
	for kit in GdlOstAdapter.progression_data().get("deployment", {}).get("armor_kits", []):
		if str(kit.get("id", "")) == "standard":
			armor_kit = kit
	var caliber: String = str(GdlOstAdapter.weapons_data().get("platforms", {}).get("m4a1", {}).get("caliber", "rifle"))
	var ammo_cost: int = GdlOstAdapter.ammo_price("uncommon", caliber, 90, int(weapon_offer.get("included_common_ammo", 0)))
	var total_cost: int = int(weapon_offer.get("price", 0)) + int(armor_kit.get("price", 0)) + ammo_cost
	stats["loadout_cost"] = total_cost
	wallet.spend(total_cost)
	wallet.credit_extraction(2450)
	stats["credits_after_extraction"] = wallet.credits
	stats["reputation_level"] = wallet.level()

	# 2. Weapon build: M4A1 with a tier-1 style attachment set.
	var base_stats: Dictionary = GdlOstAdapter.base_stats("m4a1")
	stats["base_damage"] = float(base_stats.get("damage", 0.0))
	var build: GdlWeaponBuild = GdlOstAdapter.weapon_build("m4a1", {
		"Optic": "optic_holo", "Barrel": "barrel_marksman", "Muzzle": "muzzle_suppressor",
		"Grip": "grip_vertical", "Stock": "stock_precision", "Magazine": "mag_extended",
	})
	var built: Dictionary = build.stats()
	stats["build_damage"] = float(built.get("damage", 0.0))
	stats["build_magazine"] = int(built.get("magazine_size", 0))

	# 3. Flat-protection armor on the shared combatant.
	var dummy := GdlCombatant.new()
	add_child(dummy)
	GdlOstAdapter.apply_armor_model(dummy, str(armor_kit.get("body_armor", "armor_carrier")))
	var hit1: Dictionary = dummy.take_damage(GdlDamageInfo.create(100.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	stats["armor_first_hit_health"] = float(hit1.get("health", 0.0))
	var hit2: Dictionary = dummy.take_damage(GdlDamageInfo.create(40.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	stats["armor_second_hit_health"] = float(hit2.get("health", 0.0))
	dummy.queue_free()

	# 4. Backpack: 8 base slots + the equipped pack capacity bonus.
	var backpack: GdlItemInventory = GdlItemInventory.new()
	var slots: int = GdlOstAdapter.backpack_capacity(8, str(armor_kit.get("backpack", "pack_assault")))
	backpack.configure(slots, 5)
	stats["backpack_slots"] = slots
	backpack.add({"kind": "medical", "grade": 0, "quantity": 3, "unit_value": 75, "stackable": true})
	backpack.add({"kind": "valuable", "grade": 2, "quantity": 1, "unit_value": 400, "stackable": false})
	stats["backpack_value"] = backpack.total_value()

	# 5. Mission state machine with the OST offline objectives.
	var mission: GdlMissionState = GdlOstAdapter.mission_state({"spawn_protection_seconds": 2.0})
	mission.phase_changed.connect(func(phase: String, _remaining: float) -> void:
		if not stats["phases"].has(phase):
			stats["phases"].append(phase))
	mission.start()
	mission.tick(1.0)
	mission.exit_deployment_zone()
	mission.report_gunshot(Vector3(10, 0, -4), 42.0)
	mission.raise_alarm()
	mission.advance_objective()
	mission.advance_objective()   # last objective done -> EXTRACTION
	mission.complete(true)

	# 6. Demolition: MR12 match and squad economy.
	var match_state: GdlRoundMatch = GdlOstAdapter.round_match()
	for i in range(40):
		if match_state.is_complete:
			break
		match_state.record_round(i % 3 != 2)   # squad A wins two of every three rounds
	stats["rounds_played"] = match_state.completed_rounds
	stats["round_winner"] = match_state.winner_side
	var eco: GdlRoundEconomy = GdlOstAdapter.round_economy()
	eco.record_round(false, false)
	eco.record_round(false, false)
	eco.spend(1900)
	stats["economy_funds"] = eco.funds

	# 7. Audio: register the OST library on the shared manager and play one report.
	if audio == null or not is_instance_valid(audio):
		audio = GdlAudioManager.new()
		add_child(audio)
	stats["audio_library_sounds"] = GdlOstAdapter.register_audio(audio)
	audio.set_library(GdlOstAdapter.LIBRARY_NAME)
	var player: AudioStreamPlayer3D = audio.play_at("m4a1_player_near", Vector3(0, 1.5, 0))
	stats["audio_played"] = player != null
	audio.set_library(GdlAudioManager.DEFAULT_LIBRARY)

	# 8. Movement profile (for a GdlPlayerMovement body in a real level).
	var params: GdlMoveParams = GdlOstAdapter.movement_params()
	stats["walk_speed"] = params.max_speed
	stats["gravity"] = params.gravity
	return stats
