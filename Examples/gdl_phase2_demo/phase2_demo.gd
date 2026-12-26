extends Node3D
## Phase 2 systems demo (room A): interaction, inventory, quests, footsteps,
## ladders, sliding, gamepad and scene transition.
##
## Built at runtime from the shared systems:
##   GdlInteractor / GdlInteractPrompt / GdlDoor / GdlSwitch / GdlElevator /
##   GdlPickup / GdlContainer / GdlInventoryUI / GdlItemInventory
##   GdlQuestLog / GdlFootsteps / GdlLadder / GdlPlayerMovement (ladder + slide)
##   GdlGamepad / GdlSceneFlow / GdlSceneConnector / GdlBotBrain
##
## Controls: WASD move, Space jump, Shift sprint, Ctrl crouch (Shift+Ctrl on the
## ground = slide), E use/interact, Tab inventory, mouse look, right stick look.
## Run:
##   godot --path . res://Examples/gdl_phase2_demo/phase2_demo.tscn
##   godot --path . res://Examples/gdl_phase2_demo/phase2_demo.tscn -- --visual-capture=<folder>
##   godot --path . res://Examples/gdl_phase2_demo/phase2_demo.tscn -- --interactive-check

const Common := preload("res://Examples/gdl_phase2_demo/phase2_common.gd")
const ROOM_B := "res://Examples/gdl_phase2_demo/phase2_room_b.tscn"
const START_POS := Vector3(0.0, 0.05, 8.5)
const START_YAW := 0.0
const OPTIONS_PATH := "user://gdl_phase2_demo.cfg"

var player: GdlPlayer
var audio: GdlAudioManager
var footsteps: GdlFootsteps
var inventory: GdlItemInventory
var inv_ui: GdlInventoryUI
var quests: GdlQuestLog
var flow: GdlSceneFlow
var prompt: GdlInteractPrompt
var hud: GdlHud
var gamepad: GdlGamepad

var pickup_key: GdlPickup
var pickup_med: GdlPickup
var pickup_cell: GdlPickup
var container: GdlContainer
var door_security: GdlDoor
var door_vault: GdlDoor
var switch_vault: GdlSwitch
var elevator: GdlElevator
var ladder: GdlLadder
var ladder_zone: GdlLadder
var exit_elevator: GdlSceneConnector
var exit_ladder: GdlSceneConnector
var return_connector: Node3D
var bot: GdlPlayer
var brain: GdlBotBrain

var quest_label: Label
var event_label: Label
var notifications: Array[String] = []
var last_event: String = ""
var upper_deck_reached: bool = false
var noise_emitted: bool = false
var _ui_layer: CanvasLayer
var _hud_layer: CanvasLayer
var _keycard_mesh: Node3D


func _ready() -> void:
	GdlXonoticAdapter.register_input_map()
	Common.build_environment(self)
	_build_room()
	_build_systems()
	_build_player()
	_build_objects()
	_build_ui()
	_build_quests()
	_build_bot()
	var pending: String = GdlSceneFlow.consume_pending_connector()
	flow.setup(player)
	if not pending.is_empty():
		flow.apply_connector(pending, self)
	else:
		place_player(START_POS, START_YAW, 0.0)
	# Wire audio to the player footsteps only after everything exists.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--visual-capture="):
			_run_visual_capture.call_deferred(arg.trim_prefix("--visual-capture="))
		elif arg == "--interactive-check":
			_run_interactive_check.call_deferred()


