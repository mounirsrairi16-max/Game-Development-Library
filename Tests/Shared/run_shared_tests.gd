extends SceneTree
## Shared (multi-game) test suite: the new shared systems and the additive
## extensions of existing GDL systems. It never reads anything from Games/.
##
## Run:  godot --headless --path <project> -s Tests/Shared/run_shared_tests.gd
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
	print("=== GDL SHARED TEST SUITE START ===")
	_suite_mission_state()
	_suite_progression()
	_suite_round_match()
	_suite_round_economy()
	_suite_weapon_build()
	_suite_inventory()
	await _suite_combatant_armor_model()
	await _suite_audio_libraries()
	_suite_weapon_db_library()
	_suite_no_game_dependency()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("=== GDL SHARED TEST SUITE RESULT: passed=%d failed=%d time=%.1fs ===" % [passed, failed, secs])
	for l in _fail_lines:
		print("FAILED: ", l)
	quit(0 if failed == 0 else 1)


# -----------------------------------------------------------------------------
func _suite_mission_state() -> void:
	_cat = "shared/mission"
	var m := GdlMissionState.new()
	var phases: Array = []
	var objectives_seen: Array = []
	var gunshots: Array = []
	var finished: Array = []
	m.phase_changed.connect(func(p: String, _r: float) -> void: phases.append(p))
	m.objective_changed.connect(func(i: int, id: String, text: String, ex: bool) -> void: objectives_seen.append([i, id, text, ex]))
	m.gunshot.connect(func(o: Vector3, r: float) -> void: gunshots.append([o, r]))
	m.finished.connect(func(ok: bool) -> void: finished.append(ok))
	m.configure([{"id": "relay", "text": "DISABLE THE RELAY"}, {"id": "manifest", "text": "RECOVER THE MANIFEST"}], {"spawn_protection_seconds": 2.0})
	_check(m.objective_count() == 2, "configure copies two objectives", "n=%d" % m.objective_count())
	_check(m.phase == GdlMissionState.PHASE_DEPLOYMENT and not m.started, "starts in DEPLOYMENT, not started", m.phase)
	m.tick(5.0)
	_check(is_equal_approx(m.remaining, 2.0), "tick before start does nothing", str(m.remaining))
	m.start()
	_check(m.is_deployment_protected() and is_equal_approx(m.remaining, 2.0), "start arms the deployment timer", str(m.remaining))
	_check(phases == ["DEPLOYMENT"], "start emits DEPLOYMENT", str(phases))
	_check(objectives_seen.size() == 1 and objectives_seen[0][1] == "relay", "first objective announced", str(objectives_seen))
	m.tick(0.5)
	_check(is_equal_approx(m.remaining, 1.5), "tick counts down", str(m.remaining))
	m.tick(3.0)
	_check(is_equal_approx(m.remaining, 0.0), "tick clamps at zero", str(m.remaining))
	m.exit_deployment_zone()
	_check(m.phase == GdlMissionState.PHASE_INFILTRATION and not m.is_deployment_protected(), "leaving the zone ends protection -> INFILTRATION", m.phase)
	m.report_gunshot(Vector3(3, 0, 4), 42.0)
	_check(m.phase == GdlMissionState.PHASE_CONTACT and gunshots.size() == 1, "gunshot -> CONTACT and signal", m.phase)
	m.raise_alarm()
	_check(m.phase == GdlMissionState.PHASE_COMBAT, "alarm -> COMBAT", m.phase)
	m.advance_objective()
	_check(m.objective_index == 1 and objectives_seen[-1][1] == "manifest" and not m.extraction_available(), "first objective advances", str(m.objective_index))
	m.advance_objective()
	_check(m.phase == GdlMissionState.PHASE_EXTRACTION and m.extraction_available(), "last objective -> EXTRACTION", m.phase)
	_check(bool(objectives_seen[-1][3]) and str(objectives_seen[-1][2]) == "REACH THE EXTRACTION ZONE", "extraction objective announced", str(objectives_seen[-1]))
	m.raise_alarm()
	_check(m.phase == GdlMissionState.PHASE_EXTRACTION, "alarm is ignored during EXTRACTION", m.phase)
	m.complete(true)
	_check(m.phase == GdlMissionState.PHASE_COMPLETE and m.is_finished() and m.is_success(), "complete(true) -> COMPLETE", m.phase)
	_check(finished == [true], "finished signal carries success", str(finished))
	m.complete(false)
	_check(m.phase == GdlMissionState.PHASE_COMPLETE, "second complete() is ignored", m.phase)
	m.advance_objective()
	_check(m.objective_index == 2, "advance after the result is ignored", str(m.objective_index))
	var f := GdlMissionState.new()
	f.configure(["ONLY ONE"], {})
	f.start()
	f.complete(false)
	_check(f.phase == GdlMissionState.PHASE_FAILED and not f.is_success(), "complete(false) -> FAILED", f.phase)
	var c := GdlMissionState.new()
	c.configure(["A", "B"], {"spawn_protection_seconds": 12.0})
	c.apply_network_state("EXTRACTION", 0.0, 2, false, false)
	_check(c.phase == "EXTRACTION" and c.extraction_available() and not c.is_deployment_protected(), "apply_network_state copies host state", c.phase)


