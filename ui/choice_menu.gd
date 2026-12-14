class_name ChoiceMenu
extends CanvasLayer
## Small pop-up list of choices (coffee machine programs, fridge mixers...).
##   get_tree().call_group("choice_menu", "open", "Title", [
##       {"label": "Espresso", "detail": "1 dose", "enabled": true, "action": callable}, ...])
## Esc or Close cancels.

var _root := Control.new()
var _title: Label
var _list: VBoxContainer


func _ready() -> void:
	layer = 7
	add_to_group(&"choice_menu")
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.3)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 10, 1, UiStyle.LINE, 18))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size.x = 420
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	_title = UiStyle.label("", 24, UiStyle.ACCENT)
	col.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	col.add_child(_list)
	var cancel := Button.new()
	cancel.text = "Close  (Esc)"
	cancel.pressed.connect(close)
	col.add_child(cancel)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()


func open(title: String, options: Array) -> void:
	_title.text = title
	for c in _list.get_children():
		c.queue_free()
	for o: Dictionary in options:
		var b := Button.new()
		b.text = o.label + ("     " + o.detail if o.get("detail", "") != "" else "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 46
		b.disabled = not o.get("enabled", true)
		var action: Callable = o.action
		b.pressed.connect(func() -> void:
			close()
			action.call())
		_list.add_child(b)
	visible = true
	get_tree().call_group(&"player", &"set_ui_open", true)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().call_group(&"player", &"set_ui_open", false)
