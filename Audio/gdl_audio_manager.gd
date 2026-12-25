class_name GdlAudioManager
extends Node
## Pooled positional audio player for the extracted Xonotic sounds
## (Audio/xonotic/weapons, items, misc -> original Ogg Vorbis files).
##
## Usage:
##   var audio := GdlAudioManager.new(); add_child(audio)
##   audio.play("machinegun_fire")          # 3D sound at a position
##   audio.play_ui("menu_click")            # non-positional
##   audio.play_at("rocket_det", pos)       # 3D sound at pos
##
## Sound names are the file base names (lowercase, without ".ogg").

signal sound_played(name: String)

const SOUND_DIRS := ["res://Audio/xonotic/weapons", "res://Audio/xonotic/items", "res://Audio/xonotic/misc"]

@export var pool_size: int = 16
@export var max_distance: float = 60.0
@export var unit_size: float = 6.0

var bank: Dictionary = {}        # sound name -> res path
var streams: Dictionary = {}     # sound name -> AudioStream (cache)
var missing: Array = []          # names requested but not found
var played_count: int = 0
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


## Scan the sound folders and index every .ogg by its base name.
func scan() -> int:
	bank.clear()
	for dir_path in SOUND_DIRS:
		var d := DirAccess.open(dir_path)
		if d == null:
			continue
		d.list_dir_begin()
		var fn := d.get_next()
		while fn != "":
			if not d.current_is_dir():
				var low := fn.to_lower()
				if low.ends_with(".ogg") or low.ends_with(".oggvorbisstr") or low.ends_with(".wav"):
					bank[low.get_basename()] = dir_path + "/" + fn
			fn = d.get_next()
		d.list_dir_end()
	return bank.size()


func get_stream(sound_name: String) -> AudioStream:
	var key := sound_name.to_lower()
	if streams.has(key):
		return streams[key]
	if not bank.has(key):
		# tolerate prefixes/suffixes: pick the first bank entry containing the name
		var found := ""
		for b in bank.keys():
			if b == key or b.begins_with(key) or key.begins_with(b):
				found = b
				break
		if found == "":
			if not missing.has(key):
				missing.append(key)
			return null
		key = found
	var s := load(bank[key]) as AudioStream
	if s != null:
		streams[key] = s
	return s


func has_sound(sound_name: String) -> bool:
	return get_stream(sound_name) != null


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
func play(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0, loop: bool = false) -> AudioStreamPlayer:
	var s := get_stream(sound_name)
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
func play_at(sound_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, loop: bool = false) -> AudioStreamPlayer3D:
	var s := get_stream(sound_name)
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