# -----------------------------------------------------------------------------
func _suite_progression() -> void:
	_cat = "shared/progression"
	var p := GdlProgression.new()
	p.configure({"starting_credits": 18000, "max_level": 12, "curve_factor": 4000, "curve_exponent": 2})
	_check(p.credits == 18000 and p.level() == 1, "profile starts with 18000 credits at level 1", "credits=%d" % p.credits)
	_check(p.points_for_level(1) == 0 and p.points_for_level(2) == 4000 and p.points_for_level(3) == 16000, "curve factor * (level-1)^2", "%d/%d/%d" % [p.points_for_level(1), p.points_for_level(2), p.points_for_level(3)])
	_check(p.points_for_level(12) == 484000, "level 12 needs 484000 points", str(p.points_for_level(12)))
	_check(p.level_for_points(3999) == 1 and p.level_for_points(4000) == 2 and p.level_for_points(15999) == 2 and p.level_for_points(16000) == 3, "level_for_points boundaries")
	_check(p.level_for_points(999999999) == 12, "level is capped at max_level", str(p.level_for_points(999999999)))
	_check(p.spend(4200) and p.credits == 13800 and p.deployment_count == 1, "spend 4200", "credits=%d" % p.credits)
	_check(not p.spend(999999) and p.credits == 13800 and p.deployment_count == 1, "overspend is rejected without change")
	_check(not p.spend(-5), "negative cost is rejected")
	_check(p.credit_extraction(2450) == 2450 and p.credits == 16250 and p.reputation_points == 2450 and p.successful_extractions == 1, "credit_extraction banks the value", "credits=%d rep=%d" % [p.credits, p.reputation_points])
	_check(p.credit_extraction(-100) == 0 and p.credits == 16250, "negative extraction value is ignored")
	_check(p.level_for_points(p.reputation_points) == 1, "2450 reputation points = level 1")
	p.extras["last_weapon"] = "m4a1"
	var path := "user://gdl_shared_test_profile.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(p.save(path), "save() succeeds", path)
	_check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"), "atomic save leaves only the target file")
	var loaded := GdlProgression.load_from(path, {"starting_credits": 18000, "max_level": 12, "curve_factor": 4000, "curve_exponent": 2})
	_check(loaded.credits == 16250 and loaded.reputation_points == 2450 and loaded.lifetime_extracted_value == 2450 and loaded.successful_extractions == 1 and loaded.deployment_count == 1, "load_from restores the wallet")
	_check(str(loaded.extras.get("last_weapon", "")) == "m4a1" and loaded.level() == 1, "extras and curve survive a save/load round trip")
	loaded.reputation_points = 16000
	_check(loaded.level() == 3, "level follows the restored points", str(loaded.level()))
	var fresh := GdlProgression.load_from("user://gdl_shared_missing_profile.json", {"starting_credits": 500, "max_level": 5, "curve_factor": 100, "curve_exponent": 1})
	_check(fresh.credits == 500 and fresh.reputation_points == 0, "missing save returns a fresh profile")
	var bad := FileAccess.open("user://gdl_shared_bad_profile.json", FileAccess.WRITE)
	bad.store_string("{not json")
	bad.close()
	var recovered := GdlProgression.load_from("user://gdl_shared_bad_profile.json", {"starting_credits": 700, "max_level": 3, "curve_factor": 10, "curve_exponent": 1})
	_check(recovered.credits == 700, "corrupt save falls back to a fresh profile")
	recovered.from_dict({"credits": -50, "reputation_points": -9, "lifetime_extracted_value": -1})
	_check(recovered.credits == 0 and recovered.reputation_points == 0 and recovered.lifetime_extracted_value == 0, "from_dict clamps negative values")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://gdl_shared_bad_profile.json"))


