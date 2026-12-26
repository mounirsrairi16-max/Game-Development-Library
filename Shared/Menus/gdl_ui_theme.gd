class_name GdlUiTheme
extends RefCounted
## Small dark theme shared by the GDL menus. Built in code, no external assets.

const BG := Color("0d1117")
const SURFACE := Color("161b22")
const SURFACE_ALT := Color("1f2630")
const LINE := Color("30363d")
const ACCENT := Color("3fa9f5")
const ACCENT_DARK := Color("123a5c")
const TEXT := Color("e6edf3")
const MUTED := Color("8b949e")
const GOOD := Color("3fb950")
const BAD := Color("f85149")


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 18

	# Buttons
	theme.set_stylebox("normal", "Button", _box(SURFACE_ALT, LINE, 8, 12))
	theme.set_stylebox("hover", "Button", _box(Color("263040"), ACCENT, 8, 12))
	theme.set_stylebox("pressed", "Button", _box(ACCENT_DARK, ACCENT, 8, 12))
	theme.set_stylebox("disabled", "Button", _box(Color("12161c"), Color("22272e"), 8, 12))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ACCENT, 8, 12))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", MUTED)

	# Panels
	theme.set_stylebox("panel", "Panel", _box(SURFACE, LINE, 12, 20))
	theme.set_stylebox("panel", "PanelContainer", _box(SURFACE, LINE, 12, 20))
	theme.set_stylebox("panel", "TabContainer", _box(SURFACE, LINE, 12, 20))

	# Tabs (used if a TabContainer is added)
	theme.set_stylebox("tab_selected", "TabContainer", _box(ACCENT_DARK, ACCENT, 8, 10))
	theme.set_stylebox("tab_unselected", "TabContainer", _box(SURFACE_ALT, LINE, 8, 10))
	theme.set_stylebox("tab_hovered", "TabContainer", _box(Color("263040"), ACCENT, 8, 10))
	theme.set_color("font_selected_color", "TabContainer", Color.WHITE)
	theme.set_color("font_unselected_color", "TabContainer", MUTED)

	# Labels and text inputs
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("normal", "LineEdit", _box(Color("0b0f14"), LINE, 6, 8))
	theme.set_stylebox("focus", "LineEdit", _box(Color("0b0f14"), ACCENT, 6, 8))
	theme.set_color("font_color", "LineEdit", TEXT)

	# Popups / dialogs
	theme.set_stylebox("panel", "PopupMenu", _box(SURFACE, LINE, 8, 10))
	theme.set_stylebox("hover", "PopupMenu", _box(ACCENT_DARK, LINE, 6, 8))
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	theme.set_color("font_color", "CheckButton", TEXT)
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_hover_color", "CheckButton", Color.WHITE)
	theme.set_color("font_hover_color", "CheckBox", Color.WHITE)
	theme.set_color("font_color", "OptionButton", TEXT)
	theme.set_color("font_hover_color", "OptionButton", Color.WHITE)
	theme.set_color("font_focus_color", "OptionButton", Color.WHITE)
	theme.set_stylebox("normal", "OptionButton", _box(SURFACE_ALT, LINE, 8, 10))
	theme.set_stylebox("hover", "OptionButton", _box(Color("263040"), ACCENT, 8, 10))
	theme.set_stylebox("pressed", "OptionButton", _box(ACCENT_DARK, ACCENT, 8, 10))
	theme.set_stylebox("focus", "OptionButton", _box(Color(0, 0, 0, 0), ACCENT, 8, 10))
	theme.set_color("font_color", "CheckButton", TEXT)
	return theme


static func _box(bg: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1 if border.a > 0.0 else 0)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding + 6
	box.content_margin_right = padding + 6
	box.content_margin_top = padding * 0.6
	box.content_margin_bottom = padding * 0.6
	return box


## Makes a Control fill its parent.
static func fill(control: Control) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0


## Creates a label with the given size, colour and optional weight.
static func label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Creates a full-rect dark backdrop with a soft vertical gradient.
static func backdrop() -> Control:
	var root := Control.new()
	fill(root)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var gradient := Gradient.new()
	gradient.set_color(0, Color("0b1622"))
	gradient.set_color(1, Color("070a0f"))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.5, 0.0)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 16
	texture.height = 128
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	fill(rect)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rect)
	return root
