class_name GdlGameSettings
extends RefCounted
## Game-neutral user settings (gameplay, audio, video), saved in a ConfigFile.
##
## New shared system inspired by Cogito's CogitoGameConfig / options menu.
## It stores values, applies them to the engine (AudioServer buses, window,
## vsync, MSAA, UI scale) and saves/loads them. No game data is stored here.

signal changed(key: String, value: Variant)
signal saved
signal loaded
signal applied

const CONFIG_PATH := "user://gdl_options.cfg"
const SECTION := "options"
const AUDIO_BUSES := {"master_volume": "Master", "sfx_volume": "SFX", "music_volume": "Music"}
const MSAA_NAMES: Array[String] = ["Off", "2x", "4x", "8x"]
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1024, 576), Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440),
]
const DEFAULTS := {
	# Gameplay
	"invert_y": false,
	"toggle_crouch": false,
	"mouse_sensitivity": 0.25,
	"gamepad_sensitivity": 2.0,
	"headbob": 0.5,
	# Audio (linear 0..1)
	"master_volume": 0.8,
	"sfx_volume": 0.8,
	"music_volume": 0.6,
	# Video
	"fullscreen": false,
	"window_size": Vector2i(1280, 720),
	"vsync": true,
	"msaa_3d": 0,
	"ui_scale": 1.0,
}

var config_path: String
var _values: Dictionary = {}
var _config := ConfigFile.new()


func _init(path: String = CONFIG_PATH) -> void:
	config_path = path
	_values = DEFAULTS.duplicate(true)


## Keys of every setting (order matches DEFAULTS).
func keys() -> Array:
	return DEFAULTS.keys()


func has_key(key: String) -> bool:
	return DEFAULTS.has(key)


func get_value(key: String) -> Variant:
	if not _values.has(key):
		push_error("GdlGameSettings: unknown setting '%s'" % key)
		return null
	return _values[key]


func values() -> Dictionary:
	return _values.duplicate(true)


## Sets one value (coerced and clamped). Returns true if the value changed.
## Call apply() to push it to the engine.
func set_value(key: String, value: Variant) -> bool:
	if not DEFAULTS.has(key):
		push_error("GdlGameSettings: unknown setting '%s'" % key)
		return false
	var coerced: Variant = _coerce(key, value)
	if _values[key] == coerced:
		return false
	_values[key] = coerced
	changed.emit(key, coerced)
	return true


func has_saved_file() -> bool:
	return FileAccess.file_exists(config_path)


## Loads values from disk. Missing keys keep their defaults. Returns true if the file was read.
func load_settings() -> bool:
	var ok: bool = _config.load(config_path) == OK
	for key in DEFAULTS:
		if ok and _config.has_section_key(SECTION, key):
			_values[key] = _coerce(key, _config.get_value(SECTION, key))
		else:
			_values[key] = DEFAULTS[key]
	loaded.emit()
	return ok


## Writes all current values to disk.
func save_settings() -> bool:
	for key in DEFAULTS:
		_config.set_value(SECTION, key, _values[key])
	var ok: bool = _config.save(config_path) == OK
	if ok:
		saved.emit()
	return ok


func reset_to_defaults(apply_now: bool = true) -> void:
	for key in DEFAULTS:
		var value: Variant = DEFAULTS[key]
		if _values[key] != value:
			_values[key] = value
			changed.emit(key, value)
	if apply_now:
		apply()


## Pushes every setting to the engine. Safe in headless mode (display parts are skipped).
func apply() -> void:
	_ensure_audio_buses()
	for key in AUDIO_BUSES:
		var bus_index: int = AudioServer.get_bus_index(AUDIO_BUSES[key])
		if bus_index >= 0:
			var linear: float = clampf(float(_values[key]), 0.0, 1.0)
			AudioServer.set_bus_mute(bus_index, linear <= 0.0001)
			AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(linear, 0.0001)))
	if DisplayServer.get_name() != "headless":
		_apply_display()
	applied.emit()


## Returns the linear volume currently stored for an audio bus ("Master", "SFX", "Music").
func volume_for_bus(bus_name: String) -> float:
	for key in AUDIO_BUSES:
		if AUDIO_BUSES[key] == bus_name:
			return float(_values[key])
	return 0.0


func _apply_display() -> void:
	var mode: int = DisplayServer.window_get_mode()
	if bool(_values["fullscreen"]):
		if mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	else:
		if mode != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var target: Vector2i = _values["window_size"]
		if DisplayServer.window_get_size() != target:
			DisplayServer.window_set_size(target)
	if bool(_values["vsync"]):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var viewport_rid: RID = tree.root.get_viewport_rid()
		var msaa_modes: Array = [
			RenderingServer.VIEWPORT_MSAA_DISABLED,
			RenderingServer.VIEWPORT_MSAA_2X,
			RenderingServer.VIEWPORT_MSAA_4X,
			RenderingServer.VIEWPORT_MSAA_8X,
		]
		RenderingServer.viewport_set_msaa_3d(viewport_rid, msaa_modes[clampi(int(_values["msaa_3d"]), 0, 3)])
		tree.root.content_scale_factor = float(_values["ui_scale"])


func _ensure_audio_buses() -> void:
	for bus_name in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _coerce(key: String, value: Variant) -> Variant:
	match typeof(DEFAULTS[key]):
		TYPE_BOOL:
			return bool(value)
		TYPE_INT:
			if key == "msaa_3d":
				return clampi(int(value), 0, 3)
			return int(value)
		TYPE_FLOAT:
			var f: float = float(value)
			match key:
				"master_volume", "sfx_volume", "music_volume":
					return clampf(f, 0.0, 1.0)
				"mouse_sensitivity":
					return clampf(f, 0.05, 2.0)
				"gamepad_sensitivity":
					return clampf(f, 0.5, 5.0)
				"headbob":
					return clampf(f, 0.0, 1.0)
				"ui_scale":
					return clampf(f, 0.75, 1.5)
			return f
		TYPE_VECTOR2I:
			return Vector2i(value)
	return value
