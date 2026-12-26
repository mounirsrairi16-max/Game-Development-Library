class_name GdlWeaponSystem
extends Node
## Xonotic-style weapon handling for one entity (player or bot).
##
## Data comes from data/weapons.json (GdlWeaponDB).  The class implements the
## firing archetypes found in Xonotic's qcsrc/common/weapons/weapon/*.qc:
##   hitscan / pellets  - Shotgun, MachineGun, Vortex, Rifle, Arc, HLAC, Vaporizer
##   projectile + splash - Blaster, Mortar (bounce), Devastator, Hagar, Fireball, Seeker
##   bouncing + combo    - Electro (secondary detonates live bolts of the same owner)
##   bounce projectiles  - Crylink
##   mine                - MineLayer (sticks, explodes on proximity)
##   hook                - Grappling Hook (attaches, pulls the owner)
##   porto               - Port-O-Launch (rod sticks, secondary teleports to it)
##   melee               - Shotgun secondary (swing, range from the cfg)
##   special             - Blaster secondary = previous weapon, Vortex/Rifle secondary = zoom
##
## Ammo keys follow Xonotic ammo types: shells, bullets, rockets, cells, fuel.

signal fired(weapon_id: String, alt: bool, shot_origin: Vector3, shot_dir: Vector3, def: GdlWeaponDef)
signal hit_confirmed(victim: GdlCombatant, damage: float, killed: bool, weapon_id: String)
signal weapon_changed(weapon_id: String)
signal dry_fire(weapon_id: String)
signal projectile_spawned(projectile: GdlProjectile)
signal teleported(position: Vector3)

const DEFAULT_AMMO := {"shells": 30.0, "bullets": 200.0, "rockets": 40.0, "cells": 30.0, "fuel": 0.0}
const AMMO_KEYS := {
	"RES_SHELLS": "shells", "RES_BULLETS": "bullets", "RES_ROCKETS": "rockets",
	"RES_CELLS": "cells", "RES_FUEL": "fuel",
}
const HITSCAN_WEAPONS := ["shotgun", "machinegun", "vortex", "rifle", "arc", "hlac", "vaporizer"]

@export var db_path: String = GdlWeaponDB.DEFAULT_PATH
@export var hit_range: float = 80.0
@export var infinite_ammo: bool = false
@export var allow_self_damage: bool = false

var db: GdlWeaponDB
## Entity that owns the weapons (player / bot).  Should be a Node3D.
var holder: Node3D = null
var combatant: GdlCombatant = null
var camera_controller: GdlCameraController = null
## Where projectiles are added (defaults to holder's parent or the current scene root).
var projectiles_root: Node = null
var owned: Dictionary = {}
var ammo: Dictionary = {}
var current_id: String = ""
var last_weapon_id: String = ""
var cooldown: float = 0.0
var alt_cooldown: float = 0.0
var switch_timer: float = 0.0
var switch_delay_raise: float = 0.0
var autoswitch_on_empty: bool = true
var rng := RandomNumberGenerator.new()
## Optional callbacks wired by the game layer (VFX / audio).
var vfx_explosion: Callable = Callable()   # func(position, radius, color)
var vfx_impact: Callable = Callable()      # func(position, normal, color)
var vfx_muzzle: Callable = Callable()      # func(position, dir, color)
var vfx_muzzle_named: Callable = Callable() # func(weapon_id, position, dir, color) - preferred, data-driven
var vfx_trail: Callable = Callable()       # func(projectile_node, weapon_id) - projectile trail
var audio_play: Callable = Callable()      # func(sound_name, position, volume_db)
var _live_electro: Array = []
var _active_hook: GdlProjectile = null
var _active_porto: GdlProjectile = null
var last_hit_result: Dictionary = {}


func _ready() -> void:
	if db == null:
		db = GdlWeaponDB.load_from(db_path)
	rng.randomize()
	if ammo.is_empty():
		ammo = DEFAULT_AMMO.duplicate()


func setup(p_holder: Node3D, p_combatant: GdlCombatant, p_camera: GdlCameraController = null, p_db: GdlWeaponDB = null) -> void:
	holder = p_holder
	combatant = p_combatant
	camera_controller = p_camera
	if p_db != null:
		db = p_db
	elif db == null:
		db = GdlWeaponDB.load_from(db_path)
	if ammo.is_empty():
		ammo = DEFAULT_AMMO.duplicate()
	if combatant != null:
		combatant.knockback_target = holder
		combatant.died.connect(_on_owner_died)


