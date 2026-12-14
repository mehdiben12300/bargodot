class_name SettingsPanel
extends PanelContainer
## Settings, shared by the main menu and the pause menu: music and effects
## volume, mouse sensitivity, graphics quality, fullscreen, head bob.
## Saved to user://settings.cfg by the Game autoload.

signal closed


func _ready() -> void:
	add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 10, 1, UiStyle.LINE, 22))
	custom_minimum_size = Vector2(520, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	col.add_child(UiStyle.label("Settings", 26, UiStyle.ACCENT))
	var s: Dictionary = Gm.g().settings
	_slider(col, "Music volume", -40.0, 6.0, float(s.music_db), func(v: float) -> void: s.music_db = v)
	_slider(col, "Effects volume", -40.0, 6.0, float(s.sfx_db), func(v: float) -> void: s.sfx_db = v)
	_slider(col, "Mouse sensitivity", 0.3, 2.5, float(s.sensitivity), func(v: float) -> void: s.sensitivity = v)
	var q := OptionButton.new()
	for name in ["Ultra (global illumination)", "High", "Low (weaker PCs)"]:
		q.add_item(name)
	q.selected = int(s.quality)
	q.item_selected.connect(func(i: int) -> void:
		s.quality = i
		Gm.g().apply_settings())
	col.add_child(_row("Graphics", q))
	var fs := CheckButton.new()
	fs.button_pressed = bool(s.fullscreen)
	fs.toggled.connect(func(on: bool) -> void:
		s.fullscreen = on
		Gm.g().apply_settings())
	col.add_child(_row("Fullscreen", fs))
	var bob := CheckButton.new()
	bob.button_pressed = bool(s.head_bob)
	bob.toggled.connect(func(on: bool) -> void:
		s.head_bob = on
		Gm.g().apply_settings())
	col.add_child(_row("Head bob", bob))
	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size.y = 46
	done.pressed.connect(func() -> void:
		Gm.g().save_settings()
		closed.emit())
	col.add_child(done)


func _slider(col: VBoxContainer, label: String, lo: float, hi: float, value: float, setter: Callable) -> void:
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size.x = 260
	sl.value_changed.connect(func(v: float) -> void:
		setter.call(v)
		Gm.g().apply_settings())
	col.add_child(_row(label, sl))


func _row(label: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := UiStyle.label(label, 18)
	l.custom_minimum_size.x = 200
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row
