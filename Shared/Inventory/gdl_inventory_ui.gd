class_name GdlInventoryUI
extends Control
## Inventory screen for GdlItemInventory: the player's slots plus an optional
## container (GdlContainer). Clicking an item moves it between the two.
##
## New shared UI inspired by Cogito's InventoryPD grid UI, built on the existing
## GDL inventory model and GdlUiTheme. Add it under a CanvasLayer at a high
## layer (for example 30) and call open(). The screen does not pause the tree;
## the game decides whether to pause and calls close() when done.
##
##   var inv_ui := GdlInventoryUI.new()
##   ui_layer.add_child(inv_ui)
##   container.inventory_requested.connect(func(c, player_inv): inv_ui.open(player_inv, c))
##
## Signals: transferred(uid, from_side, amount), opened, closed.

signal transferred(uid: String, from_side: String, amount: int)
signal opened
signal closed

const COLUMNS := 4

var player_inventory: GdlItemInventory = null
var container: GdlContainer = null
var is_open: bool = false
var last_action: String = ""

var _theme_root: PanelContainer
var _title: Label
var _player_grid: GridContainer
var _container_box: VBoxContainer
var _container_title: Label
var _container_grid: GridContainer
var _status: Label
var _hint: Label
var _player_buttons: Dictionary = {}      # uid -> Button
var _container_buttons: Dictionary = {}   # uid -> Button


func _ready() -> void:
	layer_setup()


