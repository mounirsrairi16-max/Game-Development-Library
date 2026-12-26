extends Node3D
## Comprehensive experimental game built entirely from the GDL library.
## Sci-fi station infiltration: combat + stealth + exploration.
## Uses: GdlPlayer (movement/camera/weapons/combatant), GdlWeaponSystem, GdlProjectile,
## GdlCombatant, GdlBotBrain (hearing+FOV), GdlWaypointGraph, GdlVfx, GdlAudioManager,
## GdlHud, GdlAnimDriver, GdlInteractor, GdlInteractPrompt, GdlDoor, GdlSwitch,
## GdlPickup, GdlContainer, GdlInventoryUI, GdlItemInventory, GdlQuestLog,
## GdlFootsteps, GdlGamepad, GdlSceneFlow, GdlSceneConnector, GdlLadder,
## GdlXonoticAdapter.
##
## Controls: WASD move, Space jump, Shift sprint, Ctrl crouch (Shift+Ctrl = slide),
## LMB fire, RMB alt fire, E interact, Tab inventory, mouse look, right stick look,
## wheel / 1..9 weapons, R respawn, Esc release mouse.

const Common := preload("res://Examples/gdl_phase2_demo/phase2_common.gd")
const ROOM_B := "res://Examples/gdl_phase2_demo/phase2_room_b.tscn"
const START_POS := Vector3(0.0, 0.05, 8.0)
const START_YAW := 0.0
const OPTIONS_PATH := "user://sci_fi_stealth.cfg"
const ROOM_HALF := 12.0
const ENEMY_COUNT := 3

@export var human_plays: bool = true
@export var spawn_enemies: bool = true
@export var use_models: bool = true

var player: GdlPlayer
var enemies: Array = []
var brains: Array = []
var vfx: GdlVfx
var audio: GdlAudioManager
var hud: GdlHud
var graph: GdlWaypointGraph
var world_env: WorldEnvironment
var weapon_order: Array = []
var match_time: float = 0.0

# Interaction / inventory / quests
var inventory: GdlItemInventory
var inv_ui: GdlInventoryUI
var quests: GdlQuestLog
var flow: GdlSceneFlow
var prompt: GdlInteractPrompt
var footsteps: GdlFootsteps
var gamepad: GdlGamepad
var quest_label: Label
var event_label: Label
var notifications: Array[String] = []
var last_event: String = ""
var upper_deck_reached: bool = false
var noise_emitted: bool = false

# Interaction objects
var pickup_key: GdlPickup
var pickup_med: GdlPickup
var container: GdlContainer
var door_security: GdlDoor
var door_vault: GdlDoor
var switch_vault: GdlSwitch
var exit_connector: GdlSceneConnector
var return_connector: Node3D

var _ui_layer: CanvasLayer
var _hud_layer: CanvasLayer
var _keycard_mesh: Node3D


func _ready() -> void:
	GdlXonoticAdapter.register_input_map()
	_build_environment()
	_build_station()
	_build_systems()
	_spawn_player()
	if spawn_enemies:
		_spawn_enemies()
	_build_interaction_objects()
	_build_ui()
	_build_quests()
	_build_footsteps()
	# Wire audio to player footsteps
	var pending: String = GdlSceneFlow.consume_pending_connector()
	flow.setup(player)
	if not pending.is_empty():
		flow.apply_connector(pending, self)
	else:
		place_player(START_POS, START_YAW, 0.0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-capture="):
			_run_visual_capture.call_deferred(arg.trim_prefix("--visual-capture="))
		elif arg == "--interactive-check":
			_run_interactive_check.call_deferred()


# ----------------------------------------------------------------------------- #
# Environment & lighting (sci-fi: dark, colored accents, fog)
# ----------------------------------------------------------------------------- #
func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.35, 0.55)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.14)
	env.fog_density = 0.025
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-60.0, 35.0, 0.0)
	sun.light_color = Color(0.55, 0.65, 0.9)
	sun.light_energy = 0.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	add_child(sun)

	var accent_positions := [
		Vector3(-8, 2.5, -6), Vector3(8, 2.5, -6),
		Vector3(-8, 2.5, 6), Vector3(8, 2.5, 6),
		Vector3(0, 2.5, 0),
	]
	var accent_colors := [
		Color(0.3, 0.6, 1.0), Color(1.0, 0.3, 0.4),
		Color(0.3, 1.0, 0.6), Color(1.0, 0.8, 0.2),
		Color(0.6, 0.4, 1.0),
	]
	for i in range(accent_positions.size()):
		var l := OmniLight3D.new()
		l.position = accent_positions[i]
		l.light_color = accent_colors[i]
		l.light_energy = 2.0
		l.omni_range = 10.0
		l.shadow_enabled = false
		add_child(l)


