extends Node3D
## GDL Demo Arena: a playable deathmatch scene built at runtime from library systems.
##
## Start it with F6 / run the project (main scene).  Controls:
##   WASD move, SPACE jump, CTRL crouch, LMB fire, RMB alt fire, mouse look,
##   wheel / 1..9 weapons, E next weapon, R respawn, ESC release mouse.
##
## Everything here is assembled from the library:
##   Character Controllers (GdlPlayer, GdlPlayerMovement, GdlCameraController)
##   Weapons & Combat (GdlWeaponSystem, GdlProjectile) + Core Systems (GdlCombatant)
##   AI (GdlBotBrain, GdlWaypointGraph), Animations (GdlAnimDriver)
##   VFX (GdlVfx), Audio (GdlAudioManager), UI & HUD (GdlHud)
##   Materials & Textures + Shaders & Lighting (arena grid shader, Xonotic textures)
##   Godot Adapters (GdlXonoticAdapter input map, materials, models)

const ARENA_HALF := 20.0
const WALL_HEIGHT := 4.5
const BOT_COUNT := 2

@export var human_plays: bool = true
@export var spawn_bots: bool = true
@export var use_models: bool = true

var player: GdlPlayer
var bots: Array = []
var brains: Array = []
var vfx: GdlVfx
var audio: GdlAudioManager
var hud: GdlHud
var graph: GdlWaypointGraph
var world_env: WorldEnvironment
var weapon_order: Array = []
var match_time: float = 0.0
var _respawn_timers: Dictionary = {}


func _ready() -> void:
	GdlXonoticAdapter.register_input_map()
	_build_environment()
	_build_arena()
	_build_systems()
	_spawn_player()
	if spawn_bots:
		_spawn_bots()
	_build_hud()


# -----------------------------------------------------------------------------
# Environment & lighting
# -----------------------------------------------------------------------------
func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.48, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.12, 0.18)
	env.fog_density = 0.006
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sun.light_color = Color(0.86, 0.90, 1.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	# warm accent lights to give the metal textures some contrast
	for i in range(4):
		var l := OmniLight3D.new()
		l.position = Vector3(-12.0 + 8.0 * i, 3.2, -10.0 + (i % 2) * 20.0)
		l.light_color = Color(1.0, 0.72, 0.42) if i % 2 == 0 else Color(0.45, 0.7, 1.0)
		l.light_energy = 1.6
		l.omni_range = 14.0
		l.shadow_enabled = false
		add_child(l)


func _floor_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := load("res://Shaders & Lighting/gdl_arena_grid.gdshader") as Shader
	m.shader = sh
	var albedo := GdlXonoticAdapter.env_texture("floor_clang01", "albedo")
	var normal := GdlXonoticAdapter.env_texture("floor_clang01", "normal")
	if albedo != "":
		m.set_shader_parameter("albedo_tex", load(albedo))
	if normal != "":
		m.set_shader_parameter("normal_tex", load(normal))
	m.set_shader_parameter("tile_size", 4.0)
	m.set_shader_parameter("grid_size", 2.0)
	return m


func _wall_material(tex_name: String = "wall_metal01") -> StandardMaterial3D:
	var albedo := GdlXonoticAdapter.env_texture(tex_name, "albedo")
	var normal := GdlXonoticAdapter.env_texture(tex_name, "normal")
	var desc := {"albedo": Color(0.72, 0.74, 0.80), "roughness": 0.6, "metallic": 0.35, "uv_scale": Vector3(2, 2, 1)}
	if albedo != "":
		desc["albedo_texture"] = albedo
	if normal != "":
		desc["normal_texture"] = normal
	return GdlXonoticAdapter.make_material(desc)


func _add_box(pos: Vector3, size: Vector3, mat: Material, body_name: String = "Box", collide: bool = true) -> StaticBody3D:
	var mi := MeshInstance3D.new()
	mi.name = body_name + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if not collide:
		return null
	var sb := StaticBody3D.new()
	sb.name = body_name
	sb.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)
	return sb


