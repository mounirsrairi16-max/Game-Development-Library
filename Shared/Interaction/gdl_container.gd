class_name GdlContainer
extends GdlInteractable
## Container (crate, locker, backpack) with its own GdlItemInventory.
##
## New shared system inspired by Cogito's container and lootable container,
## built on the existing GDL inventory model. Items move between the container
## inventory and the player inventory with take_item() / store_item() or with
## GdlInventoryUI.
##
##   var box := GdlContainer.new()
##   box.display_name = "Supply crate"
##   box.capacity = 8
##   box.starter_items = [{"kind": "medical", "quantity": 1, "stackable": true, "unit_value": 75}]
##   add_child(box)
##   box.take_item(uid, 1, player_inventory)
##
## Signals: inventory_requested(container, player_inventory), opened, closed.

signal inventory_requested(container: Node, player_inventory: GdlItemInventory)
signal opened
signal closed

@export var display_name: String = "Container"
@export var capacity: int = 8
@export var stack_limit: int = 5
@export var starter_items: Array = []
@export var open_prompt: String = "Open"
@export var close_prompt: String = "Close"

var inventory: GdlItemInventory = GdlItemInventory.new()
var is_opened: bool = false
var _filled: bool = false


func _ready() -> void:
	inventory.configure(capacity, stack_limit)
	for entry in starter_items:
		if entry is Dictionary and int(entry.get("quantity", 1)) > 0:
			inventory.add(entry)
	_filled = true
	if not inventory.contents_changed.is_connected(_on_contents_changed):
		inventory.contents_changed.connect(_on_contents_changed)


func _get_prompt() -> String:
	return close_prompt if is_opened else open_prompt


func _interact(interactor: Node) -> bool:
	is_opened = not is_opened
	var player_inv: GdlItemInventory = inventory_of(interactor)
	if is_opened:
		opened.emit()
		inventory_requested.emit(self, player_inv)
	else:
		closed.emit()
	notify_prompt()
	return true


## Move units of one item from the container to a target inventory.
func take_item(uid: String, quantity: int, target: GdlItemInventory) -> int:
	return inventory.transfer_to(target, uid, quantity)


## Move units of one item from a source inventory into the container.
func store_item(uid: String, quantity: int, source: GdlItemInventory) -> int:
	if source == null:
		return 0
	return source.transfer_to(inventory, uid, quantity)


## Move every item from the container to a target inventory. Returns units moved.
func take_all(target: GdlItemInventory) -> int:
	var moved: int = 0
	if target == null:
		return 0
	for entry in inventory.items.duplicate(true):
		if entry is Dictionary:
			moved += inventory.transfer_to(target, str(entry.get("uid", "")), -1)
	return moved


func item_count() -> int:
	return inventory.total_quantity()


func _on_contents_changed() -> void:
	notify_prompt()


func _capture_state() -> Dictionary:
	return {"inventory": inventory.to_dict(), "filled": _filled}


func _restore_state(data: Dictionary) -> void:
	if data.has("inventory") and data["inventory"] is Dictionary:
		inventory.from_dict(data["inventory"])
	_filled = true
