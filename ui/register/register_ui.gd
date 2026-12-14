class_name RegisterUI
extends CanvasLayer
## The cash register's touch screen (opened with E on the register).
## Four tabs on one device:
##   Tables - each table with guests: ring up their order (opens their tab) and
##            print the bill (it goes in your bag; put it on their table to get paid)
##   Quick sale - walk-in / takeaway: ring up drinks and charge them straight away
##   Stock  - what is on hand, servings left, and ordering more (paid from the drawer,
##            delivered to the left end of the counter)
##   Report - cash, takings, spending, best sellers and the transaction log
## All numbers come from the Economy autoload; this is only a view on it.

const MENU_CATEGORIES := ["Coffee", "Wine", "Spirits", "Cocktails", "Soft drinks"]
const STOCK_CATEGORIES := ["Coffee", "Wine", "Spirits", "Mixers"]

var _economy: Node
var _service: Node
var _tables_box: VBoxContainer
var _tables_status: Label
var _root := Control.new()
var _cash_label: Label
var _tabs: TabContainer
# Sell
var _category := 0
var _category_buttons: Array[Button] = []
var _menu_grid: GridContainer
var _ticket: Array[MenuItem] = []
var _ticket_list: ItemList
var _total_label: Label
var _charge_button: Button
var _sell_status: Label
# Stock
var _stock_grid: GridContainer
var _stock_status: Label
var _order_feedback: Label
# Report
var _report_box: VBoxContainer
# Tables: order entry
var _tables_page: VBoxContainer
var _entry_page: HBoxContainer
var _entry_title: Label
var _entry_pad: Label
var _entry_grid: GridContainer
var _entry_list: ItemList
var _entry_total: Label
var _entry_send: Button
var _entry_cat_buttons: Array[Button] = []
var _entry_category := 0
var _entry_table := 0
var _entry: Array[MenuItem] = []
## The entry screen is correcting a table's whole tab (not tapping in new items).
var _entry_fix := false


func _ready() -> void:
	layer = 6
	add_to_group(&"register_ui")
	_economy = get_node("/root/Economy")
	_service = get_node("/root/Service")
	_service.tables_changed.connect(_refresh)
	_build()
	visible = false
	_economy.money_changed.connect(func(_m: float) -> void: _refresh())
	_economy.stock_changed.connect(_refresh)


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("release_mouse") or event.is_action_pressed("toggle_inventory")):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	Snd.play(&"pos_beep")
	# Locked again after a minute away from the register.
	var now := Time.get_ticks_msec() / 1000.0
	_lock.visible = false  # no staff code any more: the POS opens straight away
	_last_used = now
	_pin = ""
	_refresh_lock()
	# Still closed: straight to Business, where the café is opened.
	if Gm.g().day_running and not Gm.g().cafe_open and not Gm.g().is_closing():
		for i in _tabs.get_tab_count():
			if _tabs.get_tab_control(i).name == "Business":
				_tabs.current_tab = i
	_refresh()
	get_tree().call_group(&"player", &"set_ui_open", true)


func close() -> void:
	visible = false
	_last_used = Time.get_ticks_msec() / 1000.0
	get_tree().call_group(&"player", &"set_ui_open", false)
	get_tree().call_group(&"player", &"release_focus")


# --- Layout -----------------------------------------------------------------------

func _build() -> void:
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	_root.add_child(margin)
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 12, 2, UiStyle.LINE, 18))
	margin.add_child(screen)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	screen.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	head.add_child(UiStyle.label("Bar POS", 28, UiStyle.ACCENT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_cash_label = UiStyle.label("", 22)
	head.add_child(_cash_label)
	var close_btn := Button.new()
	close_btn.text = "Close  (Esc)"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	col.add_child(head)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(_t: int) -> void: _refresh())
	col.add_child(_tabs)
	_tabs.add_child(_build_tables())
	_tabs.add_child(_build_sell())
	_tabs.add_child(_build_stock())
	_tabs.add_child(_build_report())
	_tabs.add_child(_build_business())
	_build_lock(screen)


func _build_sell() -> Control:
	var page := HBoxContainer.new()
	page.name = "Quick sale"
	page.add_theme_constant_override("separation", 16)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.0
	left.add_theme_constant_override("separation", 10)
	page.add_child(left)
	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 6)
	left.add_child(cats)
	for i in MENU_CATEGORIES.size():
		var b := Button.new()
		b.text = MENU_CATEGORIES[i]
		b.toggle_mode = true
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_category = i
			_refresh())
		cats.add_child(b)
		_category_buttons.append(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_menu_grid = GridContainer.new()
	_menu_grid.columns = 3
	_menu_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_grid.add_theme_constant_override("h_separation", 8)
	_menu_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_menu_grid)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	page.add_child(right)
	right.add_child(UiStyle.label("Ticket", 20, UiStyle.ACCENT))
	_ticket_list = ItemList.new()
	_ticket_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_ticket_list)
	_total_label = UiStyle.label("", 26)
	_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_total_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	right.add_child(row)
	for spec in [["Remove line", _remove_line], ["Clear", _clear_ticket]]:
		var b := Button.new()
		b.text = spec[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44
		b.pressed.connect(spec[1])
		row.add_child(b)
	_charge_button = Button.new()
	_charge_button.custom_minimum_size.y = 64
	_charge_button.add_theme_font_size_override("font_size", 22)
	_charge_button.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOOD.darkened(0.55), 8, 1, UiStyle.GOOD.darkened(0.2)))
	_charge_button.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.GOOD.darkened(0.45), 8, 1, UiStyle.GOOD))
	_charge_button.pressed.connect(_charge)
	right.add_child(_charge_button)
	_sell_status = UiStyle.label("", 16, UiStyle.MUTED)
	_sell_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sell_status.custom_minimum_size.x = 300
	right.add_child(_sell_status)
	return page


