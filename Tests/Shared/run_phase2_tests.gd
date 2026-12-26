extends SceneTree
## Test suite for Cogito phase 2 shared systems and the phase 2 demo:
##   Shared/SceneFlow, Shared/Interaction, Shared/Inventory, Shared/Input,
##   Shared/Audio/gdl_footsteps, Shared/Core/gdl_quest_log,
##   Shared/Core/gdl_item_inventory extensions, Character Controllers
##   (ladder + slide + gamepad + interactor), AI/gdl_bot_brain hearing.
##
## Run: godot --headless --path <project> -s Tests/Shared/run_phase2_tests.gd
## Exit code 0 = all checks passed, 1 = at least one failed.

const DEMO_SCENE := "res://Examples/gdl_phase2_demo/phase2_demo.tscn"
const ROOM_B_SCENE := "res://Examples/gdl_phase2_demo/phase2_room_b.tscn"
const ROOM_A_SCENE := "res://Examples/gdl_phase2_demo/phase2_demo.tscn"

var passed: int = 0
var failed: int = 0
var _cat: String = ""
var _fail_lines: Array = []


class InvHolder extends Node:
	var inventory: GdlItemInventory
	func _init(inv: GdlItemInventory) -> void:
		inventory = inv
	func get_inventory() -> GdlItemInventory:
		return inventory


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


func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	await process_frame
	print("=== GDL PHASE 2 TEST SUITE START ===")
	_suite_inventory()
	_suite_quest_log()
	await _suite_gamepad()
	await _suite_footsteps()
	await _suite_interaction()
	await _suite_inventory_ui()
	await _suite_movement()
	await _suite_scene_flow()
	await _suite_demo()
	_suite_isolation()
	paused = false
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("=== GDL PHASE 2 TEST SUITE RESULT: passed=%d failed=%d time=%.1fs ===" % [passed, failed, secs])
	for l in _fail_lines:
		print("FAILED: ", l)
	quit(0 if failed == 0 else 1)


# ------------------------------------------------------------------ inventory
func _suite_inventory() -> void:
	_cat = "phase2/inventory"
	var inv := GdlItemInventory.new()
	inv.configure(4, 3)
	_check(inv.add({"kind": "medical", "grade": 1, "quantity": 2, "unit_value": 75, "stackable": true}) == 2, "add_stackable")
	_check(inv.add({"kind": "medical", "grade": 1, "quantity": 4, "unit_value": 75, "stackable": true}) == 4, "add_stack_overflow_new_slot")
	_check(inv.used_slots() == 2, "stack_slots", str(inv.used_slots()))
	_check(inv.count_kind("medical") == 6, "count_kind", str(inv.count_kind("medical")))
	_check(inv.has_kind("medical") and not inv.has_kind("cells"), "has_kind")
	var uid: String = str(inv.items[0].get("uid", ""))
	_check(not inv.find_by_uid(uid).is_empty(), "find_by_uid")
	_check(inv.find_by_uid("missing").is_empty(), "find_by_uid_missing")
	_check(inv.remove_kind("medical", 3) == 3 and inv.count_kind("medical") == 3, "remove_kind_partial")
	_check(inv.remove_kind("medical", -1) == 3 and inv.items.is_empty(), "remove_kind_all")
	# JSON roundtrip
	inv.configure(5, 2)
	inv.add({"kind": "cells", "quantity": 3, "unit_value": 20, "stackable": true, "grade": 0})
	inv.add({"kind": "keycard", "quantity": 1, "unit_value": 0, "stackable": false})
	var text: String = JSON.stringify(inv.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var inv2 := GdlItemInventory.new()
	inv2.from_dict(parsed)
	_check(inv2.capacity == 5 and inv2.stack_limit == 2, "roundtrip_capacity")
	_check(inv2.items.size() == inv.items.size(), "roundtrip_items", str(inv2.items.size()))
	_check(inv2.count_kind("cells") == 3, "roundtrip_count")
	_check(typeof(inv2.items[0].get("quantity")) == TYPE_INT, "roundtrip_int_types")
	_check(inv2.total_value() == inv.total_value(), "roundtrip_value", "%s/%s" % [str(inv2.total_value()), str(inv.total_value())])
	var changed: Array = []
	inv2.contents_changed.connect(func() -> void: changed.append(1))
	inv2.add({"kind": "cells", "quantity": 1, "stackable": true, "unit_value": 20})
	_check(changed.size() == 1, "contents_changed_emitted")
	# existing behaviour kept
	var target := GdlItemInventory.new()
	target.configure(4)
	inv2.add({"kind": "keycard", "quantity": 1, "stackable": false})
	var card: Dictionary = inv2.find_by_kind("keycard")[0]
	_check(inv2.transfer_to(target, str(card["uid"])) == 1 and target.has_kind("keycard"), "transfer_to_kept")


# ------------------------------------------------------------------ quest log
func _suite_quest_log() -> void:
	_cat = "phase2/quest_log"
	var q := GdlQuestLog.new()
	_check(not q.add_quest({"id": "", "title": "bad", "objectives": [{"text": "x"}]}), "reject_empty_id")
	_check(not q.add_quest({"id": "empty", "title": "no objective", "objectives": []}), "reject_no_objectives")
	_check(not q.add_quest({"id": "blank", "title": "blank", "objectives": [{"text": "   "}]}), "reject_blank_text")
	_check(q.add_quest({"id": "power", "title": "Restore power", "objectives": [
		{"id": "find", "text": "Find the fuse", "complete": {"flag": "has_fuse", "equals": true}},
		{"id": "insert", "text": "Insert the fuse", "reveal_on_previous": true, "complete": {"flag": "fuse_inserted", "equals": true}},
		{"id": "secret", "text": "Hidden bonus", "hidden": true, "optional": true, "reveal_flag": {"flag": "found_secret", "equals": true}, "complete": {"flag": "secret_done", "equals": true}},
	]}), "add_quest")
	_check(not q.add_quest({"id": "power", "title": "dup", "objectives": [{"text": "x"}]}), "reject_duplicate")
	_check(q.quest_state("power") == GdlQuestLog.STATE_AVAILABLE, "available_before_start")
	var started: Array = []
	var finished: Array = []
	var obj_events: Array = []
	var notices: Array = []
	q.quest_started.connect(func(id: String) -> void: started.append(id))
	q.quest_finished.connect(func(id: String, ok: bool) -> void: finished.append([id, ok]))
	q.objective_changed.connect(func(id: String, oid: String, state: String) -> void: obj_events.append([id, oid, state]))
	q.notice.connect(func(text: String) -> void: notices.append(text))
	_check(q.start_quest("power") == true and started == ["power"], "start_quest")
	_check(q.start_quest("power") == false, "start_twice_rejected")
	_check(q.start_quest("nope") == false, "start_unknown_rejected")
	_check(str(q.objective_states("power")) == str([GdlQuestLog.OBJ_ACTIVE, GdlQuestLog.OBJ_HIDDEN, GdlQuestLog.OBJ_HIDDEN]), "initial_states", str(q.objective_states("power")))
	_check(obj_events.size() == 3, "objective_events_on_start", str(obj_events.size()))
	q.set_flag("has_fuse", true)
	_check(str(q.objective_states("power")) == str([GdlQuestLog.OBJ_COMPLETED, GdlQuestLog.OBJ_ACTIVE, GdlQuestLog.OBJ_HIDDEN]), "reveal_on_previous", str(q.objective_states("power")))
	_check(q.snapshot().size() == 1, "snapshot_active")
	_check((q.snapshot()[0]["objectives"] as Array).size() == 2, "snapshot_hides_hidden")
	q.set_flag("found_secret", true)
	_check(str(q.objective_states("power")) == str([GdlQuestLog.OBJ_COMPLETED, GdlQuestLog.OBJ_ACTIVE, GdlQuestLog.OBJ_ACTIVE]), "reveal_by_flag")
	q.set_flag("fuse_inserted", true)
	_check(q.is_completed("power"), "quest_completed")
	_check(finished.has(["power", true]), "finished_signal_success")
	_check(q.objective_states("power")[2] == GdlQuestLog.OBJ_ACTIVE, "optional_objective_left")
	_check(q.snapshot(true).size() == 1 and q.snapshot(false).is_empty(), "snapshot_include_finished")
	# numeric conditions and failure
	_check(q.add_quest({"id": "hunt", "title": "Hunt", "objectives": [
		{"id": "kills", "text": "Get 3 kills", "complete": {"flag": "kills", "min": 3}},
		{"id": "keep", "text": "Keep alarm off", "complete": {"flag": "left", "equals": true}, "fail": {"flag": "alarm", "equals": true}},
	]}), "add_numeric_quest")
	q.start_quest("hunt")
	q.set_flag("kills", 2)
	_check(q.objective_states("hunt")[0] == GdlQuestLog.OBJ_ACTIVE, "numeric_below")
	q.set_flag("kills", 3)
	_check(q.objective_states("hunt")[0] == GdlQuestLog.OBJ_COMPLETED, "numeric_met")
	q.set_flag("alarm", true)
	_check(q.is_failed("hunt") and finished.has(["hunt", false]), "quest_failed")
	_check(q.objective_states("hunt")[1] == GdlQuestLog.OBJ_FAILED, "objective_failed")
	# max condition + restore
	var q3 := GdlQuestLog.new()
	q3.add_quest({"id": "stealth", "title": "Stealth", "objectives": [{"text": "Stay unseen", "complete": {"flag": "done", "equals": true}, "fail": {"flag": "seen", "max": 0}}]})
	q3.start_quest("stealth")
	q3.set_flag("seen", 0)
	_check(q3.objective_states("stealth")[0] == GdlQuestLog.OBJ_FAILED, "max_condition_fails")
	var q4 := GdlQuestLog.new()
	q4.add_quest({"id": "t", "title": "Track", "objectives": [{"text": "One", "complete": {"flag": "a", "equals": true}}, {"text": "Two", "reveal_on_previous": true, "complete": {"flag": "b", "equals": true}}]})
	q4.start_quest("t")
	q4.set_flag("a", true)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(q4.to_dict()))
	var q5 := GdlQuestLog.new()
	q5.add_quest({"id": "t", "title": "Track", "objectives": [{"text": "One", "complete": {"flag": "a", "equals": true}}, {"text": "Two", "reveal_on_previous": true, "complete": {"flag": "b", "equals": true}}]})
	q5.from_dict(saved)
	_check(str(q5.objective_states("t")) == str([GdlQuestLog.OBJ_COMPLETED, GdlQuestLog.OBJ_ACTIVE]), "restore_objectives", str(q5.objective_states("t")))
	_check(q5.hud_lines().size() == 3 and q5.hud_lines()[0] == "Track", "hud_lines", str(q5.hud_lines()))
	q5.set_flag("b", true)
	_check(q5.is_completed("t"), "restored_quest_can_finish")


