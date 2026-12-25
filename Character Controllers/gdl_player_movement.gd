class_name GdlPlayerMovement
extends CharacterBody3D
## Xonotic-style player movement for Godot 4 (CharacterBody3D based).
##
## Implements the Xonotic movement model (not a vanilla Godot FPS controller):
##  * ground friction with the replica-timestep geometric/linear blend
##  * Quake ground acceleration
##  * Xonotic air acceleration (PM_Accelerate: accel_qw, strafe accel, speed limit)
##  * CPM air control (strafe jumping / "bunny hopping" support)
##  * jump with jump-held tracking, crouch (speed * 0.5, hull 1.75 -> 1.25 m)
##  * Quake fly-move with 4 clip planes and 0.96875 m step-up (SV_WalkMove)
##
## The node origin is at the FEET center.  Y is up.  Units are meters.
##
## Typical use:
##   var p := GdlPlayerMovement.new()
##   p.params = GdlMoveParams.xonotic()
##   p.set_move_input(world_wish_dir, jump_pressed, crouch_pressed)
##   add_child(p)                       # _physics_process drives step()
## Tests can call step(dt) directly on a node that is inside the tree.

signal jumped
signal landed(impact_speed: float)
signal footstep

@export var params: GdlMoveParams
## When false, step() ignores the wish input (used by tests / cutscenes).
@export var control_enabled: bool = true
@export var max_substep_dt: float = 0.02
@export var debug_log: bool = false
@export var auto_footsteps: bool = true
@export var footstep_distance: float = 2.2

## Current move input (world space).  wish_dir is a horizontal unit vector scaled by
## the analog stick amount (length 0..1).
var wish_dir: Vector3 = Vector3.ZERO
var wish_jump: bool = false
var wish_crouch: bool = false

var crouched: bool = false
var on_ground: bool = false
var jump_held: bool = false
var air_time: float = 0.0
var _was_on_ground: bool = true
var _footstep_accum: float = 0.0
var _capsule: CapsuleShape3D
var shape_node: CollisionShape3D
## Set by GdlPlayer: latest ground/steep impact speed (m/s).
var last_land_speed: float = 0.0
## Optional links set by GdlPlayer (used to resolve damage owners from a collision).
var combatant: GdlCombatant = null
var owner_player: Node3D = null


func _ready() -> void:
	if params == null:
		params = GdlMoveParams.xonotic()
	collision_layer = GdlPhysics.LAYER_PLAYER
	collision_mask = GdlPhysics.MASK_SOLID
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.0
	_build_shape()
	if not is_on_floor():
		pass
	on_ground = false


func _build_shape() -> void:
	if shape_node == null:
		shape_node = CollisionShape3D.new()
		shape_node.name = "Hull"
		add_child(shape_node)
	if _capsule == null:
		_capsule = CapsuleShape3D.new()
		shape_node.shape = _capsule
	_capsule.radius = params.radius
	_capsule.height = maxf(params.crouch_height if crouched else params.stand_height, params.radius * 2.0)
	# Node origin = feet.  Capsule total height = height, so its center is height/2.
	shape_node.position = Vector3(0.0, (params.crouch_height if crouched else params.stand_height) * 0.5, 0.0)


## Feed the movement input.  wish_world must lie in the horizontal plane; its
## length (0..1) acts as analog speed scale.
func set_move_input(wish_world: Vector3, jump: bool, crouch: bool) -> void:
	if not control_enabled:
		wish_dir = Vector3.ZERO
		wish_jump = false
		wish_crouch = false
		return
	var flat := Vector3(wish_world.x, 0.0, wish_world.z)
	var l := flat.length()
	if l > 1.0:
		flat /= l
		l = 1.0
	wish_dir = flat
	wish_jump = jump
	wish_crouch = crouch


## Eye position (world space) for cameras / shot origin.
func get_eye_position() -> Vector3:
	return global_position + Vector3(0.0, params.eye_height, 0.0)


## Extra velocity change from explosions / knockback.
## Hard teleport (respawn, porto, network reconciliation).  Resets ground state.
func teleport(pos: Vector3, vel: Vector3 = Vector3.ZERO, grounded: bool = true) -> void:
	global_position = pos
	velocity = vel
	on_ground = grounded
	_was_on_ground = grounded
	air_time = 0.0
	jump_held = false


func apply_knockback(v: Vector3) -> void:
	velocity += v
	if v.y > 0.0:
		on_ground = false


func _physics_process(dt: float) -> void:
	if not control_enabled:
		wish_dir = Vector3.ZERO
		wish_jump = false
		wish_crouch = false
	var remaining := dt
	var guard := 0
	while remaining > 0.000001 and guard < 8:
		var d: float = minf(remaining, max_substep_dt)
		step(d)
		remaining -= d
		guard += 1


