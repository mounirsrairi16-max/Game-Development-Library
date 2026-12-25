class_name GdlProjectile
extends Node3D
## Generic Xonotic-style projectile: rockets, grenades (mortar), bouncing electro
## bolts, crylink, hagar, seeker, fireball, mines, porto, hook and blaster bolts.
##
## Movement is ray based inside simulate(dt) so it is deterministic and can be
## unit-tested without a physics server: the node needs a World3D (be in the tree).
## Collision mask: GdlPhysics.MASK_SHOOTABLE (world + players + bots).

signal exploded(position: Vector3, radius: float)
signal direct_hit(victim: GdlCombatant, info: GdlDamageInfo)
signal attached
signal bounced(normal: Vector3)

var active: bool = true
var velocity: Vector3 = Vector3.ZERO
var gravity_factor: float = 0.0     # 0 = straight (rockets, blaster), 1 = full gravity (mortar, mine)
var gravity: float = 25.0
var damage: float = 0.0
var edge_damage: float = 0.0
var splash_radius: float = 0.0
var force: float = 0.0              # knockback at the centre, m/s
var lifetime: float = 5.0
var bounce: float = 0.0             # velocity factor kept after a world bounce (0 = explode)
var bounce_stop: float = 0.0        # speed below which a bouncing projectile stops (m/s)
var stick_on_world: bool = false
var weapon_id: String = ""
var kind: int = GdlDamageInfo.Kind.GENERIC
var owner_node: Node3D = null       # shooter body (excluded from collision)
var owner_combatant: GdlCombatant = null
var exclude_rids: Array = []
var color: Color = Color(1.0, 0.5, 0.2)
var direct_damage: float = -1.0     # < 0 => use `damage` for direct hits too
var projectile_relation: String = "projectile"  # projectile | electro | mine | hook | porto
var proximity_radius: float = 0.0   # mines: trigger radius
var pull_accel: float = 0.0         # hook: acceleration toward the hook (m/s^2)
var self_damage_scale: float = 0.5  # splash damage the owner takes
var on_explosion_fx: Callable = Callable()   # func(position: Vector3, radius: float, color: Color)
var on_impact_fx: Callable = Callable()      # func(position: Vector3, normal: Vector3, color: Color)
var on_sound: Callable = Callable()          # func(sound_name: String, position: Vector3)
var sound_event: String = ""

var stuck: bool = false
var is_attached: bool = false
var alive_time: float = 0.0
var detonated_by_combo: bool = false
var _mesh: MeshInstance3D
var _light: OmniLight3D
var _exclude_cache: Array = []


## Configure the projectile from a plain dictionary (see GdlWeaponSystem._launch_projectile).
func setup(o: Dictionary) -> void:
	velocity = o.get("velocity", Vector3.ZERO)
	gravity_factor = o.get("gravity_factor", 0.0)
	damage = o.get("damage", 0.0)
	edge_damage = o.get("edge_damage", 0.0)
	splash_radius = o.get("radius", 0.0)
	force = o.get("force", 0.0)
	lifetime = o.get("lifetime", 5.0)
	bounce = o.get("bounce", 0.0)
	bounce_stop = o.get("bounce_stop", 0.0)
	stick_on_world = o.get("stick_on_world", false)
	weapon_id = o.get("weapon_id", "")
	kind = o.get("kind", GdlDamageInfo.Kind.GENERIC)
	owner_node = o.get("owner_node", null)
	owner_combatant = o.get("owner_combatant", null)
	color = o.get("color", color)
	direct_damage = o.get("direct_damage", -1.0)
	projectile_relation = o.get("relation", "projectile")
	proximity_radius = o.get("proximity_radius", 0.0)
	pull_accel = o.get("pull_accel", 0.0)
	on_explosion_fx = o.get("on_explosion_fx", Callable())
	on_impact_fx = o.get("on_impact_fx", Callable())
	on_sound = o.get("on_sound", Callable())
	sound_event = o.get("sound_event", "")
	_exclude_cache = []
	if owner_node != null and owner_node is CollisionObject3D:
		_exclude_cache.append(owner_node.get_rid())
	build_visual()


