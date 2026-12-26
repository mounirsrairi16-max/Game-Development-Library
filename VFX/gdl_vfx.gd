class_name GdlVfx
extends Node3D
## Data-driven runtime visual effects for GDL (Godot 4).
##
## One effect = one named entry in data/vfx_library.json.  Each effect is a list
## of emitters evaluated at runtime:
##   flash      additive camera-facing shader quad          (MeshInstance3D)
##   shockwave  additive expanding ring shader              (MeshInstance3D)
##   particles  GPUParticles3D + ParticleProcessMaterial    (additive or mixed shader)
##   decal      Decal with a runtime-generated scorch/burn/splat/bullet texture
##   light      OmniLight3D flash
##   beam       additive shader cylinder
## Every effect is spawned by NAME:  vfx.play("explosion_rocket", pos, normal)
## Red Eclipse 2 names (FX_P_ROCKET_DESTROY, FX_W_MUZZLE1, ...) resolve through
## data/re2_vfx_catalog.json; legacy Xonotic preset names resolve through
## data/vfx_library.json "aliases".  The old API (explode / impact / muzzle /
## sparks / beam / play_preset) is kept and now runs on the same emitters.
##
## Quality levels (0 low, 1 medium, 2 high) scale particle amounts and gate
## decals, lights, shockwaves and trails (see "quality" in the library file).

const PRESETS_PATH := "res://data/effects.json"
const LIBRARY_PATH := "res://data/vfx_library.json"
const CATALOG_PATH := "res://data/re2_vfx_catalog.json"
const SHADER_GLOW := "res://VFX/vfx_glow.gdshader"
const SHADER_SHOCK := "res://VFX/vfx_shockwave.gdshader"
const SHADER_PARTICLE_ADD := "res://VFX/vfx_particle_add.gdshader"
const SHADER_PARTICLE_MIX := "res://VFX/vfx_particle_mix.gdshader"
const SHADER_BEAM := "res://VFX/vfx_beam.gdshader"

@export var enabled: bool = true
## 0 = low, 1 = medium, 2 = high.
@export_enum("Low", "Medium", "High") var quality_level: int = 2
@export var light_enabled: bool = true
## Kept for compatibility; _apply_quality() overwrites it from the library.
@export var max_active: int = 160
@export var explosion_duration: float = 0.38
@export var flash_duration: float = 0.09
@export var base_emission: float = 6.0

var presets: Dictionary = {}
var library: Dictionary = {}
var effects: Dictionary = {}
var aliases: Dictionary = {}
var catalog_aliases: Dictionary = {}
var weapon_muzzles: Dictionary = {}
var weapon_trails: Dictionary = {}
var quality_levels: Array = ["low", "medium", "high"]
var quality_table: Dictionary = {}
var quality_cfg: Dictionary = {}
# Debug / capture time multiplier applied to visuals and particles. 1.0 = normal.
@export var speed_scale: float = 1.0
var active_effects: Array = []
# transient visuals (flash / shockwave / beam / light) driven in _process so
# they share the engine time scale with particles.
var _anims: Array = []
var effects_spawned: int = 0

var _shader_cache: Dictionary = {}
var _decal_texture_cache: Dictionary = {}
var _trails: Array = []


func _ready() -> void:
	if presets.is_empty():
		load_presets()
	if effects.is_empty():
		load_library()
	_apply_quality()


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------
func load_presets(path: String = PRESETS_PATH) -> int:
	presets.clear()
	if not FileAccess.file_exists(path):
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		var d: Dictionary = parsed
		var p: Variant = d.get("presets", {})
		if typeof(p) == TYPE_DICTIONARY:
			presets = p
	return presets.size()