func _build_tables() -> Control:
	var outer := VBoxContainer.new()
	outer.name = "Tables"
	var page := VBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	outer.add_child(page)
	_tables_page = page
	_tables_status = UiStyle.label("", 18, UiStyle.GOOD)
	_tables_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_tables_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_tables_box = VBoxContainer.new()
	_tables_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tables_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_tables_box)
	outer.add_child(_build_entry())
	return outer


## Order entry for one table: tap each drink from the pad, then send.
func _build_entry() -> Control:
	var page := HBoxContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 16)
	page.visible = false
	_entry_page = page
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 2.0
	left.add_theme_constant_override("separation", 10)
	page.add_child(left)
	_entry_title = UiStyle.label("", 22, UiStyle.ACCENT)
	left.add_child(_entry_title)
	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 6)
	left.add_child(cats)
	for i in MENU_CATEGORIES.size():
		var b := Button.new()
		b.text = MENU_CATEGORIES[i]
		b.toggle_mode = true
		b.custom_minimum_size.y = 40
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_entry_category = i
			_refresh_entry())
		cats.add_child(b)
		_entry_cat_buttons.append(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_entry_grid = GridContainer.new()
	_entry_grid.columns = 3
	_entry_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry_grid.add_theme_constant_override("h_separation", 8)
	_entry_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_entry_grid)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	page.add_child(right)
	right.add_child(UiStyle.label("Your order pad", 16, UiStyle.MUTED))
	_entry_pad = UiStyle.label("", 17, Color(0.75, 0.82, 1.0))
	_entry_pad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entry_pad.custom_minimum_size.x = 280
	right.add_child(_entry_pad)
	right.add_child(UiStyle.label("Tapped in", 16, UiStyle.MUTED))
	_entry_list = ItemList.new()
	_entry_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_entry_list)
	_entry_total = UiStyle.label("", 22)
	_entry_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_entry_total)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	right.add_child(row)
	for spec in [["Void line", _entry_void], ["Cancel", _entry_close]]:
		var b := Button.new()
		b.text = spec[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44
		b.pressed.connect(spec[1])
		row.add_child(b)
	_entry_send = Button.new()
	_entry_send.custom_minimum_size.y = 60
	_entry_send.add_theme_font_size_override("font_size", 21)
	_entry_send.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOOD.darkened(0.55), 8, 1, UiStyle.GOOD.darkened(0.2)))
	_entry_send.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.GOOD.darkened(0.45), 8, 1, UiStyle.GOOD))
	_entry_send.pressed.connect(_entry_commit)
	right.add_child(_entry_send)
	return page


func _entry_open(n: int) -> void:
	_entry_table = n
	_entry_fix = false
	_entry.clear()
	_entry_category = 0
	_tables_page.visible = false
	_entry_page.visible = true
	_refresh_entry()


## Fix a wrong bill: everything tapped in for the table, to void lines or add
## missing drinks; saving replaces the tab and cancels a bill already printed.
func _fix_open(n: int) -> void:
	_entry_table = n
	_entry_fix = true
	_entry.clear()
	_entry.append_array(_service.tab_items(n))
	_entry.append_array(_service.unrung(n))
	_entry_category = 0
	_tables_page.visible = false
	_entry_page.visible = true
	_refresh_entry()


func _entry_close() -> void:
	_entry_table = 0
	_entry_fix = false
	_entry.clear()
	_tables_page.visible = true
	_entry_page.visible = false
	_refresh()


