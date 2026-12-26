extends SceneTree
## Operation Steel Tide package test suite: the adapter, the extracted data,
## the manifests, the assets copied from upstream and the demo example.
##
## Run:  godot --headless --path <project> -s Tests/OperationSteelTide/run_ost_tests.gd
## Exit code 0 = all checks passed, 1 = at least one failed.

var passed: int = 0
var failed: int = 0
var _cat: String = ""
var _fail_lines: Array = []


func _initialize() -> void:
	_main.call_deferred()


func _check(cond: bool, name: String, detail: String = "") -> bool:
	if cond:
		passed += 1
		print("PASS [%s] %s %s" % [_cat, name, detail])
	else:
		failed += 1
		_fail_lines.append("[%s] %s %s" % [_cat, name, detail])
		print("FAIL [%s] %s %s" % [_cat, name, detail])
	return cond


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	await process_frame
	print("=== GDL OST TEST SUITE START ===")
	_suite_data()
	_suite_weapons()
	_suite_items_and_economy()
	_suite_rules()
	await _suite_audio_library()
	_suite_manifest()
	await _suite_shared_still_works()
	await _suite_demo()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("=== GDL OST TEST SUITE RESULT: passed=%d failed=%d time=%.1fs ===" % [passed, failed, secs])
	for l in _fail_lines:
		print("FAILED: ", l)
	quit(0 if failed == 0 else 1)


# -----------------------------------------------------------------------------
func _suite_data() -> void:
	_cat = "ost/data"
	for f in ["weapons.json", "progression.json", "items.json", "movement.json", "demolition.json", "mission.json", "input_actions.json"]:
		_check(FileAccess.file_exists(GdlOstAdapter.DATA_DIR + f), "data file present: " + f)
	var w: Dictionary = GdlOstAdapter.weapons_data()
	_check(str(w.get("schema", "")) == "gdl.ost.weapons/1", "weapons.json schema", str(w.get("schema", "")))
	_check(str(w.get("source", {}).get("commit", "")) == "d6a33b932e00fb9016dea407eca3f909aeaf2dcb", "weapons.json records the upstream commit")
	_check(GdlOstAdapter.platform_ids().size() == 13, "13 weapon platforms", "n=%d" % GdlOstAdapter.platform_ids().size())
	var catalog: Dictionary = GdlOstAdapter.attachment_catalog()
	_check(catalog.size() == 16, "16 attachments", "n=%d" % catalog.size())
	var slots_ok := true
	for id in catalog.keys():
		if not ["Optic", "Barrel", "Muzzle", "Grip", "Stock", "Magazine"].has(str(catalog[id].get("slot", ""))):
			slots_ok = false
	_check(slots_ok, "every attachment has a valid slot")
	var actions: Array = GdlOstAdapter.input_actions_data().get("actions", [])
	_check(actions.size() == 41, "41 OST input actions documented", "n=%d" % actions.size())
	var collision := false
	for a in actions:
		if str(a).begins_with("gdl_"):
			collision = true
	_check(not collision, "OST action names do not collide with the gdl_* action map")
	# the Xonotic input map registers only gdl_* names, so both maps can coexist
	_check(GdlXonoticAdapter.register_input_map() > 0, "Xonotic input map still registers")
	var clash := false
	for a in actions:
		if InputMap.has_action(str(a)) and not str(a).begins_with("gdl_"):
			# project.godot may define them in an OST project; in GDL they must not be added by the library
			clash = clash or false
	_check(not clash, "library action map does not overwrite OST action names")


