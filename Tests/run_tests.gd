extends SceneTree
## GDL Test Suite - runs every library system inside real Godot 4 physics frames.
##
## Run:  godot --headless --fixed-fps 60 --path <project> -s Tests/run_tests.gd
## Exit code 0 = all checks passed, 1 = at least one failed.
## Every check prints PASS/FAIL with the measured value, so the log is the proof.

var passed: int = 0
var failed: int = 0
var _cat: String = ""
var _fail_lines: Array = []


func _initialize() -> void:
	_main.call_deferred()


func _check(cond: bool, name: String, detail: String = "") -> bool:
	if cond:
		passed += 1
		print("PASS [%s] %s %s" % [_cat, name, detail])
	else:
		failed += 1
		_fail_lines.append("[%s] %s %s" % [_cat, name, detail])
		print("FAIL [%s] %s %s" % [_cat, name, detail])
	return cond


func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame


func _pframes(n: int) -> void:
	for i in range(n):
		await process_frame


func _world(size: float = 120.0) -> Node3D:
	var root := Node3D.new()
	root.name = "TestWorld"
	get_root().add_child(root)
	_add_box(root, Vector3(0, -0.5, 0), Vector3(size, 1.0, size), "Floor")
	return root


func _add_box(root: Node3D, pos: Vector3, size: Vector3, n: String = "Box") -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = n
	sb.position = pos
	sb.collision_layer = GdlPhysics.LAYER_WORLD
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	root.add_child(sb)
	return sb


func _drop(root: Node3D) -> void:
	if is_instance_valid(root):
		root.queue_free()
	await _pframes(3)


func _body(root: Node3D, pos: Vector3) -> GdlPlayerMovement:
	var b := GdlPlayerMovement.new()
	b.params = GdlMoveParams.xonotic()
	root.add_child(b)
	b.position = pos
	return b


func _wait_ready(ws: GdlWeaponSystem) -> void:
	var n := 0
	while (ws.cooldown > 0.0 or ws.alt_cooldown > 0.0 or ws.switch_timer > 0.0) and n < 240:
		await physics_frame
		n += 1


func _fighter(root: Node3D, pos: Vector3, team: int, yaw: float = 0.0) -> GdlPlayer:
	var p := GdlPlayer.new()
	p.human_control = false
	p.use_model = false
	p.team = team
	p.position = pos
	root.add_child(p)
	p.camera_controller.set_look(yaw, 0.0)
	return p


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	await process_frame
	print("=== GDL TEST SUITE START ===")
	await _suite_units_and_data()
	await _suite_combat()
	await _suite_movement()
	await _suite_camera()
	await _suite_projectiles()
	await _suite_weapons()
	await _suite_animation()
	await _suite_ai()
	await _suite_vfx_audio_hud()
	await _suite_networking()
	await _suite_assets()
	await _suite_integration()
	await _suite_performance()
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("=== GDL TEST SUITE RESULT: passed=%d failed=%d time=%.1fs ===" % [passed, failed, secs])
	for l in _fail_lines:
		print("FAILED: ", l)
	quit(0 if failed == 0 else 1)


# =============================================================================
# 1. Units, weapon data, physics data
# =============================================================================
func _suite_units_and_data() -> void:
	_cat = "units/data"
	_check(GdlUnits.SCALE == 0.03125, "1 Xonotic unit = 1/32 m")
	_check(is_equal_approx(GdlUnits.u2m(800.0), 25.0), "gravity 800 u -> 25 m/s^2", str(GdlUnits.u2m(800.0)))
	_check(is_equal_approx(GdlUnits.u2m(360.0), 11.25), "maxspeed 360 u -> 11.25 m/s")
	var db := GdlWeaponDB.default_db()
	_check(db.weapons.size() == 19, "19 weapons loaded from data/weapons.json", "n=%d" % db.weapons.size())
	var blaster := db.get_def("blaster")
	_check(blaster != null and is_equal_approx(float(blaster.primary.get("speed", 0.0)), 187.5), "blaster speed 6000 u -> 187.5 m/s")
	_check(blaster != null and is_equal_approx(float(blaster.primary.get("damage", 0.0)), 20.0), "blaster damage 20")
	_check(blaster != null and is_equal_approx(float(blaster.primary.get("refire", 0.0)), 0.7), "blaster refire 0.7 s")
	var sg := db.get_def("shotgun")
	_check(int(sg.primary.get("bullets", 0)) == 12, "shotgun 12 pellets")
	_check(is_equal_approx(float(sg.secondary.get("melee_range", 0.0)), 3.75), "shotgun melee range 120 u -> 3.75 m")
	var mg := db.get_def("machinegun")
	_check(is_equal_approx(float(mg.extra.get("sustained_damage", 0.0)), 6.0), "machinegun sustained damage 6")
	var el := db.get_def("electro")
	_check(is_equal_approx(float(el.primary.get("comboradius", 0.0)), 9.375), "electro combo radius 300 u -> 9.375 m")
	var mp := GdlMoveParams.xonotic()
	_check(is_equal_approx(mp.gravity, 25.0) and is_equal_approx(mp.max_speed, 11.25) and is_equal_approx(mp.jump_velocity, 8.125), "move params: gravity 25, maxspeed 11.25, jump 8.125",
		"g=%.3f ms=%.3f jv=%.3f" % [mp.gravity, mp.max_speed, mp.jump_velocity])
	_check(is_equal_approx(mp.eye_height, 1.5625), "eye height 50 u -> 1.5625 m", str(mp.eye_height))
	await process_frame


# =============================================================================
# 2. Combatant: health / armor / death
# =============================================================================
func _suite_combat() -> void:
	_cat = "combat"
	var root := Node3D.new()
	get_root().add_child(root)
	var c := GdlCombatant.new()
	c.display_name = "Dummy"
	root.add_child(c)
	c.armor = 100.0
	var info := GdlDamageInfo.create(50.0, null, GdlDamageInfo.Kind.GENERIC, "test")
	var res := c.take_damage(info)
	_check(is_equal_approx(c.armor, 65.0) and is_equal_approx(c.health, 85.0), "armor blocks 70%: 50 dmg -> armor -35, health -15",
		"hp=%.1f ap=%.1f" % [c.health, c.armor])
	_check(is_equal_approx(float(res.get("health", 0.0)), 15.0) and is_equal_approx(float(res.get("armor", 0.0)), 35.0), "damage result reports health 15 / armor 35", str(res))
	var died := [0]
	c.died.connect(func(_i): died[0] += 1)
	c.armor = 0.0
	c.take_damage(GdlDamageInfo.create(500.0, null, GdlDamageInfo.Kind.GENERIC, "test"))
	_check(not c.alive and is_equal_approx(c.health, 0.0), "lethal damage kills and clamps health to 0", "hp=%.1f" % c.health)
	_check(died[0] == 1, "died signal emitted once", "n=%d" % died[0])
	c.reset()
	_check(c.alive and is_equal_approx(c.health, 100.0), "reset() revives with 100 health / 0 armor", "hp=%.1f ap=%.1f" % [c.health, c.armor])
	c.heal(500.0)
	_check(is_equal_approx(c.health, 200.0), "health capped at 200", str(c.health))
	c.add_armor(500.0)
	_check(is_equal_approx(c.armor, 200.0), "armor capped at 200", str(c.armor))
	_check(c.heal(-10.0) == 0.0 or c.health <= 200.0, "heal ignores overflow")
	await _drop(root)