## Advance the simulation by dt seconds.  Call from _physics_process or directly.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	# --- crouch / uncrouch -------------------------------------------------
	if wish_crouch != crouched:
		if wish_crouch:
			crouched = true
			_build_shape()
		else:
			# only stand up when there is room above
			if not test_move(global_transform, Vector3(0.0, params.stand_height - params.crouch_height, 0.0)):
				crouched = false
				_build_shape()

	var was_on_ground := on_ground
	var wishspeed: float = wish_dir.length() * params.max_speed
	var wishdir := wish_dir.normalized() if wish_dir.length_squared() > 1e-8 else Vector3.ZERO
	if crouched:
		wishspeed *= params.crouch_speed_mod

	# --- jump --------------------------------------------------------------
	var jumped_now := false
	if wish_jump:
		if not jump_held and was_on_ground:
			velocity.y = params.jump_velocity
			on_ground = false
			jump_held = true
			jumped_now = true
			jumped.emit()
	else:
		jump_held = false

	# --- acceleration ------------------------------------------------------
	if was_on_ground and not jumped_now:
		velocity = GdlPhysics.solve_ground_friction(velocity, params.friction, params.stop_speed, dt)
		velocity = GdlPhysics.accelerate(velocity, wishdir, wishspeed, params.accelerate, dt)
		on_ground = true
	else:
		# air movement (Xonotic PM_Accelerate + CPM air control)
		var w0 := wishspeed
		var ws: float = minf(wishspeed, params.max_air_speed)
		if crouched:
			ws *= 0.5
		var airaccel := params.air_accelerate
		var airaccelqw := params.air_accel_qw
		if params.air_stop_accelerate > 0.0:
			var vxy := Vector3(velocity.x, 0.0, velocity.z)
			if vxy.length_squared() > 1e-8:
				var dot := vxy.normalized().dot(wishdir)
				if dot < 0.0:
					if params.air_stop_accelerate_full:
						airaccel = params.air_stop_accelerate
					else:
						airaccel += (airaccel - params.air_stop_accelerate) * dot
		var strafity: float = 0.0
		if wishdir.length_squared() > 0.0:
			# "input.y" sideways component: how much the wish dir is perpendicular to the view
			# forward.  The player script passes a pure world wish dir, so strafity is derived
			# from the analog amount of the input (0 = forward/back, 1 = pure strafe).
			strafity = clampf(1.0 - absf(wish_dir.dot(_forward_hint())), 0.0, 1.0) if _has_forward_hint else 0.0
		if params.max_air_strafe_speed > 0.0:
			ws = minf(ws, lerpf(params.max_air_speed, params.max_air_strafe_speed, strafity))
		if params.air_strafe_accelerate > 0.0:
			airaccel = lerpf(airaccel, params.air_strafe_accelerate, strafity)
		if params.air_strafe_accel_qw != 0.0:
			var base_qw := params.air_strafe_accel_qw if strafity > 0.5 else params.air_accel_qw
			var sgn := 1.0 if base_qw >= 0.0 else -1.0
			airaccelqw = sgn * (1.0 - lerpf(1.0 - absf(params.air_accel_qw), strafity, 1.0 - absf(params.air_strafe_accel_qw)))
		var maxairspd := params.max_air_speed
		var sidefric := (params.air_accel_sideways_friction / maxairspd) if maxairspd > 0.0 else 0.0
		velocity = GdlPhysics.pm_accelerate(velocity, wishdir, ws, w0, airaccel, airaccelqw, params.air_accel_qw_stretchfactor, sidefric, params.air_speed_limit_nonqw, dt)
		if params.air_control > 0.0 and wishdir.length_squared() > 0.0:
			var fwd := _forward_hint() if _has_forward_hint else wishdir
			var movity: float = clampf(wishdir.dot(Vector3(fwd.x, 0.0, fwd.z).normalized()), 0.0, 1.0)
			if params.air_control_flags & 1:
				var back: float = clampf(wishdir.dot(-Vector3(fwd.x, 0.0, fwd.z).normalized()), 0.0, 1.0)
				movity += back
			if params.air_control_flags & 2:
				var right := Vector3(-fwd.z, 0.0, fwd.x).normalized()
				movity += clampf(wishdir.dot(right), 0.0, 1.0) + clampf(wishdir.dot(-right), 0.0, 1.0)
			velocity = GdlPhysics.cpm_aircontrol(velocity, wishdir, ws, movity, maxairspd, params.air_control, params.air_control_power, params.air_control_penalty, dt)

	# --- gravity -----------------------------------------------------------
	velocity.y -= params.gravity * dt
	if velocity.y < -60.0:
		velocity.y = -60.0

	# --- collide & slide (SV_WalkMove) ---------------------------------------
	var start_pos := global_position
	var start_vel := velocity
	var res := _fly_move(dt, false)
	var grounded: bool = res["on_floor"]
	if res["hit_wall"] and was_on_ground and not jumped_now:
		var horiz_speed := Vector2(start_vel.x, start_vel.z).length()
		if horiz_speed > 0.5:
			var fell_back_pos := global_position
			var fell_back_vel := velocity
			if _try_step_up(start_pos, start_vel, dt):
				grounded = true
			else:
				global_position = fell_back_pos
				velocity = fell_back_vel

	# --- ground state / landing ----------------------------------------------
	_was_on_ground = on_ground
	on_ground = grounded
	if on_ground:
		if not was_on_ground and air_time > 0.05:
			last_land_speed = absf(start_vel.y)
			landed.emit(last_land_speed)
		air_time = 0.0
	else:
		air_time += dt

	# --- footsteps -------------------------------------------------------------
	if auto_footsteps and on_ground and Vector2(velocity.x, velocity.z).length() > 1.0:
		_footstep_accum += Vector2(velocity.x, velocity.z).length() * dt
		if _footstep_accum >= footstep_distance:
			_footstep_accum = 0.0
			footstep.emit()


