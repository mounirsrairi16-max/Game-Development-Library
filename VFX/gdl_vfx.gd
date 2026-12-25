class_name GdlVfx
extends Node3D
## Runtime visual effects for weapons (explosions, impacts, muzzle flashes, sparks,
## beams), built procedurally in Godot 4 (no external textures needed) and driven by
## Xonotic's effect presets in data/effects.json (parsed from effectinfo.txt).
##
## Each effect is a short-lived MeshInstance3D (+ optional OmniLight3D) animated with
## a Tween and freed automatically.  `active_effects` lets tests / profiling count
## live effects.

const PRESETS_PATH := "res://data/effects.json"

@export var enabled: bool = true
@export var max_active: int = 96
@export var light_enabled: bool = true
@export var explosion_duration: float = 0.38
@export var flash_duration: float = 0.09
@export var base_emission: float = 6.0

var presets: Dictionary = {}
var active_effects: Array = []
var effects_spawned: int = 0

static var _sphere_mesh: SphereMesh = null
static var _box_mesh: BoxMesh = null


func _ready() -> void:
	if presets.is_empty():
		load_presets()


func load_presets(path: String = PRESETS_PATH) -> int:
	presets.clear()
	if not FileAccess.file_exists(path):
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		presets = parsed.get("presets", {})
	return presets.size()


func _get_sphere() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.5
		_sphere_mesh.height = 1.0
		_sphere_mesh.radial_segments = 16
		_sphere_mesh.rings = 8
	return _sphere_mesh


func _get_box() -> BoxMesh:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
	return _box_mesh


func _make_material(color: Color, emission: float = -1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = base_emission if emission < 0.0 else emission
	m.no_depth_test = false
	return m


func _register(node: Node3D, duration: float) -> void:
	active_effects.append({"ref": weakref(node), "t": duration})
	effects_spawned += 1
	if active_effects.size() > max_active:
		var oldest = active_effects.pop_front()
		var old_node = oldest["ref"].get_ref()
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


func _process(dt: float) -> void:
	var i := 0
	while i < active_effects.size():
		active_effects[i]["t"] -= dt
		if active_effects[i]["t"] <= 0.0:
			var done = active_effects[i]["ref"].get_ref()
			if done != null and is_instance_valid(done):
				done.queue_free()
			active_effects.remove_at(i)
		else:
			i += 1


## Expanding additive sphere.  Returns the effect node (or null when disabled).
func explode(pos: Vector3, radius: float, color: Color = Color(1.0, 0.6, 0.2), duration: float = -1.0) -> MeshInstance3D:
	if not enabled or radius <= 0.0:
		return null
	var dur: float = explosion_duration if duration <= 0.0 else duration
	var mi := MeshInstance3D.new()
	mi.mesh = _get_sphere()
	mi.material_override = _make_material(Color(color.r, color.g, color.b, 0.85), base_emission * 1.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * (radius * 0.35)
	var mat: StandardMaterial3D = mi.material_override
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * (radius * 2.0), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	if light_enabled:
		_light(pos, color, radius * 5.0, 4.0, dur)
	_register(mi, dur + 0.05)
	return mi


func impact(pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.9, 0.6)) -> Node3D:
	if not enabled:
		return null
	# flat flash oriented to the surface + a few sparks
	var mi := MeshInstance3D.new()
	mi.mesh = _get_sphere()
	mi.material_override = _make_material(Color(color.r, color.g, color.b, 0.9))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos + normal * 0.03
	mi.scale = Vector3(0.28, 0.28, 0.08)
	if absf(normal.y) < 0.9:
		mi.look_at(mi.global_position - normal, Vector3.UP)
	var mat: StandardMaterial3D = mi.material_override
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.55, 0.55, 0.1), flash_duration * 1.5)
	tw.tween_property(mat, "albedo_color:a", 0.0, flash_duration * 1.5)
	tw.chain().tween_callback(mi.queue_free)
	_register(mi, flash_duration * 1.5 + 0.02)
	sparks(pos, normal, color, 6)
	return mi


