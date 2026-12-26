class_name GdlProgression
extends RefCounted
## Generic extraction-progression profile shared by extraction-style games.
##
## Holds the long-term player wallet: credits, lifetime extracted value,
## successful extractions, deployment count and reputation points. The level
## curve is data: points(level) = factor * (level - 1) ^ exponent
## (for example factor 4000, exponent 2, max level 12).
##
##   var p := GdlProgression.new()
##   p.configure({"starting_credits": 18000, "max_level": 12, "curve_factor": 4000, "curve_exponent": 2})
##   p.spend(4200)                 # deployment purchase
##   p.credit_extraction(1300)     # bank the extracted loot value
##   p.level()                     # reputation level for the earned points
##   p.save("user://profile.json") # atomic: write .tmp then rename
##
## Game-specific offer catalogues (what a weapon or armor kit costs) are NOT
## part of this class; keep them in the game's own data.

signal changed

var starting_credits: int = 0
var max_level: int = 1
var curve_factor: int = 1
var curve_exponent: int = 1

var credits: int = 0
var lifetime_extracted_value: int = 0
var successful_extractions: int = 0
var deployment_count: int = 0
var reputation_points: int = 0
## Free-form game fields kept in the save file (for example last chosen loadout).
var extras: Dictionary = {}


func configure(cfg: Dictionary) -> void:
	starting_credits = maxi(0, int(cfg.get("starting_credits", 0)))
	max_level = maxi(1, int(cfg.get("max_level", 1)))
	curve_factor = maxi(1, int(cfg.get("curve_factor", 1)))
	curve_exponent = maxi(1, int(cfg.get("curve_exponent", 1)))
	reset()


func reset() -> void:
	credits = starting_credits
	lifetime_extracted_value = 0
	successful_extractions = 0
	deployment_count = 0
	reputation_points = 0
	extras = {}
	changed.emit()


## Reputation points needed for a level (level 1 costs 0).
func points_for_level(level: int) -> int:
	var step: int = maxi(0, level - 1)
	return curve_factor * step * step


## Reputation level earned by a number of points, clamped to [1, max_level].
func level_for_points(points: int) -> int:
	var level: int = 1
	while level < max_level and points >= points_for_level(level + 1):
		level += 1
	return level


func level() -> int:
	return level_for_points(reputation_points)


func can_afford(cost: int) -> bool:
	return cost >= 0 and credits >= cost


## Pay a deployment or shop cost. Returns false (no change) when credits are too low.
func spend(cost: int) -> bool:
	if cost < 0 or credits < cost:
		return false
	credits -= cost
	deployment_count += 1
	changed.emit()
	return true


## Bank the value brought back from a successful run. Returns the credited amount.
func credit_extraction(extracted_value: int) -> int:
	var value: int = maxi(0, extracted_value)
	if value == 0:
		return 0
	credits += value
	lifetime_extracted_value += value
	reputation_points += value
	successful_extractions += 1
	changed.emit()
	return value


func to_dict() -> Dictionary:
	return {
		"version": 1,
		"credits": maxi(0, credits),
		"lifetime_extracted_value": maxi(0, lifetime_extracted_value),
		"successful_extractions": maxi(0, successful_extractions),
		"deployment_count": maxi(0, deployment_count),
		"reputation_points": maxi(0, reputation_points),
		"extras": extras.duplicate(true),
	}


## Restore profile values (clamped like a loaded save). The curve is not changed.
func from_dict(d: Dictionary) -> void:
	credits = maxi(0, int(d.get("credits", starting_credits)))
	lifetime_extracted_value = maxi(0, int(d.get("lifetime_extracted_value", 0)))
	successful_extractions = maxi(0, int(d.get("successful_extractions", 0)))
	deployment_count = maxi(0, int(d.get("deployment_count", 0)))
	reputation_points = maxi(0, int(d.get("reputation_points", 0)))
	var e = d.get("extras", {})
	extras = e.duplicate(true) if typeof(e) == TYPE_DICTIONARY else {}
	changed.emit()


## Atomic save: write "<path>.tmp" then rename it over the target file.
func save(path: String) -> bool:
	if path.is_empty():
		return false
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "  "))
	f.close()
	var from_abs: String = ProjectSettings.globalize_path(tmp)
	var to_abs: String = ProjectSettings.globalize_path(path)
	var err: int = DirAccess.rename_absolute(from_abs, to_abs)
	if err != OK:
		DirAccess.remove_absolute(from_abs)
		return false
	return true


## Load a profile saved by save(). Returns a fresh profile (with cfg applied) when the file is missing or invalid.
static func load_from(path: String, cfg: Dictionary = {}) -> GdlProgression:
	var p := GdlProgression.new()
	if not cfg.is_empty():
		p.configure(cfg)
	if path.is_empty() or not FileAccess.file_exists(path):
		return p
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return p
	p.from_dict(parsed)
	return p