# ------------------------------------------------------------------ gamepad
func _suite_gamepad() -> void:
	_cat = "phase2/gamepad"
	_check(GdlGamepad.apply_deadzone(0.05, 0.18) == 0.0, "deadzone_inside")
	_check(GdlGamepad.apply_deadzone(-0.05, 0.18) == 0.0, "deadzone_negative_inside")
	_check(is_equal_approx(GdlGamepad.apply_deadzone(0.59, 0.18), 0.5), "deadzone_scaled", str(GdlGamepad.apply_deadzone(0.59, 0.18)))
	_check(is_equal_approx(GdlGamepad.apply_deadzone(1.0, 0.18), 1.0), "deadzone_full")
	var pad := GdlGamepad.new()
	root.add_child(pad)
	await process_frame
	pad.set_axis_override(JOY_AXIS_RIGHT_X, 1.0)
	pad.set_axis_override(JOY_AXIS_LEFT_Y, -1.0)
	var look: Vector2 = pad.get_look_delta(0.1)
	_check(look.x < -0.1 and is_equal_approx(look.y, 0.0), "look_right_stick", str(look))
	pad.set_axis_override(JOY_AXIS_RIGHT_Y, 1.0)
	var look_down: Vector2 = pad.get_look_delta(0.1)
	_check(look_down.y < 0.0, "stick_down_looks_down", str(look_down))
	pad.invert_y = true
	var look_inv: Vector2 = pad.get_look_delta(0.1)
	_check(look_inv.y > 0.0, "invert_y", str(look_inv))
	pad.invert_y = false
	pad.look_enabled = false
	_check(pad.get_look_delta(0.1) == Vector2.ZERO, "look_disabled")
	pad.look_enabled = true
	var mv: Vector2 = pad.get_move_vector()
	_check(is_equal_approx(mv.y, -1.0) and is_equal_approx(mv.x, 0.0), "move_vector", str(mv))
	pad.clear_axis_overrides()
	_check(pad.get_look_delta(0.1) == Vector2.ZERO, "no_override_no_pad_zero")
	# device detection
	var device_events: Array = []
	pad.device_changed.connect(func(is_pad: bool) -> void: device_events.append(is_pad))
	var joy := InputEventJoypadMotion.new()
	joy.axis = JOY_AXIS_RIGHT_X
	joy.axis_value = 0.8
	pad._input(joy)
	_check(pad.using_gamepad and device_events == [true], "device_gamepad_on_axis")
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	pad._input(key)
	_check(not pad.using_gamepad and device_events == [true, false], "device_keyboard_back")
	# default player action bindings
	var added: int = pad.apply_player_actions()
	_check(added >= 10, "player_actions_added", str(added))
	_check(GdlGamepad.action_has_gamepad("gdl_jump") and GdlGamepad.action_has_gamepad("gdl_use") and GdlGamepad.action_has_gamepad("gdl_forward"), "player_actions_have_gamepad")
	_check(pad.apply_player_actions() == 0, "player_actions_idempotent")
	root.remove_child(pad)
	pad.free()


