extends Node3D
## Phase 2 demo, room B: target of the transition from room A.
##
## Builds its own player at the connector requested by the transition
## (GdlSceneFlow.consume_pending_connector), shows a return pad back to room A
## and one pickup.

const Common := preload("res://Examples/gdl_phase2_demo/phase2_common.gd")
const ROOM_A := "res://Examples/gdl_phase2_demo/phase2_demo.tscn"
const SPAWN := Vector3(0.0, 0.05, 4.5)

var player: GdlPlayer
var audio: GdlAudioManager
var footsteps: GdlFootsteps
var inventory: GdlItemInventory
var flow: GdlSceneFlow
var prompt: GdlInteractPrompt
var return_zone: GdlSceneConnector
var pickup_core: GdlPickup
var title_label: Label
var status_label: Label
var last_event: String = ""
var connector_arrived: String = ""


func _ready() -> void:
	GdlXonoticAdapter.register_input_map()
	Common.build_environment(self, Color("101a22"))

	# Room 14 x 14.
	Common.add_box(self, "Floor", Vector3(0, -0.2, 0), Vector3(14, 0.4, 14), Color("24343f"), "metal", 0.9)
	Common.add_box(self, "WallNorth", Vector3(0, 2.5, -7.3), Vector3(14.6, 5.0, 0.6), Color("31495c"))
	Common.add_box(self, "WallSouth", Vector3(0, 2.5, 7.3), Vector3(14.6, 5.0, 0.6), Color("31495c"))
	Common.add_box(self, "WallWest", Vector3(-7.3, 2.5, 0), Vector3(0.6, 5.0, 14.6), Color("31495c"))
	Common.add_box(self, "WallEast", Vector3(7.3, 2.5, 0), Vector3(0.6, 5.0, 14.6), Color("31495c"))
	Common.add_box(self, "PillarA", Vector3(-4.5, 1.5, -2.0), Vector3(1.0, 3.0, 1.0), Color("3a5265"))
	Common.add_box(self, "PillarB", Vector3(4.5, 1.5, -2.0), Vector3(1.0, 3.0, 1.0), Color("3a5265"))
	Common.add_glow_box(self, "ExitMarker", Vector3(0, 0.08, -4.5), Vector3(1.6, 0.05, 1.2), Color("f85149"), 1.2)
	Common.add_glow_box(self, "ArrivalMarker", Vector3(0, 0.08, 4.5), Vector3(1.6, 0.05, 1.2), Color("3fb950"), 1.0)

	audio = GdlAudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)
	inventory = GdlItemInventory.new()
	inventory.configure(8, 5)
	flow = GdlSceneFlow.new()
	flow.name = "SceneFlow"
	add_child(flow)
	flow.transition_failed.connect(func(_path: String, reason: String) -> void: _event("Transition failed: " + reason))

	player = GdlPlayer.new()
	player.name = "Player"
	player.display_name = "You"
	player.use_model = false
	player.position = SPAWN
	add_child(player)
	player.camera_controller.camera.current = true
	player.camera_controller.set_look(PI, 0.0)
	player.weapons.vfx_explosion = Callable(func(_pos: Vector3, _radius: float, _colour: Color) -> void: pass)
	if player.gamepad != null:
		player.gamepad.apply_player_actions()
	footsteps = GdlFootsteps.new()
	footsteps.name = "Footsteps"
	player.add_child(footsteps)
	footsteps.setup(player.body, audio)

	# Connectors: arrival (from_a) and return pad.
	var arrival := Node3D.new()
	arrival.name = "from_a"
	arrival.position = SPAWN
	arrival.add_to_group("gdl_connector")
	add_child(arrival)
	var back := Node3D.new()
	back.name = "return_from_b"
	back.position = Vector3(0.0, 0.05, -6.0)
	back.add_to_group("gdl_connector")
	add_child(back)

	return_zone = GdlSceneConnector.new()
	return_zone.name = "ReturnZone"
	return_zone.position = Vector3(0.0, 1.0, -4.5)
	return_zone.target_scene_path = ROOM_A
	return_zone.target_connector = "return_from_b"
	return_zone.flow = flow
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 1.2, 1.4)
	shape.shape = box
	return_zone.add_child(shape)
	add_child(return_zone)

	pickup_core = GdlPickup.new()
	pickup_core.name = "DataCore"
	pickup_core.position = Vector3(-3.5, 0.0, 1.5)
	pickup_core.item = {"kind": "data_core", "display_name": "Data core", "quantity": 1, "grade": 2, "stackable": false, "unit_value": 250}
	pickup_core.assign_inventory(inventory)
	Common.add_glow_box(pickup_core, "Core", Vector3(0, 0.55, 0), Vector3(0.3, 0.3, 0.3), Color("c084fc"), 1.5)
	Common.add_collision_child(pickup_core, Vector3(0, 0.55, 0), Vector3(0.5, 0.5, 0.5))
	pickup_core.picked_up.connect(func(item: Dictionary, amount: int) -> void:
		audio.play("itempickup")
		_event("Picked up %s x%d" % [str(item.get("display_name", "item")), amount]))
	add_child(pickup_core)

	var ui := CanvasLayer.new()
	ui.name = "UiLayer"
	ui.layer = 30
	add_child(ui)
	prompt = GdlInteractPrompt.new()
	prompt.name = "InteractPrompt"
	ui.add_child(prompt)
	prompt.bind(player.interactor, player.gamepad if player.gamepad != null else null)

	var labels := CanvasLayer.new()
	labels.layer = 12
	add_child(labels)
	title_label = GdlUiTheme.label("ROOM B — transit from room A", 22, Color("9fd0ff"))
	title_label.name = "TitleLabel"
	title_label.position = Vector2(24, 20)
	title_label.size = Vector2(700, 40)
	labels.add_child(title_label)
	status_label = GdlUiTheme.label("", 16, Color("9fe0b0"))
	status_label.name = "StatusLabel"
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_label.position = Vector2(24, -60)
	status_label.size = Vector2(700, 40)
	labels.add_child(status_label)

	var pending: String = GdlSceneFlow.consume_pending_connector()
	flow.setup(player)
	connector_arrived = pending
	if not pending.is_empty():
		flow.apply_connector(pending, self)
	if pending == "from_a":
		# Look into the room (the pickup and the return pad are toward -Z).
		player.camera_controller.set_look(0.0, 0.0)
	_event("Arrived in room B (%s)" % (pending if not pending.is_empty() else "start"))
	# Visual capture mode of the phase 2 demo: room A asks room B for the last shot.
	var capture_dir: String = str(get_tree().root.get_meta("gdl_visual_capture_dir", ""))
	if not capture_dir.is_empty():
		get_tree().root.remove_meta("gdl_visual_capture_dir")
		_capture_arrival_shot.call_deferred(capture_dir)
	# Interactive check mode of the phase 2 demo: room A hands over its results.
	if get_tree().root.has_meta("gdl_interactive_result"):
		_finish_interactive_check.call_deferred()


func _finish_interactive_check() -> void:
	var out: Dictionary = get_tree().root.get_meta("gdl_interactive_result", {})
	get_tree().root.remove_meta("gdl_interactive_result")
	for i in range(20):
		await get_tree().process_frame
	out["transitioned_to_room_b"] = true
	out["room_b_player_at_connector"] = player.global_position.distance_to(SPAWN) < 0.6
	out["room_b_has_connectors"] = return_zone != null
	print("INTERACTIVE_CHECK ", JSON.stringify(out))
	if is_inside_tree():
		get_tree().quit()


func _capture_arrival_shot(dir: String) -> void:
	for i in range(24):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		img.save_png(dir.path_join("11_room_b.png"))
	print("VISUAL_CAPTURE room_b ", dir.path_join("11_room_b.png"))
	if is_inside_tree():
		get_tree().quit()


func get_inventory() -> GdlItemInventory:
	return inventory


func _physics_process(_dt: float) -> void:
	if prompt != null and player != null and player.interactor != null and prompt.interactor != player.interactor:
		prompt.bind(player.interactor, player.gamepad if player.gamepad != null else null)


func _event(text: String) -> void:
	last_event = text
	if status_label != null:
		status_label.text = text
