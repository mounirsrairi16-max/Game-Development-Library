extends SceneTree
## GDL asset audit: loads every extracted asset in Godot 4.8 headless and writes
## Tests/asset_audit.json.  Run AFTER the project was imported once:
##   godot --headless --path <project> --import
##   godot --headless --path <project> -s Tests/check_assets.gd
## Exit code 0 = every asset loaded, 1 = at least one asset failed.

const MODELS_DIR := "res://3D Models & Assets/xonotic/models/"
const ORIGINAL_DIR := "res://3D Models & Assets/xonotic/original/"
const TEX_DIR := "res://Materials & Textures/xonotic/textures/"
const ENV_DIR := "res://Materials & Textures/xonotic/env/"
const SOUND_DIRS := ["res://Audio/xonotic/weapons", "res://Audio/xonotic/misc"]
const SHADER_DIR := "res://Shaders & Lighting/"
const ORIGINAL_SHADER_DIR := "res://Shaders & Lighting/xonotic_originals/"
const PROCESSED := ["png", "jpg", "jpeg", "glb", "gltf", "ogg", "wav", "mp3", "import"]

var problems: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _files(dir_path: String, ext: String = "") -> Array:
	var out: Array = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for fn in d.get_files():
		if ext == "" or fn.to_lower().ends_with(ext):
			out.append(fn)
	out.sort()
	return out


func _fail(msg: String) -> void:
	problems.append(msg)
	print("FAIL ", msg)


