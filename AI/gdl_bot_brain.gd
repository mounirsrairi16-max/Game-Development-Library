class_name GdlBotBrain
extends Node
## Bot AI for a GdlPlayer (reimplementation of Xonotic's bot_default logic:
## aim.qc bot_aim, bot.qc target selection, scripting.qc wander/fight behaviours,
## waypoints.qc navigation).
##
## Behaviour (state machine):
##   ROAM    - walk along random waypoints; look forward
##   CHASE   - follow waypoint path toward the last seen enemy
##   ATTACK  - strafe sideways, keep a preferred distance, aim with lead + error, fire
##   RETREAT - low health: run to the farthest waypoint while still shooting back
##
## The brain only writes two things: the camera look angles and the movement input
## of its GdlPlayer - exactly the same interface a human uses.

signal state_changed(state: int)
signal target_changed(target: GdlCombatant)

enum State { IDLE, ROAM, CHASE, ATTACK, RETREAT, INVESTIGATE }

@export var sight_range: float = 50.0
@export var attack_range: float = 32.0
@export var preferred_distance: float = 9.0
@export var aim_error_deg: float = 3.0
@export var aim_turn_speed_deg: float = 360.0
@export var reaction_time: float = 0.3
@export var strafe_interval: float = 0.55
@export var strafe_speed_fraction: float = 0.85
@export var chase_speed_fraction: float = 1.0
@export var jump_chance_per_second: float = 0.35
@export var retreat_health: float = 30.0
@export var repath_interval: float = 0.5
@export var use_secondary: bool = true
## Noise perception (Cogito NPC hearing). 0 = off (default, old behaviour).
@export var hearing_range: float = 0.0
## Seconds spent walking to and looking around a heard noise.
@export var investigate_time: float = 3.0
## Radius around the noise when the bot stops and looks around.
@export var investigate_radius: float = 2.5
## Horizontal field of view for sight. 360 = all around (default).
@export var sight_fov_deg: float = 360.0

var player: GdlPlayer = null
var graph: GdlWaypointGraph = null
var active: bool = true
var state: int = State.ROAM
var target: GdlCombatant = null
var last_seen_pos: Vector3 = Vector3.ZERO
var current_path: PackedVector3Array = PackedVector3Array()
var path_index: int = 0
var rng := RandomNumberGenerator.new()

var _reaction: float = 0.0
var _strafe_timer: float = 0.0
var _strafe_sign: float = 1.0
var _repath_timer: float = 0.0
var _aim_err := Vector2.ZERO
var _aim_err_goal := Vector2.ZERO
var _err_timer: float = 0.0
var _waypoint_target: int = -1
var _facing_yaw: float = 0.0
var _facing_pitch: float = 0.0
var _jump_cool: float = 0.0
var _los: bool = false
var shots_fired: int = 0
var path_replans: int = 0
## Last heard noise and remaining investigate time.
var last_heard_pos: Vector3 = Vector3.ZERO
var investigate_timer: float = 0.0
var noises_heard: int = 0


func _ready() -> void:
	rng.randomize()


func setup(p_player: GdlPlayer, p_graph: GdlWaypointGraph) -> void:
	player = p_player
	graph = p_graph
	if player != null and player.camera_controller != null:
		_facing_yaw = player.camera_controller.yaw
		_facing_pitch = player.camera_controller.pitch
	if graph != null and graph.points.size() > 0:
		_waypoint_target = rng.randi_range(0, graph.points.size() - 1)


func _physics_process(dt: float) -> void:
	if active:
		update(dt)


## Report a noise (gunshot, footstep, alarm) at a world position. The bot hears
## it when hearing_range > 0, radius is large enough and the bot has no target.
## Returns true when the bot starts investigating.
func hear_noise(pos: Vector3, radius: float = 20.0) -> bool:
	if player == null or hearing_range <= 0.0 or radius <= 0.0:
		return false
	var d: float = player.get_feet_position().distance_to(pos)
	if d > minf(hearing_range, radius):
		return false
	last_heard_pos = pos
	investigate_timer = investigate_time
	noises_heard += 1
	return true