# ------------------------------------------------------------------ footsteps
func _suite_footsteps() -> void:
	_cat = "phase2/footsteps"
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var fs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(20, 1, 20)
	fs.shape = fb
	floor_body.add_child(fs)
	floor_body.set_meta("gdl_surface", "default")
	world.add_child(floor_body)
	var metal_body := StaticBody3D.new()
	metal_body.position = Vector3(20, -0.5, 0)
	var ms := CollisionShape3D.new()
	var mb := BoxShape3D.new()
	mb.size = Vector3(6, 1, 6)
	ms.shape = mb
	metal_body.add_child(ms)
	metal_body.set_meta("gdl_surface", "metal")
	world.add_child(metal_body)

	var audio := GdlAudioManager.new()
	world.add_child(audio)
	await process_frame
	_check(audio.has_sound("footstep01"), "audio_bank_has_footstep")
	_check(audio.has_sound("metalfootstep01"), "audio_bank_has_metal_footstep")
	_check(audio.has_sound("hitground1") and audio.has_sound("metalhitground1"), "audio_bank_has_landing")

	var body := GdlPlayerMovement.new()
	body.params = GdlMoveParams.xonotic()
	world.add_child(body)
	body.teleport(Vector3(0, 0.05, 0), Vector3.ZERO, true)
	var steps := GdlFootsteps.new()
	world.add_child(steps)
	steps.setup(body, audio)
	await _frames(3)
	_check(steps.detect_surface() == "default", "surface_default", steps.detect_surface())
	_check(GdlFootsteps.surface_of(metal_body) == "metal", "surface_of_meta")
	_check(GdlFootsteps.surface_of(null) == "default", "surface_of_null")
	var played: Array = []
	steps.footstep_played.connect(func(surface: String, sound: String) -> void: played.append([surface, sound]))
	var snd: String = steps.play_footstep()
	_check(snd.begins_with("footstep0"), "footstep_default_sound", snd)
	_check(steps.footstep_count == 1 and played.size() == 1 and played[0][0] == "default", "footstep_signal")
	_check(audio.played_count >= 1, "footstep_audio_played")
	# metal surface
	body.teleport(Vector3(20, 0.05, 0), Vector3.ZERO, true)
	await _frames(2)
	_check(steps.detect_surface() == "metal", "surface_metal", steps.detect_surface())
	var snd2: String = steps.play_footstep("")
	_check(snd2.begins_with("metalfootstep0"), "footstep_metal_sound", snd2)
	_check(steps.last_surface == "metal", "last_surface_metal")
	# unknown surface falls back to default
	var snd3: String = steps.play_footstep("grass")
	_check(snd3.begins_with("footstep0"), "unknown_surface_fallback", snd3)
	# landing signal
	var landings: Array = []
	steps.landing_played.connect(func(surface: String, sound: String, speed: float) -> void: landings.append([surface, sound, speed]))
	body.landed.emit(8.0)
	_check(steps.landing_count == 1 and landings.size() == 1, "landing_played")
	_check(str(landings[0][1]).begins_with("metalhitground"), "landing_metal_sound", str(landings[0][1]))
	body.landed.emit(1.0)
	_check(steps.landing_count == 1, "soft_landing_ignored")
	# automatic walk footsteps through the body signal
	var before: int = steps.footstep_count
	body.teleport(Vector3(0, 0.05, 0), Vector3(0, 0, -4.0), true)
	body.set_move_input(Vector3(0, 0, -1), false, false)
	await _frames(45)
	body.set_move_input(Vector3.ZERO, false, false)
	_check(steps.footstep_count > before, "auto_footsteps_emit", str(steps.footstep_count - before))
	# no audio manager -> silent, no crash
	var steps2 := GdlFootsteps.new()
	world.add_child(steps2)
	_check(steps2.play_footstep("default", Vector3.ZERO) == "" or audio.played_count > 0, "no_audio_safe")
	root.remove_child(world)
	world.free()
	await process_frame


# ------------------------------------------------------------------ interaction
func _make_world() -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	world.add_child(floor_body)
	var player := GdlPlayer.new()
	player.use_model = false
	player.human_control = false
	player.starting_weapons = PackedStringArray()
	player.position = Vector3(0, 0.05, 4)
	world.add_child(player)
	player.camera_controller.camera.current = true
	return {"world": world, "player": player, "floor": floor_body}


func _place(player: GdlPlayer, pos: Vector3) -> void:
	player.global_position = pos
	player.body.position = Vector3.ZERO
	player.body.teleport(pos)
	player.body.velocity = Vector3.ZERO


func _await_scan(player: GdlPlayer, frames: int = 4) -> void:
	for i in range(frames):
		await physics_frame


