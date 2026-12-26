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
signal ladder_entered
signal ladder_exited
signal slide_started
signal slide_ended

@export var params: GdlMoveParams
## When false, step() ignores the wish input (used by tests / cutscenes).
@export var control_enabled: bool = true
@export var max_substep_dt: float = 0.02
@export var debug_log: bool = false
@export var auto_footsteps: bool = true
@export var footstep_distance: float = 2.2

@export_group("Ladder")
@export var ladder_enabled: bool = true
## Climb speed without sprint (m/s).
@export var ladder_speed: float = 4.5
## Climb speed while sprint/climb-fast input is held (m/s).
@export var ladder_sprint_speed: float = 6.5
## Speed when moving sideways or away from the ladder (m/s).
@export var ladder_lateral_speed: float = 3.0
## After leaving a ladder (jump off / step off) the ladder zone is ignored for this time.
@export var ladder_exit_cooldown: float = 0.35

@export_group("Slide")
@export var slide_enabled: bool = true
## Minimum ground speed needed to start a slide (m/s).
@export var slide_start_speed: float = 7.0
## Extra speed added in the movement direction when a slide starts (m/s).
@export var slide_boost: float = 2.2
## Friction used while sliding (lower = longer slide).
@export var slide_friction: float = 1.8
## Slide ends when the speed drops below this (m/s).
@export var slide_min_speed: float = 4.0
## Slide ends after this many seconds even when still fast.
@export var slide_max_time: float = 1.4

## Current move input (world space).  wish_dir is a horizontal unit vector scaled by
## the analog stick amount (length 0..1).
var wish_dir: Vector3 = Vector3.ZERO
var wish_jump: bool = false
var wish_crouch: bool = false
var wish_sprint: bool = false

var crouched: bool = false
## Ladder state (set by GdlLadder or by enter_ladder()).
var on_ladder: bool = false
## Horizontal direction pointing away from the ladder wall.
var ladder_dir: Vector3 = Vector3.BACK
var ladder_speed_scale: float = 1.0
var _ladder_cooldown: float = 0.0
## Slide state (sprint + crouch while moving fast on the ground).
var sliding: bool = false
var _slide_timer: float = 0.0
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
func set_move_input(wish_world: Vector3, jump: bool, crouch: bool, sprint: bool = false) -> void:
	if not control_enabled:
		wish_dir = Vector3.ZERO
		wish_jump = false
		wish_crouch = false
		wish_sprint = false
		return
	var flat := Vector3(wish_world.x, 0.0, wish_world.z)
	var l := flat.length()
	if l > 1.0:
		flat /= l
		l = 1.0
	wish_dir = flat
	wish_jump = jump
	wish_crouch = crouch
	wish_sprint = sprint


## Enter a ladder. out_dir points from the ladder wall toward the player.
func enter_ladder(out_dir: Vector3) -> void:
	if not ladder_enabled or _ladder_cooldown > 0.0:
		return
	var dir := Vector3(out_dir.x, 0.0, out_dir.z)
	if dir.length_squared() < 1e-8:
		return
	ladder_dir = dir.normalized()
	if on_ladder:
		return
	on_ladder = true
	on_ground = false
	sliding = false
	velocity = Vector3.ZERO
	jump_held = false
	ladder_entered.emit()


func exit_ladder() -> void:
	if not on_ladder:
		return
	on_ladder = false
	_ladder_cooldown = ladder_exit_cooldown
	velocity = Vector3.ZERO
	ladder_exited.emit()