# -----------------------------------------------------------------------------
func _suite_round_match() -> void:
	_cat = "shared/round_match"
	var m := GdlRoundMatch.new()
	m.configure({"rounds_per_half": 12, "wins_required": 13, "overtime_lead": 2, "overtime_swap_interval": 4})
	_check(m.side_for_round(1) == "attackers" and m.side_for_round(12) == "attackers", "rounds 1-12 are attackers")
	_check(m.side_for_round(13) == "defenders" and m.side_for_round(24) == "defenders", "rounds 13-24 are defenders")
	_check(m.side_for_round(25) == "attackers" and m.side_for_round(28) == "attackers" and m.side_for_round(29) == "defenders", "overtime swaps every 4 rounds")
	var r := m.record_round(true)
	_check(r["score_a"] == 1 and r["score_b"] == 0 and r["winner_side"] == "attackers" and not r["complete"], "round 1 won by squad A", str(r))
	var swap_seen := false
	for i in range(11):
		var rr := m.record_round(true)
		if bool(rr["side_swap"]):
			swap_seen = true
	_check(m.completed_rounds == 12 and m.score_a == 12 and not m.is_complete, "12 straight wins do not end the match before halftime is over")
	_check(m.side_a() == "defenders", "halftime swaps squad A to defenders", m.side_a())
	var last := m.record_round(true)
	_check(last["complete"] and m.is_complete and m.winner_side == "attackers" and m.score_a == 13, "13th win completes the match", str(last))
	var before := m.record_round(false)
	_check(m.score_b == 0 and m.is_complete, "round after completion is rejected", str(before))
	var o := GdlRoundMatch.new()
	o.configure({"rounds_per_half": 12, "wins_required": 13, "overtime_lead": 2, "overtime_swap_interval": 4})
	# reach 12-12: alternate A, B
	for i in range(24):
		o.record_round(i % 2 == 0)
	_check(o.score_a == 12 and o.score_b == 12 and o.is_overtime and not o.is_complete, "12-12 enters overtime", "%d-%d" % [o.score_a, o.score_b])
	var ot1 := o.record_round(true)
	_check(not ot1["complete"] and bool(ot1["entered_overtime"]) == false and o.score_a == 13 and o.side_a() == "attackers", "overtime: one-round lead is not enough")
	_check(o.side_for_round(29) == "defenders", "overtime side swap every 4 rounds at round 29", o.side_for_round(29))
	var ot2 := o.record_round(true)
	_check(ot2["complete"] and o.winner_side == "attackers" and o.score_a == 14, "overtime: two-round lead wins", "%d-%d" % [o.score_a, o.score_b])
	var n := GdlRoundMatch.new()
	n.configure({"rounds_per_half": 12, "wins_required": 13, "overtime_lead": 2, "overtime_swap_interval": 4})
	n.apply_network_state(7, 4, 2, false, false)
	_check(n.completed_rounds == 6 and n.score_a == 4 and n.score_b == 2 and n.side_a() == "attackers", "apply_network_state copies the host score")


