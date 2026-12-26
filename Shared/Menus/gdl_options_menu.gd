class_name GdlOptionsMenu
extends Control
## Options screen with four tabs: Gameplay, Audio, Video, Controls (rebinding).
## Changes apply immediately to the engine. "Apply" saves them to disk;
## "Back" without "Apply" restores the values stored on disk.

signal closed
signal applied

const TAB_NAMES: Array[String] = ["Gameplay", "Audio", "Video", "Controls"]

var settings: GdlGameSettings
var bindings: GdlInputBindings
var current_tab: int = 0
var capture_action: String = ""  # > "" while waiting for a new input event

var _tab_row: HBoxContainer
var _content: VBoxContainer
var _status: Label
var _built: bool = false
var _tab_buttons: Array[Button] = []
var _dirty_options: bool = false
var _dirty_bindings: bool = false
var _rebuild_pending: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = GdlUiTheme.build()
	GdlUiTheme.fill(self)


## Opens the options menu. Current values are reloaded from disk first.
func open(game_settings: GdlGameSettings, input_bindings: GdlInputBindings) -> void:
	settings = game_settings
	bindings = input_bindings
	settings.load_settings()
	bindings.load_from(settings.config_path)
	settings.apply()
	_dirty_options = false
	_dirty_bindings = false
	capture_action = ""
	_ensure_built()
	_select_tab(current_tab)
	visible = true


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	add_child(GdlUiTheme.backdrop())
	var margin := MarginContainer.new()
	GdlUiTheme.fill(margin)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var title := GdlUiTheme.label("Options", 34)
	column.add_child(title)

	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 8)
	column.add_child(_tab_row)
	var group := ButtonGroup.new()
	_tab_buttons.clear()
	for i in range(TAB_NAMES.size()):
		var tab := Button.new()
		tab.text = TAB_NAMES[i]
		tab.toggle_mode = true
		tab.button_group = group
		tab.custom_minimum_size = Vector2(150, 44)
		tab.pressed.connect(_select_tab.bind(i))
		_tab_row.add_child(tab)
		_tab_buttons.append(tab)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	_status = GdlUiTheme.label("", 16, GdlUiTheme.MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status)
	var defaults := Button.new()
	defaults.text = "Reset Defaults"
	defaults.pressed.connect(reset_defaults)
	footer.add_child(defaults)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(back_without_saving)
	footer.add_child(back)
	var apply_button := Button.new()
	apply_button.text = "Apply"
	apply_button.pressed.connect(apply_and_save)
	footer.add_child(apply_button)


func _select_tab(index: int) -> void:
	current_tab = clampi(index, 0, TAB_NAMES.size() - 1)
	capture_action = ""
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].set_pressed_no_signal(i == current_tab)
	_rebuild_content()


func _rebuild_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	match current_tab:
		0:
			_build_gameplay()
		1:
			_build_audio()
		2:
			_build_video()
		3:
			_build_controls()


# ------------------------------------------------------------------ gameplay
func _build_gameplay() -> void:
	_add_section("Gameplay")
	_add_check("Invert vertical look", "invert_y")
	_add_check("Toggle crouch (instead of hold)", "toggle_crouch")
	_add_slider("Mouse sensitivity", "mouse_sensitivity", 0.05, 2.0, 0.05, "%.2f")
	_add_slider("Gamepad sensitivity", "gamepad_sensitivity", 0.5, 5.0, 0.1, "%.1f")
	_add_slider("Head bob", "headbob", 0.0, 1.0, 0.05, "%.2f")


# ------------------------------------------------------------------ audio
func _build_audio() -> void:
	_add_section("Audio")
	_add_slider("Master volume", "master_volume", 0.0, 1.0, 0.01, "percent")
	_add_slider("Effects volume", "sfx_volume", 0.0, 1.0, 0.01, "percent")
	_add_slider("Music volume", "music_volume", 0.0, 1.0, 0.01, "percent")


# ------------------------------------------------------------------ video
func _build_video() -> void:
	_add_section("Video")
	_add_check("Fullscreen", "fullscreen")
	var names: Array[String] = []
	var resolution_index: int = -1
	var current: Vector2i = Vector2i(settings.get_value("window_size"))
	for i in range(GdlGameSettings.RESOLUTIONS.size()):
		names.append("%d x %d" % [GdlGameSettings.RESOLUTIONS[i].x, GdlGameSettings.RESOLUTIONS[i].y])
		if GdlGameSettings.RESOLUTIONS[i] == current:
			resolution_index = i
	_add_option("Window size", names, maxi(resolution_index, 0), _on_resolution_chosen)
	var msaa_names: Array[String] = []
	msaa_names.assign(GdlGameSettings.MSAA_NAMES)
	_add_option("Anti-aliasing (3D)", msaa_names, clampi(int(settings.get_value("msaa_3d")), 0, 3),
		func(index: int) -> void: _change("msaa_3d", index))
	_add_check("V-Sync", "vsync")
	_add_slider("Interface scale", "ui_scale", 0.75, 1.5, 0.05, "scale")


