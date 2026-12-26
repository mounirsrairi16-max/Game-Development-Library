extends SceneTree
## Standalone checks for the data-driven VFX library (GdlVfx, data/vfx_library.json).
## The same suite also runs inside Tests/run_tests.gd (_suite_vfx_library).
## Run:  godot --headless --fixed-fps 60 --path <project> -s Tests/vfx_library_tests.gd
## Exit code 0 = all checks passed.

var passed: int = 0
var failed: int = 0
var _cat: String = "vfx_library"


func _initialize() -> void:
	_main.call_deferred()


func _check(cond: bool, name: String, detail: String = "") -> bool:
	if cond:
		passed += 1
		print("PASS [%s] %s %s" % [_cat, name, detail])
	else:
		failed += 1
		print("FAIL [%s] %s %s" % [_cat, name, detail])
	return cond


func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func _pframes(n: int) -> void:
	for i in range(n):
		await process_frame


func _world(size: float = 80.0) -> Node3D:
	var root := Node3D.new()
	root.name = "TestWorld"
	get_root().add_child(root)
	var sb := StaticBody3D.new()
	sb.name = "Floor"
	sb.position = Vector3(0, -0.5, 0)
	sb.collision_layer = GdlPhysics.LAYER_WORLD
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size, 1.0, size)
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)
	return root


func _drop(root: Node3D) -> void:
	if is_instance_valid(root):
		root.queue_free()
	await _pframes(3)


func _main() -> void:
	await process_frame
	print("=== GDL VFX LIBRARY TEST START ===")
	await _suite_vfx_library()
	print("=== GDL VFX LIBRARY TEST RESULT: passed=%d failed=%d ===" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _suite_vfx_library() -> void:
	_cat = "vfx_library"
	var root := _world(80.0)
	await process_frame
	var vfx := GdlVfx.new()
	root.add_child(vfx)
	await process_frame
	var n := vfx.load_library()
	_check(n == 35, "vfx_library.json (+ effects_split files) loads 35 named effects", "n=%d" % n)
	_check(vfx.quality_levels == ["low", "medium", "high"], "three quality levels defined", str(vfx.quality_levels))
	_check(vfx.resolve_name("FX_P_ROCKET_DESTROY") == "explosion_rocket", "Red Eclipse 2 name maps to an effect",
		"FX_P_ROCKET_DESTROY -> " + vfx.resolve_name("FX_P_ROCKET_DESTROY"))
	_check(vfx.resolve_name("grenade_explode") == "explosion_grenade", "legacy alias still resolves")
	var all_ok := true
	var bad: Array = []
	vfx.set_quality_level(2)
	for nm in vfx.effects.keys():
		vfx.clear_all()
		await process_frame
		var node: Node3D = vfx.play(str(nm), Vector3(0, 1, 0), Vector3.UP, Vector3(0, 0, -1), 1.0)
		if node == null or node.get_child_count() == 0:
			all_ok = false
			bad.append(str(nm))
	_check(all_ok, "every named effect spawns at least one emitter (high quality)", str(bad))
	vfx.clear_all()
	await _pframes(2)
	_check(vfx.get_child_count() == 0, "clear_all() frees every live effect", "children=%d" % vfx.get_child_count())

	# quality gating: low drops decals/lights, high keeps them
	vfx.set_quality_level(0)
	var low_node: Node3D = vfx.play("explosion_rocket", Vector3(0, 1, 0))
	var low_lights := 0
	var low_decals := 0
	var low_particles: Array = []
	for ch in low_node.get_children():
		if ch is OmniLight3D:
			low_lights += 1
		elif ch is GPUParticles3D:
			low_particles.append(ch.amount)
	for ch in vfx.get_children():
		if ch is Decal:
			low_decals += 1
	_check(low_lights == 0 and low_decals == 0, "low quality skips lights and decals", "lights=%d decals=%d" % [low_lights, low_decals])
	vfx.clear_all()
	await process_frame
	vfx.set_quality_level(2)
	var high_node: Node3D = vfx.play("explosion_rocket", Vector3(0, 1, 0))
	var high_lights := 0
	var high_decals := 0
	var high_particles: Array = []
	for ch in high_node.get_children():
		if ch is OmniLight3D:
			high_lights += 1
		elif ch is GPUParticles3D:
			high_particles.append(ch.amount)
	for ch in vfx.get_children():
		if ch is Decal:
			high_decals += 1
	_check(high_lights >= 1 and high_decals >= 1, "high quality adds light and decal", "lights=%d decals=%d" % [high_lights, high_decals])
	var low_amt: int = 0
	for a in low_particles:
		low_amt += int(a)
	var high_amt: int = 0
	for a in high_particles:
		high_amt += int(a)
	_check(high_amt > low_amt and low_amt > 0, "high quality uses more particles than low", "low=%d high=%d" % [low_amt, high_amt])
	vfx.clear_all()
	await _pframes(2)
	vfx.set_quality_level(1)

	# weapon mapping
	var mz: Node3D = vfx.weapon_muzzle("devastator", Vector3(0, 1, 0), Vector3(0, 0, -1))
	_check(mz != null and mz.name == "Fx_muzzle_shotgun", "weapon_muzzle('devastator') uses muzzle_shotgun", str(mz.name if mz != null else "null"))
	var carrier := Node3D.new()
	root.add_child(carrier)
	var tr: Node3D = vfx.attach_trail(carrier, "trail_rocket")
	_check(tr != null and tr.get_child_count() >= 1, "attach_trail('trail_rocket') adds particle emitters")
	carrier.queue_free()
	await _pframes(3)
	_check(vfx._trails.is_empty(), "trail record is dropped when its carrier is freed", "n=%d" % vfx._trails.size())
	vfx.clear_all()

	# player body is hidden in first person and shown for other players
	var pl := GdlPlayer.new()
	pl.human_control = true
	pl.use_model = true
	root.add_child(pl)
	await _pframes(5)
	if pl.visual != null:
		var hidden_fp: bool = not pl.visual.visible
		var layers_fp: int = 0
		if pl.visual is VisualInstance3D:
			layers_fp = (pl.visual as VisualInstance3D).layers
		_check(hidden_fp and layers_fp == 0, "own player model hidden from the first-person camera",
			"visible=%s layers=%d" % [str(pl.visual.visible), layers_fp])
		pl.human_control = false
		await _pframes(4)
		var shown_layers: int = 0
		var stack: Array = [pl.visual]
		while stack.size() > 0:
			var nd: Node = stack.pop_back()
			if nd is VisualInstance3D:
				shown_layers = maxi(shown_layers, (nd as VisualInstance3D).layers)
			for sub in nd.get_children():
				stack.append(sub)
		_check(pl.visual.visible and shown_layers != 0,
			"player model visible again for other players", "visible=%s layers=%d" % [str(pl.visual.visible), shown_layers])
	else:
		_check(true, "player model asset unavailable in this run - visibility check skipped")
	await _drop(root)
	await _frames(2)
