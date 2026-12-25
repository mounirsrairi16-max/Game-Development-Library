class_name GdlMoveParams
extends Resource
## Player movement parameters, in meters/second (converted from Xonotic physics.cfg
## "g_physics_xonotic_*" / xonotic-server.cfg defaults; 1 u = 1/32 m).
##
## The default set is the Xonotic physics profile.  Other profiles from
## physics.cfg (nexuiz, quake, cpma, warsow, xdf, ...) can be built by changing
## these fields - the movement code only reads this resource.

@export_group("Ground")
@export var gravity: float = 25.0               # 800 u/s^2
@export var max_speed: float = 11.25            # 360 u/s
@export var jump_velocity: float = 8.125        # 260 u/s
@export var friction: float = 6.0
@export var stop_speed: float = 3.125           # 100 u/s
@export var accelerate: float = 15.0
@export var step_height: float = 0.96875        # 31 u
@export var crouch_speed_mod: float = 0.5       # wishspeed *= 0.5 while ducked

@export_group("Air")
@export var air_accelerate: float = 2.0
@export var air_stop_accelerate: float = 3.0
@export var air_stop_accelerate_full: bool = false
@export var air_accel_qw: float = -0.8
@export var air_strafe_accel_qw: float = -0.95
@export var air_accel_qw_stretchfactor: float = 2.0
@export var air_accel_sideways_friction: float = 0.0
@export var air_speed_limit_nonqw: float = 28.125   # 900 u/s
@export var max_air_speed: float = 11.25            # 360 u/s
@export var max_air_strafe_speed: float = 3.125     # 100 u/s
@export var air_strafe_accelerate: float = 18.0
@export var air_control: float = 100.0              # sv_aircontrol (meters-scaled)
@export var air_control_power: float = 2.0
@export var air_control_penalty: float = 0.0
@export var air_control_flags: int = 0              # 1 = backwards, 2 = sideways, 4 = crouch has no impact

@export_group("Body")
@export var stand_height: float = 1.75          # 56 u
@export var crouch_height: float = 1.25         # 40 u
@export var radius: float = 0.45
@export var eye_height: float = 1.5625          # (20 + 30) u above the feet
@export var double_jump: bool = false


static func xonotic() -> GdlMoveParams:
	return GdlMoveParams.new()


## Load a physics profile from the raw "player_physics_raw" block of weapons.json
## (keys without the "g_physics_<name>_" prefix, still in Quake units).
static func from_xonotic_raw(raw: Dictionary) -> GdlMoveParams:
	var p := GdlMoveParams.new()
	if raw.is_empty():
		return p
	var s := GdlUnits.SCALE
	p.gravity = float(raw.get("gravity", 800)) * s
	p.max_speed = float(raw.get("maxspeed", 360)) * s
	p.jump_velocity = float(raw.get("jumpvelocity", 260)) * s
	p.friction = float(raw.get("friction", 6))
	p.stop_speed = float(raw.get("stopspeed", 100)) * s
	p.accelerate = float(raw.get("accelerate", 15))
	p.step_height = float(raw.get("stepheight", 31)) * s
	p.air_accelerate = float(raw.get("airaccelerate", 2))
	p.air_stop_accelerate = float(raw.get("airstopaccelerate", 3))
	p.air_stop_accelerate_full = int(raw.get("airstopaccelerate_full", 0)) != 0
	p.air_accel_qw = float(raw.get("airaccel_qw", -0.8))
	p.air_strafe_accel_qw = float(raw.get("airstrafeaccel_qw", -0.95))
	p.air_accel_qw_stretchfactor = float(raw.get("airaccel_qw_stretchfactor", 2))
	p.air_accel_sideways_friction = float(raw.get("airaccel_sideways_friction", 0))
	p.air_speed_limit_nonqw = float(raw.get("airspeedlimit_nonqw", 900)) * s
	p.max_air_speed = float(raw.get("maxairspeed", 360)) * s
	p.max_air_strafe_speed = float(raw.get("maxairstrafespeed", 100)) * s
	p.air_strafe_accelerate = float(raw.get("airstrafeaccelerate", 18))
	p.air_control = float(raw.get("aircontrol", 100))
	p.air_control_power = float(raw.get("aircontrol_power", 2))
	p.air_control_penalty = float(raw.get("aircontrol_penalty", 0))
	p.air_control_flags = int(raw.get("aircontrol_flags", 0))
	p.double_jump = int(raw.get("doublejump", 0)) != 0
	return p


## Quake physics profile values (from physics.cfg g_physics_quake_*) - provided
## for comparison and for movement feel experiments.
static func quake() -> GdlMoveParams:
	var p := GdlMoveParams.new()
	p.air_accelerate = 1.0
	p.air_accel_qw = -1.0
	p.air_strafe_accel_qw = 0.0
	p.air_speed_limit_nonqw = 0.0
	p.max_air_speed = 11.25
	p.max_air_strafe_speed = 0.0
	p.air_strafe_accelerate = 0.0
	p.air_control = 0.0
	p.air_accel_qw_stretchfactor = 0.0
	return p