func _floor_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := load("res://Shaders & Lighting/gdl_arena_grid.gdshader") as Shader
	m.shader = sh
	var albedo := GdlXonoticAdapter.env_texture("floor_clang01", "albedo")
	var normal := GdlXonoticAdapter.env_texture("floor_clang01", "normal")
	if albedo != "":
		m.set_shader_parameter("albedo_tex", load(albedo))
	if normal != "":
		m.set_shader_parameter("normal_tex", load(normal))
	m.set_shader_parameter("tile_size", 3.0)
	m.set_shader_parameter("grid_size", 1.5)
	return m


func _wall_material(tex_name: String = "wall_metal01") -> StandardMaterial3D:
	var albedo := GdlXonoticAdapter.env_texture(tex_name, "albedo")
	var normal := GdlXonoticAdapter.env_texture(tex_name, "normal")
	var desc := {"albedo": Color(0.55, 0.6, 0.7), "roughness": 0.7, "metallic": 0.45, "uv_scale": Vector3(2, 2, 1)}
	if albedo != "":
		desc["albedo_texture"] = albedo
	if normal != "":
		desc["normal_texture"] = normal
	return GdlXonoticAdapter.make_material(desc)


func _add_box(pos: Vector3, size: Vector3, mat: Material, body_name: String = "Box", collide: bool = true) -> StaticBody3D:
	var mi := MeshInstance3D.new()
	mi.name = body_name + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if not collide:
		return null
	var sb := StaticBody3D.new()
	sb.name = body_name
	sb.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)
	return sb


# ----------------------------------------------------------------------------- #
# Level: multi-room station with corridors and cover
# ----------------------------------------------------------------------------- #
func _build_station() -> void:
	var floor_mat := _floor_material()
	var wall_mat := _wall_material("wall_metal01")
	var crate_mat := _wall_material("wall_bplate06")
	var panel_mat := _wall_material("panel_metal01c")

	# Main hall
	_add_box(Vector3(0, -0.5, 0), Vector3(ROOM_HALF * 2.0, 1.0, ROOM_HALF * 2.0), floor_mat, "FloorMain")
	var t := 1.0
	var h := 3.5
	_add_box(Vector3(0, h * 0.5, -ROOM_HALF - t * 0.5), Vector3(ROOM_HALF * 2.0 + t * 2.0, h, t), wall_mat, "WallN")
	_add_box(Vector3(0, h * 0.5, ROOM_HALF + t * 0.5), Vector3(ROOM_HALF * 2.0 + t * 2.0, h, t), wall_mat, "WallS")
	_add_box(Vector3(-ROOM_HALF - t * 0.5, h * 0.5, 0), Vector3(t, h, ROOM_HALF * 2.0), wall_mat, "WallW")
	_add_box(Vector3(ROOM_HALF + t * 0.5, h * 0.5, 0), Vector3(t, h, ROOM_HALF * 2.0), wall_mat, "WallE")

	# Corridor north
	_add_box(Vector3(0, -0.5, -ROOM_HALF - 6.0), Vector3(4.0, 1.0, 12.0), floor_mat, "FloorCorrN")
	_add_box(Vector3(-2.0 - t * 0.5, h * 0.5, -ROOM_HALF - 6.0), Vector3(t, h, 12.0), wall_mat, "CorrW")
	_add_box(Vector3(2.0 + t * 0.5, h * 0.5, -ROOM_HALF - 6.0), Vector3(t, h, 12.0), wall_mat, "CorrE")

	# Second room (storage)
	var r2z := -ROOM_HALF - 12.0
	_add_box(Vector3(0, -0.5, r2z), Vector3(ROOM_HALF * 1.4, 1.0, ROOM_HALF * 1.2), floor_mat, "FloorStorage")
	_add_box(Vector3(0, h * 0.5, r2z - ROOM_HALF * 0.6 - t * 0.5), Vector3(ROOM_HALF * 1.4 + t * 2.0, h, t), wall_mat, "StorN")
	_add_box(Vector3(0, h * 0.5, r2z + ROOM_HALF * 0.6 + t * 0.5), Vector3(ROOM_HALF * 1.4 + t * 2.0, h, t), wall_mat, "StorS")
	_add_box(Vector3(-ROOM_HALF * 0.7 - t * 0.5, h * 0.5, r2z), Vector3(t, h, ROOM_HALF * 1.2), wall_mat, "StorW")
	_add_box(Vector3(ROOM_HALF * 0.7 + t * 0.5, h * 0.5, r2z), Vector3(t, h, ROOM_HALF * 1.2), wall_mat, "StorE")

	# Cover crates
	_add_box(Vector3(-6, 0.75, -2), Vector3(2.0, 1.5, 2.0), crate_mat, "Crate1")
	_add_box(Vector3(6, 0.75, -4), Vector3(2.0, 1.5, 2.0), crate_mat, "Crate2")
	_add_box(Vector3(0, 0.5, -8), Vector3(6.0, 1.0, 2.0), crate_mat, "LowWall")
	_add_box(Vector3(-9, 0.5, 5), Vector3(2.0, 1.0, 6.0), crate_mat, "LowWall2")
	_add_box(Vector3(9, 0.75, 7), Vector3(1.5, 1.5, 1.5), panel_mat, "Terminal1")
	_add_box(Vector3(-9, 0.75, -7), Vector3(1.5, 1.5, 1.5), panel_mat, "Terminal2")
	_add_box(Vector3(-4, 0.75, r2z), Vector3(2.0, 1.5, 4.0), crate_mat, "Shelf1")
	_add_box(Vector3(4, 0.75, r2z - 3), Vector3(2.0, 1.5, 2.0), crate_mat, "Shelf2")
	var pil_mat := _wall_material("wall_bplate06")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(Vector3(sx * 9.0, 2.25, sz * 9.0), Vector3(1.6, 4.5, 1.6), pil_mat, "Pillar")
	# Partition wall at z=2 with door openings
	_add_box(Vector3(-9.4, 1.3, 2.0), Vector3(3.2, 2.6, 0.3), _wall_material("wall_metal01"), "PartL")
	_add_box(Vector3(-3.55, 1.3, 2.0), Vector3(5.3, 2.6, 0.3), _wall_material("wall_metal01"), "PartM")
	_add_box(Vector3(5.95, 1.3, 2.0), Vector3(10.1, 2.6, 0.3), _wall_material("wall_metal01"), "PartR")
	_add_box(Vector3(0.0, 2.45, 2.0), Vector3(1.8, 0.3, 0.3), _wall_material("wall_metal01"), "LintelSec")
	_add_box(Vector3(-7.0, 2.45, 2.0), Vector3(1.6, 0.3, 0.3), _wall_material("wall_metal01"), "LintelVault")


