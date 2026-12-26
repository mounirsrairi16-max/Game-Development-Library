class_name GdlSaveManager
extends Node
## Named save slots with metadata, thumbnail and optional scene persistence.
##
## New shared system inspired by Cogito's CogitoSceneManager save slots, but
## game-neutral: saves are JSON files in a folder, one folder per slot:
##   <save_dir>slots/<slot>/state.json   - the game state dictionary
##   <save_dir>slots/<slot>/meta.json    - slot name, time, scene, extra info
##   <save_dir>slots/<slot>/thumbnail.png - optional small screenshot
##   <save_dir>index.cfg                 - slot order and last used slot
##
## Persistence of world objects: nodes in group "gdl_persist" with
## gdl_save_state() / gdl_load_state(data) (see GdlPersistNode) are captured and
## restored by capture_persist(root) / restore_persist(root, data).

signal slot_saved(slot: String)
signal slot_loaded(slot: String, data: Dictionary)
signal slot_deleted(slot: String)

const SCHEMA := "gdl.save/1"
const META_SCHEMA := "gdl.save_meta/1"
const DEFAULT_DIR := "user://gdl_saves/"
const PERSIST_GROUP := "gdl_persist"
const THUMBNAIL_SIZE := Vector2i(320, 180)
const INDEX_SECTION := "slots"

var save_dir: String
var default_slot_count: int = 5


func _init(dir: String = DEFAULT_DIR) -> void:
	save_dir = dir if dir.ends_with("/") else dir + "/"


# ---------------------------------------------------------------- file layout
func slots_root() -> String:
	return save_dir + "slots/"


func slot_dir(slot: String) -> String:
	return slots_root() + slot + "/"


func state_path(slot: String) -> String:
	return slot_dir(slot) + "state.json"


func meta_path(slot: String) -> String:
	return slot_dir(slot) + "meta.json"


func thumbnail_path(slot: String) -> String:
	return slot_dir(slot) + "thumbnail.png"


func index_path() -> String:
	return save_dir + "index.cfg"


## A slot name must not be empty and must not contain path separators.
static func is_valid_slot(slot: String) -> bool:
	if slot.is_empty() or slot.length() > 64:
		return false
	if slot.contains("/") or slot.contains("\\") or slot.contains("..") or slot.contains(":"):
		return false
	return slot.is_valid_filename()


# ---------------------------------------------------------------- save / load
## Saves a state dictionary into a slot. thumbnail is optional (an Image).
## extra_meta adds custom keys to the slot metadata (for example playtime).
func save_slot(slot: String, state: Dictionary, thumbnail: Image = null, extra_meta: Dictionary = {}) -> bool:
	if not is_valid_slot(slot):
		push_error("GdlSaveManager: invalid slot name '%s'" % slot)
		return false
	if not _ensure_dir(slot_dir(slot)):
		return false
	var now: int = int(Time.get_unix_time_from_system())
	var meta: Dictionary = {
		"schema": META_SCHEMA,
		"slot": slot,
		"saved_at": now,
		"saved_at_text": Time.get_datetime_string_from_system(false, true),
		"scene": str(state.get("scene", "")),
		"has_thumbnail": false,
	}
	for key in extra_meta:
		meta[key] = extra_meta[key]
	var payload: Dictionary = state.duplicate(true)
	payload["schema"] = SCHEMA
	payload["slot"] = slot
	payload["saved_at"] = now

	if thumbnail != null and not thumbnail.is_empty():
		var thumb: Image = thumbnail
		if thumb.get_size() != THUMBNAIL_SIZE:
			thumb = thumb.duplicate()
			thumb.resize(THUMBNAIL_SIZE.x, THUMBNAIL_SIZE.y, Image.INTERPOLATE_LANCZOS)
		if thumb.save_png(thumbnail_path(slot)) == OK:
			meta["has_thumbnail"] = true
	else:
		_remove_file(thumbnail_path(slot))

	if not _write_text_atomic(state_path(slot), JSON.stringify(payload, "\t")):
		return false
	if not _write_text_atomic(meta_path(slot), JSON.stringify(meta, "\t")):
		return false
	_remember_slot(slot)
	slot_saved.emit(slot)
	return true


## Loads the state of a slot. Returns {} if the slot is missing or unreadable.
func load_slot(slot: String) -> Dictionary:
	if not is_valid_slot(slot):
		return {}
	var path: String = state_path(slot)
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("GdlSaveManager: slot '%s' is corrupt" % slot)
		return {}
	var data: Dictionary = parsed
	if str(data.get("schema", "")) != SCHEMA:
		push_warning("GdlSaveManager: slot '%s' has an unknown schema" % slot)
		return {}
	slot_loaded.emit(slot, data)
	return data


func has_slot(slot: String) -> bool:
	return is_valid_slot(slot) and FileAccess.file_exists(state_path(slot))


## Metadata of a slot ({} when the slot is empty).
func slot_meta(slot: String) -> Dictionary:
	if not has_slot(slot):
		return {}
	var path: String = meta_path(slot)
	if not FileAccess.file_exists(path):
		return {"schema": META_SCHEMA, "slot": slot, "saved_at": 0, "saved_at_text": "", "scene": "", "has_thumbnail": false}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


## Thumbnail image of a slot, or null if the slot has no thumbnail.
func slot_thumbnail(slot: String) -> Image:
	var path: String = thumbnail_path(slot)
	if not has_slot(slot) or not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return image


## Deletes one slot (state, metadata and thumbnail). Returns true if it existed.
func delete_slot(slot: String) -> bool:
	if not is_valid_slot(slot):
		return false
	var dir: String = slot_dir(slot)
	if not DirAccess.dir_exists_absolute(dir):
		return false
	_remove_recursive(dir)
	_forget_slot(slot)
	slot_deleted.emit(slot)
	return true