func _build_arena() -> void:
	# floor (top at y = 0)
	_add_box(Vector3(0, -0.5, 0), Vector3(ARENA_HALF * 2.0, 1.0, ARENA_HALF * 2.0), _floor_material(), "Floor")
	# outer walls
	var wall_mat := _wall_material("wall_metal01")
	var t := 1.0
	var h := WALL_HEIGHT
	_add_box(Vector3(0, h * 0.5, -ARENA_HALF - t * 0.5), Vector3(ARENA_HALF * 2.0 + t * 2.0, h, t), wall_mat, "WallNorth")
	_add_box(Vector3(0, h * 0.5, ARENA_HALF + t * 0.5), Vector3(ARENA_HALF * 2.0 + t * 2.0, h, t), wall_mat, "WallSouth")
	_add_box(Vector3(-ARENA_HALF - t * 0.5, h * 0.5, 0), Vector3(t, h, ARENA_HALF * 2.0), wall_mat, "WallWest")
	_add_box(Vector3(ARENA_HALF + t * 0.5, h * 0.5, 0), Vector3(t, h, ARENA_HALF * 2.0), wall_mat, "WallEast")
	# cover crates
	var crate_mat := _wall_material("wall_bplate06")
	_add_box(Vector3(-6, 0.75, -2), Vector3(2.0, 1.5, 2.0), crate_mat, "Crate1")
	_add_box(Vector3(6, 0.75, -4), Vector3(2.0, 1.5, 2.0), crate_mat, "Crate2")
	_add_box(Vector3(0, 0.5, -12), Vector3(6.0, 1.0, 2.0), crate_mat, "LowWall")
	_add_box(Vector3(-10, 0.5, 6), Vector3(2.0, 1.0, 6.0), crate_mat, "LowWall2")
	# 0.5 m step (step-up) and a jump pad platform (1.1 m high, reachable by jump)
	_add_box(Vector3(-2.5, 0.25, 4.0), Vector3(2.0, 0.5, 2.0), _wall_material("trim_baseboard"), "Step")
	_add_box(Vector3(9.0, 0.55, 8.0), Vector3(4.0, 1.1, 4.0), _wall_material("panel_metal01c"), "Platform")
	# pillars
	var pil_mat := _wall_material("wall_bplate06")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box(Vector3(sx * 13.0, 2.25, sz * 13.0), Vector3(1.6, 4.5, 1.6), pil_mat, "Pillar")


# -----------------------------------------------------------------------------
# Systems
# -----------------------------------------------------------------------------
func _build_systems() -> void:
	audio = GdlAudioManager.new()
	audio.name = "AudioManager"
	add_child(audio)
	vfx = GdlVfx.new()
	vfx.name = "Vfx"
	add_child(vfx)
	vfx.load_presets()
	graph = GdlWaypointGraph.rectangle(14.0, 14.0, 4, 0.0)


func _wire_weapons(p: GdlPlayer) -> void:
	p.weapons.vfx_explosion = Callable(vfx, "explode")
	p.weapons.vfx_impact = Callable(vfx, "impact")
	p.weapons.vfx_muzzle = Callable(vfx, "muzzle")
	p.weapons.vfx_muzzle_named = Callable(vfx, "weapon_muzzle")
	p.weapons.vfx_trail = Callable(vfx, "weapon_trail")
	p.weapons.audio_play = Callable(audio, "play_at")


func _spawn_player() -> void:
	player = GdlPlayer.new()
	player.name = "Player"
	player.display_name = "You"
	player.team = 0
	player.human_control = human_plays
	player.use_model = use_models
	player.position = Vector3(0.0, 0.05, 8.0)
	add_child(player)
	player.camera_controller.camera.current = true
	player.camera_controller.set_look(0.0, 0.0)
	_wire_weapons(player)
	player.died.connect(_on_fighter_died)
	_refresh_weapon_order()


func _refresh_weapon_order() -> void:
	weapon_order = player.weapons.owned.keys()
	weapon_order.sort()