func _entry_void() -> void:
	var sel := _entry_list.get_selected_items()
	var idx := sel[0] if not sel.is_empty() else _entry.size() - 1
	if idx >= 0 and idx < _entry.size():
		_entry.remove_at(idx)
		Snd.play(&"pos_beep", null, -3.0)
	_refresh_entry()


func _entry_commit() -> void:
	if _entry_fix:
		var fn := _entry_table
		var msg: String = _service.correct_tab(fn, _entry.duplicate())
		var ok := msg.contains("corrected")
		_entry_close()
		Snd.play(&"pos_beep" if ok else &"pos_error")
		_status(_tables_status, msg, UiStyle.GOOD if ok else UiStyle.BAD)
		return
	if _entry.is_empty():
		Snd.play(&"pos_error")
		return
	var n := _entry_table
	var count := _entry.size()
	var check: String = _service.ring_up_items(n, _entry.duplicate())
	_entry_close()
	if check == "":
		Snd.play(&"pos_beep")
		_status(_tables_status, "Table %d: %d item%s sent - matches your pad" % [n, count, "" if count == 1 else "s"], UiStyle.GOOD)
	else:
		Snd.play(&"pos_error")
		_status(_tables_status, "Table %d sent, but it doesn't match your pad (%s)" % [n, check], UiStyle.BAD)


func _refresh_entry() -> void:
	var n := _entry_table
	_entry_title.text = ("Table %d  ·  fix the bill (void wrong lines, add missing ones)" if _entry_fix else "Table %d  ·  tap in the order") % n
	var pad: Array = _service.unrung(n)
	_entry_pad.text = _service.summary(pad) if not pad.is_empty() else "(nothing new on the pad)"
	if _entry_fix:
		var had: Array = _service.tables[n].get("order", []) if _service.tables.has(n) else []
		_entry_pad.text = "Everything they ordered: " + (_service.summary(had) if not had.is_empty() else "nothing yet")
	for i in _entry_cat_buttons.size():
		_entry_cat_buttons[i].button_pressed = i == _entry_category
	for c in _entry_grid.get_children():
		c.queue_free()
	for m: MenuItem in _economy.menu:
		if m.category != _entry_category:
			continue
		var b := Button.new()
		b.text = "%s\n%s" % [m.display_name, UiStyle.money(m.price)]
		b.custom_minimum_size = Vector2(190, 70)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.pressed.connect(func() -> void:
			if not _sold(m):
				Snd.play(&"pos_error")
				_status(_tables_status, "%s needs the %s (Business)" % [m.display_name, Gm.g().licence_for(m)], UiStyle.BAD)
				return
			_entry.append(m)
			Snd.play(&"pos_beep")
			_refresh_entry())
		_entry_grid.add_child(b)
	_entry_list.clear()
	var total := 0.0
	for m in _entry:
		_entry_list.add_item("%s   %s" % [m.display_name, UiStyle.money(m.price)])
		total += m.price
	_entry_total.text = "Total  " + UiStyle.money(total)
	_entry_send.text = ("Save the corrected bill  (table %d)" if _entry_fix else "Send to table %d") % n