## Give a weapon and (by default) select it.
func give_weapon(weapon_id: String, select_it: bool = true) -> bool:
	if db == null or db.get_def(weapon_id) == null:
		return false
	owned[weapon_id] = true
	if select_it and (current_id == "" or current_id != weapon_id):
		select_weapon(weapon_id)
	return true


func has_weapon(weapon_id: String) -> bool:
	return owned.has(weapon_id)


func select_weapon(weapon_id: String) -> bool:
	if not owned.has(weapon_id):
		return false
	if weapon_id == current_id:
		return true
	var def := db.get_def(weapon_id)
	if def == null:
		return false
	if current_id != "":
		last_weapon_id = current_id
		var old_def := db.get_def(current_id)
		if old_def != null:
			switch_delay_raise = float(old_def.extra.get("switchdelay_drop", 0.1))
	current_id = weapon_id
	switch_timer = maxf(switch_delay_raise, float(def.extra.get("switchdelay_raise", 0.1)))
	cooldown = maxf(cooldown, switch_timer)
	alt_cooldown = maxf(alt_cooldown, switch_timer)
	if camera_controller != null:
		camera_controller.set_zoom(false)
	weapon_changed.emit(weapon_id)
	return true


func next_weapon() -> void:
	var ids := []
	for k in owned.keys():
		ids.append(k)
	ids.sort()
	if ids.is_empty():
		return
	var i := ids.find(current_id)
	select_weapon(ids[(i + 1) % ids.size()])


func prev_weapon() -> void:
	var ids := []
	for k in owned.keys():
		ids.append(k)
	ids.sort()
	if ids.is_empty():
		return
	var i := ids.find(current_id)
	select_weapon(ids[(i - 1 + ids.size()) % ids.size()])