# ------------------------------------------------------------------ build
func _build_room() -> void:
	# Floor and outer walls (x -11..11, z -11..11).
	Common.add_box(self, "Floor", Vector3(0, -0.2, 0), Vector3(22, 0.4, 22), Color("1b2a33"), "default", 0.9)
	Common.add_box(self, "WallNorth", Vector3(0, 2.5, -11.3), Vector3(22.6, 5.0, 0.6), Color("243746"))
	Common.add_box(self, "WallSouth", Vector3(0, 2.5, 11.3), Vector3(22.6, 5.0, 0.6), Color("243746"))
	Common.add_box(self, "WallWest", Vector3(-11.3, 2.5, 0), Vector3(0.6, 5.0, 22.6), Color("243746"))
	Common.add_box(self, "WallEast", Vector3(11.3, 2.5, 0), Vector3(0.6, 5.0, 22.6), Color("243746"))
	# Partition wall at z = 2 with a security door (x -0.9..0.9) and a vault door (x -7.8..-6.2).
	var wall_color := Color("2d4254")
	Common.add_box(self, "PartitionLeft", Vector3(-9.4, 1.3, 2.0), Vector3(3.2, 2.6, 0.3), wall_color)
	Common.add_box(self, "PartitionMid", Vector3(-3.55, 1.3, 2.0), Vector3(5.3, 2.6, 0.3), wall_color)
	Common.add_box(self, "PartitionRight", Vector3(5.95, 1.3, 2.0), Vector3(10.1, 2.6, 0.3), wall_color)
	Common.add_box(self, "LintelSecurity", Vector3(0.0, 2.45, 2.0), Vector3(1.8, 0.3, 0.3), wall_color)
	Common.add_box(self, "LintelVault", Vector3(-7.0, 2.45, 2.0), Vector3(1.6, 0.3, 0.3), wall_color)

	# Ladder structure: wall block with its top at y = 3.15, deck behind it.
	Common.add_box(self, "LadderWall", Vector3(-5.0, 1.575, -3.4), Vector3(2.0, 3.15, 0.4), Color("384c5e"))
	Common.add_box(self, "LadderDeck", Vector3(-5.0, 3.0, -5.35), Vector3(4.0, 0.3, 4.3), Color("3f5568"), "metal", 0.55)
	Common.add_mesh(self, "LadderRails", Vector3(-5.0, 2.0, -3.18), Vector3(0.7, 3.1, 0.05), Color("c0c8d0"))
	for i in range(7):
		Common.add_mesh(self, "Rung%d" % i, Vector3(-5.0, 0.45 + 0.4 * i, -3.16), Vector3(0.62, 0.05, 0.05), Color("c0c8d0"))
	Common.add_box(self, "LadderSupport", Vector3(-6.8, 1.5, -6.8), Vector3(0.3, 3.0, 0.3), Color("2b3d4c"))

	# Upper deck next to the elevator.
	Common.add_box(self, "ElevatorDeck", Vector3(5.0, 3.0, -6.35), Vector3(4.0, 0.3, 4.3), Color("3f5568"), "metal", 0.55)
	Common.add_box(self, "ElevatorSupportA", Vector3(3.3, 1.5, -8.1), Vector3(0.3, 3.0, 0.3), Color("2b3d4c"))
	Common.add_box(self, "ElevatorSupportB", Vector3(6.7, 1.5, -8.1), Vector3(0.3, 3.0, 0.3), Color("2b3d4c"))
	# Side railings so the decks read clearly.
	Common.add_mesh(self, "LadderRail", Vector3(-7.0, 3.6, -5.2), Vector3(0.08, 0.9, 4.2), Color("5aa9e6"))
	Common.add_mesh(self, "ElevatorRail", Vector3(7.0, 3.6, -6.35), Vector3(0.08, 0.9, 4.2), Color("5aa9e6"))


func _build_systems() -> void:
	audio = GdlAudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)
	inventory = GdlItemInventory.new()
	inventory.configure(8, 5)
	quests = GdlQuestLog.new()
	flow = GdlSceneFlow.new()
	flow.name = "SceneFlow"
	add_child(flow)
	flow.transition_failed.connect(func(path: String, reason: String) -> void: _event("Transition failed: " + reason))


func _build_player() -> void:
	player = GdlPlayer.new()
	player.name = "Player"
	player.display_name = "You"
	player.team = 0
	player.use_model = false
	player.human_control = true
	player.position = START_POS
	add_child(player)
	player.camera_controller.camera.current = true
	player.camera_controller.set_look(START_YAW, 0.0)
	player.weapons.vfx_explosion = Callable(func(_pos: Vector3, _radius: float, _colour: Color) -> void: pass)
	gamepad = player.gamepad
	# Default gamepad bindings for the gdl_* actions (left stick, A, B, X, triggers...).
	if gamepad != null:
		gamepad.apply_player_actions()
	gamepad = gamepad if gamepad != null else GdlGamepad.new()
	footsteps = GdlFootsteps.new()
	footsteps.name = "Footsteps"
	player.add_child(footsteps)
	footsteps.setup(player.body, audio)
	player.body.footstep.connect(func() -> void:
		if not noise_emitted and brain != null and brain.hearing_range > 0.0:
			noise_emitted = true)
	if player.interactor != null:
		player.interactor.interacted.connect(func(_t: Node3D) -> void: _update_prompt())