func _refresh_tables() -> void:
	for c in _tables_box.get_children():
		c.queue_free()
	_tables_box.add_child(_table_map())
	var busy: Array = _service.busy_tables()
	if busy.is_empty():
		_tables_box.add_child(UiStyle.label("No guests right now. New guests sit at clean (wiped) tables.", 18, UiStyle.MUTED))
		return
	for t: Dictionary in busy:
		var n: int = t.number
		if _map_selected > 0 and n != _map_selected:
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL_LIGHT, 8, 1, UiStyle.LINE, 12))
		_tables_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UiStyle.label("Table %d  ·  %d guests  ·  %s" % [n, t.guests, _service.state_text(t)], 20, UiStyle.ACCENT))
		var unrung: Array = _service.unrung(n)
		var tab: Array = _service.tab_items(n)
		if t.get("order", []).is_empty():
			info.add_child(UiStyle.label("Go to the table and take their order (E).", 16, UiStyle.MUTED))
		if not unrung.is_empty():
			info.add_child(UiStyle.label("On your pad, not tapped in: " + _service.summary(unrung), 16, UiStyle.BAD))
		for m: MenuItem in tab:
			info.add_child(UiStyle.label("%s   %s" % [m.display_name, UiStyle.money(m.price)], 16, UiStyle.TEXT))
		info.add_child(UiStyle.label("Tab: " + UiStyle.money(_service.tab_total(n)), 18))
		# Does the bill match what they actually had?
		if unrung.is_empty() and not tab.is_empty():
			var chk: Dictionary = _service.tab_check(n)
			var parts: PackedStringArray = []
			if not chk.extra.is_empty():
				parts.append("charged but not ordered: " + _service.summary(chk.extra))
			if not chk.missing.is_empty():
				parts.append("ordered but not charged: " + _service.summary(chk.missing))
			if not parts.is_empty():
				info.add_child(UiStyle.label("Wrong bill - " + "; ".join(parts) + "  ->  Fix the bill", 16, UiStyle.BAD))
		var buttons := VBoxContainer.new()
		buttons.add_theme_constant_override("separation", 6)
		row.add_child(buttons)
		var ring := Button.new()
		ring.text = "Tap in the order" if unrung.size() > 0 else "Order entered"
		ring.disabled = unrung.is_empty()
		ring.custom_minimum_size = Vector2(240, 48)
		ring.pressed.connect(_entry_open.bind(n))
		buttons.add_child(ring)
		var bill := Button.new()
		var why: String = _service.bill_blocker(n)
		bill.text = "Print bill  " + UiStyle.money(_service.tab_total(n))
		bill.disabled = why != ""
		bill.tooltip_text = why if why != "" else "The bill goes in your bag"
		bill.custom_minimum_size = Vector2(240, 48)
		bill.pressed.connect(func() -> void:
			var msg: String = _service.print_bill(n)
			if not msg.begins_with("Bill"):
				Snd.play(&"pos_error")
			_status(_tables_status, msg, UiStyle.GOOD if msg.begins_with("Bill") else UiStyle.BAD))
		buttons.add_child(bill)
		var fix := Button.new()
		fix.text = "Fix the bill"
		fix.tooltip_text = "Void wrong lines or add missing drinks; a bill already printed is cancelled"
		fix.custom_minimum_size = Vector2(240, 44)
		fix.disabled = tab.is_empty() and unrung.is_empty()
		fix.pressed.connect(_fix_open.bind(n))
		buttons.add_child(fix)
		if why != "" and why != "Bill already printed":
			buttons.add_child(UiStyle.label(why, 14, UiStyle.MUTED))


func _build_stock() -> Control:
	var page := VBoxContainer.new()
	page.name = "Stock"
	page.add_theme_constant_override("separation", 10)
	_stock_status = UiStyle.label("", 16, UiStyle.MUTED)
	_stock_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_stock_status)
	_order_feedback = UiStyle.label("", 18, UiStyle.GOOD)
	page.add_child(_order_feedback)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_stock_grid = GridContainer.new()
	_stock_grid.columns = 7
	_stock_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stock_grid.add_theme_constant_override("h_separation", 18)
	_stock_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_stock_grid)
	return page


func _build_report() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Report"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_report_box = VBoxContainer.new()
	_report_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_report_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_report_box)
	return scroll


# --- Refresh ----------------------------------------------------------------------

func _refresh() -> void:
	if not visible:
		return
	_cash_label.text = "Cash drawer  " + UiStyle.money(_economy.money)
	match _tabs.current_tab:
		0:
			if _entry_table > 0:
				_refresh_entry()
			else:
				_refresh_tables()
		1: _refresh_sell()
		2: _refresh_stock()
		3: _refresh_report()
		4: _refresh_business()