# ----------------------------------------------------------------------------- #
# Systems
# ----------------------------------------------------------------------------- #
func _build_systems() -> void:
	audio = GdlAudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)
	vfx = GdlVfx.new()
	vfx.name = "Vfx"
	add_child(vfx)
	vfx.load_presets()

	inventory = GdlItemInventory.new()
	inventory.configure(8, 5)
	quests = GdlQuestLog.new()
	flow = GdlSceneFlow.new()
	flow.name = "SceneFlow"
	add_child(flow)
	flow.transition_failed.connect(func(path: String, reason: String) -> void: _event("Transition failed: " + reason))

	graph = GdlWaypointGraph.rectangle(10.0, 10.0, 4, 0.0)
	var stor_z := -ROOM_HALF - 12.0
	for i in range(4):
		var angle := float(i) * TAU / 4.0
		graph.add_point(Vector3(cos(angle) * 5.0, 0.0, stor_z + sin(angle) * 4.0))
	graph.connect_within(8.0)


func _wire_weapons(p: GdlPlayer) -> void:
	p.weapons.vfx_explosion = Callable(vfx, "explode")
	p.weapons.vfx_impact = Callable(vfx, "impact")
	p.weapons.vfx_muzzle = Callable(vfx, "muzzle")
	p.weapons.vfx_muzzle_named = Callable(vfx, "weapon_muzzle")
	p.weapons.vfx_trail = Callable(vfx, "weapon_trail")
	p.weapons.audio_play = Callable(audio, "play_at")


func _spawn_player() -> void:
	player = GdlPlayer.new()
	player.name = "Player"
	player.display_name = "Agent"
	player.team = 0
	player.human_control = human_plays
	player.use_model = use_models
	player.position = START_POS
	add_child(player)
	player.camera_controller.camera.current = true
	player.camera_controller.set_look(START_YAW, 0.0)
	_wire_weapons(player)
	player.died.connect(_on_fighter_died)
	_refresh_weapon_order()
	gamepad = player.gamepad
	if gamepad != null:
		gamepad.apply_player_actions()


func _refresh_weapon_order() -> void:
	weapon_order = player.weapons.owned.keys()
	weapon_order.sort()