## Load data/vfx_library.json + the RE2 alias table.  Returns the effect count.
func load_library(path: String = LIBRARY_PATH) -> int:
	effects.clear()
	aliases.clear()
	weapon_muzzles.clear()
	weapon_trails.clear()
	library = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			library = parsed
	var eff: Variant = library.get("effects", {})
	if typeof(eff) == TYPE_DICTIONARY:
		effects = eff
	# optional per-group effect files (data/vfx_effects_N.json) merged in order
	var split_list: Variant = library.get("effects_split", [])
	if typeof(split_list) == TYPE_ARRAY:
		for sp in split_list:
			var spath: String = str(sp)
			if not FileAccess.file_exists(spath):
				continue
			var sparsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(spath))
			if typeof(sparsed) == TYPE_DICTIONARY:
				var se: Variant = (sparsed as Dictionary).get("effects", {})
				if typeof(se) == TYPE_DICTIONARY:
					for sk in (se as Dictionary).keys():
						effects[sk] = (se as Dictionary)[sk]
	var al: Variant = library.get("aliases", {})
	if typeof(al) == TYPE_DICTIONARY:
		aliases = al
	var wm: Variant = library.get("weapon_muzzle", {})
	if typeof(wm) == TYPE_DICTIONARY:
		weapon_muzzles = wm
	var wt: Variant = library.get("weapon_trail", {})
	if typeof(wt) == TYPE_DICTIONARY:
		weapon_trails = wt
	var ql: Variant = library.get("quality_levels", ["low", "medium", "high"])
	if typeof(ql) == TYPE_ARRAY:
		quality_levels = ql
	var qt: Variant = library.get("quality", {})
	if typeof(qt) == TYPE_DICTIONARY:
		quality_table = qt
	catalog_aliases.clear()
	if FileAccess.file_exists(CATALOG_PATH):
		var cat_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
		if typeof(cat_parsed) == TYPE_DICTIONARY:
			var cat: Dictionary = cat_parsed
			var list: Variant = cat.get("effects", [])
			if typeof(list) == TYPE_ARRAY:
				for e in list:
					if typeof(e) == TYPE_DICTIONARY:
						var ed: Dictionary = e
						var mapped: String = str(ed.get("mapped_effect", ""))
						var nm: String = str(ed.get("name", ""))
						if nm != "" and mapped != "" and mapped != "sound_only" and effects.has(mapped):
							catalog_aliases[nm] = mapped
	_apply_quality()
	return effects.size()


## Number of named Godot effects in the library.
func effect_count() -> int:
	return effects.size()


func _apply_quality() -> void:
	quality_level = clampi(quality_level, 0, maxi(0, quality_levels.size() - 1))
	var qname: String = str(quality_levels[quality_level]) if quality_levels.size() > 0 else "high"
	var cfg: Variant = quality_table.get(qname, {})
	quality_cfg = cfg if typeof(cfg) == TYPE_DICTIONARY else {}
	max_active = int(quality_cfg.get("max_active", 160))


func set_quality_level(level: int) -> void:
	quality_level = level
	_apply_quality()


func quality_name() -> String:
	if quality_levels.size() == 0:
		return "high"
	return str(quality_levels[clampi(quality_level, 0, quality_levels.size() - 1)])


## Particle count multiplier for the current quality (low 0.4 / medium 0.75 / high 1.0).
func quality_scale() -> float:
	if quality_cfg.is_empty() and not quality_table.is_empty():
		_apply_quality()
	return float(quality_cfg.get("particle_scale", 1.0))


func _capability(cap: String) -> bool:
	if quality_cfg.is_empty():
		return true
	return bool(quality_cfg.get(cap, true))


## Resolve a Godot effect name, legacy alias or Red Eclipse 2 effect name.
func resolve_name(effect_name: String) -> String:
	if effects.is_empty():
		load_library()
	if effects.has(effect_name):
		return effect_name
	if aliases.has(effect_name):
		return str(aliases[effect_name])
	if catalog_aliases.has(effect_name):
		return str(catalog_aliases[effect_name])
	if catalog_aliases.has(effect_name.to_upper()):
		return str(catalog_aliases[effect_name.to_upper()])
	if effects.has(effect_name.to_lower()):
		return effect_name.to_lower()
	return ""


