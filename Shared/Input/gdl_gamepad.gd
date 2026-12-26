class_name GdlGamepad
extends Node
## Gamepad support for GdlPlayer: right-stick look with dead zone, left-stick
## movement vector, device tracking (keyboard/mouse <-> gamepad) and default
## joypad bindings for the gdl_* player actions.
##
## The bindings themselves stay editable in GdlInputBindings / GdlOptionsMenu
## (gamepad column). This node only adds joypad events to InputMap actions that
## have none, and reads the analog sticks that an action map cannot express
## smoothly.
##
##   var pad := GdlGamepad.new()
##   add_child(pad)
##   pad.apply_player_actions()
##   # per frame:
##   var look: Vector2 = pad.get_look_delta(dt)
##   camera_controller.add_look(look.x, look.y)
##
## Tests can feed stick values with set_axis_override().

signal device_changed(using_gamepad: bool)

const PLAYER_ACTIONS := {
	"gdl_forward": {"axis": JOY_AXIS_LEFT_Y, "value": -1.0},
	"gdl_back": {"axis": JOY_AXIS_LEFT_Y, "value": 1.0},
	"gdl_left": {"axis": JOY_AXIS_LEFT_X, "value": -1.0},
	"gdl_right": {"axis": JOY_AXIS_LEFT_X, "value": 1.0},
	"gdl_jump": {"button": JOY_BUTTON_A},
	"gdl_crouch": {"button": JOY_BUTTON_B},
	"gdl_sprint": {"button": JOY_BUTTON_LEFT_STICK},
	"gdl_use": {"button": JOY_BUTTON_X},
	"gdl_fire": {"axis": JOY_AXIS_TRIGGER_RIGHT, "value": 1.0},
	"gdl_alt_fire": {"axis": JOY_AXIS_TRIGGER_LEFT, "value": 1.0},
	"gdl_next_weapon": {"button": JOY_BUTTON_RIGHT_SHOULDER},
	"gdl_prev_weapon": {"button": JOY_BUTTON_LEFT_SHOULDER},
	"gdl_respawn": {"button": JOY_BUTTON_Y},
	"gdl_pause": {"button": JOY_BUTTON_START},
}

@export var deadzone: float = 0.18
## Look speed in radians per second at full stick deflection.
@export var look_sensitivity: float = 2.6
@export var look_enabled: bool = true
@export var invert_y: bool = false
## Device used when several pads are connected. -1 = first connected pad.
@export var device_id: int = -1

var using_gamepad: bool = false
var _overrides: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed:
			_set_device(true)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) >= deadzone:
			_set_device(true)
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.is_pressed() if event.has_method("is_pressed") else true:
			_set_device(false)


func _set_device(gamepad: bool) -> void:
	if using_gamepad == gamepad:
		return
	using_gamepad = gamepad
	device_changed.emit(using_gamepad)


## Raw axis value (override first, then the connected pad).
func get_axis(axis: JoyAxis) -> float:
	if _overrides.has(axis):
		return float(_overrides[axis])
	var pad: int = _active_pad()
	if pad < 0:
		return 0.0
	return Input.get_joy_axis(pad, axis)


func _active_pad() -> int:
	if device_id >= 0:
		return device_id
	var pads: Array = Input.get_connected_joypads()
	if pads.is_empty():
		# In headless / tests there may be no pad; Input.get_joy_axis(0, ...) stays 0.
		return 0 if not _overrides.is_empty() else -1
	return int(pads[0])


## Test / scripted input: set one stick axis value (range -1..1).
func set_axis_override(axis: JoyAxis, value: float) -> void:
	_overrides[axis] = clampf(value, -1.0, 1.0)


func clear_axis_overrides() -> void:
	_overrides.clear()


static func apply_deadzone(value: float, zone: float) -> float:
	if absf(value) <= zone:
		return 0.0
	var sign_value: float = signf(value)
	return sign_value * clampf((absf(value) - zone) / maxf(0.0001, 1.0 - zone), 0.0, 1.0)


## Left stick movement vector: x = right, y = forward/back (+back, like Input.get_vector).
func get_move_vector() -> Vector2:
	var x: float = apply_deadzone(get_axis(JOY_AXIS_LEFT_X), deadzone)
	var y: float = apply_deadzone(get_axis(JOY_AXIS_LEFT_Y), deadzone)
	return Vector2(x, y)


## Right stick look for this frame: x = yaw delta (radians), y = pitch delta (radians).
func get_look_delta(dt: float) -> Vector2:
	if not look_enabled or dt <= 0.0:
		return Vector2.ZERO
	var x: float = apply_deadzone(get_axis(JOY_AXIS_RIGHT_X), deadzone)
	var y: float = apply_deadzone(get_axis(JOY_AXIS_RIGHT_Y), deadzone)
	if x == 0.0 and y == 0.0:
		return Vector2.ZERO
	var pitch_sign: float = -1.0 if invert_y else 1.0
	return Vector2(-x * look_sensitivity * dt, -y * pitch_sign * look_sensitivity * dt)


## Adds default joypad events to the gdl_* player actions. Existing events are
## kept; actions are created when missing. Returns the number of added events.
func apply_player_actions() -> int:
	var added := 0
	for action in PLAYER_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.25)
		var spec: Dictionary = PLAYER_ACTIONS[action]
		var ev: InputEvent
		if spec.has("button"):
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(spec["button"])
			jb.pressed = true
			ev = jb
		else:
			var jm := InputEventJoypadMotion.new()
			jm.axis = int(spec["axis"])
			jm.axis_value = float(spec["value"])
			ev = jm
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)
			added += 1
	return added


## True when the gdl_* action has a joypad event bound.
static func action_has_gamepad(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false
