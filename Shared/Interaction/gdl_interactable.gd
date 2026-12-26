class_name GdlInteractable
extends Node3D
## Base class for objects the player can use with GdlInteractor (doors,
## switches, elevators, pickups, containers).
##
## New shared system inspired by Cogito's interactable objects, written for GDL
## without its component scripts. Put the node (or a subclass) in the scene with
## collision under it; it joins the groups "gdl_interactable" and "gdl_persist".
## GdlInteractor finds it by a ray from the camera and calls gdl_get_prompt()
## and gdl_interact(interactor).
##
## Subclasses override _get_prompt(), _interact(), _capture_state() and
## _restore_state() (the state is saved with the world by GdlSaveManager).

signal interacted(interactor: Node)
signal prompt_changed(text: String)

@export var enabled: bool = true
## Interaction cooldown in seconds (0 = every use is accepted).
@export var use_cooldown: float = 0.0
## Optional custom prompt ("" = text from the subclass).
@export var prompt_override: String = ""

var last_feedback: String = ""
var _cooldown_left: float = 0.0
var use_count: int = 0


func _enter_tree() -> void:
	if not is_in_group("gdl_interactable"):
		add_to_group("gdl_interactable", true)
	if not is_in_group(GdlSaveManager.PERSIST_GROUP):
		add_to_group(GdlSaveManager.PERSIST_GROUP, true)


func _physics_process(dt: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(0.0, _cooldown_left - dt)
	_tick(dt)


## Prompt shown in the HUD while the player looks at this object.
func gdl_get_prompt() -> String:
	if not prompt_override.is_empty():
		return prompt_override
	return _get_prompt()


func can_interact() -> bool:
	return enabled and _cooldown_left <= 0.0


## Called by GdlInteractor. Returns true if the use was accepted.
func gdl_interact(interactor: Node) -> bool:
	if not can_interact():
		return false
	var accepted: bool = _interact(interactor)
	if accepted:
		use_count += 1
		if use_cooldown > 0.0:
			_cooldown_left = use_cooldown
		interacted.emit(interactor)
	return accepted


func notify_prompt() -> void:
	prompt_changed.emit(gdl_get_prompt())


# ------------------------------------------------------------ overrides
func _get_prompt() -> String:
	return "Use"


func _interact(_interactor: Node) -> bool:
	return false


func _tick(_dt: float) -> void:
	pass


## For GdlSaveManager.capture_persist / restore_persist.
func gdl_save_state() -> Dictionary:
	return _capture_state()


func gdl_load_state(data: Dictionary) -> void:
	_restore_state(data)


func _capture_state() -> Dictionary:
	return {}


func _restore_state(_data: Dictionary) -> void:
	pass


# ------------------------------------------------------------ helpers
## Finds the GdlItemInventory of an interactor: method get_inventory(), an
## "inventory" property on the interactor or its parent, or a node in group
## "gdl_inventory_owner" with an "inventory" property.
static func inventory_of(node: Node) -> GdlItemInventory:
	var current: Node = node
	var depth: int = 0
	while current != null and depth < 4:
		if current.has_method("get_inventory"):
			var inv = current.call("get_inventory")
			if inv is GdlItemInventory:
				return inv
		var prop = current.get("inventory")
		if prop is GdlItemInventory:
			return prop
		current = current.get_parent()
		depth += 1
	if node != null and node.is_inside_tree():
		for owner_node in node.get_tree().get_nodes_in_group("gdl_inventory_owner"):
			var inv2 = owner_node.get("inventory")
			if inv2 is GdlItemInventory:
				return inv2
	return null
