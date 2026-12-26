class_name GdlXonoticAdapter
extends RefCounted
## Glue between Xonotic data/conventions and Godot 4.
##   - unit conversion (1 Xonotic unit = 1/32 m)
##   - Quake (Z-up, X forward) <-> Godot (Y-up, -Z forward) vector conversion
##   - input map registration (the controls the demo and all GdlPlayer nodes expect)
##   - material creation from material dictionaries
##   - GLB model loading with the right scale
##   - asset path helpers for the library folders

const SCALE := 0.03125
const MODELS_DIR := "res://3D Models & Assets/xonotic/models/"
const ENV_TEX_DIR := "res://Materials & Textures/xonotic/env/"
const TEX_DIR := "res://Materials & Textures/xonotic/textures/"

## Input actions used by GdlPlayer and GdlHud.
const INPUT_ACTIONS := {
	"gdl_forward": [KEY_W, KEY_UP],
	"gdl_back": [KEY_S, KEY_DOWN],
	"gdl_left": [KEY_A, KEY_LEFT],
	"gdl_right": [KEY_D, KEY_RIGHT],
	"gdl_jump": [KEY_SPACE],
	"gdl_crouch": [KEY_CTRL, KEY_C],
	"gdl_next_weapon": [KEY_E],
	"gdl_prev_weapon": [KEY_Q],
	"gdl_weapon_1": [KEY_1], "gdl_weapon_2": [KEY_2], "gdl_weapon_3": [KEY_3],
	"gdl_weapon_4": [KEY_4], "gdl_weapon_5": [KEY_5], "gdl_weapon_6": [KEY_6],
	"gdl_weapon_7": [KEY_7], "gdl_weapon_8": [KEY_8], "gdl_weapon_9": [KEY_9],
	"gdl_weapon_0": [KEY_0],
	"gdl_fire": [], "gdl_alt_fire": [],
	"gdl_use": [KEY_E],
	"gdl_sprint": [KEY_SHIFT],
	"gdl_respawn": [KEY_R],
}


static func u(xonotic_units: float) -> float:
	return xonotic_units * SCALE


static func from_u(meters: float) -> float:
	return meters / SCALE


## Xonotic/Quake space (X forward, Y left, Z up) -> Godot (X right, Y up, Z back).
static func quake_to_godot(v: Vector3) -> Vector3:
	return Vector3(-v.y, v.z, -v.x)


## Godot -> Xonotic/Quake space.
static func godot_to_quake(v: Vector3) -> Vector3:
	return Vector3(-v.z, -v.x, v.y)


## Register every "gdl_*" input action if it does not exist yet.  Safe to call twice.
## Mouse buttons are bound to gdl_fire (left) and gdl_alt_fire (right); the demo also
## binds number keys 1..9 to the weapon selection actions.
static func register_input_map() -> int:
	var created := 0
	for action in INPUT_ACTIONS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.3)
			created += 1
		for key in INPUT_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)
	for action in ["gdl_fire", "gdl_alt_fire"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.3)
			created += 1
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT if action == "gdl_fire" else MOUSE_BUTTON_RIGHT
		if not InputMap.action_has_event(action, mb):
			InputMap.action_add_event(action, mb)
	if not InputMap.action_has_event("gdl_next_weapon", InputEventMouseButton.new()):
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		InputMap.action_add_event("gdl_next_weapon", wheel)
	return created


## Build a Godot material from a simple description:
## {albedo: Color, emission: Color, emission_energy: float, roughness: float, metallic: float,
##  unshaded: bool, transparent: bool, cull_disabled: bool}
static func make_material(desc: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = desc.get("albedo", Color.WHITE)
	m.roughness = float(desc.get("roughness", 0.8))
	m.metallic = float(desc.get("metallic", 0.0))
	if desc.has("emission"):
		m.emission_enabled = true
		m.emission = desc["emission"]
		m.emission_energy_multiplier = float(desc.get("emission_energy", 1.0))
	if bool(desc.get("unshaded", false)):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if bool(desc.get("transparent", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if bool(desc.get("cull_disabled", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if desc.has("albedo_texture") and ResourceLoader.exists(desc["albedo_texture"]):
		m.albedo_texture = load(desc["albedo_texture"])
	if desc.has("normal_texture") and ResourceLoader.exists(desc["normal_texture"]):
		m.normal_enabled = true
		m.normal_texture = load(desc["normal_texture"])
	if desc.has("uv_scale"):
		m.uv1_scale = desc["uv_scale"]
	return m


## Load a GLB model converted from Xonotic and wrap it in a Node3D with the correct
## real-world scale (1 unit = 1/32 m) and the Xonotic model orientation (+X forward).
## Returns null if the file is missing.  `as_visual_root` adds the orientation fix.
static func load_model(file_name: String, scale_units: bool = true, as_visual_root: bool = true) -> Node3D:
	var path := file_name if file_name.begins_with("res://") else MODELS_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	if as_visual_root:
		var root := Node3D.new()
		root.name = inst.name
		root.add_child(inst)
		inst.scale = Vector3.ONE * (SCALE if scale_units else 1.0)
		inst.rotation_degrees = Vector3(0.0, -90.0, 0.0)
		return root
	if scale_units:
		inst.scale = Vector3.ONE * SCALE
	return inst


## List the converted model GLBs.
static func list_models() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(MODELS_DIR)
	if d == null:
		return out
	for fn in d.get_files():
		if fn.ends_with(".glb"):
			out.append(fn)
	out.sort()
	return out


## Resolve a Xonotic env texture name ("floor_clang01") to a res:// path ("" if missing).
static func env_texture(name: String, kind: String = "albedo") -> String:
	var fn := name
	if kind == "normal":
		fn = name + "_norm"
	var cands := [ENV_TEX_DIR + fn + ".png", TEX_DIR + fn + ".png", TEX_DIR + fn + ".tga.png"]
	for c in cands:
		if ResourceLoader.exists(c):
			return c
	return ""
