class_name GdlWeaponDB
extends RefCounted
## Loads data/weapons.json (extracted from Xonotic's bal-wep-xonotic.cfg and
## qcsrc/common/weapons/weapon/*.qh) and exposes GdlWeaponDef objects.

const DEFAULT_PATH := "res://data/weapons.json"

var weapons: Dictionary = {}        # id -> GdlWeaponDef
var player_balance: Dictionary = {} # raw balance-xonotic.cfg values (g_balance_*)
var player_physics_raw: Dictionary = {}
var player_physics: Dictionary = {} # converted to meters
var source: Dictionary = {}
var scale: float = 0.03125

static var _instance: GdlWeaponDB = null


static func default_db() -> GdlWeaponDB:
	if _instance == null:
		_instance = load_from(DEFAULT_PATH)
	return _instance


static func load_from(path: String) -> GdlWeaponDB:
	var db := GdlWeaponDB.new()
	if not FileAccess.file_exists(path):
		push_error("GdlWeaponDB: missing " + path)
		return db
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GdlWeaponDB: invalid JSON in " + path)
		return db
	db.source = parsed.get("source", {})
	db.scale = float(parsed.get("scale", 0.03125))
	db.player_balance = parsed.get("player_balance_raw", {})
	db.player_physics_raw = parsed.get("player_physics_raw", {})
	db.player_physics = parsed.get("player_physics", {})
	var w: Dictionary = parsed.get("weapons", {})
	for k in w.keys():
		db.weapons[k] = GdlWeaponDef.from_dict(k, w[k])
	return db


func get_def(weapon_id: String) -> GdlWeaponDef:
	return weapons.get(weapon_id, null)


func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in weapons.keys():
		out.append(k)
	out.sort()
	return out