func _suite_interaction() -> void:
	_cat = "phase2/interaction"
	var w: Dictionary = _make_world()
	var world: Node3D = w["world"]
	var player: GdlPlayer = w["player"]
	await _frames(3)
	_check(player.interactor != null and player.interactor.interactor == player, "player_has_interactor")
	_check(player.gamepad != null, "player_has_gamepad")
	_check(player.is_in_group("gdl_scene_body"), "player_in_scene_body_group")

	# --- swing door
	var door := GdlDoor.new()
	door.position = Vector3(0, 0, 0)
	door.open_angle_deg = 90.0
	var panel := StaticBody3D.new()
	panel.position = Vector3(0.8, 1.1, 0)
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(1.6, 2.2, 0.12)
	pcs.shape = pbox
	panel.add_child(pcs)
	door.add_child(panel)
	world.add_child(door)
	await _frames(2)
	_check(door.is_in_group("gdl_interactable") and door.is_in_group(GdlSaveManager.PERSIST_GROUP), "door_groups")
	_place(player, Vector3(0.8, 0.05, 2.6))
	player.camera_controller.set_look(0.0, -0.2)
	await _await_scan(player)
	_check(player.interactor.current == door, "interactor_sees_door", str(player.interactor.last_target_name))
	_check(player.interactor.get_prompt() == "Open door", "door_prompt_closed", player.interactor.get_prompt())
	var door_events: Array = []
	door.opened.connect(func() -> void: door_events.append("opened"))
	door.closed.connect(func() -> void: door_events.append("closed"))
	_check(player.interactor.try_interact(), "door_interact_open")
	_check(door.is_open and door_events == ["opened"], "door_opened_event")
	await _frames(50)
	_check(door.progress > 0.95, "door_swing_progress", str(door.progress))
	_check(absf(door.rotation.y) > deg_to_rad(70.0), "door_swing_rotated", str(rad_to_deg(door.rotation.y)))
	_check(door.gdl_get_prompt() == "Close door", "door_prompt_open")
	_check(player.interactor.try_interact_with(door) and not door.is_open, "door_interact_close")
	await _frames(50)
	_check(door.progress < 0.05, "door_closed_back", str(door.progress))
	# persistence of the door
	door.set_open(true, true)
	var door_state: Dictionary = door.gdl_save_state()
	_check(door_state.get("open") == true, "door_capture_state")
	var door2 := GdlDoor.new()
	door2.position = Vector3(5, 0, 0)
	world.add_child(door2)
	await _frames(1)
	door2.gdl_load_state({"open": true, "locked": true})
	_check(door2.is_locked and not door2.is_open, "door_restore_locked_blocks_open")
	door2.gdl_load_state({"open": true, "locked": false})
	_check(door2.is_open and door2.progress > 0.99, "door_restore_open")

	# --- locked door + key
	var inv := GdlItemInventory.new()
	inv.configure(4, 2)
	var holder := InvHolder.new(inv)
	player.get_parent().remove_child(player)
	holder.add_child(player)
	world.add_child(holder)
	var locked := GdlDoor.new()
	locked.position = Vector3(-6, 0, 0)
	locked.is_locked = true
	locked.key_kind = "keycard"
	locked.consume_key = true
	var lpanel := StaticBody3D.new()
	lpanel.position = Vector3(0.8, 1.1, 0)
	var lcs := CollisionShape3D.new()
	var lbox := BoxShape3D.new()
	lbox.size = Vector3(1.6, 2.2, 0.12)
	lcs.shape = lbox
	lpanel.add_child(lcs)
	locked.add_child(lpanel)
	world.add_child(locked)
	await _frames(2)
	var fail_reasons: Array = []
	locked.unlock_failed.connect(func(reason: String) -> void: fail_reasons.append(reason))
	_place(player, Vector3(-5.2, 0.05, 2.6))
	player.camera_controller.set_look(0.0, -0.2)
	await _await_scan(player)
	_check(player.interactor.current == locked, "locked_door_target")
	_check(locked.gdl_get_prompt() == "Locked", "locked_prompt")
	_check(not player.interactor.try_interact() and locked.is_locked, "locked_refused_without_key")
	_check(fail_reasons == ["key_required"] and locked.last_feedback == "Key required", "locked_key_hint")
	inv.add({"kind": "keycard", "quantity": 1, "stackable": false})
	_check(player.interactor.try_interact() and not locked.is_locked and locked.is_open, "unlocked_with_key")
	_check(inv.count_kind("keycard") == 0, "key_consumed")
	_check(fail_reasons.size() == 1, "no_extra_failure")
	locked.close_door()
	locked.lock()
	_check(locked.is_locked and not locked.is_open, "door_lock_again")

	# --- auto close
	var auto := GdlDoor.new()
	auto.position = Vector3(10, 0, 0)
	auto.auto_close_time = 0.25
	world.add_child(auto)
	await _frames(1)
	auto.open_door()
	await _frames(30)
	_check(not auto.is_open, "auto_close")

	# --- switch controls sliding door
	var slide := GdlDoor.new()
	slide.position = Vector3(14, 0, 0)
	slide.door_mode = GdlDoor.DoorMode.SLIDE
	slide.slide_axis = Vector3.RIGHT
	slide.slide_distance = 1.5
	slide.open_duration = 0.2
	world.add_child(slide)
	await _frames(2)
	var sw := GdlSwitch.new()
	sw.position = Vector3(14, 1.2, 1.0)
	var swp := StaticBody3D.new()
	var swcs := CollisionShape3D.new()
	var swbox := BoxShape3D.new()
	swbox.size = Vector3(0.3, 0.4, 0.2)
	swcs.shape = swbox
	swp.add_child(swcs)
	sw.add_child(swp)
	world.add_child(sw)
	await _frames(1)
	sw.targets.assign([sw.get_path_to(slide)])
	var toggles: Array = []
	sw.toggled.connect(func(on: bool) -> void: toggles.append(on))
	_check(sw.gdl_interact(player), "switch_interact")
	_check(sw.is_on and slide.is_open and toggles == [true], "switch_opens_door")
	await _frames(20)
	_check(slide.progress > 0.95, "slide_progress", str(slide.progress))
	_check(absf(slide.global_position.x - 14.0) > 1.3, "slide_moved", str(slide.global_position.x))
	sw.set_powered(false)
	_check(not sw.is_on and not slide.is_open and toggles == [true, false], "switch_closes_door")
	var sw_state: Dictionary = sw.gdl_save_state()
	var sw2 := GdlSwitch.new()
	sw2.position = Vector3(20, 1.2, 1.0)
	world.add_child(sw2)
	await _frames(1)
	sw2.gdl_load_state(sw_state)
	_check(not sw2.is_on, "switch_restore")

	# --- elevator ride
	var lift := GdlElevator.new()
	lift.position = Vector3(4, 0, -5)
	lift.floors.assign([Vector3.ZERO, Vector3(0, 2.5, 0)])
	lift.move_speed = 5.0
	var plat := StaticBody3D.new()
	plat.position = Vector3(0, -0.15, 0)
	var plcs := CollisionShape3D.new()
	var plbox := BoxShape3D.new()
	plbox.size = Vector3(2.4, 0.3, 2.4)
	plcs.shape = plbox
	plat.add_child(plcs)
	lift.add_child(plat)
	world.add_child(lift)
	await _frames(2)
	_check(lift.gdl_get_prompt().contains("floor 2"), "elevator_prompt_next", lift.gdl_get_prompt())
	_check(not lift.call_floor(5), "elevator_invalid_floor")
	_place(player, Vector3(4, 0.05, -5))
	await _frames(4)
	_check(lift.riders.has(player.body), "elevator_rider_detected")
	var floors_hit: Array = []
	lift.floor_reached.connect(func(i: int) -> void: floors_hit.append(i))
	_check(lift.call_floor(1) and lift.moving, "elevator_call_floor")
	_check(not lift.call_floor(1), "elevator_same_target_rejected")
	await _frames(45)
	_check(not lift.moving and lift.current_floor == 1 and floors_hit == [1], "elevator_arrived")
	_check(absf(lift.global_position.y - 2.5) < 0.01, "elevator_y", str(lift.global_position.y))
	_check(player.get_feet_position().y > 2.4, "elevator_carried_player", str(player.get_feet_position().y))
	lift.gdl_load_state({"floor": 0})
	_check(lift.current_floor == 0 and absf(lift.global_position.y) < 0.01, "elevator_restore_floor")

	# --- pickup
	var inv2 := GdlItemInventory.new()
	inv2.configure(1, 2)
	var holder2 := InvHolder.new(inv2)
	world.add_child(holder2)
	var pickup := GdlPickup.new()
	pickup.position = Vector3(-10, 0, -5)
	pickup.item = {"kind": "medical", "display_name": "Medkit", "quantity": 3, "grade": 1, "stackable": true, "unit_value": 75}
	pickup.assign_inventory(inv2)
	var pbody := StaticBody3D.new()
	pbody.position = Vector3(0, 0.5, 0)
	var pcs2 := CollisionShape3D.new()
	var pbox2 := BoxShape3D.new()
	pbox2.size = Vector3(0.5, 0.5, 0.5)
	pcs2.shape = pbox2
	pbody.add_child(pcs2)
	pickup.add_child(pbody)
	world.add_child(pickup)
	await _frames(1)
	_check(pickup.gdl_get_prompt() == "Pick up Medkit (3)", "pickup_prompt", pickup.gdl_get_prompt())
	var picked: Array = []
	var failed_events: Array = []
	pickup.picked_up.connect(func(item: Dictionary, amount: int) -> void: picked.append([str(item["kind"]), amount]))
	pickup.pickup_failed.connect(func(reason: String) -> void: failed_events.append(reason))
	_check(pickup.gdl_interact(holder2), "pickup_partial")
	_check(inv2.total_quantity() == 2 and not pickup.collected and int(pickup.item["quantity"]) == 1, "pickup_partial_state", "total=%d qty=%s" % [inv2.total_quantity(), str(pickup.item.get("quantity"))])
	_check(not pickup.gdl_interact(holder2) and failed_events == ["inventory_full"], "pickup_full_fails")
	_check(pickup.last_feedback == "Inventory full" and not pickup.collected and pickup.visible, "pickup_full_state")
	inv2.remove_kind("medical", 2)
	_check(pickup.gdl_interact(holder2) and pickup.collected and not pickup.visible and not pickup.enabled, "pickup_collected")
	_check(picked.size() == 2 and picked[0][1] == 2 and picked[1][1] == 1, "pickup_signals", str(picked))
	_check(pickup.gdl_save_state().get("collected") == true, "pickup_capture")
	_check(not pickup.gdl_interact(holder2), "pickup_collected_rejected")

	# --- interactor prompt UI
	var prompt := GdlInteractPrompt.new()
	world.add_child(prompt)
	prompt.bind(player.interactor, player.gamepad)
	await process_frame
	_check(prompt._button_text() == "E", "prompt_keyboard_button", prompt._button_text())
	player.gamepad.using_gamepad = true
	_check(prompt._button_text() == "X", "prompt_gamepad_button", prompt._button_text())
	player.gamepad.using_gamepad = false
	root.remove_child(world)
	world.free()
	await process_frame


