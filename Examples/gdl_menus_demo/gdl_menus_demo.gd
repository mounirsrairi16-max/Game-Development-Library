extends Node3D
## Menus / settings / save-and-load demo for the shared GDL systems.
##
## Shows the complete flow of the new shared systems:
##   GdlMainMenu      Continue / New Game / Load Game / Options / Quit
##   GdlOptionsMenu   Gameplay, Audio, Video and Controls (rebinding) tabs
##   GdlPauseMenu     Resume / Save Game / Load Game / Options / Quit to Main Menu
##   GdlSaveMenu      slot list with date, scene and screenshot thumbnail
##   GdlSaveManager   JSON slots, metadata, thumbnails, world persistence
##   GdlGameSettings  ConfigFile options applied to AudioServer and the window
##   GdlInputBindings rebinding of actions, saved in the same ConfigFile
##   GdlPersistNode   score keeper node saved and restored with the world
##
## Run the scene for the interactive demo, or call run_automated() from a test.
## Visual capture:  godot --path . res://Examples/gdl_menus_demo/gdl_menus_demo.tscn -- --visual-capture=<folder>

const SAVE_DIR := "user://gdl_menus_demo_saves/"
const OPTIONS_PATH := "user://gdl_menus_demo_options.cfg"
const ARENA_LIMIT := 10.0
const MOVE_SPEED := 6.0
const PLAYER_START := Vector3(0.0, 0.9, 0.0)

## World object saved through GdlPersistNode.
class ScoreKeeper extends GdlPersistNode:
	func _init() -> void:
		persist_data = {"score": 0}


var saves: GdlSaveManager
var settings: GdlGameSettings
var bindings: GdlInputBindings

var arena: Node3D
var player: MeshInstance3D
var camera: Camera3D
var keeper: ScoreKeeper
var coins: Array[MeshInstance3D] = []
var coin_taken: Array[bool] = []

var score: int = 0
var playtime: float = 0.0
var running: bool = false
var current_slot: String = ""
var last_stats: Dictionary = {}

var _ui_layer: CanvasLayer
var _menu_layer: CanvasLayer
var _hud_label: Label
var main_menu: GdlMainMenu = null
var pause_menu: GdlPauseMenu = null
var _visual_running: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	saves = GdlSaveManager.new(SAVE_DIR)
	add_child(saves)
	settings = GdlGameSettings.new(OPTIONS_PATH)
	bindings = GdlInputBindings.new()
	bindings.load_from(OPTIONS_PATH)
	settings.load_settings()
	settings.apply()
	_build_world()
	_build_ui()
	_show_main_menu()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-capture="):
			_run_visual_capture.call_deferred(arg.trim_prefix("--visual-capture="))
		elif arg == "--interactive-check":
			_run_interactive_check.call_deferred()


func _process(delta: float) -> void:
	if not running or get_tree().paused:
		return
	if Input.is_action_just_pressed("pause") and (pause_menu == null or not pause_menu.visible):
		open_pause()
		return
	playtime += delta
	var axis := Vector2.ZERO
	if InputMap.has_action("move_left") and InputMap.has_action("move_right"):
		axis = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		player.position.x = clampf(player.position.x + axis.x * MOVE_SPEED * delta, -ARENA_LIMIT, ARENA_LIMIT)
		player.position.z = clampf(player.position.z + axis.y * MOVE_SPEED * delta, -ARENA_LIMIT, ARENA_LIMIT)
	_try_collect()
	_update_hud()