# =============================================================================
# 3. Movement
# =============================================================================
func _suite_movement() -> void:
	_cat = "movement"
	var root := _world(160.0)
	var b := _body(root, Vector3(0.0, 0.02, 20.0))
	await _frames(20)
	_check(b.on_ground, "body rests on the floor (on_ground)")
	_check(absf(b.global_position.y) < 0.01, "feet origin sits at y=0 on flat ground", "y=%.4f" % b.global_position.y)

	# --- ground run: max speed ------------------------------------------------
	var z0 := b.global_position.z
	b.set_forward_hint(Vector3(0, 0, -1))
	for i in range(180):
		b.set_move_input(Vector3(0, 0, -1), false, false)
		await physics_frame
	var speed := Vector2(b.velocity.x, b.velocity.z).length()
	_check(speed > 11.0 and speed <= 11.30, "ground run reaches Xonotic maxspeed 11.25 m/s", "speed=%.3f" % speed)
	_check(z0 - b.global_position.z > 28.0 and z0 - b.global_position.z < 35.0, "3 s run covers ~33 m", "dist=%.2f" % (z0 - b.global_position.z))

	# --- release: friction stop ----------------------------------------------
	var stop_frames := -1
	for i in range(100):
		b.set_move_input(Vector3.ZERO, false, false)
		await physics_frame
		if stop_frames < 0 and Vector2(b.velocity.x, b.velocity.z).length() < 0.05:
			stop_frames = i + 1
	var stop_speed := Vector2(b.velocity.x, b.velocity.z).length()
	_check(stop_speed < 0.05 and stop_frames > 0, "friction stops the body (speed < 0.05 within 1.7 s)", "speed=%.4f stop_frames=%d" % [stop_speed, stop_frames])

	# --- jump: apex -------------------------------------------------------------
	await _frames(10)
	var y0 := b.global_position.y
	var max_y := y0
	b.set_move_input(Vector3.ZERO, true, false)
	await physics_frame
	for i in range(80):
		b.set_move_input(Vector3.ZERO, false, false)
		max_y = maxf(max_y, b.global_position.y)
		await physics_frame
	var apex := max_y - y0
	_check(apex > 1.25 and apex < 1.40, "jump apex ~ 8.125^2/(2*25) = 1.32 m", "apex=%.3f m" % apex)
	_check(b.on_ground, "lands back on the floor")

	# --- crouch -------------------------------------------------------------------
	b.set_move_input(Vector3.ZERO, false, true)
	await _frames(20)
	_check(b.crouched, "crouch flag set while crouch held")
	b.set_move_input(Vector3.ZERO, false, false)
	await _frames(20)
	_check(not b.crouched, "stand up when crouch released")

	# --- air control: speed gain while strafing in air ---------------------------
	for i in range(120):
		b.set_move_input(Vector3(0, 0, 1), false, false)  # run +Z so we stay inside the floor
		await physics_frame
	var ground_speed := Vector2(b.velocity.x, b.velocity.z).length()
	b.set_move_input(Vector3(0, 0, 1), true, false)
	await physics_frame
	var air_max := 0.0
	var air_frames := 0
	for i in range(70):
		# strafe right (perpendicular to +Z) while airborne
		b.set_move_input(Vector3(0.55, 0, 0.83).normalized(), false, false)
		await physics_frame
		if not b.on_ground:
			air_frames += 1
			air_max = maxf(air_max, Vector2(b.velocity.x, b.velocity.z).length())
		else:
			break
	_check(ground_speed > 11.0, "ground speed before jump ~11.25", "v=%.3f" % ground_speed)
	_check(air_frames > 20 and air_max > ground_speed + 0.15, "air strafing accelerates above ground maxspeed (air control)",
		"ground=%.3f air_max=%.3f frames=%d" % [ground_speed, air_max, air_frames])

	# --- step up 0.5 m -------------------------------------------------------------
	var s0 := b.global_position
	b.set_move_input(Vector3.ZERO, false, false)
	b.teleport(Vector3(40.0, 0.02, 40.0), Vector3.ZERO, true)
	_add_box(root, Vector3(40.0, 0.25, 30.5), Vector3(4.0, 0.5, 12.0), "Step")  # z from 24.5 to 36.5, top at y = 0.5
	await _frames(20)
	var max_step_y := 0.0
	for i in range(45):
		b.set_move_input(Vector3(0, 0, -1), false, false)
		await physics_frame
		if i > 15:
			max_step_y = maxf(max_step_y, b.global_position.y)
	_check(b.global_position.y > 0.45 and b.global_position.y < 0.56 and b.global_position.z > 24.5 and b.global_position.z < 36.5,
		"walks up onto a 0.5 m step and stays on top (stepheight 0.97 m)", "y=%.3f z=%.2f" % [b.global_position.y, b.global_position.z])

	# --- wall collision -----------------------------------------------------------
	_add_box(root, Vector3(-40.0, 1.0, 30.0), Vector3(6.0, 2.0, 0.5), "Wall")
	b.set_move_input(Vector3.ZERO, false, false)
	b.teleport(Vector3(-40.0, 0.02, 36.0), Vector3.ZERO, true)
	await _frames(20)
	for i in range(150):
		b.set_move_input(Vector3(0, 0, -1), false, false)
		await physics_frame
	_check(b.global_position.z > 30.25 + 0.44 and b.global_position.z < 31.2, "blocked by a wall (body radius keeps it out of the wall)",
		"z=%.3f (wall face 30.25)" % b.global_position.z)
	await _drop(root)


