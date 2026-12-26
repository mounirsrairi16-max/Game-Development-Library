class_name GdlSaveMenu
extends Control
## Slot list for saving or loading. Shows slot number, date, scene and thumbnail.
## Used by GdlMainMenu (mode "load") and GdlPauseMenu (mode "save" / "load").

signal slot_chosen(slot: String, mode: String)
signal slot_deleted(slot: String)
signal closed

var saves: GdlSaveManager
var mode: String = "load"

var _title: Label
var _list: VBoxContainer
var _empty_hint: Label
var _confirm: ConfirmationDialog
var _pending_action: String = ""
var _pending_slot: String = ""
var _built: bool = false
var _items: Dictionary = {}  # slot -> {"button": Button, "delete": Button}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = GdlUiTheme.build()
	GdlUiTheme.fill(self)


func _ready() -> void:
	if saves != null:
		open(mode, saves)


## Shows the menu. mode is "save" or "load".
func open(menu_mode: String, manager: GdlSaveManager) -> void:
	mode = menu_mode
	saves = manager
	_ensure_built()
	_title.text = "Save Game" if mode == "save" else "Load Game"
	_refresh()
	visible = true


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	add_child(GdlUiTheme.backdrop())
	var margin := MarginContainer.new()
	GdlUiTheme.fill(margin)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = GdlUiTheme.label("Save Game", 34)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(_on_back)
	header.add_child(back)
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_empty_hint = GdlUiTheme.label("", 16, GdlUiTheme.MUTED)
	_empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_empty_hint)
	_confirm = ConfirmationDialog.new()
	_confirm.theme = theme
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _refresh() -> void:
	_empty_hint.text = ""
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_items.clear()
	if saves == null:
		return
	var occupied: int = 0
	for slot in saves.list_slots():
		if slot.is_valid_int():
			occupied = maxi(occupied, int(slot))
	var count: int = maxi(saves.default_slot_count, occupied)
	for i in range(1, count + 1):
		_list.add_child(_make_row(str(i)))
	_empty_hint.text = "No saved games yet. Start a new game and save it from the pause menu." if mode == "load" and occupied == 0 else ""


func _make_row(slot: String) -> Control:
	var has: bool = saves.has_slot(slot)
	var meta: Dictionary = saves.slot_meta(slot) if has else {}
	var row := PanelContainer.new()
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	row.add_child(hbox)

	var thumb_rect := TextureRect.new()
	thumb_rect.custom_minimum_size = Vector2(160, 90)
	thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image: Image = saves.slot_thumbnail(slot) if has else null
	if image != null:
		thumb_rect.texture = ImageTexture.create_from_image(image)
	hbox.add_child(thumb_rect)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(texts)
	texts.add_child(GdlUiTheme.label("Slot %s" % slot, 22))
	if has:
		var details: String = "%s   •   Scene: %s" % [str(meta.get("saved_at_text", "")), str(meta.get("scene", "-"))]
		if meta.has("playtime"):
			details += "   •   Time: %.1f s" % float(meta["playtime"])
		texts.add_child(GdlUiTheme.label(details, 15, GdlUiTheme.MUTED))
		if meta.has("description"):
			texts.add_child(GdlUiTheme.label(str(meta["description"]), 15, GdlUiTheme.TEXT))
	else:
		texts.add_child(GdlUiTheme.label("Empty slot", 15, GdlUiTheme.MUTED))

	var action := Button.new()
	action.custom_minimum_size = Vector2(150, 44)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if mode == "save":
		action.text = "Overwrite" if has else "Save here"
	else:
		action.text = "Load"
		action.disabled = not has
	action.pressed.connect(_on_slot_pressed.bind(slot))
	hbox.add_child(action)

	var delete_button: Button = null
	if has:
		delete_button = Button.new()
		delete_button.text = "Delete"
		delete_button.custom_minimum_size = Vector2(110, 44)
		delete_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		delete_button.pressed.connect(_on_delete_pressed.bind(slot))
		hbox.add_child(delete_button)
	_items[slot] = {"button": action, "delete": delete_button}
	return row


func _on_slot_pressed(slot: String) -> void:
	if saves == null:
		return
	if mode == "save" and saves.has_slot(slot):
		_ask("Overwrite slot %s?" % slot, "Slot %s already has a save. Replace it?" % slot, "overwrite", slot)
		return
	if mode == "load" and not saves.has_slot(slot):
		return
	slot_chosen.emit(slot, mode)


func _on_delete_pressed(slot: String) -> void:
	_ask("Delete slot %s?" % slot, "The saved game in slot %s will be removed." % slot, "delete", slot)


func _ask(title: String, text: String, action: String, slot: String) -> void:
	_pending_action = action
	_pending_slot = slot
	_confirm.title = title
	_confirm.dialog_text = text
	_confirm.popup_centered()


func _on_confirmed() -> void:
	var action: String = _pending_action
	var slot: String = _pending_slot
	_pending_action = ""
	_pending_slot = ""
	if action == "overwrite":
		slot_chosen.emit(slot, "save")
	elif action == "delete" and saves != null:
		if saves.delete_slot(slot):
			slot_deleted.emit(slot)
		_refresh()


func _on_back() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_on_back()
