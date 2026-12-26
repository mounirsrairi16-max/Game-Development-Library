class_name GdlSceneFlow
extends Node
## Scene transitions with a fade, a loading screen and named connectors.
##
## New shared system inspired by Cogito's CogitoSceneManager, LoadingScene and
## CogitoScene connectors, written for GDL without its autoloads or state
## resources. It is game-neutral: the game owns the player node and the state
## dictionaries; this node only loads scenes, shows progress, fades and places
## the player at a connector.
##
##   var flow := GdlSceneFlow.new()
##   add_child(flow)
##   flow.setup(player)                         # optional, for connectors
##   flow.change_scene("res://Examples/next.tscn", {"connector": "door_a"})
##   flow.reload_scene()
##
## Connectors: any Node3D in the loaded scene that is in group "gdl_connector"
## (or has metadata "gdl_connector"). The connector is chosen by, in order:
## the node name, metadata "gdl_connector", or "connector_name" metadata.
## With setup(player) the player node is moved to the connector transform
## (feet position + yaw). Without a player the signal connector_ready fires.
##
## Signals: transition_started(path), loading_progress(fraction),
## scene_ready(path), connector_applied(connector_name), transition_finished(path).

signal transition_started(path: String)
signal loading_progress(fraction: float)
signal scene_ready(path: String)
signal connector_applied(connector_name: String)
signal transition_finished(path: String)
signal transition_failed(path: String, reason: String)

@export var fade_out_time: float = 0.25
@export var fade_in_time: float = 0.25
## Minimum time the loading screen stays visible (so a fast load does not flash).
@export var min_loading_time: float = 0.15
@export var loading_title: String = "Loading"
@export var fade_color: Color = Color.BLACK

## Connector name requested by the last transition. A scene that builds its
## player in _ready() reads it with consume_pending_connector() to place the
## player (each scene has its own GdlSceneFlow node).
static var pending_connector: String = ""

var player: Node = null
var is_transitioning: bool = false
var last_path: String = ""
var last_connector: String = ""
var scene_scale: Dictionary = {}      # path -> PackedScene (optional preloads)
var progress: float = 0.0

var _loading_layer: CanvasLayer
var _fade_rect: ColorRect
var _loading_panel: PanelContainer
var _title_label: Label
var _progress_bar: ProgressBar
var _percent_label: Label
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_in_group("gdl_scene_flow"):
		add_to_group("gdl_scene_flow")
	_build_ui()


## Returns the connector requested for this scene load and clears it.
static func consume_pending_connector() -> String:
	var name: String = pending_connector
	pending_connector = ""
	return name


func setup(p_player: Node) -> void:
	player = p_player


## Moves the player to a connector. Returns the connector node or null.
func apply_connector(connector_name: String, root: Node = null) -> Node3D:
	if connector_name.is_empty():
		return null
	var scene_root: Node = root
	if scene_root == null and is_inside_tree():
		scene_root = get_tree().current_scene
	if scene_root == null:
		return null
	var connector: Node3D = find_connector(scene_root, connector_name)
	if connector == null:
		return null
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		var target_xf: Transform3D = connector.global_transform
		if player.has_method("teleport_to"):
			player.call("teleport_to", target_xf)
		else:
			player.global_position = target_xf.origin
			if player is Node3D:
				var yaw: float = target_xf.basis.get_euler().y
				if player.has_method("get") and player.get("camera_controller") != null:
					var cam = player.get("camera_controller")
					if cam != null and cam.has_method("set_look"):
						cam.call("set_look", yaw, 0.0)
				else:
					(player as Node3D).rotation.y = yaw
	last_connector = connector_name
	connector_applied.emit(connector_name)
	return connector