## Advance the brain by dt seconds.  Call from _physics_process (or directly in tests).
func update(dt: float) -> void:
	if player == null or player.body == null or player.combatant == null or not is_instance_valid(player.combatant):
		return
	if not player.combatant.alive:
		player.set_move_input(Vector3.ZERO, false, false)
		return
	_reaction = maxf(0.0, _reaction - dt)
	_strafe_timer -= dt
	_repath_timer -= dt
	_err_timer -= dt
	_jump_cool = maxf(0.0, _jump_cool - dt)
	if investigate_timer > 0.0:
		investigate_timer = maxf(0.0, investigate_timer - dt)
	var pos := player.get_feet_position()
	var eye := player.get_eye_position()
	var my_team := player.combatant.team
	# --- senses ---------------------------------------------------------------
	var new_target := _find_target(eye, my_team)
	if new_target != target:
		target = new_target
		_reaction = reaction_time
		target_changed.emit(target)
	_los = false
	if target != null and is_instance_valid(target) and target.alive:
		var tpos: Vector3 = _target_position(target)
		_los = _has_los(eye, tpos + Vector3(0.0, 0.9, 0.0))
		if _los:
			last_seen_pos = tpos
	# --- state selection ---------------------------------------------------------
	var dist: float = 9999.0
	if target != null and is_instance_valid(target):
		dist = pos.distance_to(_target_position(target))
	var want_state := state
	if target == null or not is_instance_valid(target) or not target.alive:
		want_state = State.INVESTIGATE if (hearing_range > 0.0 and investigate_timer > 0.0) else State.ROAM
	elif player.combatant.health < retreat_health and dist < preferred_distance * 2.5:
		want_state = State.RETREAT
	elif _los and dist <= attack_range:
		want_state = State.ATTACK
	else:
		want_state = State.CHASE
	if want_state != state:
		state = want_state
		state_changed.emit(state)
	# --- movement ----------------------------------------------------------------
	var input_dir := Vector3.ZERO
	var wish_jump := false
	var speed_frac := 1.0
	var look_yaw := _facing_yaw
	var look_pitch := _facing_pitch
	match state:
		State.ROAM:
			input_dir = _follow_waypoints(pos, dt, false)
			speed_frac = strafe_speed_fraction
			if input_dir.length() > 0.1:
				look_yaw = _yaw_to(input_dir)
				look_pitch = 0.0
			elif _repath_timer <= 0.0:
				_repath_timer = 1.0
				look_yaw += rng.randf_range(-0.8, 0.8)
		State.INVESTIGATE:
			var to_noise: Vector3 = last_heard_pos - pos
			to_noise.y = 0.0
			if to_noise.length() > investigate_radius:
				input_dir = _follow_waypoints(last_heard_pos, dt, true)
				if input_dir.length() < 0.05:
					input_dir = to_noise.normalized()
			else:
				input_dir = Vector3.ZERO
				investigate_timer = maxf(0.0, investigate_timer - dt * 0.5)
			speed_frac = strafe_speed_fraction
			if input_dir.length() > 0.1:
				look_yaw = _yaw_to(input_dir)
				look_pitch = 0.0
			else:
				# look around: sweep the view left and right while searching
				look_yaw = _facing_yaw + sin((investigate_time - investigate_timer) * 2.2) * 1.1
				look_pitch = 0.0
		State.CHASE:
			var goal: Vector3 = last_seen_pos if target != null else pos
			if _los and dist < 14.0:
				goal = _target_position(target)
				input_dir = goal - pos
				input_dir.y = 0.0
				if input_dir.length() > 0.01:
					input_dir = input_dir.normalized()
			else:
				input_dir = _follow_waypoints(goal, dt, true)
			speed_frac = chase_speed_fraction
			if target != null:
				var aim := _aim_angles(eye, target)
				look_yaw = aim.x
				look_pitch = aim.y
			elif input_dir.length() > 0.1:
				look_yaw = _yaw_to(input_dir)
		State.ATTACK, State.RETREAT:
			var tpos2 := _target_position(target)
			var to_t := tpos2 - pos
			to_t.y = 0.0
			var tdist := to_t.length()
			var tdir := to_t / tdist if tdist > 0.001 else Vector3.ZERO
			var side := Vector3(-tdir.z, 0.0, tdir.x) * _strafe_sign
			if _strafe_timer <= 0.0:
				_strafe_timer = strafe_interval * rng.randf_range(0.7, 1.3)
				_strafe_sign = -_strafe_sign
				side = Vector3(-tdir.z, 0.0, tdir.x) * _strafe_sign
			if state == State.RETREAT:
				input_dir = (-tdir + side * 0.4).normalized()
			else:
				input_dir = side
				if tdist > preferred_distance * 1.25:
					input_dir += tdir * 0.9
				elif tdist < preferred_distance * 0.55:
					input_dir -= tdir * 0.9
				if _los and input_dir.length() < 0.05:
					input_dir = tdir * 0.3
				input_dir = input_dir.normalized()
			speed_frac = strafe_speed_fraction
			if _jump_cool <= 0.0 and rng.randf() < jump_chance_per_second * dt:
				wish_jump = true
				_jump_cool = 0.8
			var aim2 := _aim_angles(eye, target)
			look_yaw = aim2.x
			look_pitch = aim2.y
	# --- apply look with limited turn speed + error ---------------------------------
	_aim_err_goal.x = rng.randf_range(-1.0, 1.0) if _err_timer <= 0.0 else _aim_err_goal.x
	dependent_sleep(dt)
	look_yaw += deg_to_rad(_aim_err.x)
	look_pitch += deg_to_rad(_aim_err.y)
	var max_turn := deg_to_rad(aim_turn_speed_deg) * dt
	_facing_yaw = _facing_yaw + clampf(wrapf(look_yaw - _facing_yaw, -PI, PI), -max_turn, max_turn)
	_facing_pitch = _facing_pitch + clampf(look_pitch - _facing_pitch, -max_turn, max_turn)
	if player.camera_controller != null:
		player.camera_controller.set_look(_facing_yaw, _facing_pitch)
	if input_dir.length() > 0.05:
		input_dir = input_dir.normalized() * speed_frac
	player.set_move_input(input_dir, wish_jump, false)
	# --- fire ------------------------------------------------------------------------
	if (state == State.ATTACK or state == State.RETREAT or state == State.CHASE) and target != null and is_instance_valid(target) and target.alive and _los and _reaction <= 0.0:
		var aim_dir := Vector3(-sin(_facing_yaw) * cos(_facing_pitch), sin(_facing_pitch), -cos(_facing_yaw) * cos(_facing_pitch))
		var to_t3 := (_target_position(target) + Vector3(0.0, 0.9, 0.0)) - eye
		if to_t3.length() < attack_range * 1.4 and aim_dir.dot(to_t3.normalized()) > 0.985:
			if player.try_fire(false):
				shots_fired += 1