func _ready() -> void:
	if _mesh == null:
		build_visual()


func build_visual() -> void:
	if not is_inside_tree():
		return
	if _mesh == null:
		_mesh = MeshInstance3D.new()
		_mesh.name = "Bolt"
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		sm.radial_segments = 10
		sm.rings = 5
		_mesh.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.0
		_mesh.material_override = mat
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)
	if _light == null:
		_light = OmniLight3D.new()
		_light.name = "Glow"
		_light.light_color = color
		_light.light_energy = 1.6
		_light.omni_range = 3.5
		_light.shadow_enabled = false
		add_child(_light)


func _physics_process(dt: float) -> void:
	if active:
		simulate(dt)


## Advance one step.  Safe to call directly from tests.
func simulate(dt: float) -> void:
	if not active or dt <= 0.0:
		return
	alive_time += dt
	if stuck:
		if projectile_relation == "mine":
			_mine_check()
		return
	lifetime -= dt
	if lifetime <= 0.0:
		_expire()
		return
	if projectile_relation == "hook" and is_attached:
		_pull_owner(dt)
		return
	velocity.y -= gravity * gravity_factor * dt
	var from := global_position
	var to := from + velocity * dt
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, GdlPhysics.MASK_SHOOTABLE, _exclude_cache)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var r := space.intersect_ray(q)
	if r.is_empty():
		global_position = to
		_mine_check()
		return
	var collider = r["collider"]
	var normal: Vector3 = r["normal"]
	var point: Vector3 = r["position"]
	var target := GdlCombatant.of(collider)
	if target != null and target != owner_combatant:
		_hit_combatant(target, point, normal)
		return
	# --- world hit -----------------------------------------------------------
	if projectile_relation == "hook":
		is_attached = true
		stuck = true
		velocity = Vector3.ZERO
		global_position = point + normal * 0.05
		attached.emit()
		return
	if projectile_relation == "porto":
		stuck = true
		velocity = Vector3.ZERO
		global_position = point + normal * 0.2
		attached.emit()
		return
	if stick_on_world:
		stuck = true
		velocity = Vector3.ZERO
		global_position = point + normal * 0.05
		attached.emit()
		return
	if bounce > 0.0:
		# DarkPlaces MOVETYPE_BOUNCE: reflect the velocity into the surface with the
		# bounce factor: v' = v - n * (1 + bounce) * (v . n)
		var bvel := velocity - normal * ((1.0 + bounce) * velocity.dot(normal))
		global_position = point + normal * 0.06
		velocity = bvel
		bounced.emit(normal)
		if on_impact_fx.is_valid():
			on_impact_fx.call(point, normal, color)
		if velocity.length() < bounce_stop or velocity.length() < 0.4:
			if splash_radius > 0.0 and damage > 0.0:
				explode(point + normal * 0.1)
			else:
				_finish()
		return
	# solid hit: explode or vanish
	if splash_radius > 0.0 or damage > 0.0:
		explode(point + normal * 0.1)
	else:
		if on_impact_fx.is_valid():
			on_impact_fx.call(point, normal, color)
		_finish()


func _hit_combatant(target: GdlCombatant, point: Vector3, normal: Vector3) -> void:
	var dd: float = damage if direct_damage < 0.0 else direct_damage
	if dd > 0.0:
		var info := GdlDamageInfo.create(dd, owner_combatant, kind, weapon_id)
		info.hit_position = point
		info.knockback = velocity.normalized() * force if velocity.length_squared() > 0.01 else Vector3.ZERO
		target.take_damage(info)
		direct_hit.emit(target, info)
	if on_impact_fx.is_valid():
		on_impact_fx.call(point, normal, color)
	if splash_radius > 0.0:
		explode(point + normal * 0.1, target)
	else:
		_finish()