## Multiplier on this ladder's climb speed (set by GdlLadder.speed_scale).
func set_ladder_speed(scale: float) -> void:
	ladder_speed_scale = clampf(scale, 0.1, 4.0)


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
	_ladder_cooldown = maxf(0.0, _ladder_cooldown - dt)
	if on_ladder:
		_step_ladder(dt)
		return
	# --- slide start (sprint + crouch on the ground) --------------------------
	var horiz_before := Vector3(velocity.x, 0.0, velocity.z)
	if slide_enabled and not sliding and wish_sprint and wish_crouch and on_ground and wish_dir.length() > 0.1:
		if horiz_before.length() >= slide_start_speed:
			sliding = true
			_slide_timer = slide_max_time
			crouched = true
			_build_shape()
			var dir_slide := wish_dir.normalized()
			velocity.x += dir_slide.x * slide_boost
			velocity.z += dir_slide.z * slide_boost
			slide_started.emit()
	if sliding:
		_slide_timer -= dt
		var h_speed := Vector2(velocity.x, velocity.z).length()
		if not wish_crouch or _slide_timer <= 0.0 or h_speed < slide_min_speed or (not on_ground and air_time > 0.15):
			sliding = false
			slide_ended.emit()
	# --- crouch / uncrouch -------------------------------------------------
	if wish_crouch != crouched and not sliding:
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
			if sliding:
				sliding = false
				slide_ended.emit()
			jumped.emit()
	else:
		jump_held = false

	# --- acceleration ------------------------------------------------------
	if was_on_ground and not jumped_now:
		if sliding:
			velocity = GdlPhysics.solve_ground_friction(velocity, slide_friction, params.stop_speed, dt)
		else:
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


## Ladder climbing: no gravity. Pushing toward the wall climbs up, pulling
## back climbs down, left/right moves sideways, jump jumps off the ladder.
func _step_ladder(dt: float) -> void:
	var out := ladder_dir
	var side := Vector3(-out.z, 0.0, out.x)
	var along: float = wish_dir.dot(out)          # + = away from wall
	var lateral: float = wish_dir.dot(side)
	var climb: float = -wish_dir.dot(out)         # + = toward wall = up
	if wish_jump:
		if not jump_held:
			jump_held = true
			on_ladder = false
			_ladder_cooldown = ladder_exit_cooldown
			velocity = out * params.jump_velocity * 0.45 + Vector3.UP * params.jump_velocity * 0.8
			on_ground = false
			slide_started_check()
			ladder_exited.emit()
			jumped_now_ladder = true
			jumped.emit()
			return
	else:
		jump_held = false
	jumped_now_ladder = false
	var speed: float = (ladder_sprint_speed if wish_sprint else ladder_speed) * ladder_speed_scale
	# Pushing into the wall does not move the body into it (the wall would block
	# the climb); only stepping away from the wall moves horizontally.
	var v := out * (maxf(along, 0.0) * ladder_lateral_speed) + side * (lateral * ladder_lateral_speed)
	v.y = climb * speed
	velocity = v
	var col := move_and_collide(v * dt, false)
	if col != null:
		var n := col.get_normal()
		if climb > 0.0 and n.y < -0.4:
			# underside of a ledge: try to pull up onto it
			if _ladder_mount(out):
				return
		elif climb < 0.0 and n.y > 0.4:
			exit_ladder()
			on_ground = true
			return
	# Top of the ladder: when the wall ends at feet level (no wall ahead just
	# above the feet), drift forward onto the ledge and step off. At the bottom
	# of the ladder the wall is still in front, so this never fires there.
	if climb > 0.0 and not _ladder_wall_ahead(out):
		global_position += -out * ladder_lateral_speed * dt
		if _floor_within(0.22):
			on_ladder = false
			_ladder_cooldown = ladder_exit_cooldown
			on_ground = true
			velocity = Vector3.ZERO
			ladder_exited.emit()
			return
	# At the bottom: leaving is only done while moving down or stepping away.
	# Standing still on the ladder keeps the player on it.
	if _floor_within(0.22) and (climb < -0.1 or along > 0.1):
		exit_ladder()
		on_ground = true
		return
	on_ground = false
	on_ladder = true


## True when a world collider is right in front of the feet (the ladder wall).
func _ladder_wall_ahead(out: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.05, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from - out * (params.radius + 0.6), collision_mask)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	return not space.intersect_ray(q).is_empty()


var jumped_now_ladder: bool = false


func slide_started_check() -> void:
	if sliding:
		sliding = false
		slide_ended.emit()


func _floor_within(dist: float) -> bool:
	return test_move(global_transform, Vector3.DOWN * dist)


## Try to climb over a ledge that blocks the climb from below.
func _ladder_mount(out: Vector3) -> bool:
	var saved_pos := global_position
	move_and_collide(-out * (params.radius + 0.28) + Vector3.UP * 0.08, false)
	if _floor_within(0.3):
		on_ladder = false
		_ladder_cooldown = ladder_exit_cooldown
		on_ground = true
		velocity = Vector3.ZERO
		ladder_exited.emit()
		return true
	global_position = saved_pos
	return false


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