func _run() -> void:
	var report := {
		"engine": Engine.get_version_info().get("string", ""),
		"models": [], "textures": [], "env_textures": [], "sounds": [],
		"shaders": [], "original_shaders": [], "originals": [], "data": {}, "totals": {},
	}

	# ---- 3D models (GLB) -----------------------------------------------------------
	var model_files := _files(MODELS_DIR, ".glb")
	for fn in model_files:
		var path: String = MODELS_DIR + String(fn)
		var ps := load(path) as PackedScene
		if ps == null:
			_fail("GLB does not load: " + fn)
			continue
		var inst := ps.instantiate()
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		var surfaces := 0
		var verts := 0
		var tris := 0
		var skinned := false
		var materials: Dictionary = {}
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			if mi.skin != null:
				skinned = true
			for s in range(mi.mesh.get_surface_count()):
				surfaces += 1
				var arrays := mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				verts += v.size()
				var idx = arrays[Mesh.ARRAY_INDEX]
				if idx != null and idx.size() > 0:
					tris += int(idx.size()) / 3
				else:
					tris += v.size() / 3
				var mat := mi.mesh.surface_get_material(s)
				if mat != null:
					materials[mat.resource_name] = true
					if mat is BaseMaterial3D:
						var bm := mat as BaseMaterial3D
						if bm.albedo_texture == null:
							_fail("material has no albedo texture: %s (%s)" % [fn, mat.resource_name])
		var anims: Array = []
		var bones := 0
		for ap in inst.find_children("*", "AnimationPlayer", true, false):
			anims = (ap as AnimationPlayer).get_animation_list()
		for sk in inst.find_children("*", "Skeleton3D", true, false):
			bones = (sk as Skeleton3D).get_bone_count()
		var ok := meshes.size() > 0 and surfaces > 0 and verts > 0 and tris > 0 and materials.size() > 0
		if not ok:
			_fail("GLB is incomplete: %s (meshes=%d surfaces=%d verts=%d tris=%d materials=%d)" % [fn, meshes.size(), surfaces, verts, tris, materials.size()])
		if fn.begins_with("player_") and (bones == 0 or anims.is_empty()):
			_fail("player model lacks skeleton or animations: " + fn)
		report["models"].append({
			"file": fn, "size_bytes": FileAccess.get_file_as_bytes(path).size(),
			"meshes": meshes.size(), "surfaces": surfaces, "vertices": verts, "triangles": tris,
			"materials": materials.size(), "skinned": skinned, "bones": bones,
			"animations": anims.size(), "animation_names": anims, "ok": ok,
		})
		inst.free()
	print("models: %d GLB audited" % report["models"].size())

	# ---- textures -------------------------------------------------------------------
	for fn in _files(TEX_DIR, ".png"):
		var path: String = TEX_DIR + String(fn)
		var tex := load(path) as Texture2D
		if tex == null or tex.get_width() == 0:
			_fail("texture does not load: " + fn)
			continue
		report["textures"].append({"file": fn, "width": tex.get_width(), "height": tex.get_height(),
			"size_bytes": FileAccess.get_file_as_bytes(path).size()})
	print("textures: %d PNG audited" % report["textures"].size())

	for fn in _files(ENV_DIR, ".png"):
		var path2: String = ENV_DIR + String(fn)
		var tex2 := load(path2) as Texture2D
		if tex2 == null or tex2.get_width() == 0:
			_fail("env texture does not load: " + fn)
			continue
		report["env_textures"].append({"file": fn, "width": tex2.get_width(), "height": tex2.get_height(),
			"size_bytes": FileAccess.get_file_as_bytes(path2).size()})
	print("env textures: %d PNG audited" % report["env_textures"].size())

	# ---- sounds ---------------------------------------------------------------------
	var sound_bytes := 0
	var sound_seconds := 0.0
	for dir_path in SOUND_DIRS:
		for fn in _files(dir_path):
			if not (fn.ends_with(".ogg") or fn.ends_with(".wav")):
				continue
			var path3: String = String(dir_path) + "/" + String(fn)
			var st := load(path3) as AudioStream
			if st == null:
				_fail("sound does not load: " + fn)
				continue
			var len_s := st.get_length()
			if len_s <= 0.0:
				_fail("sound has zero length: " + fn)
			var sz := FileAccess.get_file_as_bytes(path3).size()
			sound_bytes += sz
			sound_seconds += len_s
			report["sounds"].append({"file": fn, "dir": dir_path.get_file(), "format": fn.get_extension().to_lower(),
				"length_s": snappedf(len_s, 0.001), "size_bytes": sz})
	print("sounds: %d streams audited" % report["sounds"].size())

	# ---- GDL shaders ----------------------------------------------------------------
	for fn in _files(SHADER_DIR, ".gdshader"):
		var sh := load(SHADER_DIR + fn) as Shader
		var ok2 := sh != null and sh.code.length() > 0
		if not ok2:
			_fail("shader does not load: " + fn)
		report["shaders"].append({"file": fn, "code_chars": sh.code.length() if sh != null else 0, "ok": ok2})
	print("gdshader: %d audited" % report["shaders"].size())

	# ---- original Xonotic shaders (text reference) -----------------------------------
	for fn in _files(ORIGINAL_SHADER_DIR):
		var txt := FileAccess.get_file_as_string(ORIGINAL_SHADER_DIR + fn)
		var ok3 := txt.length() > 0
		if not ok3:
			_fail("original shader empty: " + fn)
		report["original_shaders"].append({"file": fn, "chars": txt.length(), "ok": ok3})

	# ---- originals (MD3 / IQM / skin) -----------------------------------------------
	for fn in _files(ORIGINAL_DIR):
		var bytes := FileAccess.get_file_as_bytes(ORIGINAL_DIR + fn)
		var head := ""
		var magic := ""
		if bytes.size() >= 16:
			head = bytes.slice(0, 16).get_string_from_ascii().replace("\u0000", "").strip_edges()
		var ok4 := bytes.size() > 0
		# Xonotic stores some view models as IQM data (magic INTERQUAKEMODEL) under a .md3 name.
		if fn.ends_with(".md3"):
			magic = "IDP3 (MD3)" if head.begins_with("IDP3") else ("INTERQUAKEMODEL (IQM)" if head.begins_with("INTERQUAKEMODEL") else "")
		elif fn.ends_with(".iqm"):
			magic = "INTERQUAKEMODEL (IQM)" if head.begins_with("INTERQUAKEMODEL") else ""
		else:
			magic = "text"
		if magic == "":
			_fail("unknown header (not MD3/IQM) in original: " + fn)
			ok4 = false
		report["originals"].append({"file": fn, "size_bytes": bytes.size(), "magic": magic, "ok": ok4})
	print("originals: %d files audited" % report["originals"].size())

	# ---- data files -----------------------------------------------------------------
	var weapons = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var effects = JSON.parse_string(FileAccess.get_file_as_string("res://data/effects.json"))
	var anims_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/animations.json"))
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://data/extraction_manifest.json"))
	var manifest_entries := 0
	if typeof(manifest) == TYPE_DICTIONARY:
		for key in ["models", "textures", "sounds", "env_textures"]:
			manifest_entries += (manifest.get(key, []) as Array).size()
	report["data"] = {
		"weapons": (weapons.get("weapons", {}) as Dictionary).size() if typeof(weapons) == TYPE_DICTIONARY else 0,
		"effect_presets": (effects.get("presets", {}) as Dictionary).size() if typeof(effects) == TYPE_DICTIONARY else 0,
		"animation_groups": (anims_json.get("groups", []) as Array).size() if typeof(anims_json) == TYPE_DICTIONARY else 0,
		"manifest_entries": manifest_entries,
	}
	if int(report["data"]["weapons"]) != 19:
		_fail("weapons.json does not contain 19 weapons")
	if int(report["data"]["effect_presets"]) != 13:
		_fail("effects.json does not contain 13 presets")
	if manifest_entries != 278:
		_fail("extraction manifest does not list 278 files (21 models + 62 textures + 183 sounds + 12 env)")
	var manifest_bad: Array = []
	var manifest_checked := 0
	if typeof(manifest) == TYPE_DICTIONARY:
		for key in ["models", "textures", "sounds", "env_textures"]:
			var field := "output" if key == "models" else "path"
			for item in manifest.get(key, []) as Array:
				var rel := String(item.get(field, ""))
				var abs_path := ProjectSettings.globalize_path("res://" + rel)
				manifest_checked += 1
				if rel == "" or not FileAccess.file_exists(abs_path):
					manifest_bad.append("missing " + rel)
					continue
				if String(item.get("sha256", "")) != FileAccess.get_sha256(abs_path):
					manifest_bad.append("sha256 " + rel)
	if not manifest_bad.is_empty():
		_fail("manifest sha256 mismatches: %d (first: %s)" % [manifest_bad.size(), str(manifest_bad[0])])
	report["data"]["manifest_checked"] = manifest_checked
	report["data"]["manifest_mismatches"] = manifest_bad.size()

	var total_bytes := 0
	for key in ["models", "textures", "env_textures", "sounds", "originals"]:
		for item in report[key]:
			total_bytes += int(item.get("size_bytes", 0))
	report["totals"] = {
		"glb_models": report["models"].size(),
		"textures": report["textures"].size(),
		"env_textures": report["env_textures"].size(),
		"sounds": report["sounds"].size(),
		"sound_seconds": snappedf(sound_seconds, 0.1),
		"gdshaders": report["shaders"].size(),
		"original_shaders": report["original_shaders"].size(),
		"originals": report["originals"].size(),
		"audited_bytes": total_bytes,
		"problems": problems.size(),
	}
	report["problems"] = problems

	var out_path := ProjectSettings.globalize_path("res://Tests/asset_audit.json")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "  ") + "\n")
		f.close()
	print("ASSET AUDIT: ", JSON.stringify(report["totals"]))
	print("=== ASSET AUDIT RESULT: models=%d textures=%d env=%d sounds=%d shaders=%d originals=%d problems=%d ===" % [
		report["models"].size(), report["textures"].size(), report["env_textures"].size(),
		report["sounds"].size(), report["shaders"].size() + report["original_shaders"].size(),
		report["originals"].size(), problems.size()])
	quit(0 if problems.is_empty() else 1)
