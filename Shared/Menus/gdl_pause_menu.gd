class_name GdlPauseMenu
extends Control
## Pause menu: Resume, Save Game, Load Game, Options, Quit to Main Menu.
## Pauses the scene tree while open. Saving uses a state provider callback
## (Callable returning a Dictionary) supplied by the game.

signal resumed
signal paused_changed(paused: bool)
signal saved(slot: String)
signal load_requested(slot: String)
signal options_opened
signal options_closed
signal quit_to_menu_requested

var saves: GdlSaveManager
var settings: GdlGameSettings
var bindings: GdlInputBindings
var state_provider: Callable
var current_slot: String = ""
var thumbnail: Image = null
var last_status: String = ""

var options_menu: GdlOptionsMenu = null
var save_menu: GdlSaveMenu = null
var submenu: Control = null

var _built: bool = false
var _slot_label: Label
var _notice: Label
var _continue_button: Button
var _submenu_root: Control
var _thumb_rect: TextureRect


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = GdlUiTheme.build()
	GdlUiTheme.fill(self)


## Takes a small screenshot of the current frame for the save thumbnail.
## Returns null when no image is available (for example in headless runs).
static func grab_thumbnail(node: Node, size: Vector2i = GdlSaveManager.THUMBNAIL_SIZE) -> Image:
	if node == null or not node.is_inside_tree():
		return null
	if DisplayServer.get_name() == "headless" or RenderingServer.get_video_adapter_name().is_empty():
		return null  # dummy renderer has no framebuffer to read
	var viewport: Viewport = node.get_viewport()
	if viewport == null:
		return null
	var texture: ViewportTexture = viewport.get_texture()
	if texture == null:
		return null
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return null
	if image.get_size() != size:
		image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
	return image


## Opens the pause menu and pauses the scene tree.
## state_provider must return the game state dictionary when called.
## thumbnail is an optional screenshot (see grab_thumbnail).
func open(manager: GdlSaveManager, game_settings: GdlGameSettings, input_bindings: GdlInputBindings,
		active_slot: String, provider: Callable, image: Image = null) -> void:
	saves = manager
	settings = game_settings
	bindings = input_bindings
	current_slot = active_slot
	state_provider = provider
	thumbnail = image
	_ensure_built()
	_update_slot_info()
	close_submenu()
	visible = true
	last_status = ""
	if is_inside_tree():
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	paused_changed.emit(true)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	add_child(GdlUiTheme.backdrop())
	var margin := MarginContainer.new()
	GdlUiTheme.fill(margin)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 72)
	add_child(margin)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var title := GdlUiTheme.label("Paused", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_slot_label = GdlUiTheme.label("", 17, GdlUiTheme.MUTED)
	_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_slot_label)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	column.add_child(spacer)

	var holder := CenterContainer.new()
	column.add_child(holder)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.custom_minimum_size = Vector2(340, 0)
	holder.add_child(buttons)
	_continue_button = _make_button("Resume", close)
	buttons.add_child(_continue_button)
	buttons.add_child(_make_button("Save Game", open_save_menu.bind("save")))
	buttons.add_child(_make_button("Load Game", open_save_menu.bind("load")))
	buttons.add_child(_make_button("Options", open_options))
	buttons.add_child(_make_button("Quit to Main Menu", _on_quit_to_menu))

	_notice = GdlUiTheme.label("", 16, GdlUiTheme.MUTED)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_notice)

	_thumb_rect = TextureRect.new()
	_thumb_rect.custom_minimum_size = Vector2(240, 135)
	_thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_thumb_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_thumb_rect.visible = false
	column.add_child(_thumb_rect)

	_submenu_root = Control.new()
	_submenu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GdlUiTheme.fill(_submenu_root)
	add_child(_submenu_root)


func _make_button(text: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 50)
	button.pressed.connect(handler)
	return button


## Direct pause-menu action: closes the menu and unpauses the scene tree.
func close() -> void:
	close_submenu()
	visible = false
	if is_inside_tree():
		get_tree().paused = false
	paused_changed.emit(false)
	resumed.emit()


## Quit to main menu: unpauses and tells the owner to show the main menu.
func _on_quit_to_menu() -> void:
	close_submenu()
	visible = false
	if is_inside_tree():
		get_tree().paused = false
	paused_changed.emit(false)
	quit_to_menu_requested.emit()


func open_options() -> void:
	if settings == null or bindings == null:
		return
	close_submenu()
	options_menu = GdlOptionsMenu.new()
	_submenu_root.add_child(options_menu)
	options_menu.open(settings, bindings)
	options_menu.closed.connect(_on_options_closed)
	submenu = options_menu
	options_opened.emit()


func _on_options_closed() -> void:
	var was_open: bool = options_menu != null
	close_submenu()
	if was_open:
		options_closed.emit()


## Opens the slot list. mode is "save" or "load".
func open_save_menu(mode: String) -> void:
	if saves == null:
		return
	close_submenu()
	save_menu = GdlSaveMenu.new()
	_submenu_root.add_child(save_menu)
	save_menu.open(mode, saves)
	save_menu.slot_chosen.connect(_on_slot_chosen)
	save_menu.closed.connect(close_submenu)
	submenu = save_menu


func close_submenu() -> void:
	if options_menu != null:
		options_menu.queue_free()
		options_menu = null
	if save_menu != null:
		save_menu.queue_free()
		save_menu = null
	submenu = null


## Saves the current game through the state provider into the given slot.
func save_to_slot(slot: String) -> bool:
	if saves == null:
		last_status = "Save manager is missing."
		return false
	if not state_provider.is_valid():
		last_status = "The game did not provide a state."
		return false
	var meta: Dictionary = {"description": "Paused game"}
	var ok: bool = saves.save_slot(slot, state_provider.call(), thumbnail, meta)
	if ok:
		current_slot = slot
		last_status = "Saved to slot %s." % slot
		saved.emit(slot)
		_update_slot_info()
	else:
		last_status = "Could not save to slot %s." % slot
	_notice.text = last_status
	return ok


## Loads a slot: closes the pause menu and asks the owner to apply the save.
func load_from_slot(slot: String) -> void:
	if saves == null or not saves.has_slot(slot):
		last_status = "Slot %s is empty." % slot
		_notice.text = last_status
		return
	last_status = "Loading slot %s…" % slot
	close_submenu()
	visible = false
	if is_inside_tree():
		get_tree().paused = false
	paused_changed.emit(false)
	load_requested.emit(slot)


func _on_slot_chosen(slot: String, mode: String) -> void:
	close_submenu()
	_notice.text = ""
	if mode == "save":
		save_to_slot(slot)
	elif mode == "load":
		load_from_slot(slot)


func _update_slot_info() -> void:
	if _slot_label == null:
		return
	if current_slot.is_empty() or saves == null or not saves.has_slot(current_slot):
		_slot_label.text = "No save in this session yet"
		if _thumb_rect != null:
			_thumb_rect.visible = false
		return
	var meta: Dictionary = saves.slot_meta(current_slot)
	_slot_label.text = "Active slot: %s   •   %s" % [current_slot, str(meta.get("saved_at_text", ""))]
	var image: Image = saves.slot_thumbnail(current_slot)
	if image != null and _thumb_rect != null:
		_thumb_rect.texture = ImageTexture.create_from_image(image)
		_thumb_rect.visible = true
	elif _thumb_rect != null:
		_thumb_rect.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or submenu != null:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