func _refresh_sell() -> void:
	# Only categories that have drinks on the menu.
	var used := {}
	for m: MenuItem in _economy.menu:
		used[m.category] = true
	if not used.has(_category) and not used.is_empty():
		_category = used.keys().min()
	for i in _category_buttons.size():
		_category_buttons[i].visible = used.has(i)
		_category_buttons[i].button_pressed = i == _category
	for c in _menu_grid.get_children():
		c.queue_free()
	for m: MenuItem in _economy.menu:
		if m.category != _category:
			continue
		var b := Button.new()
		b.text = "%s\n%s" % [m.display_name, UiStyle.money(m.price)]
		b.custom_minimum_size = Vector2(200, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# Out of stock (taking what is already on the ticket into account)?
		var test: Array[MenuItem] = _ticket.duplicate()
		test.append(m)
		var missing: PackedStringArray = _economy.missing_for(test)
		b.disabled = not missing.is_empty() or not _sold(m)
		if not _sold(m):
			b.text = "%s\nLocked: %s" % [m.display_name, Gm.g().licence_for(m)]
		b.tooltip_text = _recipe_text(m) + ("\nOut of: " + ", ".join(missing) if not missing.is_empty() else "")
		b.pressed.connect(_add_to_ticket.bind(m))
		_menu_grid.add_child(b)
	_ticket_list.clear()
	var total := 0.0
	for m in _ticket:
		_ticket_list.add_item("%s   %s" % [m.display_name, UiStyle.money(m.price)])
		total += m.price
	_total_label.text = "Total  " + UiStyle.money(total)
	_charge_button.text = "Charge " + UiStyle.money(total)
	_charge_button.disabled = _ticket.is_empty()


func _refresh_stock() -> void:
	var free_spots: int = _economy.free_delivery_spots().size()
	_stock_status.text = "Orders are paid from the cash drawer and delivered to the left end of the counter (%d free spot%s). Shelve bottles on the back bar; the register counts units on shelves, counters, in your hands and in your bag." % [free_spots, "" if free_spots == 1 else "s"]
	for c in _stock_grid.get_children():
		c.queue_free()
	for h in ["Item", "Units", "Servings left", "Unit", "Unit cost", "", ""]:
		_stock_grid.add_child(UiStyle.label(h, 15, UiStyle.MUTED))
	var last_cat := -1
	for s: StockItem in _economy.stock:
		if s.category != last_cat:
			last_cat = s.category
			for i in 7:
				_stock_grid.add_child(UiStyle.label(STOCK_CATEGORIES[s.category] if i == 0 else "", 18, UiStyle.ACCENT))
		var units: int = _economy.units(s.id)
		var servings: int = _economy.servings(s.id)
		var low := units <= s.low_units
		_stock_grid.add_child(UiStyle.label(s.display_name, 17, UiStyle.BAD if units == 0 else UiStyle.TEXT))
		_stock_grid.add_child(UiStyle.label(str(units), 17, UiStyle.BAD if low else UiStyle.TEXT))
		_stock_grid.add_child(UiStyle.label("%d x %s" % [servings, s.serving_name], 16, UiStyle.MUTED))
		_stock_grid.add_child(UiStyle.label(s.unit_name, 16, UiStyle.MUTED))
		_stock_grid.add_child(UiStyle.label(UiStyle.money(s.unit_cost), 16))
		var can: int = _economy.max_order(s.id)
		for qty in [1, 6]:
			var b := Button.new()
			b.text = "Order %d" % qty
			b.disabled = can < qty or (s.category in [1, 2] and not Gm.g().has("alcohol"))
			if s.category in [1, 2] and not Gm.g().has("alcohol"):
				b.tooltip_text = "Needs the alcohol licence (Business)"
			b.tooltip_text = "%d x %s for %s" % [qty, s.unit_name, UiStyle.money(qty * s.unit_cost)]
			b.pressed.connect(_order.bind(s, qty))
			_stock_grid.add_child(b)


func _refresh_report() -> void:
	for c in _report_box.get_children():
		c.queue_free()
	var e := _economy
	var rows := [
		["Cash in drawer", UiStyle.money(e.money)],
		["Takings (sales)", UiStyle.money(e.revenue)],
		["Spent on stock", UiStyle.money(-e.spent)],
		["Result", UiStyle.money(e.revenue - e.spent)],
		["Drinks sold", str(e.drinks_sold)],
		["Your tips", UiStyle.money(e.tips)],
		["Service rating", "%.1f / 5  (%d tables)" % [e.average_rating(), e.ratings.size()] if not e.ratings.is_empty() else "no tables paid yet"],
		["Stock value (at cost)", UiStyle.money(e.stock_value())],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	for r in rows:
		grid.add_child(UiStyle.label(r[0], 18, UiStyle.MUTED))
		grid.add_child(UiStyle.label(r[1], 20))
	_report_box.add_child(grid)
	_report_wallet()

	_report_box.add_child(UiStyle.label("Best sellers", 20, UiStyle.ACCENT))
	var best: Array = e.sold_by_item.keys()
	best.sort_custom(func(a: String, b: String) -> bool: return e.sold_by_item[a] > e.sold_by_item[b])
	if best.is_empty():
		_report_box.add_child(UiStyle.label("Nothing sold yet.", 16, UiStyle.MUTED))
	for name: String in best.slice(0, 5):
		_report_box.add_child(UiStyle.label("%dx  %s" % [e.sold_by_item[name], name], 17))

	_report_box.add_child(UiStyle.label("Transactions", 20, UiStyle.ACCENT))
	var ledger: Array = e.ledger
	if ledger.is_empty():
		_report_box.add_child(UiStyle.label("No transactions yet.", 16, UiStyle.MUTED))
	for i in range(ledger.size() - 1, maxi(-1, ledger.size() - 31), -1):
		var t: Dictionary = ledger[i]
		var color := UiStyle.GOOD if t.amount >= 0.0 else UiStyle.BAD
		_report_box.add_child(UiStyle.label("%s   %-6s  %10s   %s" % [t.time, t.kind, UiStyle.money(t.amount), t.text], 16, color))


# --- Actions ----------------------------------------------------------------------

func _add_to_ticket(m: MenuItem) -> void:
	_ticket.append(m)
	_sell_status.text = ""
	_refresh()


func _remove_line() -> void:
	var sel := _ticket_list.get_selected_items()
	var idx := sel[0] if not sel.is_empty() else _ticket.size() - 1
	if idx >= 0 and idx < _ticket.size():
		_ticket.remove_at(idx)
	_refresh()


func _clear_ticket() -> void:
	_ticket.clear()
	_refresh()


func _charge() -> void:
	var total := 0.0
	for m in _ticket:
		total += m.price
	var missing: PackedStringArray = _economy.missing_for(_ticket)
	if not missing.is_empty():
		_status(_sell_status, "Not enough stock: " + ", ".join(missing), UiStyle.BAD)
		return
	if _economy.sell(_ticket):
		Snd.play(&"till")
		_status(_sell_status, "Paid %s - %d drink%s" % [UiStyle.money(total), _ticket.size(), "" if _ticket.size() == 1 else "s"], UiStyle.GOOD)
		_ticket.clear()
		_refresh()


func _order(s: StockItem, qty: int) -> void:
	var got: int = _economy.order(s.id, qty)
	if got > 0:
		var where := " - on the counter's left end" if s.item else ""
		_status(_order_feedback, "Ordered %d x %s for %s%s" % [got, s.display_name, UiStyle.money(got * s.unit_cost), where], UiStyle.GOOD)
	else:
		_status(_order_feedback, "Can't order: not enough cash or no free delivery spot", UiStyle.BAD)


func _status(label: Label, text: String, color: Color) -> void:
	label.text = text
	label.add_theme_color_override("font_color", color)


func _recipe_text(m: MenuItem) -> String:
	var parts: PackedStringArray = []
	for id in m.recipe:
		var s: StockItem = _economy.get_stock(id)
		parts.append("%d x %s %s" % [m.recipe[id], s.serving_name if s else "", s.display_name if s else String(id)])
	return "Uses: " + ", ".join(parts)


# --- Wallet ---------------------------------------------------------------------

func _report_wallet() -> void:
	var w := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if w == null:
		return
	_report_box.add_child(UiStyle.label("Your wallet", 20, UiStyle.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	for r in [["Cash in the wallet", Wallet.text(w.total())], ["Float (keep for change)", Wallet.text(w.float_cents)],
			["Your tips", Wallet.text(w.tips)], ["Takings to drop in the drawer", Wallet.text(w.droppable())]]:
		grid.add_child(UiStyle.label(r[0], 18, UiStyle.MUTED))
		grid.add_child(UiStyle.label(r[1], 20))
	_report_box.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_report_box.add_child(row)
	var drop := Button.new()
	drop.text = "Drop %s into the drawer" % Wallet.text(w.droppable())
	drop.disabled = w.droppable() <= 0
	drop.custom_minimum_size = Vector2(300, 48)
	drop.pressed.connect(_drop_takings)
	row.add_child(drop)
	for note in [5000, 2000, 1000]:
		var b := Button.new()
		b.text = "Change a %s note" % Wallet.denom_text(note)
		b.disabled = w.count(note) == 0
		b.tooltip_text = "Swap it for smaller notes and coins from the drawer"
		b.custom_minimum_size = Vector2(190, 48)
		b.pressed.connect(_break_note.bind(note))
		row.add_child(b)


func _drop_takings() -> void:
	var w := get_tree().get_first_node_in_group(&"wallet") as Wallet
	var got := w.take_amount(w.droppable())
	if got <= 0:
		return
	w.takings = maxi(0, w.takings - got)
	w.changed.emit()
	_economy.deposit(got / 100.0)
	Snd.play(&"till")
	_refresh()


## A note from the wallet for small notes and coins from the drawer: one of
## each smaller piece first, so there is always something to give change with.
func _break_note(note: int) -> void:
	var w := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if not w.take(note):
		return
	var left := note
	for d in Wallet.DENOMS:
		if d < note and left >= d:
			w.add(d)
			left -= d
	var rest := Wallet.breakdown(left)
	for d in rest:
		w.add(d, rest[d])
	Snd.play(&"till")
	_refresh()


func _sold(m: MenuItem) -> bool:
	return Gm.g().sells(m)


# --- Staff PIN lock ---------------------------------------------------------------

const STAFF_PIN := "1234"
var _lock: Control
var _pin_label: Label
var _pin := ""
var _last_used := -999.0


## Like a real POS: the screen is locked until you key in your staff code.
func _build_lock(screen: Control) -> void:
	_lock = PanelContainer.new()
	_lock.add_theme_stylebox_override("panel", UiStyle.box(Color(0.06, 0.06, 0.07, 0.98), 12, 0, UiStyle.LINE, 18))
	_lock.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lock.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.add_child(_lock)
	var center := CenterContainer.new()
	_lock.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	center.add_child(col)
	col.add_child(UiStyle.label("Bar POS  ·  staff login", 26, UiStyle.ACCENT))
	_pin_label = UiStyle.label("", 34)
	_pin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_pin_label)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK"]:
		var b := Button.new()
		b.text = k
		b.custom_minimum_size = Vector2(92, 60)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(_pin_key.bind(k))
		grid.add_child(b)
	var note := UiStyle.label("Sticky note on the screen: \"staff code 1234\"", 15, Color(0.95, 0.85, 0.4))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(note)
	_lock.visible = true


func _pin_key(k: String) -> void:
	match k:
		"C":
			_pin = ""
		"OK":
			if _pin == STAFF_PIN:
				_lock.visible = false
				Snd.play(&"pos_beep")
				_last_used = Time.get_ticks_msec() / 1000.0
				_refresh()
			else:
				Snd.play(&"pos_error")
			_pin = ""
		_:
			if _pin.length() < 4:
				_pin += k
				Snd.play(&"pos_beep", null, -4.0)
			if _pin == STAFF_PIN:
				_pin_key("OK")
				return
	_refresh_lock()


func _refresh_lock() -> void:
	if _pin_label:
		_pin_label.text = "●".repeat(_pin.length()) + "○".repeat(4 - _pin.length())


# --- Business: licences, upgrades, closing the day ---------------------------------

var _biz_box: VBoxContainer


func _build_business() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Business"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_biz_box = VBoxContainer.new()
	_biz_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_biz_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_biz_box)
	return scroll


func _refresh_business() -> void:
	for c in _biz_box.get_children():
		c.queue_free()
	_biz_box.add_child(UiStyle.label("Day %d  ·  %s  ·  Level %d  (%d / %d XP)" % [Gm.g().day, Gm.g().clock_text(), Gm.g().level, Gm.g().xp, Gm.g().xp_for(Gm.g().level)], 22, UiStyle.ACCENT))
	_biz_box.add_child(UiStyle.label("Next goal: " + Gm.g().career_goal(), 17, UiStyle.GOOD))
	# Opening the café for the day.
	if Gm.g().day_running and not Gm.g().is_closing():
		var open_row := HBoxContainer.new()
		open_row.add_theme_constant_override("separation", 12)
		var open_btn := Button.new()
		open_btn.custom_minimum_size = Vector2(380, 60)
		open_btn.add_theme_font_size_override("font_size", 22)
		if Gm.g().cafe_open:
			open_btn.text = "The café is OPEN"
			open_btn.disabled = true
			open_row.add_child(open_btn)
			open_row.add_child(UiStyle.label("Open until %02d:00" % Gm.g().close_hour(), 16, UiStyle.GOOD))
		else:
			open_btn.text = "Open the café"
			open_btn.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOOD.darkened(0.5), 8, 1, UiStyle.GOOD))
			open_btn.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.GOOD.darkened(0.35), 8, 1, UiStyle.GOOD))
			open_btn.pressed.connect(func() -> void:
				Gm.g().open_cafe()
				Snd.play(&"pos_beep")
				_refresh())
			open_row.add_child(open_btn)
			open_row.add_child(UiStyle.label("CLOSED - the clock starts and guests come in once you open", 16, UiStyle.BAD))
		_biz_box.add_child(open_row)
	# Close the day.
	var close_row := HBoxContainer.new()
	close_row.add_theme_constant_override("separation", 12)
	var why: String = Gm.g().close_blocker()
	var close_btn := Button.new()
	close_btn.text = "Close the day  (cash-up, report, save)"
	close_btn.custom_minimum_size = Vector2(380, 54)
	close_btn.disabled = why != ""
	close_btn.pressed.connect(func() -> void:
		Snd.play(&"till")
		close()
		var report: Dictionary = Gm.g().end_day()
		get_tree().call_group(&"day_summary_ui", &"show_report", report))
	close_row.add_child(close_btn)
	close_row.add_child(UiStyle.label(why, 16, UiStyle.MUTED))
	_biz_box.add_child(close_row)
	_skills_section()
	_biz_box.add_child(UiStyle.label("Licences and upgrades", 20, UiStyle.ACCENT))
	for id in Gm.g().UPGRADES:
		var u: Dictionary = Gm.g().UPGRADES[id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL_LIGHT, 8, 1, UiStyle.GOOD.darkened(0.3) if Gm.g().has(id) else UiStyle.LINE, 12))
		_biz_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UiStyle.label("%s   %s" % [u.name, UiStyle.money(float(u.price))], 19, UiStyle.TEXT))
		info.add_child(UiStyle.label(u.text, 15, UiStyle.MUTED))
		var blocker: String = Gm.g().can_buy(id)
		var b := Button.new()
		b.text = "Owned" if Gm.g().has(id) else ("Buy" if blocker == "" else blocker)
		b.disabled = blocker != ""
		b.custom_minimum_size = Vector2(220, 48)
		b.pressed.connect(func() -> void:
			if Gm.g().buy(id):
				Snd.play(&"till")
				_refresh())
		row.add_child(b)


