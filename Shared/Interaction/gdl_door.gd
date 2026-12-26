class_name GdlDoor
extends GdlInteractable
## Door that opens by swinging or sliding. Can be locked with an inventory item
## (a key kind) and can close itself after a delay.
##
## New shared system inspired by Cogito's CogitoDoor (swing / slide animations,
## lock states, auto close, doors synced with a switch), written for GDL.
## The node origin is the hinge (swing) or the centre of the door (slide); add
## the mesh and a StaticBody3D collision under this node.
##
##   var door := GdlDoor.new()
##   door.open_angle_deg = 90.0          # swing
##   door.key_kind = "keycard"           # locked until used with a keycard
##   add_child(door)
##
## Signals: opened, closed, lock_changed(locked), unlock_failed(reason).

signal opened
signal closed
signal lock_changed(locked: bool)
signal unlock_failed(reason: String)

enum DoorMode { SWING, SLIDE }

@export var door_mode: DoorMode = DoorMode.SWING
## Swing angle around the local Y axis (degrees).
@export var open_angle_deg: float = 90.0
## -1 to swing the other way.
@export var swing_sign: float = 1.0
## Slide direction in local space and distance in metres.
@export var slide_axis: Vector3 = Vector3.RIGHT
@export var slide_distance: float = 1.0
## Seconds for a full open or close movement.
@export var open_duration: float = 0.6
@export var is_locked: bool = false
## Item kind needed to unlock. "" = no key, unlocked by lock() / a switch.
@export var key_kind: String = ""
## Consume one key item when the door is unlocked.
@export var consume_key: bool = true
## Close automatically after this many seconds (0 = stays open).
@export var auto_close_time: float = 0.0
@export var open_prompt: String = "Close door"
@export var close_prompt: String = "Open door"
@export var locked_prompt: String = "Locked"

var is_open: bool = false
var progress: float = 0.0
var _target_progress: float = 0.0
var _auto_close_left: float = 0.0
var _closed_transform: Transform3D = Transform3D.IDENTITY
var _ready_done: bool = false


func _ready() -> void:
	_closed_transform = global_transform
	_ready_done = true
	_apply_progress()


func _get_prompt() -> String:
	if is_locked:
		return locked_prompt
	return open_prompt if is_open else close_prompt


func _interact(interactor: Node) -> bool:
	if is_locked:
		if key_kind.is_empty():
			last_feedback = locked_prompt
			unlock_failed.emit("locked")
			return false
		var inv: GdlItemInventory = inventory_of(interactor)
		if inv == null or not inv.has_kind(key_kind):
			last_feedback = "Key required"
			unlock_failed.emit("key_required")
			return false
		if consume_key:
			inv.remove_kind(key_kind, 1)
		unlock()
		last_feedback = "Unlocked"
	if is_open:
		close_door()
	else:
		open_door()
	return true


func unlock() -> void:
	if not is_locked:
		return
	is_locked = false
	lock_changed.emit(false)
	notify_prompt()


func lock() -> void:
	if is_locked:
		return
	if is_open:
		close_door()
	is_locked = true
	lock_changed.emit(true)
	notify_prompt()


func open_door() -> bool:
	if is_locked:
		return false
	if is_open:
		return false
	is_open = true
	_target_progress = 1.0
	_auto_close_left = auto_close_time
	opened.emit()
	notify_prompt()
	return true


func close_door() -> bool:
	if not is_open:
		return false
	is_open = false
	_target_progress = 0.0
	closed.emit()
	notify_prompt()
	return true


## Open or close (locks are checked by _interact, not here).
func set_open(open: bool, instant: bool = false) -> void:
	if open and is_locked:
		return
	is_open = open
	_target_progress = 1.0 if open else 0.0
	if instant:
		progress = _target_progress
		if _ready_done:
			_apply_progress()
	notify_prompt()


func _tick(dt: float) -> void:
	if not _ready_done:
		return
	if is_open and auto_close_time > 0.0:
		_auto_close_left -= dt
		if _auto_close_left <= 0.0:
			close_door()
	if not is_equal_approx(progress, _target_progress):
		var step: float = dt / maxf(0.01, open_duration)
		progress = move_toward(progress, _target_progress, step)
		_apply_progress()


func _apply_progress() -> void:
	var t: float = smoothstep(0.0, 1.0, progress)
	var local := Transform3D.IDENTITY
	if door_mode == DoorMode.SWING:
		local = Transform3D(Basis(Vector3.UP, deg_to_rad(open_angle_deg) * swing_sign * t), Vector3.ZERO)
	else:
		local = Transform3D(Basis.IDENTITY, slide_axis.normalized() * slide_distance * t)
	global_transform = _closed_transform * local


## Re-read the closed transform after the node was moved by game code.
func refresh_closed_transform() -> void:
	_closed_transform = global_transform * (Transform3D(Basis(Vector3.UP, deg_to_rad(open_angle_deg) * swing_sign * progress), Vector3.ZERO).inverse() if door_mode == DoorMode.SWING else Transform3D(Basis.IDENTITY, slide_axis.normalized() * slide_distance * progress).inverse())


func _capture_state() -> Dictionary:
	return {"open": is_open, "locked": is_locked}


func _restore_state(data: Dictionary) -> void:
	is_locked = bool(data.get("locked", is_locked))
	is_open = bool(data.get("open", false)) and not is_locked
	_target_progress = 1.0 if is_open else 0.0
	progress = _target_progress
	if _ready_done:
		_apply_progress()
	notify_prompt()
