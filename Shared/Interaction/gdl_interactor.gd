class_name GdlInteractor
extends Node3D
## Interaction probe for first-person play.
##
## New shared system inspired by Cogito's interaction raycast / shapecast. Each
## physics frame it casts a short ray from the camera along the aim direction
## (plus a few slightly spread rays to be forgiving) and selects the nearest
## node in group "gdl_interactable" with a can_interact() method.
## GdlPlayer creates one (interactor property) and calls try_interact() when the
## "gdl_use" action is pressed.
##
##   var interactor := GdlInteractor.new()
##   interactor.setup(player, player.camera_controller)
##   interactor.target_changed.connect(func(t): prompt.text = ...)
##   interactor.try_interact()

signal target_changed(target: Node3D)
signal interacted(target: Node3D)
signal hint(text: String)

@export var reach: float = 2.8
@export var active: bool = true
## Angle in degrees between the extra forgiving rays.
@export var spread_deg: float = 4.0

var interactor: Node3D = null
var camera_controller: GdlCameraController = null
var current: Node3D = null
var last_target_name: String = ""


func setup(p_interactor: Node3D, p_camera: GdlCameraController = null) -> void:
	interactor = p_interactor
	camera_controller = p_camera


func _physics_process(_dt: float) -> void:
	if not active:
		return
	scan()


## Updates current target. Returns the selected interactable or null.
func scan() -> Node3D:
	var target := find_target()
	if target != current:
		current = target
		last_target_name = str(target.name) if target != null else ""
		target_changed.emit(current)
	return current


func get_prompt() -> String:
	if current != null and is_instance_valid(current) and current.has_method("gdl_get_prompt"):
		return current.gdl_get_prompt()
	return ""


## Uses the current target. Returns true if an interaction happened.
func try_interact() -> bool:
	if not active or current == null or not is_instance_valid(current):
		return false
	if current.has_method("can_interact") and not current.can_interact():
		return false
	if not current.has_method("gdl_interact"):
		return false
	var accepted: bool = bool(current.call("gdl_interact", interactor))
	if accepted:
		interacted.emit(current)
	return accepted


## Debug / test helper: interact with a given target directly (ignores the aim).
func try_interact_with(target: Node3D) -> bool:
	if target == null or not is_instance_valid(target) or not target.has_method("gdl_interact"):
		return false
	if target.has_method("can_interact") and not target.can_interact():
		return false
	var accepted: bool = bool(target.call("gdl_interact", interactor))
	if accepted:
		interacted.emit(target)
	return accepted


func get_origin() -> Vector3:
	if camera_controller != null and is_instance_valid(camera_controller):
		return camera_controller.get_camera_position()
	return global_position


func get_direction() -> Vector3:
	if camera_controller != null and is_instance_valid(camera_controller):
		return camera_controller.get_aim_dir()
	return -global_transform.basis.z.normalized()


func find_target() -> Node3D:
	if not is_inside_tree():
		return null
	var origin: Vector3 = get_origin()
	var dir: Vector3 = get_direction().normalized()
	var world: World3D = get_world_3d()
	if world == null:
		return null
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var exclude: Array[RID] = []
	if interactor != null and interactor.has_method("get_feet_position"):
		var body = interactor.get("body")
		if body is CollisionObject3D:
			exclude.append((body as CollisionObject3D).get_rid())
	# Small forgiving fan: centre ray first, then up/down/left/right rays.
	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0),
	]
	var best: Node3D = null
	var best_dist: float = INF
	for offset in offsets:
		var d: Vector3 = dir
		if offset != Vector3.ZERO:
			var right := dir.cross(Vector3.UP)
			if right.length_squared() < 1e-6:
				right = Vector3.RIGHT
			right = right.normalized()
			var up: Vector3 = right.cross(dir).normalized()
			d = (dir + (right * offset.x + up * offset.y) * tan(deg_to_rad(spread_deg))).normalized()
		var query := PhysicsRayQueryParameters3D.create(origin, origin + d * reach, GdlPhysics.MASK_WORLD, exclude)
		query.collide_with_areas = true
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var node: Node3D = _interactable_from(hit.get("collider"))
		if node == null or not node.has_method("gdl_interact"):
			continue
		if node.has_method("can_interact") and not node.can_interact():
			continue
		var cpos: Variant = hit.get("position", origin)
		var dist: float = origin.distance_to(cpos)
		if dist < best_dist:
			best_dist = dist
			best = node
		if offset == Vector3.ZERO and best != null:
			break              # centre ray hit a valid target
	return best


func _interactable_from(collider: Variant) -> Node3D:
	var node: Node = collider as Node
	var depth: int = 0
	while node != null and depth < 4:
		if node is Node3D and node.is_in_group("gdl_interactable"):
			return node as Node3D
		node = node.get_parent()
		depth += 1
	return null