# ------------------------------------------------------------------ world
func _build_world() -> void:
	arena = Node3D.new()
	arena.name = "Arena"
	add_child(arena)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0c1826")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6f8aa8")
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	arena.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	light.shadow_enabled = true
	light.light_energy = 1.1
	arena.add_child(light)

	_add_box("Floor", Vector3(0, -0.2, 0), Vector3(24, 0.4, 24), Color("1b2a33"), 0.9)
	_add_box("WallNorth", Vector3(0, 1.0, -10.4), Vector3(24, 2.4, 0.6), Color("243746"), 0.85)
	_add_box("WallWest", Vector3(-10.4, 1.0, 0), Vector3(0.6, 2.4, 24), Color("243746"), 0.85)
	_add_box("PillarA", Vector3(-4.5, 0.9, -3.0), Vector3(1.2, 2.2, 1.2), Color("d9822b"), 0.6)
	_add_box("PillarB", Vector3(4.5, 0.9, -3.0), Vector3(1.2, 2.2, 1.2), Color("2bb3a3"), 0.6)
	_add_box("PillarC", Vector3(0.0, 0.6, -6.5), Vector3(2.4, 1.6, 1.0), Color("5a6b7d"), 0.7)

	# Collectible markers (each one adds 1 point).
	var coin_positions: Array[Vector3] = [
		Vector3(-3.0, 0.7, 2.5), Vector3(3.0, 0.7, 2.5), Vector3(-5.0, 0.7, 5.5),
		Vector3(5.0, 0.7, 5.5), Vector3(0.0, 0.7, 5.0),
	]
	for i in range(coin_positions.size()):
		var coin := MeshInstance3D.new()
		coin.name = "Coin%d" % (i + 1)
		var mesh := SphereMesh.new()
		mesh.radius = 0.32
		mesh.height = 0.64
		coin.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("ffd166")
		mat.emission_enabled = true
		mat.emission = Color("ffb703")
		mat.emission_energy_multiplier = 0.8
		coin.material_override = mat
		coin.position = coin_positions[i]
		arena.add_child(coin)
		coins.append(coin)
		coin_taken.append(false)

	player = MeshInstance3D.new()
	player.name = "Player"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	player.mesh = capsule
	var player_mat := StandardMaterial3D.new()
	player_mat.albedo_color = Color("3fa9f5")
	player_mat.roughness = 0.4
	player.material_override = player_mat
	player.position = PLAYER_START
	arena.add_child(player)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 50.0
	arena.add_child(camera)
	camera.look_at_from_position(Vector3(0, 9.0, 11.0), Vector3(0, 0.5, -1.0))
	camera.current = true

	keeper = ScoreKeeper.new()
	keeper.name = "ScoreKeeper"
	arena.add_child(keeper)


func _add_box(node_name: String, pos: Vector3, size: Vector3, color: Color, roughness: float) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mesh_instance.material_override = mat
	body.add_child(mesh_instance)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	arena.add_child(body)


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "HudLayer"
	_ui_layer.layer = 1
	add_child(_ui_layer)
	_hud_label = GdlUiTheme.label("", 18, GdlUiTheme.TEXT)
	_hud_label.position = Vector2(22, 18)
	_hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_hud_label.add_theme_constant_override("shadow_offset_x", 1)
	_hud_label.add_theme_constant_override("shadow_offset_y", 2)
	_ui_layer.add_child(_hud_label)
	_update_hud()

	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.layer = 10
	add_child(_menu_layer)


func _update_hud() -> void:
	if _hud_label == null:
		return
	if running:
		_hud_label.text = "Score: %d    Pos: %.1f, %.1f    Time: %.1f s\n[WASD] Move   [Esc] Pause" % [score, player.position.x, player.position.z, playtime]
	else:
		_hud_label.text = ""


# ------------------------------------------------------------------ game flow
## Starts a fresh game (world reset, no menu).
func start_new_game() -> void:
	_discard(main_menu)
	main_menu = null
	_discard(pause_menu)
	pause_menu = null
	if is_inside_tree():
		get_tree().paused = false
	score = 0
	playtime = 0.0
	player.position = PLAYER_START
	for i in range(coins.size()):
		coin_taken[i] = false
		coins[i].visible = true
	keeper.persist_data = {"score": 0}
	running = true
	_update_hud()


## Shows the main menu and stops the game.
func show_main_menu() -> void:
	_show_main_menu()


func _show_main_menu() -> void:
	_discard(main_menu)
	main_menu = null
	_discard(pause_menu)
	pause_menu = null
	if is_inside_tree():
		get_tree().paused = false
	running = false
	_update_hud()
	main_menu = GdlMainMenu.new()
	main_menu.name = "GdlMainMenu"
	_menu_layer.add_child(main_menu)
	main_menu.setup(saves, settings, bindings)
	main_menu.show_main()
	main_menu.new_game_requested.connect(start_new_game)
	main_menu.continue_requested.connect(_on_menu_load)
	main_menu.load_requested.connect(_on_menu_load)
	main_menu.quit_requested.connect(_on_quit_requested)


