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
## Extra weapon libraries added with add_library(): library name -> number of weapons.
var libraries: Dictionary = {}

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


## Load a second weapon file in the same format as data/weapons.json (another game,
## an expansion or a test set) into this database.  Every id is namespaced as
## "<library>:<id>" so it cannot collide with the Xonotic ids.  Existing entries
## are never changed.  Returns the number of weapons added.
func add_library(library: String, path: String) -> int:
	if library.is_empty() or library == "xonotic":
		push_error("GdlWeaponDB.add_library: use a new library name")
		return 0
	if not FileAccess.file_exists(path):
		push_error("GdlWeaponDB.add_library: missing " + path)
		return 0
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GdlWeaponDB.add_library: invalid JSON in " + path)
		return 0
	var w: Dictionary = parsed.get("weapons", {})
	var added: int = 0
	for k in w.keys():
		var entry = w[k]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var def := GdlWeaponDef.from_dict(str(k), entry)
		def.id = library + ":" + str(k)
		def.extra["library"] = library
		def.extra["local_id"] = str(k)
		weapons[def.id] = def
		added += 1
	libraries[library] = int(libraries.get(library, 0)) + added
	return added


func get_def(weapon_id: String) -> GdlWeaponDef:
	return weapons.get(weapon_id, null)


func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in weapons.keys():
		out.append(k)
	out.sort()
	return out