# ---------------------------------------------------------------------------
# Registry / lifetime
# ---------------------------------------------------------------------------
func _register(node: Node3D, duration: float) -> void:
	active_effects.append({"ref": weakref(node), "t": duration})
	effects_spawned += 1
	while active_effects.size() > maxi(1, max_active):
		var oldest: Dictionary = active_effects.pop_front()
		var old_ref: WeakRef = oldest["ref"]
		var old_node: Node3D = old_ref.get_ref() as Node3D
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()


## Free every live effect and trail immediately (used by the showcase / tests).
func clear_all() -> void:
	for rec in active_effects:
		if typeof(rec) == TYPE_DICTIONARY:
			var w: WeakRef = rec["ref"]
			var n: Node3D = w.get_ref() as Node3D
			if n != null and is_instance_valid(n):
				n.queue_free()
	active_effects.clear()
	_anims.clear()
	for ch in get_children():
		if ch is Decal:
			ch.queue_free()
	for trec in _trails:
		if typeof(trec) == TYPE_DICTIONARY:
			var tw: WeakRef = trec["node"]
			var tn: Node3D = tw.get_ref() as Node3D
			if tn != null and is_instance_valid(tn):
				tn.queue_free()
	_trails.clear()


func _process(dt: float) -> void:
	dt *= speed_scale
	var i: int = 0
	while i < active_effects.size():
		var rec: Dictionary = active_effects[i]
		rec["t"] = float(rec["t"]) - dt
		if float(rec["t"]) <= 0.0:
			var done_ref: WeakRef = rec["ref"]
			var done: Node3D = done_ref.get_ref() as Node3D
			if done != null and is_instance_valid(done):
				done.queue_free()
			active_effects.remove_at(i)
		else:
			i += 1
	var a: int = 0
	while a < _anims.size():
		var an: Dictionary = _anims[a]
		var anode: Node = an.get("node") as Node
		if anode == null or not is_instance_valid(anode):
			_anims.remove_at(a)
			continue
		an["t"] = float(an["t"]) + dt
		var dur: float = maxf(float(an["dur"]), 0.001)
		var k: float = clampf(float(an["t"]) / dur, 0.0, 1.0)
		match str(an["kind"]):
			"light":
				(anode as OmniLight3D).light_energy = float(an["base"]) * (1.0 - k * k)
			"flash":
				var fmat: ShaderMaterial = an["mat"]
				fmat.set_shader_parameter("fade", 1.0 - k * k)
				var grow: float = 1.0 + 0.35 * (1.0 - pow(1.0 - k, 3.0))
				(anode as Node3D).scale = Vector3.ONE * float(an["size"]) * grow
			"shock":
				(an["mat"] as ShaderMaterial).set_shader_parameter("progress", 1.0 - pow(1.0 - k, 3.0))
			"beam":
				(an["mat"] as ShaderMaterial).set_shader_parameter("fade", 1.0 - k * k)
		if k >= 1.0:
			_anims.remove_at(a)
		else:
			a += 1
	# trails follow a moving projectile; drop the ones whose carrier is gone
	var j: int = 0
	while j < _trails.size():
		var trec: Dictionary = _trails[j]
		var pref: WeakRef = trec["parent"]
		var pnode: Node3D = pref.get_ref() as Node3D
		if pnode == null or not is_instance_valid(pnode):
			var nref: WeakRef = trec["node"]
			var tnode: Node3D = nref.get_ref() as Node3D
			if tnode != null and is_instance_valid(tnode):
				tnode.queue_free()
			_trails.remove_at(j)
		else:
			j += 1


func _get_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path]
	var sh: Shader = null
	if ResourceLoader.exists(path):
		sh = load(path) as Shader
	_shader_cache[path] = sh
	return sh