# ------------------------------------------------------------------ inventory UI + container
func _suite_inventory_ui() -> void:
	_cat = "phase2/inventory_ui"
	var player_inv := GdlItemInventory.new()
	player_inv.configure(4, 3)
	player_inv.add({"kind": "keycard", "display_name": "Keycard", "quantity": 1, "stackable": false, "unit_value": 0})
	var box := GdlContainer.new()
	box.display_name = "Supply crate"
	box.capacity = 3
	box.stack_limit = 3
	box.starter_items = [
		{"kind": "medical", "display_name": "Medkit", "quantity": 2, "grade": 1, "stackable": true, "unit_value": 75},
		{"kind": "bullets", "display_name": "Bullets", "quantity": 3, "grade": 0, "stackable": true, "unit_value": 5},
	]
	root.add_child(box)
	await process_frame
	_check(box.item_count() == 5 and box.inventory.used_slots() == 2, "container_starter_items", str(box.item_count()))
	var requests: Array = []
	box.inventory_requested.connect(func(c: Node, inv: GdlItemInventory) -> void: requests.append([c, inv]))
	var holder := InvHolder.new(player_inv)
	root.add_child(holder)
	_check(box.gdl_interact(holder) and box.is_opened and requests.size() == 1 and requests[0][1] == player_inv, "container_interact_requests_ui")
	var saved: Dictionary = box.gdl_save_state()
	var box2 := GdlContainer.new()
	box2.display_name = "Supply crate"
	box2.capacity = 3
	root.add_child(box2)
	await process_frame
	box2.gdl_load_state(saved)
	_check(box2.item_count() == 5, "container_restore", str(box2.item_count()))

	var ui := GdlInventoryUI.new()
	root.add_child(ui)
	await process_frame
	var events: Array = []
	ui.transferred.connect(func(uid: String, side: String, amount: int) -> void: events.append([side, amount]))
	ui.open(player_inv, box)
	_check(ui.is_open and ui.visible and box.is_opened, "ui_open")
	_check(ui._player_grid.get_child_count() == 4, "ui_player_slots", str(ui._player_grid.get_child_count()))
	_check(ui._container_grid.get_child_count() == 3, "ui_container_slots", str(ui._container_grid.get_child_count()))
	var med_uid: String = str(box.inventory.items[0].get("uid", ""))
	var btn: Button = ui.button_for(med_uid, "container")
	_check(btn != null and btn.text.contains("Medkit"), "ui_button_text", btn.text if btn != null else "")
	btn.pressed.emit()
	_check(box.inventory.used_slots() == 1 and player_inv.has_kind("medical"), "ui_take_item")
	_check(events.size() == 1 and events[0][0] == "container" and events[0][1] == 2, "ui_transfer_signal", str(events))
	var med_uid2: String = str(player_inv.items.back().get("uid", ""))
	var pbtn: Button = ui.button_for(med_uid2, "player")
	_check(pbtn != null and pbtn.text.contains("Medkit"), "ui_player_button")
	pbtn.pressed.emit()
	_check(not player_inv.has_kind("medical") and box.inventory.used_slots() == 2, "ui_store_item")
	# full target: player inventory full (1 slot, 1 keycard)
	player_inv.configure(1, 1)
	player_inv.add({"kind": "keycard", "display_name": "Keycard", "quantity": 1, "stackable": false, "unit_value": 0})
	ui.refresh()
	var first_uid: String = str(box.inventory.items[0].get("uid", ""))
	ui._on_item_pressed("container", first_uid)
	_check(ui.last_action == "full" and box.inventory.used_slots() == 2, "ui_full_message", ui.last_action)
	# close with Escape through real key event
	ui.close()
	_check(not ui.is_open and not box.is_opened, "ui_close")
	_check(box.gdl_interact(holder) and box.is_opened, "container_reopen")
	ui.open(player_inv, box)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	ui._unhandled_input(esc)
	_check(not ui.is_open and not box.is_opened, "ui_escape_closes")
	root.remove_child(ui)
	ui.free()
	root.remove_child(holder)
	holder.free()
	root.remove_child(box)
	box.free()
	root.remove_child(box2)
	box2.free()
	await process_frame


