class_name GdlNetMovement
extends RefCounted
## Client-side prediction + server reconciliation for GdlPlayerMovement.
##
## Reimplementation in GDScript of the Quake3/Xonotic client prediction model
## (SV_ClientThink / CL_PredictMovement in DarkPlaces): the client applies each input
## command immediately, remembers it until the server acknowledges it, and when a
## server snapshot differs from the prediction it resets to the snapshot and replays
## every still-unacknowledged command (deterministic movement => identical result).
##
## Wire format: plain Dictionaries (JSON friendly), so it works with ENet, WebSocket
## or Steam transports without changes.
##   cmd:      {seq:int, dt:float, wish:Vector3 (world, horizontal), jump:bool, crouch:bool, yaw:float, pitch:float}
##   snapshot: {seq:int, pos:Vector3, vel:Vector3, on_ground:bool, crouched:bool, yaw:float}

const DEFAULT_TOLERANCE := 0.08   # metres

var pending: Array = []           # unacknowledged commands
var next_seq: int = 1
var last_ack_seq: int = 0
var predicted_pos: Vector3 = Vector3.ZERO
var last_error: float = 0.0
var reconciliations: int = 0
var reruns: int = 0
var tolerance: float = DEFAULT_TOLERANCE


## Build an input command from the current local state.
func make_command(dt: float, wish: Vector3, jump: bool, crouch: bool, yaw: float, pitch: float) -> Dictionary:
	var cmd := {"seq": next_seq, "dt": dt, "wish": wish, "jump": jump, "crouch": crouch, "yaw": yaw, "pitch": pitch}
	next_seq += 1
	return cmd


## Apply one command to a movement body (shared by client prediction and the server).
static func apply_command(body: GdlPlayerMovement, cmd: Dictionary) -> void:
	var yaw: float = float(cmd.get("yaw", 0.0))
	body.set_forward_hint(Vector3(-sin(yaw), 0.0, -cos(yaw)))
	body.set_move_input(cmd.get("wish", Vector3.ZERO), bool(cmd.get("jump", false)), bool(cmd.get("crouch", false)))
	body.step(float(cmd.get("dt", 1.0 / 60.0)))


## Server side: apply the command and return the authoritative snapshot.
static func server_step(body: GdlPlayerMovement, cmd: Dictionary) -> Dictionary:
	apply_command(body, cmd)
	return make_snapshot(cmd.get("seq", 0), body)


static func make_snapshot(seq: int, body: GdlPlayerMovement) -> Dictionary:
	return {
		"seq": seq,
		"pos": body.global_position,
		"vel": body.velocity,
		"on_ground": body.on_ground,
		"crouched": body.crouched,
	}


## Client side: predict one command locally and keep it until acknowledged.
func predict(body: GdlPlayerMovement, cmd: Dictionary) -> void:
	apply_command(body, cmd)
	pending.append(cmd)
	predicted_pos = body.global_position


## Client side: compare the authoritative snapshot with the prediction.  Returns true
## if a correction (reset + replay) happened.
func reconcile(body: GdlPlayerMovement, snapshot: Dictionary) -> bool:
	var ack: int = int(snapshot.get("seq", 0))
	last_ack_seq = maxi(last_ack_seq, ack)
	# drop acknowledged commands
	while not pending.is_empty() and int(pending[0].get("seq", 0)) <= ack:
		pending.pop_front()
	var auth_pos: Vector3 = snapshot.get("pos", body.global_position)
	last_error = auth_pos.distance_to(body.global_position)
	if last_error <= tolerance:
		return false
	reconciliations += 1
	var yaw: float = float(snapshot.get("yaw", 0.0))
	body.teleport(auth_pos, snapshot.get("vel", Vector3.ZERO), bool(snapshot.get("on_ground", true)))
	body.crouched = bool(snapshot.get("crouched", false))
	for cmd in pending:
		apply_command(body, cmd)
		reruns += 1
	predicted_pos = body.global_position
	return true
