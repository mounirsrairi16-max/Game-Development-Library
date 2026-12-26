class_name GdlAudioManager
extends Node
## Pooled positional audio player for extracted game sounds
## (Audio/xonotic/weapons, items, misc -> original Ogg Vorbis files).
##
## Usage:
##   var audio := GdlAudioManager.new(); add_child(audio)
##   audio.play("machinegun_fire")          # 3D sound at a position
##   audio.play_ui("menu_click")            # non-positional
##   audio.play_at("rocket_det", pos)       # 3D sound at pos
##
## Sound names are the file base names (lowercase, without ".ogg").
##
## Multi-game support:
##   The default library is "xonotic".  A second game registers its own folders
##   under its own library name and selects it; libraries never mix names:
##     audio.register_library("your_game",
##         ["res://Audio/your_game/weapons", ...])
##     audio.set_library("your_game")
##     audio.play_at("rifle_player_near", pos)
##     audio.set_library("xonotic")         # back to the default bank
##   register_library(..., true) also scans sub-folders (recursive).

signal sound_played(name: String)

const SOUND_DIRS := ["res://Audio/xonotic/weapons", "res://Audio/xonotic/items", "res://Audio/xonotic/misc"]
const DEFAULT_LIBRARY := "xonotic"

@export var pool_size: int = 16
@export var max_distance: float = 60.0
@export var unit_size: float = 6.0

var bank: Dictionary = {}        # sound name -> res path (active library)
var streams: Dictionary = {}     # "library:name" -> AudioStream (cache)
var missing: Array = []          # names requested but not found
var played_count: int = 0
## Library name -> {sound name -> res path}. "xonotic" is filled by scan().
var library_banks: Dictionary = {}
## Library name -> Array of folder paths (used by register_library).
var library_dirs: Dictionary = {}
var active_library: String = DEFAULT_LIBRARY
var _pool3d: Array = []
var _pool2d: Array = []
var _next3d: int = 0
var _next2d: int = 0


func _ready() -> void:
	scan()
	for i in range(maxi(1, pool_size)):
		var p := AudioStreamPlayer3D.new()
		p.max_distance = max_distance
		p.unit_size = unit_size
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool3d.append(p)
	for i in range(4):
		var p2 := AudioStreamPlayer.new()
		add_child(p2)
		_pool2d.append(p2)


## Scan the default (Xonotic) sound folders and index every .ogg/.wav by its base name.
func scan() -> int:
	bank.clear()
	for dir_path in SOUND_DIRS:
		_scan_dir(dir_path, bank, false)
	library_banks[DEFAULT_LIBRARY] = bank.duplicate()
	library_dirs[DEFAULT_LIBRARY] = SOUND_DIRS.duplicate()
	return bank.size()


## Register a named sound library from one or more folders.
## Returns the number of sounds indexed in this library.  The active library is not changed.
func register_library(library: String, dirs: Array, recursive: bool = false) -> int:
	if library.is_empty():
		push_error("GdlAudioManager: library name is required")
		return 0
	var lib_bank: Dictionary = {}
	var clean_dirs: Array = []
	for d in dirs:
		var dir_path: String = str(d)
		clean_dirs.append(dir_path)
		_scan_dir(dir_path, lib_bank, recursive)
	library_banks[library] = lib_bank
	library_dirs[library] = clean_dirs
	if library == active_library:
		bank = lib_bank.duplicate()
	return lib_bank.size()


## Select the library used by get_stream / play / play_at.  Returns false for an unknown name.
func set_library(library: String) -> bool:
	if not library_banks.has(library):
		return false
	active_library = library
	bank = (library_banks[library] as Dictionary).duplicate()
	return true


func has_library(library: String) -> bool:
	return library_banks.has(library)


func library_sound_count(library: String) -> int:
	if not library_banks.has(library):
		return 0
	return (library_banks[library] as Dictionary).size()


func list_libraries() -> PackedStringArray:
	var names := PackedStringArray()
	for k in library_banks.keys():
		names.append(str(k))
	names.sort()
	return names


func _scan_dir(dir_path: String, target: Dictionary, recursive: bool) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var fn := d.get_next()
	while fn != "":
		if d.current_is_dir():
			if recursive and not fn.begins_with("."):
				_scan_dir(dir_path + "/" + fn, target, true)
		else:
			var low := fn.to_lower()
			if low.ends_with(".ogg") or low.ends_with(".oggvorbisstr") or low.ends_with(".wav"):
				target[low.get_basename()] = dir_path + "/" + fn
		fn = d.get_next()
	d.list_dir_end()


func get_stream(sound_name: String, library: String = "") -> AudioStream:
	var lib: String = active_library if library.is_empty() else library
	var key := sound_name.to_lower()
	var cache_key: String = lib + ":" + key
	if streams.has(cache_key):
		return streams[cache_key]
	var lib_bank: Dictionary = library_banks.get(lib, bank)
	if not lib_bank.has(key):
		# tolerate prefixes/suffixes: pick the first bank entry containing the name
		var found := ""
		for b in lib_bank.keys():
			if b == key or b.begins_with(key) or key.begins_with(b):
				found = b
				break
		if found == "":
			# Default-library names keep their plain form (existing callers read `missing`).
			var report_name: String = key if lib == DEFAULT_LIBRARY else cache_key
			if not missing.has(report_name):
				missing.append(report_name)
			return null
		key = found
	var s := load(lib_bank[key]) as AudioStream
	if s != null:
		streams[cache_key] = s
	return s


func has_sound(sound_name: String, library: String = "") -> bool:
	return get_stream(sound_name, library) != null


## Return a copy of the stream that loops (used for arc_loop, fly and other looping sounds).
func _loop_stream(s: AudioStream) -> AudioStream:
	if s is AudioStreamOggVorbis:
		var ogg := s.duplicate() as AudioStreamOggVorbis
		ogg.loop = true
		return ogg
	if s is AudioStreamWAV:
		var wav := s.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
		return wav
	return s


## Play a 2D sound (one-shot by default, loop = true for looping sounds).
## Returns the player or null if not found.
func play(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0, loop: bool = false, library: String = "") -> AudioStreamPlayer:
	var s := get_stream(sound_name, library)
	if s == null:
		return null
	var p: AudioStreamPlayer = _pool2d[_next2d % _pool2d.size()]
	_next2d += 1
	p.stream = _loop_stream(s) if loop else s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
	played_count += 1
	sound_played.emit(sound_name)
	return p


func play_ui(sound_name: String) -> AudioStreamPlayer:
	return play(sound_name)


## Play a positional sound (one-shot by default, loop = true for looping sounds).
## Returns the 3D player or null.
func play_at(sound_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, loop: bool = false, library: String = "") -> AudioStreamPlayer3D:
	var s := get_stream(sound_name, library)
	if s == null:
		return null
	var p: AudioStreamPlayer3D = _pool3d[_next3d % _pool3d.size()]
	_next3d += 1
	p.stream = _loop_stream(s) if loop else s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.global_position = pos
	p.play()
	played_count += 1
	sound_played.emit(sound_name)
	return p


func active_players() -> int:
	var n := 0
	for p in _pool3d:
		if p.playing:
			n += 1
	for p in _pool2d:
		if p.playing:
			n += 1
	return n
