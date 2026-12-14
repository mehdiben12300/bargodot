class_name OrderPadUI
extends CanvasLayer
## Taking an order at a table: the waiter holds the order pad and pen, each
## guest says what they'd like (speech bubble over their head) and the line is
## written on the pad page shown bottom-right, with the pen scratching.
## The waiter can look around but not walk away until the order is written.
##   ui.write_order(table, [{who, text, item, guest}], player, on_done)

const LINE_SECONDS := 2.0

var _root := Control.new()
var _page: VBoxContainer
var _title: Label
var _busy := false


func _ready() -> void:
	layer = 4
	add_to_group(&"order_pad_ui")
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var paper := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.97, 0.96, 0.9)
	sb.border_color = Color(0.25, 0.35, 0.55)
	sb.border_width_top = 14
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 18
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	paper.add_theme_stylebox_override("panel", sb)
	paper.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 30)
	paper.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	paper.grow_vertical = Control.GROW_DIRECTION_BEGIN
	paper.custom_minimum_size = Vector2(380, 260)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.rotation_degrees = -2.0
	_root.add_child(paper)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 6)
	paper.add_child(_page)
	_title = _ink("", 24, Color(0.1, 0.15, 0.4))
	_page.add_child(_title)
	visible = false


func _ink(text: String, size := 20, color := Color(0.12, 0.18, 0.5)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 330
	return l


func is_writing() -> bool:
	return _busy


func write_order(table: int, lines: Array, player: Player, on_done: Callable) -> void:
	if _busy:
		return
	_busy = true
	for c in _page.get_children():
		if c != _title:
			c.queue_free()
	_title.text = "Table %d" % table
	visible = true
	player.frozen = true
	player.hands.show_writing(true)
	Snd.play(&"pad")
	await get_tree().create_timer(0.5).timeout
	for l: Dictionary in lines:
		var g = l.get("guest")
		if g != null and is_instance_valid(g):
			(g as Guest).say(l.text, LINE_SECONDS + 0.8)
		var said := _ink("%s: \"%s\"" % [l.who, l.text], 15, Color(0.35, 0.35, 0.38))
		_page.add_child(said)
		await get_tree().create_timer(0.7).timeout
		Snd.play(&"pen")
		var written := _ink("1x  %s" % (l.item as MenuItem).display_name, 21)
		written.modulate.a = 0.0
		_page.add_child(written)
		var tw := written.create_tween()
		tw.tween_property(written, "modulate:a", 1.0, LINE_SECONDS * 0.6)
		await get_tree().create_timer(LINE_SECONDS).timeout
	_page.add_child(_ink("— tap it in at the register", 15, Color(0.45, 0.2, 0.2)))
	Snd.play(&"pad", null, -6.0)
	await get_tree().create_timer(1.0).timeout
	player.hands.show_writing(false)
	player.frozen = false
	visible = false
	_busy = false
	on_done.call()
