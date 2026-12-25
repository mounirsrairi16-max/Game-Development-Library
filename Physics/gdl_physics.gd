class_name GdlPhysics
extends RefCounted
## Physics helpers ported from Xonotic.
##
## Sources (xonotic-data.pk3dir):
##   ecs/systems/physics.qc        - player acceleration, ground friction, air control
##   common/physics/player.qc      - PM_Accelerate(), PM_AirAccelerate(), CPM_PM_Aircontrol()
##   common/physics/movelib.qc     - ClipVelocity()
## All velocities are in meters/second (1 Quake unit = 1/32 m, see GdlUnits).

## Collision layers used by the library.  Bit i => layer i+1 in Godot.
const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_BOT := 4
const LAYER_PROJECTILE := 8
const LAYER_PICKUP := 16
const MASK_WORLD := 1
const MASK_SOLID := 1 | 2 | 4
const MASK_SHOOTABLE := 1 | 2 | 4

## Xonotic sv_friction replica timestep (constant PHYS_FRICTION_REPLICA_DT).
const FRICTION_REPLICA_DT := 0.00390625


## Remove the velocity component that goes into a surface (Quake ClipVelocity).
static func clip_velocity(velocity: Vector3, normal: Vector3, overbounce: float = 1.0) -> Vector3:
	var backoff := velocity.dot(normal)
	if backoff >= 0.0:
		return velocity
	return velocity - normal * (backoff * overbounce)


## Xonotic ground friction (ecs/systems/physics.qc, "apply ground friction").
## Works on the horizontal velocity; the vertical component is kept as is.
static func solve_ground_friction(velocity: Vector3, friction: float, stop_speed: float, dt: float) -> Vector3:
	# Godot convention: Y is up, so the horizontal plane is (x, z); the Y component is kept.
	var xy := Vector2(velocity.x, velocity.z)
	var f2 := xy.length_squared()
	if f2 <= 0.0 or friction <= 0.0 or dt <= 0.0:
		return velocity
	var f := sqrt(f2)
	var s := stop_speed
	var dt_r := FRICTION_REPLICA_DT
	var geometric: float = pow(maxf(0.0, 1.0 - friction * dt_r), dt / dt_r)
	if s < f and f < s / geometric:
		# sub-frame accurate transition from geometric to linear friction
		f = s - s * friction * (dt - (dt_r * log(s / f)) / log(1.0 - friction * dt_r))
		xy = xy.normalized() * f
	elif f >= s:
		xy *= geometric
	else:
		xy *= maxf(0.0, 1.0 - friction * dt * s / f)
	return Vector3(xy.x, velocity.y, xy.y)


## Classic Quake ground acceleration ("PM_Accelerate" ground branch).
static func accelerate(velocity: Vector3, wishdir: Vector3, wishspeed: float, accel: float, dt: float) -> Vector3:
	var addspeed := wishspeed - velocity.dot(wishdir)
	if addspeed <= 0.0:
		return velocity
	var accelspeed: float = minf(accel * dt * wishspeed, addspeed)
	return velocity + wishdir * accelspeed


## Shared air acceleration of Xonotic (PM_Accelerate in common/physics/player.qc).
## accel_qw: negative = full speed clamp, positive = stretch above the limit.
## Returns the new full velocity (z kept).
static func pm_accelerate(velocity: Vector3, wishdir: Vector3, wishspeed: float, wishspeed0: float, accel: float, accel_qw: float, stretch_factor: float, side_friction: float, speed_limit: float, dt: float) -> Vector3:
	var speedclamp := stretch_factor if stretch_factor > 0.0 else (1.0 if accel_qw < 0.0 else -1.0)
	accel_qw = absf(accel_qw)
	var vel_y := velocity.y
	var wish2 := Vector2(wishdir.x, wishdir.z)
	var vel_xy := Vector2(velocity.x, velocity.z)
	var vel_straight := vel_xy.dot(wish2)
	var vel_perpend := vel_xy - vel_straight * wish2
	var speed_limit_m := speed_limit
	var step := accel * dt * wishspeed0
	var vel_xy_current := vel_xy.length()
	if speed_limit_m > 0.0:
		var b: float = clampf(vel_xy_current, wishspeed, speed_limit_m)
		accel_qw = _adjust_air_accel_qw(accel_qw, (speed_limit_m - b) / maxf(1.0, speed_limit_m - wishspeed))
	var vel_xy_forward := vel_xy_current + clampf(wishspeed - vel_xy_current, 0.0, step) * accel_qw + step * (1.0 - accel_qw)
	var vel_xy_backward := vel_xy_current - clampf(wishspeed + vel_xy_current, 0.0, step) * accel_qw - step * (1.0 - accel_qw)
	vel_xy_backward = maxf(0.0, vel_xy_backward)
	vel_straight += clampf(wishspeed - vel_straight, 0.0, step) * accel_qw + step * (1.0 - accel_qw)
	if side_friction < 0.0 and vel_perpend.length_squared() > 0.0:
		var fr := maxf(0.0, 1.0 + dt * wishspeed * side_friction)
		var themin := (vel_xy_backward * vel_xy_backward - vel_straight * vel_straight) / vel_perpend.length_squared()
		if themin <= 0.0:
			vel_perpend *= fr
		else:
			vel_perpend *= maxf(sqrt(themin), fr)
	else:
		vel_perpend *= maxf(0.0, 1.0 - dt * wishspeed * side_friction)
	vel_xy = vel_straight * wish2 + vel_perpend
	if speedclamp >= 0.0:
		var vel_xy_preclamp := vel_xy.length()
		if vel_xy_preclamp > 0.0:
			vel_xy_current += (vel_xy_forward - vel_xy_current) * speedclamp
			if vel_xy_current < vel_xy_preclamp:
				vel_xy *= vel_xy_current / vel_xy_preclamp
	return Vector3(vel_xy.x, vel_y, vel_xy.y)


