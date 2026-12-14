class_name CardTerminalUI
extends CanvasLayer
## Paying by card at the table, like a real portable terminal:
##   1. key in the amount of the bill on the keypad (the bill shows it) and OK
##   2. the terminal goes to the guest: they choose a tip and tap their card
##   3. "APPROVED", beep, the receipt prints
## Typing too much: the guest refuses ("that's not what the bill says") and you
## retype. Too little: they happily pay that and the bar loses the difference.
## The terminal must be in your bag (it comes with the Card terminal upgrade).
##   ui.open_card(table, payment, func(charged_cents, tip_cents): ...)

const TERMINAL := "res://resources/items/card_terminal.tres"

var _root := Control.new()
var _screen: Label
var _sub: Label
var _keys: GridContainer
var _payment: Dictionary
var _on_done: Callable
var _typed := ""
var _busy := false


func _ready() -> void:
	layer = 6
	add_to_group(&"card_terminal_ui")
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("release_mouse") and not _busy:
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not _busy:
		var k := (event as InputEventKey)
		if k.keycode >= KEY_0 and k.keycode <= KEY_9:
			_key(str(k.keycode - KEY_0))
		elif k.keycode >= KEY_KP_0 and k.keycode <= KEY_KP_9:
			_key(str(k.keycode - KEY_KP_0))
		elif k.keycode == KEY_BACKSPACE:
			_key("<")
		elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_key("OK")
		get_viewport().set_input_as_handled()


func _build() -> void:
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var body := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.08)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 16
	body.add_theme_stylebox_override("panel", sb)
	body.set_anchors_preset(Control.PRESET_CENTER)
	body.grow_horizontal = Control.GROW_DIRECTION_BOTH
	body.grow_vertical = Control.GROW_DIRECTION_BOTH
	body.custom_minimum_size = Vector2(330, 0)
	_root.add_child(body)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	body.add_child(col)
	var screen := PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.62, 0.78, 0.7)
	ssb.set_corner_radius_all(6)
	ssb.content_margin_left = 14
	ssb.content_margin_right = 14
	ssb.content_margin_top = 10
	ssb.content_margin_bottom = 10
	screen.add_theme_stylebox_override("panel", ssb)
	screen.custom_minimum_size.y = 110
	col.add_child(screen)
	var sc := VBoxContainer.new()
	screen.add_child(sc)
	_screen = UiStyle.label("", 30, Color(0.05, 0.1, 0.08))
	_screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sc.add_child(_screen)
	_sub = UiStyle.label("", 16, Color(0.1, 0.18, 0.14))
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc.add_child(_sub)
	_keys = GridContainer.new()
	_keys.columns = 3
	_keys.add_theme_constant_override("h_separation", 8)
	_keys.add_theme_constant_override("v_separation", 8)
	col.add_child(_keys)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "<", "0", "OK"]:
		var b := Button.new()
		b.text = "⌫" if k == "<" else k
		b.custom_minimum_size = Vector2(90, 56)
		b.add_theme_font_size_override("font_size", 22)
		var c := Color(0.2, 0.5, 0.25) if k == "OK" else (Color(0.55, 0.42, 0.1) if k == "<" else Color(0.18, 0.18, 0.2))
		b.add_theme_stylebox_override("normal", UiStyle.box(c, 8, 0, c, 6))
		b.add_theme_stylebox_override("hover", UiStyle.box(c.lightened(0.15), 8, 0, c, 6))
		b.pressed.connect(_key.bind(k))
		_keys.add_child(b)
	var cancel := Button.new()
	cancel.text = "Cancel  (Esc)"
	cancel.pressed.connect(close)
	col.add_child(cancel)


func open_card(table: int, payment: Dictionary, on_done: Callable) -> void:
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	var data := load(TERMINAL) as ItemData
	if bag and data and bag.get_item_count(data) == 0:
		get_tree().call_group(&"hud", &"notify", "The card terminal isn't in your bag - fetch it (or buy one: register > Business)", "warning")
		Snd.play(&"error")
		return
	_payment = payment
	_on_done = on_done
	_typed = ""
	_busy = false
	visible = true
	_sub.text = "Table %d: \"By card, please.\"  Type the bill amount (%s) and OK." % [table, Wallet.text(payment.amount)]
	_refresh()
	Snd.play(&"pos_beep")
	get_tree().call_group(&"player", &"set_ui_open", true)


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().call_group(&"player", &"set_ui_open", false)


func _cents() -> int:
	return int(_typed) if _typed != "" else 0


func _refresh() -> void:
	_screen.text = Wallet.text(_cents())


func _key(k: String) -> void:
	if _busy:
		return
	match k:
		"<":
			_typed = _typed.substr(0, maxi(0, _typed.length() - 1))
		"OK":
			_confirm()
			return
		_:
			if _typed.length() < 6:
				_typed += k
	Snd.play(&"pos_beep", null, -4.0)
	_refresh()


func _confirm() -> void:
	var charged := _cents()
	var amount: int = _payment.amount
	if charged <= 0:
		Snd.play(&"pos_error")
		return
	if charged > amount:
		Snd.play(&"pos_error")
		_sub.text = "\"Hm, that's not what the bill says - it's %s.\"  Type it again." % Wallet.text(amount)
		_typed = ""
		_refresh()
		return
	_busy = true
	_sub.text = "Handing the terminal to the guest..."
	await get_tree().create_timer(0.8).timeout
	var tip: int = _payment.get("tip", 0)
	var pct := roundi(100.0 * tip / maxf(amount, 1.0))
	_sub.text = "Tip: %s  (%d %%)\nPresent card..." % [Wallet.text(tip), pct] if tip > 0 else "No tip.\nPresent card..."
	_screen.text = Wallet.text(charged + tip)
	await get_tree().create_timer(1.3).timeout
	Snd.play(&"pos_beep")
	await get_tree().create_timer(0.12).timeout
	Snd.play(&"pos_beep")
	_sub.text = "APPROVED  ·  thank you"
	await get_tree().create_timer(0.6).timeout
	Snd.play(&"printer", null, -6.0)
	await get_tree().create_timer(1.0).timeout
	_busy = false
	close()
	var cb := _on_done
	_on_done = Callable()
	if cb.is_valid():
		cb.call(charged, tip)
