class_name Ambience
extends Node
## Background sound of the café (added by the Game autoload):
##   - crowd murmur: louder the more guests are inside, silent when empty
##   - rain on the windows on rainy days
##   - street noise when the door is open (whenever guests come or go)
## Loops are optional files: drop them in res://assets/audio/ambience/
##   cafe_crowd.ogg   rain.ogg   street.ogg
## Without rain.ogg the rain is synthesised (soft filtered noise + droplets).

const DIR := "res://assets/audio/ambience/"
const CROWD_MAX_DB := -14.0
const RAIN_DB := -20.0

var _crowd: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _street: AudioStreamPlayer
var _gen_playback: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()
var _lp := 0.0
var _lp2 := 0.0
var _drop := 0.0
var _street_until := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(&"ambience")
	_crowd = _player(_load_loop("cafe_crowd"))
	_street = _player(_load_loop("street"))
	var rain := _load_loop("rain")
	if rain == null:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = 22050.0
		gen.buffer_length = 0.25
		rain = gen
	_rain = _player(rain)


func _player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	add_child(p)
	return p


func _load_loop(name: String) -> AudioStream:
	for ext in [".ogg", ".mp3", ".wav"]:
		var path: String = DIR + name + ext
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			elif s is AudioStreamMP3:
				(s as AudioStreamMP3).loop = true
			elif s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED:
				# Normally set on import (loop_mode=Forward in the .import file).
				(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
				(s as AudioStreamWAV).loop_end = int((s as AudioStreamWAV).get_length() * (s as AudioStreamWAV).mix_rate)
			return s
	return null


## The street gets louder for a few seconds (the door opened).
func door_opened() -> void:
	_street_until = Time.get_ticks_msec() / 1000.0 + 4.0


func _process(delta: float) -> void:
	var in_bar := get_tree().get_first_node_in_group(&"guest_tables") != null
	var game := get_node_or_null(^"/root/Game")
	var guests := get_tree().get_nodes_in_group(&"guests").size() if in_bar else 0
	# Crowd: about -40 dB with one guest, up to CROWD_MAX_DB with 12+.
	var crowd_db := -80.0 if guests == 0 else lerpf(-34.0, CROWD_MAX_DB, clampf(guests / 12.0, 0.0, 1.0))
	_fade(_crowd, crowd_db, delta)
	var raining: bool = in_bar and game != null and game.day_running and game.weather_id() == &"rainy"
	_fade(_rain, RAIN_DB if raining else -80.0, delta)
	var door_open := Time.get_ticks_msec() / 1000.0 < _street_until
	var street_db := (-20.0 if door_open else -38.0) if in_bar else -80.0
	_fade(_street, street_db, delta * 0.6)
	if _rain.playing and _rain.stream is AudioStreamGenerator:
		_fill_rain()


func _fade(p: AudioStreamPlayer, target_db: float, delta: float) -> void:
	if p.stream == null:
		return
	p.volume_db = move_toward(p.volume_db, target_db, delta * 20.0)
	if p.volume_db > -79.0 and not p.playing:
		p.play()
		if p.stream is AudioStreamGenerator:
			_gen_playback = p.get_stream_playback() as AudioStreamGeneratorPlayback
		elif p.stream.get_length() > 1.0:
			p.seek(_rng.randf() * p.stream.get_length() * 0.9)  # don't always start at 0
	elif p.volume_db <= -79.0 and p.playing:
		p.stop()
		if p == _rain:
			_gen_playback = null


## Rain: brown-ish noise (two low-pass stages) with sparse droplet ticks.
func _fill_rain() -> void:
	if _gen_playback == null:
		return
	var frames := _gen_playback.get_frames_available()
	for i in frames:
		var w := _rng.randf_range(-1.0, 1.0)
		_lp += (w - _lp) * 0.18
		_lp2 += (_lp - _lp2) * 0.35
		if _rng.randf() < 0.0025:
			_drop = _rng.randf_range(0.15, 0.4)
		_drop *= 0.93
		var s := _lp2 * 0.9 + w * _drop
		_gen_playback.push_frame(Vector2(s, s * 0.95 + w * 0.02))