func _spawn_enemies() -> void:
	var spots := [
		Vector3(-7.0, 0.05, -4.0),
		Vector3(7.0, 0.05, -9.0),
		Vector3(-5.0, 0.05, -ROOM_HALF - 8.0),
	]
	for i in range(ENEMY_COUNT):
		var b := GdlPlayer.new()
		b.name = "Guard%d" % (i + 1)
		b.display_name = "Guard %s" % char(65 + i)
		b.team = 1
		b.human_control = false
		b.use_model = use_models
		b.position = spots[i % spots.size()]
		add_child(b)
		b.camera_controller.set_look(PI, 0.0)
		_wire_weapons(b)
		b.died.connect(_on_fighter_died)
		enemies.append(b)
		var brain := GdlBotBrain.new()
		brain.name = "Brain%d" % (i + 1)
		add_child(brain)
		brain.aim_error_deg = 4.0 + i * 1.5
		brain.reaction_time = 0.4 + i * 0.1
		brain.sight_fov_deg = 90.0
		brain.hearing_range = 18.0
		brain.investigate_time = 4.0
		brain.setup(b, graph)
		brains.append(brain)


func _build_interaction_objects() -> void:
	# Keycard pickup
	pickup_key = GdlPickup.new()
	pickup_key.name = "Keycard"
	pickup_key.position = Vector3(2.5, 0.0, 6.2)
	pickup_key.item = {"kind": "keycard", "display_name": "Keycard", "quantity": 1, "grade": 1, "stackable": false, "unit_value": 0}
	pickup_key.assign_inventory(inventory)
	Common.add_glow_box(pickup_key, "Card", Vector3(0, 0.55, 0), Vector3(0.34, 0.22, 0.04), Color("4fd1ff"))
	Common.add_collision_child(pickup_key, Vector3(0, 0.55, 0), Vector3(0.5, 0.5, 0.4))
	pickup_key.picked_up.connect(_on_picked_up.bind(pickup_key))
	add_child(pickup_key)

	# Medkit pickup
	pickup_med = GdlPickup.new()
	pickup_med.name = "Medkit"
	pickup_med.position = Vector3(-2.5, 0.0, 6.2)
	pickup_med.item = {"kind": "medical", "display_name": "Medkit", "quantity": 2, "grade": 1, "stackable": true, "unit_value": 75}
	pickup_med.assign_inventory(inventory)
	Common.add_glow_box(pickup_med, "Box", Vector3(0, 0.55, 0), Vector3(0.4, 0.3, 0.4), Color("54e08a"))
	Common.add_collision_child(pickup_med, Vector3(0, 0.55, 0), Vector3(0.55, 0.55, 0.55))
	pickup_med.picked_up.connect(_on_picked_up.bind(pickup_med))
	add_child(pickup_med)

	# Supply container
	container = GdlContainer.new()
	container.name = "SupplyCrate"
	container.position = Vector3(4.5, 0.0, 7.5)
	container.display_name = "Supply crate"
	container.capacity = 6
	container.stack_limit = 5
	container.starter_items = [
		{"kind": "medical", "display_name": "Medkit", "quantity": 2, "grade": 1, "stackable": true, "unit_value": 75},
		{"kind": "bullets", "display_name": "Bullets", "quantity": 4, "grade": 0, "stackable": true, "unit_value": 5},
	]
	Common.add_mesh(container, "CrateMesh", Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.9), Color("8a6b3f"), Color("000000"), 0.0)
	Common.add_collision_child(container, Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.9))
	container.inventory_requested.connect(_on_container_requested)
	add_child(container)

	# Security door (locked, needs keycard)
	door_security = GdlDoor.new()
	door_security.name = "SecurityDoor"
	door_security.position = Vector3(-0.8, 0.0, 2.0)
	door_security.door_mode = GdlDoor.DoorMode.SWING
	door_security.open_angle_deg = 90.0
	door_security.swing_sign = -1.0
	door_security.is_locked = true
	door_security.key_kind = "keycard"
	door_security.open_prompt = "Close security door"
	door_security.close_prompt = "Open security door"
	door_security.locked_prompt = "Locked — keycard required"
	var panel_size := Vector3(1.6, 2.2, 0.12)
	Common.add_mesh(door_security, "DoorPanel", Vector3(0.8, 1.1, 0.0), panel_size, Color("d9822b"))
	Common.add_collision_child(door_security, Vector3(0.8, 1.1, 0.0), panel_size)
	door_security.opened.connect(_on_door_opened.bind(door_security))
	door_security.unlock_failed.connect(func(reason: String) -> void: _event("Security door: " + ("Key required" if reason == "key_required" else "Locked")))
	add_child(door_security)

	# Vault sliding door + switch
	door_vault = GdlDoor.new()
	door_vault.name = "VaultDoor"
	door_vault.position = Vector3(-7.8, 0.0, 2.0)
	door_vault.door_mode = GdlDoor.DoorMode.SLIDE
	door_vault.slide_axis = Vector3.RIGHT
	door_vault.slide_distance = 1.6
	door_vault.open_duration = 0.5
	door_vault.open_prompt = "Close vault"
	door_vault.close_prompt = "Open vault"
	Common.add_mesh(door_vault, "VaultPanel", Vector3(0.8, 1.1, 0.0), Vector3(1.6, 2.2, 0.14), Color("6c7a89"))
	Common.add_collision_child(door_vault, Vector3(0.8, 1.1, 0.0), Vector3(1.6, 2.2, 0.14))
	door_vault.opened.connect(_on_door_opened.bind(door_vault))
	add_child(door_vault)

	switch_vault = GdlSwitch.new()
	switch_vault.name = "VaultSwitch"
	switch_vault.position = Vector3(2.2, 1.25, 2.26)
	switch_vault.display_name = "Vault switch"
	switch_vault.on_prompt = "Switch vault lock OFF"
	switch_vault.off_prompt = "Switch vault lock ON"
	Common.add_glow_box(switch_vault, "SwitchMesh", Vector3.ZERO, Vector3(0.26, 0.38, 0.1), Color("ff6b6b"))
	Common.add_collision_child(switch_vault, Vector3.ZERO, Vector3(0.36, 0.46, 0.2))
	switch_vault.toggled.connect(_on_switch_toggled)
	add_child(switch_vault)
	switch_vault.targets.assign([switch_vault.get_path_to(door_vault)])

	# Exit connector
	exit_connector = GdlSceneConnector.new()
	exit_connector.name = "ExitConnector"
	exit_connector.position = Vector3(0.0, 0.05, -ROOM_HALF - 10.0)
	exit_connector.target_scene_path = ROOM_B
	exit_connector.target_connector = "from_a"
	exit_connector.flow = flow
	var ex_shape := CollisionShape3D.new()
	var ex_box := BoxShape3D.new()
	ex_box.size = Vector3(2.0, 2.0, 2.0)
	ex_shape.shape = ex_box
	exit_connector.add_child(ex_shape)
	Common.add_glow_box(exit_connector, "ExitPad", Vector3(0, 0.5, 0), Vector3(2.0, 0.1, 2.0), Color("3fb950"), 0.8)
	add_child(exit_connector)

	return_connector = Node3D.new()
	return_connector.name = "return_from_b"
	return_connector.position = START_POS
	return_connector.add_to_group("gdl_connector")
	add_child(return_connector)