# -----------------------------------------------------------------------------
func _suite_round_economy() -> void:
	_cat = "shared/round_economy"
	var e := GdlRoundEconomy.new()
	e.configure({"starting_funds": 800, "maximum_funds": 9000, "win_reward": 3000, "loss_base_reward": 1900, "loss_streak_bonus": 500, "maximum_loss_streak": 4, "objective_bonus": 300, "buy_cap": 4400, "eco_threshold": 2000})
	_check(e.funds == 800 and e.loss_streak == 0, "wallet starts at 800")
	_check(e.should_eco() and not e.can_full_buy(), "800 is an eco round")
	var l1 := e.record_round(false)
	_check(l1 == 1900 and e.funds == 2700 and e.loss_streak == 1, "first loss pays 1900", str(l1))
	var l2 := e.record_round(false)
	_check(l2 == 2400 and e.funds == 5100 and e.loss_streak == 2, "second loss pays 2400", str(l2))
	e.record_round(false)
	var l4 := e.record_round(false)
	_check(l4 == 3400 and e.loss_streak == 4, "loss streak stops growing at 4", str(l4))
	var l5 := e.record_round(false, true)
	_check(l5 == 3400 + 300 and e.loss_streak == 4, "objective bonus adds 300 on a lost round", str(l5))
	var w := e.record_round(true)
	_check(w == 3000 and e.loss_streak == 0, "win pays 3000 and resets the streak", str(w))
	e.apply_network_funds(8800)
	_check(e.funds == 8800 and e.can_full_buy(), "funds capped and full buy available")
	e.record_round(true)
	_check(e.funds == 9000, "funds are capped at the maximum", str(e.funds))
	_check(e.spend(5000) == 5000 and e.funds == 4000, "spend takes funds", str(e.funds))
	_check(e.spend(99999) == 4000 and e.funds == 0, "spend never goes below zero", str(e.funds))
	e.record_round(false)
	var other := GdlRoundEconomy.new()
	other.configure({"starting_funds": 800, "maximum_funds": 9000, "win_reward": 3000, "loss_base_reward": 1900, "loss_streak_bonus": 500, "maximum_loss_streak": 4, "objective_bonus": 300, "buy_cap": 4400, "eco_threshold": 2000})
	other.record_round(true)
	e.swap_with(other)
	_check(e.funds == 3800 and other.funds == 1900 and e.loss_streak == 0 and other.loss_streak == 1, "halftime swap exchanges funds and streaks", "%d/%d" % [e.funds, other.funds])


# -----------------------------------------------------------------------------
func _suite_weapon_build() -> void:
	_cat = "shared/weapon_build"
	var base := {"damage": 31.0, "effective_range": 125.0, "recoil": 1.0, "handling": 0.94, "fire_interval": 0.092, "magazine_size": 30, "sound_radius": 42.0}
	var catalog := {
		"barrel_marksman": {"damage_add": 3.0, "range_add": 38.0, "recoil_multiplier": 0.91, "handling_add": -0.12, "visual_scale": 1.28},
		"muzzle_suppressor": {"damage_add": -1.0, "range_add": 12.0, "recoil_multiplier": 0.92, "handling_add": -0.06, "sound_multiplier": 0.55, "visual_scale": 1.55},
		"optic_holo": {"range_add": 6.0, "handling_add": -0.02},
		"mag_extended": {"recoil_multiplier": 1.04, "handling_add": -0.11, "magazine_add": 15},
		"huge_handling": {"handling_add": 9.0, "damage_add": 500.0, "recoil_multiplier": 0.01, "magazine_add": -500, "range_add": -999.0},
	}
	var b := GdlWeaponBuild.new()
	b.configure(base, catalog)
	var s0 := b.stats()
	_check(is_equal_approx(float(s0["damage"]), 31.0) and int(s0["magazine_size"]) == 30 and is_equal_approx(float(s0["sound_radius"]), 42.0), "no attachments = base stats", str(s0))
	_check(b.equip("Barrel", "barrel_marksman") and b.equip("Muzzle", "muzzle_suppressor") and b.equip("Optic", "optic_holo"), "equip three attachments")
	_check(not b.equip("Barrel", "does_not_exist"), "unknown attachment is rejected")
	_check(b.equipped_ids().size() == 3, "one attachment per slot", str(b.equipped_ids()))
	var s1 := b.stats()
	_check(is_equal_approx(float(s1["damage"]), 33.0), "damage adds: 31 + 3 - 1 = 33", str(s1["damage"]))
	_check(is_equal_approx(float(s1["effective_range"]), 181.0), "range adds: 125 + 38 + 12 + 6 = 181", str(s1["effective_range"]))
	_check(is_equal_approx(float(s1["recoil"]), 1.0 * 0.91 * 0.92), "recoil multiplies: 0.8372", str(s1["recoil"]))
	_check(is_equal_approx(float(s1["handling"]), 0.74), "handling adds: 0.94 - 0.12 - 0.06 - 0.02 = 0.74", str(s1["handling"]))
	_check(is_equal_approx(float(s1["sound_radius"]), 42.0 * 0.55), "sound radius multiplies: 23.1", str(s1["sound_radius"]))
	_check(is_equal_approx(b.visual_scale(), 1.28 * 1.55), "visual scale is the product", str(b.visual_scale()))
	_check(b.equip("Magazine", "mag_extended") and int(b.stats()["magazine_size"]) == 45, "magazine adds 15")
	b.unequip("Muzzle")
	_check(b.equipped_ids().size() == 3 and is_equal_approx(float(b.stats()["damage"]), 34.0), "unequip restores the removed modifier", str(b.stats()["damage"]))
	var c := GdlWeaponBuild.new()
	c.configure(base, catalog, {"Muzzle": "huge_handling"})
	var sc := c.stats()
	_check(is_equal_approx(float(sc["damage"]), 531.0), "large positive damage is not needed by clamps", str(sc["damage"]))
	_check(is_equal_approx(float(sc["handling"]), 1.25), "handling clamps to handling_max 1.25", str(sc["handling"]))
	_check(is_equal_approx(float(sc["recoil"]), 0.45), "recoil clamps to 0.45", str(sc["recoil"]))
	_check(is_equal_approx(float(sc["effective_range"]), 25.0), "range clamps to 25", str(sc["effective_range"]))
	_check(int(sc["magazine_size"]) == 1, "magazine clamps to 1", str(sc["magazine_size"]))
	var empty := GdlWeaponBuild.new()
	_check(empty.stats().is_empty(), "empty build returns no stats")


