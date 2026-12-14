extends Node
## Autoload "Sfx": one place for every sound effect.
##   Sfx.play(&"cup", global_position)          # positional one-shot
##   Sfx.play(&"pos_beep")                       # non-positional (UI)
##   var p := Sfx.play(&"espresso_shot", pos)    # keep it to stop early
##   Sfx.stop(p, 0.3)                            # fade out and free
## Sounds: Kenney packs (CC0, from Cogito in git-resources) and the effects
## synthesised by scripts/tools/build_sounds.gd. A name with several files
## picks one at random, with a little pitch variation, so repeats don't sound canned.

const K := "res://assets/audio/sfx/kenney/"
const S := "res://assets/audio/sfx/synth/"

const LIB := {
	&"footstep": [K + "footstep00.ogg", K + "footstep01.ogg", K + "footstep02.ogg", K + "footstep03.ogg", K + "footstep04.ogg"],
	&"cup": [K + "impactGlass_light_000.ogg", K + "impactGlass_light_001.ogg", S + "cup_clink.wav"],
	&"saucer": [S + "saucer_clink.wav", K + "impactGlass_light_002.ogg"],
	&"glass": [K + "impactGlass_light_000.ogg", K + "impactGlass_light_001.ogg", K + "impactGlass_light_002.ogg"],
	&"glass_shatter": [S + "glass_shatter.wav"],
	&"glass_impact": [K + "impactGlass_medium_000.ogg", K + "impactGlass_medium_001.ogg", K + "impactGlass_medium_002.ogg"],
	&"tray": [K + "impactPlate_medium_000.ogg"],
	&"paper": [K + "cardPlace1.ogg"],
	&"paper_take": [K + "cardTakeOutPackage1.ogg"],
	&"pad": [K + "bookOpen.ogg"],
	&"wallet": [K + "handleSmallLeather.ogg"],
	&"cloth": [K + "cloth2.ogg"],
	&"coin": [K + "chipsCollide1.ogg", K + "chipsCollide2.ogg", K + "chipsCollide3.ogg", K + "chipsCollide4.ogg"],
	&"note": [K + "cardTakeOutPackage1.ogg", K + "cardPlace1.ogg"],
	&"metal_lock": [K + "metalLatch.ogg"],
	&"metal_click": [K + "metalClick.ogg"],
	&"knock": [K + "impactPlank_medium_000.ogg", K + "impactPlank_medium_001.ogg"],
	&"door_open": [K + "doorOpen_1.ogg"],
	&"door_close": [K + "doorClose_4.ogg"],
	&"error": [K + "error_008.ogg"],
	&"click": [K + "click1.ogg"],
	&"grinder": [S + "grinder.wav"],
	&"grinder_long": [S + "grinder_long.wav"],
	&"tamp": [S + "tamp.wav"],
	&"espresso_shot": [S + "espresso_shot.wav"],
	&"steam_wand": [S + "steam_wand.wav"],
	&"hot_water": [S + "hot_water.wav"],
	&"pour_milk": [S + "pour_milk.wav"],
	&"pour_water": [S + "pour_water.wav"],
	&"pen": [S + "pen_scribble.wav"],
	&"pos_beep": [S + "pos_beep.wav"],
	&"pos_error": [S + "pos_error.wav"],
	&"printer": [S + "receipt_printer.wav"],
	&"till": [S + "till_bell.wav"],
	&"door_chime": [S + "door_chime.wav"],
	# Interface (Kenney Interface Sounds, CC0): menus, buttons, HUD alerts.
	&"ui_click": [U + "click_002.ogg", U + "click_003.ogg"],
	&"ui_hover": [U + "tick_001.ogg"],
	&"ui_back": [U + "back_002.ogg"],
	&"ui_confirm": [U + "confirmation_001.ogg"],
	&"ui_open": [U + "open_001.ogg"],
	&"ui_close": [U + "close_001.ogg"],
	&"alert_order": [U + "question_001.ogg", U + "question_002.ogg"],
	&"alert_good": [U + "bong_001.ogg"],
	&"alert_bad": [U + "error_004.ogg"],
}