func dependent_sleep(_dt: float) -> void:
	return


func _target_position(c: GdlCombatant) -> Vector3:
	var n: Node3D = c.get_parent() as Node3D
	if n != null and n is GdlPlayer:
		return (n as GdlPlayer).get_feet_position()
	if n != null:
		return n.global_position
	return Vector3.ZERO


func _find_target(eye: Vector3, my_team: int) -> GdlCombatant:
	var best: GdlCombatant = null
	var best_d := sight_range
	var nodes := get_tree().get_nodes_in_group("gdl_fighters") if is_inside_tree() else []
	for n in nodes:
		if n == player:
			continue
		var c: GdlCombatant = GdlCombatant.of(n)
		if c == null or not c.alive or c == player.combatant:
			continue
		if c.team == my_team and c.team != 0:
			continue
		var cpos: Vector3 = _target_position(c) + Vector3(0.0, 0.9, 0.0)
		var d := eye.distance_to(cpos)
		if d > best_d:
			continue
		if sight_fov_deg < 359.0:
			var to_c: Vector3 = cpos - eye
			var fwd := Vector3(-sin(_facing_yaw) * cos(_facing_pitch), sin(_facing_pitch), -cos(_facing_yaw) * cos(_facing_pitch))
			var flat_to := Vector3(to_c.x, 0.0, to_c.z)
			var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
			if flat_to.length_squared() > 1e-6 and flat_fwd.length_squared() > 1e-6:
				var ang: float = rad_to_deg(flat_fwd.normalized().angle_to(flat_to.normalized()))
				if ang > sight_fov_deg * 0.5:
					continue
		# keep the current target unless the new one is clearly closer (avoids flicker)
		if best != null and d > best_d * 1.35:
			continue
		if not _has_los(eye, cpos):
			continue
		best = c
		best_d = d
	return best


func _has_los(from: Vector3, to: Vector3) -> bool:
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return false
	var exclude: Array = []
	if player.body != null:
		exclude.append(player.body.get_rid())
	var hit := GdlPhysics.ray_query(space, from, to, GdlPhysics.MASK_WORLD, exclude)
	return not hit["hit"]


func _aim_angles(eye: Vector3, c: GdlCombatant) -> Vector2:
	var tpos := _target_position(c) + Vector3(0.0, 0.95, 0.0)
	# lead projectiles
	var def := player.weapons.current_def() if player.weapons != null else null
	if def != null:
		var p: Dictionary = def.primary
		var speed: float = float(p.get("speed", 0.0)) if p.has("speed") else 0.0
		if speed > 0.0:
			var d := eye.distance_to(tpos)
			var t := d / speed
			if c.get_parent() is GdlPlayer:
				tpos += (c.get_parent() as GdlPlayer).get_velocity() * t * 0.85
	var to := tpos - eye
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	return Vector2(yaw, pitch)


static func _yaw_to(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func _follow_waypoints(goal: Vector3, _dt: float, use_goal: bool) -> Vector3:
	var pos := player.get_feet_position()
	if graph == null or graph.points.is_empty():
		# no waypoints: walk straight toward the goal
		if use_goal:
			var d := goal - pos
			d.y = 0.0
			return d.normalized() if d.length() > 0.5 else Vector3.ZERO
		return Vector3.ZERO
	if _repath_timer <= 0.0 or current_path.is_empty():
		_repath_timer = repath_interval
		if use_goal:
			current_path = graph.find_path(pos, goal)
		else:
			if _waypoint_target < 0 or _waypoint_target >= graph.points.size() or pos.distance_to(graph.points[_waypoint_target]) < 1.5:
				_waypoint_target = rng.randi_range(0, graph.points.size() - 1)
			current_path = graph.find_path(pos, graph.points[_waypoint_target])
		path_index = 0
		path_replans += 1
	# advance along the path
	while path_index < current_path.size():
		var wp := current_path[path_index]
		wp.y = pos.y
		var to := wp - pos
		to.y = 0.0
		if to.length() < 1.2:
			path_index += 1
			continue
		return to.normalized()
	# path finished
	if use_goal:
		var d2 := goal - pos
		d2.y = 0.0
		return d2.normalized() if d2.length() > 0.5 else Vector3.ZERO
	_waypoint_target = -1
	_repath_timer = 0.0
	return Vector3.ZERO
