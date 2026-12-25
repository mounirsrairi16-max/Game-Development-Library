class_name GdlWeaponDef
extends Resource
## Data of one Xonotic weapon, loaded from data/weapons.json.
##
## `primary` / `secondary` hold the converted values in meters/seconds
## (see data/weapons.json -> units).  `raw` keeps the original Xonotic cvars
## (Quake units), and `extra` the non-mode ("global") values such as pickup_ammo,
## switchdelay_raise, weaponstart.

var id: String = ""
var display_name: String = ""
var weapon_class: String = ""
var spawnfunc: String = ""
var impulse: int = -1
var ammo_type: String = ""
var ammo_resource: String = ""
var color: Color = Color.WHITE
var mdl: String = ""
var view_model_source: String = ""
## Path of the converted view model (3D Models & Assets/xonotic/models/weapon_<id>.glb), if present.
var view_model: String = ""
var crosshair: String = ""
var crosshair_size: float = 1.0
var sounds: Dictionary = {}
var models: Dictionary = {}
var spawnflags: PackedStringArray = PackedStringArray()
var primary: Dictionary = {}
var secondary: Dictionary = {}
var extra: Dictionary = {}
var raw: Dictionary = {}


static func from_dict(weapon_id: String, d: Dictionary, model_dir: String = "res://3D Models & Assets/xonotic/models/") -> GdlWeaponDef:
	var w := GdlWeaponDef.new()
	w.id = weapon_id
	w.display_name = str(d.get("name", weapon_id))
	w.weapon_class = str(d.get("class", ""))
	w.spawnfunc = str(d.get("spawnfunc", ""))
	w.impulse = int(d.get("impulse", -1))
	w.ammo_type = str(d.get("ammo_type", "RES_NONE"))
	w.mdl = str(d.get("mdl", ""))
	w.view_model_source = str(d.get("view_model_source", ""))
	w.view_model = model_dir + "weapon_%s.glb" % weapon_id
	w.crosshair = str(d.get("crosshair", ""))
	w.crosshair_size = float(d.get("crosshair_size", 1.0))
	w.sounds = d.get("sounds", {})
	w.models = d.get("models", {})
	var flags: Array = d.get("spawnflags", [])
	w.spawnflags = PackedStringArray(flags)
	var col: Array = d.get("color", [1, 1, 1])
	if col.size() >= 3:
		w.color = Color(float(col[0]), float(col[1]), float(col[2]))
	w.primary = d.get("primary", {})
	w.secondary = d.get("secondary", {})
	w.extra = d.get("global", {})
	w.raw = d.get("raw", {})
	return w


func has_secondary() -> bool:
	## Xonotic marks weapons with a working secondary fire through
	## "g_balance_<wep>_secondary 1" or the presence of secondary_* cvars.
	if not secondary.is_empty():
		return true
	return int(float(extra.get("secondary", 0))) == 1


func has_flag(flag: String) -> bool:
	return spawnflags.has(flag)


func uses_ammo() -> bool:
	return ammo_type != "RES_NONE" and ammo_type != "RES_FUEL" and ammo_type != ""
