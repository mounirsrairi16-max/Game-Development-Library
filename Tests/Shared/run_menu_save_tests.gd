extends SceneTree
## Test suite for the new shared menu / settings / save systems
## (Shared/Menus/*, Shared/Save/*) and the menus demo.
##
## Run:  godot --headless --path <project> -s Tests/Shared/run_menu_save_tests.gd
## Exit code 0 = all checks passed, 1 = at least one failed.

const TMP := "user://gdl_test_tmp/"
const DEMO_SCENE := "res://Examples/gdl_menus_demo/gdl_menus_demo.tscn"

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
	print("=== GDL MENU / SAVE TEST SUITE START ===")
	_clean_tmp()
	DirAccess.make_dir_recursive_absolute(TMP)
	_suite_settings()
	_suite_bindings()
	_suite_save_manager()
	await _suite_persist()
	await _suite_main_menu()
	await _suite_options_menu()
	await _suite_save_menu()
	await _suite_pause_menu()
	await _suite_demo()
	_suite_isolation()
	_clean_tmp()
	paused = false
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("=== GDL MENU / SAVE TEST SUITE RESULT: passed=%d failed=%d time=%.1fs ===" % [passed, failed, secs])
	for l in _fail_lines:
		print("FAILED: ", l)
	quit(0 if failed == 0 else 1)


# -----------------------------------------------------------------------------
func _suite_settings() -> void:
	_cat = "menus/settings"
	var path: String = TMP + "settings_a.cfg"
	var s := GdlGameSettings.new(path)
	_check(s.keys().size() == 13, "default_key_count", str(s.keys().size()))
	_check(is_equal_approx(float(s.get_value("master_volume")), 0.8), "default_master_volume")
	_check(s.get_value("window_size") == Vector2i(1280, 720), "default_window_size")
	_check(s.set_value("master_volume", 0.35) == true, "set_value_changed")
	_check(s.set_value("master_volume", 0.35) == false, "set_value_same_returns_false")
	s.set_value("master_volume", 5.0)
	_check(is_equal_approx(float(s.get_value("master_volume")), 1.0), "clamp_volume_high")
	s.set_value("mouse_sensitivity", -3.0)
	_check(is_equal_approx(float(s.get_value("mouse_sensitivity")), 0.05), "clamp_mouse_low")
	s.set_value("msaa_3d", 9)
	_check(int(s.get_value("msaa_3d")) == 3, "clamp_msaa")
	s.set_value("ui_scale", 10.0)
	_check(is_equal_approx(float(s.get_value("ui_scale")), 1.5), "clamp_ui_scale")
	var seen: Array = []
	s.changed.connect(func(key: String, value: Variant) -> void: seen.append([key, value]))
	s.set_value("invert_y", true)
	_check(seen.size() == 1 and seen[0][0] == "invert_y", "changed_signal")

	s.set_value("master_volume", 0.4)
	s.set_value("music_volume", 0.0)
	s.set_value("mouse_sensitivity", 1.1)
	var saved_signals: Array = []
	s.saved.connect(func() -> void: saved_signals.append(1))
	_check(s.save_settings() == true, "save_ok")
	_check(saved_signals.size() == 1, "saved_signal")
	_check(FileAccess.file_exists(path), "file_exists")
	_check(s.has_saved_file(), "has_saved_file")

	var s2 := GdlGameSettings.new(path)
	var loaded_signals: Array = []
	s2.loaded.connect(func() -> void: loaded_signals.append(1))
	_check(s2.load_settings() == true, "load_ok")
	_check(loaded_signals.size() == 1, "loaded_signal")
	_check(is_equal_approx(float(s2.get_value("master_volume")), 0.4), "roundtrip_master")
	_check(is_equal_approx(float(s2.get_value("mouse_sensitivity")), 1.1), "roundtrip_mouse")
	_check(bool(s2.get_value("invert_y")) == true, "roundtrip_bool")
	s2.apply()
	_check(AudioServer.get_bus_index("SFX") >= 0 and AudioServer.get_bus_index("Music") >= 0, "audio_buses_exist")
	var music_index: int = AudioServer.get_bus_index("Music")
	_check(AudioServer.is_bus_mute(music_index), "zero_volume_mutes_bus")
	var master_index: int = AudioServer.get_bus_index("Master")
	s2.set_value("music_volume", 0.6)
	s2.set_value("master_volume", 0.4)
	s2.apply()
	_check(absf(AudioServer.get_bus_volume_db(master_index) - linear_to_db(0.4)) < 0.01, "master_db_applied")
	_check(not AudioServer.is_bus_mute(music_index), "music_unmuted")

	var s3 := GdlGameSettings.new(TMP + "does_not_exist.cfg")
	_check(s3.load_settings() == false, "missing_file_returns_false")
	_check(is_equal_approx(float(s3.get_value("master_volume")), 0.8), "missing_file_defaults")
	s3.reset_to_defaults(false)
	_check(not s3.has_saved_file(), "reset_does_not_save")