## Finds a connector node in a scene root by name / metadata.
func find_connector(scene_root: Node, connector_name: String) -> Node3D:
	if scene_root == null:
		return null
	for node in scene_root.find_children("*", "Node3D", true, false):
		if not (node is Node3D):
			continue
		var n: Node3D = node as Node3D
		var in_group: bool = n.is_in_group("gdl_connector")
		if not in_group and not n.has_meta("gdl_connector"):
			continue
		var names: Array[String] = [str(n.name)]
		if n.has_meta("gdl_connector"):
			names.append(str(n.get_meta("gdl_connector")))
		if n.has_meta("connector_name"):
			names.append(str(n.get_meta("connector_name")))
		if n.has_method("gdl_connector_name"):
			names.append(str(n.call("gdl_connector_name")))
		if names.has(connector_name):
			return n
	return null


## Fade to black (no scene change). Awaitable.
func fade_out(duration: float = -1.0) -> void:
	if not is_inside_tree():
		return
	await _fade_to(1.0, fade_out_time if duration < 0.0 else duration)


## Fade from black. Awaitable.
func fade_in(duration: float = -1.0) -> void:
	if not is_inside_tree():
		return
	await _fade_to(0.0, fade_in_time if duration < 0.0 else duration)


## Reloads the current scene through the loading screen.
func reload_scene(opts: Dictionary = {}) -> void:
	var current: Node = get_tree().current_scene if is_inside_tree() else null
	if current != null and not current.scene_file_path.is_empty():
		await change_scene(current.scene_file_path, opts)


## Loads a scene through fade out -> loading screen -> fade in.
## opts: connector (String), on_loaded (Callable(new_scene_root)), extra_loading_time (float).
## Returns true on success. Awaitable.
func change_scene(path: String, opts: Dictionary = {}) -> bool:
	if is_transitioning:
		push_warning("GdlSceneFlow: a transition is already running")
		return false
	if path.is_empty() or not ResourceLoader.exists(path):
		transition_failed.emit(path, "not_found")
		return false
	is_transitioning = true
	last_path = path
	var connector: String = str(opts.get("connector", ""))
	pending_connector = connector
	transition_started.emit(path)
	progress = 0.0
	loading_progress.emit(0.0)

	# 1. fade out over the old scene
	await _fade_to(1.0, fade_out_time)

	# 2. loading screen
	_show_loading(true)
	var start_msec: int = Time.get_ticks_msec()
	var loaded_ok: bool = await _load_scene(path)
	if not loaded_ok:
		_show_loading(false)
		_fade_rect.visible = false
		_fade_rect.modulate.a = 0.0
		is_transitioning = false
		transition_failed.emit(path, "load_error")
		return false
	var extra: float = float(opts.get("extra_loading_time", min_loading_time))
	while float(Time.get_ticks_msec() - start_msec) / 1000.0 < extra:
		await get_tree().process_frame

	# 3. swap scenes
	var tree := get_tree()
	var old_scene: Node = tree.current_scene
	if old_scene != null and is_instance_valid(old_scene):
		if get_parent() == old_scene:
			# the flow is a child of the scene that is replaced: move it to the root first
			reparent_to_root()
		old_scene.queue_free()
	tree.current_scene = _pending_scene
	scene_ready.emit(path)
	if opts.has("on_loaded") and opts["on_loaded"] is Callable:
		(opts["on_loaded"] as Callable).call(_pending_scene)
	# The new scene normally applies the pending connector itself (see
	# consume_pending_connector). If it did not, place the new scene's player
	# here. Never move the old scene's player: the old scene is being freed.
	if pending_connector == connector:
		if not connector.is_empty() and _pending_scene != null:
			var new_player: Node = null
			for n in get_tree().get_nodes_in_group("gdl_scene_body"):
				if n is Node3D and _pending_scene.is_ancestor_of(n):
					new_player = n
					break
			if new_player != null:
				player = new_player
				if not is_queued_for_deletion():
					apply_connector(connector, _pending_scene)
		pending_connector = ""
	_pending_scene = null
	_show_loading(false)
	await get_tree().process_frame
	await get_tree().process_frame

	# 4. fade in over the new scene
	await _fade_to(0.0, fade_in_time)
	_fade_rect.visible = false
	is_transitioning = false
	transition_finished.emit(path)
	return true