## Optional view forward hint (horizontal) used to derive the strafe amount.
var _forward_hint_vec: Vector3 = Vector3.FORWARD
var _has_forward_hint: bool = false

func set_forward_hint(world_forward: Vector3) -> void:
	var f := Vector3(world_forward.x, 0.0, world_forward.z)
	if f.length_squared() > 1e-8:
		_forward_hint_vec = f.normalized()
		_has_forward_hint = true

func _forward_hint() -> Vector3:
	return _forward_hint_vec


## Quake-style move with up to 4 clip planes.  Returns {on_floor, hit_wall}.
func _fly_move(dt: float, step_mode: bool) -> Dictionary:
	var planes: Array[Vector3] = []
	var time_left := dt
	var on_floor := false
	var hit_wall := false
	for _i in range(4):
		if time_left <= 0.000001:
			break
		var motion := velocity * time_left
		if motion.length_squared() < 1e-10:
			break
		var col := move_and_collide(motion, false)
		if col == null:
			break
		var n := col.get_normal()
		var frac := col.get_travel().length() / maxf(motion.length(), 1e-6)
		time_left *= clampf(1.0 - frac, 0.0, 1.0)
		if n.y > 0.7:
			on_floor = true
		elif not step_mode:
			hit_wall = true
		# avoid duplicate planes
		var dup := false
		for p in planes:
			if p.dot(n) > 0.99:
				dup = true
				break
		if dup:
			# already sliding along this plane; do not add again
			velocity = GdlPhysics.clip_velocity(velocity, n)
			if col.get_remainder().length() < 0.0001:
				break
			continue
		planes.append(n)
		var clipped := GdlPhysics.clip_velocity(velocity, n)
		# if moving into a crease (2 planes) and still blocked, stop the into-creases part
		if planes.size() >= 2:
			for i in range(planes.size()):
				for j in range(i + 1, planes.size()):
					var crease := planes[i].cross(planes[j])
					if crease.length_squared() < 1e-10:
						continue
					crease = crease.normalized()
					if clipped.dot(crease) < 0.0:
						crease = -crease
					clipped = crease * clipped.dot(crease)
					if clipped.dot(n) > 0.0:
						clipped = Vector3.ZERO
		velocity = clipped
	return {"on_floor": on_floor, "hit_wall": hit_wall}


## Try to climb a step in front of the player (Xonotic walk.qc step-up).
func _try_step_up(start_pos: Vector3, start_vel: Vector3, dt: float) -> bool:
	global_position = start_pos
	velocity = start_vel
	var up := Vector3(0.0, params.step_height + 0.02, 0.0)
	var c := move_and_collide(up, false)
	if c != null:
		return false
	if not on_ground:
		return false
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if horiz.length_squared() < 1e-8:
		return false
	velocity = horiz
	# move forward for this tick plus one capsule radius so the hull stands fully on
	# the ledge before the downward probe (otherwise it balances on the ledge corner)
	var fwd_step: Vector3 = horiz * dt + horiz.normalized() * (params.radius + 0.06)
	c = move_and_collide(fwd_step, false)
	if c != null:
		velocity = GdlPhysics.clip_velocity(horiz, c.get_normal())
	# move back down to find the floor
	var down := Vector3(0.0, -(params.step_height + 0.05), 0.0)
	c = move_and_collide(down, false)
	var gained := false
	if debug_log:
		print("  STEPUP start=", start_pos, " up_fwd_pos=", global_position, " down_hit=", (c != null), " n=", (c.get_normal() if c != null else Vector3.ZERO), " y=", global_position.y)
	if c != null and c.get_normal().y > 0.7 and global_position.y >= start_pos.y + 0.01:
		gained = true
		velocity.y = 0.0
		on_ground = true
	if not gained:
		global_position = start_pos
		return false
	return true