func _suite_bindings() -> void:
	_cat = "menus/bindings"
	var b := GdlInputBindings.new()
	b.reset_all()
	_check(GdlInputBindings.action_names().size() == 15, "action_count", str(GdlInputBindings.action_names().size()))
	_check(InputMap.has_action("move_forward") and InputMap.has_action("pause"), "actions_registered")
	_check(InputMap.has_action("ui_accept"), "ui_actions_untouched")
	_check(b.binding_text("move_forward") == "W / LY-", "binding_text", b.binding_text("move_forward"))
	_check(b.binding_text("fire") == "Mouse 1 / RT+", "binding_text_gamepad", b.binding_text("fire"))

	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	_check(b.rebind("jump", q) == true, "rebind_key_return")
	var jump_events: Array = b.events_of("jump")
	var has_q: bool = false
	var has_space: bool = false
	for d in jump_events:
		if str(d["device"]) == "key" and int(d["keycode"]) == KEY_Q:
			has_q = true
		if str(d["device"]) == "key" and int(d["keycode"]) == KEY_SPACE:
			has_space = true
	_check(has_q and not has_space, "key_replaced")
	_check(jump_events.size() == 2, "gamepad_binding_kept", str(jump_events.size()))
	var input_has_q: bool = false
	for ev in InputMap.action_get_events("jump"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_Q:
			input_has_q = true
	_check(input_has_q, "inputmap_updated")

	# Rebinding jump to W must remove W from move_forward (conflict).
	var w := InputEventKey.new()
	w.physical_keycode = KEY_W
	b.rebind("jump", w)
	_check(not b.binding_text("move_forward").contains("W"), "conflict_removed", b.binding_text("move_forward"))
	b.reset_all()

	# Gamepad button goes to the pad group only, keeps the key.
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_LEFT_SHOULDER
	b.rebind("jump", joy)
	_check(b.binding_text("jump") == "Space / Joy 9", "pad_group_rebind", b.binding_text("jump"))
	b.reset_all()

	# Unsupported events are rejected.
	_check(b.rebind("jump", InputEventAction.new()) == false, "unsupported_event_rejected")
	_check(b.rebind("no_such_action", q) == false, "unknown_action_rejected")

	# Event dictionary roundtrip and descriptions.
	for data in [{"device": "key", "keycode": KEY_W}, {"device": "mouse", "button": MOUSE_BUTTON_LEFT},
			{"device": "joy_button", "button": JOY_BUTTON_A}, {"device": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "value": 1.0}]:
		var ev: InputEvent = GdlInputBindings.dict_to_event(data)
		var back: Dictionary = GdlInputBindings.event_to_dict(ev)
		_check(back == data, "event_dict_roundtrip_" + str(data["device"]), str(back))
	_check(GdlInputBindings.describe({"device": "key", "keycode": KEY_ESCAPE}) == "Escape", "describe_key")
	_check(GdlInputBindings.event_to_dict(InputEventKey.new()).is_empty(), "empty_key_rejected")

	# Serialize / deserialize.
	var text: String = b.serialize()
	var b2 := GdlInputBindings.new()
	b2.reset_all()
	_check(b2.deserialize(text) == true, "deserialize_ok")
	_check(b2.serialize() == text, "serialize_stable")
	_check(b2.deserialize("{not json") == false, "deserialize_bad_json")
	_check(b2.binding_text("jump") == "Space / Joy 0", "bad_json_keeps_bindings")

	# Save / load into a ConfigFile that also holds options.
	var path: String = TMP + "bindings.cfg"
	var s := GdlGameSettings.new(path)
	s.set_value("master_volume", 0.25)
	s.save_settings()
	b.rebind("jump", q)
	_check(b.save(path) == true, "save_ok")
	var b3 := GdlInputBindings.new()
	_check(b3.load_from(path) == true, "load_from_ok")
	_check(b3.binding_text("jump") == "Joy 0 / Q", "saved_binding_loaded", b3.binding_text("jump"))
	var s_after := GdlGameSettings.new(path)
	s_after.load_settings()
	_check(is_equal_approx(float(s_after.get_value("master_volume")), 0.25), "options_section_kept")
	var b4 := GdlInputBindings.new()
	_check(b4.load_from(TMP + "no_bindings.cfg") == false, "missing_file_false")
	_check(b4.binding_text("jump") == "Space / Joy 0", "missing_file_defaults")
	b.reset_action("jump")
	_check(b.binding_text("jump") == "Space / Joy 0", "reset_action")
	b.reset_all()


func _suite_save_manager() -> void:
	_cat = "menus/save_manager"
	var dir: String = TMP + "saves_a/"
	var m := GdlSaveManager.new(dir)
	m.default_slot_count = 3
	_check(not m.has_any_slot(), "empty_at_start")
	_check(m.last_slot() == "", "no_last_slot")
	_check(m.list_slots().is_empty(), "no_slots")
	_check(m.load_slot("1").is_empty(), "load_missing_returns_empty")
	_check(not m.has_slot("1"), "missing_has_slot_false")
	_check(m.save_slot("../evil", {"a": 1}) == false, "invalid_slot_rejected")
	_check(m.save_slot("", {"a": 1}) == false, "empty_slot_rejected")

	var signals: Array = []
	m.slot_saved.connect(func(slot: String) -> void: signals.append(["saved", slot]))
	m.slot_loaded.connect(func(slot: String, _d: Dictionary) -> void: signals.append(["loaded", slot]))
	m.slot_deleted.connect(func(slot: String) -> void: signals.append(["deleted", slot]))

	var image := Image.create(640, 360, false, Image.FORMAT_RGBA8)
	image.fill(Color("3fa9f5"))
	var state: Dictionary = {"scene": "arena", "score": 7, "nested": {"x": [1, 2, 3]}, "flag": true, "pos": [1.5, 2.5]}
	_check(m.save_slot("1", state, image, {"playtime": 12.5, "description": "first"}) == true, "save_slot_1")
	_check(m.has_slot("1"), "has_slot_1")
	_check(m.has_any_slot(), "has_any_slot")
	_check(FileAccess.file_exists(m.state_path("1")) and FileAccess.file_exists(m.meta_path("1")), "files_written")
	_check(FileAccess.file_exists(m.thumbnail_path("1")), "thumbnail_written")
	_check(not FileAccess.file_exists(m.state_path("1") + ".tmp"), "no_tmp_left")

	var meta: Dictionary = m.slot_meta("1")
	_check(str(meta.get("slot", "")) == "1", "meta_slot")
	_check(str(meta.get("scene", "")) == "arena", "meta_scene")
	_check(int(meta.get("saved_at", 0)) > 0, "meta_time")
	_check(str(meta.get("description", "")) == "first", "meta_extra")
	_check(is_equal_approx(float(meta.get("playtime", 0.0)), 12.5), "meta_playtime")
	_check(bool(meta.get("has_thumbnail", false)) == true, "meta_thumbnail_flag")
	var thumb: Image = m.slot_thumbnail("1")
	_check(thumb != null and thumb.get_size() == Vector2i(320, 180), "thumbnail_size", str(thumb.get_size()) if thumb != null else "null")

	var loaded: Dictionary = m.load_slot("1")
	var xs: Array = loaded.get("nested", {}).get("x", [])
	_check(xs.size() == 3 and int(xs[0]) == 1 and int(xs[2]) == 3, "load_nested", str(xs))
	_check(int(loaded.get("score", 0)) == 7 and bool(loaded.get("flag", false)), "load_values")
	_check(str(loaded.get("schema", "")) == GdlSaveManager.SCHEMA, "schema_stored")
	_check(m.load_slot("../evil").is_empty(), "load_invalid_slot")

	# Second and third slots, order and last slot.
	m.save_slot("2", {"scene": "arena", "score": 2})
	_check(m.list_slots().size() == 2 and m.list_slots()[0] == "1", "list_order")
	_check(m.last_slot() == "2", "last_slot_2")
	_check(str(m.free_slots()) == str(["3"]), "free_slots", str(m.free_slots()))
	_check(m.first_free_slot() == "3", "first_free_slot")
	m.save_slot("3", {"scene": "arena", "score": 3})
	_check(m.first_free_slot() == "", "no_free_slot")
	# Overwriting slot 1 moves it to the end of the order and clears its thumbnail when none is given.
	_check(m.save_slot("1", {"scene": "arena", "score": 99}) == true, "overwrite_slot_1")
	_check(str(m.list_slots()) == str(["2", "3", "1"]), "overwrite_moves_to_end", str(m.list_slots()))
	_check(not FileAccess.file_exists(m.thumbnail_path("1")), "old_thumbnail_removed")
	_check(m.slot_thumbnail("1") == null, "thumbnail_null_when_missing")
	_check(m.load_slot("1").get("score", 0) == 99, "overwrite_state")
	_check(m.slot_meta("1").get("description", "") == "", "overwrite_clears_extra")

	# Corrupt state file is rejected.
	var bad := FileAccess.open(m.state_path("2"), FileAccess.WRITE)
	bad.store_string("{broken json")
	bad.close()
	_check(m.load_slot("2").is_empty(), "corrupt_state_returns_empty")
	m.delete_slot("2")

	# Delete.
	_check(m.delete_slot("1") == true, "delete_slot_1")
	_check(not m.has_slot("1") and not DirAccess.dir_exists_absolute(m.slot_dir("1")), "deleted_dir_gone")
	_check(m.delete_slot("1") == false, "delete_missing_false")
	_check(m.last_slot() == "3", "last_after_delete", m.last_slot())
	var kinds: Array = []
	for entry in signals:
		kinds.append(entry[0])
	_check(str(kinds) == str(["saved", "loaded", "saved", "saved", "saved", "loaded", "deleted", "deleted"]), "signals_order", str(kinds))

	m.save_slot("extraslot", {"scene": "x"})
	_check(m.list_slots().has("extraslot"), "non_numeric_slot_listed")
	_check(str(m.free_slots()) == str(["1", "2"]), "free_slots_skip_named", str(m.free_slots()))
	m.delete_all_slots()
	_check(not m.has_any_slot() and not FileAccess.file_exists(m.index_path()), "delete_all")
	_check(m.list_slots().is_empty() and m.last_slot() == "", "clean_after_delete_all")

	# Slots found on disk but not in the index are still listed.
	var orphan := GdlSaveManager.new(TMP + "saves_b/")
	orphan.save_slot("5", {"scene": "arena"})
	var idx := ConfigFile.new()
	idx.load(orphan.index_path())
	idx.set_value("slots", "order", [])
	idx.set_value("slots", "last", "")
	idx.save(orphan.index_path())
	_check(str(orphan.list_slots()) == str(["5"]), "orphan_slot_listed", str(orphan.list_slots()))
	_check(orphan.last_slot() == "5", "orphan_last_slot")
	orphan.free()


func _suite_persist() -> void:
	_cat = "menus/persist"
	var dir: String = TMP + "saves_persist/"
	var m := GdlSaveManager.new(dir)
	var holder := Node3D.new()
	root.add_child(holder)
	var keeper := GdlPersistNode.new()
	keeper.name = "Keeper"
	keeper.persist_data = {"score": 4}
	holder.add_child(keeper)
	var probe: GdlPersistNode = load("res://Tests/Shared/persist_probe.tscn").instantiate()
	probe.name = "Probe"
	holder.add_child(probe)
	probe.persist_data = {"counter": 11}
	await process_frame
	_check(keeper.is_in_group("gdl_persist"), "auto_group")
	var captured: Dictionary = m.capture_persist(holder)
	_check(captured.has("Keeper") and captured.has("Probe"), "capture_keys", str(captured.keys()))
	_check(int(captured["Probe"]["data"].get("counter", 0)) == 11, "capture_data")
	_check(str(captured["Probe"]["scene"]).ends_with("persist_probe.tscn"), "capture_scene_path")

	keeper.persist_data = {"score": 0}
	probe.persist_data = {"counter": 0}
	var restored: int = m.restore_persist(holder, captured)
	_check(restored == 2, "restore_count", str(restored))
	_check(int(keeper.persist_data.get("score", -1)) == 4, "restore_keeper")
	_check(int(probe.persist_data.get("counter", -1)) == 11, "restore_probe")

	# A removed node with a scene path is re-created.
	holder.remove_child(probe)
	probe.free()
	await process_frame
	var recreated: int = m.restore_persist(holder, captured)
	var again: Node = holder.get_node_or_null("Probe")
	_check(recreated == 2 and again != null, "recreated_missing_node", str(recreated))
	_check(again != null and int(again.persist_data.get("counter", -1)) == 11, "recreated_data")
	_check(m.restore_persist(null, captured) == 0, "restore_null_safe")
	_check(m.capture_persist(null).is_empty(), "capture_null_safe")
	holder.queue_free()
	m.free()
	await process_frame


func _suite_main_menu() -> void:
	_cat = "menus/main_menu"
	var dir: String = TMP + "saves_menu/"
	var m := GdlSaveManager.new(dir)
	root.add_child(m)
	var opts := GdlGameSettings.new(TMP + "menu_opts.cfg")
	var binds := GdlInputBindings.new()
	binds.reset_all()
	var menu := GdlMainMenu.new()
	root.add_child(menu)
	menu.setup(m, opts, binds)
	await process_frame
	_check(menu.visible, "visible")
	_check(menu._continue_button.disabled, "continue_disabled_without_saves")
	_check(menu._load_button.disabled, "load_disabled_without_saves")
	var quit_seen: Array = []
	menu.quit_requested.connect(func() -> void: quit_seen.append(1))
	menu._on_continue_pressed()
	_check(menu._notice.text.contains("No saved game"), "continue_notice")
	menu._on_quit_pressed()
	_check(quit_seen.size() == 1, "quit_signal")

	# Continue and Load with a save present.
	m.save_slot("1", {"scene": "arena"})
	menu.refresh()
	_check(not menu._continue_button.disabled and not menu._load_button.disabled, "buttons_enabled_with_save")
	var continued: Array = []
	menu.continue_requested.connect(func(slot: String) -> void: continued.append(slot))
	menu._on_continue_pressed()
	_check(continued == ["1"], "continue_slot", str(continued))

	# New game signal.
	var new_games: Array = []
	menu.new_game_requested.connect(func() -> void: new_games.append(1))
	menu._on_new_game_pressed()
	_check(new_games.size() == 1, "new_game_signal")

	# Load sub-screen.
	var loads: Array = []
	menu.load_requested.connect(func(slot: String) -> void: loads.append(slot))
	menu.open_save_menu("load")
	await process_frame
	_check(menu.submenu != null and menu.save_menu != null, "load_submenu_open")
	_check(menu.save_menu.mode == "load", "load_mode")
	menu.save_menu._on_slot_pressed("1")
	await process_frame
	_check(loads == ["1"], "load_signal_from_list", str(loads))
	_check(menu.submenu == null, "submenu_closed_after_choice")
	menu.open_save_menu("load")
	_check(menu.handle_back() == true and menu.submenu == null, "back_closes_submenu")
	_check(menu.handle_back() == false, "back_without_submenu_false")

	# Options sub-screen.
	menu.open_options()
	await process_frame
	_check(menu.options_menu != null and menu.options_menu.visible, "options_submenu_open")
	menu.options_menu.set_option("sfx_volume", 0.2)
	menu.handle_back()
	await process_frame
	_check(menu.options_menu == null, "options_closed_by_back")
	_check(is_equal_approx(float(opts.get_value("sfx_volume")), 0.8), "unsaved_option_discarded")
	menu.open_save_menu("load")
	menu.open_options()
	_check(menu.save_menu == null and menu.options_menu != null, "one_submenu_at_a_time")

	menu.queue_free()
	m.free()
	await process_frame


func _suite_options_menu() -> void:
	_cat = "menus/options"
	var path: String = TMP + "options_b.cfg"
	var opts := GdlGameSettings.new(path)
	var binds := GdlInputBindings.new()
	binds.reset_all()
	opts.save_settings()
	binds.save(path)
	var options := GdlOptionsMenu.new()
	root.add_child(options)
	await process_frame
	options.open(opts, binds)
	await process_frame
	_check(options.visible, "visible")
	_check(options._tab_buttons.size() == 4, "four_tabs")
	_check(options._tab_buttons[0].text == "Gameplay" and options._tab_buttons[3].text == "Controls", "tab_names")
	_check(options.current_tab == 0, "starts_on_gameplay")
	_check(options._content.get_child_count() >= 6, "gameplay_rows", str(options._content.get_child_count()))

	options.set_option("master_volume", 0.5)
	var master_index: int = AudioServer.get_bus_index("Master")
	_check(options._dirty_options, "dirty_after_change")
	_check(absf(AudioServer.get_bus_volume_db(master_index) - linear_to_db(0.5)) < 0.01, "audio_applied_immediately")
	_check(options._status.text.contains("Apply"), "status_hint")

	# Back without apply restores disk value and engine state.
	options.back_without_saving()
	_check(not options.visible, "back_hides")
	_check(not options._dirty_options, "back_clears_dirty")
	_check(is_equal_approx(float(opts.get_value("master_volume")), 0.8), "back_restores_value")
	_check(absf(AudioServer.get_bus_volume_db(master_index) - linear_to_db(0.8)) < 0.01, "back_restores_audio")

	# Apply saves to disk.
	options.open(opts, binds)
	var applied: Array = []
	options.applied.connect(func() -> void: applied.append(1))
	options.set_option("mouse_sensitivity", 0.9)
	options.set_option("invert_y", true)
	options.apply_and_save()
	_check(applied.size() == 1, "applied_signal")
	_check(not options._dirty_options, "apply_clears_dirty")
	var fresh := GdlGameSettings.new(path)
	fresh.load_settings()
	_check(is_equal_approx(float(fresh.get_value("mouse_sensitivity")), 0.9) and bool(fresh.get_value("invert_y")), "apply_persisted")

	# Tabs rebuild content.
	options._select_tab(1)
	_check(options._content.get_child_count() >= 4, "audio_tab_rows")
	options._select_tab(2)
	_check(options._content.get_child_count() >= 6, "video_tab_rows")
	options._select_tab(3)
	_check(options._content.get_child_count() >= GdlInputBindings.action_names().size() + 2, "controls_tab_rows")
	_check(options._tab_buttons[3].button_pressed, "tab_button_pressed")

	# Rebinding through the menu: start capture, send a key, check binding and dirty flag.
	options._start_capture("jump")
	_check(options.capture_action == "jump", "capture_started")
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_F
	key_event.pressed = true
	options._input(key_event)
	_check(options.capture_action == "", "capture_finished")
	_check(binds.binding_text("jump") == "Joy 0 / F", "rebind_from_menu", binds.binding_text("jump"))
	_check(options._dirty_bindings, "bindings_dirty")
	options.apply_and_save()
	var fresh_binds := GdlInputBindings.new()
	_check(fresh_binds.load_from(path) and fresh_binds.binding_text("jump") == "Joy 0 / F", "binding_persisted")
	options._select_tab(3)
	options._start_capture("jump")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	options._input(esc)
	_check(options.capture_action == "" and binds.binding_text("jump") == "Joy 0 / F", "escape_cancels_capture")

	# Reset defaults.
	options.reset_defaults()
	_check(is_equal_approx(float(opts.get_value("mouse_sensitivity")), 0.25), "reset_settings")
	_check(binds.binding_text("jump") == "Space / Joy 0", "reset_bindings")
	options.back_without_saving()
	options.queue_free()
	await process_frame


func _suite_save_menu() -> void:
	_cat = "menus/save_menu"
	var m := GdlSaveManager.new(TMP + "saves_list/")
	m.default_slot_count = 3
	root.add_child(m)
	m.save_slot("2", {"scene": "arena"}, null, {"playtime": 3.5})
	var menu := GdlSaveMenu.new()
	root.add_child(menu)
	await process_frame
	var chosen: Array = []
	var deleted: Array = []
	var closed: Array = []
	menu.slot_chosen.connect(func(slot: String, mode: String) -> void: chosen.append([slot, mode]))
	menu.slot_deleted.connect(func(slot: String) -> void: deleted.append(slot))
	menu.closed.connect(func() -> void: closed.append(1))

	menu.open("save", m)
	await process_frame
	_check(menu.visible and menu.mode == "save", "save_mode")
	_check(menu._title.text == "Save Game", "save_title")
	_check(menu._list.get_child_count() == 3, "rows_equal_slot_count", str(menu._list.get_child_count()))
	_check(menu._items.has("1") and menu._items.has("2") and menu._items.has("3"), "rows_for_all_slots")
	_check(menu._items["2"]["delete"] != null and menu._items["1"]["delete"] == null, "delete_button_only_on_used")
	_check(menu._items["2"]["button"].text == "Overwrite" and menu._items["1"]["button"].text == "Save here", "button_texts")

	menu._on_slot_pressed("1")
	_check(chosen == [["1", "save"]], "empty_slot_saves_directly", str(chosen))
	menu._on_slot_pressed("2")
	_check(chosen.size() == 1 and menu._pending_action == "overwrite" and menu._pending_slot == "2", "overwrite_asks_first")
	menu._on_confirmed()
	_check(chosen.size() == 2 and chosen[1] == ["2", "save"], "overwrite_confirmed")

	menu.open("load", m)
	await process_frame
	_check(menu._title.text == "Load Game", "load_title")
	_check(menu._items["1"]["button"].disabled, "empty_slot_disabled_in_load")
	_check(not menu._items["2"]["button"].disabled, "used_slot_enabled_in_load")
	chosen.clear()
	menu._on_slot_pressed("1")
	_check(chosen.is_empty(), "empty_slot_ignored_in_load")
	menu._on_slot_pressed("2")
	_check(chosen == [["2", "load"]], "used_slot_loads", str(chosen))

	# Delete with confirmation.
	menu.open("save", m)
	await process_frame
	menu._on_delete_pressed("2")
	_check(menu._pending_action == "delete" and m.has_slot("2"), "delete_asks_first")
	menu._on_confirmed()
	_check(not m.has_slot("2") and deleted == ["2"], "delete_confirmed")
	_check(menu._list.get_child_count() == 3, "rows_after_delete")

	menu._on_back()
	_check(closed.size() == 1, "closed_signal")
	menu.queue_free()
	m.free()
	await process_frame


func _suite_pause_menu() -> void:
	_cat = "menus/pause_menu"
	var m := GdlSaveManager.new(TMP + "saves_pause/")
	m.default_slot_count = 3
	root.add_child(m)
	var opts := GdlGameSettings.new(TMP + "pause_opts.cfg")
	var binds := GdlInputBindings.new()
	binds.reset_all()
	var world: Dictionary = {"scene": "arena", "score": 5}
	var pause := GdlPauseMenu.new()
	root.add_child(pause)
	await process_frame
	var events: Array = []
	pause.resumed.connect(func() -> void: events.append("resumed"))
	pause.saved.connect(func(slot: String) -> void: events.append("saved:" + slot))
	pause.load_requested.connect(func(slot: String) -> void: events.append("load:" + slot))
	pause.quit_to_menu_requested.connect(func() -> void: events.append("quit_to_menu"))
	pause.open(m, opts, binds, "", func() -> Dictionary: return world, GdlPauseMenu.grab_thumbnail(pause))
	await process_frame
	_check(pause.visible, "visible")
	_check(paused, "tree_paused")
	_check(pause._slot_label.text.contains("No save"), "no_slot_text")
	_check(GdlPauseMenu.grab_thumbnail(pause) == null, "headless_thumbnail_null")

	pause.open_save_menu("save")
	await process_frame
	_check(pause.submenu != null and pause.save_menu != null, "save_submenu_open")
	pause.save_menu._on_slot_pressed("1")
	_check(m.has_slot("1") and events.has("saved:1"), "save_from_pause", str(events))
	var loaded: Dictionary = m.load_slot("1")
	_check(loaded.get("scene", "") == "arena" and int(loaded.get("score", 0)) == 5, "pause_saved_state")
	_check(paused and pause.visible and pause.submenu == null, "stays_paused_after_save")
	_check(pause.current_slot == "1", "slot_tracked")
	_check(pause._notice.text.contains("Saved"), "save_notice")

	pause.open_options()
	await process_frame
	_check(pause.options_menu != null, "options_open")
	pause.options_menu.back_without_saving()
	await process_frame
	_check(pause.options_menu == null and paused, "back_to_pause")

	pause.open_save_menu("save")
	pause.save_menu._on_slot_pressed("1")
	_check(pause.save_menu != null and pause.save_menu._pending_action == "overwrite", "overwrite_confirm_in_pause")
	pause.save_menu._on_confirmed()
	_check(pause.save_menu == null and pause.visible, "overwrite_from_pause")
	pause.open_save_menu("save")
	pause.save_menu._on_slot_pressed("2")
	_check(m.has_slot("2"), "second_slot_saved")

	pause.open_save_menu("load")
	pause.save_menu._on_slot_pressed("2")
	_check(events.has("load:2") and not paused and not pause.visible, "load_request_unpauses", str(events))

	pause.open(m, opts, binds, "2", func() -> Dictionary: return world)
	await process_frame
	_check(paused and pause._slot_label.text.contains("Active slot: 2"), "reopen_after_load")
	pause.save_to_slot("3")
	_check(m.has_slot("3"), "save_to_slot_direct")
	pause.close()
	_check(not paused and not pause.visible and events.has("resumed"), "close_resumes")

	pause.open(m, opts, binds, "3", func() -> Dictionary: return world)
	await process_frame
	pause._on_quit_to_menu()
	_check(not paused and events.has("quit_to_menu") and not pause.visible, "quit_to_menu_signal")

	# Missing state provider is reported, not crashed.
	pause.open(m, opts, binds, "3", Callable())
	await process_frame
	_check(pause.save_to_slot("1") == false and pause.last_status.contains("state"), "missing_provider_safe")
	pause.close()
	pause.queue_free()
	m.free()
	await process_frame
	paused = false


func _suite_demo() -> void:
	_cat = "menus/demo"
	var demo: Node = load(DEMO_SCENE).instantiate()
	root.add_child(demo)
	await process_frame
	await process_frame
	_check(demo.main_menu != null and demo.main_menu.visible and not demo.running, "starts_in_main_menu")
	var stats: Dictionary = demo.run_automated()
	var expected := {
		"settings_saved": true, "audio_applied": true, "settings_roundtrip": true, "settings_clamped": true,
		"rebind_ok": true, "rebind_applied": true, "bindings_saved": true, "bindings_roundtrip": true, "bindings_reset": true,
		"running_after_new_game": true, "main_menu_closed": true, "score_before_save": 1,
		"saved_slot_1": true, "has_slot_1": true, "meta_slot": "1", "meta_scene": "arena", "meta_has_time": true,
		"last_slot_is_1": true, "load_ok": true, "restored_score": 1, "restored_score_persist": 1,
		"restored_playtime": 12.5, "restored_coin_hidden": true,
		"saved_slot_2": true, "slots_two": true, "deleted_slot_1": true, "last_after_delete": "2",
		"main_menu_visible": true, "continue_enabled": true, "load_enabled": true,
		"options_open": true, "controls_tab_rows": true, "options_dirty": true, "options_discard": true,
		"save_menu_open": true, "save_menu_choice": [["2", "load"]], "loaded_from_menu": true, "options_persisted": true,
		"pause_opened": true, "paused_tree": true, "pause_save_menu_open": true, "pause_saved_slot_3": true,
		"pause_after_save": true, "pause_closed": true, "loaded_from_pause": true, "cleaned": true,
	}
	for key in expected:
		_check(stats.get(key) == expected[key], "stat_" + key, "got=" + str(stats.get(key)))
	_check(stats.get("restored_pos") is Vector3 and (stats["restored_pos"] as Vector3).distance_to(Vector3(3.0, 0.7, 2.5)) < 0.01, "restored_position", str(stats.get("restored_pos")))
	_check(str(stats.get("slots_after_delete")) == str(["2"]), "slots_after_delete", str(stats.get("slots_after_delete")))
	_check(not paused, "not_paused_after_automation")
	root.remove_child(demo)
	demo.free()
	await process_frame
	# Remove the demo user files.
	_clean_dir("user://gdl_menus_demo_saves/")
	if FileAccess.file_exists("user://gdl_menus_demo_options.cfg"):
		DirAccess.remove_absolute("user://gdl_menus_demo_options.cfg")
	var defaults := GdlGameSettings.new(TMP + "reset_end.cfg")
	defaults.apply()
	binds_reset()


func binds_reset() -> void:
	var b := GdlInputBindings.new()
	b.reset_all()


func _suite_isolation() -> void:
	_cat = "menus/isolation"
	var files: Array[String] = []
	for dir in ["res://Shared/Menus/", "res://Shared/Save/"]:
		var d := DirAccess.open(dir)
		_check(d != null, "dir_exists_" + dir.get_file())
		if d != null:
			for f in d.get_files():
				if f.ends_with(".gd"):
					files.append(dir + f)
	_check(files.size() == 9, "shared_file_count", str(files.size()))
	var banned: Array[String] = ["Xonotic", "xonotic", "OperationSteelTide", "operation_steel_tide", "GdlOstAdapter", "res://Games/"]
	var clean: bool = true
	for path in files:
		var text: String = FileAccess.get_file_as_string(path)
		for word in banned:
			if text.contains(word):
				clean = false
				print("BANNED '", word, "' in ", path)
	_check(clean, "shared_menus_save_no_game_names")
	var demo_text: String = FileAccess.get_file_as_string("res://Examples/gdl_menus_demo/gdl_menus_demo.gd")
	_check(not demo_text.contains("res://Games/"), "demo_no_game_packages")
	_check(ClassDB.class_exists("GdlGameSettings") == false, "classdb_untouched")


func _clean_tmp() -> void:
	for sub in ["saves_a/", "saves_b/", "saves_persist/", "saves_menu/", "saves_list/", "saves_pause/"]:
		_clean_dir(TMP + sub)
	if DirAccess.dir_exists_absolute(TMP):
		var d := DirAccess.open(TMP)
		if d != null:
			for f in d.get_files():
				d.remove(f)
			for sub in d.get_directories():
				_clean_dir(TMP + sub + "/")
		DirAccess.remove_absolute(TMP)


func _clean_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var d := DirAccess.open(path)
	if d != null:
		for f in d.get_files():
			d.remove(f)
		for sub in d.get_directories():
			_clean_dir(path.path_join(sub) + "/")
	DirAccess.remove_absolute(path)