# -----------------------------------------------------------------------------
func _suite_inventory() -> void:
	_cat = "shared/inventory"
	var inv := GdlItemInventory.new()
	inv.configure(3, 5)
	var added := inv.add({"kind": "medical", "grade": 0, "quantity": 7, "unit_value": 75, "stackable": true})
	_check(added == 7 and inv.used_slots() == 2 and inv.total_quantity() == 7, "7 stackable items use 2 slots (5 + 2)", "slots=%d" % inv.used_slots())
	var added2 := inv.add({"kind": "medical", "grade": 0, "quantity": 4, "unit_value": 75, "stackable": true})
	_check(added2 == 4 and inv.used_slots() == 3, "4 more top up the stack and open one slot", "slots=%d" % inv.used_slots())
	_check(inv.total_value() == 11 * 75, "stack value counts every unit", str(inv.total_value()))
	_check(inv.add({"kind": "valuable", "grade": 2, "quantity": 1, "unit_value": 400, "stackable": false}) == 0, "full container stores nothing")
	_check(inv.free_slots() == 0, "free slots = 0 when full")
	var uid: String = str(inv.items[0].get("uid", ""))
	var stash := GdlItemInventory.new()
	stash.configure(10, 20)
	_check(inv.transfer_to(stash, uid, 2) == 2, "transfer 2 units to the stash")
	_check(inv.total_quantity() == 9 and stash.total_quantity() == 2 and inv.total_value() == 9 * 75, "transfer moves quantity and value", "%d/%d" % [inv.total_quantity(), stash.total_quantity()])
	_check(inv.remove(uid, 1) == 1 and inv.total_quantity() == 8, "remove 1 unit")
	_check(inv.remove("no_such_uid", 1) == 0 and inv.total_quantity() == 8, "unknown uid removes nothing")
	var other := GdlItemInventory.new()
	other.configure(4, 10)
	_check(other.add({"kind": "valuable", "grade": 3, "quantity": 3, "unit_value": 100, "stackable": true}) == 3 and other.used_slots() == 1, "stackable items below the stack limit share one slot")
	_check(other.find_by_kind("valuable").size() == 1 and other.total_value() == 300, "find_by_kind and value", str(other.total_value()))
	var small := GdlItemInventory.new()
	small.configure(0, 1)
	_check(small.add({"kind": "x", "quantity": 1, "unit_value": 1}) == 0, "zero capacity stores nothing")