## Training the waiter: faster on their feet, at the coffee machine, at the
## fridge and the washer. Paid from the drawer, three levels each.
func _skills_section() -> void:
	_biz_box.add_child(UiStyle.label("Your skills  (training, paid from the drawer)", 20, UiStyle.ACCENT))
	for id in Gm.g().SKILLS:
		var sk: Dictionary = Gm.g().SKILLS[id]
		var lvl: int = Gm.g().skill(id)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.PANEL_LIGHT, 8, 1, UiStyle.LINE, 12))
		_biz_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		card.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var stars := "●".repeat(lvl) + "○".repeat(Gm.g().SKILL_MAX - lvl)
		info.add_child(UiStyle.label("%s   %s" % [sk.name, stars], 19, UiStyle.TEXT))
		info.add_child(UiStyle.label(sk.text, 15, UiStyle.MUTED))
		var blocker: String = Gm.g().can_train(id)
		var b := Button.new()
		b.text = "Maxed" if lvl >= Gm.g().SKILL_MAX else ("Train  %s" % UiStyle.money(float(Gm.g().skill_price(id))) if blocker == "" else blocker)
		b.disabled = blocker != ""
		b.custom_minimum_size = Vector2(220, 48)
		b.pressed.connect(func() -> void:
			if Gm.g().train(id):
				Snd.play(&"till")
				_refresh())
		row.add_child(b)