func _on_menu_load(slot: String) -> void:
	if not load_game(slot):
		if main_menu != null:
			main_menu.show_main()
			main_menu._notice.text = "Could not load slot %s." % slot


func _on_quit_requested() -> void:
	if is_inside_tree():
		get_tree().quit()


## Opens the pause menu over the running game and pauses the scene tree.
func open_pause() -> GdlPauseMenu:
	if not running or (pause_menu != null and pause_menu.visible):
		return pause_menu
	var thumbnail: Image = GdlPauseMenu.grab_thumbnail(self)
	pause_menu = GdlPauseMenu.new()
	pause_menu.name = "GdlPauseMenu"
	_menu_layer.add_child(pause_menu)
	pause_menu.open(saves, settings, bindings, current_slot, get_state, thumbnail)
	pause_menu.saved.connect(func(slot: String) -> void: current_slot = slot)
	pause_menu.resumed.connect(_on_pause_closed)
	pause_menu.load_requested.connect(_on_pause_load)
	pause_menu.quit_to_menu_requested.connect(_on_pause_quit_to_menu)
	return pause_menu


func _on_pause_closed() -> void:
	_discard(pause_menu)
	pause_menu = null


func _on_pause_load(slot: String) -> void:
	_discard(pause_menu)
	pause_menu = null
	load_game(slot)


func _on_pause_quit_to_menu() -> void:
	_discard(pause_menu)
	pause_menu = null
	_show_main_menu()


## Captures the current game state as a JSON-safe dictionary.
func get_state() -> Dictionary:
	keeper.persist_data["score"] = score
	var taken: Array = []
	for flag in coin_taken:
		taken.append(flag)
	return {
		"scene": "arena",
		"player": [player.position.x, player.position.y, player.position.z],
		"score": score,
		"playtime": playtime,
		"coins": taken,
		"persist": saves.capture_persist(arena),
	}


## Applies a state dictionary made by get_state().
func apply_state(state: Dictionary) -> void:
	var pos: Array = state.get("player", [PLAYER_START.x, PLAYER_START.y, PLAYER_START.z])
	player.position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	playtime = float(state.get("playtime", 0.0))
	var taken: Array = state.get("coins", [])
	for i in range(coins.size()):
		coin_taken[i] = bool(taken[i]) if i < taken.size() else false
		coins[i].visible = not coin_taken[i]
	saves.restore_persist(arena, state.get("persist", {}))
	score = int(keeper.persist_data.get("score", state.get("score", 0)))
	_update_hud()


## Saves the current game into a slot. Returns true on success.
func save_game(slot: String) -> bool:
	keeper.persist_data["score"] = score
	var meta: Dictionary = {"playtime": snappedf(playtime, 0.01), "description": "Menus demo arena"}
	var image: Image = GdlPauseMenu.grab_thumbnail(self) if is_inside_tree() and DisplayServer.get_name() != "headless" else null
	var ok: bool = saves.save_slot(slot, get_state(), image, meta)
	if ok:
		current_slot = slot
	return ok


## Loads a slot and applies it to the world. Returns true on success.
func load_game(slot: String) -> bool:
	var state: Dictionary = saves.load_slot(slot)
	if state.is_empty():
		return false
	_discard(main_menu)
	main_menu = null
	_discard(pause_menu)
	pause_menu = null
	if is_inside_tree():
		get_tree().paused = false
	apply_state(state)
	current_slot = slot
	running = true
	return true


func _try_collect() -> void:
	for i in range(coins.size()):
		if coin_taken[i] or not coins[i].visible:
			continue
		if player.position.distance_to(coins[i].position) < 1.3:
			coin_taken[i] = true
			coins[i].visible = false
			score += 1


func _discard(node: Node) -> void:
	if node != null and is_instance_valid(node):
		if node is CanvasItem:
			(node as CanvasItem).visible = false
		node.queue_free()