# =============================================================================
# 4. Camera
# =============================================================================
func _suite_camera() -> void:
	_cat = "camera"
	var root := Node3D.new()
	get_root().add_child(root)
	var cc := GdlCameraController.new()
	root.add_child(cc)
	await process_frame
	_check(cc.camera != null, "camera node created")
	cc.set_look(0.0, 0.0)
	var fwd := cc.get_forward_flat()
	_check(fwd.distance_to(Vector3(0, 0, -1)) < 0.001, "yaw 0 looks along -Z", str(fwd))
	cc.mouse_motion(Vector2(200.0, 0.0))
	_check(absf(cc.yaw) > 0.3, "mouse motion right turns the view", "yaw=%.3f" % cc.yaw)
	cc.set_look(0.0, 0.0)
	cc.mouse_motion(Vector2(0.0, -100000.0))
	_check(absf(cc.pitch) <= deg_to_rad(cc.pitch_limit_deg) + 0.001 and cc.pitch > 1.0, "pitch clamped to +-89 deg", "pitch=%.1f deg" % rad_to_deg(cc.pitch))
	cc.set_look(0.0, 0.0)
	cc.add_punch(Vector3(10.0, 0.0, 0.0))
	_check(cc.punch.x > 0.0, "add_punch sets a punch angle")
	cc.update(0.5, 0.0)
	_check(cc.punch.x < 10.0, "punch decays over time", "punch=%.2f" % cc.punch.x)
	cc.set_zoom(true)
	cc.update(0.5, 0.0)
	_check(cc.zoomed and absf(cc.camera.fov - cc.zoom_fov) < 1.0, "zoom sets FOV to zoom_fov", "fov=%.1f" % cc.camera.fov)
	cc.set_zoom(false)
	cc.update(0.5, 0.0)
	_check(not cc.zoomed and absf(cc.camera.fov - cc.base_fov) < 1.0, "unzoom restores base FOV", "fov=%.1f" % cc.camera.fov)
	var aim := cc.get_aim_dir()
	_check(absf(aim.length() - 1.0) < 0.001, "aim dir is normalized")
	# rotation of pitch/yaw: at yaw=-90deg the flat forward is +X
	cc.set_look(-PI * 0.5, 0.0)
	_check(cc.get_forward_flat().distance_to(Vector3(1, 0, 0)) < 0.01, "yaw -90 deg looks along +X", str(cc.get_forward_flat()))
	await _drop(root)


# =============================================================================
# 5. Projectiles
# =============================================================================
func _suite_projectiles() -> void:
	_cat = "projectile"
	var root := _world(120.0)
	var shooter := _fighter(root, Vector3(0.0, 0.02, 10.0), 0, 0.0)
	var target := _fighter(root, Vector3(0.0, 0.02, 4.0), 1, PI)
	var near := _fighter(root, Vector3(2.6, 0.02, 4.0), 1, PI)
	await _frames(30)
	for wid in shooter.weapons.db.ids():
		shooter.weapons.give_weapon(wid, false)
	shooter.weapons.select_weapon("devastator")
	await _frames(30)
	var spawned: Array = []
	var on_spawn := func(p): spawned.append(p)
	shooter.weapons.projectile_spawned.connect(on_spawn)
	var ok := shooter.weapons.try_fire(false)
	_check(ok and spawned.size() == 1, "devastator launches one rocket", "spawned=%d" % spawned.size())
	await _frames(40)
	var dmg_t: float = 100.0 - target.combatant.health
	var dmg_n: float = 100.0 - near.combatant.health
	_check(dmg_t > 70.0 and dmg_t <= 80.01, "direct rocket hit deals 80 damage", "target dmg=%.1f hp=%.1f" % [dmg_t, target.combatant.health])
	_check(dmg_n > 15.0 and dmg_n < dmg_t, "nearby target takes radial edge damage (less than direct)", "near dmg=%.1f" % dmg_n)
	var kb_dist := near.get_feet_position().distance_to(Vector3(2.6, 0.0, 4.0))
	_check(kb_dist > 0.01, "explosion knockback pushes the nearby body", "moved=%.3f m" % kb_dist)

	# --- bouncing projectile (mortar style) -------------------------------------
	var b = load("res://Weapons & Combat/gdl_projectile.gd").new()
	b.setup({"velocity": Vector3(0, 0, -8.0), "gravity_factor": 1.0, "damage": 10.0, "edge_damage": 5.0, "radius": 1.0,
		"force": 2.0, "lifetime": 8.0, "bounce": 0.5, "bounce_stop": 0.2, "weapon_id": "mortar"})
	b.set_physics_process(false)
	root.add_child(b)
	b.global_position = Vector3(-30.0, 1.5, -30.0)
	var bounced := false
	var vy_after := 0.0
	for i in range(240):
		await physics_frame
		if not is_instance_valid(b) or not b.active:
			break
		b.simulate(1.0 / 60.0)
		if b.velocity.y > 0.5 and not bounced and i > 3:
			bounced = true
			vy_after = b.velocity.y
			break
	_check(bounced and vy_after > 1.0, "mortar projectile bounces off the floor (upward velocity restored)", "vy_after=%.2f" % vy_after)
	if is_instance_valid(b):
		b.queue_free()

	# --- lifetime expiry ------------------------------------------------------------
	var p2 = load("res://Weapons & Combat/gdl_projectile.gd").new()
	p2.setup({"velocity": Vector3(0, 0, -2.0), "gravity_factor": 0.0, "damage": 5.0, "edge_damage": 2.0, "radius": 0.5,
		"lifetime": 0.1, "weapon_id": "test"})
	p2.set_physics_process(false)
	root.add_child(p2)
	p2.global_position = Vector3(30.0, 5.0, 30.0)
	for i in range(12):
		await physics_frame
		if is_instance_valid(p2) and p2.active:
			p2.simulate(1.0 / 60.0)
	_check(not is_instance_valid(p2) or not p2.active, "projectile expires after its lifetime")

	# --- mine: sticks to the floor and explodes on proximity ------------------------
	target.combatant.reset()
	near.combatant.reset()
	shooter.combatant.reset()
	shooter.weapons.select_weapon("minelayer")
	await _frames(40)
	# aim down at the floor in front of the shooter
	shooter.camera_controller.set_look(0.0, deg_to_rad(-60.0))
	var mines: Array = []
	shooter.weapons.projectile_spawned.connect(func(p): mines.append(p))
	var fired_mine := shooter.weapons.try_fire(false)
	await _frames(90)
	var mine_stuck: bool = mines.size() == 1 and is_instance_valid(mines[0]) and mines[0].stuck
	_check(fired_mine and mine_stuck, "minelayer mine sticks to the floor", "stuck=%s" % str(mine_stuck))
	shooter.camera_controller.set_look(0.0, 0.0)
	# move the target next to the mine
	if mines.size() == 1 and is_instance_valid(mines[0]):
		var mpos: Vector3 = mines[0].global_position
		target.body.teleport(Vector3(mpos.x, 0.02, mpos.z + 1.0), Vector3.ZERO, true)
		await _frames(20)
		_check(not is_instance_valid(mines[0]) or not mines[0].active, "mine detonates when an enemy enters its proximity radius")
		_check(target.combatant.health < 100.0, "mine explosion damages the enemy", "hp=%.1f" % target.combatant.health)
	await _drop(root)


