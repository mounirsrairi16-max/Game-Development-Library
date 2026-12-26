extends Node3D
## VFX showcase: a lit arena with one labelled station per named GDL effect.
## Run normally (F6 / main scene override): cycles all effects automatically.
## Tests/Visual/vfx_capture.gd drives spawn_named() / clear_effects() to take
## windowed screenshots.
##
## Layout (camera at +Z looking toward -Z):
##   back wall  : surface impacts (decals + flashes)
##   row 1-2    : explosions on the floor
##   mid air    : muzzle flashes, beams
##   near floor : smoke, fire, utility effects, projectile trails

@export var auto_cycle: bool = true
@export var cycle_time: float = 2.2
@export var vfx_quality: int = 2

var vfx: GdlVfx
var camera: Camera3D
var sun: DirectionalLight3D
var effect_names: Array = []
var station_index: int = 0
var _timer: float = 0.0
var _carriers: Array = []
var _label_nodes: Array = []
var _player_nodes: Array = []
var _showcase_cam_xform: Transform3D

const STATIONS := {
	# explosions (floor, normal up)
	"explosion_rocket": {"pos": Vector3(-5.0, 0.1, -4.4), "scale": 0.82},
	"explosion_grenade": {"pos": Vector3(-2.5, 0.1, -4.4), "scale": 0.68},
	"explosion_hagar": {"pos": Vector3(0.0, 0.1, -4.4), "scale": 0.95},
	"explosion_mine": {"pos": Vector3(2.5, 0.1, -4.4), "scale": 0.72},
	"explosion_flak": {"pos": Vector3(5.0, 0.1, -4.4), "scale": 0.85},
	"explosion_energy": {"pos": Vector3(-3.6, 0.1, -1.3), "scale": 0.6},
	"explosion_trident": {"pos": Vector3(-1.2, 0.1, -1.3), "scale": 0.64},
	"explosion_acid": {"pos": Vector3(1.2, 0.1, -1.3), "scale": 0.7},
	"explosion_small": {"pos": Vector3(3.6, 0.1, -1.3), "scale": 0.8},
	# muzzle flashes (mid air, aimed at the back wall)
	"muzzle_pistol": {"pos": Vector3(-4.5, 2.9, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	"muzzle_shotgun": {"pos": Vector3(-1.5, 2.9, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.5},
	"muzzle_rifle": {"pos": Vector3(1.5, 2.9, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	"muzzle_energy": {"pos": Vector3(4.5, 2.9, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	"muzzle_plasma": {"pos": Vector3(-4.5, 1.5, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	"muzzle_flame": {"pos": Vector3(-1.5, 1.5, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	"muzzle_beam": {"pos": Vector3(1.5, 1.5, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.4},
	"muzzle_generic": {"pos": Vector3(4.5, 1.5, 0.3), "dir": Vector3(0, 0, -1), "scale": 1.6},
	# impacts (back wall at z = -7.8, normal +Z toward camera)
	"impact_bullet": {"pos": Vector3(-4.5, 3.0, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 2.0},
	"impact_pellet": {"pos": Vector3(-1.5, 3.0, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 2.0},
	"impact_energy": {"pos": Vector3(1.5, 3.0, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 1.9},
	"impact_electro": {"pos": Vector3(4.5, 3.0, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 1.9},
	"impact_water": {"pos": Vector3(-4.0, 1.5, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 2.1},
	"impact_blood": {"pos": Vector3(-1.2, 1.5, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 2.0},
	"impact_generic": {"pos": Vector3(1.8, 1.5, -7.78), "normal": Vector3(0, 0, 1), "dir": Vector3(0, 0, -1), "scale": 2.0},
	# smoke / fire / trails / utility near the camera side
	"smoke_puff": {"pos": Vector3(-5.2, 0.5, 2.0), "scale": 1.6},
	"fire_burn": {"pos": Vector3(-3.2, 0.35, 2.0), "scale": 1.25},
	"trail_rocket": {"pos": Vector3(-1.4, 3.0, 0.2), "dir": Vector3(0, 0, 1), "scale": 1.2, "trail": true, "travel": 3.2},
	"trail_energy": {"pos": Vector3(0.6, 3.1, 0.2), "dir": Vector3(0, 0, 1), "scale": 1.5, "trail": true, "travel": 3.2},
	"trail_smoke": {"pos": Vector3(2.6, 3.0, 0.2), "dir": Vector3(0, 0, 1), "scale": 1.2, "trail": true, "travel": 3.2},
	"beam_laser": {"pos": Vector3(4.2, 2.2, 2.4), "dir": Vector3(-1, 0, 0), "scale": 1.5},
	"pickup_sparkle": {"pos": Vector3(-5.2, 1.0, 5.2), "scale": 1.2},
	"spawn_glow": {"pos": Vector3(-3.2, 0.1, 5.4), "scale": 1.0},
	"player_jet": {"pos": Vector3(-1.2, 0.3, 5.4), "scale": 1.2},
	"drone_hover": {"pos": Vector3(0.8, 1.6, 5.2), "scale": 1.4},
	"light_flash": {"pos": Vector3(2.8, 1.7, 5.2), "scale": 1.6},
	"impact_energy_extra": {"pos": Vector3(4.8, 1.6, 5.0), "scale": 1.0},
}


func _ready() -> void:
	if not InputMap.has_action("gdl_forward"):
		GdlXonoticAdapter.register_input_map()
	_build_world()
	vfx = GdlVfx.new()
	vfx.name = "Vfx"
	vfx.quality_level = vfx_quality
	add_child(vfx)
	vfx.load_library()
	for k in STATIONS.keys():
		var nm: String = str(k)
		if vfx.effects.has(nm):
			effect_names.append(nm)
	effect_names.sort()
	_build_labels()
	_showcase_cam_xform = camera.global_transform


func _build_world() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.022, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.62)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.09, 0.14)
	env.fog_density = 0.006
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, 24.0, 0.0)
	sun.light_color = Color(0.82, 0.88, 1.0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	for i in range(4):
		var l := OmniLight3D.new()
		l.position = Vector3(-7.0 + 4.7 * i, 3.6, -2.0 + (i % 2) * 6.0)
		l.light_color = Color(1.0, 0.7, 0.42) if i % 2 == 0 else Color(0.45, 0.68, 1.0)
		l.light_energy = 1.1
		l.omni_range = 12.0
		l.shadow_enabled = false
		add_child(l)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.11, 0.12, 0.15)
	floor_mat.metallic = 0.35
	floor_mat.roughness = 0.55
	_add_box(Vector3(0.0, -0.25, -2.0), Vector3(18.0, 0.5, 18.0), floor_mat, "Floor")
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.26, 0.28, 0.32)
	wall_mat.metallic = 0.2
	wall_mat.roughness = 0.75
	_add_box(Vector3(0.0, 2.6, -8.0), Vector3(18.0, 5.2, 0.4), wall_mat, "BackWall")
	for sx in [-8.6, 8.6]:
		_add_box(Vector3(sx, 2.6, -3.0), Vector3(0.4, 5.2, 10.0), wall_mat, "SideWall")
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.25, 0.5, 0.75)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(0.3, 0.55, 0.9)
	trim_mat.emission_energy_multiplier = 1.2
	_add_box(Vector3(0.0, 0.02, -7.74), Vector3(18.0, 0.04, 0.08), trim_mat, "WallTrim")
	_add_box(Vector3(-8.35, 0.02, 1.0), Vector3(0.06, 0.04, 18.0), trim_mat, "TrimL")
	_add_box(Vector3(8.35, 0.02, 1.0), Vector3(0.06, 0.04, 18.0), trim_mat, "TrimR")
	# wall panel lines to judge decal placement
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.34, 0.36, 0.4)
	panel_mat.metallic = 0.3
	panel_mat.roughness = 0.6
	for px in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		_add_box(Vector3(px, 2.6, -7.77), Vector3(0.06, 5.0, 0.06), panel_mat, "PanelLine")
	for py in [2.25, 0.75]:
		_add_box(Vector3(0.0, py, -7.77), Vector3(17.0, 0.06, 0.06), panel_mat, "PanelLineH")

	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.fov = 58.0
	camera.near = 0.05
	camera.far = 200.0
	add_child(camera)
	camera.global_position = Vector3(0.0, 3.4, 9.0)
	camera.look_at(Vector3(0.0, 1.6, -2.2), Vector3.UP)
	camera.current = true


func _add_box(pos: Vector3, size: Vector3, mat: Material, n: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _build_labels() -> void:
	for k in effect_names:
		var nm: String = str(k)
		if nm == "impact_energy_extra":
			continue
		var st: Dictionary = STATIONS[nm]
		var p: Vector3 = st["pos"]
		# labels only for the floor rows; wall/mid-air labels overlapped in the overview
		var cat: String = str((vfx.effects.get(nm, {}) as Dictionary).get("category", ""))
		if cat != "explosion" and p.z < 1.0:
			continue
		var lbl := Label3D.new()
		lbl.name = "Label_" + nm
		lbl.text = nm
		lbl.font_size = 44
		lbl.pixel_size = 0.0042
		lbl.outline_size = 8
		lbl.modulate = Color(0.72, 0.84, 1.0, 0.95)
		lbl.outline_modulate = Color(0.02, 0.03, 0.05, 0.9)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.position = p + Vector3(0.0, 1.05 if p.z > -7.0 else -0.75, 0.0)
		lbl.position.y = clampf(lbl.position.y, 0.35, 4.0)
		add_child(lbl)
		_label_nodes.append(lbl)


## Restore the default overview camera.
func reset_camera() -> void:
	if camera == null:
		return
	camera.global_transform = _showcase_cam_xform
	camera.current = true


## Show/hide station labels (capture focuses per effect with labels off).
func set_labels_visible(on: bool) -> void:
	for l in _label_nodes:
		if l != null and is_instance_valid(l):
			l.visible = on


## Frame one station with the showcase camera (used for close-up captures).
## `distance` is measured along +Z from the station (camera on the viewer side).
func focus_camera(effect_name: String, distance: float = -1.0, height: float = -1.0) -> void:
	if camera == null:
		return
	var info: Dictionary = _station_for(effect_name)
	var pos: Vector3 = info["pos"]
	var dir: Vector3 = info["dir"]
	var sc: float = info["scale"]
	var dist: float = distance
	if dist <= 0.0:
		var category: String = str((vfx.effects.get(effect_name, {}) as Dictionary).get("category", "")) if vfx != null else ""
		match category:
			"explosion":
				dist = 4.0 + 3.0 * sc
			"impact":
				dist = 2.7
			"muzzle":
				dist = 2.0
			"trail":
				dist = 5.2
			"beam":
				dist = 5.0
			"smoke":
				dist = 4.8
			"fire":
				dist = 4.0
			_:
				dist = 3.6
	var target: Vector3 = pos + Vector3(0.0, 0.25, 0.0)
	if dir.x < -0.5:
		# horizontal beam: view it from the side/front
		camera.global_position = pos + Vector3(-1.8, 0.9, dist)
		target = pos + dir * 2.2 + Vector3(0.0, 0.0, 0.0)
	else:
		var h: float = height if height > 0.0 else (target.y + 1.1 if pos.y < 1.2 else target.y + 0.4)
		if pos.z < -7.0:
			h = target.y + 0.5
		camera.global_position = Vector3(pos.x, maxf(h, 0.8), pos.z + dist)
		if bool((info["st"] as Dictionary).get("trail", false)):
			target = pos + dir * 1.6 + Vector3(0.0, 0.15, 0.0)
			camera.global_position = Vector3(pos.x + 0.9, pos.y + 0.8, pos.z + dist)
	camera.look_at(target, Vector3.UP)
	camera.current = true


func _station_for(effect_name: String) -> Dictionary:
	var st: Dictionary = STATIONS.get(effect_name, {"pos": Vector3(0, 0.3, 1.5), "scale": 1.0})
	var pos: Vector3 = st.get("pos", Vector3(0, 0.3, 1.5))
	var normal: Vector3 = st.get("normal", Vector3.UP)
	var dir: Vector3 = st.get("dir", Vector3.ZERO)
	var sc: float = float(st.get("scale", 1.0))
	return {"pos": pos, "normal": normal, "dir": dir, "scale": sc, "st": st}


## Spawn one named effect at its station.  Returns the spawned node (or null).
func spawn_named(effect_name: String) -> Node3D:
	if vfx == null:
		return null
	var info: Dictionary = _station_for(effect_name)
	var pos: Vector3 = info["pos"]
	var normal: Vector3 = info["normal"]
	var dir: Vector3 = info["dir"]
	var sc: float = info["scale"]
	var st: Dictionary = info["st"]
	if bool(st.get("trail", false)):
		var carrier := Node3D.new()
		carrier.name = "Carrier_" + effect_name
		add_child(carrier)
		carrier.global_position = pos
		var trail: Node3D = vfx.attach_trail(carrier, effect_name, sc)
		if trail == null:
			carrier.queue_free()
			return null
		var travel: float = float(st.get("travel", 3.0))
		var end_pos: Vector3 = pos + (dir if dir.length() > 0.01 else Vector3(0, 0, 1)) * travel
		var tw := carrier.create_tween()
		tw.tween_property(carrier, "global_position", end_pos, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_interval(0.8)
		tw.tween_callback(carrier.queue_free)
		_carriers.append(carrier)
		return carrier
	var node: Node3D = vfx.play(effect_name, pos, normal, dir, sc)
	return node


func clear_effects() -> void:
	if vfx != null:
		vfx.clear_all()
	for c in _carriers:
		if c != null and is_instance_valid(c):
			c.queue_free()
	_carriers.clear()
	for p in _player_nodes:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_player_nodes.clear()
	if camera != null:
		camera.current = true


func _process(dt: float) -> void:
	if not auto_cycle or effect_names.is_empty() or vfx == null:
		return
	_timer -= dt
	if _timer <= 0.0:
		_timer = cycle_time
		_clear_transient()
		var nm: String = str(effect_names[station_index % effect_names.size()])
		station_index += 1
		spawn_named(nm)


func _clear_transient() -> void:
	if vfx != null:
		vfx.clear_all()
	for c in _carriers:
		if c != null and is_instance_valid(c):
			c.queue_free()
	_carriers.clear()


## Spawn a GdlPlayer to verify first-person body visibility.
## Returns {"player": node, "has_model": bool}.
func setup_player(first_person: bool) -> Dictionary:
	for p in _player_nodes:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_player_nodes.clear()
	var pl := GdlPlayer.new()
	pl.name = "ShowcasePlayer"
	pl.display_name = "Showcase"
	pl.human_control = first_person
	pl.use_model = true
	pl.human_control = first_person
	add_child(pl)
	pl.global_position = Vector3(0.0, 0.05, 2.6)
	_player_nodes.append(pl)
	pl.camera_controller.set_look(0.0, 0.0)
	if first_person:
		camera.current = false
		pl.camera_controller.camera.current = true
	else:
		pl.camera_controller.camera.current = false
		camera.global_transform = _showcase_cam_xform
		camera.global_position = Vector3(1.25, 1.55, 4.35)
		camera.look_at(Vector3(0.0, 0.95, 2.6), Vector3.UP)
		camera.current = true
	return {"player": pl, "has_model": pl.visual != null}
