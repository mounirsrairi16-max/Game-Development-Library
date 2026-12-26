extends SceneTree
## CPU benchmark of the VFX library (headless, no rendering): measures spawn cost
## per effect and counts created nodes/particle capacity for each quality level.
## Run: godot --headless --path . -s Tests/vfx_benchmark.gd
## Writes Tests/vfx_benchmark.json and prints a table.

const REPEAT := 25 # plays per effect and quality level


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bench_effects: Array = ["explosion_rocket", "explosion_grenade", "explosion_energy", "muzzle_rifle",
		"muzzle_shotgun", "impact_bullet", "impact_energy", "impact_electro", "smoke_puff", "fire_burn",
		"beam_laser", "spawn_glow"]
	var out: Dictionary = {"generated": Time.get_datetime_string_from_system(true), "repeat": REPEAT,
		"renderer": "headless (dummy) - CPU spawn cost only", "levels": []}
	var child := Node3D.new()
	get_root().add_child(child)
	for level in range(3):
		var vfx := GdlVfx.new()
		child.add_child(vfx)
		vfx.set_quality_level(level)
		vfx.load_library()
		await process_frame
		var total_plays: int = 0
		var t0: int = Time.get_ticks_usec()
		for r in range(REPEAT):
			for e in bench_effects:
				vfx.play(str(e), Vector3(float(r % 5) * 2.0, 0.2, -float(r) * 0.4), Vector3.UP, Vector3(0, 0, -1))
				total_plays += 1
		var elapsed_us: int = Time.get_ticks_usec() - t0
		var active: int = vfx.active_effects.size()
		var gpu_nodes: int = 0
		var gpu_amount: int = 0
		var decals: int = 0
		var lights: int = 0
		var stack: Array = [vfx]
		while stack.size() > 0:
			var n: Node = stack.pop_back()
			if n is GPUParticles3D:
				gpu_nodes += 1
				gpu_amount += (n as GPUParticles3D).amount
			elif n is Decal:
				decals += 1
			elif n is OmniLight3D:
				lights += 1
			for ch in n.get_children():
				stack.append(ch)
		var rec: Dictionary = {"quality": vfx.quality_name(), "particle_scale": vfx.quality_scale(),
			"max_active": vfx.max_active, "plays": total_plays,
			"total_ms": elapsed_us / 1000.0, "us_per_play": elapsed_us / float(maxi(1, total_plays)),
			"active_after": active, "gpu_particles_nodes": gpu_nodes, "gpu_particles_amount_sum": gpu_amount,
			"decals": decals, "lights": lights, "effects_spawned": vfx.effects_spawned}
		out["levels"].append(rec)
		vfx.clear_all()
		vfx.queue_free()
		await process_frame
	# legacy API cost
	var vfx2 := GdlVfx.new()
	child.add_child(vfx2)
	await process_frame
	var t1: int = Time.get_ticks_usec()
	for i in range(100):
		vfx2.explode(Vector3(float(i % 10), 0.2, 0.0), 3.0)
		vfx2.impact(Vector3.ZERO, Vector3.UP)
		vfx2.muzzle(Vector3(0, 1.5, 0), Vector3(0, 0, -1))
	var legacy_us: int = Time.get_ticks_usec() - t1
	out["legacy_300_calls_ms"] = legacy_us / 1000.0
	var f := FileAccess.open("res://Tests/vfx_benchmark.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, " "))
		f.close()
	for l in out["levels"]:
		var ld: Dictionary = l
		print("VFX_BENCH quality=%-6s us/play=%.1f total_ms=%.1f active=%d gpu_nodes=%d gpu_amount=%d decals=%d lights=%d" % [
			str(ld["quality"]), float(ld["us_per_play"]), float(ld["total_ms"]), int(ld["active_after"]),
			int(ld["gpu_particles_nodes"]), int(ld["gpu_particles_amount_sum"]), int(ld["decals"]), int(ld["lights"])])
	print("VFX_BENCH legacy_300_calls_ms=%.1f" % (legacy_us / 1000.0))
	quit(0)
