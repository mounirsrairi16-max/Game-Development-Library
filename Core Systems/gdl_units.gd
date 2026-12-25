class_name GdlUnits
extends RefCounted
## Unit conversion between Xonotic (DarkPlaces / Quake) units and Godot meters.
##
## Xonotic uses Quake units: the player collision hull is 32x32x56 units and
## gravity is 800 u/s^2.  We map 1 u = 1/32 m, so the hull becomes
## 1.0 x 1.0 x 1.75 m and gravity becomes 25 m/s^2.  Every converted value in
## data/weapons.json and the GDL physics classes uses this factor.

const SCALE := 0.03125

## Quake units -> meters
static func u2m(units: float) -> float:
	return units * SCALE

## meters -> Quake units
static func m2u(meters: float) -> float:
	return meters / SCALE

## Vector in Quake units -> Vector3 in meters
static func qvec(units: Vector3) -> Vector3:
	return units * SCALE

## Xonotic player hull constants (Quake units).
const PLAYER_MINS := Vector3(-16.0, -16.0, -20.0)
const PLAYER_MAXS := Vector3(16.0, 16.0, 36.0)      # 56 units tall = 1.75 m
const PLAYER_CROUCH_MINS := Vector3(-16.0, -16.0, -20.0)
const PLAYER_CROUCH_MAXS := Vector3(16.0, 16.0, 20.0) # 40 units tall = 1.25 m
const VIEW_OFS := Vector3(0.0, 0.0, 30.0)             # eye height above origin = 0.9375 m

## Player hull in meters, suitable for a CapsuleShape3D or BoxShape3D.
static func player_size_m() -> Vector3:
	return (PLAYER_MAXS - PLAYER_MINS) * SCALE       # (1.0, 1.0, 1.75)

static func player_center_m() -> Vector3:
	## Offset from the entity origin (hull bottom-center is at z = -20 u = -0.625 m).
	return Vector3(0.0, 0.0, (PLAYER_MAXS.z + PLAYER_MINS.z) * 0.5 * SCALE)

static func view_offset_m() -> Vector3:
	return VIEW_OFS * SCALE