## Deletes every slot and the index.
func delete_all_slots() -> void:
	for slot in list_slots():
		delete_slot(slot)
	_remove_file(index_path())


## Slot names in save order (oldest first). Slots found on disk but missing from
## the index are added at the end.
func list_slots() -> Array[String]:
	var result: Array[String] = []
	var index: Dictionary = _load_index()
	for slot in index.get("order", []):
		var name: String = str(slot)
		if has_slot(name) and not result.has(name):
			result.append(name)
	var dir := DirAccess.open(slots_root())
	if dir != null:
		var found: Array[String] = []
		for name in dir.get_directories():
			if has_slot(name) and not result.has(name):
				found.append(name)
		found.sort()
		result.append_array(found)
	return result


func last_slot() -> String:
	var index: Dictionary = _load_index()
	var slot: String = str(index.get("last", ""))
	if slot != "" and has_slot(slot):
		return slot
	var slots: Array[String] = list_slots()
	return slots.back() if not slots.is_empty() else ""


func has_any_slot() -> bool:
	return not list_slots().is_empty()


## Names of the slots from "1" to default_slot_count that are still free.
func free_slots() -> Array[String]:
	var result: Array[String] = []
	for i in range(1, default_slot_count + 1):
		var name: String = str(i)
		if not has_slot(name):
			result.append(name)
	return result


## First free numeric slot, or "" if all are used.
func first_free_slot() -> String:
	var free: Array[String] = free_slots()
	return free[0] if not free.is_empty() else ""


# ---------------------------------------------------------------- persistence
## Captures every node of the group "gdl_persist" under root that has
## gdl_save_state(). Keys are paths relative to root.
func capture_persist(root: Node) -> Dictionary:
	var out: Dictionary = {}
	if root == null or not root.is_inside_tree():
		return out
	for node in root.get_tree().get_nodes_in_group(PERSIST_GROUP):
		if not root.is_ancestor_of(node):
			continue
		if not node.has_method("gdl_save_state"):
			continue
		var key: String = str(root.get_path_to(node))
		out[key] = {"data": node.gdl_save_state(), "scene": node.scene_file_path}
	return out


## Restores a dictionary made by capture_persist(). Missing nodes are re-created
## when their entry has a valid scene path and its parent exists.
## Returns the number of restored nodes.
func restore_persist(root: Node, persist: Dictionary) -> int:
	var applied: int = 0
	if root == null or not root.is_inside_tree():
		return applied
	for key in persist:
		var entry: Dictionary = persist[key]
		var node_path := NodePath(str(key))
		var node: Node = root.get_node_or_null(node_path)
		if node == null:
			var scene_path: String = str(entry.get("scene", ""))
			if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
				continue
			var base_dir: String = str(key).get_base_dir()
			var parent: Node = root if (base_dir.is_empty() or base_dir == ".") else root.get_node_or_null(NodePath(base_dir))
			if parent == null:
				continue
			var packed: PackedScene = load(scene_path) as PackedScene
			if packed == null:
				continue
			var instance: Node = packed.instantiate()
			instance.name = str(key).get_file()
			parent.add_child(instance)
			node = instance
		if node != null and node.has_method("gdl_load_state"):
			node.gdl_load_state(entry.get("data", {}))
			applied += 1
	return applied


# ---------------------------------------------------------------- internals
func _load_index() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(index_path()) != OK:
		return {"order": [], "last": ""}
	var order: Array = []
	for slot in cfg.get_value(INDEX_SECTION, "order", []):
		order.append(str(slot))
	return {"order": order, "last": str(cfg.get_value(INDEX_SECTION, "last", ""))}


func _save_index(index: Dictionary) -> void:
	if not _ensure_dir(save_dir):
		return
	var cfg := ConfigFile.new()
	cfg.set_value(INDEX_SECTION, "order", index.get("order", []))
	cfg.set_value(INDEX_SECTION, "last", str(index.get("last", "")))
	cfg.save(index_path())


func _remember_slot(slot: String) -> void:
	var index: Dictionary = _load_index()
	var order: Array = index["order"]
	order.erase(slot)
	order.append(slot)
	index["order"] = order
	index["last"] = slot
	_save_index(index)


func _forget_slot(slot: String) -> void:
	var index: Dictionary = _load_index()
	var order: Array = index["order"]
	order.erase(slot)
	index["order"] = order
	var last: String = str(index.get("last", ""))
	if last == slot or not has_slot(last):
		index["last"] = ""
		for candidate in order:
			if has_slot(str(candidate)):
				index["last"] = str(candidate)
	_save_index(index)


func _ensure_dir(path: String) -> bool:
	if DirAccess.dir_exists_absolute(path):
		return true
	var err: int = DirAccess.make_dir_recursive_absolute(path)
	if err != OK and not DirAccess.dir_exists_absolute(path):
		push_error("GdlSaveManager: cannot create folder '%s'" % path)
		return false
	return true


func _write_text_atomic(path: String, text: String) -> bool:
	var tmp: String = path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_error("GdlSaveManager: cannot write '%s'" % tmp)
		return false
	file.store_string(text)
	file.close()
	if DirAccess.rename_absolute(tmp, path) != OK:
		_remove_file(tmp)
		push_error("GdlSaveManager: cannot move '%s' to '%s'" % [tmp, path])
		return false
	return true


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _remove_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir != null:
		for name in dir.get_files():
			dir.remove(name)
		for name in dir.get_directories():
			_remove_recursive(path.path_join(name))
	DirAccess.remove_absolute(path)