## Detonate now (electro combo, remote, mine trigger, timeout).
func detonate() -> void:
	if not active:
		return
	if stuck and projectile_relation == "hook":
		_finish()
		return
	if splash_radius > 0.0 or damage > 0.0:
		explode(global_position)
	else:
		_finish()


func _expire() -> void:
	if projectile_relation == "hook" or projectile_relation == "porto":
		_finish()
		return
	if splash_radius > 0.0 and damage > 0.0 and projectile_relation != "electro":
		explode(global_position)
	elif projectile_relation == "electro" and splash_radius > 0.0:
		explode(global_position)
	else:
		_finish()


func _mine_check() -> void:
	if proximity_radius <= 0.0:
		return
	var space := get_world_3d().direct_space_state
	var hits := GdlPhysics.splash_query(space, global_position, proximity_radius, GdlPhysics.MASK_SOLID, _exclude_cache)
	for h in hits:
		var c := GdlCombatant.of(h["collider"])
		if c != null and c != owner_combatant and c.alive:
			explode(global_position)
			return


func _pull_owner(dt: float) -> void:
	if owner_node == null:
		return
	if owner_node.has_method("apply_knockback"):
		var eye: Vector3 = owner_node.global_position
		if owner_node.has_method("get_eye_position"):
			eye = owner_node.get_eye_position()
		var dir := (global_position - eye)
		if dir.length() > 0.8:
			owner_node.apply_knockback(dir.normalized() * pull_accel * dt)


## Radial damage.  Direct-victim is excluded from the splash (Xonotic rule).
func explode(pos: Vector3, direct_victim: GdlCombatant = null) -> void:
	if not active:
		return
	active = false
	if splash_radius > 0.0:
		var space := get_world_3d().direct_space_state
		var hits := GdlPhysics.splash_query(space, pos, splash_radius, GdlPhysics.MASK_SOLID, _exclude_cache)
		var done: Array = []
		for h in hits:
			var c := GdlCombatant.of(h["collider"])
			if c == null or c == direct_victim or c in done or not c.alive:
				continue
			done.append(c)
			var vnode: Node3D = h["collider"] as Node3D
			var vpos: Vector3 = vnode.global_position if vnode != null else pos
			vpos.y += 0.9
			var dist := vpos.distance_to(pos)
			var w := clampf(1.0 - dist / splash_radius, 0.0, 1.0)
			var dmg: float = edge_damage + (damage - edge_damage) * w
			var info := GdlDamageInfo.create(dmg, owner_combatant, kind, weapon_id)
			info.is_splash = true
			info.hit_position = pos
			var kb := (vpos - pos)
			kb.y = maxf(kb.y, 0.0) + 0.25 * kb.length()
			if kb.length() > 0.001:
				info.knockback = kb.normalized() * force * w
			c.take_damage(info)
		# self damage / rocket jump
		if owner_combatant != null and owner_combatant.alive and owner_node != null and owner_combatant not in done:
			var onode: Node3D = owner_node
			var opos: Vector3 = onode.global_position
			opos.y += 0.9
			var odist := opos.distance_to(pos)
			if odist < splash_radius:
				var ow := clampf(1.0 - odist / splash_radius, 0.0, 1.0)
				var oinfo := GdlDamageInfo.create((edge_damage + (damage - edge_damage) * ow) * self_damage_scale, owner_combatant, kind, weapon_id)
				oinfo.is_splash = true
				oinfo.hit_position = pos
				var okb := (opos - pos)
				okb.y = maxf(okb.y, 0.0) + 0.25 * okb.length()
				if okb.length() > 0.001:
					oinfo.knockback = okb.normalized() * force * ow
				owner_combatant.take_damage(oinfo)
	exploded.emit(pos, splash_radius)
	if on_explosion_fx.is_valid():
		on_explosion_fx.call(pos, splash_radius, color)
	if on_sound.is_valid() and sound_event != "":
		on_sound.call(sound_event, pos)
	_finish()


func _finish() -> void:
	active = false
	queue_free()