func _build_ui() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HudLayer"
	_hud_layer.layer = 10
	add_child(_hud_layer)
	hud = GdlHud.new()
	hud.name = "Hud"
	_hud_layer.add_child(hud)
	hud.bind(player)
	hud.notify("Station infiltration - stay quiet, stay alive", Color(0.6, 0.9, 1.0))

	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "UiLayer"
	_ui_layer.layer = 30
	add_child(_ui_layer)
	prompt = GdlInteractPrompt.new()
	prompt.name = "InteractPrompt"
	_ui_layer.add_child(prompt)
	inv_ui = GdlInventoryUI.new()
	inv_ui.name = "InventoryUI"
	_ui_layer.add_child(inv_ui)

	var labels := CanvasLayer.new()
	labels.name = "Labels"
	labels.layer = 12
	add_child(labels)
	quest_label = GdlUiTheme.label("", 18, Color("ffd166"))
	quest_label.name = "QuestLabel"
	quest_label.position = Vector2(24, 20)
	quest_label.size = Vector2(560, 200)
	labels.add_child(quest_label)
	event_label = GdlUiTheme.label("", 16, Color("9fe0b0"))
	event_label.name = "EventLabel"
	event_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	event_label.position = Vector2(24, -60)
	event_label.size = Vector2(640, 40)
	labels.add_child(event_label)


func _build_quests() -> void:
	quests.notice.connect(func(text: String) -> void:
		notifications.append(text)
		hud.notify(text, Color("ffe08a"))
		_update_quest_label())
	quests.add_quest({
		"id": "infiltrate",
		"title": "Infiltrate the station",
		"objectives": [
			{"id": "key", "text": "Pick up the keycard", "complete": {"flag": "has_keycard", "equals": true}},
			{"id": "door", "text": "Open the security door", "reveal_on_previous": true, "complete": {"flag": "security_door_open", "equals": true}},
			{"id": "vault", "text": "Open the vault with the wall switch", "reveal_on_previous": true, "complete": {"flag": "vault_open", "equals": true}},
			{"id": "survive", "text": "Eliminate all guards", "reveal_on_previous": true, "complete": {"flag": "guards_cleared", "equals": true}},
		],
	})
	quests.add_quest({
		"id": "silent",
		"title": "Optional: stay undetected",
		"objectives": [
			{"id": "alarm", "text": "Do not trigger the alarm", "fail": {"flag": "alarm", "equals": true}, "complete": {"flag": "left_room", "equals": true}},
		],
	})
	quests.start_quest("infiltrate")
	quests.start_quest("silent")
	_update_quest_label()


