class_name GdlOstAdapter
extends RefCounted
## Adapter: Operation Steel Tide data -> GDL shared systems.
##
## This file is the only bridge between the game package and the library.
## Shared systems never reference Operation Steel Tide; the game package uses
## the shared systems through this adapter:
##   GdlOstAdapter.register_audio(audio)          # second sound library on GdlAudioManager
##   GdlOstAdapter.weapon_db()                    # GdlWeaponDB with the 13 OST platforms ("ost:<id>")
##   GdlOstAdapter.weapon_build("m4a1", {...})    # GdlWeaponBuild (attachments -> stats)
##   GdlOstAdapter.movement_params()              # GdlMoveParams profile for GdlPlayerMovement
##   GdlOstAdapter.apply_armor_model(combatant, "armor_carrier")  # GdlCombatant flat armor
##   GdlOstAdapter.mission_state()                # GdlMissionState
##   GdlOstAdapter.round_match() / round_economy()# GdlRoundMatch / GdlRoundEconomy
##   GdlOstAdapter.progression(cfg)               # GdlProgression wallet
##
## All numbers come from Games/OperationSteelTide/Data/*.json (see Manifest/).

const GAME_ID := "operation_steel_tide"
const LIBRARY_NAME := "operation_steel_tide"
const DATA_DIR := "res://Games/OperationSteelTide/Data/"
const AUDIO_DIR := "res://Games/OperationSteelTide/Assets/audio/"
const MANIFEST_DIR := "res://Games/OperationSteelTide/Manifest/"
const WEAPON_LIBRARY_PREFIX := "ost"


static func _load_json(file_name: String) -> Dictionary:
	var path: String = DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		push_error("GdlOstAdapter: missing " + path)
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GdlOstAdapter: invalid JSON in " + path)
		return {}
	return parsed


static func weapons_data() -> Dictionary:
	return _load_json("weapons.json")


static func progression_data() -> Dictionary:
	return _load_json("progression.json")


static func items_data() -> Dictionary:
	return _load_json("items.json")


static func movement_data() -> Dictionary:
	return _load_json("movement.json")


static func demolition_data() -> Dictionary:
	return _load_json("demolition.json")


static func mission_data() -> Dictionary:
	return _load_json("mission.json")


static func input_actions_data() -> Dictionary:
	return _load_json("input_actions.json")


static func platform_ids() -> PackedStringArray:
	var out := PackedStringArray()
	var data: Dictionary = weapons_data()
	var platforms: Dictionary = data.get("platforms", {})
	for k in platforms.keys():
		out.append(str(k))
	out.sort()
	return out