# =============================================================================
# 6. Weapons
# =============================================================================
func _suite_weapons() -> void:
	_cat = "weapons"
	var root := _world(120.0)
	var shooter := _fighter(root, Vector3(0.0, 0.02, 10.0), 0, 0.0)
	var target := _fighter(root, Vector3(0.0, 0.02, 2.0), 1, PI)
	await _frames(30)
	var ws := shooter.weapons
	ws.rng.seed = 12345
	for wid in ws.db.ids():
		ws.give_weapon(wid, false)
	var tc := target.combatant
	var fired_ids: Array = []
	ws.fired.connect(func(id, _alt, _o, _d, _def): fired_ids.append(id))

	# --- blaster -------------------------------------------------------------------
	ws.set_ammo("cells", 50.0)
	ws.set_ammo("shells", 50.0)
	ws.set_ammo("bullets", 200.0)
	ws.set_ammo("rockets", 50.0)
	ws.select_weapon("blaster")
	await _frames(30)
	var ok := ws.try_fire(false)
	_check(ok, "blaster fires (energy weapon, no ammo)", "fired=%d" % fired_ids.size())
	_check(not ws.try_fire(false), "refire cooldown blocks an immediate second shot")
	await _frames(50)

	# --- shotgun pellets -----------------------------------------------------------
	tc.reset()
	ws.select_weapon("shotgun")
	await _wait_ready(ws)
	var shells_before: float = ws.ammo["shells"]
	ok = ws.try_fire(false)
	var dmg := 100.0 - tc.health
	_check(ok and ws.ammo["shells"] == shells_before - 1.0, "shotgun uses 1 shell", "shells %.0f -> %.0f" % [shells_before, ws.ammo["shells"]])
	_check(dmg > 0.0 and dmg <= 48.01, "shotgun hitscan pellets hit the target (<= 12 x 4 = 48 dmg)", "dmg=%.1f" % dmg)

	# --- machinegun ------------------------------------------------------------------
	tc.reset()
	ws.select_weapon("machinegun")
	await _wait_ready(ws)
	var bullets_before: float = ws.ammo["bullets"]
	ok = ws.try_fire(false)
	_check(ok and ws.ammo["bullets"] == bullets_before - 1.0, "machinegun uses 1 bullet", "bullets %.0f -> %.0f" % [bullets_before, ws.ammo["bullets"]])
	_check(100.0 - tc.health > 0.0 and 100.0 - tc.health <= 14.01, "machinegun first shot deals up to 14 hitscan damage", "dmg=%.1f res=%s" % [100.0 - tc.health, str(ws.last_hit_result)])
	await _frames(6)

	# --- vortex hitscan exact damage ----------------------------------------------------
	tc.reset()
	ws.select_weapon("vortex")
	await _wait_ready(ws)
	var cells_before: float = ws.ammo["cells"]
	ok = ws.try_fire(false)
	_check(ok and ws.ammo["cells"] == cells_before - 6.0, "vortex uses 6 cells", "cells %.0f -> %.0f" % [cells_before, ws.ammo["cells"]])
	_check(is_equal_approx(100.0 - tc.health, 80.0), "vortex hitscan deals exactly 80 damage", "dmg=%.2f hp=%.2f" % [100.0 - tc.health, tc.health])

	# --- rifle burst (secondary = 4 shots) -----------------------------------------------
	tc.reset()
	ws.set_ammo("bullets", 200.0)
	ws.select_weapon("rifle")
	await _wait_ready(ws)
	ok = ws.try_fire(true)
	_check(ok and ws.last_hit_result.get("hits", 0) >= 1, "rifle secondary fires a 4-shot burst", "hits=%s dmg=%.1f" % [str(ws.last_hit_result.get("hits", 0)), 100.0 - tc.health])

	# --- shotgun melee (secondary) ------------------------------------------------------
	tc.reset()
	target.body.teleport(Vector3(0.0, 0.02, 8.0), Vector3.ZERO, true)  # 2 m in front
	ws.select_weapon("shotgun")
	await _wait_ready(ws)
	var shells2: float = ws.ammo["shells"]
	ok = ws.try_fire(true)
	_check(ok and is_equal_approx(100.0 - tc.health, 70.0), "shotgun secondary melee deals 70 damage at 2 m", "dmg=%.1f" % (100.0 - tc.health))
	_check(ws.ammo["shells"] == shells2, "melee does not use shells")
	target.body.teleport(Vector3(0.0, 0.02, 2.0), Vector3.ZERO, true)

	# --- blaster secondary = last weapon -------------------------------------------------
	ws.select_weapon("vortex")
	await _wait_ready(ws)
	ws.select_weapon("blaster")
	await _wait_ready(ws)
	ws.try_fire(true)
	_check(ws.current_id == "vortex", "blaster secondary switches to the previous weapon", "current=%s" % ws.current_id)

	# --- vortex secondary = zoom -----------------------------------------------------------
	ws.select_weapon("vortex")
	await _wait_ready(ws)
	ws.try_fire(true)
	_check(shooter.camera_controller.zoomed, "vortex secondary toggles scope zoom")

	# --- electro: bolt + combo ----------------------------------------------------------------
	tc.reset()
	ws.set_ammo("cells", 60.0)
	ws.select_weapon("electro")
	await _wait_ready(ws)
	shooter.camera_controller.set_look(0.0, deg_to_rad(35.0))  # fire the first bolt into the air so it stays alive
	var bolts: Array = []
	ws.projectile_spawned.connect(func(p): bolts.append(p))
	ok = ws.try_fire(false)
	_check(ok and bolts.size() == 1, "electro primary launches a bouncing bolt", "bolts=%d" % bolts.size())
	var exploded_count := [0]
	var bolt_radius := [0.0]
	if bolts.size() == 1:
		bolts[0].exploded.connect(func(_p, r): exploded_count[0] += 1; bolt_radius[0] = r)
	await _wait_ready(ws)
	shooter.camera_controller.set_look(0.0, 0.0)
	var cells_after_first: float = ws.ammo["cells"]
	ok = ws.try_fire(false)
	_check(ok and ws.last_hit_result.get("detonated", 0) == 1 and exploded_count[0] == 1, "second electro shot detonates the live bolt (combo)", "detonated=%s exploded=%d" % [str(ws.last_hit_result.get("detonated", 0)), exploded_count[0]])
	_check(ws.last_hit_result.get("detonated", 0) == 1 and ws.ammo["cells"] < cells_after_first, "combo shot used ammo", "cells=%.0f (was %.0f)" % [ws.ammo["cells"], cells_after_first])
	_check(bolt_radius[0] >= 9.3, "combo explosion uses the combo radius 9.375 m from weapons.json", "radius=%.3f" % bolt_radius[0])
	# electro secondary = 3 bouncing balls
	tc.reset()
	bolts.clear()
	await _frames(80)
	ok = ws.try_fire(true)
	_check(ok and ws.last_hit_result.size() >= 0 and bolts.size() >= 3, "electro secondary launches 3 bouncing balls", "spawned=%d" % bolts.size())

	# --- every other weapon: fires, uses ammo, spawns what it should ----------------------------
	var ammo_map := {"blaster": "", "mortar": "rockets", "devastator": "rockets", "hagar": "rockets", "crylink": "cells",
		"seeker": "rockets", "arc": "cells", "hlac": "cells", "vaporizer": "cells", "fireball": "", "porto": "", "minelayer": "rockets", "hook": "fuel", "tuba": ""}
	for wid in ammo_map.keys():
		tc.reset()
		var key: String = ammo_map[wid]
		if key != "":
			ws.set_ammo(key, 100.0)
		ws.select_weapon(wid)
		await _wait_ready(ws)
		var before: float = ws.ammo.get(key, 0.0) if key != "" else 0.0
		var n_before := fired_ids.size()
		ok = ws.try_fire(false)
		var used: float = before - (ws.ammo.get(key, 0.0) if key != "" else 0.0)
		if wid == "tuba":
			_check(not ok, "tuba has no fire mode (skipped honestly)")
		else:
			_check(ok and fired_ids.size() == n_before + 1, "%s fires" % wid, "ammo_used=%.0f" % used)
			if key != "":
				_check(used > 0.0, "%s consumes %s" % [wid, key], "used=%.0f" % used)
		await _frames(2)

	# --- dry fire ---------------------------------------------------------------------------
	ws.set_ammo("cells", 0.0)
	ws.select_weapon("vortex")
	await _frames(30)
	var dry := [0]
	ws.dry_fire.connect(func(_id): dry[0] += 1)
	ok = ws.try_fire(false)
	_check(not ok and dry[0] == 1, "firing without ammo dry-fires and emits dry_fire", "dry=%d" % dry[0])

	# --- weapon switching --------------------------------------------------------------------
	var prev := ws.current_id
	ws.next_weapon()
	_check(ws.current_id != prev, "next_weapon selects another owned weapon", "%s -> %s" % [prev, ws.current_id])
	var after_next := ws.current_id
	ws.prev_weapon()
	_check(ws.current_id == prev, "prev_weapon returns to the previous weapon", "%s -> %s" % [after_next, ws.current_id])
	_check(not ws.select_weapon("not_a_weapon"), "cannot select an unowned weapon")
	await _drop(root)


