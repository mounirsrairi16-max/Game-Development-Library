class_name GdlInputBindings
extends RefCounted
## Rebinding of game actions (keyboard, mouse, gamepad), saved in a ConfigFile.
##
## New shared system inspired by Cogito's InputHelper based rebind screen.
## Only the actions listed in DEFAULT_BINDINGS are managed; built-in ui_* actions
## and all existing InputMap actions are left untouched.

const SECTION := "key_bindings"
const KEY := "bindings"
const DEFAULT_PATH := GdlGameSettings.CONFIG_PATH

## action -> Array of event dictionaries. Device kinds: "key", "mouse", "joy_button", "joy_axis".
const DEFAULT_BINDINGS := {
	"move_forward": [{"device": "key", "keycode": KEY_W}, {"device": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0}],
	"move_back": [{"device": "key", "keycode": KEY_S}, {"device": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0}],
	"move_left": [{"device": "key", "keycode": KEY_A}, {"device": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0}],
	"move_right": [{"device": "key", "keycode": KEY_D}, {"device": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0}],
	"jump": [{"device": "key", "keycode": KEY_SPACE}, {"device": "joy_button", "button": JOY_BUTTON_A}],
	"crouch": [{"device": "key", "keycode": KEY_CTRL}, {"device": "joy_button", "button": JOY_BUTTON_B}],
	"sprint": [{"device": "key", "keycode": KEY_SHIFT}, {"device": "joy_button", "button": JOY_BUTTON_LEFT_STICK}],
	"use": [{"device": "key", "keycode": KEY_E}, {"device": "joy_button", "button": JOY_BUTTON_X}],
	"fire": [{"device": "mouse", "button": MOUSE_BUTTON_LEFT}, {"device": "joy_axis", "axis": JOY_AXIS_TRIGGER_RIGHT, "value": 1.0}],
	"aim": [{"device": "mouse", "button": MOUSE_BUTTON_RIGHT}, {"device": "joy_axis", "axis": JOY_AXIS_TRIGGER_LEFT, "value": 1.0}],
	"reload": [{"device": "key", "keycode": KEY_R}, {"device": "joy_button", "button": JOY_BUTTON_Y}],
	"inventory": [{"device": "key", "keycode": KEY_TAB}, {"device": "joy_button", "button": JOY_BUTTON_BACK}],
	"pause": [{"device": "key", "keycode": KEY_ESCAPE}, {"device": "joy_button", "button": JOY_BUTTON_START}],
	"quick_save": [{"device": "key", "keycode": KEY_F5}],
	"quick_load": [{"device": "key", "keycode": KEY_F9}],
}

var _bindings: Dictionary = {}


func _init() -> void:
	_bindings = default_bindings()


static func default_bindings() -> Dictionary:
	return DEFAULT_BINDINGS.duplicate(true)


static func action_names() -> Array:
	return DEFAULT_BINDINGS.keys()


func has_action(action: String) -> bool:
	return _bindings.has(action)


## Current events of one action, as event dictionaries.
func events_of(action: String) -> Array:
	return _bindings.get(action, []).duplicate(true)


## Builds an InputEvent from an event dictionary. Returns null for unknown data.
static func dict_to_event(data: Dictionary) -> InputEvent:
	match str(data.get("device", "")):
		"key":
			var ev := InputEventKey.new()
			ev.physical_keycode = int(data.get("keycode", 0)) as Key
			if ev.physical_keycode == KEY_NONE:
				return null
			return ev
		"mouse":
			var ev := InputEventMouseButton.new()
			ev.button_index = int(data.get("button", 0)) as MouseButton
			if ev.button_index == MOUSE_BUTTON_NONE:
				return null
			return ev
		"joy_button":
			var ev := InputEventJoypadButton.new()
			ev.button_index = int(data.get("button", -1)) as JoyButton
			if ev.button_index < 0:
				return null
			return ev
		"joy_axis":
			var ev := InputEventJoypadMotion.new()
			ev.axis = int(data.get("axis", -1)) as JoyAxis
			ev.axis_value = float(data.get("value", 1.0))
			if ev.axis < 0:
				return null
			return ev
	return null


## Converts an InputEvent into an event dictionary. Returns {} for unsupported events.
static func event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key := event as InputEventKey
		var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		if code == KEY_NONE:
			return {}
		return {"device": "key", "keycode": code}
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return {"device": "mouse", "button": int(mouse.button_index)}
	if event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		return {"device": "joy_button", "button": int(button.button_index)}
	if event is InputEventJoypadMotion:
		var axis := event as InputEventJoypadMotion
		if absf(axis.axis_value) < 0.5:
			return {}
		return {"device": "joy_axis", "axis": int(axis.axis), "value": signf(axis.axis_value)}
	return {}