# ------------------------------------------------------------------ automated test
## Runs the whole menu/settings/save flow without rendering and returns statistics.
## Used by Tests/Shared/run_menu_save_tests.gd.
func run_automated() -> Dictionary:
	var stats: Dictionary = {}
	saves.delete_all_slots()

	# --- settings: change, apply, save, reload, reset.
	settings.reset_to_defaults(true)
	settings.set_value("master_volume", 0.4)
	settings.set_value("mouse_sensitivity", 1.1)
	settings.set_value("invert_y", true)
	settings.apply()
	stats["settings_saved"] = settings.save_settings()
	var master_index: int = AudioServer.get_bus_index("Master")
	stats["audio_applied"] = absf(AudioServer.get_bus_volume_db(master_index) - linear_to_db(0.4)) < 0.01
	var reloaded := GdlGameSettings.new(OPTIONS_PATH)
	reloaded.load_settings()
	stats["settings_roundtrip"] = is_equal_approx(float(reloaded.get_value("master_volume")), 0.4) \
		and is_equal_approx(float(reloaded.get_value("mouse_sensitivity")), 1.1) \
		and bool(reloaded.get_value("invert_y")) == true
	stats["settings_clamped"] = true
	reloaded.set_value("master_volume", 9.0)
	stats["settings_clamped"] = is_equal_approx(float(reloaded.get_value("master_volume")), 1.0)
	settings.reset_to_defaults(true)

	# --- bindings: rebind, apply, save, reload, reset.
	bindings.reset_all()
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	stats["rebind_ok"] = bindings.rebind("jump", q)
	stats["rebind_applied"] = _action_has_key("jump", KEY_Q) and not _action_has_key("jump", KEY_SPACE)
	stats["bindings_saved"] = bindings.save(OPTIONS_PATH)
	var fresh := GdlInputBindings.new()
	stats["bindings_roundtrip"] = fresh.load_from(OPTIONS_PATH) and _has_key(fresh.events_of("jump"), KEY_Q)
	bindings.reset_all()
	stats["bindings_reset"] = _action_has_key("jump", KEY_SPACE)
	bindings.save(OPTIONS_PATH)

	# --- new game, move a bit, collect one marker, save and restore.
	start_new_game()
	stats["running_after_new_game"] = running
	stats["main_menu_closed"] = main_menu == null or not main_menu.visible
	player.position = Vector3(2.0, 0.9, 1.0)
	playtime = 12.5
	player.position = coins[1].position
	_try_collect()
	stats["score_before_save"] = score
	stats["saved_slot_1"] = save_game("1")
	stats["has_slot_1"] = saves.has_slot("1")
	var meta: Dictionary = saves.slot_meta("1")
	stats["meta_slot"] = str(meta.get("slot", ""))
	stats["meta_scene"] = str(meta.get("scene", ""))
	stats["meta_has_time"] = int(meta.get("saved_at", 0)) > 0
	stats["last_slot_is_1"] = saves.last_slot() == "1"
	stats["saved_pos"] = player.position

	# --- mutate world, then load slot 1: state must come back.
	player.position = PLAYER_START
	score = 0
	playtime = 0.0
	for i in range(coins.size()):
		coin_taken[i] = false
		coins[i].visible = true
	keeper.persist_data = {"score": 0}
	stats["load_ok"] = load_game("1")
	stats["restored_score"] = score
	stats["restored_score_persist"] = int(keeper.persist_data.get("score", -1))
	stats["restored_pos"] = player.position
	stats["restored_playtime"] = playtime
	stats["restored_coin_hidden"] = not coins[1].visible

	# --- second slot, list order, delete.
	stats["saved_slot_2"] = save_game("2")
	var slots: Array[String] = saves.list_slots()
	stats["slots_two"] = slots.size() == 2 and slots[0] == "1" and slots[1] == "2"
	stats["deleted_slot_1"] = saves.delete_slot("1")
	stats["slots_after_delete"] = saves.list_slots()
	stats["last_after_delete"] = saves.last_slot()

	# --- main menu buttons and sub-screens.
	_show_main_menu()
	stats["main_menu_visible"] = main_menu != null and main_menu.visible
	stats["continue_enabled"] = main_menu != null and not main_menu._continue_button.disabled
	stats["load_enabled"] = main_menu != null and not main_menu._load_button.disabled
	main_menu.open_options()
	stats["options_open"] = main_menu != null and main_menu.options_menu != null and main_menu.options_menu.visible
	var options: GdlOptionsMenu = main_menu.options_menu if main_menu != null else null
	if options != null:
		options._select_tab(3)
		stats["controls_tab_rows"] = options._content.get_child_count() > bindings.action_names().size()
		options._select_tab(2)
		options.set_option("msaa_3d", 2)
		stats["options_dirty"] = options._dirty_options and int(settings.get_value("msaa_3d")) == 2
		options.back_without_saving()
		stats["options_discard"] = main_menu.options_menu == null and int(settings.get_value("msaa_3d")) == 0
	main_menu.open_save_menu("load")
	stats["save_menu_open"] = main_menu.save_menu != null and main_menu.save_menu.visible
	var chosen: Array = []
	if main_menu.save_menu != null:
		main_menu.save_menu.slot_chosen.connect(func(slot: String, mode: String) -> void: chosen.append([slot, mode]))
		main_menu.save_menu._on_slot_pressed("2")
	stats["save_menu_choice"] = chosen
	stats["loaded_from_menu"] = running and current_slot == "2"
	_show_main_menu()
	main_menu.open_options()
	if main_menu != null and main_menu.options_menu != null:
		main_menu.options_menu.set_option("sfx_volume", 0.3)
		main_menu.options_menu.apply_and_save()
	stats["options_persisted"] = is_equal_approx(_read_option("sfx_volume", -1.0), 0.3)
	_show_main_menu()

	# --- pause menu: pauses, saves to slot 3, keeps paused, resumes.
	start_new_game()
	player.position = Vector3(-2.0, 0.9, 2.0)
	playtime = 33.0
	open_pause()
	stats["pause_opened"] = pause_menu != null and pause_menu.visible
	stats["paused_tree"] = get_tree().paused
	pause_menu.open_save_menu("save")
	stats["pause_save_menu_open"] = pause_menu != null and pause_menu.save_menu != null
	if pause_menu != null and pause_menu.save_menu != null:
		pause_menu.save_menu.slot_chosen.connect(func(slot: String, mode: String) -> void: pause_menu._on_slot_chosen(slot, mode))
		pause_menu.save_menu._on_slot_pressed("3")
	stats["pause_saved_slot_3"] = saves.has_slot("3") and pause_menu != null and pause_menu.current_slot == "3"
	stats["pause_after_save"] = pause_menu != null and pause_menu.visible and get_tree().paused
	if pause_menu != null:
		pause_menu.close()
	stats["pause_closed"] = pause_menu == null and running and not get_tree().paused
	open_pause()
	stats["pause_load_requested"] = false
	if pause_menu != null:
		pause_menu.load_from_slot("3")
	stats["loaded_from_pause"] = running and current_slot == "3" and is_equal_approx(playtime, 33.0)

	# --- cleanup.
	saves.delete_all_slots()
	settings.reset_to_defaults(true)
	settings.save_settings()
	_show_main_menu()
	stats["cleaned"] = not saves.has_any_slot()
	last_stats = stats
	return stats