# ------------------------------------------------------------------ controls
func _build_controls() -> void:
	_add_section("Controls")
	var hint := GdlUiTheme.label("Click a binding, then press a key, mouse button or gamepad button. Esc cancels.", 15, GdlUiTheme.MUTED)
	_content.add_child(hint)
	for action in bindings.action_names():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_content.add_child(row)
		var name_label := GdlUiTheme.label(str(action).capitalize(), 18)
		name_label.custom_minimum_size = Vector2(240, 0)
		row.add_child(name_label)
		var button := Button.new()
		button.custom_minimum_size = Vector2(320, 42)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if action == capture_action:
			button.text = "Press a key or button…  (Esc cancels)"
		else:
			button.text = bindings.binding_text(action)
		button.pressed.connect(_start_capture.bind(action))
		row.add_child(button)


func _start_capture(action: String) -> void:
	capture_action = action
	_status.text = "Waiting for input for '%s'…" % action
	_rebuild_content()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or capture_action.is_empty():
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		get_viewport().set_input_as_handled()
		if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
			_cancel_capture()
			return
		_capture(event)
	elif event is InputEventMouseButton:
		if not (event as InputEventMouseButton).pressed:
			return
		get_viewport().set_input_as_handled()
		_capture(event)
	elif event is InputEventJoypadButton:
		if not (event as InputEventJoypadButton).pressed:
			return
		get_viewport().set_input_as_handled()
		_capture(event)


func _capture(event: InputEvent) -> void:
	var action: String = capture_action
	capture_action = ""
	if bindings.rebind(action, event):
		_dirty_bindings = true
		_status.text = "'%s' is now bound to %s. Press Apply to keep it." % [action, GdlInputBindings.describe(GdlInputBindings.event_to_dict(event))]
	else:
		_status.text = "This input cannot be used for '%s'." % action
	_rebuild_content()


func _cancel_capture() -> void:
	_status.text = "Rebinding cancelled."
	capture_action = ""
	_rebuild_content()


# ------------------------------------------------------------------ actions
## Changes one setting and applies it to the engine right away.
func set_option(key: String, value: Variant) -> void:
	if settings == null:
		return
	if settings.set_value(key, value):
		_dirty_options = true
		settings.apply()
		_status.text = "'%s' changed. Press Apply to keep it." % key


## Saves settings and bindings to disk and keeps the menu open.
func apply_and_save() -> void:
	if settings == null:
		return
	settings.save_settings()
	if bindings != null:
		bindings.save(settings.config_path)
	_dirty_options = false
	_dirty_bindings = false
	capture_action = ""
	_status.text = "Saved."
	applied.emit()


## Resets settings and bindings to defaults and applies them.
func reset_defaults() -> void:
	if settings == null:
		return
	settings.reset_to_defaults(true)
	if bindings != null:
		bindings.reset_all()
	_dirty_options = true
	_dirty_bindings = true
	capture_action = ""
	_status.text = "Defaults restored. Press Apply to keep them."
	_rebuild_content()


## Closes the menu. Unsaved changes are discarded (values on disk are reloaded).
func back_without_saving() -> void:
	if settings != null:
		settings.load_settings()
		settings.apply()
		if bindings != null:
			bindings.load_from(settings.config_path)
	_dirty_options = false
	_dirty_bindings = false
	capture_action = ""
	_status.text = ""
	visible = false
	closed.emit()


func _change(key: String, value: Variant) -> void:
	set_option(key, value)


func _on_resolution_chosen(index: int) -> void:
	set_option("window_size", GdlGameSettings.RESOLUTIONS[index])
	_status.text = "Window size changed. Press Apply to keep it."


# ------------------------------------------------------------------ widgets
func _add_section(text: String) -> void:
	_content.add_child(GdlUiTheme.label(text, 22, GdlUiTheme.ACCENT))


func _add_row(label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_content.add_child(row)
	var name_label := GdlUiTheme.label(label_text, 18)
	name_label.custom_minimum_size = Vector2(280, 0)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)


func _add_check(label_text: String, key: String) -> void:
	var check := CheckButton.new()
	check.text = "On" if bool(settings.get_value(key)) else "Off"
	check.button_pressed = bool(settings.get_value(key))
	check.toggled.connect(func(on: bool) -> void:
		check.text = "On" if on else "Off"
		_change(key, on))
	_add_row(label_text, check)


func _add_slider(label_text: String, key: String, min_value: float, max_value: float, step: float, value_format: String) -> void:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 12)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = float(settings.get_value(key))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value_label := GdlUiTheme.label(_format_value(slider.value, max_value, value_format), 16, GdlUiTheme.MUTED)
	value_label.custom_minimum_size = Vector2(70, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(value: float) -> void:
		value_label.text = _format_value(value, max_value, value_format)
		_change(key, value))
	holder.add_child(slider)
	holder.add_child(value_label)
	_add_row(label_text, holder)


func _add_option(label_text: String, items: Array[String], selected: int, on_selected: Callable) -> void:
	var option := OptionButton.new()
	for item in items:
		option.add_item(item)
	option.selected = clampi(selected, 0, maxi(items.size() - 1, 0))
	option.item_selected.connect(on_selected)
	_add_row(label_text, option)


func _format_value(value: float, max_value: float, value_format: String) -> String:
	if value_format == "percent":
		return "%d %%" % roundi(value / max_value * 100.0)
	if value_format == "scale":
		return "%d %%" % roundi(value * 100.0)
	return value_format % value


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not capture_action.is_empty():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		back_without_saving()