func _shader_material(path: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_shader(path)
	for k in params.keys():
		m.set_shader_parameter(str(k), params[k])
	return m


# ---------------------------------------------------------------------------
# Public spawning API
# ---------------------------------------------------------------------------
## Play a named effect at a world position.
##   normal  surface normal (impacts, decals, ground shockwave, particle burst)
##   dir     aim / travel direction (muzzles, beams, directional particles)
##   scale_m uniform size multiplier
##   color_override  optional tint for emitters marked "tintable" (alpha 0 = off)
func play(effect_name: String, pos: Vector3, normal: Vector3 = Vector3.UP, dir: Vector3 = Vector3.ZERO,
		scale_m: float = 1.0, color_override: Color = Color(0.0, 0.0, 0.0, 0.0)) -> Node3D:
	if not enabled:
		return null
	var resolved: String = resolve_name(effect_name)
	if resolved == "":
		return null
	var def: Dictionary = effects[resolved]
	var emitters: Array = def.get("emitters", [])
	if emitters.is_empty():
		return null
	var nrm: Vector3 = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	var dr: Vector3 = dir.normalized() if dir.length() > 0.01 else Vector3.ZERO
	var s: float = maxf(scale_m, 0.01)
	var container := Node3D.new()
	container.name = "Fx_" + resolved
	add_child(container)
	container.global_position = pos
	var max_dur: float = 0.05
	for e in emitters:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var em: Dictionary = e
		var etype: String = str(em.get("type", ""))
		match etype:
			"light":
				if not (light_enabled and _capability("lights")):
					continue
				_build_light(em, container, s, color_override)
				max_dur = maxf(max_dur, float(em.get("duration", 0.2)))
			"flash":
				_build_flash(em, container, nrm, s, color_override)
				max_dur = maxf(max_dur, float(em.get("duration", 0.15)))
			"shockwave":
				if not _capability("shockwaves"):
					continue
				_build_shockwave(em, container, nrm, s)
				max_dur = maxf(max_dur, float(em.get("duration", 0.4)))
			"particles":
				_build_particles(em, container, nrm, dr, s, false, color_override)
				max_dur = maxf(max_dur, float(em.get("lifetime", 0.5)) + 0.15)
			"decal":
				if not _capability("decals"):
					continue
				var dc: Node3D = _build_decal(em, pos, nrm, s)
				if dc != null:
					var ddur: float = float(em.get("duration", 12.0))
					_register(dc, ddur + 0.05)
			"beam":
				if not _capability("beams"):
					continue
				var bd: Vector3 = dr if dr != Vector3.ZERO else nrm
				_build_beam(em, container, bd, s)
				max_dur = maxf(max_dur, float(em.get("duration", 0.12)))
			_:
				pass
	if container.get_child_count() == 0:
		container.free()
		return null
	_register(container, max_dur + 0.05)
	return container


## Attach a looping trail effect to a moving node (projectile).  The trail node
## is a child of `parent` and is freed when the parent is freed.
func attach_trail(parent_node: Node3D, effect_name: String, scale_m: float = 1.0) -> Node3D:
	if not enabled or parent_node == null or not is_instance_valid(parent_node):
		return null
	if not _capability("trails"):
		return null
	var resolved: String = resolve_name(effect_name)
	if resolved == "":
		return null
	var def: Dictionary = effects[resolved]
	var emitters: Array = def.get("emitters", [])
	var container := Node3D.new()
	container.name = "FxTrail_" + resolved
	parent_node.add_child(container)
	var s: float = maxf(scale_m, 0.01)
	for e in emitters:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var em: Dictionary = e
		if str(em.get("type", "")) != "particles":
			continue
		_build_particles(em, container, Vector3.UP, Vector3.ZERO, s, true, Color(0.0, 0.0, 0.0, 0.0))
	_trails.append({"node": weakref(container), "parent": weakref(parent_node)})
	effects_spawned += 1
	return container


## Pick the muzzle flash for a weapon id from data ("weapon_muzzle").
func weapon_muzzle(weapon_id: String, pos: Vector3, dir: Vector3, color: Color = Color(0.0, 0.0, 0.0, 0.0)) -> Node3D:
	if weapon_muzzles.is_empty() and effects.is_empty():
		load_library()
	var nm: String = str(weapon_muzzles.get(weapon_id, "muzzle_generic"))
	return play(nm, pos, Vector3.UP, dir, 1.0, color)


## Attach the projectile trail for a weapon id from data ("weapon_trail").
func weapon_trail(projectile: Node3D, weapon_id: String) -> Node3D:
	if weapon_trails.is_empty() and effects.is_empty():
		load_library()
	var nm: String = str(weapon_trails.get(weapon_id, ""))
	if nm == "":
		return null
	return attach_trail(projectile, nm)


# ---------------------------------------------------------------------------
# Emitter builders
# ---------------------------------------------------------------------------
func _override_color(em: Dictionary, color_override: Color) -> Color:
	var arr: Array = em.get("color", [1.0, 0.8, 0.5])
	var base := Color(float(arr[0]), float(arr[1]), float(arr[2]))
	if bool(em.get("tintable", false)) and color_override.a > 0.0:
		return Color(color_override.r, color_override.g, color_override.b, base.a)
	return base


func _build_light(em: Dictionary, parent: Node3D, s: float, color_override: Color) -> void:
	var l := OmniLight3D.new()
	l.light_color = _override_color(em, color_override)
	l.light_energy = float(em.get("energy", 6.0))
	l.omni_range = float(em.get("range", 12.0)) * maxf(s, 0.5)
	l.shadow_enabled = false
	l.position = _vec(em.get("offset", [0.0, 0.0, 0.0]))
	parent.add_child(l)
	var dur: float = maxf(float(em.get("duration", 0.3)), 0.02)
	_anims.append({"kind": "light", "node": l, "dur": dur, "base": l.light_energy, "t": 0.0})


func _build_flash(em: Dictionary, parent: Node3D, nrm: Vector3, s: float, color_override: Color) -> void:
	var col: Color = _override_color(em, color_override)
	var mat: ShaderMaterial = _shader_material(SHADER_GLOW, {"color": col, "fade": 1.0, "intensity": 1.6})
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# keep the quad clear of the surface so it is not clipped by the wall/floor plane
	mi.position = _vec(em.get("offset", [0.0, 0.0, 0.0])) + nrm * (0.1 + 0.08 * s)
	var size: float = maxf(float(em.get("size", 2.0)) * s, 0.02)
	mi.scale = Vector3.ONE * size
	parent.add_child(mi)
	var dur: float = maxf(float(em.get("duration", 0.15)), 0.02)
	_anims.append({"kind": "flash", "node": mi, "mat": mat, "dur": dur, "size": size, "t": 0.0})


func _build_shockwave(em: Dictionary, parent: Node3D, nrm: Vector3, s: float) -> void:
	var arr: Array = em.get("color", [1.0, 0.7, 0.4])
	var col := Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	var mat: ShaderMaterial = _shader_material(SHADER_SHOCK, {
		"color": col, "progress": 0.0, "thickness": clampf(float(em.get("thickness", 0.1)), 0.02, 0.4), "intensity": 1.7})
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = Basis(Quaternion(Vector3.UP, nrm))
	mi.position = nrm * 0.05 + _vec(em.get("offset", [0.0, 0.0, 0.0]))
	mi.scale = Vector3.ONE * maxf(float(em.get("radius", 4.0)) * s, 0.05)
	parent.add_child(mi)
	var dur: float = maxf(float(em.get("duration", 0.4)), 0.02)
	_anims.append({"kind": "shock", "node": mi, "mat": mat, "dur": dur, "t": 0.0})


func _build_particles(em: Dictionary, parent: Node3D, nrm: Vector3, dr: Vector3, s: float, loop: bool,
		color_override: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var qs: float = quality_scale()
	var base_amount: int = maxi(1, int(em.get("amount", 12)))
	var scaled: int = int(round(float(base_amount) * qs))
	if loop:
		scaled = maxi(3, scaled)
	p.amount = clampi(scaled, 1, 256)
	var life: float = maxf(float(em.get("lifetime", 0.6)), 0.05)
	p.lifetime = life
	p.one_shot = not loop
	p.explosiveness = 0.0 if loop else clampf(float(em.get("explosiveness", 0.9)), 0.0, 1.0)
	p.randomness = 0.35
	p.fixed_fps = 30
	p.speed_scale = speed_scale
	p.local_coords = not loop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30.0, -30.0, -30.0), Vector3(60.0, 60.0, 60.0))

	var col: Color = _override_color(em, color_override)
	var end_arr: Array = em.get("color_end", em.get("color", [1.0, 0.5, 0.2]))
	var end_col := Color(float(end_arr[0]), float(end_arr[1]), float(end_arr[2]))
	if bool(em.get("tintable", false)) and color_override.a > 0.0:
		end_col = Color(color_override.r * 0.55, color_override.g * 0.35, color_override.b * 0.25)
	var alpha: float = clampf(float(em.get("alpha", 1.0)), 0.0, 1.0)
	var additive: bool = bool(em.get("additive", true))

	var pm := ParticleProcessMaterial.new()
	var d: Vector3 = nrm
	match str(em.get("direction", "normal")):
		"dir":
			d = dr if dr != Vector3.ZERO else nrm
		"up":
			d = Vector3.UP
		_:
			d = nrm
	pm.direction = d
	pm.spread = clampf(float(em.get("spread", 180.0)), 0.0, 180.0)
	var vmin: float = float(em.get("speed_min", 2.0)) * s
	var vmax: float = float(em.get("speed_max", 6.0)) * s
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = maxf(vmax, vmin)
	pm.gravity = Vector3(0.0, float(em.get("gravity", -6.0)) * maxf(s, 0.5), 0.0)
	pm.damping_min = float(em.get("damping", 1.5))
	pm.damping_max = pm.damping_min
	var smin: float = maxf(float(em.get("size_min", 0.08)) * s, 0.005)
	var smax: float = maxf(float(em.get("size_max", 0.2)) * s, smin)
	pm.scale_min = smin
	pm.scale_max = smax
	pm.color = Color.WHITE
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
	var c_hot: Color = Color(minf(1.0, col.r * 1.12), minf(1.0, col.g * 1.12), minf(1.0, col.b * 1.12), alpha)
	grad.colors = PackedColorArray([
		Color(col.r, col.g, col.b, alpha * 0.9),
		c_hot,
		Color(end_col.r * 0.8, end_col.g * 0.8, end_col.b * 0.8, alpha * (0.8 if additive else 0.65)),
		Color(end_col.r, end_col.g, end_col.b, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	ramp.width = 64
	pm.color_ramp = ramp
	var grow: float = float(em.get("grow", 1.0))
	if absf(grow - 1.0) > 0.01:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(0.4, 1.0 + (grow - 1.0) * 0.45))
		curve.add_point(Vector2(1.0, maxf(grow, 0.05)))
		var curve_tex := CurveTexture.new()
		curve_tex.curve = curve
		pm.scale_curve = curve_tex
	p.process_material = pm

	var mat: ShaderMaterial
	if additive:
		mat = _shader_material(SHADER_PARTICLE_ADD, {"intensity": 2.0, "softness": 1.0})
	else:
		mat = _shader_material(SHADER_PARTICLE_MIX, {"density": 1.25})
	if mat != null:
		mat.render_priority = 1 if not additive else 0
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = nrm * float(em.get("offset", 0.03))
	parent.add_child(p)
	p.emitting = true
	return p


func _make_tween(node: Node) -> Tween:
	var tw := node.create_tween()
	tw.set_ignore_time_scale(false)
	return tw


func _vec(v: Variant) -> Vector3:
	if typeof(v) == TYPE_ARRAY:
		var a: Array = v
		if a.size() >= 3:
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _build_beam(em: Dictionary, parent: Node3D, direction: Vector3, s: float) -> void:
	var arr: Array = em.get("color", [0.5, 0.85, 1.0])
	var col := Color(float(arr[0]), float(arr[1]), float(arr[2]), 1.0)
	var length: float = maxf(float(em.get("length", 2.5)) * s, 0.05)
	var width: float = maxf(float(em.get("width", 0.08)) * s, 0.01)
	var mat: ShaderMaterial = _shader_material(SHADER_BEAM, {"color": col, "fade": 1.0, "intensity": 2.0})
	var cyl := CylinderMesh.new()
	cyl.top_radius = width * 0.5
	cyl.bottom_radius = width * 0.5
	cyl.height = length
	cyl.radial_segments = 8
	cyl.rings = 1
	cyl.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.basis = Basis(Quaternion(Vector3.UP, direction))
	mi.position = direction * (length * 0.5 + 0.02)
	parent.add_child(mi)
	var dur: float = maxf(float(em.get("duration", 0.12)), 0.02)
	_anims.append({"kind": "beam", "node": mi, "mat": mat, "dur": dur, "t": 0.0})


func _build_decal(em: Dictionary, pos: Vector3, nrm: Vector3, s: float) -> Decal:
	var tex_kind: String = str(em.get("texture", "scorch"))
	var tex: Texture2D = _decal_texture(tex_kind)
	if tex == null:
		return null
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = Vector3(maxf(float(em.get("w", 2.0)), 0.05) * s, 0.7, maxf(float(em.get("h", 2.0)), 0.05) * s)
	if typeof(em.get("size", null)) == TYPE_ARRAY:
		var sa: Array = em["size"]
		if sa.size() >= 2:
			d.size = Vector3(maxf(float(sa[0]) * s, 0.05), 0.7, maxf(float(sa[1]) * s, 0.05))
	var tarr: Array = em.get("tint", [0.06, 0.05, 0.045])
	var a: float = clampf(float(em.get("alpha", 0.85)), 0.0, 1.0)
	d.modulate = Color(float(tarr[0]), float(tarr[1]), float(tarr[2]), a)
	d.albedo_mix = 1.0
	d.normal_fade = 0.35
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.distance_fade_enabled = true
	d.distance_fade_begin = 45.0
	d.distance_fade_length = 15.0
	add_child(d)
	d.global_position = pos + nrm * float(em.get("offset", 0.25))
	d.global_transform.basis = Basis(Quaternion(Vector3.UP, nrm))
	var dur: float = maxf(float(em.get("duration", 12.0)), 0.2)
	var tw := _make_tween(d)
	tw.tween_interval(dur * 0.8)
	tw.tween_property(d, "modulate:a", 0.0, dur * 0.2)
	tw.tween_callback(d.queue_free)
	return d


## Runtime-generated decal mask (white RGB + alpha). Cached per kind.
func _decal_texture(kind: String) -> Texture2D:
	if _decal_texture_cache.has(kind):
		return _decal_texture_cache[kind]
	var size: int = 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind) & 0x7fffffff
	noise.frequency = 0.075
	noise.fractal_octaves = 2
	for y in range(size):
		var v: float = (float(y) + 0.5) / float(size) * 2.0 - 1.0
		for x in range(size):
			var u: float = (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var r: float = sqrt(u * u + v * v)
			var n: float = clampf(noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5, 0.0, 1.0)
			var a: float = 0.0
			match kind:
				"bullet":
					a = smoothstep(0.85, 0.15, r) * (0.35 + 0.65 * n)
					a *= 1.0 - smoothstep(0.22, 0.05, r) * 0.85
				"burn":
					a = smoothstep(0.95, 0.1, r) * (0.45 + 0.55 * n)
				"splat":
					var ang: float = atan2(v, u)
					var spikes: float = 0.72 + 0.28 * sin(ang * 5.0 + 1.3) * sin(ang * 3.0)
					a = smoothstep(spikes, spikes * 0.25, r) * (0.6 + 0.4 * n)
				_:
					a = smoothstep(0.95, 0.2, r) * (0.5 + 0.5 * n)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_decal_texture_cache[kind] = tex
	return tex


# ---------------------------------------------------------------------------
# Legacy API (kept for existing callers and tests, now on the new emitters)
# ---------------------------------------------------------------------------
## Expanding explosion at `pos`.  Returns the spawned effect container (or null).
func explode(pos: Vector3, radius: float, color: Color = Color(1.0, 0.6, 0.2), duration: float = -1.0) -> Node3D:
	if not enabled or radius <= 0.0:
		return null
	if effects.is_empty():
		load_library()
	var s: float = maxf(radius / 5.5, 0.1)
	var node: Node3D = play("explosion_rocket", pos, Vector3.UP, Vector3.ZERO, s, color)
	if node == null:
		# low quality without lights still keeps the flash/particles; nothing else to do
		return null
	return node


## Surface impact flash + sparks + decal at `pos` facing `normal`.
func impact(pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.9, 0.6)) -> Node3D:
	return play("impact_generic", pos, normal, Vector3.ZERO, 1.0, color)


## Muzzle flash at `pos` pointing along `dir`.
func muzzle(pos: Vector3, dir: Vector3, color: Color = Color(1.0, 0.8, 0.4)) -> Node3D:
	return play("muzzle_generic", pos, Vector3.UP, dir, 1.0, color)


## Legacy one-shot spark burst (CPUParticles3D, kept for API compatibility).
func sparks(pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.85, 0.5), count: int = 10) -> CPUParticles3D:
	if not enabled:
		return null
	if quality_cfg.is_empty():
		_apply_quality()
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = clampi(int(round(float(count) * quality_scale())), 1, 64)
	p.lifetime = 0.4
	p.explosiveness = 0.95
	p.direction = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0.0, -9.8, 0.0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.07
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = base_emission
	mat.vertex_color_use_as_albedo = false
	quad.material = mat
	p.mesh = quad
	p.color = color
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos + (normal.normalized() * 0.05 if normal.length() > 0.01 else Vector3.ZERO)
	p.emitting = true
	_register(p, p.lifetime + 0.4)
	return p