# ---------------------------------------------------------------- internals
var _pending_scene: Node = null


## Moves this flow node under the tree root so it survives a scene change
## (used when the flow is a child of the scene being replaced).
func reparent_to_root() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var parent: Node = get_parent()
	if parent == null or parent == tree.root:
		return
	parent.remove_child(self)
	tree.root.add_child(self)
	scene_ready.connect(_on_scene_ready_cleanup, CONNECT_ONE_SHOT)


func _on_scene_ready_cleanup(_path: String) -> void:
	queue_free()


func _load_scene(path: String) -> bool:
	_pending_scene = null
	var packed: PackedScene = null
	if scene_scale.has(path):
		packed = scene_scale[path] as PackedScene
	else:
		var err: int = ResourceLoader.load_threaded_request(path, "PackedScene", true)
		if err != OK:
			# fall back to a direct load (works everywhere, also for tiny scenes)
			packed = load(path) as PackedScene
		else:
			while true:
				var status: int = ResourceLoader.load_threaded_get_status(path, _progress_arr)
				if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					var local: float = float(_progress_arr[0]) if _progress_arr.size() > 0 else 0.0
					progress = clampf(local, 0.0, 1.0)
					loading_progress.emit(progress)
					_update_progress_ui(progress)
					await get_tree().process_frame
					if not is_inside_tree():
						return false
					continue
				elif status == ResourceLoader.THREAD_LOAD_LOADED:
					packed = ResourceLoader.load_threaded_get(path) as PackedScene
				else:
					packed = load(path) as PackedScene
				break
	if packed == null:
		return false
	_pending_scene = packed.instantiate()
	if _pending_scene == null:
		return false
	get_tree().root.add_child(_pending_scene)
	progress = 1.0
	loading_progress.emit(1.0)
	_update_progress_ui(1.0)
	await get_tree().process_frame
	return true


var _progress_arr: Array = []


func _build_ui() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "TransitionLayer"
	_loading_layer.layer = 90
	add_child(_loading_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = fade_color
	GdlUiTheme.fill(_fade_rect)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.modulate.a = 0.0
	_fade_rect.visible = false
	_loading_layer.add_child(_fade_rect)

	_loading_panel = PanelContainer.new()
	_loading_panel.name = "LoadingScreen"
	_loading_panel.theme = GdlUiTheme.build()
	_loading_panel.custom_minimum_size = Vector2(520, 170)
	_loading_panel.set_anchors_preset(Control.PRESET_CENTER)
	_loading_panel.position = Vector2(-260, -85)
	_loading_panel.visible = false
	_loading_layer.add_child(_loading_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_loading_panel.add_child(box)
	_title_label = GdlUiTheme.label(loading_title, 28, GdlUiTheme.TEXT)
	box.add_child(_title_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(460, 22)
	box.add_child(_progress_bar)
	_percent_label = GdlUiTheme.label("0 %", 16, GdlUiTheme.MUTED)
	box.add_child(_percent_label)


func _show_loading(show: bool) -> void:
	_loading_panel.visible = show
	_fade_rect.visible = true
	if show:
		_progress_bar.value = 0.0
		_percent_label.text = "0 %"
		_fade_rect.modulate.a = 1.0


func _update_progress_ui(value: float) -> void:
	if _progress_bar == null:
		return
	_progress_bar.value = clampf(value, 0.0, 1.0)
	_percent_label.text = "%d %%" % int(round(value * 100.0))


func _fade_to(alpha: float, duration: float) -> void:
	if _fade_rect == null:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_rect.visible = true
	if duration <= 0.0 or not is_inside_tree():
		_fade_rect.modulate.a = alpha
		if alpha <= 0.0:
			_fade_rect.visible = false
		return
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_fade_rect, "modulate:a", alpha, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await _fade_tween.finished
	if alpha <= 0.0:
		_fade_rect.visible = false