## Human readable text for an event dictionary ("W", "Mouse 1", "Joy 0", "Axis 5 +").
static func describe(data: Dictionary) -> String:
	match str(data.get("device", "")):
		"key":
			return OS.get_keycode_string(int(data.get("keycode", 0)) as Key)
		"mouse":
			return "Mouse %d" % int(data.get("button", 0))
		"joy_button":
			return "Joy %d" % int(data.get("button", 0))
		"joy_axis":
			var axis_names: Array[String] = ["LX", "LY", "RX", "RY", "LT", "RT"]
			var axis_index: int = int(data.get("axis", 0))
			var axis_name: String = axis_names[axis_index] if axis_index < axis_names.size() else "Axis %d" % axis_index
			return "%s%s" % [axis_name, "+" if float(data.get("value", 1.0)) > 0.0 else "-"]
	return "?"


## All events of an action as one text line ("W / LY-").
func binding_text(action: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for data in events_of(action):
		parts.append(describe(data))
	return " / ".join(parts)


## Pushes the current bindings into the engine InputMap.
func apply() -> void:
	for action in _bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		InputMap.action_erase_events(action)
		for data in _bindings[action]:
			var ev: InputEvent = dict_to_event(data)
			if ev != null:
				InputMap.action_add_event(action, ev)


## Resets every managed action to its default bindings and applies them.
func reset_all() -> void:
	_bindings = default_bindings()
	apply()


## Resets one action to its default bindings and applies them.
func reset_action(action: String) -> bool:
	if not DEFAULT_BINDINGS.has(action):
		return false
	_bindings[action] = DEFAULT_BINDINGS[action].duplicate(true)
	apply()
	return true


## Replaces the binding of one action with the given event.
## Other events of the same device group (keyboard+mouse or gamepad) are removed,
## so an action keeps one keyboard/mouse binding and one gamepad binding.
## With remove_conflicts the same event is removed from every other action.
func rebind(action: String, event: InputEvent, remove_conflicts: bool = true) -> bool:
	if not _bindings.has(action):
		push_error("GdlInputBindings: unknown action '%s'" % action)
		return false
	var data: Dictionary = event_to_dict(event)
	if data.is_empty():
		return false
	var group: String = "pad" if str(data["device"]).begins_with("joy") else "kbm"
	var kept: Array = []
	for existing in _bindings[action]:
		if _group_of(existing) != group:
			kept.append(existing)
	kept.append(data)
	_bindings[action] = kept
	if remove_conflicts:
		for other in _bindings:
			if other == action:
				continue
			var filtered: Array = []
			for existing in _bindings[other]:
				if existing != data:
					filtered.append(existing)
			_bindings[other] = filtered
	apply()
	return true


## Serializes all bindings to a JSON string.
func serialize() -> String:
	return JSON.stringify(_bindings)


## Reads bindings from a JSON string. Unknown actions and bad events are ignored.
## Returns false if the text is not valid binding JSON (current bindings are kept).
func deserialize(json_text: String) -> bool:
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var result: Dictionary = default_bindings()
	for action in DEFAULT_BINDINGS:
		if not parsed.has(action):
			continue
		var list: Array = []
		for raw in parsed[action]:
			if typeof(raw) != TYPE_DICTIONARY or dict_to_event(raw) == null:
				continue
			var device: String = str(raw.get("device", ""))
			match device:
				"key":
					list.append({"device": "key", "keycode": int(raw.get("keycode", 0))})
				"mouse":
					list.append({"device": "mouse", "button": int(raw.get("button", 0))})
				"joy_button":
					list.append({"device": "joy_button", "button": int(raw.get("button", 0))})
				"joy_axis":
					list.append({"device": "joy_axis", "axis": int(raw.get("axis", 0)), "value": float(raw.get("value", 1.0))})
		if not list.is_empty():
			result[action] = list
	_bindings = result
	apply()
	return true


## Saves bindings into a ConfigFile at path. Other sections in that file are kept.
func save(path: String = DEFAULT_PATH) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(path)  # missing file is fine, keeps an empty config
	cfg.set_value(SECTION, KEY, serialize())
	return cfg.save(path) == OK


## Loads bindings from a ConfigFile at path. Falls back to defaults if nothing is stored.
## Returns true if stored bindings were loaded.
func load_from(path: String = DEFAULT_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section_key(SECTION, KEY):
		reset_all()
		return false
	var ok: bool = deserialize(str(cfg.get_value(SECTION, KEY, "")))
	if not ok:
		reset_all()
	return ok


func _group_of(data: Dictionary) -> String:
	return "pad" if str(data.get("device", "")).begins_with("joy") else "kbm"