func _spawn_bots() -> void:
	var spots := [Vector3(-7.0, 0.05, -8.0), Vector3(7.0, 0.05, -9.0), Vector3(0.0, 0.05, -14.0), Vector3(-12.0, 0.05, 2.0)]
	for i in range(BOT_COUNT):
		var b := GdlPlayer.new()
		b.name = "Bot%d" % (i + 1)
		b.display_name = "Bot %s" % char(65 + i)
		b.team = 1
		b.human_control = false
		b.use_model = use_models
		b.position = spots[i % spots.size()]
		add_child(b)
		b.camera_controller.set_look(PI, 0.0)
		_wire_weapons(b)
		b.died.connect(_on_fighter_died)
		bots.append(b)
		var brain := GdlBotBrain.new()
		brain.name = "Brain%d" % (i + 1)
		add_child(brain)
		brain.aim_error_deg = 3.5 + i * 1.5
		brain.reaction_time = 0.35 + i * 0.1
		brain.setup(b, graph)
		brains.append(brain)


func _build_hud() -> void:
	hud = GdlHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.bind(player)
	hud.notify("Welcome to the GDL Demo Arena", Color(0.6, 0.9, 1.0))


# -----------------------------------------------------------------------------
# Round logic
# -----------------------------------------------------------------------------
func _on_fighter_died(who: GdlPlayer, _info: GdlDamageInfo) -> void:
	# respawn after 2.5 seconds; the Timer is a child of the arena, so it is freed
	# together with the arena (no pending call to a freed player).
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 2.5
	add_child(timer)
	timer.timeout.connect(_on_respawn_timeout.bind(timer, who))
	timer.start()


func _on_respawn_timeout(timer: Timer, who: GdlPlayer) -> void:
	timer.queue_free()
	_respawn(who)


func _respawn(who: GdlPlayer) -> void:
	if not is_instance_valid(who):
		return
	var spots := [Vector3(0.0, 0.05, 8.0), Vector3(-7.0, 0.05, -8.0), Vector3(7.0, 0.05, -9.0), Vector3(0.0, 0.05, -14.0)]
	var spot: Vector3 = spots[randi() % spots.size()]
	who.respawn(Transform3D(Basis.IDENTITY, spot))
	who.combatant.health = 100.0
	who.combatant.armor = 0.0
	if who == player and hud != null:
		hud.notify("Respawned", Color(0.7, 1.0, 0.7))


## Start (or restart) an automated match for tests / profiling: bots fight each other
## and the player stands still with human control disabled.
func run_automated(seconds: float) -> Dictionary:
	human_plays = false
	player.human_control = false
	var t := 0.0
	var frames := 0
	var wall0 := Time.get_ticks_usec()
	var effects0 := vfx.effects_spawned
	var sounds0 := audio.played_count
	var bots_hit := 0
	while t < seconds:
		await get_tree().physics_frame
		if not is_instance_valid(self):
			break
		t += get_physics_process_delta_time()
		frames += 1
		if not player.is_alive():
			_respawn(player)
	var wall_us := Time.get_ticks_usec() - wall0
	return {
		"seconds": t, "frames": frames,
		"game_avg_frame_ms": 1000.0 * t / maxf(1.0, float(frames)),
		"wall_ms_per_frame": wall_us / 1000.0 / maxf(1.0, float(frames)),
		"effects": vfx.effects_spawned - effects0, "sounds": audio.played_count - sounds0,
		"player_health": player.combatant.health, "player_alive": player.combatant.alive,
		"player_damage_taken": player.combatant.damage_taken, "player_deaths": player.combatant.deaths,
		"bot_states": brains.map(func(br): return br.state), "bot_shots": brains.map(func(br): return br.shots_fired),
		"effects_total": vfx.effects_spawned, "sounds_total": audio.played_count,
		"node_count": get_tree().get_node_count(), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
	}


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var kc: int = event.keycode
		if kc == KEY_ESCAPE:
			player.set_mouse_captured(false)
		elif kc == KEY_F1:
			hud.show_help = not hud.show_help
		elif kc == KEY_R:
			if not player.is_alive():
				_respawn(player)
		elif kc >= KEY_1 and kc <= KEY_9:
			var i2: int = kc - KEY_1
			if i2 < weapon_order.size():
				player.weapons.select_weapon(weapon_order[i2])
		elif kc == KEY_0 and weapon_order.size() >= 10:
			player.weapons.select_weapon(weapon_order[9])
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and human_plays:
			player.set_mouse_captured(true)