## Advance cooldowns.  Call once per physics frame.
func update(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	alt_cooldown = maxf(0.0, alt_cooldown - dt)
	switch_timer = maxf(0.0, switch_timer - dt)
	# clean dead electro bolts
	var keep: Array = []
	for p in _live_electro:
		if is_instance_valid(p) and p.active:
			keep.append(p)
	_live_electro = keep
	if _active_hook != null and (not is_instance_valid(_active_hook) or not _active_hook.active):
		_active_hook = null


func set_ammo(ammo_key: String, amount: float) -> void:
	ammo[ammo_key] = maxf(0.0, amount)


func add_ammo(ammo_key: String, amount: float) -> void:
	ammo[ammo_key] = maxf(0.0, float(ammo.get(ammo_key, 0.0)) + amount)


func current_def() -> GdlWeaponDef:
	if current_id == "" or db == null:
		return null
	return db.get_def(current_id)


func get_ammo_key(def: GdlWeaponDef) -> String:
	return AMMO_KEYS.get(def.ammo_type, "")


func ammo_text() -> String:
	var def := current_def()
	if def == null:
		return "--"
	if not def.uses_ammo():
		return "\u221e"
	var key := get_ammo_key(def)
	return str(int(ammo.get(key, 0.0)))


## Try to fire.  Returns true when a shot was actually fired.
func try_fire(alt: bool = false) -> bool:
	var def := current_def()
	if def == null or switch_timer > 0.0:
		return false
	var mode := "secondary" if alt else "primary"
	var p := _params(def, alt)
	if p.is_empty():
		if alt and def.id == "blaster":
			if last_weapon_id != "":
				select_weapon(last_weapon_id)
			return false
		return false
	if alt:
		if alt_cooldown > 0.0:
			return false
	else:
		if cooldown > 0.0:
			return false
	var arch := _archetype(def, alt, p)
	# special non-firing modes
	if arch == "zoom":
		if camera_controller != null:
			camera_controller.set_zoom(not camera_controller.zoomed)
		alt_cooldown = 0.25
		return false
	if arch == "last":
		if last_weapon_id != "":
			select_weapon(last_weapon_id)
		return false
	if arch == "hook_release":
		_release_hook()
		alt_cooldown = 0.25
		return false
	if arch == "porto_teleport":
		_porto_teleport()
		alt_cooldown = 0.5
		return false
	# ammo check
	var cost: float = float(p.get("ammo", 0.0))
	if arch == "melee" and cost <= 0.0 and def.id == "shotgun":
		cost = 0.0
	var ammo_key := get_ammo_key(def)
	if not infinite_ammo and cost > 0.0 and ammo_key != "":
		var have: float = float(ammo.get(ammo_key, 0.0))
		if have < cost:
			dry_fire.emit(def.id)
			_fire_cooldown(def, alt, p)
			cooldown = maxf(cooldown, 0.25)
			return false
		ammo[ammo_key] = have - cost
	_fire_cooldown(def, alt, p)
	var origin := get_shot_origin()
	var dir := get_aim_dir()
	var ok := _execute(def, alt, p, arch, origin, dir)
	if ok:
		fired.emit(def.id, alt, origin, dir, def)
		if vfx_muzzle_named.is_valid():
			vfx_muzzle_named.call(def.id, origin + dir * 0.45, dir, def.color)
		elif vfx_muzzle.is_valid():
			vfx_muzzle.call(origin + dir * 0.45, dir, def.color)
		_play_sound(def, alt)
	return ok


func _fire_cooldown(def: GdlWeaponDef, alt: bool, p: Dictionary) -> void:
	var refire: float = float(p.get("refire", def.extra.get("refire", 0.5)))
	if def.id == "machinegun" and not alt:
		refire = float(p.get("sustained_refire", float(def.extra.get("sustained_refire", refire))))
	if alt:
		var ar: float = float(p.get("alt_refire", 0.0))
		if ar > 0.0 and refire <= 0.0:
			refire = ar
		alt_cooldown = refire
	else:
		cooldown = refire


func get_shot_origin() -> Vector3:
	if holder == null:
		return Vector3.ZERO
	if holder.has_method("get_eye_position"):
		return holder.get_eye_position()
	return holder.global_position + Vector3(0.0, 1.5625, 0.0)


func get_aim_dir() -> Vector3:
	if camera_controller != null:
		return camera_controller.get_aim_dir()
	if holder != null:
		return -holder.global_transform.basis.z.normalized()
	return Vector3.FORWARD


## Parameters for a fire mode.  Some Xonotic weapons (MineLayer, Hook) only define
## non-mode ("global") cvars, so fall back to them.
func _params(def: GdlWeaponDef, alt: bool) -> Dictionary:
	var e: Dictionary = def.extra
	var p: Dictionary = def.secondary if alt else def.primary
	if p.is_empty():
		match def.id:
			"machinegun":
				if alt:
					return {}
				return {"damage": e.get("sustained_damage", 6.0), "spread": e.get("sustained_spread", 0.03),
					"force": e.get("sustained_force", 0.05859), "refire": e.get("sustained_refire", 0.0625),
					"ammo": e.get("sustained_ammo", 1.0), "solidpenetration": e.get("solidpenetration", 13.1),
					"spread_add": e.get("spread_add", 0.0075), "spread_max": e.get("spread_max", 0.05),
					"spread_min": e.get("spread_min", 0.005), "first_damage": e.get("first_damage", 14.0),
					"first_spread": e.get("first_spread", 0.03), "first_ammo": e.get("first_ammo", 1.0)}
			"arc":
				if alt:
					return {"damage": e.get("burst_damage", 250.0), "ammo": e.get("burst_ammo", 15.0), "refire": 1.0,
						"range": e.get("beam_range", 46.875), "spread": 0.0, "force": 18.75, "burst": 1}
				return {"damage": e.get("beam_damage", 100.0), "ammo": e.get("beam_ammo", 6.0),
					"refire": e.get("beam_refire", 0.25), "range": e.get("beam_range", 46.875),
					"spread": 0.0, "force": e.get("beam_force", 18.75), "beam": 1}
			"seeker":
				if alt:
					return {"speed": e.get("missile_speed", 21.875), "damage": e.get("missile_damage", 30.0),
						"edgedamage": e.get("missile_edgedamage", 10.0), "radius": e.get("missile_radius", 2.5),
						"force": e.get("missile_force", 4.6875), "lifetime": e.get("missile_lifetime", 15.0),
						"refire": e.get("missile_refire", 0.5), "ammo": e.get("missile_ammo", 2.0),
						"count": e.get("missile_count", 3.0), "spread": 0.0, "homing": 1}
				return {"speed": e.get("flac_speed", 93.75), "damage": e.get("flac_damage", 15.0),
					"edgedamage": e.get("flac_edgedamage", 10.0), "radius": e.get("flac_radius", 3.125),
					"force": e.get("flac_force", 1.5625), "lifetime": e.get("flac_lifetime", 0.1),
					"refire": e.get("flac_refire", 0.1), "ammo": e.get("flac_ammo", 1.0),
					"spread": e.get("flac_spread", 0.4)}
			"blaster":
				return {}
			"shotgun":
				return {}
			"hook":
				if alt:
					return {}
				var hp := e.duplicate()
				hp["speed"] = 62.5
				hp["refire"] = 0.2
				hp["lifetime"] = 5.0
				return hp
		return e
	return p


func _archetype(def: GdlWeaponDef, alt: bool, p: Dictionary) -> String:
	var id := def.id
	if alt:
		if p.has("melee_range") or p.has("melee_damage") or p.has("melee_swing_side"):
			return "melee"
		if id == "blaster":
			return "last"
		if id == "hook":
			return "hook_release"
		if id == "porto":
			return "porto_teleport"
		if id == "vortex":
			return "zoom"
	if id == "tuba":
		return "none"
	if id == "hook":
		return "hook"
	if id == "minelayer":
		return "mine"
	if id == "porto":
		return "porto"
	if p.has("bullets"):
		return "pellets"
	if HITSCAN_WEAPONS.has(id):
		return "hitscan"
	return "projectile"


func _kind_of(id: String) -> int:
	match id:
		"blaster": return GdlDamageInfo.Kind.BLASTER
		"shotgun": return GdlDamageInfo.Kind.SHOTGUN
		"machinegun": return GdlDamageInfo.Kind.MACHINEGUN
		"mortar": return GdlDamageInfo.Kind.MORTAR
		"electro": return GdlDamageInfo.Kind.ELECTRO
		"crylink": return GdlDamageInfo.Kind.CRYLINK
		"vortex": return GdlDamageInfo.Kind.VORTEX
		"hagar": return GdlDamageInfo.Kind.HAGAR
		"devastator": return GdlDamageInfo.Kind.DEVASTATOR
		"arc": return GdlDamageInfo.Kind.ARC
		"hlac": return GdlDamageInfo.Kind.HLAC
		"hook": return GdlDamageInfo.Kind.HOOK
		"fireball": return GdlDamageInfo.Kind.FIREBALL
		"seeker": return GdlDamageInfo.Kind.VORTEX
	return GdlDamageInfo.Kind.GENERIC


func _execute(def: GdlWeaponDef, alt: bool, p: Dictionary, arch: String, origin: Vector3, dir: Vector3) -> bool:
	match arch:
		"hitscan", "pellets":
			var pellets: int = int(p.get("bullets", 1.0)) if arch == "pellets" else 1
			last_hit_result = _fire_hitscan(def, alt, p, origin, dir, pellets)
			return true
		"melee":
			last_hit_result = _fire_melee(def, p, origin, dir)
			return true
		"mine":
			_spawn_projectile(def, alt, p, origin, dir, "mine")
			return true
		"hook":
			var h: GdlProjectile = _spawn_projectile(def, alt, p, origin, dir, "hook")
			_active_hook = h
			return true
		"porto":
			var pr: GdlProjectile = _spawn_projectile(def, alt, p, origin, dir, "porto")
			_active_porto = pr
			return true
		"projectile":
			if def.id == "electro" and not alt and not _live_electro.is_empty():
				return _electro_combo(def, p, origin, dir)
			var n: int = int(p.get("shots", p.get("count", 1.0)))
			if def.id == "electro" and alt:
				n = int(p.get("count", 3.0))
			var rel := "electro" if def.id == "electro" else "projectile"
			for i in range(maxi(1, n)):
				_spawn_projectile(def, alt, p, origin, dir, rel)
			return true
		"zoom":
			pass
	return arch != "none"


# ---------------------------------------------------------------------------
# Hitscan
# ---------------------------------------------------------------------------
func _fire_hitscan(def: GdlWeaponDef, alt: bool, p: Dictionary, origin: Vector3, dir: Vector3, pellets: int) -> Dictionary:
	var space := _space()
	var spread: float = float(p.get("spread", 0.0))
	var damage: float = float(p.get("damage", 0.0))
	if def.id == "machinegun" and not alt and p.has("sustained_damage"):
		damage = float(p.get("sustained_damage", damage))
		spread = float(p.get("sustained_spread", spread))
		damage = lerpf(damage, float(p.get("first_damage", damage)), 0.0)
	if p.has("shots"):
		pellets = int(p.get("shots", 1.0))
	var use_range: float = float(p.get("range", hit_range))
	var force: float = float(p.get("force", 0.0))
	var exclude: Array = []
	if holder is CollisionObject3D:
		exclude.append(holder.get_rid())
	var result := {"hits": 0, "damage": 0.0, "killed": 0, "first_hit": null}
	var half: float = float(p.get("damagefalloff_halflife", 0.0))
	var maxdist: float = float(p.get("damagefalloff_maxdist", 0.0))
	var mindist: float = float(p.get("damagefalloff_mindist", 0.0))
	for i in range(maxi(1, pellets)):
		var d := _apply_spread(dir, spread) if (pellets > 1 or spread > 0.0) else dir
		var hit := GdlPhysics.ray_query(space, origin, origin + d * use_range, GdlPhysics.MASK_SHOOTABLE, exclude)
		if not hit["hit"]:
			continue
		var target := GdlCombatant.of(hit["collider"])
		if target == null or target == combatant:
			if vfx_impact.is_valid():
				vfx_impact.call(hit["position"], hit["normal"], def.color)
			continue
		var dmg := damage
		if half > 0.0:
			var dist: float = hit["distance"]
			if maxdist > 0.0 and dist > maxdist:
				continue
			if dist > mindist:
				dmg *= pow(0.5, (dist - mindist) / half)
		var info := GdlDamageInfo.create(dmg, combatant, _kind_of(def.id), def.id)
		info.hit_position = hit["position"]
		info.knockback = d * force
		var res := target.take_damage(info)
		result["hits"] += 1
		result["damage"] += dmg
		if res["killed"]:
			result["killed"] += 1
		if result["first_hit"] == null:
			result["first_hit"] = hit["position"]
		hit_confirmed.emit(target, dmg, res["killed"], def.id)
		if vfx_impact.is_valid():
			vfx_impact.call(hit["position"], hit["normal"], def.color)
	return result


# ---------------------------------------------------------------------------
# Melee (Shotgun secondary)
# ---------------------------------------------------------------------------
func _fire_melee(def: GdlWeaponDef, p: Dictionary, origin: Vector3, dir: Vector3) -> Dictionary:
	var space := _space()
	var reach: float = float(p.get("melee_range", 3.75))  # converted: 120 u = 3.75 m
	var swing_side: float = deg_to_rad(float(p.get("melee_swing_side", 0.0)))
	var swing_up: float = deg_to_rad(float(p.get("melee_swing_up", 0.0)))
	var traces: int = int(p.get("melee_traces", 10.0))
	var damage: float = float(p.get("damage", 70.0))
	var force: float = float(p.get("force", 200.0))
	var exclude: Array = []
	if holder is CollisionObject3D:
		exclude.append(holder.get_rid())
	var result := {"hits": 0, "damage": 0.0, "killed": 0, "first_hit": null}
	var already: Array = []
	for i in range(maxi(1, traces)):
		var t := float(i) / float(maxi(1, traces - 1))
		var yaw_off: float = lerpf(-swing_side, swing_side, t) * 0.5
		var pitch_off: float = lerpf(swing_up * 0.5, -swing_up * 0.5, t) if swing_up != 0.0 else 0.0
		var d := (dir + dir.cross(Vector3.UP).normalized() * tan(yaw_off) + Vector3.UP * tan(pitch_off)).normalized()
		var hit := GdlPhysics.ray_query(space, origin, origin + d * reach, GdlPhysics.MASK_SHOOTABLE, exclude)
		if not hit["hit"]:
			continue
		var target := GdlCombatant.of(hit["collider"])
		if target == null or target == combatant or target in already:
			continue
		already.append(target)
		var info := GdlDamageInfo.create(damage, combatant, GdlDamageInfo.Kind.MELEE, def.id)
		info.hit_position = hit["position"]
		info.knockback = d * force
		var res := target.take_damage(info)
		result["hits"] += 1
		result["damage"] += damage
		if res["killed"]:
			result["killed"] += 1
		if result["first_hit"] == null:
			result["first_hit"] = hit["position"]
		hit_confirmed.emit(target, damage, res["killed"], def.id)
		if vfx_impact.is_valid():
			vfx_impact.call(hit["position"], hit["normal"], def.color)
	return result


# ---------------------------------------------------------------------------
# Projectiles
# ---------------------------------------------------------------------------
func _spawn_projectile(def: GdlWeaponDef, alt: bool, p: Dictionary, origin: Vector3, dir: Vector3, relation: String) -> GdlProjectile:
	var id := def.id
	var speed: float = float(p.get("speed", 40.0))
	var d := _apply_spread(dir, float(p.get("spread", 0.0)))
	var vel := d * speed
	if p.has("speed_up"):
		vel += Vector3.UP * float(p.get("speed_up", 0.0))
	var kind := _kind_of(id)
	var damage: float = float(p.get("damage", 0.0))
	var edge: float = float(p.get("edgedamage", 0.0))
	var radius: float = float(p.get("radius", 0.0))
	var force: float = float(p.get("force", 0.0))
	var lifetime: float = float(p.get("lifetime", 5.0))
	# projectile relation specifics
	var gravity_factor := 0.0
	var bounce: float = 0.0
	var bounce_stop: float = 0.0
	var stick := false
	var proximity: float = 0.0
	var pull: float = 0.0
	match relation:
		"mine":
			gravity_factor = 1.0
			stick = true
			proximity = float(def.extra.get("proximity_radius", 0.0))
			lifetime = float(def.extra.get("lifetime", 30.0))
			damage = float(def.extra.get("damage", damage))
			edge = float(def.extra.get("edgedamage", edge))
			radius = float(def.extra.get("radius", radius))
			force = float(def.extra.get("force", force))
		"hook":
			lifetime = float(p.get("lifetime", 5.0))
			pull = 55.0
			damage = 0.0
			radius = 0.0
			gravity_factor = 0.0
		"porto":
			gravity_factor = 1.0
			stick = true
			lifetime = float(p.get("lifetime", 10.0))
			damage = float(p.get("damage", 0.0))
			radius = float(p.get("radius", 0.0))
			edge = float(p.get("edgedamage", 0.0))
			force = 0.0
		"electro":
			gravity_factor = 0.35
			bounce = float(p.get("bouncefactor", 0.55))
			bounce_stop = float(p.get("bouncestop", 0.075)) * 25.0
		_:
			match id:
				"mortar":
					gravity_factor = 1.0
					bounce = float(p.get("bouncefactor", def.extra.get("bouncefactor", 0.5)))
					bounce_stop = float(def.extra.get("bouncestop", 0.075)) * 25.0
					if p.has("lifetime_bounce") and float(p.get("lifetime_bounce", 0.0)) > 0.0:
						lifetime = float(p.get("lifetime_bounce", lifetime))
				"crylink":
					gravity_factor = 0.25
					bounce = float(p.get("bouncefactor", def.extra.get("bouncefactor", 0.4)))
					bounce_stop = float(def.extra.get("bouncestop", 0.075)) * 25.0
				"devastator":
					gravity_factor = float(p.get("gravity", 0.0))
				_:
					gravity_factor = 0.0
	var proj: GdlProjectile = GdlProjectile.new()
	proj.name = "Projectile_" + id
	proj.setup({
		"velocity": vel, "gravity_factor": gravity_factor, "damage": damage, "edge_damage": edge,
		"radius": radius, "force": force, "lifetime": lifetime, "bounce": bounce, "bounce_stop": bounce_stop,
		"stick_on_world": stick, "weapon_id": id, "kind": kind, "owner_node": holder,
		"owner_combatant": combatant, "color": def.color, "relation": relation,
		"proximity_radius": proximity, "pull_accel": pull,
		"on_explosion_fx": vfx_explosion if vfx_explosion.is_valid() else Callable(),
		"on_impact_fx": vfx_impact if vfx_impact.is_valid() else Callable(),
		"on_sound": audio_play if audio_play.is_valid() else Callable(),
		"sound_event": _explosion_sound(id),
	})
	proj.self_damage_scale = 0.5 if allow_self_damage else 0.0
	var parent: Node = projectiles_root
	if parent == null and holder != null:
		parent = holder.get_parent()
	if parent == null and is_inside_tree():
		parent = get_tree().current_scene
	if parent == null:
		parent = get_tree().root if is_inside_tree() else null
	if parent != null:
		parent.add_child(proj)
	proj.global_position = origin
	if relation == "electro":
		_live_electro.append(proj)
	projectile_spawned.emit(proj)
	if vfx_trail.is_valid():
		vfx_trail.call(proj, id)
	return proj


func _explosion_sound(id: String) -> String:
	match id:
		"blaster": return "laserimpact"
		"mortar": return "grenade_impact"
		"devastator": return "rocket_det"
		"hagar": return "hagexp1"
		"electro": return "electro_impact"
		"crylink": return "crylink_impact"
		"seeker": return "seekerexp1"
		"minelayer": return "mine_exp"
		"fireball": return "fireball_impact2"
		"porto": return "porto_impact"
	return ""


func _electro_combo(def: GdlWeaponDef, p: Dictionary, _origin: Vector3, _dir: Vector3) -> bool:
	## Xonotic Electro combo: a bouncing bolt is detonated by a follow-up hit.  Here the
	## follow-up primary shot on a live bolt of the same owner detonates every live bolt
	## with the combo radius (g_balance_electro_primary_comboradius) and primary damage.
	var detonated := 0
	var combo_radius: float = float(p.get("comboradius", p.get("radius", 0.0)))
	for bolt in _live_electro:
		if not is_instance_valid(bolt) or not bolt.active:
			continue
		bolt.detonated_by_combo = true
		if combo_radius > 0.0:
			bolt.splash_radius = maxf(bolt.splash_radius, combo_radius)
		if p.has("damage"):
			bolt.damage = maxf(bolt.damage, float(p.get("damage", bolt.damage)))
		if p.has("edgedamage"):
			bolt.edge_damage = maxf(bolt.edge_damage, float(p.get("edgedamage", bolt.edge_damage)))
		if p.has("force"):
			bolt.force = maxf(bolt.force, float(p.get("force", bolt.force)))
		bolt.detonate()
		detonated += 1
	last_hit_result = {"detonated": detonated}
	_live_electro.clear()
	return true


func _release_hook() -> void:
	if _active_hook != null and is_instance_valid(_active_hook):
		_active_hook._finish()
	_active_hook = null


func _porto_teleport() -> void:
	if _active_porto == null or not is_instance_valid(_active_porto) or not _active_porto.stuck:
		return
	if holder == null:
		return
	var dest: Vector3 = _active_porto.global_position + Vector3(0.0, 0.15, 0.0)
	holder.global_position = dest
	teleported.emit(dest)
	_active_porto._finish()
	_active_porto = null


## Rotate `dir` by a random angle inside a cone of `spread_rad` (uniform disc).
func _apply_spread(dir: Vector3, spread_rad: float, fixed_angle: float = -1.0) -> Vector3:
	if spread_rad <= 0.0 and fixed_angle < 0.0:
		return dir
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	var real_up := right.cross(dir).normalized()
	var angle: float = fixed_angle if fixed_angle >= 0.0 else rng.randf() * TAU
	var r: float = spread_rad if fixed_angle >= 0.0 else sqrt(rng.randf()) * spread_rad
	return (dir + right * cos(angle) * r + real_up * sin(angle) * r).normalized()


func _play_sound(def: GdlWeaponDef, alt: bool) -> void:
	if not audio_play.is_valid():
		return
	var snd := ""
	var keys := def.sounds
	for k in keys.keys():
		if (alt and "SECONDARY" in k) or (not alt and "FIRE" in k and "SECONDARY" not in k):
			snd = str(keys[k])
			break
	if snd == "":
		return
	audio_play.call(snd, get_shot_origin(), 0.0)


func _space() -> PhysicsDirectSpaceState3D:
	var node: Node3D = holder
	if node == null:
		return null
	if not node.is_inside_tree():
		return null
	return node.get_world_3d().direct_space_state


func _on_owner_died(_info: GdlDamageInfo) -> void:
	_release_hook()
	cooldown = 1.0
	alt_cooldown = 1.0
