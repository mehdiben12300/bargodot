extends Node3D
## The title screen: the bar slowly turning behind the menu, the music on.
##   Continue      - your saved career (day, level, money)
##   New career    - start from day 1 (asks before overwriting a save)
##   Quick play    - a day without saving
##   Settings, Quit

const GAME_SCENE := "res://scenes/main/Main.tscn"

var _cam := Camera3D.new()
var _t := 0.0
var _ui := CanvasLayer.new()
var _main: VBoxContainer
var _settings: SettingsPanel
var _confirm: PanelContainer


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var level := (load("res://scenes/level/bar_level.tscn") as PackedScene).instantiate()
	add_child(level)
	var lights := BarLighting.new()
	add_child(lights)
	add_child(_cam)
	_cam.current = true
	_cam.fov = 60.0
	_build_ui()
	Gm.g().apply_settings()
	if not Gm.music()._current.playing:
		Gm.music().start()


func _process(delta: float) -> void:
	_t += delta * 0.05
	var centre := Vector3(-0.6, 1.0, -2.4)
	var p := centre + Vector3(sin(_t) * 4.2, 0.75 + sin(_t * 0.7) * 0.15, cos(_t) * 3.0)
	_cam.look_at_from_position(p, centre + Vector3(0, 0.1, 0))


func _build_ui() -> void:
	add_child(_ui)
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.015, 0.01, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var left := MarginContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.add_theme_constant_override("margin_left", 80)
	left.add_theme_constant_override("margin_top", 120)
	root.add_child(left)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 12)
	left.add_child(_main)
	_main.add_child(UiStyle.label("Café Bar", 64, UiStyle.ACCENT))
	_main.add_child(UiStyle.label("Waiter & barista simulator", 22, UiStyle.TEXT))
	var gap := Control.new()
	gap.custom_minimum_size.y = 30
	_main.add_child(gap)
	if Gm.g().has_save():
		_button("Continue   ·   " + Gm.g().save_summary(), _continue)
	_button("New career", _new)
	_button("Quick play (no saving)", _quick)
	_button("Settings", _open_settings)
	_button("Quit", func() -> void: get_tree().quit())
	var tip := UiStyle.label("E use  ·  F pour  ·  G drop/throw  ·  Tab bag  ·  B recipes  ·  Esc pause", 15, UiStyle.MUTED)
	_main.add_child(tip)
	var ver := UiStyle.label("v" + Gm.g().VERSION, 14, UiStyle.MUTED)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(ver)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_settings.visible = false
		_main.visible = true)
	center.add_child(_settings)
	_confirm = PanelContainer.new()
	_confirm.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 10, 1, UiStyle.BAD, 22))
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 12)
	_confirm.add_child(cc)
	cc.add_child(UiStyle.label("Start a new career?", 24, UiStyle.ACCENT))
	cc.add_child(UiStyle.label("Your saved game (%s) will be lost." % Gm.g().save_summary(), 17))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	cc.add_child(row)
	var yes := Button.new()
	yes.text = "Yes, start over"
	yes.custom_minimum_size = Vector2(200, 46)
	yes.pressed.connect(_start_new)
	row.add_child(yes)
	var no := Button.new()
	no.text = "Cancel"
	no.custom_minimum_size = Vector2(200, 46)
	no.pressed.connect(func() -> void:
		_confirm.visible = false
		_main.visible = true)
	row.add_child(no)
	_confirm.visible = false
	center.add_child(_confirm)


func _button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(440, 54)
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(action)  # the click sound comes from Sfx (every button)
	_main.add_child(b)


func _continue() -> void:
	Gm.g().continue_career()
	_go()


func _new() -> void:
	if Gm.g().has_save():
		_main.visible = false
		_confirm.visible = true
	else:
		_start_new()


func _start_new() -> void:
	Gm.g().new_career()
	_go()


func _quick() -> void:
	Gm.g().new_quick()
	_go()


func _open_settings() -> void:
	_main.visible = false
	_settings.visible = true


func _go() -> void:
	var service := get_node_or_null(^"/root/Service")
	if service:
		service.reset_day()
	get_tree().change_scene_to_file(GAME_SCENE)
