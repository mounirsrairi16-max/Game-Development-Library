class_name GdlElevator
extends GdlInteractable
## Moving platform / elevator with floor stops that carries the bodies on it.
##
## New shared system inspired by Cogito's moving-platform and elevator content,
## written for GDL. The node origin is the centre of the platform at floor 0.
## Add a mesh and a StaticBody3D (box) collision under this node. Riders are
## found with an Area3D created in _ready (rider_zone_size) and moved with the
## platform every physics frame (GdlPlayerMovement uses move_and_collide, so it
## does not inherit platform motion by itself).
##
##   var lift := GdlElevator.new()
##   lift.floors = [Vector3(0, 0, 0), Vector3(0, 3.0, 0), Vector3(0, 6.0, 0)]
##   lift.rider_zone_size = Vector3(2.4, 2.2, 2.4)
##   add_child(lift)
##   lift.call_floor(2)
##
## Interacting cycles to the next floor. When auto_return is true the lift waits
## dwell_time seconds and returns to home_floor.
## Signals: started_moving(target_index), floor_reached(index).

signal started_moving(target_index: int)
signal floor_reached(index: int)

## Local offsets of the stops, relative to the position at _ready().
@export var floors: Array[Vector3] = [Vector3.ZERO, Vector3(0, 3.0, 0)]
@export var move_speed: float = 2.5
@export var dwell_time: float = 0.8
@export var auto_return: bool = false
@export var home_floor: int = 0
## Riding zone (Area3D) size and height above the origin.
@export var rider_zone_size: Vector3 = Vector3(2.0, 2.2, 2.0)
@export var rider_zone_offset: Vector3 = Vector3(0.0, 1.0, 0.0)
## Prompt text; %s is replaced with the next floor number (1-based).
@export var use_prompt: String = "Elevator to floor %d"

var current_floor: int = 0
var target_floor: int = 0
var moving: bool = false
var riders: Array = []
var rider_area: Area3D
var _base_position: Vector3
var _ready_done: bool = false
var _dwell_left: float = 0.0
var _returning: bool = false
var _last_global_y: float = 0.0


func _ready() -> void:
	_base_position = position
	_last_global_y = global_position.y
	rider_area = Area3D.new()
	rider_area.name = "RiderZone"
	rider_area.monitoring = true
	rider_area.monitorable = false
	rider_area.collision_layer = 0
	rider_area.collision_mask = GdlPhysics.MASK_SOLID
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = rider_zone_size
	shape.shape = box
	rider_area.add_child(shape)
	rider_area.position = rider_zone_offset
	add_child(rider_area)
	rider_area.body_entered.connect(_on_rider_entered)
	rider_area.body_exited.connect(_on_rider_exited)
	_ready_done = true
	_snap_to_floor(current_floor)


func _get_prompt() -> String:
	if floors.size() <= 1:
		return "Elevator"
	var next: int = (target_floor + 1) % floors.size()
	return use_prompt % (next + 1)


func _interact(_interactor: Node) -> bool:
	if floors.size() <= 1:
		return false
	var next: int = (current_floor + 1) % floors.size()
	if moving:
		next = (target_floor + 1) % floors.size()
	return call_floor(next)


## Send the lift to a floor (0-based). Returns false for an invalid floor,
## the current floor or when already moving there.
func call_floor(index: int) -> bool:
	if index < 0 or index >= floors.size():
		return false
	if moving and target_floor == index:
		return false
	if not moving and index == current_floor:
		return false
	_returning = false
	target_floor = index
	moving = true
	_dwell_left = 0.0
	started_moving.emit(target_floor)
	notify_prompt()
	return true


func _tick(dt: float) -> void:
	if not _ready_done:
		return
	if moving:
		_move_toward_floor(dt)
	elif _dwell_left > 0.0:
		_dwell_left -= dt
		if _dwell_left <= 0.0 and auto_return and current_floor != home_floor:
			_returning = true
			target_floor = home_floor
			moving = true
			started_moving.emit(target_floor)
			notify_prompt()


func _move_toward_floor(dt: float) -> void:
	var target_pos: Vector3 = _base_position + floors[target_floor]
	var before: Vector3 = position
	var step: Vector3 = target_pos - before
	var dist: float = step.length()
	var max_step: float = move_speed * dt
	if dist <= max_step or dist < 1e-5:
		position = target_pos
		_finish_move()
	else:
		position = before + step / dist * max_step
	# Carry the riders by the movement of the platform this frame.
	var delta := position - before
	if delta.length_squared() > 1e-10:
		for rider in riders:
			if is_instance_valid(rider) and rider is Node3D:
				(rider as Node3D).global_position += delta
	_last_global_y = global_position.y


func _finish_move() -> void:
	moving = false
	current_floor = target_floor
	floor_reached.emit(current_floor)
	notify_prompt()
	if auto_return and not _returning and current_floor != home_floor:
		_dwell_left = dwell_time
	elif _returning:
		_returning = false


func _snap_to_floor(index: int) -> void:
	current_floor = clampi(index, 0, maxi(0, floors.size() - 1))
	target_floor = current_floor
	position = _base_position + (floors[current_floor] if not floors.is_empty() else Vector3.ZERO)
	_last_global_y = global_position.y


func _on_rider_entered(body: Node) -> void:
	if body == null or riders.has(body):
		return
	if body is CharacterBody3D:
		riders.append(body)


func _on_rider_exited(body: Node) -> void:
	riders.erase(body)


func _capture_state() -> Dictionary:
	return {"floor": current_floor}


func _restore_state(data: Dictionary) -> void:
	if not _ready_done:
		_base_position = position
	current_floor = int(data.get("floor", current_floor))
	moving = false
	_dwell_left = 0.0
	_snap_to_floor(current_floor)
	notify_prompt()
