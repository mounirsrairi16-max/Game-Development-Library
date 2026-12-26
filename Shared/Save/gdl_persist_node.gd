class_name GdlPersistNode
extends Node
## Base node for world objects that take part in saving.
##
## Put it (or a subclass) in a scene; it joins the group "gdl_persist" and its
## data is captured by GdlSaveManager.capture_persist(root) and restored by
## GdlSaveManager.restore_persist(root, data). Override _capture_state() and
## _restore_state() for custom state.

@export var persist_data: Dictionary = {}


func _enter_tree() -> void:
	if not is_in_group(GdlSaveManager.PERSIST_GROUP):
		add_to_group(GdlSaveManager.PERSIST_GROUP, true)


## Called by GdlSaveManager. Returns a JSON-safe dictionary.
func gdl_save_state() -> Dictionary:
	return _capture_state()


## Called by GdlSaveManager with the dictionary stored at save time.
func gdl_load_state(data: Dictionary) -> void:
	_restore_state(data)


func _capture_state() -> Dictionary:
	return persist_data.duplicate(true)


func _restore_state(data: Dictionary) -> void:
	persist_data = data.duplicate(true)