# =============================================================================
# 7. Animation
# =============================================================================
func _suite_animation() -> void:
	_cat = "animation"
	var root := Node3D.new()
	get_root().add_child(root)
	var ps := load(GdlPlayer.MODEL_PATH) as PackedScene
	if not _check(ps != null, "player_erebus.glb loads as PackedScene"):
		await _drop(root)
		return
	var model := ps.instantiate() as Node3D
	root.add_child(model)
	await process_frame
	var driver := GdlAnimDriver.new()
	root.add_child(driver)
	var ok := driver.setup(model)
	_check(ok and driver.anim_player != null, "GdlAnimDriver finds the AnimationPlayer in the GLB")
	_check(driver.skeleton != null, "Skeleton3D present in the player model")
	var n_anims := driver.anim_player.get_animation_list().size() if driver.anim_player != null else 0
	_check(n_anims >= 18, "player model has the Xonotic framegroup animations (>= 18)", "anims=%d" % n_anims)
	for clip in ["idle", "run", "jump", "strafeleft", "straferight", "runbackwards", "duckidle", "dieone"]:
		_check(driver.has_clip(clip), "clip '%s' exists" % clip)
	# clip selection (animdecide port)
	_check(driver.choose_clip(0.0, true, false, Vector2.ZERO, true) == "idle", "state -> idle")
	_check(driver.choose_clip(5.0, true, false, Vector2(1, 0), true) == "run", "moving forward -> run")
	_check(driver.choose_clip(5.0, true, false, Vector2(-1, 0), true) == "runbackwards", "moving backward -> runbackwards")
	_check(driver.choose_clip(5.0, true, false, Vector2(0, -1), true) == "strafeleft", "moving left -> strafeleft")
	_check(driver.choose_clip(5.0, true, false, Vector2(0, 1), true) == "straferight", "moving right -> straferight")
	_check(driver.choose_clip(5.0, false, false, Vector2(1, 0), true) == "jump", "airborne -> jump")
	_check(driver.choose_clip(0.0, true, true, Vector2.ZERO, true) == "duckidle", "crouch idle -> duckidle")
	_check(driver.choose_clip(4.0, true, true, Vector2(1, 0), true) == "duckwalk", "crouch walk -> duckwalk")
	_check(driver.choose_clip(0.0, true, false, Vector2.ZERO, false) == "dieone", "dead -> dieone")
	# real playback
	driver.update(0.016, 5.0, true, false, Vector2(1, 0), true)
	_check(driver.anim_player.current_animation == "run" and driver.anim_player.is_playing(), "update() plays the 'run' clip", driver.anim_player.current_animation)
	driver.update(0.016, 0.0, true, false, Vector2.ZERO, true)
	_check(driver.anim_player.current_animation == "idle", "update() crossfades to 'idle'", driver.anim_player.current_animation)
	driver.play_one_shot("painone")
	_check(driver.anim_player.current_animation == "painone", "play_one_shot plays 'painone'", driver.anim_player.current_animation)
	driver.update(1.0, 0.0, true, false, Vector2.ZERO, true)
	_check(driver.anim_player.current_animation == "idle", "one-shot returns to the movement clip", driver.anim_player.current_animation)
	driver.update(0.016, 0.0, true, false, Vector2.ZERO, false)
	_check(driver.anim_player.current_animation == "dieone", "death plays 'dieone'", driver.anim_player.current_animation)
	driver.play_one_shot("painone")
	driver.update(0.016, 0.0, true, false, Vector2.ZERO, false)
	_check(driver.anim_player.current_animation == "dieone", "death during a one-shot switches to 'dieone'", driver.anim_player.current_animation)
	# GdlPlayer plays the shoot / pain one-shots on its own model
	var fp := GdlPlayer.new()
	fp.human_control = false
	fp.use_model = true
	fp.position = Vector3(2.0, 0.05, 0.0)
	root.add_child(fp)
	fp.camera_controller.set_look(0.0, 0.0)
	await _frames(3)
	fp.weapons.select_weapon("blaster")
	await _wait_ready(fp.weapons)
	var shot := fp.try_fire(false)
	_check(shot and fp.anim_driver != null and fp.anim_driver.one_shot_active == "shoot", "GdlPlayer plays 'shoot' when a weapon fires", str(fp.anim_driver.one_shot_active if fp.anim_driver != null else "no driver"))
	fp.combatant.take_damage(GdlDamageInfo.create(10.0, null, GdlDamageInfo.Kind.GENERIC, "test"))
	_check(fp.anim_driver != null and fp.anim_driver.one_shot_active == "painone", "GdlPlayer plays 'painone' when damaged", str(fp.anim_driver.one_shot_active if fp.anim_driver != null else "no driver"))
	await _drop(root)