const U := "res://assets/audio/sfx/ui/"

## Per-sound volume (dB) so the mix sits right without editing files.
const VOLUME := {
	&"footstep": -14.0, &"coin": -6.0, &"grinder": -3.0, &"grinder_long": -3.0, &"espresso_shot": -4.0,
	&"steam_wand": -5.0, &"hot_water": -6.0, &"pos_beep": -12.0, &"pos_error": -10.0, &"pen": -6.0,
	&"door_chime": -8.0, &"till": -6.0, &"printer": -6.0, &"knock": -2.0, &"cloth": -8.0,
	&"ui_click": -8.0, &"ui_hover": -20.0, &"ui_back": -8.0, &"ui_confirm": -8.0, &"ui_open": -10.0, &"ui_close": -10.0,
	&"alert_order": -9.0, &"alert_good": -14.0, &"alert_bad": -10.0,
}

## UI layers that play their own button sounds (the POS beeps, the card terminal...).
const OWN_SOUND_GROUPS: Array[StringName] = [&"register_ui", &"payment_ui", &"card_terminal_ui", &"order_pad_ui"]

var _cache: Dictionary[String, AudioStream] = {}
var _rng := RandomNumberGenerator.new()
## Disable for headless tests.
var muted := false


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		muted = true
	# Every button in every menu clicks (and ticks softly on hover).
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if not (n is BaseButton):
		return
	var b := n as BaseButton
	b.pressed.connect(func() -> void:
		if _plays_own_sounds(b):
			return
		var t: String = (b as Button).text.to_lower() if b is Button else ""
		var back: bool = t.begins_with("back") or t.begins_with("close") or t.begins_with("cancel") or t == "x" or t == "✕"
		play(&"ui_back" if back else &"ui_click"))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and not _plays_own_sounds(b):
			play(&"ui_hover", null, 0.0, 0.1))


func _plays_own_sounds(n: Node) -> bool:
	var p := n
	while p:
		for g in OWN_SOUND_GROUPS:
			if p.is_in_group(g):
				return true
		p = p.get_parent()
	return false


func stream(name: StringName) -> AudioStream:
	var files: Array = LIB.get(name, [])
	if files.is_empty():
		return null
	var path: String = files[_rng.randi() % files.size()]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


## Plays `name`. With a position it is a 3D sound there; otherwise a UI sound.
## Returns the player (freed automatically when it finishes).
func play(name: StringName, at: Variant = null, volume_db := 0.0, pitch_jitter := 0.06) -> Node:
	if muted:
		return null
	var s := stream(name)
	if s == null:
		return null
	var vol: float = VOLUME.get(name, 0.0) + volume_db
	var pitch := 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	var p: Node
	if at is Vector3:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = s
		p3.volume_db = vol
		p3.pitch_scale = pitch
		p3.unit_size = 2.5
		p3.bus = &"SFX"
		p3.max_distance = 22.0
		p3.attenuation_filter_cutoff_hz = 9000.0
		add_child(p3)
		p3.global_position = at
		p3.play()
		p3.finished.connect(p3.queue_free)
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.stream = s
		p2.volume_db = vol
		p2.pitch_scale = pitch
		p2.bus = &"SFX"
		add_child(p2)
		p2.play()
		p2.finished.connect(p2.queue_free)
		p = p2
	return p


## Fades a sound started with play() out and frees it.
func stop(p: Node, fade := 0.25) -> void:
	if p == null or not is_instance_valid(p):
		return
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -60.0, fade)
	tw.tween_callback(p.queue_free)


## Sound for putting `item` down (or picking it up).
func item_sound(item: Node) -> StringName:
	if item != null and item.has_method("place_sound"):
		return item.place_sound()
	return &"click"