func _action_has_key(action: String, keycode: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == keycode:
			return true
	return false


func _has_key(events: Array, keycode: int) -> bool:
	for data in events:
		if str(data.get("device", "")) == "key" and int(data.get("keycode", 0)) == keycode:
			return true
	return false


func _read_option(key: String, fallback: float) -> float:
	var cfg := ConfigFile.new()
	if cfg.load(OPTIONS_PATH) != OK:
		return fallback
	return float(cfg.get_value(GdlGameSettings.SECTION, key, fallback))


# ------------------------------------------------------------------ visual capture
func _run_visual_capture(dir: String) -> void:
	var files: Array[String] = await capture_visuals(dir)
	print("VISUAL_CAPTURE_DONE ", files)
	if is_inside_tree():
		get_tree().quit()


## Captures screenshots of every menu screen into dir. Returns the written file paths.
func capture_visuals(dir: String) -> Array[String]:
	var written: Array[String] = []
	if _visual_running:
		return written
	_visual_running = true
	DirAccess.make_dir_recursive_absolute(dir)
	saves.delete_all_slots()
	settings.reset_to_defaults(true)
	bindings.reset_all()

	_show_main_menu()
	written.append(await _shot(dir, "01_main_menu"))
	main_menu.open_options()
	main_menu.options_menu._select_tab(0)
	written.append(await _shot(dir, "02_options_gameplay"))
	main_menu.options_menu._select_tab(1)
	written.append(await _shot(dir, "03_options_audio"))
	main_menu.options_menu._select_tab(2)
	written.append(await _shot(dir, "04_options_video"))
	main_menu.options_menu._select_tab(3)
	written.append(await _shot(dir, "05_options_controls"))
	main_menu.options_menu.back_without_saving()
	await get_tree().process_frame
	await get_tree().process_frame
	main_menu.open_save_menu("load")
	written.append(await _shot(dir, "06_load_empty"))
	main_menu.close_submenu()

	start_new_game()
	player.position = Vector3(1.5, 0.9, 2.0)
	playtime = 18.0
	player.position = coins[4].position
	_try_collect()
	player.position = Vector3(1.5, 0.9, 2.0)
	_update_hud()
	written.append(await _shot(dir, "07_gameplay"))
	open_pause()
	written.append(await _shot(dir, "08_pause_menu"))
	pause_menu.open_save_menu("save")
	pause_menu.save_menu._on_slot_pressed("1")
	await get_tree().process_frame
	written.append(await _shot(dir, "09_pause_save_slots"))
	pause_menu.close()
	open_pause()
	pause_menu.open_save_menu("load")
	written.append(await _shot(dir, "10_pause_load_slots"))
	pause_menu.close()
	saves.delete_all_slots()
	settings.reset_to_defaults(true)
	_show_main_menu()
	_visual_running = false
	return written


func _shot(dir: String, shot_name: String) -> String:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = dir.path_join(shot_name + ".png")
	if image != null and not image.is_empty():
		image.save_png(path)
	return path


# ------------------------------------------------------------------ interactive check
func _run_interactive_check() -> void:
	var result: Dictionary = await run_interactive_check()
	print("INTERACTIVE_CHECK ", JSON.stringify(result))
	if is_inside_tree():
		get_tree().quit()


## Drives the real menus with synthetic mouse clicks and key presses through the
## normal input pipeline. Needs a real window (not headless).
func run_interactive_check() -> Dictionary:
	var out: Dictionary = {}
	saves.delete_all_slots()
	_show_main_menu()
	await get_tree().process_frame
	await get_tree().process_frame

	out["click_new_game"] = await _click_button(self, "New Game")
	await get_tree().process_frame
	out["running_after_click"] = running
	out["menu_hidden_after_click"] = main_menu == null

	# Hold W for 0.4 s: the player must move forward (towards -Z).
	var start_z: float = player.position.z
	Input.parse_input_event(_key_event(KEY_W, true))
	for i in range(25):
		await get_tree().process_frame
	Input.parse_input_event(_key_event(KEY_W, false))
	await get_tree().process_frame
	out["moved_forward"] = player.position.z < start_z - 0.2
	out["player_z_after_w"] = snappedf(player.position.z, 0.01)

	# Escape opens the pause menu.
	Input.parse_input_event(_key_event(KEY_ESCAPE, true))
	await get_tree().process_frame
	Input.parse_input_event(_key_event(KEY_ESCAPE, false))
	await get_tree().process_frame
	out["escape_pauses"] = pause_menu != null and pause_menu.visible and get_tree().paused
	out["paused_captured_thumbnail"] = pause_menu != null and pause_menu.thumbnail != null
	if pause_menu == null:
		print("INTERACTIVE_ABORT pause menu did not open")
		return out

	out["click_save_game"] = await _click_button(pause_menu, "Save Game")
	await get_tree().process_frame
	out["save_slots_visible"] = pause_menu != null and pause_menu.save_menu != null and pause_menu.save_menu.visible
	if pause_menu == null or pause_menu.save_menu == null:
		print("INTERACTIVE_ABORT save menu did not open")
		return out
	out["click_save_here"] = await _click_button(pause_menu.save_menu, "Save here")
	await get_tree().process_frame
	out["slot_1_saved_by_click"] = saves.has_slot("1")
	out["slot_1_thumbnail_saved"] = saves.slot_thumbnail("1") != null
	out["pause_still_open"] = pause_menu != null and pause_menu.visible and get_tree().paused
	out["pause_slot_label"] = pause_menu._slot_label.text if pause_menu != null else ""

	out["click_resume"] = await _click_button(pause_menu, "Resume")
	await get_tree().process_frame
	out["resumed_by_click"] = pause_menu == null and running and not get_tree().paused

	# Change the world after saving, then load the save with the mouse.
	player.position = Vector3(-6.0, 0.9, -6.0)
	score = 0
	playtime = 0.0
	current_slot = ""
	Input.parse_input_event(_key_event(KEY_ESCAPE, true))
	await get_tree().process_frame
	Input.parse_input_event(_key_event(KEY_ESCAPE, false))
	await get_tree().process_frame
	out["pause_reopened"] = pause_menu != null and pause_menu.visible
	out["click_load_game"] = await _click_button(pause_menu, "Load Game")
	await get_tree().process_frame
	out["load_slots_visible"] = pause_menu != null and pause_menu.save_menu != null and pause_menu.save_menu.mode == "load"
	out["click_load"] = await _click_button(pause_menu.save_menu, "Load")
	await get_tree().process_frame
	await get_tree().process_frame
	out["loaded_by_click"] = running and current_slot == "1" and not get_tree().paused
	out["restored_pos_after_click_load"] = snappedf(player.position.x, 0.01) == 0.0 and player.position.z < start_z - 0.2

	# Pause -> Quit to Main Menu -> Options tab -> Back -> Continue.
	Input.parse_input_event(_key_event(KEY_ESCAPE, true))
	await get_tree().process_frame
	Input.parse_input_event(_key_event(KEY_ESCAPE, false))
	await get_tree().process_frame
	out["click_quit_to_menu"] = await _click_button(pause_menu, "Quit to Main Menu")
	await get_tree().process_frame
	await get_tree().process_frame
	out["main_menu_again"] = main_menu != null and main_menu.visible and not running
	out["continue_enabled_after_quit"] = main_menu != null and not main_menu._continue_button.disabled
	out["click_options"] = await _click_button(main_menu, "Options")
	await get_tree().process_frame
	out["options_visible"] = main_menu != null and main_menu.options_menu != null and main_menu.options_menu.visible
	out["click_audio_tab"] = await _click_button(main_menu.options_menu, "Audio")
	await get_tree().process_frame
	out["audio_tab_selected"] = main_menu.options_menu.current_tab == 1
	out["click_back"] = await _click_button(main_menu.options_menu, "Back")
	await get_tree().process_frame
	out["options_closed"] = main_menu != null and main_menu.options_menu == null
	out["click_continue"] = await _click_button(main_menu, "Continue")
	await get_tree().process_frame
	await get_tree().process_frame
	out["continued_by_click"] = running and current_slot == "1" and main_menu == null
	out["resumed_pos"] = snappedf(player.position.z, 0.01)

	saves.delete_all_slots()
	settings.reset_to_defaults(true)
	_show_main_menu()
	return out


func _key_event(keycode: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode as Key
	ev.physical_keycode = keycode as Key
	ev.pressed = pressed
	return ev


func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and (node as Button).text == text and (node as Button).is_visible_in_tree() and not (node as Button).disabled:
		return node as Button
	for child in node.get_children():
		var found: Button = _find_button(child, text)
		if found != null:
			return found
	return null


func _click_button(node: Node, text: String) -> bool:
	var button: Button = _find_button(node, text)
	if button == null:
		return false
	if not is_inside_tree():
		return false
	var pos: Vector2 = button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	await get_tree().process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	Input.parse_input_event(down)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	Input.parse_input_event(up)
	await get_tree().process_frame
	return true