# -----------------------------------------------------------------------------
func _suite_combatant_armor_model() -> void:
	_cat = "shared/combatant_armor"
	var c := GdlCombatant.new()
	get_root().add_child(c)
	c.reset()
	c.add_armor(100.0)
	var r: Dictionary = c.take_damage(GdlDamageInfo.create(50.0, null, GdlDamageInfo.Kind.MACHINEGUN, "vortex"))
	_check(is_equal_approx(float(r["armor"]), 35.0) and is_equal_approx(float(r["health"]), 15.0) and is_equal_approx(c.armor, 65.0) and is_equal_approx(c.health, 85.0), "default percentage model unchanged: 50 dmg -> 35 armor, 15 health", str(r))
	c.reset()
	_check(is_equal_approx(c.armor, 0.0) and is_equal_approx(c.health, 100.0), "reset keeps the Xonotic starting values")
	c.set_flat_armor(0.54, 100.0, 0.55, 0.58)
	c.reset()
	_check(is_equal_approx(c.armor, 100.0) and is_equal_approx(c.armor_durability, 100.0) and c.armor_model == GdlCombatant.ARMOR_MODEL_FLAT, "set_flat_armor starts with a full armor meter and durability", "armor=%.1f" % c.armor)
	var h1: Dictionary = c.take_damage(GdlDamageInfo.create(100.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	_check(is_equal_approx(float(h1["health"]), 46.0), "full durability: 100 dmg * (1 - 0.54) = 46 health damage", str(h1["health"]))
	_check(is_equal_approx(float(h1["armor"]), 54.0), "flat absorbed share reported as armor damage", str(h1["armor"]))
	_check(is_equal_approx(c.health, 54.0) and is_equal_approx(c.armor_durability, 42.0) and is_equal_approx(c.armor, 42.0), "durability 100 - 100*0.58 = 42 and the armor meter follows", "hp=%.2f dur=%.2f armor=%.2f" % [c.health, c.armor_durability, c.armor])
	var expected_eff: float = 0.54 * lerpf(0.55, 1.0, 0.42)
	var h2: Dictionary = c.take_damage(GdlDamageInfo.create(40.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	_check(is_equal_approx(float(h2["health"]), 40.0 * (1.0 - expected_eff)), "weakened armor: 40 * (1 - 0.39906) = 24.0376", "%.4f vs %.4f" % [float(h2["health"]), 40.0 * (1.0 - expected_eff)])
	_check(is_equal_approx(c.armor_durability, 18.8) and is_equal_approx(c.armor, 18.8), "durability 42 - 40*0.58 = 18.8", str(c.armor_durability))
	c.armor_durability = 0.0
	c.armor = 0.0
	var h3: Dictionary = c.take_damage(GdlDamageInfo.create(10.0, null, GdlDamageInfo.Kind.MACHINEGUN, "ost:m4a1"))
	_check(is_equal_approx(float(h3["health"]), 10.0) and is_equal_approx(float(h3["armor"]), 0.0), "broken armor gives no protection", str(h3))
	var d := GdlCombatant.new()
	get_root().add_child(d)
	d.set_flat_armor(0.0, 0.0)
	d.reset()
	_check(is_equal_approx(d.armor, 0.0) and is_equal_approx(d.health, 100.0), "zero-protection gear leaves the combatant unarmored")
	var e: Dictionary = d.take_damage(GdlDamageInfo.create(30.0))
	_check(is_equal_approx(float(e["health"]), 30.0) and is_equal_approx(d.health, 70.0), "no gear: full damage to health", str(e))
	c.queue_free()
	d.queue_free()
	await process_frame


# -----------------------------------------------------------------------------
func _suite_audio_libraries() -> void:
	_cat = "shared/audio"
	var a := GdlAudioManager.new()
	get_root().add_child(a)
	await process_frame
	_check(a.active_library == GdlAudioManager.DEFAULT_LIBRARY and a.library_sound_count("xonotic") == 182, "default xonotic library keeps 182 sounds", "n=%d" % a.library_sound_count("xonotic"))
	var n := a.register_library("weapons_only", ["res://Audio/xonotic/weapons"])
	_check(n > 0 and a.has_library("weapons_only") and a.active_library == "xonotic", "register_library indexes a second library without switching", "n=%d" % n)
	_check(a.library_sound_count("weapons_only") < a.library_sound_count("xonotic"), "second library holds only its own folder")
	_check(a.list_libraries().size() == 2 and a.list_libraries().has("weapons_only"), "list_libraries reports both", str(a.list_libraries()))
	_check(a.set_library("weapons_only"), "set_library switches")
	_check(a.has_sound("arc_fire") and a.play_at("arc_fire", Vector3(0, 1, 0)) != null, "sound resolves in the selected library", "played=%d" % a.played_count)
	var s1 := a.get_stream("arc_fire")
	var s2 := a.get_stream("arc_fire", "xonotic")
	_check(s1 != null and s2 != null and s1.resource_path == s2.resource_path and s1.resource_path.begins_with("res://Audio/xonotic/weapons/"), "same name resolves per library", s1.resource_path if s1 != null else "null")
	_check(not a.set_library("no_such_library") and a.active_library == "weapons_only", "unknown library is rejected")
	a.set_library("xonotic")
	_check(a.play("arc_fire") != null, "default library still plays after switching back", "played=%d" % a.played_count)
	a.register_library("empty_lib", ["res://Audio/does_not_exist"])
	_check(a.set_library("empty_lib") and a.get_stream("arc_fire") == null, "empty library resolves nothing")
	_check(a.missing.has("empty_lib:arc_fire"), "missing sound is recorded per library", str(a.missing))
	a.set_library("xonotic")
	_check(a.get_stream("arc_fire") != null and not a.missing.has("xonotic:arc_fire"), "missing list does not leak to another library")
	a.queue_free()
	await process_frame


# -----------------------------------------------------------------------------
func _suite_weapon_db_library() -> void:
	_cat = "shared/weapon_db"
	var db := GdlWeaponDB.load_from("res://data/weapons.json")
	_check(db.ids().size() == 19, "base database has 19 Xonotic weapons", str(db.ids().size()))
	var added := db.add_library("alt", "res://data/weapons.json")
	_check(added == 19 and int(db.libraries.get("alt", 0)) == 19, "add_library adds 19 namespaced weapons", "added=%d" % added)
	var alt := db.get_def("alt:vortex")
	_check(alt != null and alt.id == "alt:vortex" and str(alt.extra.get("library", "")) == "alt" and str(alt.extra.get("local_id", "")) == "vortex", "namespaced id and library metadata", str(alt.id) if alt != null else "null")
	_check(db.get_def("vortex") != null and db.get_def("vortex").id == "vortex", "original Xonotic id is untouched")
	_check(db.ids().size() == 38, "ids() lists both libraries", str(db.ids().size()))
	_check(db.add_library("xonotic", "res://data/weapons.json") == 0, "the xonotic name is reserved")
	_check(db.add_library("missing", "res://data/does_not_exist.json") == 0 and db.get_def("missing:vortex") == null, "missing file adds nothing")
	_check(GdlWeaponDB.default_db().ids().size() == 19 and GdlWeaponDB.default_db().get_def("alt:vortex") == null, "default_db() is not affected by other databases")


# -----------------------------------------------------------------------------
func _suite_no_game_dependency() -> void:
	_cat = "shared/isolation"
	var offenders: Array = []
	var files: Array = []
	_collect("res://Shared/", files)
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		if text.findn("OperationSteelTide") >= 0 or text.findn("GdlOstAdapter") >= 0 or text.findn("operation_steel_tide") >= 0:
			offenders.append(f)
	_check(files.size() >= 6, "Shared/ contains the shared scripts", "n=%d" % files.size())
	_check(offenders.is_empty(), "Shared/ never references the Operation Steel Tide package", str(offenders))
	var gdl_files: Array = []
	for p in ["res://Core Systems/", "res://Audio/", "res://Shared/"]:
		_collect_files_only(p, gdl_files)
	var bad: Array = []
	for f in gdl_files:
		var t := FileAccess.get_file_as_string(f)
		if t.findn("res://Games/") >= 0:
			bad.append(f)
	_check(bad.is_empty(), "library code does not load game package paths", str(bad))


func _collect(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not fn.begins_with("."):
			var p := dir_path.path_join(fn)
			if d.current_is_dir():
				_collect(p, out)
			elif fn.ends_with(".gd"):
				out.append(p)
		fn = d.get_next()
	d.list_dir_end()


func _collect_files_only(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if not fn.begins_with(".") and not d.current_is_dir() and fn.ends_with(".gd"):
			out.append(dir_path.path_join(fn))
		fn = d.get_next()
	d.list_dir_end()