func muzzle(pos: Vector3, dir: Vector3, color: Color = Color(1.0, 0.8, 0.4)) -> Node3D:
	if not enabled:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = _get_box()
	mi.material_override = _make_material(Color(color.r, color.g, color.b, 0.9))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	if dir.length() > 0.01 and absf(dir.normalized().y) < 0.98:
		mi.look_at(pos + dir.normalized(), Vector3.UP)
	mi.scale = Vector3(0.10, 0.10, 0.32)
	var mat: StandardMaterial3D = mi.material_override
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.04, 0.04, 0.5), flash_duration)
	tw.tween_property(mat, "albedo_color:a", 0.0, flash_duration)
	tw.chain().tween_callback(mi.queue_free)
	_register(mi, flash_duration + 0.02)
	return mi


func sparks(pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.85, 0.5), count: int = 10) -> CPUParticles3D:
	if not enabled:
		return null
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = clampi(int(count * quality_scale()), 1, 64)
	p.lifetime = 0.35
	p.explosiveness = 0.95
	p.direction = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.07
	p.mesh = _get_sphere()
	p.material_override = _make_material(color)
	add_child(p)
	p.global_position = pos + (normal.normalized() * 0.05 if normal.length() > 0.01 else Vector3.ZERO)
	p.emitting = true
	_register(p, p.lifetime + 0.7)
	return p


## Strength multiplier for particle counts (mirrors Xonotic's cl_particles_quality).
func quality_scale() -> float:
	return 1.0


## Straight additive beam between two points (Arc beam, tracer, hook rope).
func beam(from: Vector3, to: Vector3, color: Color = Color(0.6, 0.8, 1.0), width: float = 0.06, duration: float = 0.12) -> MeshInstance3D:
	if not enabled:
		return null
	var length := from.distance_to(to)
	if length < 0.01:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = _get_box()
	mi.material_override = _make_material(Color(color.r, color.g, color.b, 0.95), base_emission * 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	var dir := (to - from) / length
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	mi.look_at(mi.global_position + dir, up)
	mi.scale = Vector3(width, width, length)
	var mat: StandardMaterial3D = mi.material_override
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_callback(mi.queue_free)
	_register(mi, duration + 0.02)
	return mi


## Play a named preset from data/effects.json: uses its first emitter that has a light
## (light_color + light_radius) to spawn a light + glow sphere.  Returns false if the
## preset does not exist.
func play_preset(preset_name: String, pos: Vector3, normal: Vector3 = Vector3.UP, scale: float = 1.0) -> bool:
	if not enabled:
		return false
	if presets.is_empty():
		load_presets()
	var preset = presets.get(preset_name, null)
	if typeof(preset) != TYPE_DICTIONARY:
		return false
	var emitters: Array = preset.get("emitters", [])
	for em in emitters:
		if typeof(em) == TYPE_DICTIONARY and em.has("light_color"):
			var lc: Array = em["light_color"]
			var col := Color(float(lc[0]), float(lc[1]), float(lc[2]))
			var radius: float = float(em.get("light_radius", 100.0)) * GdlUnits.SCALE * scale
			var color_max: float = maxf(col.r, maxf(col.g, col.b))
			var norm_col := Color(col.r / color_max, col.g / color_max, col.b / color_max)
			_light(pos, norm_col, radius * 4.0, 3.0 * (0.5 + color_max * 0.25), 0.18)
			explode(pos, maxf(radius, 0.3), norm_col, 0.22 if float(em.get("count", 1.0)) > 0.0 else 0.2)
			return true
	# no light emitter: fall back to impact flash
	impact(pos, normal, Color(1.0, 0.9, 0.7))
	return true


func _light(pos: Vector3, color: Color, range_m: float, energy: float, duration: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, duration)
	tw.tween_callback(l.queue_free)