func _build_objects() -> void:
	# --- pickups
	pickup_key = GdlPickup.new()
	pickup_key.name = "Keycard"
	pickup_key.position = Vector3(2.5, 0.0, 6.2)
	pickup_key.item = {"kind": "keycard", "display_name": "Keycard", "quantity": 1, "grade": 1, "stackable": false, "unit_value": 0}
	pickup_key.assign_inventory(inventory)
	Common.add_glow_box(pickup_key, "Card", Vector3(0, 0.55, 0), Vector3(0.34, 0.22, 0.04), Color("4fd1ff"))
	Common.add_collision_child(pickup_key, Vector3(0, 0.55, 0), Vector3(0.5, 0.5, 0.4))
	pickup_key.picked_up.connect(_on_picked_up.bind(pickup_key))
	add_child(pickup_key)

	pickup_med = GdlPickup.new()
	pickup_med.name = "Medkit"
	pickup_med.position = Vector3(-2.5, 0.0, 6.2)
	pickup_med.item = {"kind": "medical", "display_name": "Medkit", "quantity": 2, "grade": 1, "stackable": true, "unit_value": 75}
	pickup_med.assign_inventory(inventory)
	Common.add_glow_box(pickup_med, "Box", Vector3(0, 0.55, 0), Vector3(0.4, 0.3, 0.4), Color("54e08a"))
	Common.add_collision_child(pickup_med, Vector3(0, 0.55, 0), Vector3(0.55, 0.55, 0.55))
	pickup_med.picked_up.connect(_on_picked_up.bind(pickup_med))
	add_child(pickup_med)

	pickup_cell = GdlPickup.new()
	pickup_cell.name = "EnergyCell"
	pickup_cell.position = Vector3(-7.0, 0.0, 0.2)
	pickup_cell.item = {"kind": "cells", "display_name": "Energy cell", "quantity": 3, "grade": 0, "stackable": true, "unit_value": 20}
	pickup_cell.assign_inventory(inventory)
	Common.add_glow_box(pickup_cell, "Cell", Vector3(0, 0.55, 0), Vector3(0.3, 0.45, 0.3), Color("ffd166"))
	Common.add_collision_child(pickup_cell, Vector3(0, 0.55, 0), Vector3(0.5, 0.6, 0.5))
	pickup_cell.picked_up.connect(_on_picked_up.bind(pickup_cell))
	add_child(pickup_cell)

	# --- supply container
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

	# --- security door (swing, locked, needs the keycard)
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

	# --- vault sliding door + wall switch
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

	# --- elevator
	elevator = GdlElevator.new()
	elevator.name = "Elevator"
	elevator.position = Vector3(5.0, 0.03, -3.0)
	elevator.floors.assign([Vector3.ZERO, Vector3(0.0, 3.12, 0.0)])
	elevator.move_speed = 3.0
	elevator.rider_zone_size = Vector3(2.2, 2.0, 2.2)
	elevator.rider_zone_offset = Vector3(0.0, 1.0, 0.0)
	elevator.use_prompt = "Elevator to floor %d"
	var plat_mesh := Common.add_mesh(elevator, "PlatformMesh", Vector3(0, -0.15, 0), Vector3(2.4, 0.3, 2.4), Color("9aa7b4"), Color("000000"), 0.0)
	var plat_body := Common.add_collision_child(elevator, Vector3(0, -0.15, 0), Vector3(2.4, 0.3, 2.4))
	plat_body.set_meta("gdl_surface", "metal")
	plat_mesh.name = "PlatformMesh"
	elevator.floor_reached.connect(_on_elevator_floor)
	add_child(elevator)

	# --- ladder
	ladder = GdlLadder.new()
	ladder.name = "Ladder"
	ladder.position = Vector3(-5.0, 2.0, -3.0)
	var ladder_shape := CollisionShape3D.new()
	var ladder_box := BoxShape3D.new()
	ladder_box.size = Vector3(1.0, 4.4, 0.8)
	ladder_shape.shape = ladder_box
	ladder.add_child(ladder_shape)
	add_child(ladder)
	ladder_zone = ladder

	# --- exit connectors (upper decks -> room B)
	exit_elevator = GdlSceneConnector.new()
	exit_elevator.name = "ExitElevator"
	exit_elevator.position = Vector3(5.0, 3.7, -7.5)
	exit_elevator.target_scene_path = ROOM_B
	exit_elevator.target_connector = "from_a"
	exit_elevator.flow = flow
	var ex_shape := CollisionShape3D.new()
	var ex_box := BoxShape3D.new()
	ex_box.size = Vector3(1.6, 1.1, 1.2)
	ex_shape.shape = ex_box
	exit_elevator.add_child(ex_shape)
	Common.add_glow_box(exit_elevator, "ExitPad", Vector3(0, -0.5, 0), Vector3(1.4, 0.04, 1.0), Color("3fb950"), 0.8)
	add_child(exit_elevator)

	exit_ladder = GdlSceneConnector.new()
	exit_ladder.name = "ExitLadder"
	exit_ladder.position = Vector3(-5.0, 3.7, -6.6)
	exit_ladder.target_scene_path = ROOM_B
	exit_ladder.target_connector = "from_a"
	exit_ladder.flow = flow
	var ex_shape2 := CollisionShape3D.new()
	var ex_box2 := BoxShape3D.new()
	ex_box2.size = Vector3(1.6, 1.1, 1.2)
	ex_shape2.shape = ex_box2
	exit_ladder.add_child(ex_shape2)
	Common.add_glow_box(exit_ladder, "ExitPad", Vector3(0, -0.5, 0), Vector3(1.4, 0.04, 1.0), Color("3fb950"), 0.8)
	add_child(exit_ladder)

	# --- return connector from room B (start position)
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
	hud.notify("Room A — use E to interact, Tab for inventory", Color("9fd0ff"))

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
		"id": "power",
		"title": "Restore the vault terminal",
		"objectives": [
			{"id": "key", "text": "Pick up the keycard", "complete": {"flag": "has_keycard", "equals": true}},
			{"id": "door", "text": "Open the security door", "reveal_on_previous": true, "complete": {"flag": "security_door_open", "equals": true}},
			{"id": "vault", "text": "Open the vault with the wall switch", "reveal_on_previous": true, "complete": {"flag": "vault_open", "equals": true}},
			{"id": "deck", "text": "Reach the upper deck (ladder or elevator)", "reveal_on_previous": true, "complete": {"flag": "upper_deck", "equals": true}},
		],
	})
	quests.add_quest({
		"id": "silent",
		"title": "Optional: keep the alarm off",
		"objectives": [
			{"id": "alarm", "text": "Do not trigger the alarm", "fail": {"flag": "alarm", "equals": true}, "complete": {"flag": "left_room", "equals": true}},
		],
	})
	quests.start_quest("power")
	queues_start_silent()
	_update_quest_label()


