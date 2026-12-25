class_name GdlAnimDriver
extends Node
## Animation state driver for the Xonotic player model (erebus.iqm -> player_erebus.glb).
##
## Ported (simplified) from qcsrc/common/animdecide.qc: chooses a clip from the
## movement state.  Clips are the original framegroup names baked into the GLB:
##   idle, run, runbackwards, strafeleft, straferight, forwardleft, forwardright,
##   backleft, backright, jump, duckidle, duckwalk, duckwalkbackwards, ...,
##   dieone, dietwo, taunt, painone, shoot, melee.
## If a clip is missing in the model, the driver falls back to a neighbour.

signal clip_changed(clip: String)

const LOOPING := ["idle", "run", "runbackwards", "strafeleft", "straferight", "forwardleft", "forwardright",
	"backleft", "backright", "duckidle", "duckwalk", "duckwalkbackwards", "duckwalkstrafeleft",
	"duckwalkstraferight", "duckwalkforwardright", "duckwalkforwardleft", "duckwalkbackright", "duckwalkbackleft"]

var anim_player: AnimationPlayer = null
var skeleton: Skeleton3D = null
var model_root: Node3D = null
var current_clip: String = ""
var crossfade: float = 0.12
var one_shot_active: String = ""
var _one_shot_time: float = 0.0
var available: Dictionary = {}


func setup(p_model_root: Node3D) -> bool:
	model_root = p_model_root
	if model_root == null:
		return false
	var aps := model_root.find_children("*", "AnimationPlayer", true, false)
	if aps.is_empty():
		return false
	anim_player = aps[0]
	var sks := model_root.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		skeleton = sks[0]
	available.clear()
	for a in anim_player.get_animation_list():
		available[str(a)] = true
		if LOOPING.has(str(a)):
			anim_player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	return true


func has_clip(clip: String) -> bool:
	return available.has(clip)


## Pick the clip name for a movement state.
## speed: horizontal m/s, on_floor, crouched, move_local: Vector2(forward, right) in the
## model's local frame (units of the input direction), alive.
func choose_clip(speed: float, on_floor: bool, crouched: bool, move_local: Vector2, alive: bool = true) -> String:
	if not alive:
		return "dieone"
	if not on_floor:
		return "jump"
	if crouched:
		if speed < 0.6:
			return "duckidle"
		return _directional(move_local, "duckwalk", "duckwalkbackwards", "duckwalkstrafeleft", "duckwalkstraferight",
			"duckwalkforwardleft", "duckwalkforwardright", "duckwalkbackleft", "duckwalkbackright")
	if speed < 0.6:
		return "idle"
	return _directional(move_local, "run", "runbackwards", "strafeleft", "straferight",
		"forwardleft", "forwardright", "backleft", "backright")


func _directional(v: Vector2, fwd: String, back: String, left: String, right: String, fwd_l: String, fwd_r: String, back_l: String, back_r: String) -> String:
	if v.length_squared() < 1e-6:
		return fwd
	var a := v.angle()  # 0 = forward, +PI/2 = left (Godot 2D: +x right, +y down; here we use atan2(right, forward))
	# convention: v = (forward, right) -> angle 0 forward, +90deg right, +-180 back, -90 left
	var deg := rad_to_deg(a)
	if deg >= -30.0 and deg < 30.0:
		return fwd
	if deg >= 30.0 and deg < 65.0:
		return fwd_r
	if deg >= 65.0 and deg < 115.0:
		return right
	if deg >= 115.0 and deg < 150.0:
		return back_r
	if deg >= 150.0 or deg < -150.0:
		return back
	if deg >= -150.0 and deg < -115.0:
		return back_l
	if deg >= -115.0 and deg < -65.0:
		return left
	return fwd_l


## Set the current clip (with fallback to an existing clip).
func set_clip(clip: String) -> void:
	if anim_player == null:
		return
	var use := clip
	if not available.has(use):
		# fallbacks
		if use.begins_with("duckwalk"):
			use = "duckwalk" if available.has("duckwalk") else "duckidle"
		elif use in ["forwardleft", "forwardright"]:
			use = "run"
		elif use in ["backleft", "backright"]:
			use = "runbackwards"
		elif use == "jump" and available.has("idle"):
			use = "idle" if not available.has("jump") else "jump"
		elif use == "dieone" and available.has("dietwo"):
			use = "dietwo"
		else:
			use = "idle" if available.has("idle") else use
	if not available.has(use):
		return
	if use == current_clip:
		return
	current_clip = use
	anim_player.play(use, crossfade)
	clip_changed.emit(use)


## Play a one-shot clip (pain, taunt, shoot, melee) that returns to the movement state.
func play_one_shot(clip: String, duration: float = -1.0) -> void:
	if anim_player == null or not available.has(clip):
		return
	one_shot_active = clip
	var anim := anim_player.get_animation(clip)
	_one_shot_time = duration if duration > 0.0 else anim.length
	anim_player.play(clip, 0.05)
	anim_player.queue(clip)
	clip_changed.emit(clip)


## Drive the animation from a movement state.  Call every frame.
func update(dt: float, speed: float, on_floor: bool, crouched: bool, move_local: Vector2, alive: bool = true) -> void:
	if anim_player == null:
		return
	if one_shot_active != "":
		_one_shot_time -= dt
		if _one_shot_time <= 0.0 or not alive:
			one_shot_active = ""
			current_clip = ""
		else:
			return
	var want := choose_clip(speed, on_floor, crouched, move_local, alive)
	set_clip(want)