static func _adjust_air_accel_qw(accel_qw: float, factor: float) -> float:
	var v: float = clampf(1.0 - (1.0 - absf(accel_qw)) * factor, 0.000001, 1.0)
	return signf(accel_qw) * v


## CPM-style air control (CPM_PM_Aircontrol in common/physics/player.qc).
## movity: how much the wish direction points "forward" (0..1).
## aircontrol: Xonotic sv_aircontrol value already converted for meters
##             (cvar value 100 with SCALE 1/32 is equivalent to the QC "32 * cvar" term).
static func cpm_aircontrol(velocity: Vector3, wishdir: Vector3, wishspeed: float, movity: float, max_airspeed: float, aircontrol: float, power: float, penalty: float, dt: float) -> Vector3:
	var k := 2.0 * movity - 1.0
	if k <= 0.0 or max_airspeed <= 0.0:
		return velocity
	k *= clampf(wishspeed / max_airspeed, 0.0, 1.0)
	var zspeed := velocity.y
	var xy := Vector2(velocity.x, velocity.z)
	var xyspeed := xy.length()
	if xyspeed <= 0.0:
		return velocity
	var dir := xy / xyspeed
	var w2 := Vector2(wishdir.x, wishdir.z)
	var dot := dir.dot(w2)
	if dot > 0.0:
		k *= pow(dot, power) * dt
		xyspeed = maxf(0.0, xyspeed - penalty * sqrt(maxf(0.0, 1.0 - dot * dot)) * k)
		k *= aircontrol
		var combined := dir * xyspeed + w2 * k
		if combined.length() > 0.0:
			dir = combined.normalized()
	xy = dir * xyspeed
	return Vector3(xy.x, zspeed, xy.y)


## Sphere splash query.  Returns [{ "collider": Node, "point": Vector3, "distance": float }].
## exclude: Array of RIDs to ignore (e.g. the attacker).
static func splash_query(space: PhysicsDirectSpaceState3D, center: Vector3, radius: float, mask: int = MASK_SOLID, exclude: Array = []) -> Array:
	var out: Array = []
	if space == null:
		return out
	var shape := SphereShape3D.new()
	shape.radius = maxf(radius, 0.01)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = mask
	q.collide_with_bodies = true
	q.collide_with_areas = true
	q.exclude = exclude
	var hits := space.intersect_shape(q, 64)
	for h in hits:
		out.append({"collider": h.get("collider"), "rid": h.get("rid"), "point": center})
	return out


## Ray query returning { "hit": bool, "position": Vector3, "normal": Vector3, "collider": Node, "rid": RID, "distance": float }.
static func ray_query(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int = MASK_SHOOTABLE, exclude: Array = [], hit_from_inside: bool = false) -> Dictionary:
	var res := {"hit": false, "position": to, "normal": Vector3.UP, "collider": null, "rid": RID(), "distance": from.distance_to(to)}
	if space == null:
		return res
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	q.hit_from_inside = hit_from_inside
	var r := space.intersect_ray(q)
	if r.is_empty():
		return res
	res["hit"] = true
	res["position"] = r["position"]
	res["normal"] = r["normal"]
	res["collider"] = r["collider"]
	res["rid"] = r["rid"]
	res["distance"] = from.distance_to(r["position"])
	return res


## Gravity acceleration in m/s^2 for a Quake-unit gravity value (sv_gravity = 800).
static func gravity_ms2(quake_gravity: float = 800.0) -> float:
	return quake_gravity * GdlUnits.SCALE


## Simple Xonotic-style toss step (gravity + bounce).  Used for dropped items / gibs.
## Returns { "position": Vector3, "velocity": Vector3, "on_ground": bool, "collider": Node }.
static func toss_step(space: PhysicsDirectSpaceState3D, position: Vector3, velocity: Vector3, gravity: float, dt: float, bounce_factor: float = 0.0, mask: int = MASK_WORLD, exclude: Array = []) -> Dictionary:
	var vel := velocity + Vector3(0.0, -gravity, 0.0) * dt
	var from := position
	var to := position + vel * dt
	var hit := ray_query(space, from, to, mask, exclude)
	if hit["hit"]:
		var n: Vector3 = hit["normal"]
		var pushed: Vector3 = hit["position"] + n * 0.05
		vel = clip_velocity(vel, n)
		if bounce_factor > 0.0:
			vel *= bounce_factor
		return {"position": pushed, "velocity": vel, "on_ground": n.y > 0.7, "collider": hit["collider"]}
	return {"position": to, "velocity": vel, "on_ground": false, "collider": null}