func layer_setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = GdlUiTheme.build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	GdlUiTheme.fill(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.name = "Center"
	GdlUiTheme.fill(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_theme_root = PanelContainer.new()
	_theme_root.name = "Panel"
	_theme_root.custom_minimum_size = Vector2(760, 420)
	center.add_child(_theme_root)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	_theme_root.add_child(root_box)

	_title = GdlUiTheme.label("Inventory", 26, GdlUiTheme.TEXT)
	root_box.add_child(_title)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	columns.add_child(left)
	var player_title := GdlUiTheme.label("Player", 20, GdlUiTheme.MUTED)
	left.add_child(player_title)
	_player_grid = GridContainer.new()
	_player_grid.name = "PlayerGrid"
	_player_grid.columns = COLUMNS
	_player_grid.add_theme_constant_override("h_separation", 8)
	_player_grid.add_theme_constant_override("v_separation", 8)
	left.add_child(_player_grid)

	_container_box = VBoxContainer.new()
	_container_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_container_box.add_theme_constant_override("separation", 8)
	columns.add_child(_container_box)
	_container_title = GdlUiTheme.label("Container", 20, GdlUiTheme.MUTED)
	_container_box.add_child(_container_title)
	_container_grid = GridContainer.new()
	_container_grid.name = "ContainerGrid"
	_container_grid.columns = COLUMNS
	_container_grid.add_theme_constant_override("h_separation", 8)
	_container_grid.add_theme_constant_override("v_separation", 8)
	_container_box.add_child(_container_grid)

	_status = GdlUiTheme.label("", 16, GdlUiTheme.GOOD)
	root_box.add_child(_status)
	_hint = GdlUiTheme.label("Click an item to move it. [Tab] or [Esc] closes.", 15, GdlUiTheme.MUTED)
	root_box.add_child(_hint)


## Open the screen for a player inventory and an optional container.
func open(p_player_inventory: GdlItemInventory, p_container: GdlContainer = null) -> void:
	player_inventory = p_player_inventory
	if container != null and is_instance_valid(container):
		if container.inventory.contents_changed.is_connected(refresh):
			container.inventory.contents_changed.disconnect(refresh)
		if container.closed.is_connected(_on_container_closed):
			container.closed.disconnect(_on_container_closed)
	container = p_container
	if container != null:
		container.inventory.contents_changed.connect(refresh)
		container.closed.connect(_on_container_closed)
		container.is_opened = true
	if _player_grid == null:
		layer_setup()
	if player_inventory != null:
		if not player_inventory.contents_changed.is_connected(refresh):
			player_inventory.contents_changed.connect(refresh)
	_title.text = "Inventory" if container == null else "Inventory — %s" % container.display_name
	_container_box.visible = container != null
	_status.text = ""
	is_open = true
	visible = true
	refresh()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	last_action = "close"
	if container != null and is_instance_valid(container):
		if container.inventory.contents_changed.is_connected(refresh):
			container.inventory.contents_changed.disconnect(refresh)
		if container.closed.is_connected(_on_container_closed):
			container.closed.disconnect(_on_container_closed)
		container.is_opened = false
		if container.has_method("notify_prompt"):
			container.notify_prompt()
	container = null
	if player_inventory != null and player_inventory.contents_changed.is_connected(refresh):
		player_inventory.contents_changed.disconnect(refresh)
	closed.emit()


func _on_container_closed() -> void:
	close()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE or (event.keycode == KEY_TAB and not (container != null and container.is_opened == false)):
			if event.keycode == KEY_TAB or event.keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				close()


## Rebuilds the slot buttons from both inventories.
func refresh() -> void:
	if _player_grid == null:
		return
	_player_buttons.clear()
	_container_buttons.clear()
	_clear(_player_grid)
	_clear(_container_grid)
	if player_inventory != null:
		for i in range(maxi(player_inventory.capacity, player_inventory.items.size())):
			var entry: Dictionary = player_inventory.items[i] if i < player_inventory.items.size() else {}
			_player_grid.add_child(_slot_button(entry, "player", i))
	if container != null and is_instance_valid(container):
		_container_title.text = "%s (%d/%d)" % [container.display_name, container.inventory.items.size(), container.inventory.capacity]
		for i in range(maxi(container.inventory.capacity, container.inventory.items.size())):
			var entry2: Dictionary = container.inventory.items[i] if i < container.inventory.items.size() else {}
			_container_grid.add_child(_slot_button(entry2, "container", i))


func _slot_button(entry: Dictionary, side: String, index: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 56)
	b.focus_mode = Control.FOCUS_NONE
	if entry.is_empty():
		b.text = "empty"
		b.disabled = true
		b.modulate = Color(1, 1, 1, 0.45)
		return b
	var uid: String = str(entry.get("uid", ""))
	var kind: String = str(entry.get("display_name", entry.get("kind", "item")))
	var qty: int = int(entry.get("quantity", 1))
	b.text = "%s ×%d" % [kind, qty]
	b.tooltip_text = "grade %s, value %s" % [str(entry.get("grade", 0)), str(entry.get("unit_value", 0))]
	if side == "player":
		_player_buttons[uid] = b
		b.pressed.connect(_on_item_pressed.bind("player", uid))
	else:
		_container_buttons[uid] = b
		b.pressed.connect(_on_item_pressed.bind("container", uid))
	return b


## Transfers an item. Called by buttons and usable from tests / scripts.
func _on_item_pressed(side: String, uid: String) -> void:
	transfer(side, uid)


func transfer(side: String, uid: String) -> int:
	if player_inventory == null:
		return 0
	if side == "player":
		if container == null or not is_instance_valid(container):
			_status.text = "No container is open."
			return 0
		var moved: int = container.store_item(uid, -1, player_inventory)
		_status.text = ("Moved to container." if moved > 0 else "Container is full.")
		last_action = "store" if moved > 0 else "full"
		refresh()
		if moved > 0:
			transferred.emit(uid, "player", moved)
		return moved
	elif side == "container":
		if container == null or not is_instance_valid(container):
			return 0
		var moved2: int = container.take_item(uid, -1, player_inventory)
		_status.text = ("Moved to inventory." if moved2 > 0 else "Inventory is full.")
		last_action = "take" if moved2 > 0 else "full"
		refresh()
		if moved2 > 0:
			transferred.emit(uid, "container", moved2)
		return moved2
	return 0


func button_for(uid: String, side: String = "player") -> Button:
	if side == "player":
		return _player_buttons.get(uid) as Button
	return _container_buttons.get(uid) as Button


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
