class_name GdlItemInventory
extends RefCounted
## Capacity-limited item container shared by loot, backpack and stash systems.
##
## Items are plain dictionaries: {"uid", "kind", "grade", "quantity",
## "unit_value", "stackable"} (extra keys are kept). Capacity is a number of
## slots; a container with a stack limit stores identical stackable items
## (same kind and grade) in one slot up to that limit.
##
##   var inv := GdlItemInventory.new()
##   inv.configure(8, 5)                        # 8 slots, stacks of 5
##   inv.add({"kind": "medical", "grade": 1, "quantity": 2, "unit_value": 75, "stackable": true})
##   inv.total_value()                          # 150
##   inv.transfer_to(stash, uid, 1)

signal contents_changed

var capacity: int = 0
var stack_limit: int = 1
var items: Array = []


func configure(p_capacity: int, p_stack_limit: int = 1) -> void:
	capacity = maxi(0, p_capacity)
	stack_limit = maxi(1, p_stack_limit)
	items = []
	contents_changed.emit()


## Add an item. Returns how many units were stored (less than quantity when full).
func add(item: Dictionary) -> int:
	var quantity: int = maxi(0, int(item.get("quantity", 1)))
	if quantity == 0:
		return 0
	var stackable: bool = bool(item.get("stackable", false)) and stack_limit > 1
	var left: int = quantity
	if stackable:
		var kind: String = str(item.get("kind", ""))
		var grade: int = int(item.get("grade", 0))
		for existing in items:
			if left == 0:
				break
			if existing is Dictionary and bool(existing.get("stackable", false)) \
					and str(existing.get("kind", "")) == kind and int(existing.get("grade", 0)) == grade:
				var current: int = int(existing.get("quantity", 1))
				var room: int = stack_limit - current
				var moved: int = mini(room, left)
				if moved > 0:
					existing["quantity"] = current + moved
					left -= moved
	if left > 0:
		while left > 0 and items.size() < capacity:
			var chunk: int = mini(left, stack_limit) if stackable else left
			var copy: Dictionary = item.duplicate(true)
			copy["quantity"] = chunk
			copy["stackable"] = stackable
			if not copy.has("uid") or str(copy.get("uid", "")).is_empty():
				copy["uid"] = _new_uid()
			items.append(copy)
			left -= chunk
	if left < quantity:
		contents_changed.emit()
	return quantity - left


## Remove units of an item. Returns how many units were removed.
func remove(uid: String, quantity: int = -1) -> int:
	for i in range(items.size()):
		var entry = items[i]
		if entry is Dictionary and str(entry.get("uid", "")) == uid:
			var have: int = int(entry.get("quantity", 1))
			var take: int = have if quantity < 0 else mini(quantity, have)
			if take >= have:
				items.remove_at(i)
			else:
				entry["quantity"] = have - take
			contents_changed.emit()
			return take
	return 0


## Move units of an item into another container. Returns the moved quantity.
func transfer_to(target: GdlItemInventory, uid: String, quantity: int = -1) -> int:
	if target == null or target == self:
		return 0
	for entry in items:
		if entry is Dictionary and str(entry.get("uid", "")) == uid:
			var have: int = int(entry.get("quantity", 1))
			var want: int = have if quantity < 0 else mini(quantity, have)
			var payload: Dictionary = entry.duplicate(true)
			payload["quantity"] = want
			payload.erase("uid")
			var moved: int = target.add(payload)
			if moved > 0:
				remove(uid, moved)
			return moved
	return 0


func find_by_kind(kind: String) -> Array:
	var out: Array = []
	for entry in items:
		if entry is Dictionary and str(entry.get("kind", "")) == kind:
			out.append(entry)
	return out


func used_slots() -> int:
	return items.size()


func free_slots() -> int:
	return maxi(0, capacity - items.size())


func total_quantity() -> int:
	var total: int = 0
	for entry in items:
		if entry is Dictionary:
			total += maxi(0, int(entry.get("quantity", 1)))
	return total


func total_value() -> int:
	var total: int = 0
	for entry in items:
		if entry is Dictionary:
			total += maxi(0, int(entry.get("unit_value", 0))) * maxi(1, int(entry.get("quantity", 1)))
	return total


func _new_uid() -> String:
	return "item_%d" % Time.get_ticks_usec() + "_" + str(items.size())