func _build_footsteps() -> void:
	footsteps = GdlFootsteps.new()
	footsteps.name = "Footsteps"
	player.add_child(footsteps)
	footsteps.setup(player.body, audio)


# ----------------------------------------------------------------------------- #
# Round logic
# ----------------------------------------------------------------------------- #
func _on_fighter_died(who: GdlPlayer, _info: GdlDamageInfo) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 3.0
	add_child(timer)
	timer.timeout.connect(_on_respawn_timeout.bind(timer, who))
	timer.start()


func _on_respawn_timeout(timer: Timer, who: GdlPlayer) -> void:
	timer.queue_free()
	_respawn(who)


func _respawn(who: GdlPlayer) -> void:
	if not is_instance_valid(who):
		return
	var spots := [Vector3(0.0, 0.05, 8.0), Vector3(-7.0, 0.05, -4.0), Vector3(7.0, 0.05, -9.0)]
	var spot: Vector3 = spots[randi() % spots.size()]
	who.respawn(Transform3D(Basis.IDENTITY, spot))
	who.combatant.health = 100.0
	who.combatant.armor = 0.0
	if who == player and hud != null:
		hud.notify("Respawned", Color(0.7, 1.0, 0.7))


# ----------------------------------------------------------------------------- #
# Helpers
# ----------------------------------------------------------------------------- #
func place_player(pos: Vector3, yaw: float = 0.0, pitch: float = 0.0) -> void:
	if player == null or player.body == null:
		return
	player.global_position = pos
	player.body.position = Vector3.ZERO
	player.body.teleport(pos)
	player.camera_controller.set_look(yaw, pitch)
	player.body.velocity = Vector3.ZERO
	player.body.on_ladder = false
	player.body.sliding = false


func look_at_point(target: Vector3) -> void:
	var eye: Vector3 = player.get_eye_position()
	var to: Vector3 = target - eye
	var yaw: float = atan2(-to.x, -to.z)
	var pitch: float = atan2(to.y, Vector2(to.x, to.z).length())
	player.camera_controller.set_look(yaw, pitch)


func get_inventory() -> GdlItemInventory:
	return inventory