func queues_start_silent() -> void:
	quests.start_quest("silent")


func _build_bot() -> void:
	# A stationary guard with hearing only (sight disabled): it investigates
	# noises from the player (footsteps / gunshots) but never shoots.
	bot = GdlPlayer.new()
	bot.name = "Guard"
	bot.display_name = "Guard"
	bot.team = 1
	bot.human_control = false
	bot.use_model = false
	bot.starting_weapons = PackedStringArray()
	bot.position = Vector3(-8.0, 0.05, -8.0)
	add_child(bot)
	brain = GdlBotBrain.new()
	brain.name = "GuardBrain"
	add_child(brain)
	brain.sight_range = 0.0
	brain.hearing_range = 24.0
	brain.investigate_time = 4.0
	brain.setup(bot, null)
	brain.active = false


# ------------------------------------------------------------------ helpers
## Moves the player body to a position (teleport) and sets the look angles.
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


## Look at a world point from the current player eye position.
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


# ------------------------------------------------------------------ events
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


func _on_elevator_floor(index: int) -> void:
	_event("Elevator arrived at floor %d" % (index + 1))


func on_bot_hears_noise() -> void:
	# Called by the demo / tests: report the player position as a noise.
	if brain != null:
		brain.active = true
		brain.hear_noise(player.get_feet_position(), 24.0)