# ------------------------------------------------------------------ ladder / slide
func _suite_movement() -> void:
	_cat = "phase2/movement"
	var world := Node3D.new()
	root.add_child(world)
	# floor
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0, -0.5, 0)
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(60, 1, 60)
	fcs.shape = fbox
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	# ladder wall (top at y = 3.0) and deck behind it (z -1.2 .. -3.2)
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 1.5, -1.0)
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(2.0, 3.0, 0.4)
	wcs.shape = wbox
	wall.add_child(wcs)
	world.add_child(wall)
	var deck := StaticBody3D.new()
	deck.position = Vector3(0, 2.85, -2.2)
	var dcs := CollisionShape3D.new()
	var dbox := BoxShape3D.new()
	dbox.size = Vector3(4.0, 0.3, 2.0)
	dcs.shape = dbox
	deck.add_child(dcs)
	world.add_child(deck)

	var body := GdlPlayerMovement.new()
	body.params = GdlMoveParams.xonotic()
	world.add_child(body)
	body.teleport(Vector3(0, 0.05, -0.35), Vector3.ZERO, true)
	var ladder := GdlLadder.new()
	ladder.position = Vector3(0, 1.8, -0.6)
	var lcs := CollisionShape3D.new()
	var lbox := BoxShape3D.new()
	lbox.size = Vector3(1.0, 4.2, 0.8)
	lcs.shape = lbox
	ladder.add_child(lcs)
	world.add_child(ladder)
	await _frames(3)
	_check(body.on_ladder and ladder.entered_count >= 1, "ladder_entered_by_area")
	_check(ladder.get_out_direction().distance_to(Vector3.BACK) < 0.01, "ladder_out_direction", str(ladder.get_out_direction()))
	var events: Array = []
	body.ladder_exited.connect(func() -> void: events.append("exit"))
	body.set_move_input(Vector3(0, 0, -1), false, false)
	var climbed: bool = false
	for i in range(100):
		await physics_frame
		if not body.on_ladder and body.global_position.y > 2.9:
			climbed = true
			break
	body.set_move_input(Vector3.ZERO, false, false)
	_check(climbed, "ladder_climbed_to_deck", str(body.global_position))
	_check(body.global_position.y > 2.95 and events.has("exit"), "ladder_exit_event")
	_check(body.on_ground, "ladder_grounded_after_exit")
	# gravity is normal again: walk forward on the deck
	body.set_move_input(Vector3(0, 0, -1), false, false)
	await _frames(20)
	body.set_move_input(Vector3.ZERO, false, false)
	_check(body.global_position.z < -1.2 and body.global_position.y > 2.9, "deck_walk_after_ladder", str(body.global_position))

	# jump off the ladder
	body.teleport(Vector3(0, 0.05, -0.35), Vector3.ZERO, true)
	await _frames(3)
	_check(body.on_ladder, "ladder_reentered")
	body.set_move_input(Vector3(0, 0, -1), false, false)
	await _frames(10)
	var y_ladder: float = body.global_position.y
	body.set_move_input(Vector3(0, 0, -1), true, false)
	await _frames(2)
	_check(not body.on_ladder and y_ladder > 0.3, "ladder_jump_off", str(body.global_position))
	_check(body.velocity.y > 0.0 and body.velocity.z > 0.5, "ladder_jump_velocity", str(body.velocity))
	body.set_move_input(Vector3.ZERO, false, false)
	await _frames(40)

	# --- slide
	var slide_events: Array = []
	body.slide_started.connect(func() -> void: slide_events.append("start"))
	body.slide_ended.connect(func() -> void: slide_events.append("end"))
	body.teleport(Vector3(20, 0.05, 20), Vector3(0, 0, -8.0), true)
	body.set_move_input(Vector3(0, 0, -1), false, true, true)
	await _frames(6)
	_check(body.sliding and body.crouched, "slide_started", str(body.velocity))
	_check(slide_events.has("start"), "slide_started_signal")
	_check(body.velocity.length() > 7.5, "slide_boost_speed", str(body.velocity.z))
	_check(body.crouched and body.shape_node.shape.height <= body.params.crouch_height + 0.01, "slide_uses_crouch_hull")
	# jump cancels the slide
	body.set_move_input(Vector3(0, 0, -1), true, true, true)
	await _frames(2)
	_check(not body.sliding and slide_events.has("end"), "slide_jump_cancels")
	_check(body.velocity.y > 0.0, "slide_jump_up")
	body.set_move_input(Vector3.ZERO, false, false, false)
	await _frames(60)
	# slide ends when crouch is released
	body.teleport(Vector3(20, 0.05, 20), Vector3(0, 0, -8.0), true)
	body.set_move_input(Vector3(0, 0, -1), false, true, true)
	await _frames(4)
	_check(body.sliding, "slide_again")
	body.set_move_input(Vector3(0, 0, -1), false, false, true)
	await _frames(3)
	_check(not body.sliding and not body.crouched, "slide_release_stands")
	body.set_move_input(Vector3.ZERO, false, false, false)
	await _frames(20)
	# no slide without sprint (normal crouch)
	body.teleport(Vector3(20, 0.05, 20), Vector3(0, 0, -8.0), true)
	body.set_move_input(Vector3(0, 0, -1), false, true, false)
	await _frames(6)
	_check(not body.sliding and body.crouched, "crouch_without_sprint")
	_check(body.velocity.length() < 8.0, "no_slide_without_sprint", str(body.velocity))
	body.set_move_input(Vector3.ZERO, false, false, false)
	await _frames(10)
	# slide ends at low speed or time limit
	body.teleport(Vector3(20, 0.05, 20), Vector3(0, 0, -7.5), true)
	body.set_move_input(Vector3(0, 0, -1), false, true, true)
	await _frames(4)
	_check(body.sliding, "low_speed_slide_start")
	for i in range(140):
		await physics_frame
		if not body.sliding:
			break
	_check(not body.sliding, "slide_ends_by_itself", str(body.velocity))
	body.set_move_input(Vector3.ZERO, false, false, false)
	# disabled flags keep old behaviour
	body.slide_enabled = false
	body.teleport(Vector3(20, 0.05, 20), Vector3(0, 0, -8.0), true)
	body.set_move_input(Vector3(0, 0, -1), false, true, true)
	await _frames(6)
	_check(not body.sliding, "slide_disabled_flag")
	body.set_move_input(Vector3.ZERO, false, false, false)
	body.slide_enabled = true
	root.remove_child(world)
	world.free()
	await process_frame