## Base weapon stats of one platform (before attachments), in OST units.
static func base_stats(platform_id: String) -> Dictionary:
	var data: Dictionary = weapons_data()
	var platforms: Dictionary = data.get("platforms", {})
	var entry = platforms.get(platform_id, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = {
		"damage": float(entry["damage"]),
		"effective_range": float(entry["effective_range"]),
		"recoil": float(entry["recoil"]),
		"handling": float(entry["handling"]),
		"fire_interval": float(entry["fire_interval"]),
		"magazine_size": int(entry["magazine_size"]),
		"sound_radius": float(entry["sound_radius"]),
	}
	return out


## Attachment catalogue: id -> modifier dictionary.
static func attachment_catalog() -> Dictionary:
	var data: Dictionary = weapons_data()
	var src: Dictionary = data.get("attachments", {})
	var out: Dictionary = {}
	for id in src.keys():
		var a: Dictionary = src[id]
		out[str(id)] = {
			"name": str(a.get("name", "")),
			"slot": str(a.get("slot", "")),
			"damage_add": float(a.get("damage_add", 0.0)),
			"range_add": float(a.get("range_add", 0.0)),
			"recoil_multiplier": float(a.get("recoil_multiplier", 1.0)),
			"handling_add": float(a.get("handling_add", 0.0)),
			"fire_interval_multiplier": float(a.get("fire_interval_multiplier", 1.0)),
			"magazine_add": int(a.get("magazine_add", 0)),
			"sound_multiplier": float(a.get("sound_multiplier", 1.0)),
			"visual_scale": float(a.get("visual_scale", 1.0)),
		}
	return out


## Effective stats of a platform with the given attachment ids (slot -> attachment id).
static func weapon_stats(platform_id: String, attachments: Dictionary = {}) -> Dictionary:
	var build: GdlWeaponBuild = weapon_build(platform_id, attachments)
	if build == null:
		return {}
	return build.stats()


## A GdlWeaponBuild for one platform. Returns null for an unknown platform id.
static func weapon_build(platform_id: String, attachments: Dictionary = {}) -> GdlWeaponBuild:
	var base: Dictionary = base_stats(platform_id)
	if base.is_empty():
		return null
	var data: Dictionary = weapons_data()
	var b := GdlWeaponBuild.new()
	b.configure(base, attachment_catalog(), attachments, data.get("stat_clamps", {}))
	return b


## One platform as a GdlWeaponDef so shared weapon code can read it.
## The id is "<library>:<platform>" and primary holds the stats in OST units.
static func weapon_def(platform_id: String, library: String = WEAPON_LIBRARY_PREFIX) -> GdlWeaponDef:
	var data: Dictionary = weapons_data()
	var platforms: Dictionary = data.get("platforms", {})
	var entry = platforms.get(platform_id, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return null
	var def := GdlWeaponDef.new()
	def.id = library + ":" + platform_id
	def.display_name = str(entry.get("name", platform_id))
	def.weapon_class = "tactical_" + str(entry.get("carry_class", "long_gun"))
	def.ammo_type = "OST_" + str(entry.get("caliber", "rifle")).to_upper()
	def.view_model = ""
	def.primary = base_stats(platform_id)
	def.primary["receiver_length"] = float(entry.get("receiver_length", 0.0))
	def.primary["barrel_length"] = float(entry.get("barrel_length", 0.0))
	def.extra = {
		"library": LIBRARY_NAME,
		"local_id": platform_id,
		"carry_class": str(entry.get("carry_class", "long_gun")),
		"caliber": str(entry.get("caliber", "rifle")),
		"automatic": bool(entry.get("automatic", true)),
		"fixed_integrated_scope": bool(entry.get("fixed_integrated_scope", false)),
	}
	return def


## A new GdlWeaponDB holding the OST platforms under the "ost:<id>" namespace.
## The shared Xonotic database (GdlWeaponDB.default_db()) is not touched.
static func weapon_db(library: String = WEAPON_LIBRARY_PREFIX) -> GdlWeaponDB:
	var db := GdlWeaponDB.new()
	db.scale = 1.0
	db.source = {"game": "Operation Steel Tide", "units": "health points / seconds / metres"}
	for id in platform_ids():
		var def: GdlWeaponDef = weapon_def(id, library)
		if def != null:
			db.weapons[def.id] = def
			db.libraries[LIBRARY_NAME] = int(db.libraries.get(LIBRARY_NAME, 0)) + 1
	return db


## Movement parameters for GdlPlayerMovement built from movement.json.
## Walk speed is max_speed, crouch is crouch / walk, gravity and jump are the game values.
static func movement_params() -> GdlMoveParams:
	var data: Dictionary = movement_data()
	var speeds: Dictionary = data.get("speeds_mps", {})
	var p := GdlMoveParams.new()
	p.gravity = float(data.get("gravity", 22.0))
	var walk: float = float(speeds.get("walk", 5.6))
	p.max_speed = walk
	p.crouch_speed_mod = float(speeds.get("crouch", 3.1)) / maxf(0.01, walk)
	p.jump_velocity = float(data.get("jump_velocity", 6.8))
	p.step_height = float(data.get("step_height", 0.28))
	# Low friction/acceleration: the tactical controller accelerates directly to the target speed.
	p.friction = 8.0
	p.stop_speed = 2.0
	p.accelerate = 10.0
	p.air_accelerate = 0.0
	p.air_control = 0.0
	return p


static func equipment_def(equipment_id: String) -> Dictionary:
	var data: Dictionary = items_data()
	var defs: Dictionary = data.get("equipment", {}).get("definitions", {})
	var entry = defs.get(equipment_id, null)
	if typeof(entry) != TYPE_DICTIONARY:
		return {}
	return entry


## Switch a GdlCombatant to the OST armor model for a piece of gear:
## flat protection that scales with durability (GdlCombatant.set_flat_armor).
static func apply_armor_model(combatant: GdlCombatant, equipment_id: String = "armor_carrier") -> bool:
	if combatant == null:
		return false
	var def: Dictionary = equipment_def(equipment_id)
	if def.is_empty():
		return false
	var model: Dictionary = items_data().get("armor_model", {})
	var meter_max: float = float(model.get("armor_meter_max", 100.0))
	combatant.set_flat_armor(
		float(def.get("protection", 0.0)),
		float(def.get("max_durability", 0.0)),
		float(model.get("durability_min_factor", 0.55)),
		float(model.get("durability_loss_per_damage", 0.58)))
	combatant.max_armor = meter_max
	combatant.start_armor = meter_max if combatant.armor_max_durability > 0.0 else 0.0
	combatant.reset()
	return true


## Backpack slot capacity for a set of gear ids (base + backpack capacity bonus).
static func backpack_capacity(base_slots: int, backpack_id: String) -> int:
	var def: Dictionary = equipment_def(backpack_id)
	return maxi(0, base_slots) + maxi(0, int(def.get("capacity_bonus", 0)))


static func loot_grade_index(grade_id: String) -> int:
	for g in items_data().get("loot_grades", []):
		if str(g.get("id", "")) == grade_id:
			return int(g.get("index", 0))
	return 0


## Ammo price rule (DeploymentCatalog.AmmoPrice): base by grade * quantity / 90 * caliber
## multiplier, rounded to nearest 50 (away from zero), minimum 50.
## Common grade bills only the quantity above the offer's included common ammo.
static func ammo_price(grade_id: String, caliber: String, quantity: int, included_common_ammo: int = 0) -> int:
	var pricing: Dictionary = progression_data().get("ammo_pricing", {})
	var base_by_grade: Dictionary = pricing.get("base_by_grade", {})
	var base: float = float(base_by_grade.get(grade_id, 450))
	var billable: int = quantity
	if grade_id == "common" and bool(pricing.get("common_ammo_included_per_weapon", true)):
		billable = maxi(0, quantity - included_common_ammo)
	if billable <= 0:
		return 0
	var mult: float = float(pricing.get("caliber_multiplier", {}).get(caliber, 1.0))
	var raw: float = base * float(billable) / float(pricing.get("reference_quantity", 90.0)) * mult
	var step: float = float(pricing.get("rounding", 50))
	var rounded: int = int(round(raw / step) * step)
	return maxi(int(pricing.get("minimum", 50)), rounded)


static func armor_plate_repair_fraction(grade_id: String) -> float:
	var table: Dictionary = items_data().get("armor_plate_repair_fraction", {})
	return float(table.get(grade_id, 0.26))


## A GdlMissionState configured with the game's offline objectives and defaults.
static func mission_state(opts: Dictionary = {}) -> GdlMissionState:
	var data: Dictionary = mission_data()
	var defaults: Dictionary = data.get("defaults", {})
	var merged: Dictionary = {
		"spawn_protection_seconds": float(defaults.get("spawn_protection_seconds", 12.0)),
	}
	for k in opts.keys():
		merged[k] = opts[k]
	var state := GdlMissionState.new()
	state.configure(data.get("offline_objectives", []), merged)
	return state


static func round_match() -> GdlRoundMatch:
	var m := GdlRoundMatch.new()
	m.configure(demolition_data().get("match", {}))
	return m


static func round_economy() -> GdlRoundEconomy:
	var e := GdlRoundEconomy.new()
	e.configure(demolition_data().get("economy", {}))
	return e


## A GdlProgression configured with the OST wallet and reputation curve.
## Pass a save path to load an existing profile.
static func progression(save_path: String = "") -> GdlProgression:
	var data: Dictionary = progression_data()
	var cfg: Dictionary = {
		"starting_credits": int(data.get("profile", {}).get("starting_credits", 18000)),
		"max_level": int(data.get("reputation", {}).get("max_level", 12)),
		"curve_factor": int(data.get("reputation", {}).get("curve", {}).get("factor", 4000)),
		"curve_exponent": int(data.get("reputation", {}).get("curve", {}).get("exponent", 2)),
	}
	if save_path.is_empty():
		var p := GdlProgression.new()
		p.configure(cfg)
		return p
	return GdlProgression.load_from(save_path, cfg)


## Register the OST sound library (copied CC0/MIT audio, see Documentation/ASSET_ATTRIBUTION.md)
## on an audio manager. The manager's active library is not changed.
static func register_audio(audio: GdlAudioManager) -> int:
	if audio == null:
		return 0
	return audio.register_library(LIBRARY_NAME, [AUDIO_DIR], true)


## Read the packaged asset manifest (copied assets + excluded upstream assets).
static func asset_manifest() -> Dictionary:
	var path: String = MANIFEST_DIR + "asset_manifest.json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## Read the system manifest of the game package.
static func system_manifest() -> Dictionary:
	var path: String = MANIFEST_DIR + "operation_steel_tide_manifest.json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}