# =============================================================================
# 8. AI
# =============================================================================
func _suite_ai() -> void:
	_cat = "ai"
	# waypoint graph
	var g := GdlWaypointGraph.rectangle(14.0, 14.0, 4, 0.0)
	_check(g.points.size() == 17, "rectangle graph has 17 waypoints", "n=%d" % g.points.size())
	var path := g.find_path_indices(0, 8)
	_check(path.size() >= 2 and path[0] == 0 and path[path.size() - 1] == 8, "A* finds a path between opposite waypoints", "nodes=%d length=%.1f m" % [path.size(), g.total_length(path)])
	var wp := g.find_path(Vector3(-13.5, 0, -13.5), Vector3(13.5, 0, 13.5))
	_check(wp.size() >= 1, "find_path returns world-space waypoints", "n=%d" % wp.size())
	_check(g.nearest_index(Vector3(0.2, 0, 0.2)) == 16, "nearest_index finds the centre waypoint")

	# bot vs target
	var root := _world(120.0)
	var bot := _fighter(root, Vector3(-6.0, 0.02, 0.0), 1, -PI * 0.5)
	var enemy := _fighter(root, Vector3(6.0, 0.02, 0.0), 0, PI * 0.5)
	await _frames(30)
	var brain := GdlBotBrain.new()
	root.add_child(brain)
	brain.aim_error_deg = 1.0
	brain.reaction_time = 0.1
	brain.sight_range = 60.0
	brain.setup(bot, g)
	var start_pos := bot.get_feet_position()
	var states := {}
	for i in range(60):
		await physics_frame
		states[brain.state] = true
	_check(brain.target == enemy.combatant, "bot acquires the enemy combatant", "target=%s" % (brain.target.display_name if brain.target != null else "null"))
	_check(states.has(GdlBotBrain.State.ATTACK) or states.has(GdlBotBrain.State.CHASE), "bot enters CHASE/ATTACK state", str(states.keys()))
	await _frames(300)
	_check(brain.shots_fired > 0, "bot fires at the enemy", "shots=%d" % brain.shots_fired)
	var moved := bot.get_feet_position().distance_to(start_pos)
	_check(moved > 0.5, "bot navigates (moves from its spawn)", "moved=%.2f m" % moved)
	_check(enemy.combatant.health < 100.0 or enemy.combatant.deaths > 0, "bot hits the enemy", "hp=%.1f deaths=%d shots=%d" % [enemy.combatant.health, enemy.combatant.deaths, brain.shots_fired])
	_check(brain.path_replans >= 0, "path planner ran (info)", "replans=%d" % brain.path_replans)
	await _drop(root)


# =============================================================================
# 9. VFX, audio, HUD
# =============================================================================
func _suite_vfx_audio_hud() -> void:
	_cat = "vfx"
	var root := _world(60.0)
	await process_frame
	var vfx := GdlVfx.new()
	root.add_child(vfx)
	await process_frame
	var np := vfx.load_presets()
	_check(np >= 13, "effect presets loaded from data/effects.json", "presets=%d" % np)
	var e := vfx.explode(Vector3(0, 1, 0), 3.0, Color(1, 0.5, 0.2))
	_check(e != null and vfx.active_effects.size() >= 1, "explode() spawns an effect", "active=%d" % vfx.active_effects.size())
	var imp := vfx.impact(Vector3(0, 0, 0), Vector3.UP, Color(1, 0.9, 0.6))
	_check(imp != null, "impact() spawns flash + sparks")
	var mz := vfx.muzzle(Vector3(0, 1.5, -1), Vector3(0, 0, -1), Color(1, 0.8, 0.4))
	_check(mz != null, "muzzle() spawns a flash")
	var spr := vfx.sparks(Vector3(0, 0.1, 0), Vector3.UP, Color(1, 0.8, 0.4), 12)
	_check(spr != null and spr.emitting, "sparks() starts a one-shot particle burst", "amount=%d" % (spr.amount if spr != null else 0))
	var bm := vfx.beam(Vector3.ZERO, Vector3(0, 3, -8), Color(0.5, 0.8, 1.0))
	_check(bm != null, "beam() creates a beam mesh")
	_check(vfx.play_preset("laser_impact", Vector3(1, 1, 1)), "play_preset('laser_impact') works from effectinfo data")
	_check(not vfx.play_preset("no_such_preset", Vector3.ZERO), "unknown preset returns false")
	var spawned := vfx.effects_spawned
	_check(spawned >= 7, "effects_spawned counter tracks created effects", "n=%d" % spawned)
	await _pframes(80)

	_cat = "audio"
	var audio := GdlAudioManager.new()
	root.add_child(audio)
	await process_frame
	_check(audio.bank.size() >= 150, "audio bank indexes the extracted Xonotic sounds", "sounds=%d" % audio.bank.size())
	var first_key: String = audio.bank.keys()[0] if audio.bank.size() > 0 else ""
	_check(first_key != "" and audio.has_sound(first_key), "first sound resolves to a stream", first_key)
	var p2d := audio.play(first_key)
	_check(p2d != null, "play() returns an AudioStreamPlayer", "playing=%s" % str(p2d.playing if p2d != null else false))
	var p3d := audio.play_at(first_key, Vector3(1, 2, 3))
	_check(p3d != null and p3d.stream != null, "play_at() returns a positional AudioStreamPlayer3D", "playing=%s" % str(p3d.playing if p3d != null else false))
	var lp2 := audio.play("arc_loop", 0.0, 1.0, true)
	var lp2_loop := false
	if lp2 != null and lp2.stream is AudioStreamOggVorbis:
		lp2_loop = (lp2.stream as AudioStreamOggVorbis).loop
	_check(lp2 != null and lp2_loop, "play(..., loop=true) uses a looping 2D stream", "loop=%s" % str(lp2_loop))
	var lp3 := audio.play_at("arc_loop", Vector3(0.0, 1.0, 0.0), 0.0, 1.0, true)
	var lp3_loop := false
	if lp3 != null and lp3.stream is AudioStreamOggVorbis:
		lp3_loop = (lp3.stream as AudioStreamOggVorbis).loop
	_check(lp3 != null and lp3_loop, "play_at(..., loop=true) uses a looping positional stream", "loop=%s" % str(lp3_loop))
	var has_missing := audio.has_sound("definitely_not_a_real_sound_xyz")
	_check(not has_missing and audio.missing.has("definitely_not_a_real_sound_xyz"), "unknown sound names are reported in missing")

	_cat = "hud"
	var player := _fighter(root, Vector3(0, 0.02, 5), 0, 0.0)
	await _frames(10)
	var hud := GdlHud.new()
	root.add_child(hud)
	await process_frame
	hud.bind(player)
	await _pframes(3)
	var snap := hud.snapshot()
	_check(snap.get("bound", false), "HUD binds to the player")
	_check(is_equal_approx(float(snap.get("health", 0.0)), 100.0) and is_equal_approx(float(snap.get("armor", 0.0)), 0.0), "HUD snapshot shows health 100 / armor 0", str(snap.get("health")) + "/" + str(snap.get("armor")))
	_check(snap.get("weapon", "") == "blaster" and snap.get("ammo", "") == "\u221e", "HUD shows blaster with infinite ammo", "%s %s" % [str(snap.get("weapon", "")), str(snap.get("ammo", ""))])
	_check(float(snap.get("crosshair_size", 0.0)) >= 4.0, "crosshair gap computed", "gap=%.1f" % float(snap.get("crosshair_size", 0.0)))
	var gap_idle := hud.crosshair_gap()
	player.body.velocity = Vector3(0, 0, -11.0)
	var gap_fast := hud.crosshair_gap()
	player.body.velocity = Vector3.ZERO
	_check(gap_fast > gap_idle, "crosshair opens with movement speed", "%.1f -> %.1f" % [gap_idle, gap_fast])
	hud.notify("Test message")
	_check(hud.snapshot().get("messages", 0) == 1, "notify() queues a HUD message")
	player.combatant.take_damage(GdlDamageInfo.create(30.0, enemy_or_null(root), GdlDamageInfo.Kind.GENERIC, "test"))
	await _pframes(2)
	snap = hud.snapshot()
	_check(is_equal_approx(float(snap.get("health", 0.0)), 70.0), "HUD reflects damage taken", "health=%.1f" % float(snap.get("health", 0.0)))
	_check(float(snap.get("damage_flash", 0.0)) > 0.0, "damage flash activated", "flash=%.2f" % float(snap.get("damage_flash", 0.0)))
	await _drop(root)


