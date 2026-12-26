class_name GdlFootsteps
extends Node3D
## Surface-aware footstep and landing sounds for a GdlPlayerMovement body.
##
## New shared system inspired by Cogito's DynamicFootstepSystem (surface lookup,
## material profiles, landing sounds), written for GDL without its resource
## classes. It listens to the body signals footstep / landed, looks at the floor
## under the player with one ray and plays a sound from a GdlAudioManager.
##
##   var steps := GdlFootsteps.new()
##   player.add_child(steps)                    # follows the body
##   steps.setup(player.body, audio_manager)
##
## Surface of a floor: put metadata "gdl_surface" on the collider (or on its
## parent), for example floor.set_meta("gdl_surface", "metal"). Surfaces without
## a sound list use "default". Sound names are names in the audio manager bank.
##
## Sound names in the default game bank: footstep01..06 (default),
## metalfootstep01..06 (metal), hitground1..4 (landing), metalhitground1..4
## (metal landing).

signal footstep_played(surface: String, sound_name: String)
signal landing_played(surface: String, sound_name: String, speed: float)

@export var default_surface: String = "default"
@export var surfaces: Dictionary = {
	"default": ["footstep01", "footstep02", "footstep03", "footstep04", "footstep05", "footstep06"],
	"metal": ["metalfootstep01", "metalfootstep02", "metalfootstep03", "metalfootstep04", "metalfootstep05", "metalfootstep06"],
}
@export var landing_surfaces: Dictionary = {
	"default": ["hitground1", "hitground2", "hitground3", "hitground4"],
	"metal": ["metalhitground1", "metalhitground2", "metalhitground3", "metalhitground4"],
}
## Distance from the body origin (feet) down to the floor for the surface ray.
@export var probe_height: float = 0.35
@export var probe_distance: float = 1.4
@export var footstep_volume_db: float = -8.0
@export var landing_min_speed: float = 3.5
@export var random_pitch: float = 0.04
## Library name passed to the audio manager ("" = its active library).
@export var sound_library: String = ""
## Optional looping slide sound name played while the body slides ("" = off).
@export var slide_sound: String = ""

var body: GdlPlayerMovement = null
var audio: GdlAudioManager = null
var last_surface: String = ""
var footstep_count: int = 0
var landing_count: int = 0
var login_ok: bool = false
var _slide_player: AudioStreamPlayer3D = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


## Connects the signals of the body. Safe to call once.
func setup(p_body: GdlPlayerMovement, p_audio: GdlAudioManager) -> void:
	if body != null and is_instance_valid(body):
		if body.footstep.is_connected(_on_footstep):
			body.footstep.disconnect(_on_footstep)
		if body.landed.is_connected(_on_landed):
			body.landed.disconnect(_on_landed)
		if body.slide_started.is_connected(_on_slide_started):
			body.slide_started.disconnect(_on_slide_started)
		if body.slide_ended.is_connected(_on_slide_ended):
			body.slide_ended.disconnect(_on_slide_ended)
	body = p_body
	audio = p_audio
	if body == null:
		return
	body.footstep.connect(_on_footstep)
	body.landed.connect(_on_landed)
	body.slide_started.connect(_on_slide_started)
	body.slide_ended.connect(_on_slide_ended)


## Surface name of the floor under the body ("" when nothing is below).
func detect_surface() -> String:
	if body == null or not body.is_inside_tree():
		return ""
	var origin: Vector3 = body.global_position + Vector3.UP * probe_height
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * probe_distance, GdlPhysics.MASK_WORLD)
	query.exclude = [body.get_rid()]
	var hit: Dictionary = body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var collider: Object = hit.get("collider")
	return surface_of(collider)


## Surface name stored on a node with metadata "gdl_surface" (or its parent).
static func surface_of(collider: Object) -> String:
	var node: Node = collider as Node
	var depth: int = 0
	while node != null and depth < 3:
		if node.has_meta("gdl_surface"):
			var name: String = str(node.get_meta("gdl_surface")).strip_edges()
			if not name.is_empty():
				return name
		node = node.get_parent()
		depth += 1
	return "default"


## Play one footstep sound for a surface at a world position.
## Returns the sound name, or "" when no sound was found.
func play_footstep(surface: String = "", at: Vector3 = Vector3.INF) -> String:
	var active_surface: String = surface if not surface.is_empty() else detect_surface()
	if active_surface.is_empty():
		active_surface = default_surface
	var sound: String = _pick_sound(surfaces, active_surface)
	if sound.is_empty():
		return ""
	var pos: Vector3 = at if at != Vector3.INF else (body.global_position if body != null else global_position)
	_play(sound, pos, footstep_volume_db)
	last_surface = active_surface
	footstep_count += 1
	footstep_played.emit(active_surface, sound)
	return sound


func _on_footstep() -> void:
	play_footstep()


func _on_landed(speed: float) -> void:
	if speed < landing_min_speed:
		return
	var surface: String = detect_surface()
	if surface.is_empty():
		surface = default_surface
	var sound: String = _pick_sound(landing_surfaces, surface)
	if sound.is_empty():
		return
	var pos: Vector3 = body.global_position if body != null else global_position
	var volume: float = clampf(footstep_volume_db - 4.0 + speed * 0.6, -18.0, 0.0)
	_play(sound, pos, volume)
	last_surface = surface
	landing_count += 1
	landing_played.emit(surface, sound, speed)


func _on_slide_started() -> void:
	if slide_sound.is_empty() or audio == null or body == null:
		return
	if _slide_player != null and is_instance_valid(_slide_player):
		_slide_player.stop()
	_slide_player = audio.play_at(slide_sound, body.global_position, footstep_volume_db, 1.0, true, sound_library)


func _on_slide_ended() -> void:
	if _slide_player != null and is_instance_valid(_slide_player):
		_slide_player.stop()
	_slide_player = null


func _pick_sound(table: Dictionary, surface: String) -> String:
	var names: Array = table.get(surface, []) if table.has(surface) else []
	if names.is_empty():
		names = table.get(default_surface, [])
	if names.is_empty():
		return ""
	return str(names[_rng.randi_range(0, names.size() - 1)])


func _play(sound: String, pos: Vector3, volume_db: float) -> void:
	if audio == null:
		return
	var pitch: float = 1.0 + _rng.randf_range(-random_pitch, random_pitch)
	audio.play_at(sound, pos, volume_db, pitch, false, sound_library)
