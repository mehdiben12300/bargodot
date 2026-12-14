class_name PaymentUI
extends CanvasLayer
## Taking the cash at the table. The guest hands over notes (they go into your
## wallet) and tells you how much to keep. Count the change out of the wallet
## (click notes/coins to put them in your palm, click them in the palm to put
## them back) and hand it over. Short change: the guest asks for the rest; too
## much: it comes out of your wallet.
##   ui.open_payment(table, payment, func(change_given_cents): ...)

var _root := Control.new()
var _wallet: Wallet
var _payment: Dictionary
var _on_done: Callable
var _palm: Dictionary[int, int] = {}
var _info: Label
var _say: Label
var _due: Label
var _palm_box: HFlowContainer
var _palm_total: Label
var _wallet_box: GridContainer
var _give: Button
var _feedback: Label


func _ready() -> void:
	layer = 6
	add_to_group(&"payment_ui")
	_build()
	visible = false


func _wallet_node() -> Wallet:
	if _wallet == null:
		_wallet = get_tree().get_first_node_in_group(&"wallet") as Wallet
	return _wallet


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("release_mouse"):
		close()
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
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 10, 1, UiStyle.LINE, 20))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(760, 0)
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_child(UiStyle.label("Payment", 26, UiStyle.ACCENT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var close_btn := Button.new()
	close_btn.text = "Later  (Esc)"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	col.add_child(head)
	_info = UiStyle.label("", 19)
	col.add_child(_info)
	_say = UiStyle.label("", 20, Color(1.0, 0.9, 0.7))
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_say)
	_due = UiStyle.label("", 17, UiStyle.MUTED)
	col.add_child(_due)
	col.add_child(UiStyle.label("Your wallet  (click to take out)", 16, UiStyle.MUTED))
	_wallet_box = GridContainer.new()
	_wallet_box.columns = 5
	_wallet_box.add_theme_constant_override("h_separation", 8)
	_wallet_box.add_theme_constant_override("v_separation", 8)
	col.add_child(_wallet_box)
	var palm_head := HBoxContainer.new()
	palm_head.add_child(UiStyle.label("Change in your hand  (click to put back)", 16, UiStyle.MUTED))
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palm_head.add_child(sp2)
	_palm_total = UiStyle.label("", 20, UiStyle.ACCENT)
	palm_head.add_child(_palm_total)
	col.add_child(palm_head)
	var palm_panel := PanelContainer.new()
	palm_panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL, 8, 1, UiStyle.LINE, 10))
	palm_panel.custom_minimum_size.y = 64
	col.add_child(palm_panel)
	_palm_box = HFlowContainer.new()
	_palm_box.add_theme_constant_override("h_separation", 6)
	palm_panel.add_child(_palm_box)
	_give = Button.new()
	_give.custom_minimum_size.y = 56
	_give.add_theme_font_size_override("font_size", 21)
	_give.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOOD.darkened(0.55), 8, 1, UiStyle.GOOD.darkened(0.2)))
	_give.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.GOOD.darkened(0.45), 8, 1, UiStyle.GOOD))
	_give.pressed.connect(_hand_over)
	col.add_child(_give)
	_feedback = UiStyle.label("", 17, UiStyle.BAD)
	col.add_child(_feedback)


func open_payment(table: int, payment: Dictionary, on_done: Callable) -> void:
	var w := _wallet_node()
	if w == null:
		on_done.call(payment.change)
		return
	_payment = payment
	_on_done = on_done
	_palm.clear()
	_feedback.text = ""
	if not payment.get("received", false):
		payment.received = true
		w.add_amount(int(payment.given))
		Snd.play(&"note")
	_info.text = "Table %d  ·  bill %s  ·  they hand you %s" % [table, Wallet.text(payment.amount), Wallet.text(payment.given)]
	_say.text = "\"%s\"" % payment.line
	_due.text = "Change to give back: %s" % Wallet.text(payment.change) if payment.change > 0 else "No change needed."
	visible = true
	get_tree().call_group(&"player", &"set_ui_open", true)
	_refresh()


func close() -> void:
	if not visible:
		return
	# Put the counted change back in the wallet; the guests wait.
	var w := _wallet_node()
	for d in _palm:
		w.add(d, _palm[d])
	_palm.clear()
	visible = false
	get_tree().call_group(&"player", &"set_ui_open", false)


func _palm_total_cents() -> int:
	var t := 0
	for d in _palm:
		t += d * _palm[d]
	return t


func _refresh() -> void:
	var w := _wallet_node()
	for c in _wallet_box.get_children():
		c.queue_free()
	for d in Wallet.DENOMS:
		var b := Button.new()
		b.text = "%s\n× %d" % [Wallet.denom_text(d), w.count(d)]
		b.custom_minimum_size = Vector2(130, 62)
		b.disabled = w.count(d) == 0
		var note := d >= 500
		b.add_theme_stylebox_override("normal", UiStyle.box(Color(0.22, 0.3, 0.24) if note else Color(0.32, 0.27, 0.17), 6, 1, UiStyle.LINE, 6))
		b.pressed.connect(_take.bind(d))
		_wallet_box.add_child(b)
	for c in _palm_box.get_children():
		c.queue_free()
	for d in Wallet.DENOMS:
		for i in _palm.get(d, 0):
			var b := Button.new()
			b.text = Wallet.denom_text(d)
			b.custom_minimum_size = Vector2(64, 40)
			b.pressed.connect(_put_back.bind(d))
			_palm_box.add_child(b)
	var total := _palm_total_cents()
	_palm_total.text = Wallet.text(total)
	var due: int = _payment.get("change", 0)
	_give.text = "Hand over %s" % Wallet.text(total) if due > 0 else "Thank them  (no change)"


func _take(d: int) -> void:
	if _wallet_node().take(d):
		_palm[d] = _palm.get(d, 0) + 1
		Snd.play(&"note" if d >= 500 else &"coin")
		_feedback.text = ""
		_refresh()


func _put_back(d: int) -> void:
	if _palm.get(d, 0) > 0:
		_palm[d] -= 1
		if _palm[d] == 0:
			_palm.erase(d)
		_wallet_node().add(d)
		Snd.play(&"coin", null, -6.0)
		_refresh()


func _hand_over() -> void:
	var due: int = _payment.get("change", 0)
	var total := _palm_total_cents()
	if total < due:
		_feedback.text = "\"Sorry, I think that's %s short.\"" % Wallet.text(due - total)
		Snd.play(&"error")
		return
	_palm.clear()  # it's the guest's now
	visible = false
	get_tree().call_group(&"player", &"set_ui_open", false)
	Snd.play(&"coin")
	var cb := _on_done
	_on_done = Callable()
	if cb.is_valid():
		cb.call(total)