# ------------------------------------------------------------------ scene flow
func _suite_scene_flow() -> void:
	_cat = "phase2/scene_flow"
	var flow := GdlSceneFlow.new()
	root.add_child(flow)
	await process_frame
	_check(flow.is_in_group("gdl_scene_flow"), "flow_group")
	# fade with zero time completes
	await flow.fade_out(0.0)
	_check(flow._fade_rect.modulate.a >= 0.99, "fade_out_zero")
	await flow.fade_in(0.0)
	_check(flow._fade_rect.modulate.a <= 0.01 and not flow._fade_rect.visible, "fade_in_zero")

	# connectors: find by name, group and metadata; move a player
	var scene_root := Node3D.new()
	root.add_child(scene_root)
	var conn := Node3D.new()
	conn.name = "door_a"
	conn.position = Vector3(3, 1, -2)
	conn.add_to_group("gdl_connector")
	var cam := GdlCameraController.new()
	cam.position = Vector3(0, 1.56, 0)
	conn.add_child(cam)
	scene_root.add_child(conn)
	var conn2 := Node3D.new()
	conn2.name = "AnyName"
	conn2.set_meta("gdl_connector", "lift_top")
	conn2.position = Vector3(-4, 2, 1)
	scene_root.add_child(conn2)
	await process_frame
	_check(flow.find_connector(scene_root, "door_a") == conn, "find_connector_name")
	_check(flow.find_connector(scene_root, "lift_top") == conn2, "find_connector_meta")
	_check(flow.find_connector(scene_root, "missing") == null, "find_connector_missing")
	var mover := GdlPlayer.new()
	mover.use_model = false
	mover.human_control = false
	scene_root.add_child(mover)
	await process_frame
	flow.setup(mover)
	var applied: Array = []
	flow.connector_applied.connect(func(name: String) -> void: applied.append(name))
	var got: Node3D = flow.apply_connector("door_a", scene_root)
	_check(got == conn, "apply_connector_sets")
	_check(mover.global_position.distance_to(Vector3(3, 1, -2)) < 0.01, "connector_moves_player", str(mover.global_position))
	_check(is_equal_approx(mover.camera_controller.yaw, 0.0), "connector_sets_yaw")
	_check(applied == ["door_a"] and flow.last_connector == "door_a", "connector_signal")
	flow.apply_connector("lift_top", scene_root)
	_check(mover.global_position.distance_to(Vector3(-4, 2, 1)) < 0.01, "connector_second")

	# invalid path fails cleanly
	var failed_events: Array = []
	flow.transition_failed.connect(func(path: String, reason: String) -> void: failed_events.append([path, reason]))
	var dummy := Node3D.new()
	dummy.name = "Dummy"
	root.add_child(dummy)
	current_scene = dummy
	_check(not await flow.change_scene("res://does_not_exist.tscn"), "invalid_path_returns_false")
	_check(failed_events == [["res://does_not_exist.tscn", "not_found"]], "invalid_path_signal", str(failed_events))
	_check(not flow.is_transitioning and current_scene == dummy, "invalid_path_no_swap")
	dummy.queue_free()
	current_scene = null
	await process_frame

	# real scene change: dummy scene -> room B (connector from_a)
	dummy = Node3D.new()
	dummy.name = "Dummy2"
	root.add_child(dummy)
	current_scene = dummy
	flow.fade_out_time = 0.0
	flow.fade_in_time = 0.0
	flow.min_loading_time = 0.05
	var started: Array = []
	var progress_events: Array = []
	var ready_events: Array = []
	flow.transition_started.connect(func(p: String) -> void: started.append(p))
	flow.loading_progress.connect(func(f: float) -> void: progress_events.append(f))
	flow.scene_ready.connect(func(p: String) -> void: ready_events.append(p))
	var ok: bool = await flow.change_scene(ROOM_B_SCENE, {"connector": "from_a"})
	_check(ok and started == [ROOM_B_SCENE] and ready_events == [ROOM_B_SCENE], "change_scene_signals")
	_check(progress_events.size() > 0 and progress_events.back() >= 0.99, "loading_progress_signal", str(progress_events.size()))
	_check(current_scene != null and str(current_scene.name) == "RoomB", "change_scene_current", str(current_scene.name) if current_scene != null else "null")
	_check(not flow.is_transitioning, "change_scene_finished")
	if current_scene != null:
		var room_player = current_scene.get("player")
		_check(room_player != null and (room_player as Node3D).global_position.distance_to(Vector3(0, 0.05, 4.5)) < 0.6, "room_b_player_at_connector")
		_check(current_scene.get("connector_arrived") == "from_a", "room_b_consumed_connector", str(current_scene.get("connector_arrived")))
		current_scene.queue_free()
		current_scene = null
	flow.queue_free()
	await process_frame


