class_name GdlMainMenu
extends Control
## Main menu: Continue, New Game, Load Game, Options, Quit.
## It contains the Options screen and the Load Game slot list as sub-screens.
## The owner of the menu connects the signals and does the scene/game work.

signal new_game_requested
signal continue_requested(slot: String)
signal load_requested(slot: String)
signal quit_requested
signal options_opened
signal options_closed

var saves: GdlSaveManager
var settings: GdlGameSettings
var bindings: GdlInputBindings
var options_menu: GdlOptionsMenu
var save_menu: GdlSaveMenu
var submenu: Control = null  # currently open sub-screen (options or save list)

var _built: bool = false
var _title: Label
var _continue_button: Button
var _load_button: Button
var _notice: Label
var _submenu_root: Control


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = GdlUiTheme.build()
	GdlUiTheme.fill(self)


## Gives the menu its data sources and refreshes the buttons.
func setup(manager: GdlSaveManager, game_settings: GdlGameSettings, input_bindings: GdlInputBindings) -> void:
	saves = manager
	settings = game_settings
	bindings = input_bindings
	_ensure_built()
	refresh()


func _ready() -> void:
	if saves != null:
		_ensure_built()
		refresh()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	add_child(GdlUiTheme.backdrop())

	var margin := MarginContainer.new()
	GdlUiTheme.fill(margin)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 72)
	add_child(margin)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var kicker := GdlUiTheme.label("GODOT 4.8  •  SHARED GAME SYSTEMS", 15, GdlUiTheme.ACCENT)
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(kicker)
	_title = GdlUiTheme.label("Game Development Library", 46)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	var subtitle := GdlUiTheme.label("Menus  •  Settings  •  Save and Load", 19, GdlUiTheme.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	column.add_child(spacer)

	var buttons_holder := CenterContainer.new()
	column.add_child(buttons_holder)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.custom_minimum_size = Vector2(340, 0)
	buttons_holder.add_child(buttons)

	_continue_button = _make_button("Continue", _on_continue_pressed)
	buttons.add_child(_continue_button)
	buttons.add_child(_make_button("New Game", _on_new_game_pressed))
	_load_button = _make_button("Load Game", _on_load_pressed)
	buttons.add_child(_load_button)
	buttons.add_child(_make_button("Options", _on_options_pressed))
	buttons.add_child(_make_button("Quit", _on_quit_pressed))

	_notice = GdlUiTheme.label("", 16, GdlUiTheme.MUTED)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_notice)

	_submenu_root = Control.new()
	_submenu_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GdlUiTheme.fill(_submenu_root)
	add_child(_submenu_root)


func _make_button(text: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 50)
	button.pressed.connect(handler)
	return button


## Refreshes button states from the save manager.
func refresh() -> void:
	if not _built:
		return
	var has_saves: bool = saves != null and saves.has_any_slot()
	_continue_button.disabled = not has_saves
	_load_button.disabled = not has_saves


func show_main() -> void:
	close_submenu()
	_ensure_built()
	refresh()
	visible = true
	_notice.text = ""
	_continue_button.grab_focus.call_deferred()


## Opens the options screen as a sub-screen.
func open_options() -> void:
	if settings == null or bindings == null:
		push_error("GdlMainMenu: call setup() before open_options()")
		return
	close_submenu()
	options_menu = GdlOptionsMenu.new()
	_submenu_root.add_child(options_menu)
	options_menu.open(settings, bindings)
	options_menu.closed.connect(_on_options_closed)
	submenu = options_menu
	options_opened.emit()


## Opens the save slot list as a sub-screen. mode is "load" (or "save").
func open_save_menu(mode: String = "load") -> void:
	if saves == null:
		push_error("GdlMainMenu: call setup() before open_save_menu()")
		return
	close_submenu()
	save_menu = GdlSaveMenu.new()
	_submenu_root.add_child(save_menu)
	save_menu.open(mode, saves)
	save_menu.slot_chosen.connect(_on_save_slot_chosen)
	save_menu.closed.connect(close_submenu)
	submenu = save_menu


## Closes the current sub-screen (if any) and returns to the main buttons.
func close_submenu() -> void:
	if options_menu != null:
		options_menu.queue_free()
		options_menu = null
	if save_menu != null:
		save_menu.queue_free()
		save_menu = null
	submenu = null
	refresh()


## Closes one level: the sub-screen if open. Returns true if something was closed.
func handle_back() -> bool:
	if submenu != null:
		if submenu == options_menu:
			options_menu.back_without_saving()
		else:
			close_submenu()
		return true
	return false


func _on_options_closed() -> void:
	var was_open: bool = options_menu != null
	close_submenu()
	if was_open:
		options_closed.emit()


func _on_save_slot_chosen(slot: String, _mode: String) -> void:
	close_submenu()
	load_requested.emit(slot)


func _on_continue_pressed() -> void:
	if saves == null:
		return
	var slot: String = saves.last_slot()
	if slot.is_empty():
		_notice.text = "No saved game found yet."
		return
	continue_requested.emit(slot)


func _on_new_game_pressed() -> void:
	new_game_requested.emit()


func _on_load_pressed() -> void:
	open_save_menu("load")


func _on_options_pressed() -> void:
	open_options()


func _on_quit_pressed() -> void:
	quit_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or submenu != null:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		handle_back()
