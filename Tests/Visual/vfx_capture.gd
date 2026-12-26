extends SceneTree
## Windowed VFX showcase capture.
## Run in a real window (X11/Wayland + GPU or llvmpipe software Vulkan):
##   godot --path . --display-driver x11 --rendering-driver vulkan \
##         --rendering-method forward_plus --resolution 960x540 \
##         -s Tests/Visual/vfx_capture.gd
## Writes Tests/Visual/vfx/<name>.png (resized 720x405) + capture_report.json.
## The report stores pixel statistics (blank-frame detection) and frame times.
## With the Compatibility (OpenGL) renderer the same script works when OpenGL
## is available; headless (dummy) runs skip capture and exit 0.

const SHOT_DIR := "res://Tests/Visual/vfx"
const OUT_W := 720
const OUT_H := 405

# "speed" is the VFX speed_scale while the shot is taken: software rendering
# runs frames slowly (0.3-1.9 s), so transient effects are slowed down to
# capture the same phase a 60 fps player sees.
const CAPTURES := [
	{"name": "explosion_rocket", "effect": "explosion_rocket", "frames": 1, "speed": 0.25},
	{"name": "explosion_grenade", "effect": "explosion_grenade", "frames": 1, "speed": 0.25},
	{"name": "explosion_hagar", "effect": "explosion_hagar", "frames": 1, "speed": 0.25},
	{"name": "explosion_energy", "effect": "explosion_energy", "frames": 1, "speed": 0.25},
	{"name": "explosion_trident", "effect": "explosion_trident", "frames": 1, "speed": 0.25},
	{"name": "muzzle_shotgun", "effect": "muzzle_shotgun", "frames": 1, "speed": 0.06},
	{"name": "muzzle_rifle", "effect": "muzzle_rifle", "frames": 1, "speed": 0.06},
	{"name": "impact_bullet", "effect": "impact_bullet", "frames": 1, "speed": 0.12},
	{"name": "impact_energy", "effect": "impact_energy", "frames": 1, "speed": 0.12},
	{"name": "impact_electro", "effect": "impact_electro", "frames": 1, "speed": 0.12},
	{"name": "smoke_puff", "effect": "smoke_puff", "frames": 3, "speed": 1.0},
	{"name": "fire_burn", "effect": "fire_burn", "frames": 1, "speed": 0.30},
	{"name": "trail_rocket", "effect": "trail_rocket", "frames": 4, "speed": 1.0},
	{"name": "beam_laser", "effect": "beam_laser", "frames": 1, "speed": 0.06},
]

var _report: Dictionary = {"captures": [], "notes": []}


func _initialize() -> void:
	_run.call_deferred()


func _pframes(n: int) -> void:
	for i in range(n):
		await process_frame