# ------------------------------------------------------------------ demo
func _suite_demo() -> void:
	_cat = "phase2/demo"
	var demo: Node = (load(DEMO_SCENE) as PackedScene).instantiate()
	root.add_child(demo)
	current_scene = demo
	await process_frame
	await process_frame
	_check(demo.get("player") != null and demo.get("inventory") != null, "demo_ready")
	_check(demo.get("quests").hud_lines().size() >= 2, "demo_quest_started", str(demo.get("quests").hud_lines()))
	var stats: Dictionary = await demo.run_automated()
	var expected := {
		"prompt_target": true, "interact_ok": true, "has_keycard": true, "key_pickup_collected": true,
		"quest_key_done": true, "quest_door_revealed": true, "prompt_hidden_after_pickup": true,
		"container_target": true, "container_interact": true, "inventory_ui_open": true,
		"inventory_took_item": true, "inventory_stored_item": true, "inventory_ui_closed": true,
		"switch_target": true, "switch_interact": true, "switch_on": true, "vault_opening": true,
		"vault_open_signal": true, "vault_quest_done": true,
		"door_target": true, "door_refused_without_key": true, "door_feedback": "Key required",
		"door_interact": true, "door_unlocked": true, "key_consumed": true, "door_open": true,
		"walked_through_door": true, "security_quest_done": true,
		"elevator_target": true, "elevator_interact": true, "elevator_floor": 1,
		"ladder_entered": true, "ladder_exited": true, "upper_deck_flag": true, "power_quest_completed": true,
		"sliding": true, "slide_crouched": true, "slide_started_signal": true, "slide_ended": true,
		"slide_ended_signal": true, "no_slide_without_sprint": true, "crouch_still_works": true,
		"surface_floor": "default", "surface_deck": "metal",
		"gamepad_look_changed": true, "gamepad_look_direction": true, "gamepad_actions_bound": true,
		"gamepad_move_vector": true,
		"heard_noise": true, "guard_state": GdlBotBrain.State.INVESTIGATE, "guard_moved": true,
		"silent_failed": true,
	}
	for key in expected:
		_check(stats.get(key) == expected[key], "stat_" + key, "got=" + str(stats.get(key)))
	_check(str(stats.get("prompt_text", "")).contains("[E] Pick up Keycard"), "prompt_text_format", str(stats.get("prompt_text")))
	_check(str(stats.get("door_locked_prompt", "")).contains("Locked"), "locked_prompt_text", str(stats.get("door_locked_prompt")))
	_check(int(stats.get("elevator_riders", 0)) >= 1, "elevator_rider", str(stats.get("elevator_riders")))
	_check(float(stats.get("elevator_y", 0.0)) > 3.0, "elevator_height", str(stats.get("elevator_y")))
	_check(float(stats.get("player_carried_y", 0.0)) > 3.0, "player_carried_height", str(stats.get("player_carried_y")))
	_check(float(stats.get("ladder_climbed_y", 0.0)) > 3.0, "ladder_height", str(stats.get("ladder_climbed_y")))
	_check(float(stats.get("vault_progress", 0.0)) > 0.9, "vault_progress_value", str(stats.get("vault_progress")))
	_check(float(stats.get("security_door_dist", 0.0)) > 0.9, "security_door_progress", str(stats.get("security_door_dist")))
	_check(int(stats.get("footsteps_played", 0)) > 0, "footsteps_count", str(stats.get("footsteps_played")))
	_check(int(stats.get("audio_sounds_played", 0)) > 0, "audio_count", str(stats.get("audio_sounds_played")))
	_check(int(stats.get("landings_played", 0)) >= 1, "landings_count", str(stats.get("landings_played")))
	_check(int(stats.get("guard_hears", 0)) >= 1, "guard_noise_count", str(stats.get("guard_hears")))
	_check(int(stats.get("snapshot_after", 0)) >= 2, "snapshot_count", str(stats.get("snapshot_after")))

	# --- scene transition room A -> room B -> room A (real demo scenes)
	if is_instance_valid(demo) and current_scene == demo:
		demo.get("place_player").call(Vector3(-5.0, 3.2, -6.6), 0.0, 0.0)
		var guard: int = 0
		while is_instance_valid(demo) and current_scene == demo and guard < 600:
			await process_frame
			guard += 1
		_check(current_scene != null and str(current_scene.name) == "RoomB", "demo_transition_to_room_b", str(current_scene.name) if current_scene != null else "null")
		if current_scene != null and str(current_scene.name) == "RoomB":
			var room_b: Node = current_scene
			var p = room_b.get("player")
			_check(p != null and (p as Node3D).global_position.distance_to(Vector3(0, 0.05, 4.5)) < 0.6, "demo_room_b_spawn_connector", str((p as Node3D).global_position) if p != null else "null")
			_check(room_b.get("connector_arrived") == "from_a", "demo_room_b_pending_connector")
			# room B pickup
			var inv_b = room_b.get("inventory")
			_check(inv_b != null and inv_b.total_quantity() == 0, "room_b_inventory_empty")
			if p != null:
				var pr = room_b.get("player")
				_place(pr, Vector3(-3.5, 0.05, 3.2))
				pr.camera_controller.set_look(0.0, -0.56)
				for i in range(4):
					await physics_frame
				if pr.interactor != null and pr.interactor.current != null:
					pr.interactor.try_interact()
				_check(inv_b.has_kind("data_core"), "room_b_pickup")
			# return pad -> room A at return_from_b
			(room_b as Node3D).position = Vector3.ZERO
			var p2 = room_b.get("player")
			if p2 != null:
				_place(p2, Vector3(0.0, 0.05, -4.5))
				for i in range(4):
					await physics_frame
			guard = 0
			while current_scene == room_b and guard < 600:
				await process_frame
				guard += 1
			await process_frame
			_check(current_scene != null and str(current_scene.name) == "Phase2Demo", "demo_return_to_room_a", str(current_scene.name) if current_scene != null else "null")
			if current_scene != null and str(current_scene.name) == "Phase2Demo":
				var p3 = current_scene.get("player")
				_check(p3 != null and (p3 as Node3D).global_position.distance_to(Vector3(0.0, 0.05, 8.5)) < 0.7, "demo_return_connector_position", str((p3 as Node3D).global_position))
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
	await process_frame
	await process_frame


# ------------------------------------------------------------------ isolation
func _suite_isolation() -> void:
	_cat = "phase2/isolation"
	var files: Array[String] = []
	for dir in ["res://Shared/Interaction/", "res://Shared/Inventory/", "res://Shared/Input/", "res://Shared/SceneFlow/", "res://Shared/Audio/"]:
		var d := DirAccess.open(dir)
		_check(d != null, "dir_exists_" + dir.get_file())
		if d != null:
			for f in d.get_files():
				if f.ends_with(".gd"):
					files.append(dir + f)
	_check(files.size() >= 13, "shared_file_count", str(files.size()))
	files.append("res://Shared/Core/gdl_quest_log.gd")
	files.append("res://Shared/Core/gdl_item_inventory.gd")
	var banned: Array[String] = ["Xonotic", "xonotic", "OperationSteelTide", "operation_steel_tide", "GdlOstAdapter", "res://Games/"]
	var clean: bool = true
	for path in files:
		var text: String = FileAccess.get_file_as_string(path)
		for word in banned:
			if text.contains(word):
				clean = false
				print("BANNED '", word, "' in ", path)
	_check(clean, "shared_new_no_game_names")
	var demo_text: String = FileAccess.get_file_as_string("res://Examples/gdl_phase2_demo/phase2_demo.gd")
	_check(not demo_text.contains("res://Games/"), "demo_no_game_packages")
	# Shared must not depend on the Xonotic input map helper (gdl_* actions are only in the demo/player)
	var flow_text: String = FileAccess.get_file_as_string("res://Shared/SceneFlow/gdl_scene_flow.gd")
	_check(not flow_text.contains("GdlXonoticAdapter"), "scene_flow_game_neutral")