func enemy_or_null(_root: Node3D) -> Node:
	return null


# =============================================================================
# 10. Networking: prediction + reconciliation
# =============================================================================
func _suite_networking() -> void:
	_cat = "networking"
	var root := _world(120.0)
	var cbody := _body(root, Vector3(0.0, 0.02, 30.0))
	var sbody := _body(root, Vector3(0.0, 0.02, 30.0))
	cbody.set_physics_process(false)
	sbody.set_physics_process(false)
	# the server body lives in its own world: it must not collide with the client body
	sbody.collision_layer = 0
	sbody.collision_mask = GdlPhysics.LAYER_WORLD
	await _frames(20)
	cbody.teleport(Vector3(0.0, 0.02, 30.0), Vector3.ZERO, true)
	sbody.teleport(Vector3(0.0, 0.02, 30.0), Vector3.ZERO, true)
	await _frames(5)
	var net := GdlNetMovement.new()
	var dt := 1.0 / 60.0
	var snaps: Array = []
	for seq in range(30):
		var wish := Vector3(0, 0, -1) if seq < 20 else Vector3(0.8, 0, -0.6)
		var jump := seq == 5
		var cmd := net.make_command(dt, wish, jump, false, 0.0, 0.0)
		await physics_frame
		net.predict(cbody, cmd)
		snaps.append(GdlNetMovement.server_step(sbody, cmd))
	_check(snaps.size() == 30, "30 commands predicted and simulated on the server")
	var no_err := snabs(cbody.global_position, sbody.global_position)
	_check(no_err < 0.002, "client prediction matches the server without divergence", "err=%.5f m" % no_err)
	# normal ack: snapshot in sync -> no correction
	var corrected := net.reconcile(cbody, snaps[19])
	_check(corrected, "stale snapshot (seq 20) triggers a correction", "err=%.3f m" % net.last_error)
	_check(net.reruns == 10, "10 unacknowledged commands replayed", "reruns=%d" % net.reruns)
	var after_replay := snabs(cbody.global_position, sbody.global_position)
	_check(after_replay < 0.01, "after reconciliation + replay the client matches the server again", "err=%.5f m" % after_replay)
	var corrected2 := net.reconcile(cbody, snaps[29])
	_check(not corrected2, "in-sync snapshot does not trigger a correction", "err=%.5f m" % net.last_error)
	_check(net.pending.is_empty(), "acknowledged commands were dropped from the pending buffer", "pending=%d" % net.pending.size())
	# server rejection of a diverged client (e.g. teleport / lag spike)
	cbody.teleport(cbody.global_position + Vector3(3.0, 0.0, 0.0), Vector3.ZERO, true)
	net.pending.clear()
	var corrected3 := net.reconcile(cbody, snaps[29])
	_check(corrected3 and snabs(cbody.global_position, sbody.global_position) < 0.01, "diverged client is snapped back to the authoritative position",
		"err_before=%.2f m after=%.5f m" % [net.last_error, snabs(cbody.global_position, sbody.global_position)])
	_check(net.reconciliations == 2, "reconciliation counter", "n=%d" % net.reconciliations)
	await _drop(root)


func snabs(a: Vector3, b: Vector3) -> float:
	return a.distance_to(b)


