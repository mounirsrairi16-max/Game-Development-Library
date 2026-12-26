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


## First item dictionary with this uid, or {} when it is not in the container.
func find_by_uid(uid: String) -> Dictionary:
	for entry in items:
		if entry is Dictionary and str(entry.get("uid", "")) == uid:
			return entry
	return {}


func has_kind(kind: String) -> bool:
	return not find_by_kind(kind).is_empty()


## Total quantity of every item of one kind.
func count_kind(kind: String) -> int:
	var total: int = 0
	for entry in find_by_kind(kind):
		total += maxi(0, int(entry.get("quantity", 1)))
	return total


## Remove units of a kind (any grade). Returns how many units were removed.
func remove_kind(kind: String, quantity: int = -1) -> int:
	var left: int = quantity
	var removed: int = 0
	var i: int = 0
	while i < items.size():
		var entry = items[i]
		if entry is Dictionary and str(entry.get("kind", "")) == kind and left != 0:
			var have: int = int(entry.get("quantity", 1))
			var take: int = have if left < 0 else mini(left, have)
			removed += take
			if left > 0:
				left -= take
			if take >= have:
				items.remove_at(i)
				continue
			entry["quantity"] = have - take
		i += 1
	if removed > 0:
		contents_changed.emit()
	return removed


## JSON-safe snapshot of the container (capacity, stack limit and items).
func to_dict() -> Dictionary:
	return {"capacity": capacity, "stack_limit": stack_limit, "items": items.duplicate(true)}


## Replace the contents from a dictionary made by to_dict(). Missing fields keep
## their current value; numbers loaded from JSON are converted back to int.
func from_dict(data: Dictionary) -> void:
	if data.has("capacity"):
		capacity = maxi(0, int(data.get("capacity", capacity)))
	if data.has("stack_limit"):
		stack_limit = maxi(1, int(data.get("stack_limit", stack_limit)))
	items = []
	var source = data.get("items", [])
	if source is Array:
		for entry in source:
			if not (entry is Dictionary):
				continue
			var copy: Dictionary = (entry as Dictionary).duplicate(true)
			copy["quantity"] = maxi(1, int(copy.get("quantity", 1)))
			if copy.has("grade"):
				copy["grade"] = int(copy["grade"])
			if copy.has("unit_value"):
				copy["unit_value"] = int(copy["unit_value"])
			copy["stackable"] = bool(copy.get("stackable", false))
			if str(copy.get("uid", "")).is_empty():
				copy["uid"] = _new_uid()
			items.append(copy)
	contents_changed.emit()


func _new_uid() -> String:
	return "item_%d" % Time.get_ticks_usec() + "_" + str(items.size())
