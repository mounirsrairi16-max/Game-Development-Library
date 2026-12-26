class_name GdlLadder
extends Area3D
## Ladder zone for GdlPlayerMovement.
##
## New shared movement component inspired by Cogito's Ladder area. Place the
## Area3D on the ladder face; its local +Z axis must point AWAY from the wall
## (toward the climber). When a body with enter_ladder() (GdlPlayerMovement)
## enters the zone, the body switches to ladder climbing; when it leaves the
## zone it gets its normal movement back.
##
## The body climbs while the player pushes toward the ladder (-Z of this area):
## forward = up, back = down, left/right = sideways, jump = jump off.

@export var out_direction: Vector3 = Vector3(0.0, 0.0, 1.0)
## Multiplies the body's ladder speed for this ladder (fast ladders, etc).
@export var speed_scale: float = 1.0

var _riders: Array = []
var entered_count: int = 0
var exited_count: int = 0


func _ready() -> void:
	monitoring = true
	monitorable = false
	collision_mask |= GdlPhysics.LAYER_PLAYER
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)


## World-space horizontal direction pointing away from the ladder wall.
func get_out_direction() -> Vector3:
	var dir: Vector3 = global_transform.basis * out_direction
	dir.y = 0.0
	if dir.length_squared() < 1e-8:
		dir = global_transform.basis.z
		dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 1e-8 else Vector3.BACK


func _on_body_entered(body: Node) -> void:
	if body == null or not body.has_method("enter_ladder"):
		return
	if _riders.has(body):
		return
	_riders.append(body)
	body.enter_ladder(get_out_direction())
	if body.has_method("set_ladder_speed"):
		body.set_ladder_speed(speed_scale)
	entered_count += 1


func _on_body_exited(body: Node) -> void:
	_riders.erase(body)
	if body == null or not is_instance_valid(body):
		return
	if body.has_method("exit_ladder"):
		body.exit_ladder()
	if body.has_method("set_ladder_speed"):
		body.set_ladder_speed(1.0)
	exited_count += 1
