class_name GdlCameraController
extends Node3D
## First-person camera rig ported from Xonotic view logic:
##  * yaw / pitch look (pitch clamped like Quake's SV_ClientThink)
##  * punch angles (Xonotic punchangle: decays linearly at 10 deg/s, PM_check_punch)
##  * view kick (recoil) added on top of punch, decays at 12 deg/s
##  * view bob (optional, off by default like Xonotic cl_bob 0)
##  * zoom (FOV / sensitivity scale) for Vortex/Rifle secondary
##  * weapon view-model holder ("view" node under the camera)
##
## Attach as a child of the player (at the eye position), it creates a Camera3D child.

signal zoom_changed(zoomed: bool)

@export var mouse_sensitivity: float = 0.0022
@export var pitch_limit_deg: float = 89.0
@export var base_fov: float = 90.0
@export var zoom_fov: float = 35.0
@export var punch_decay_deg: float = 10.0
@export var kick_decay_deg: float = 14.0
@export var bob_enabled: bool = false
@export var bob_amplitude: float = 0.025
@export var bob_frequency: float = 9.0

var yaw: float = 0.0
var pitch: float = 0.0
## Xonotic punchangle (degrees, x = pitch, y = yaw, z = roll).
var punch: Vector3 = Vector3.ZERO
## Additional recoil kick in degrees.
var kick: Vector3 = Vector3.ZERO
var zoomed: bool = false
var camera: Camera3D
## Node where the weapon view model is attached (child of the camera).
var view_holder: Node3D
var _bob_time: float = 0.0
var _bob_speed: float = 0.0


func _ready() -> void:
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera"
		camera.fov = base_fov
		camera.near = 0.05
		camera.far = 400.0
		add_child(camera)
	if view_holder == null:
		view_holder = Node3D.new()
		view_holder.name = "View"
		camera.add_child(view_holder)
	_apply()


## Set absolute look angles (radians).
func set_look(p_yaw: float, p_pitch: float) -> void:
	yaw = p_yaw
	pitch = clampf(p_pitch, -deg_to_rad(pitch_limit_deg), deg_to_rad(pitch_limit_deg))
	_apply()


## Relative mouse look (radians).
func add_look(dyaw: float, dpitch: float, sensitivity_scale: float = 1.0) -> void:
	yaw += dyaw * sensitivity_scale
	pitch = clampf(pitch + dpitch * sensitivity_scale, -deg_to_rad(pitch_limit_deg), deg_to_rad(pitch_limit_deg))
	_apply()


## Feed a mouse relative event (pixels).
func mouse_motion(relative: Vector2) -> void:
	var sens := mouse_sensitivity * (0.35 if zoomed else 1.0)
	add_look(-relative.x * sens, -relative.y * sens)


## Xonotic add_punchangle: angles in degrees, applied to the view for a short time.
func add_punch(angles_deg: Vector3) -> void:
	punch += angles_deg


## Weapon recoil kick in degrees.
func add_kick(angles_deg: Vector3) -> void:
	kick += angles_deg


func set_zoom(on: bool) -> void:
	if zoomed == on:
		return
	zoomed = on
	if camera != null:
		camera.fov = zoom_fov if zoomed else base_fov
	zoom_changed.emit(zoomed)


## Per-frame update: decay punch / kick, apply bob, update transform (call from _process).
func update(dt: float, move_speed: float = 0.0) -> void:
	if punch != Vector3.ZERO:
		var l := punch.length()
		var f := l - punch_decay_deg * dt
		punch = punch.normalized() * f if f > 0.0 else Vector3.ZERO
	if kick != Vector3.ZERO:
		var l2 := kick.length()
		var f2 := l2 - kick_decay_deg * dt
		kick = kick.normalized() * f2 if f2 > 0.0 else Vector3.ZERO
	if bob_enabled and camera != null:
		if move_speed > 0.5:
			_bob_time += dt * bob_frequency * clampf(move_speed / 11.25, 0.4, 1.4)
			_bob_speed = move_speed
		var target_off := Vector3(sin(_bob_time * 0.5) * bob_amplitude, -absf(sin(_bob_time)) * bob_amplitude, 0.0)
		camera.position = camera.position.lerp(target_off * (0.0 if not zoomed else 0.2), clampf(dt * 14.0, 0.0, 1.0))
	_apply()


func _apply() -> void:
	var p := pitch + deg_to_rad(punch.x + kick.x)
	var y := yaw + deg_to_rad(punch.y + kick.y)
	var r := deg_to_rad(punch.z + kick.z)
	rotation = Vector3(0.0, y, 0.0)
	if camera != null:
		camera.rotation = Vector3(clampf(p, -deg_to_rad(pitch_limit_deg), deg_to_rad(pitch_limit_deg)), 0.0, r)


## Horizontal forward vector (Y = 0) - used for movement.
func get_forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Right vector (Y = 0).
func get_right_flat() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## Full aim direction of the camera (includes pitch).
func get_aim_dir() -> Vector3:
	var cam: Node3D = self
	if camera != null:
		cam = camera
	return -cam.global_transform.basis.z.normalized()


## World-space camera position.
func get_camera_position() -> Vector3:
	if camera != null:
		return camera.global_position
	return global_position
