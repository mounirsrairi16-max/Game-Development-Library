class_name GdlWeaponBuild
extends RefCounted
## Weapon platform + attachments -> effective stats. Data driven and game neutral.
##
## A build holds one platform's base stats, one attachment id per slot and the
## attachment catalogue. stats() applies the modifiers in the same order as the
## tactical extraction games: additive damage/range/magazine, multiplicative
## recoil / fire interval / sound radius, additive handling, then clamps.
##
##   var b := GdlWeaponBuild.new()
##   b.configure(base_stats, attachment_catalog, {"Optic": "optic_scope", "Muzzle": "muzzle_suppressor"})
##   var s := b.stats()        # damage, effective_range, recoil, handling, fire_interval, magazine_size, sound_radius
##
## Modifier keys per attachment (all optional):
##   damage_add, range_add, recoil_multiplier, handling_add,
##   fire_interval_multiplier, magazine_add, sound_multiplier, visual_scale
## Clamp keys (opts): min_damage, min_range, min_recoil, handling_min,
##   handling_max, min_fire_interval, min_magazine, min_sound_radius.

const STAT_KEYS := ["damage", "effective_range", "recoil", "handling", "fire_interval", "magazine_size", "sound_radius"]
const DEFAULT_CLAMPS := {
	"min_damage": 8.0,
	"min_range": 25.0,
	"min_recoil": 0.45,
	"handling_min": 0.35,
	"handling_max": 1.25,
	"min_fire_interval": 0.065,
	"min_magazine": 1,
	"min_sound_radius": 12.0,
}

var base: Dictionary = {}
var catalog: Dictionary = {}      # attachment id -> modifier dictionary
var attachments: Dictionary = {}  # slot name -> attachment id
var clamps: Dictionary = DEFAULT_CLAMPS.duplicate()


func configure(base_stats: Dictionary, attachment_catalog: Dictionary, p_attachments: Dictionary = {}, p_clamps: Dictionary = {}) -> void:
	base = base_stats.duplicate(true)
	catalog = attachment_catalog.duplicate(true)
	attachments = {}
	clamps = DEFAULT_CLAMPS.duplicate()
	for k in p_clamps.keys():
		clamps[k] = p_clamps[k]
	for slot in p_attachments.keys():
		var id: String = str(p_attachments[slot])
		if catalog.has(id):
			attachments[str(slot)] = id


## Install (or replace) the attachment for one slot. Returns false for an unknown id.
func equip(slot: String, attachment_id: String) -> bool:
	if not catalog.has(attachment_id):
		return false
	attachments[slot] = attachment_id
	return true


func unequip(slot: String) -> bool:
	if not attachments.has(slot):
		return false
	attachments.erase(slot)
	return true


func equipped_ids() -> Array:
	var out: Array = attachments.values()
	out.sort()
	return out


## Effective stats after all installed attachments. Returns {} without a base.
func stats() -> Dictionary:
	if base.is_empty():
		return {}
	var damage: float = float(base.get("damage", 0.0))
	var range_m: float = float(base.get("effective_range", 0.0))
	var recoil: float = float(base.get("recoil", 1.0))
	var handling: float = float(base.get("handling", 1.0))
	var interval: float = float(base.get("fire_interval", 0.0))
	var magazine: float = float(base.get("magazine_size", 0.0))
	var sound: float = float(base.get("sound_radius", 0.0))
	for id in attachments.values():
		var m: Dictionary = catalog[id]
		damage += float(m.get("damage_add", 0.0))
		range_m += float(m.get("range_add", 0.0))
		recoil *= float(m.get("recoil_multiplier", 1.0))
		handling += float(m.get("handling_add", 0.0))
		interval *= float(m.get("fire_interval_multiplier", 1.0))
		magazine += float(m.get("magazine_add", 0.0))
		sound *= float(m.get("sound_multiplier", 1.0))
	return {
		"damage": maxf(float(clamps["min_damage"]), damage),
		"effective_range": maxf(float(clamps["min_range"]), range_m),
		"recoil": maxf(float(clamps["min_recoil"]), recoil),
		"handling": clampf(handling, float(clamps["handling_min"]), float(clamps["handling_max"])),
		"fire_interval": maxf(float(clamps["min_fire_interval"]), interval),
		"magazine_size": maxi(int(clamps["min_magazine"]), int(round(magazine))),
		"sound_radius": maxf(float(clamps["min_sound_radius"]), sound),
	}


## Product of the visual_scale of all installed attachments (model presentation scale).
func visual_scale() -> float:
	var scale: float = 1.0
	for id in attachments.values():
		scale *= float(catalog[id].get("visual_scale", 1.0))
	return scale