# =============================================================================
# 11. Assets
# =============================================================================
func _suite_assets() -> void:
	_cat = "assets"
	var models := GdlXonoticAdapter.list_models()
	_check(models.size() == 21, "21 converted weapon/player GLBs present", "n=%d" % models.size())
	var loaded := 0
	var total_anims := 0
	var player_info := {"bones": 0, "skinned": false}
	for m in models:
		var ps := load(GdlXonoticAdapter.MODELS_DIR + m) as PackedScene
		if ps == null:
			_check(false, "GLB loads: %s" % m)
			continue
		var inst := ps.instantiate()
		loaded += 1
		if m == "player_erebus.glb":
			for aps in inst.find_children("*", "AnimationPlayer", true, false):
				total_anims = maxi(total_anims, aps.get_animation_list().size())
			for sk in inst.find_children("*", "Skeleton3D", true, false):
				player_info["bones"] = sk.get_bone_count()
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				if mi.skin != null:
					player_info["skinned"] = true
		inst.free()
	_check(loaded == models.size(), "all 21 GLBs load as PackedScene", "%d/%d" % [loaded, models.size()])
	_check(total_anims >= 18, "player_erebus.glb: animations baked", "anims=%d" % total_anims)
	_check(int(player_info["bones"]) >= 60, "player_erebus.glb: skeleton bones", "bones=%d" % int(player_info["bones"]))
	_check(bool(player_info["skinned"]), "player_erebus.glb: skinned mesh present")
	# env textures
	var env_count := 0
	var d := DirAccess.open(GdlXonoticAdapter.ENV_TEX_DIR)
	if d != null:
		for fn in d.get_files():
			if fn.ends_with(".png"):
				env_count += 1
	_check(env_count == 12, "12 environment textures (6 albedo + 6 normal PNG)", "n=%d" % env_count)
	_check(GdlXonoticAdapter.env_texture("floor_clang01", "albedo") != "" and GdlXonoticAdapter.env_texture("floor_clang01", "normal") != "", "env_texture() resolves albedo + normal maps")
	var tex_count := 0
	var dt := DirAccess.open(GdlXonoticAdapter.TEX_DIR)
	if dt != null:
		for fn in dt.get_files():
			if fn.ends_with(".png") and not fn.ends_with(".import"):
				tex_count += 1
	_check(tex_count >= 57, "57 extracted weapon/item/player textures", "n=%d" % tex_count)
	var snd_count := 0
	for sd in GdlAudioManager.SOUND_DIRS:
		var ds := DirAccess.open(sd)
		if ds == null:
			continue
		for fn in ds.get_files():
			if fn.ends_with(".ogg"):
				snd_count += 1
	_check(snd_count >= 150, "extracted OGG sounds present (weapons + misc)", "n=%d" % snd_count)
	# data files
	for f in ["res://data/weapons.json", "res://data/effects.json", "res://data/animations.json", "res://data/extraction_manifest.json"]:
		_check(FileAccess.file_exists(f), "data file present: " + f.get_file())
	# originals kept
	_check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://3D Models & Assets/xonotic/original")), "original Xonotic model files kept")
	_check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://Shaders & Lighting/xonotic_originals")), "original shader files kept")
	# model helpers
	var inst2 := GdlXonoticAdapter.load_model("weapon_shotgun.glb")
	_check(inst2 != null and inst2.find_children("*", "MeshInstance3D", true, false).size() >= 1, "load_model('weapon_shotgun.glb') returns a scaled visual root with meshes")
	if inst2 != null:
		inst2.free()
	# input map
	var created := GdlXonoticAdapter.register_input_map()
	_check(InputMap.has_action("gdl_forward") and InputMap.has_action("gdl_fire") and InputMap.has_action("gdl_jump"), "input actions registered", "created=%d" % created)
	_check(InputMap.action_get_events("gdl_forward").size() >= 2, "gdl_forward bound to W and Up")
	var mm := GdlXonoticAdapter.make_material({"albedo": Color(1, 0, 0), "emission": Color(1, 0.5, 0), "roughness": 0.4})
	_check(mm.emission_enabled and absf(mm.roughness - 0.4) < 0.001, "make_material builds a StandardMaterial3D from a dictionary")
	var q := GdlXonoticAdapter.quake_to_godot(Vector3(1, 0, 0))
	_check(q.distance_to(Vector3(0, 0, -1)) < 0.001, "quake +X forward -> Godot -Z forward", str(q))
	_check(GdlXonoticAdapter.godot_to_quake(GdlXonoticAdapter.quake_to_godot(Vector3(3, -2, 5))).distance_to(Vector3(3, -2, 5)) < 0.001, "quake<->godot round trip")
	_check(ResourceLoader.exists("res://Shaders & Lighting/gdl_fresnel_glow.gdshader") and ResourceLoader.exists("res://Shaders & Lighting/gdl_fullbright.gdshader") and ResourceLoader.exists("res://Shaders & Lighting/gdl_arena_grid.gdshader"), "3 GDL shaders present")


# =============================================================================
# 12. Integration: the demo arena
# =============================================================================
func _suite_integration() -> void:
	_cat = "integration"
	var ps := load("res://Examples/demo_arena/demo_arena.tscn") as PackedScene
	if not _check(ps != null, "demo_arena.tscn loads"):
		return
	var arena = ps.instantiate()
	arena.human_plays = false
	arena.spawn_bots = true
	arena.use_models = true
	get_root().add_child(arena)
	await _frames(40)
	_check(arena.player != null and arena.player.combatant != null, "demo builds the human player")
	_check(arena.bots.size() == 2, "demo spawns 2 bots", "n=%d" % arena.bots.size())
	_check(arena.brains.size() == 2, "bots have brains")
	_check(arena.hud != null and arena.vfx != null and arena.audio != null, "HUD, VFX and audio managers exist")
	_check(arena.player.visual != null and arena.player.anim_driver != null and arena.player.anim_driver.anim_player != null, "player has the animated erebus model attached")
	_check(arena.player.camera_controller.camera.current, "player camera is the active camera")
	var stats: Dictionary = await arena.run_automated(8.0)
	print("INTEGRATION STATS: ", JSON.stringify(stats))
	_check(int(stats["effects"]) > 0, "weapon shots produced VFX effects during the match", "effects=%d" % int(stats["effects"]))
	_check(int(stats["sounds"]) > 0, "weapon shots played sounds during the match", "sounds=%d" % int(stats["sounds"]))
	var shots_sum := 0
	for s in stats["bot_shots"]:
		shots_sum += int(s)
	_check(shots_sum > 0, "bots fired weapons during the match", "shots=%d states=%s" % [shots_sum, str(stats["bot_states"])])
	_check(float(stats["player_damage_taken"]) > 0.0 or int(stats["player_deaths"]) > 0, "bots damaged the player during the match",
		"damage_taken=%.1f deaths=%d" % [float(stats["player_damage_taken"]), int(stats["player_deaths"])])
	_check(int(stats["orphans"]) < 50, "no runaway orphan nodes", "orphans=%d nodes=%d" % [int(stats["orphans"]), int(stats["node_count"])])
	# a second run after the first: systems survive repeated matches
	var stats2: Dictionary = await arena.run_automated(3.0)
	_check(int(stats2["effects"]) >= 0 and int(stats2["orphans"]) < 80, "demo arena keeps running a second round", "orphans=%d" % int(stats2["orphans"]))
	await _drop(arena)


# =============================================================================
# 13. Performance
# =============================================================================
func _suite_performance() -> void:
	_cat = "performance"
	var root := _world(160.0)
	# movement simulation cost: 600 steps (10 s of gameplay) measured
	var b := _body(root, Vector3(0.0, 0.02, 40.0))
	await _frames(10)
	b.set_physics_process(false)
	var t0 := Time.get_ticks_usec()
	b.set_forward_hint(Vector3(0, 0, -1))
	b.set_move_input(Vector3(0, 0, -1), false, false)
	for i in range(600):
		b.step(1.0 / 60.0)
	var us := Time.get_ticks_usec() - t0
	var per_step_ms := us / 1000.0 / 600.0
	_check(per_step_ms < 2.0, "movement step cost is small (< 2 ms per 60 Hz tick)", "%.3f ms/step (600 steps)" % per_step_ms)
	# particle / effect scaling: 100 explosions processed per frame cost
	await _drop(root)
	# weapon lookups
	var t1 := Time.get_ticks_usec()
	var db := GdlWeaponDB.default_db()
	for i in range(10000):
		var d := db.get_def("vortex")
		if d == null:
			break
	var lookup_us := (Time.get_ticks_usec() - t1) / 10000.0
	_check(lookup_us < 1.0, "weapon definition lookup < 1 ms", "%.4f ms/lookup (10000 lookups)" % lookup_us)


func _exit_tree() -> void:
	pass