func _run() -> void:
	var method: String = RenderingServer.get_current_rendering_method()
	var adapter: String = RenderingServer.get_video_adapter_name()
	var driver: String = RenderingServer.get_current_rendering_driver_name()
	_report["generated"] = Time.get_datetime_string_from_system(true)
	_report["renderer"] = {"method": method, "driver": driver, "adapter": adapter,
		"display": DisplayServer.get_name()}
	_report["notes"].append("Frames are rendered in a real window; with llvmpipe (software Vulkan) the "
		+ "frame_ms values are software-render timings, not GPU FPS.")
	if DisplayServer.get_name() == "headless" or method == "dummy":
		print("VFX_CAPTURE_SKIPPED headless/dummy renderer")
		quit(0)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var showcase: Node3D = (load("res://VFX/vfx_showcase.tscn") as PackedScene).instantiate()
	get_root().add_child(showcase)
	showcase.auto_cycle = false
	await _pframes(4)
	# warm up shader compilation with a throwaway effect
	showcase.spawn_named("explosion_rocket")
	await _pframes(2)
	showcase.clear_effects()
	await _pframes(2)

	# 1) overview shot with station labels visible
	showcase.clear_effects()
	showcase.set_labels_visible(true)
	showcase.reset_camera()
	await _pframes(2)
	showcase.spawn_named("explosion_rocket")
	showcase.spawn_named("explosion_energy")
	var ov_f0: int = Time.get_ticks_msec()
	await process_frame
	await RenderingServer.frame_post_draw
	var ov_img: Image = get_root().get_texture().get_image()
	var ov_rec: Dictionary = _save_shot(ov_img, "showcase_overview")
	ov_rec["effect"] = "overview"
	ov_rec["frame_ms"] = [Time.get_ticks_msec() - ov_f0]
	_report["captures"].append(ov_rec)
	showcase.clear_effects()

	# 2) close-up shot per effect (labels off, camera framed on the station)
	showcase.set_labels_visible(false)
	for item in CAPTURES:
		var nm: String = str(item["name"])
		var eff: String = str(item["effect"])
		var hold: int = int(item.get("frames", 1))
		var vfx_speed: float = float(item.get("speed", 0.25))
		showcase.clear_effects()
		showcase.focus_camera(eff)
		await process_frame
		showcase.vfx.speed_scale = vfx_speed
		var spawned: Node3D = showcase.spawn_named(eff)
		var frame_ms: Array = []
		for i in range(maxi(hold, 1)):
			var f0: int = Time.get_ticks_msec()
			await process_frame
			await RenderingServer.frame_post_draw
			frame_ms.append(Time.get_ticks_msec() - f0)
		showcase.vfx.speed_scale = 1.0
		var img: Image = get_root().get_texture().get_image()
		var rec: Dictionary = _save_shot(img, nm)
		rec["effect"] = eff
		rec["spawned"] = spawned != null
		rec["frame_ms"] = frame_ms
		rec["vfx_speed_scale"] = vfx_speed
		if spawned == null:
			rec["error"] = "effect did not spawn"
		_report["captures"].append(rec)
		showcase.clear_effects()

	# 3) player body visibility checks (first person vs. other player)
	for variant in ["first_person", "third_person"]:
		showcase.clear_effects()
		await process_frame
		var setup: Dictionary = showcase.setup_player(variant == "first_person")
		await _pframes(3)
		await RenderingServer.frame_post_draw
		var img2: Image = get_root().get_texture().get_image()
		var rec2: Dictionary = _save_shot(img2, "player_" + str(variant))
		var pl: GdlPlayer = setup.get("player", null) as GdlPlayer
		rec2["effect"] = "GdlPlayer (human_control=%s)" % str(variant == "first_person")
		rec2["has_model"] = bool(setup.get("has_model", false))
		if pl != null and pl.visual != null:
			rec2["visual_visible"] = pl.visual.visible
			var cam: Camera3D = pl.camera_controller.camera if variant == "first_person" else null
			if cam != null:
				var cam_pos: Vector3 = cam.global_position
				var aabb: AABB = _mesh_aabb(pl.visual)
				rec2["camera_inside_model_aabb"] = aabb.has_point(cam_pos)
		_report["captures"].append(rec2)
		if not bool(setup.get("has_model", false)):
			_report["notes"].append("player_" + str(variant) + ": player_erebus.glb missing "
				+ "(release-only asset) - model visibility could not be captured")
		showcase.clear_effects()
		await process_frame

	var path: String = SHOT_DIR + "/capture_report.json"
	var f := FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_report, " "))
		f.close()
	print("VFX_CAPTURE_DONE shots=%d renderer=%s/%s" % [(_report["captures"] as Array).size(), method, adapter])
	for c in _report["captures"]:
		var cd: Dictionary = c
		print("  %-24s luma=%.3f std=%.3f blank=%s %s" % [str(cd.get("name", "")), float(cd.get("mean_luma", 0.0)),
			float(cd.get("std_luma", 0.0)), str(cd.get("blank", true)), str(cd.get("frame_ms", []))])
	quit(0)


func _save_shot(img: Image, nm: String) -> Dictionary:
	var rec: Dictionary = {"name": nm, "file": SHOT_DIR + "/" + nm + ".png"}
	if img == null or img.is_empty():
		rec["blank"] = true
		rec["error"] = "no viewport image"
		return rec
	var stats: Dictionary = _image_stats(img)
	rec["src_pixels"] = [img.get_width(), img.get_height()]
	rec["mean_luma"] = stats["mean"]
	rec["std_luma"] = stats["std"]
	rec["blank"] = bool(stats["std"] < 0.012)
	if img.get_width() != OUT_W or img.get_height() != OUT_H:
		img.resize(OUT_W, OUT_H, Image.INTERPOLATE_BILINEAR)
	var abs_path: String = ProjectSettings.globalize_path(str(rec["file"]))
	var err: int = img.save_png(abs_path)
	rec["saved"] = err == OK
	return rec


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step: int = 6
	var total: float = 0.0
	var total2: float = 0.0
	var n: int = 0
	for y in range(0, h, step):
		for x in range(0, w, step):
			var c: Color = img.get_pixel(x, y)
			var l: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			total += l
			total2 += l * l
			n += 1
	var mean: float = total / maxf(1.0, float(n))
	var var_ = total2 / maxf(1.0, float(n)) - mean * mean
	return {"mean": mean, "std": sqrt(maxf(0.0, var_))}


func _mesh_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first: bool = true
	var stack: Array = [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			if mi.mesh != null:
				var box: AABB = mi.global_transform * mi.mesh.get_aabb()
				if first:
					out = box
					first = false
				else:
					out = out.merge(box)
		for ch in n.get_children():
			stack.append(ch)
	return out