func _physics_process(_dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player.get_feet_position().y < -4.0:
		place_player(START_POS, START_YAW, 0.0)
		_event("Fell out of the room — back at the start")
	if not upper_deck_reached and player.get_feet_position().y > 2.9:
		upper_deck_reached = true
		quests.set_flag("upper_deck", true)
		_event("Upper deck reached")
	_update_prompt()
	# Check if all guards eliminated
	var all_dead := true
	for e in enemies:
		if is_instance_valid(e) and e.combatant != null and e.combatant.alive:
			all_dead = false
			break
	if all_dead and enemies.size() > 0:
		quests.set_flag("guards_cleared", true)


func _process(_dt: float) -> void:
	if inv_ui != null and inv_ui.is_open:
		if InputMap.has_action("inventory") and Input.is_action_just_pressed("inventory"):
			inv_ui.close()


func _event(text: String) -> void:
	last_event = text
	if event_label != null:
		event_label.text = text
	if hud != null:
		hud.notify(text, Color("9fe0b0"))


func _update_prompt() -> void:
	if prompt != null and player != null and player.interactor != null:
		if prompt.interactor != player.interactor:
			prompt.bind(player.interactor, gamepad)
		else:
			prompt._refresh()


func _update_quest_label() -> void:
	if quest_label == null:
		return
	var lines: Array[String] = []
	lines.append("QUEST")
	for line in quests.hud_lines():
		lines.append(line)
	quest_label.text = "\n".join(lines)


func get_quest_text() -> String:
	return quest_label.text if quest_label != null else ""


# ----------------------------------------------------------------------------- #
# Events
# ----------------------------------------------------------------------------- #
func _on_picked_up(item: Dictionary, amount: int, pickup: GdlPickup) -> void:
	audio.play("itempickup")
	var kind: String = str(item.get("kind", "item"))
	_event("Picked up %s x%d" % [str(item.get("display_name", kind)), amount])
	if pickup == pickup_key:
		quests.set_flag("has_keycard", true)
	audio.sound_played.emit("")


func _on_container_requested(box: GdlContainer, player_inv: GdlItemInventory) -> void:
	_open_inventory(box, player_inv)


func _open_inventory(box: GdlContainer, player_inv: GdlItemInventory) -> void:
	if player_inv == null:
		player_inv = inventory
	inv_ui.open(player_inv, box)
	if hud != null:
		hud.notify("Supply crate opened", Color("9fd0ff"))


func _on_door_opened(door: GdlDoor) -> void:
	if door == door_security:
		quests.set_flag("security_door_open", true)
		_event("Security door opened")
	elif door == door_vault:
		quests.set_flag("vault_open", true)
		_event("Vault opened")


func _on_switch_toggled(on: bool) -> void:
	audio.play("increasevalue" if on else "decreasevalue")
	_event("Vault switch: %s" % ("ON" if on else "OFF"))


# ----------------------------------------------------------------------------- #
# Input
# ----------------------------------------------------------------------------- #
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var kc: int = event.keycode
		if kc == KEY_ESCAPE:
			player.set_mouse_captured(false)
		elif kc == KEY_F1:
			hud.show_help = not hud.show_help
		elif kc == KEY_R:
			if not player.is_alive():
				_respawn(player)
		elif kc >= KEY_1 and kc <= KEY_9:
			var i2: int = kc - KEY_1
			if i2 < weapon_order.size():
				player.weapons.select_weapon(weapon_order[i2])
		elif kc == KEY_0 and weapon_order.size() >= 10:
			player.weapons.select_weapon(weapon_order[9])
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and human_plays:
			player.set_mouse_captured(true)


# ----------------------------------------------------------------------------- #
# Automated test
# ----------------------------------------------------------------------------- #
func run_automated(seconds: float) -> Dictionary:
	human_plays = false
	player.human_control = false
	var t := 0.0
	var frames := 0
	var wall0 := Time.get_ticks_usec()
	var effects0 := vfx.effects_spawned
	var sounds0 := audio.played_count
	while t < seconds:
		await get_tree().physics_frame
		if not is_instance_valid(self):
			break
		t += get_physics_process_delta_time()
		frames += 1
		if not player.is_alive():
			_respawn(player)
	var wall_us := Time.get_ticks_usec() - wall0
	return {
		"seconds": t, "frames": frames,
		"game_avg_frame_ms": 1000.0 * t / maxf(1.0, float(frames)),
		"wall_ms_per_frame": wall_us / 1000.0 / maxf(1.0, float(frames)),
		"effects": vfx.effects_spawned - effects0, "sounds": audio.played_count - sounds0,
		"player_health": player.combatant.health, "player_alive": player.combatant.alive,
		"player_damage_taken": player.combatant.damage_taken, "player_deaths": player.combatant.deaths,
		"enemy_states": brains.map(func(br): return br.state), "enemy_shots": brains.map(func(br): return br.shots_fired),
		"effects_total": vfx.effects_spawned, "sounds_total": audio.played_count,
		"node_count": get_tree().get_node_count(), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"inventory_items": inventory.items.size(), "quest_text": get_quest_text(),
	}


# ----------------------------------------------------------------------------- #
# Visual capture
# ----------------------------------------------------------------------------- #
func _run_visual_capture(dir: String) -> void:
	var files: Array[String] = await capture_visuals(dir)
	print("VISUAL_CAPTURE ", JSON.stringify(files))
	if is_inside_tree():
		get_tree().quit()


func _shot(shot_name: String, dir: String, frames: int = 6) -> String:
	for i in range(frames):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = dir.path_join(shot_name + ".png")
	if image != null and not image.is_empty():
		image.save_png(path)
	return path


func capture_visuals(dir: String) -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = ProjectSettings.globalize_path(dir) if dir.begins_with("res://") or dir.begins_with("user://") else dir
	DirAccess.make_dir_recursive_absolute(abs_dir)
	player.human_control = false
	place_player(START_POS, START_YAW, -0.05)
	await get_tree().process_frame
	out.append(await _shot("01_station_start", abs_dir, 8))

	place_player(Vector3(2.5, 0.05, 4.95), PI, 0.0)
	look_at_point(pickup_key.position + Vector3(0, 0.55, 0))
	out.append(await _shot("02_keycard_prompt", abs_dir, 8))

	place_player(Vector3(4.5, 0.05, 9.0), PI, 0.0)
	look_at_point(container.position + Vector3(0, 0.45, 0))
	for i in range(3):
		await get_tree().physics_frame
	player.interactor.scan()
	player.interactor.try_interact()
	out.append(await _shot("03_inventory_container", abs_dir, 6))
	inv_ui.close()

	place_player(Vector3(0.0, 0.05, 4.4), 0.0, 0.0)
	look_at_point(door_security.position + Vector3(0.8, 1.1, 0.0))
	out.append(await _shot("04_door_locked", abs_dir, 8))

	inventory.add({"kind": "keycard", "display_name": "Keycard", "quantity": 1, "stackable": false})
	player.interactor.scan()
	player.interactor.try_interact()
	for i in range(45):
		await get_tree().physics_frame
	out.append(await _shot("05_door_open", abs_dir, 4))

	place_player(Vector3(2.2, 0.05, 3.9), PI, 0.0)
	look_at_point(switch_vault.position)
	for i in range(3):
		await get_tree().physics_frame
	player.interactor.scan()
	player.interactor.try_interact()
	for i in range(14):
		await get_tree().physics_frame
	look_at_point(door_vault.position + Vector3(0.8, 1.1, 0.0))
	out.append(await _shot("06_switch_and_vault", abs_dir, 6))

	place_player(Vector3(-7.0, 0.05, -4.0), 0.0, 0.0)
	out.append(await _shot("07_combat_area", abs_dir, 8))

	place_player(START_POS, START_YAW, -0.05)
	await get_tree().process_frame
	out.append(await _shot("08_hud_combat", abs_dir, 8))
	return out


# ----------------------------------------------------------------------------- #
# Interactive check
# ----------------------------------------------------------------------------- #
func _run_interactive_check() -> void:
	var result: Dictionary = await run_interactive_check()
	print("INTERACTIVE_CHECK ", JSON.stringify(result))
	if is_inside_tree():
		get_tree().quit()


func _key_event(keycode: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	return ev


func _tap_key(keycode: int) -> void:
	Input.parse_input_event(_key_event(keycode, true))
	await get_tree().process_frame
	Input.parse_input_event(_key_event(keycode, false))
	await get_tree().process_frame


func run_interactive_check() -> Dictionary:
	var out: Dictionary = {}
	await get_tree().process_frame
	await get_tree().process_frame

	# Keycard pickup
	place_player(Vector3(2.5, 0.05, 4.95), PI, 0.0)
	look_at_point(pickup_key.position + Vector3(0, 0.55, 0))
	for i in range(4):
		await get_tree().physics_frame
	await get_tree().process_frame
	out["prompt_seen"] = prompt.visible and prompt.prompt_text().contains("Keycard")
	await _tap_key(KEY_E)
	await get_tree().process_frame
	out["keycard_picked_by_E"] = inventory.has_kind("keycard") and pickup_key.collected

	# Container
	place_player(Vector3(4.5, 0.05, 9.0), PI, 0.0)
	look_at_point(container.position + Vector3(0, 0.45, 0))
	for i in range(4):
		await get_tree().physics_frame
	await _tap_key(KEY_E)
	await get_tree().process_frame
	out["inventory_opened_by_E"] = inv_ui.is_open
	var first_uid: String = str(container.inventory.items[0].get("uid", "")) if container.inventory.items.size() > 0 else ""
	var btn: Button = inv_ui.button_for(first_uid, "container")
	out["clicked_container_item"] = await _click_control(btn)
	await get_tree().process_frame
	out["item_in_inventory"] = inventory.has_kind("medical")
	await _tap_key(KEY_ESCAPE)
	await get_tree().process_frame
	out["inventory_closed_by_esc"] = not inv_ui.is_open

	# Security door
	place_player(Vector3(0.0, 0.05, 4.2), 0.0, 0.0)
	look_at_point(door_security.position + Vector3(0.8, 1.1, 0.0))
	for i in range(4):
		await get_tree().physics_frame
	await _tap_key(KEY_E)
	for i in range(45):
		await get_tree().physics_frame
	out["door_opened_by_E"] = door_security.is_open and not door_security.is_locked

	# Switch
	place_player(Vector3(2.2, 0.05, 3.9), PI, 0.0)
	look_at_point(switch_vault.position)
	for i in range(4):
		await get_tree().physics_frame
	await _tap_key(KEY_E)
	for i in range(40):
		await get_tree().physics_frame
	out["vault_opened_by_E"] = switch_vault.is_on and door_vault.is_open

	# Gamepad
	place_player(Vector3(0.0, 0.05, 8.0), 0.0, 0.0)
	var yaw0: float = player.camera_controller.yaw
	gamepad.set_axis_override(JOY_AXIS_RIGHT_X, 1.0)
	for i in range(15):
		await get_tree().physics_frame
	gamepad.clear_axis_overrides()
	out["gamepad_look"] = absf(player.camera_controller.yaw - yaw0) > 0.05

	# Footsteps
	place_player(Vector3(0.0, 0.05, 9.5), 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	out["surface_floor"] = footsteps.detect_surface() == "default"

	place_player(START_POS, START_YAW, 0.0)
	gamepad.clear_axis_overrides()
	return out


func _click_control(control: Control) -> bool:
	if control == null or not control.is_visible_in_tree():
		return false
	var center: Vector2 = control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	Input.parse_input_event(motion)
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = center
		ev.global_position = center
		Input.parse_input_event(ev)
		await get_tree().process_frame
	return true