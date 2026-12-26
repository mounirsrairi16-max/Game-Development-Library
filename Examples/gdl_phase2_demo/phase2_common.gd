extends RefCounted
## Shared helpers for the phase 2 demo scenes (room A and room B).


static func material(color: Color, roughness: float = 0.8, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if emission.a > 0.0 or emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func make_body(node_name: String, pos: Vector3, size: Vector3, color: Color, surface: String = "", roughness: float = 0.8) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = GdlPhysics.LAYER_WORLD
	body.collision_mask = 0
	if not surface.is_empty():
		body.set_meta("gdl_surface", surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.name = node_name + "_Mesh"
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = material(color, roughness)
	body.add_child(mesh)
	return body


## Adds a static box (collision + mesh) under parent and returns the body.
static func add_box(parent: Node, node_name: String, pos: Vector3, size: Vector3, color: Color, surface: String = "", roughness: float = 0.8) -> StaticBody3D:
	var body := make_body(node_name, pos, size, color, surface, roughness)
	parent.add_child(body)
	return body


## Adds a visual-only box under parent.
static func add_mesh(parent: Node, node_name: String, pos: Vector3, size: Vector3, color: Color, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	mesh.position = pos
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = material(color, 0.7, emission, emission_energy)
	parent.add_child(mesh)
	return mesh


## Adds a collision-only box as a child of an interactable / door / elevator.
static func add_collision_child(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.position = pos
	body.collision_layer = GdlPhysics.LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


static func build_environment(root: Node3D, bg_color: Color = Color("0c1826")) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6f8aa8")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-52.0, 32.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	root.add_child(sun)


## A glowing marker box (collectible look).
static func add_glow_box(parent: Node, node_name: String, pos: Vector3, size: Vector3, color: Color, emission_energy: float = 1.2) -> MeshInstance3D:
	return add_mesh(parent, node_name, pos, size, color, color, emission_energy)
