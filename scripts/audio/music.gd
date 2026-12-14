extends Node
## Autoload "Music": the café's background music (the Music bus, volume in
## Settings). Plays the built-in jazz loops (assets/audio/music/, made by
## scripts/tools/build_music.gd) and any songs you add yourself: put .ogg or
## .mp3 files in the "music" folder of the game's user data
## (Windows: %APPDATA%\Godot\app_userdata\Cafe Bar\music, or next to the exported game
## in the folder "music"). The radio on the back bar switches songs / turns it off.

const BUILT_IN := ["res://assets/audio/music/morning_roast.wav", "res://assets/audio/music/rio_espresso.wav",
	"res://assets/audio/music/last_order.wav"]
const TITLES := {"morning_roast": "Morning Roast", "rio_espresso": "Rio Espresso", "last_order": "Last Order"}
## How long each track plays before moving to the next (they loop).
const TRACK_SECONDS := 210.0

var playlist: Array[String] = []
var index := 0
var on := true

var _a := AudioStreamPlayer.new()
var _b := AudioStreamPlayer.new()
var _current: AudioStreamPlayer
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for p in [_a, _b]:
		p.bus = &"Music"
		p.volume_db = -60.0
		add_child(p)
	_current = _a
	_build_playlist()


func _build_playlist() -> void:
	playlist.clear()
	for p in BUILT_IN:
		if ResourceLoader.exists(p):
			playlist.append(p)
	for dir in ["user://music", OS.get_executable_path().get_base_dir().path_join("music")]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if f.get_extension().to_lower() in ["ogg", "mp3"]:
				playlist.append(dir.path_join(f))
	if DirAccess.open("user://") and not DirAccess.dir_exists_absolute("user://music"):
		DirAccess.make_dir_absolute("user://music")


func start(shuffle := true) -> void:
	if playlist.is_empty() or not on:
		return
	if shuffle:
		index = randi() % playlist.size()
	_play(index)


func stop(fade := 1.5) -> void:
	for p in [_a, _b]:
		var tw := create_tween()
		tw.tween_property(p, "volume_db", -60.0, fade)
		tw.tween_callback(p.stop)


func next() -> void:
	if playlist.is_empty():
		return
	index = (index + 1) % playlist.size()
	_play(index)


func toggle() -> bool:
	on = not on
	if on:
		_play(index)
	else:
		stop(0.6)
	return on


func title() -> String:
	if playlist.is_empty():
		return ""
	var f := playlist[index].get_file().get_basename()
	return TITLES.get(f, f.replace("_", " ").capitalize())


func _play(i: int) -> void:
	var s := _load(playlist[i])
	if s == null:
		return
	var old := _current
	_current = _b if _current == _a else _a
	_current.stream = s
	_current.volume_db = -40.0
	_current.play()
	var tw := create_tween().set_parallel()
	tw.tween_property(_current, "volume_db", 0.0, 2.5)
	tw.tween_property(old, "volume_db", -60.0, 2.5)
	tw.chain().tween_callback(old.stop)
	_elapsed = 0.0


func _load(path: String) -> AudioStream:
	var s: AudioStream = null
	if path.begins_with("res://"):
		s = load(path)
	elif path.get_extension().to_lower() == "ogg":
		s = AudioStreamOggVorbis.load_from_file(path)
	else:
		s = AudioStreamMP3.load_from_file(path)
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	return s


func _process(delta: float) -> void:
	if not on or _current == null or not _current.playing:
		return
	_elapsed += delta
	if _elapsed > TRACK_SECONDS and playlist.size() > 1:
		next()
