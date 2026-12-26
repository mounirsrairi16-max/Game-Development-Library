class_name GdlPickup
extends GdlInteractable
## Pickup item that goes into a GdlItemInventory when used.
##
## New shared system inspired by Cogito's PickupComponent, written on top of
## the existing GDL inventory model (GdlItemInventory dictionaries).
##
##   var p := GdlPickup.new()
##   p.item = {"kind": "medical", "quantity": 2, "stackable": true, "unit_value": 75}
##   add_child(p)
##   p.assign_inventory(player_inventory)   # or the game exposes get_inventory()
##
## Signals: picked_up(item, amount), pickup_failed(reason).

signal picked_up(item: Dictionary, amount: int)
signal pickup_failed(reason: String)

## Item dictionary in GdlItemInventory format. "quantity" is reduced when the
## inventory can only take a part.
@export var item: Dictionary = {"kind": "item", "quantity": 1, "grade": 0, "stackable": true, "unit_value": 10}
## Optional inventory to use directly; otherwise the interactor's inventory.
var direct_inventory: GdlItemInventory = null
## Hide the node when everything was taken; otherwise it stays as an empty pickup.
@export var hide_when_empty: bool = true

var collected: bool = false
var total_taken: int = 0


func _ready() -> void:
	refresh_visual()


func _get_prompt() -> String:
	var kind: String = str(item.get("display_name", item.get("kind", "item")))
	var qty: int = maxi(1, int(item.get("quantity", 1)))
	return "Pick up %s (%d)" % [kind, qty]


func _interact(interactor: Node) -> bool:
	if collected:
		return false
	var inv: GdlItemInventory = direct_inventory if direct_inventory != null else inventory_of(interactor)
	if inv == null:
		last_feedback = "No inventory"
		pickup_failed.emit("no_inventory")
		return false
	var qty: int = maxi(0, int(item.get("quantity", 1)))
	if qty <= 0:
		return false
	var added: int = inv.add(item)
	if added <= 0:
		last_feedback = "Inventory full"
		pickup_failed.emit("inventory_full")
		return false
	total_taken += added
	var remaining: int = qty - added
	picked_up.emit(item.duplicate(true), added)
	if remaining <= 0:
		collected = true
		enabled = false
		if hide_when_empty:
			visible = false
		refresh_visual()
	else:
		item["quantity"] = remaining
		notify_prompt()
	return true


## Inventory currently assigned to this pickup (null = interactor's inventory).
func assign_inventory(inv: GdlItemInventory) -> void:
	direct_inventory = inv


## Shows or hides the visual children and disables collision when collected.
func refresh_visual() -> void:
	if not is_inside_tree():
		return
	if hide_when_empty:
		visible = not collected
	for child in get_children():
		if child is CollisionObject3D:
			(child as CollisionObject3D).process_mode = Node.PROCESS_MODE_DISABLED if collected else Node.PROCESS_MODE_INHERIT


func _capture_state() -> Dictionary:
	return {"collected": collected, "quantity": int(item.get("quantity", 1))}


func _restore_state(data: Dictionary) -> void:
	collected = bool(data.get("collected", false))
	item["quantity"] = int(data.get("quantity", item.get("quantity", 1)))
	enabled = not collected
	refresh_visual()