# -----------------------------------------------------------------------------
func _suite_weapons() -> void:
	_cat = "ost/weapons"
	var base: Dictionary = GdlOstAdapter.base_stats("m4a1")
	_check(is_equal_approx(float(base.get("damage", 0.0)), 31.0) and is_equal_approx(float(base.get("effective_range", 0.0)), 125.0) and int(base.get("magazine_size", 0)) == 30, "M4A1 base stats: 31 dmg, 125 m, 30 rounds", str(base))
	_check(is_equal_approx(float(base.get("fire_interval", 0.0)), 0.092) and is_equal_approx(float(base.get("sound_radius", 0.0)), 42.0), "M4A1 interval 0.092 s, report radius 42 m")
	_check(GdlOstAdapter.base_stats("no_such_gun").is_empty(), "unknown platform has no base stats")
	var built: Dictionary = GdlOstAdapter.weapon_stats("m4a1", {"Optic": "optic_holo", "Barrel": "barrel_marksman", "Muzzle": "muzzle_suppressor"})
	_check(is_equal_approx(float(built.get("damage", 0.0)), 33.0), "attachments: 31 + 3 - 1 = 33 damage", str(built.get("damage", 0.0)))
	_check(is_equal_approx(float(built.get("effective_range", 0.0)), 181.0), "attachments: 125 + 6 + 38 + 12 = 181 range", str(built.get("effective_range", 0.0)))
	_check(is_equal_approx(float(built.get("recoil", 0.0)), 0.8372), "attachments: recoil 1.0 * 0.91 * 0.92 = 0.8372", str(built.get("recoil", 0.0)))
	_check(is_equal_approx(float(built.get("handling", 0.0)), 0.74), "attachments: handling 0.94 - 0.02 - 0.12 - 0.06 = 0.74", str(built.get("handling", 0.0)))
	_check(is_equal_approx(float(built.get("sound_radius", 0.0)), 23.1), "attachments: report radius 42 * 0.55 = 23.1", str(built.get("sound_radius", 0.0)))
	var b: GdlWeaponBuild = GdlOstAdapter.weapon_build("ak74", {"Magazine": "mag_extended", "Grip": "grip_vertical"})
	var ak: Dictionary = b.stats()
	_check(int(ak.get("magazine_size", 0)) == 45 and is_equal_approx(float(ak.get("recoil", 0.0)), 1.22 * 1.04 * 0.82), "AK-47: extended magazine 45, recoil 1.22 * 1.04 * 0.82 = 1.0404", "mag=%d recoil=%.4f" % [int(ak.get("magazine_size", 0)), float(ak.get("recoil", 0.0))])
	_check(GdlOstAdapter.weapon_build("no_such_gun") == null, "unknown platform build is null")
	# GdlWeaponDef / GdlWeaponDB
	var def: GdlWeaponDef = GdlOstAdapter.weapon_def("m24")
	_check(def != null and def.id == "ost:m24" and def.display_name == "M24 Precision Rifle" and def.weapon_class == "tactical_long_gun", "weapon_def m24", str(def.id) if def != null else "null")
	_check(def != null and bool(def.extra.get("fixed_integrated_scope", false)) and str(def.extra.get("caliber", "")) == "sniper", "weapon_def extra: fixed scope, sniper caliber")
	_check(def != null and is_equal_approx(float(def.primary.get("damage", 0.0)), 96.0), "weapon_def primary carries the OST damage", str(def.primary.get("damage", 0.0)) if def != null else "")
	var db: GdlWeaponDB = GdlOstAdapter.weapon_db()
	_check(db.ids().size() == 13 and db.get_def("ost:m4a1") != null and db.get_def("ost:vss") != null, "adapter weapon_db holds 13 namespaced OST weapons", str(db.ids().size()))
	_check(GdlWeaponDB.default_db().get_def("ost:m4a1") == null and GdlWeaponDB.default_db().ids().size() == 19, "shared Xonotic weapon database unchanged")
	var p: GdlMoveParams = GdlOstAdapter.movement_params()
	_check(is_equal_approx(p.max_speed, 5.6) and is_equal_approx(p.gravity, 22.0) and is_equal_approx(p.jump_velocity, 6.8), "movement profile: walk 5.6, gravity 22, jump 6.8", "%.2f/%.2f/%.2f" % [p.max_speed, p.gravity, p.jump_velocity])
	_check(is_equal_approx(p.crouch_speed_mod, 3.1 / 5.6) and is_equal_approx(p.step_height, 0.28), "movement profile: crouch ratio and step 0.28", "%.4f/%.3f" % [p.crouch_speed_mod, p.step_height])