# --- Floor plan -------------------------------------------------------------------

var _map_selected := 0
const STATE_COLORS := [Color(0.25, 0.28, 0.25), Color(0.85, 0.6, 0.2), Color(0.35, 0.55, 0.85), Color(0.85, 0.35, 0.3),
	Color(0.55, 0.45, 0.75), Color(0.35, 0.75, 0.4), Color(0.45, 0.45, 0.5)]


## The room seen from above: every table where it really stands, coloured by
## what its guests are doing. Click one to show only that table below.
func _table_map() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.12, 0.1, 0.09), 8, 1, UiStyle.LINE, 8))
	var area := Control.new()
	area.custom_minimum_size = Vector2(0, 190)
	area.clip_contents = true
	panel.add_child(area)
	var bar := ColorRect.new()
	bar.color = Color(0.4, 0.33, 0.25)
	bar.position = Vector2(_map_x(-3.4), _map_y(-0.6))
	bar.size = Vector2(_map_x(1.3) - _map_x(-3.4), 12)
	area.add_child(bar)
	var bar_label := UiStyle.label("bar", 12, UiStyle.MUTED)
	bar_label.position = bar.position + Vector2(4, 12)
	area.add_child(bar_label)
	for node in get_tree().get_nodes_in_group(&"guest_tables"):
		var gt := node as GuestTable
		var n := gt.table_number
		var t: Dictionary = _service.tables.get(n, {})
		var state: int = t.get("state", 0)
		var b := Button.new()
		var label := "%d" % n
		if state != 0:
			label += "\n" + _service.state_text(t)
		if _service.unrung(n).size() > 0:
			label += "\n! tap in"
		b.text = label
		b.add_theme_font_size_override("font_size", 13)
		var c: Color = STATE_COLORS[state] if state < STATE_COLORS.size() else UiStyle.LINE
		var sel := n == _map_selected
		b.add_theme_stylebox_override("normal", UiStyle.box(c.darkened(0.35), 30, 3 if sel else 1, Color.WHITE if sel else c, 4))
		b.add_theme_stylebox_override("hover", UiStyle.box(c.darkened(0.15), 30, 2, c, 4))
		b.size = Vector2(118, 54)
		b.position = Vector2(_map_x(gt.global_position.x) - 59, _map_y(gt.global_position.z) - 27)
		b.pressed.connect(func() -> void:
			_map_selected = 0 if _map_selected == n else n
			Snd.play(&"pos_beep", null, -4.0)
			_refresh())
		area.add_child(b)
	return panel


## Room x -6.5..5.5 m and z -7.2..0 m onto the map strip.
func _map_x(x: float) -> float:
	return (x + 6.5) / 12.0 * (size_hint_width() - 40.0) + 20.0


func _map_y(z: float) -> float:
	return (z + 7.2) / 7.2 * 150.0 + 14.0


func size_hint_width() -> float:
	return maxf(_root.size.x - 160.0, 900.0)