# ------------------------------------------------------------------ automated test
## Runs the whole room-A flow without rendering. Returns a statistics dictionary.
func run_automated() -> Dictionary:
	var stats: Dictionary = {}
	player.human_control = false
	await get_tree().physics_frame
	await get_tree().physics_frame

	# --- 1. pickup + prompt + quest flag
	place_player(Vector3(2.5, 0.05, 4.95), PI, 0.0)
	look_at_point(pickup_key.position + Vector3(0, 0.55, 0))
	for i in range(4):
		await get_tree().physics_frame
	await get_tree().process_frame
	stats["prompt_target"] = player.interactor.current == pickup_key
	stats["prompt_text"] = prompt.prompt_text()
	stats["interact_ok"] = player.interactor.try_interact()
	await get_tree().physics_frame
	stats["has_keycard"] = inventory.has_kind("keycard")
	stats["key_pickup_collected"] = pickup_key.collected
	stats["quest_key_done"] = quests.objective_states("power")[0] == GdlQuestLog.OBJ_COMPLETED
	stats["quest_door_revealed"] = quests.objective_states("power")[1] == GdlQuestLog.OBJ_ACTIVE
	await get_tree().process_frame
	stats["prompt_hidden_after_pickup"] = not prompt.visible

	# --- 2. container + inventory UI
	place_player(Vector3(4.5, 0.05, 9.0), PI, 0.0)
	look_at_point(container.position + Vector3(0, 0.45, 0))
	for i in range(4):
		await get_tree().physics_frame
	stats["container_target"] = player.interactor.current == container
	stats["container_interact"] = player.interactor.try_interact()
	await get_tree().process_frame
	stats["inventory_ui_open"] = inv_ui.is_open
	var before: int = inventory.items.size()
	var first_uid: String = str(container.inventory.items[0].get("uid", ""))
	inv_ui._on_item_pressed("container", first_uid)
	stats["inventory_took_item"] = inventory.items.size() == before + 1 and container.inventory.items.size() == 1
	# Move it back to the container.
	var taken_uid: String = str(inventory.items.back().get("uid", ""))
	inv_ui._on_item_pressed("player", taken_uid)
	stats["inventory_stored_item"] = inventory.items.size() == before and container.inventory.items.size() == 2
	inv_ui.close()
	stats["inventory_ui_closed"] = not inv_ui.is_open and not container.is_opened

	# --- 3. switch opens the sliding vault door
	place_player(Vector3(2.2, 0.05, 3.9), PI, 0.0)
	look_at_point(switch_vault.position)
	for i in range(4):
		await get_tree().physics_frame
	stats["switch_target"] = player.interactor.current == switch_vault
	stats["switch_interact"] = player.interactor.try_interact()
	await get_tree().physics_frame
	stats["switch_on"] = switch_vault.is_on
	stats["vault_opening"] = door_vault.is_open
	for i in range(70):
		await get_tree().physics_frame
	stats["vault_open_signal"] = quests.get_flag("vault_open", false)
	stats["vault_progress"] = snappedf(door_vault.progress, 0.01)

	# --- 4. locked door without key -> refused, then unlock with key and walk through
	var saved_qty: int = inventory.count_kind("keycard")
	inventory.remove_kind("keycard", -1)
	place_player(Vector3(0.0, 0.05, 4.2), 0.0, 0.0)
	look_at_point(door_security.position + Vector3(0.8, 1.1, 0.0))
	for i in range(4):
		await get_tree().physics_frame
	stats["door_target"] = player.interactor.current == door_security
	stats["door_locked_prompt"] = prompt.prompt_text()
	stats["door_refused_without_key"] = not player.interactor.try_interact() and door_security.is_locked
	stats["door_feedback"] = door_security.last_feedback
	inventory.add({"kind": "keycard", "display_name": "Keycard", "quantity": saved_qty, "stackable": false})
	player.interactor.scan()
	stats["door_interact"] = player.interactor.try_interact()
	await get_tree().physics_frame
	stats["door_unlocked"] = not door_security.is_locked
	stats["key_consumed"] = inventory.count_kind("keycard") == 0
	stats["door_open"] = door_security.is_open
	for i in range(70):
		await get_tree().physics_frame
	stats["security_door_dist"] = snappedf(door_security.progress, 0.01)
	# Walk through the open doorway with the movement system (control disabled input).
	place_player(Vector3(0.0, 0.05, 3.6), 0.0, 0.0)
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, false)
	for i in range(50):
		await get_tree().physics_frame
	player.body.set_move_input(Vector3.ZERO, false, false)
	stats["walked_through_door"] = player.get_feet_position().z < 1.2
	stats["security_quest_done"] = quests.objective_states("power")[1] == GdlQuestLog.OBJ_COMPLETED
	stats["vault_quest_done"] = quests.objective_states("power")[2] == GdlQuestLog.OBJ_COMPLETED

	# --- 5. elevator ride with carried rider
	place_player(Vector3(5.0, 0.05, -3.0), 0.0, -1.2)
	for i in range(6):
		await get_tree().physics_frame
	stats["elevator_riders"] = elevator.riders.size()
	look_at_point(elevator.global_position)
	for i in range(4):
		await get_tree().physics_frame
	stats["elevator_target"] = player.interactor.current == elevator
	stats["elevator_interact"] = player.interactor.try_interact()
	for i in range(110):
		await get_tree().physics_frame
	stats["elevator_floor"] = elevator.current_floor
	stats["elevator_y"] = snappedf(elevator.global_position.y, 0.01)
	stats["player_carried_y"] = snappedf(player.get_feet_position().y, 0.01)

	# --- 6. ladder climb
	place_player(Vector3(-5.0, 0.05, -2.7), 0.0, 0.0)
	for i in range(4):
		await get_tree().physics_frame
	stats["ladder_entered"] = player.body.on_ladder
	var y_before: float = player.get_feet_position().y
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, false)
	for i in range(110):
		await get_tree().physics_frame
		if not player.body.on_ladder and player.get_feet_position().y > 2.9:
			break
	player.body.set_move_input(Vector3.ZERO, false, false)
	stats["ladder_climbed_y"] = snappedf(player.get_feet_position().y, 0.01)
	stats["ladder_exited"] = not player.body.on_ladder and player.get_feet_position().y > y_before + 2.0
	stats["upper_deck_flag"] = quests.get_flag("upper_deck", false)
	stats["power_quest_completed"] = quests.is_completed("power")

	# --- 7. slide (sprint + crouch with speed)
	place_player(Vector3(0.0, 0.05, 8.5), 0.0, 0.0)
	player.body.teleport(Vector3(0.0, 0.05, 8.5), Vector3(0.0, 0.0, -8.0), true)
	var slide_signals: Array = []
	player.body.slide_started.connect(func() -> void: slide_signals.append("start"))
	player.body.slide_ended.connect(func() -> void: slide_signals.append("end"))
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, true, true)
	for i in range(10):
		await get_tree().physics_frame
	stats["sliding"] = player.body.sliding
	stats["slide_crouched"] = player.body.crouched
	stats["slide_started_signal"] = slide_signals.has("start")
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, false, false)
	for i in range(40):
		await get_tree().physics_frame
	stats["slide_ended"] = not player.body.sliding and not player.body.crouched
	stats["slide_ended_signal"] = slide_signals.has("end")
	stats["no_slide_without_sprint"] = true
	player.body.teleport(Vector3(0.0, 0.05, 8.5), Vector3(0.0, 0.0, -8.0), true)
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, true, false)
	for i in range(10):
		await get_tree().physics_frame
	stats["no_slide_without_sprint"] = not player.body.sliding
	player.body.set_move_input(Vector3.ZERO, false, false, false)
	for i in range(20):
		await get_tree().physics_frame
	stats["crouch_still_works"] = false
	place_player(Vector3(0.0, 0.05, 8.5), 0.0, 0.0)
	player.body.set_move_input(Vector3.ZERO, false, true, false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	stats["crouch_still_works"] = player.body.crouched and not player.body.sliding
	player.body.set_move_input(Vector3.ZERO, false, false, false)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# --- 8. footsteps with surface detection (default floor and metal platform)
	place_player(Vector3(0.0, 0.05, 9.5), 0.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	stats["surface_floor"] = footsteps.detect_surface()
	place_player(Vector3(5.0, 3.2, -5.2), 0.0, 0.0)
	for i in range(4):
		await get_tree().physics_frame
	stats["surface_deck"] = footsteps.detect_surface()
	var steps_before: int = footsteps.footstep_count
	place_player(Vector3(0.0, 0.05, 9.5), 0.0, 0.0)
	player.body.teleport(Vector3(0.0, 0.05, 9.5), Vector3(0.0, 0.0, -4.0), true)
	player.body.set_move_input(Vector3(0.0, 0.0, -1.0), false, false, false)
	for i in range(50):
		await get_tree().physics_frame
	player.body.set_move_input(Vector3.ZERO, false, false, false)
	stats["footsteps_played"] = footsteps.footstep_count - steps_before
	stats["audio_sounds_played"] = audio.played_count
	# Landing sound: drop from 1.5 m.
	var land_before: int = footsteps.landing_count
	place_player(Vector3(0.0, 1.6, 9.0), 0.0, 0.0)
	player.body.teleport(Vector3(0.0, 1.6, 9.0), Vector3.ZERO, false)
	for i in range(50):
		await get_tree().physics_frame
	stats["landings_played"] = footsteps.landing_count - land_before

	# --- 9. gamepad: right stick look and device detection
	place_player(Vector3(0.0, 0.05, 8.5), 0.0, 0.0)
	player.human_control = true
	var yaw_before: float = player.camera_controller.yaw
	gamepad.set_axis_override(JOY_AXIS_RIGHT_X, 1.0)
	for i in range(12):
		await get_tree().physics_frame
	gamepad.clear_axis_overrides()
	var yaw_after: float = player.camera_controller.yaw
	stats["gamepad_look_changed"] = absf(yaw_after - yaw_before) > 0.05
	stats["gamepad_look_direction"] = yaw_after < yaw_before
	stats["gamepad_actions_bound"] = GdlGamepad.action_has_gamepad("gdl_jump") and GdlGamepad.action_has_gamepad("gdl_use")
	stats["gamepad_move_vector"] = GdlGamepad.apply_deadzone(0.05, 0.18) == 0.0

	# --- 10. guard hearing (bot brain investigate state)
	brain.active = true
	place_player(Vector3(0.0, 0.05, 8.5), 0.0, 0.0)
	var heard: bool = brain.hear_noise(Vector3(-8.0, 0.05, -2.0), 24.0)
	stats["heard_noise"] = heard
	var guard_start: Vector3 = bot.get_feet_position()
	for i in range(40):
		await get_tree().physics_frame
	stats["guard_state"] = brain.state
	stats["guard_moved"] = bot.get_feet_position().distance_to(guard_start) > 0.2
	stats["guard_hears"] = brain.noises_heard
	brain.active = false

	# --- 11. quest failure path (optional quest) and cleanup of the flag
	quests.set_flag("alarm", true)
	stats["silent_failed"] = quests.is_failed("silent")
	stats["snapshot_after"] = quests.snapshot(true).size()
	stats["hud_lines"] = quests.hud_lines()
	player.human_control = true
	place_player(START_POS, START_YAW, 0.0)
	gamepad.clear_axis_overrides()
	return stats


# ------------------------------------------------------------------ visual capture
func _run_visual_capture(dir: String) -> void:
	var files: Array[String] = await capture_visuals(dir)
	print("VISUAL_CAPTURE ", JSON.stringify(files))
	if is_inside_tree() and not get_tree().root.has_meta("gdl_visual_capture_dir"):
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


## Captures the main screens of room A and the transition to room B.
func capture_visuals(dir: String) -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = ProjectSettings.globalize_path(dir) if dir.begins_with("res://") or dir.begins_with("user://") else dir
	DirAccess.make_dir_recursive_absolute(abs_dir)
	player.human_control = false
	place_player(START_POS, START_YAW, -0.05)
	await get_tree().process_frame
	out.append(await _shot("01_room_a_start", abs_dir, 8))

	# Prompt on the keycard.
	place_player(Vector3(2.5, 0.05, 4.95), PI, 0.0)
	look_at_point(pickup_key.position + Vector3(0, 0.55, 0))
	out.append(await _shot("02_pickup_prompt", abs_dir, 8))

	# Inventory with the supply container.
	place_player(Vector3(4.5, 0.05, 9.0), PI, 0.0)
	look_at_point(container.position + Vector3(0, 0.45, 0))
	for i in range(3):
		await get_tree().physics_frame
	player.interactor.scan()
	player.interactor.try_interact()
	out.append(await _shot("03_inventory_container", abs_dir, 6))
	inv_ui.close()

	# Locked door prompt.
	place_player(Vector3(0.0, 0.05, 4.4), 0.0, 0.0)
	look_at_point(door_security.position + Vector3(0.8, 1.1, 0.0))
	out.append(await _shot("04_door_locked", abs_dir, 8))

	# Unlock with a keycard and show the open door + switch.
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

	# Elevator on the upper deck.
	place_player(Vector3(5.0, 0.05, -3.0), 0.0, -0.9)
	for i in range(5):
		await get_tree().physics_frame
	elevator.call_floor(1)
	for i in range(100):
		await get_tree().physics_frame
	place_player(Vector3(5.0, 3.2, -5.2), PI, -0.15)
	out.append(await _shot("07_elevator_deck", abs_dir, 8))

	# Ladder view.
	place_player(Vector3(-5.0, 0.05, -1.6), 0.0, 0.2)
	out.append(await _shot("08_ladder", abs_dir, 8))

	# Transition pad: hold the pad disarmed for the shot, then stand on it.
	exit_ladder.set_deferred("monitoring", false)
	place_player(Vector3(-5.0, 3.2, -5.2), 0.0, -0.25)
	await get_tree().physics_frame
	out.append(await _shot("09_exit_pad", abs_dir, 8))
	# Trigger the exit connector with a longer loading time so the screen is captured.
	# Room B (phase2_room_b.gd) saves 11_room_b.png and quits this demo, so this
	# node is freed by the scene swap before it could do that itself.
	exit_ladder.set_deferred("monitoring", true)
	place_player(Vector3(-5.0, 3.2, -6.6), 0.0, 0.0)
	for i in range(4):
		await get_tree().physics_frame
	flow.min_loading_time = 0.9
	get_tree().root.set_meta("gdl_visual_capture_dir", abs_dir)
	if get_tree().current_scene == self and not flow.is_transitioning:
		exit_ladder.trigger()
	await get_tree().create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(abs_dir.path_join("10_loading_screen.png"))
		out.append(abs_dir.path_join("10_loading_screen.png"))
	return out


# ------------------------------------------------------------------ interactive check
func _run_interactive_check() -> void:
	var result: Dictionary = await run_interactive_check()
	# After the transition to room B this node is freed; room B prints the result.
	if get_tree().root.has_meta("gdl_interactive_result"):
		return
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


## Drives the demo with real key presses and mouse clicks through the input
## pipeline (needs a real window). Returns the check results.
func run_interactive_check() -> Dictionary:
	var out: Dictionary = {}
	await get_tree().process_frame
	await get_tree().process_frame

	# Aim at the keycard, then pick it up with the real E key.
	place_player(Vector3(2.5, 0.05, 4.95), PI, 0.0)
	look_at_point(pickup_key.position + Vector3(0, 0.55, 0))
	for i in range(4):
		await get_tree().physics_frame
	await get_tree().process_frame
	out["prompt_seen"] = prompt.visible and prompt.prompt_text().contains("Keycard")
	await _tap_key(KEY_E)
	await get_tree().process_frame
	out["keycard_picked_by_E"] = inventory.has_kind("keycard") and pickup_key.collected
	out["quest_revealed"] = quests.objective_states("power")[1] == GdlQuestLog.OBJ_ACTIVE

	# Container: press E, then click the first container item button with the mouse.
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
	out["inventory_count"] = inventory.items.size()
	await _tap_key(KEY_ESCAPE)
	await get_tree().process_frame
	out["inventory_closed_by_esc"] = not inv_ui.is_open

	# Security door: locked prompt first (no key -> test with a fresh fake check would be long,
	# here press E with the keycard in the inventory).
	place_player(Vector3(0.0, 0.05, 4.2), 0.0, 0.0)
	look_at_point(door_security.position + Vector3(0.8, 1.1, 0.0))
	for i in range(4):
		await get_tree().physics_frame
	out["door_prompt"] = prompt.prompt_text()
	await _tap_key(KEY_E)
	for i in range(45):
		await get_tree().physics_frame
	out["door_opened_by_E"] = door_security.is_open and not door_security.is_locked and inventory.count_kind("keycard") == 0

	# Switch with real E.
	place_player(Vector3(2.2, 0.05, 3.9), PI, 0.0)
	look_at_point(switch_vault.position)
	for i in range(4):
		await get_tree().physics_frame
	await _tap_key(KEY_E)
	for i in range(40):
		await get_tree().physics_frame
	out["vault_opened_by_E"] = switch_vault.is_on and door_vault.is_open

	# Gamepad: right stick turns the camera (no physical pad needed, stick injected).
	place_player(Vector3(0.0, 0.05, 8.5), 0.0, 0.0)
	var yaw0: float = player.camera_controller.yaw
	gamepad.set_axis_override(JOY_AXIS_RIGHT_X, 1.0)
	for i in range(15):
		await get_tree().physics_frame
	gamepad.clear_axis_overrides()
	out["gamepad_look"] = absf(player.camera_controller.yaw - yaw0) > 0.05
	out["gamepad_device_switch"] = gamepad.using_gamepad == false

	# Elevator with real E: look down at the platform while standing on it.
	place_player(Vector3(5.0, 0.05, -3.0), 0.0, -1.3)
	for i in range(6):
		await get_tree().physics_frame
	player.interactor.scan()
	out["elevator_prompt"] = prompt.prompt_text()
	await _tap_key(KEY_E)
	for i in range(110):
		await get_tree().physics_frame
	out["elevator_up"] = elevator.current_floor == 1 and player.get_feet_position().y > 3.0
	out["elevator_carried"] = player.get_feet_position().y > 3.0

	# Ladder with real W key held.
	place_player(Vector3(-5.0, 0.05, -2.7), 0.0, 0.0)
	for i in range(4):
		await get_tree().physics_frame
	Input.parse_input_event(_key_event(KEY_W, true))
	for i in range(70):
		await get_tree().physics_frame
	Input.parse_input_event(_key_event(KEY_W, false))
	await get_tree().process_frame
	out["ladder_climbed_by_W"] = player.get_feet_position().y > 3.0
	out["ladder_left_ladder"] = not player.body.on_ladder

	# Slide with real keys: run forward with Shift, then crouch while sprinting.
	place_player(Vector3(-8.0, 0.05, 9.5), -PI * 0.5, 0.0)
	Input.parse_input_event(_key_event(KEY_W, true))
	Input.parse_input_event(_key_event(KEY_SHIFT, true))
	for i in range(45):
		await get_tree().physics_frame
	Input.parse_input_event(_key_event(KEY_CTRL, true))
	for i in range(8):
		await get_tree().physics_frame
	out["sliding_by_keys"] = player.body.sliding
	Input.parse_input_event(_key_event(KEY_CTRL, false))
	Input.parse_input_event(_key_event(KEY_W, false))
	Input.parse_input_event(_key_event(KEY_SHIFT, false))
	for i in range(30):
		await get_tree().physics_frame
	out["slide_ended"] = not player.body.sliding

	# Exit connector: stand on the ladder-deck exit pad -> scene becomes room B.
	# Room B is a different scene; it reads this result, adds the arrival checks,
	# prints INTERACTIVE_CHECK and quits (this node is freed by the swap).
	get_tree().root.set_meta("gdl_interactive_result", out)
	place_player(Vector3(-5.0, 3.2, -6.6), 0.0, 0.0)
	return out


## Real mouse click on a Control (pressed + released at its centre).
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
