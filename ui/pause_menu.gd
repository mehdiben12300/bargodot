class_name PauseMenu
extends CanvasLayer
## Esc during play: the game pauses. Resume, recipe book, settings, save & quit
## to the main menu, or quit the game.

var _root := Control.new()
var _menu: VBoxContainer
var _settings: SettingsPanel
var _info: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"pause_menu")
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 10, 1, UiStyle.LINE, 26))
	center.add_child(panel)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 10)
	_menu.custom_minimum_size.x = 360
	panel.add_child(_menu)
	_menu.add_child(UiStyle.label("Paused", 30, UiStyle.ACCENT))
	_info = UiStyle.label("", 16, UiStyle.MUTED)
	_menu.add_child(_info)
	for spec in [["Resume", close], ["Recipe book", _book], ["Settings", _open_settings],
			["Save & main menu", _to_menu], ["Quit game", _quit]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size.y = 48
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(spec[1])
		_menu.add_child(b)
	_settings = SettingsPanel.new()
	_settings.visible = false
	_settings.closed.connect(func() -> void:
		_settings.visible = false
		panel.visible = true)
	center.add_child(_settings)
	_settings.set_meta(&"panel", panel)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("release_mouse"):
		return
	if visible:
		close()
		get_viewport().set_input_as_handled()
	elif not _window_open():
		open()
		get_viewport().set_input_as_handled()


func _window_open() -> bool:
	for g in [&"register_ui", &"bag_ui", &"payment_ui", &"card_terminal_ui", &"recipe_book_ui", &"choice_menu", &"day_summary_ui"]:
		for n in get_tree().get_nodes_in_group(g):
			if (n as CanvasLayer).visible:
				return true
	return false


func open() -> void:
	visible = true
	_settings.visible = false
	(_settings.get_meta(&"panel") as Control).visible = true
	_info.text = "Day %d  ·  %s  ·  Level %d\n%s" % [Gm.g().day, Gm.g().clock_text(), Gm.g().level,
		"Career - Save & main menu keeps the day and the time" if Gm.g().career else "Quick play (not saved)"]
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _book() -> void:
	close()
	get_tree().call_group(&"recipe_book_ui", &"open")


func _open_settings() -> void:
	(_settings.get_meta(&"panel") as Control).visible = false
	_settings.visible = true


func _to_menu() -> void:
	if Gm.g().career:
		Gm.g().save_game()
	get_tree().paused = false
	Gm.music().stop(0.5)
	get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")


func _quit() -> void:
	if Gm.g().career:
		Gm.g().save_game()
	get_tree().quit()