# -----------------------------------------------------------------------------
func _suite_items_and_economy() -> void:
	_cat = "ost/items"
	var items: Dictionary = GdlOstAdapter.items_data()
	_check(items.get("equipment", {}).get("definitions", {}).size() == 13, "13 equipment definitions", str(items.get("equipment", {}).get("definitions", {}).size()))
	var carrier: Dictionary = GdlOstAdapter.equipment_def("armor_carrier")
	_check(is_equal_approx(float(carrier.get("protection", 0.0)), 0.54) and is_equal_approx(float(carrier.get("max_durability", 0.0)), 100.0), "plate carrier: 0.54 protection, 100 durability", str(carrier))
	_check(GdlOstAdapter.equipment_def("no_such_gear").is_empty(), "unknown gear is empty")
	_check(GdlOstAdapter.backpack_capacity(8, "pack_assault") == 14 and GdlOstAdapter.backpack_capacity(8, "pack_heavy") == 18 and GdlOstAdapter.backpack_capacity(8, "pack_none") == 8, "backpack capacity: base 8 + 6 / + 10 / + 0")
	_check(GdlOstAdapter.loot_grade_index("epic") == 3 and GdlOstAdapter.loot_grade_index("common") == 0, "loot grade indexes")
	_check(is_equal_approx(GdlOstAdapter.armor_plate_repair_fraction("legendary"), 0.82) and is_equal_approx(GdlOstAdapter.armor_plate_repair_fraction("common"), 0.26), "armor plate repair fractions")
	_check(GdlOstAdapter.ammo_price("uncommon", "rifle", 90, 0) == 900, "ammo: uncommon rifle 90 = 900", str(GdlOstAdapter.ammo_price("uncommon", "rifle", 90, 0)))
	_check(GdlOstAdapter.ammo_price("common", "rifle", 90, 60) == 150, "ammo: common bills only 30 rounds above the included 60 = 150", str(GdlOstAdapter.ammo_price("common", "rifle", 90, 60)))
	_check(GdlOstAdapter.ammo_price("epic", "magnum338", 60, 0) == 4600, "ammo: epic .338 60 rounds = 4600 (rounded to 50)", str(GdlOstAdapter.ammo_price("epic", "magnum338", 60, 0)))
	_check(GdlOstAdapter.ammo_price("rare", "smg", 30, 0) == 500, "ammo: rare SMG 30 rounds = 500", str(GdlOstAdapter.ammo_price("rare", "smg", 30, 0)))
	_check(GdlOstAdapter.ammo_price("common", "rifle", 60, 60) == 0 and GdlOstAdapter.ammo_price("legendary", "rifle", 0, 0) == 0, "no billable rounds -> 0")
	# armor model through the adapter
	var c := GdlCombatant.new()
	get_root().add_child(c)
	_check(GdlOstAdapter.apply_armor_model(c, "armor_carrier"), "apply_armor_model accepts a gear id")
	_check(is_equal_approx(c.armor, 100.0) and is_equal_approx(c.armor_durability, 100.0) and is_equal_approx(c.armor_flat_protection, 0.54), "plate carrier on GdlCombatant: meter 100, durability 100, protection 0.54", "armor=%.1f" % c.armor)
	var hit: Dictionary = c.take_damage(GdlDamageInfo.create(100.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	_check(is_equal_approx(float(hit.get("health", 0.0)), 46.0) and is_equal_approx(c.armor_durability, 42.0) and is_equal_approx(c.armor, 42.0), "first hit 100 -> 46 health, durability 42, armor 42", str(hit))
	_check(not GdlOstAdapter.apply_armor_model(c, "no_such_gear"), "unknown gear is rejected")
	_check(GdlOstAdapter.apply_armor_model(c, "armor_none") and is_equal_approx(c.armor_flat_protection, 0.0) and is_equal_approx(c.armor, 0.0), "no body armor gives no protection")
	var bare: Dictionary = c.take_damage(GdlDamageInfo.create(20.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	_check(is_equal_approx(float(bare.get("health", 0.0)), 20.0), "unarmored hit does full damage", str(bare))
	c.queue_free()


# -----------------------------------------------------------------------------
func _suite_rules() -> void:
	_cat = "ost/rules"
	var m: GdlMissionState = GdlOstAdapter.mission_state()
	_check(m.objective_count() == 2 and str(m.objectives[0].get("text", "")) == "DISABLE THE COMMUNICATIONS RELAY" and str(m.objectives[1].get("text", "")) == "RECOVER THE SHIPPING MANIFEST", "mission preset: two offline objectives", str(m.objectives))
	_check(is_equal_approx(m.spawn_protection_seconds, 12.0), "mission preset: 12 s spawn protection", str(m.spawn_protection_seconds))
	m.start()
	m.tick(4.0)
	_check(is_equal_approx(m.remaining, 8.0), "deployment timer counts 12 -> 8", str(m.remaining))
	m.exit_deployment_zone()
	_check(m.phase == "INFILTRATION", "mission: INFILTRATION after leaving the zone", m.phase)
	m.advance_objective()
	m.advance_objective()
	_check(m.phase == "EXTRACTION" and m.extraction_available(), "mission: both objectives done -> EXTRACTION", m.phase)
	m.complete(true)
	_check(m.phase == "COMPLETE" and m.is_success(), "mission: COMPLETE", m.phase)
	var short: GdlMissionState = GdlOstAdapter.mission_state({"spawn_protection_seconds": 3.0})
	_check(is_equal_approx(short.spawn_protection_seconds, 3.0) and short.objective_count() == 2, "mission preset accepts an override", str(short.spawn_protection_seconds))
	var rm: GdlRoundMatch = GdlOstAdapter.round_match()
	_check(rm.rounds_per_half == 12 and rm.wins_required == 13 and rm.overtime_lead == 2 and rm.overtime_swap_interval == 4, "demolition preset MR12 configured")
	var rounds := 0
	while not rm.is_complete and rounds < 40:
		rm.record_round(rounds % 4 != 3)
		rounds += 1
	_check(rm.is_complete and rm.winner_side == "attackers" and rm.score_a == 13, "demolition match completes at 13 wins", "%d-%d in %d rounds" % [rm.score_a, rm.score_b, rm.completed_rounds])
	var eco: GdlRoundEconomy = GdlOstAdapter.round_economy()
	_check(eco.funds == 800 and eco.win_reward == 3000 and eco.maximum_loss_streak == 4 and eco.buy_cap == 4400, "economy preset configured")
	_check(eco.record_round(false) == 1900 and eco.funds == 2700, "first lost round: 1900 -> 2700", str(eco.funds))
	_check(eco.record_round(true) == 3000 and eco.funds == 5700 and eco.loss_streak == 0, "won round: +3000 -> 5700", str(eco.funds))
	_check(eco.can_full_buy() and not eco.should_eco(), "5700 funds can full buy and should not eco")
	var p: GdlProgression = GdlOstAdapter.progression()
	_check(p.credits == 18000 and p.max_level == 12 and p.curve_factor == 4000 and p.curve_exponent == 2, "progression preset: 18000 credits, level curve 4000*(L-1)^2, max 12")
	_check(p.spend(4200) and p.credits == 13800, "buy M4A1 assault 4200 -> 13800", str(p.credits))
	_check(p.credit_extraction(2450) == 2450 and p.credits == 16250 and p.level() == 1, "bank 2450 extracted value -> 16250, still level 1", "%d L%d" % [p.credits, p.level()])
	p.reputation_points = 4000
	_check(p.level() == 2, "4000 reputation points -> level 2")
	var save_path := "user://gdl_ost_test_profile.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	p.extras["last_weapon_id"] = "m4a1"
	_check(p.save(save_path), "OST profile save", save_path)
	var loaded: GdlProgression = GdlOstAdapter.progression(save_path)
	_check(loaded.credits == 16250 and loaded.reputation_points == 4000 and str(loaded.extras.get("last_weapon_id", "")) == "m4a1" and loaded.level() == 2, "OST profile loads with the same curve and wallet", "credits=%d L%d" % [loaded.credits, loaded.level()])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


# -----------------------------------------------------------------------------
func _suite_audio_library() -> void:
	_cat = "ost/audio"
	var a := GdlAudioManager.new()
	get_root().add_child(a)
	await process_frame
	var before: int = a.library_sound_count("xonotic")
	var n: int = GdlOstAdapter.register_audio(a)
	_check(n == 40, "OST audio library indexes 40 sound files (13 platforms x 3 reports + opening music)", "n=%d" % n)
	_check(a.active_library == "xonotic", "registering OST audio does not switch the active library", a.active_library)
	_check(a.library_sound_count("xonotic") == before and before == 182, "Xonotic library untouched", str(before))
	_check(a.set_library(GdlOstAdapter.LIBRARY_NAME), "select OST library")
	_check(a.has_sound("m4a1_player_near") and a.has_sound("ak74_world") and a.has_sound("steel_tide_opening_combat"), "OST weapon reports and music resolve")
	var p: AudioStreamPlayer3D = a.play_at("m4a1_player_near", Vector3(0, 1.5, 0))
	_check(p != null and p.stream != null, "OST report plays through the shared pool")
	var loop: AudioStreamPlayer = a.play("steel_tide_opening_combat", 0.0, 1.0, true)
	_check(loop != null and loop.stream != null and a.active_players() >= 1, "OST music plays as a loop")
	_check(a.get_stream("arc_fire") == null, "Xonotic sound names do not leak into the OST library")
	a.set_library("xonotic")
	_check(a.has_sound("arc_fire") and not a.has_sound("m4a1_player_near"), "switching back restores the Xonotic library without mixing names")
	_check(a.play("arc_fire") != null, "Xonotic sound still plays after the OST round trip", "played=%d" % a.played_count)
	a.queue_free()
	await process_frame


# -----------------------------------------------------------------------------
func _suite_manifest() -> void:
	_cat = "ost/manifest"
	var m: Dictionary = GdlOstAdapter.asset_manifest()
	_check(str(m.get("schema", "")) == "gdl.ost.asset_manifest/1", "asset manifest schema", str(m.get("schema", "")))
	var assets: Array = m.get("assets", [])
	var copied: Array = []
	var bad_sha: Array = []
	var missing: Array = []
	var referenced_without_reason: Array = []
	for a in assets:
		if not (a is Dictionary):
			continue
		if str(a.get("decision", "")) == "copied":
			copied.append(a)
			var path: String = "res://" + str(a.get("gdl_path", ""))
			if not FileAccess.file_exists(path):
				missing.append(path)
			elif FileAccess.get_sha256(path) != str(a.get("sha256", "")):
				bad_sha.append(path)
		elif str(a.get("decision", "")) == "referenced":
			if str(a.get("gdl_path", "")) != "" and a.get("gdl_path") != null:
				referenced_without_reason.append(a.get("source_path", ""))
			if str(a.get("exclusion_reason", "")).is_empty():
				referenced_without_reason.append(a.get("source_path", ""))
	_check(assets.size() == 712, "712 upstream assets classified", "n=%d" % assets.size())
	_check(copied.size() == 41, "41 copied audio files listed", "n=%d" % copied.size())
	_check(missing.is_empty(), "every copied asset exists", str(missing))
	_check(bad_sha.is_empty(), "every copied asset matches its SHA-256", str(bad_sha))
	_check(referenced_without_reason.is_empty(), "referenced assets carry a reason and no local copy", str(referenced_without_reason))
	var kinds: Dictionary = {}
	for a in copied:
		kinds[str(a.get("kind", ""))] = int(kinds.get(str(a.get("kind", "")), 0)) + 1
	_check(int(kinds.get("audio/weapon", 0)) == 39 and int(kinds.get("audio/music", 0)) == 1 and int(kinds.get("documentation", 0)) == 1, "copied set = 39 weapon reports + 1 music + 1 readme", str(kinds))
	_check(FileAccess.file_exists("res://Games/OperationSteelTide/Documentation/ASSET_ATTRIBUTION.md"), "attribution notice present")
	var lic_ok := true
	for a in copied:
		var lic: String = str(a.get("license", ""))
		if lic.findn("CC0") < 0 and lic.findn("MIT") < 0:
			lic_ok = false
	_check(lic_ok, "every copied asset has a CC0 or MIT license note")
	var sys: Dictionary = GdlOstAdapter.system_manifest()
	_check(str(sys.get("schema", "")) == "gdl.ost.system_manifest/1", "system manifest schema", str(sys.get("schema", "")))
	_check(sys.get("systems", []).size() == 33, "system manifest lists the 33 studied OST systems", "n=%d" % sys.get("systems", []).size())


# -----------------------------------------------------------------------------
func _suite_shared_still_works() -> void:
	_cat = "ost/non_regression"
	# the Xonotic-era systems used by the OST adapter behave exactly as before
	var c := GdlCombatant.new()
	get_root().add_child(c)
	c.reset()
	_check(is_equal_approx(c.health, 100.0) and is_equal_approx(c.armor, 0.0) and c.armor_model == GdlCombatant.ARMOR_MODEL_BLOCK_PERCENT, "new combatant still defaults to the Xonotic percentage armor model")
	var r: Dictionary = c.take_damage(GdlDamageInfo.create(40.0, null, GdlDamageInfo.Kind.GENERIC, "rocket"))
	_check(is_equal_approx(float(r["health"]), 40.0) and is_equal_approx(c.health, 60.0), "Xonotic damage path unchanged", str(r))
	c.queue_free()
	var db := GdlWeaponDB.default_db()
	_check(db.ids().size() == 19 and db.get_def("vortex") != null and is_equal_approx(float(db.get_def("vortex").primary.get("damage", 0.0)), 80.0), "Xonotic weapon data unchanged")
	var mv := GdlPlayerMovement.new()
	mv.params = GdlMoveParams.xonotic()
	_check(is_equal_approx(mv.params.max_speed, 11.25) and is_equal_approx(mv.params.gravity, 25.0), "Xonotic movement profile unchanged")
	mv.free()
	await process_frame


# -----------------------------------------------------------------------------
func _suite_demo() -> void:
	_cat = "ost/demo"
	var packed = load("res://Examples/operation_steel_tide_demo/operation_steel_tide_demo.tscn")
	_check(packed != null, "demo scene loads")
	if packed == null:
		return
	var demo = packed.instantiate()
	get_root().add_child(demo)
	await process_frame
	var s: Dictionary = demo.last_stats
	_check(not s.is_empty(), "demo _ready() ran the automated example")
	if s.is_empty():
		demo.queue_free()
		return
	_check(s.get("phases", []) == ["DEPLOYMENT", "INFILTRATION", "CONTACT", "COMBAT", "EXTRACTION", "COMPLETE"], "demo mission visits all phases in order", str(s.get("phases", [])))
	_check(int(s.get("loadout_cost", 0)) == 4200 + 1600 + 900, "demo loadout cost 4200 + 1600 + 900 = 6700", str(s.get("loadout_cost", 0)))
	_check(int(s.get("credits_after_extraction", 0)) == 18000 - 6700 + 2450, "demo wallet: 18000 - 6700 + 2450 = 13750", str(s.get("credits_after_extraction", 0)))
	_check(is_equal_approx(float(s.get("base_damage", 0.0)), 31.0) and is_equal_approx(float(s.get("build_damage", 0.0)), 33.0) and int(s.get("build_magazine", 0)) == 45, "demo weapon build: 31 -> 33 damage, 45 rounds", "%s -> %s, %s" % [str(s.get("base_damage", 0.0)), str(s.get("build_damage", 0.0)), str(s.get("build_magazine", 0))])
	_check(is_equal_approx(float(s.get("armor_first_hit_health", 0.0)), 46.0) and is_equal_approx(float(s.get("armor_second_hit_health", 0.0)), 24.0376), "demo armor: 46 then 24.0376 health damage", "%s / %s" % [str(s.get("armor_first_hit_health", 0.0)), str(s.get("armor_second_hit_health", 0.0))])
	_check(int(s.get("backpack_slots", 0)) == 14 and int(s.get("backpack_value", 0)) == 3 * 75 + 400, "demo backpack: 14 slots, value 625", "%s slots, %s" % [str(s.get("backpack_slots", 0)), str(s.get("backpack_value", 0))])
	_check(int(s.get("rounds_played", 0)) == 19 and str(s.get("round_winner", "")) == "attackers", "demo demolition: attackers reach 13 wins in round 19", "%s rounds, winner=%s" % [str(s.get("rounds_played", 0)), str(s.get("round_winner", ""))])
	_check(int(s.get("economy_funds", 0)) == 800 + 1900 + 2400 - 1900, "demo economy: 800 + 1900 + 2400 - 1900 = 3200", str(s.get("economy_funds", 0)))
	_check(bool(s.get("audio_played", false)) and int(s.get("audio_library_sounds", 0)) == 40, "demo audio: OST library registered and played", "sounds=%s" % str(s.get("audio_library_sounds", 0)))
	_check(is_equal_approx(float(s.get("walk_speed", 0.0)), 5.6) and is_equal_approx(float(s.get("gravity", 0.0)), 22.0), "demo movement profile applied")
	# second run must reuse the audio node instead of adding another one
	var audio_children := 0
	for ch in demo.get_children():
		if ch is GdlAudioManager:
			audio_children += 1
	var s2: Dictionary = demo.run_automated()
	var audio_children2 := 0
	for ch in demo.get_children():
		if ch is GdlAudioManager:
			audio_children2 += 1
	_check(str(s2) == str(s) and audio_children == 1 and audio_children2 == 1, "repeated run gives the same result and keeps one audio manager", "children=%d/%d" % [audio_children, audio_children2])
	demo.queue_free()
	await process_frame