## Straight additive beam between two world points (tracer, arc, hook rope).
func beam(from: Vector3, to: Vector3, color: Color = Color(0.6, 0.8, 1.0), width: float = 0.06, duration: float = 0.12) -> Node3D:
	if not enabled:
		return null
	var length: float = from.distance_to(to)
	if length < 0.01:
		return null
	var dir: Vector3 = (to - from) / length
	var mat: ShaderMaterial = _shader_material(SHADER_BEAM, {"color": color, "fade": 1.0, "intensity": 2.0})
	var cyl := CylinderMesh.new()
	cyl.top_radius = width * 0.5
	cyl.bottom_radius = width * 0.5
	cyl.height = length
	cyl.radial_segments = 8
	cyl.rings = 1
	cyl.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.global_transform.basis = Basis(Quaternion(Vector3.UP, dir))
	var dur: float = maxf(duration, 0.02)
	_anims.append({"kind": "beam", "node": mi, "mat": mat, "dur": dur, "t": 0.0})
	_register(mi, dur + 0.05)
	return mi


## Play one of the legacy Xonotic presets from data/effects.json.  The preset
## is translated to the matching GDL library effect.  Returns false if the
## preset name is not in data/effects.json.
func play_preset(preset_name: String, pos: Vector3, normal: Vector3 = Vector3.UP, scale: float = 1.0) -> bool:
	if not enabled:
		return false
	if presets.is_empty():
		load_presets()
	var preset_v: Variant = presets.get(preset_name, null)
	if typeof(preset_v) != TYPE_DICTIONARY:
		return false
	var preset: Dictionary = preset_v
	var emitters: Array = preset.get("emitters", [])
	var xon_radius: float = 0.5
	for e in emitters:
		if typeof(e) == TYPE_DICTIONARY:
			var em: Dictionary = e
			if em.has("light_radius"):
				xon_radius = maxf(float(em.get("light_radius", 100.0)) * GdlUnits.SCALE * maxf(scale, 0.05), 0.3)
				break
	var target: String = resolve_name(preset_name)
	if target == "":
		target = "impact_generic"
	var s: float = 1.0
	if target.begins_with("explosion"):
		s = clampf(xon_radius / 5.5, 0.25, 2.0)
	elif target == "impact_generic":
		s = clampf(xon_radius / 0.8, 0.4, 1.5)
	else:
		s = clampf(xon_radius / 2.0, 0.5, 1.5)
	return play(target, pos, normal, Vector3.ZERO, s) != null
