class_name GdlInteractPrompt
extends Control
## Small HUD prompt ("[E] Open door") for a GdlInteractor.
##
## New shared UI piece inspired by Cogito's interaction prompt. Add it under a
## CanvasLayer and call bind(); it follows the interactor target and shows the
## key or gamepad button for the "use" action (GdlInputBindings / GdlGamepad).

var interactor: GdlInteractor = null
var gamepad: GdlGamepad = null
var use_action: String = "use"
var _label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = GdlUiTheme.build()
	_label = GdlUiTheme.label("", 20, GdlUiTheme.TEXT)
	_label.name = "PromptLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.offset_left = -260
	_label.offset_right = 260
	_label.offset_top = -150
	_label.offset_bottom = -96
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.07, 0.10, 0.82)
	box.border_color = GdlUiTheme.LINE
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 12
	box.content_margin_right = 12
	_label.add_theme_stylebox_override("normal", box)
	add_child(_label)
	visible = false


func bind(p_interactor: GdlInteractor, p_gamepad: GdlGamepad = null) -> void:
	interactor = p_interactor
	gamepad = p_gamepad
	if interactor != null:
		if not interactor.target_changed.is_connected(_on_target_changed):
			interactor.target_changed.connect(_on_target_changed)
	_refresh()


func _process(_dt: float) -> void:
	if visible:
		var text: String = _build_text()
		if _label.text != text:
			_label.text = text
		if text.is_empty():
			visible = false


func _on_target_changed(_target: Node3D) -> void:
	_refresh()


func _refresh() -> void:
	var text: String = _build_text()
	_label.text = text
	visible = not text.is_empty()


func prompt_text() -> String:
	return _label.text if _label != null else ""


func _build_text() -> String:
	if interactor == null or not is_instance_valid(interactor):
		return ""
	var prompt: String = interactor.get_prompt()
	if prompt.is_empty():
		return ""
	var key_text: String = _button_text()
	if key_text.is_empty():
		return prompt
	return "[%s] %s" % [key_text, prompt]


func _button_text() -> String:
	var on_pad: bool = gamepad != null and gamepad.using_gamepad
	if on_pad:
		var spec: Dictionary = GdlGamepad.PLAYER_ACTIONS.get("gdl_use", {})
		if spec.has("button"):
			return _joy_button_name(int(spec["button"]))
	var bindings := GdlInputBindings.new()
	for ev in bindings.events_of(use_action):
		if str(ev.get("device", "")) == "key":
			var keycode: int = int(ev.get("keycode", KEY_E))
			return OS.get_keycode_string(keycode)
	return "E"


static func _joy_button_name(button: int) -> String:
	match button:
		JOY_BUTTON_A: return "A"
		JOY_BUTTON_B: return "B"
		JOY_BUTTON_X: return "X"
		JOY_BUTTON_Y: return "Y"
		JOY_BUTTON_START: return "Start"
		JOY_BUTTON_BACK: return "Back"
		JOY_BUTTON_LEFT_SHOULDER: return "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "RB"
	return "Pad"
