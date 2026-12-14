class_name RecipeBookUI
extends CanvasLayer
## The bar's recipe book (B, or E on the book by the register): every drink on
## the menu with its price, the right glass, the exact measures and how to make
## it here (which machine, bottle or fridge each ingredient comes from).
## Built from the Economy's menu and stock, so new recipes appear by themselves.

const CATEGORIES := ["Coffee", "Wine", "Spirits", "Cocktails", "Soft drinks"]
const GLASS_NAMES := {
	"cup": "coffee cup", "wine_glass": "wine glass", "brandy_glass": "brandy snifter", "cocktail_glass": "cocktail glass",
	"highball_glass": "highball glass", "tumbler": "tumbler", "shot_glass": "shot glass", "champagne_flute": "champagne flute",
}
## How each coffee is made on this bar's equipment.
const COFFEE_METHOD := {
	"Espresso": ["Unlock a portafilter, knock out the old puck.", "Grinder: single dose (it levels the coffee).",
		"Lock it in, a cup under the spouts, start the shot (15 s)."],
	"Double espresso": ["Grinder: double dose, lock it in.", "One cup under the spouts, start the shot."],
	"Americano": ["Make an espresso.", "Put the cup under the hot water tap (middle of the machine)."],
	"Cappuccino": ["Make an espresso in a cup.", "Milk machine: \"For a cappuccino\" (125 ml foam)."],
	"Caffe latte": ["Espresso into a coffee cup (same cup as a cappuccino).", "Milk machine: \"For a caffe latte\" (250 ml hot milk)."],
	"Irish coffee": ["Espresso into a brandy snifter.", "Pour the Irish whiskey and the syrup (F).",
		"Milk from the fridge on top (125 ml)."],
	"Espresso martini": ["Espresso into a cocktail glass.", "Pour vodka, coffee liqueur and syrup (F)."],
}

var _root := Control.new()
var _index: VBoxContainer
var _page: VBoxContainer
var _economy: Node
var _category := 0
var _cat_buttons: Array[Button] = []


func _ready() -> void:
	layer = 6
	add_to_group(&"recipe_book_ui")
	_economy = get_node_or_null(^"/root/Economy")
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("recipe_book"):
		if visible:
			close()
		elif not _other_window_open():
			open()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()


func _other_window_open() -> bool:
	for g in [&"register_ui", &"bag_ui", &"payment_ui"]:
		for n in get_tree().get_nodes_in_group(g):
			if (n as CanvasLayer).visible:
				return true
	return false


func open() -> void:
	visible = true
	Snd.play(&"pad")
	_show_category(_category)
	get_tree().call_group(&"player", &"set_ui_open", true)


func close() -> void:
	if not visible:
		return
	visible = false
	Snd.play(&"pad", null, -6.0)
	get_tree().call_group(&"player", &"set_ui_open", false)
	get_tree().call_group(&"player", &"release_focus")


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
		margin.add_theme_constant_override("margin_" + side, 60)
	_root.add_child(margin)
	# Leather cover with two paper pages.
	var cover := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.28, 0.12, 0.07)
	csb.set_corner_radius_all(10)
	csb.content_margin_left = 16
	csb.content_margin_right = 16
	csb.content_margin_top = 14
	csb.content_margin_bottom = 16
	csb.shadow_color = Color(0, 0, 0, 0.5)
	csb.shadow_size = 14
	cover.add_theme_stylebox_override("panel", csb)
	margin.add_child(cover)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	cover.add_child(col)
	var head := HBoxContainer.new()
	head.add_child(UiStyle.label("Recipe book", 28, Color(0.95, 0.82, 0.55)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	for i in CATEGORIES.size():
		var b := Button.new()
		b.text = CATEGORIES[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(120, 40)
		b.pressed.connect(_show_category.bind(i))
		head.add_child(b)
		_cat_buttons.append(b)
	var close_btn := Button.new()
	close_btn.text = "Close  (B / Esc)"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	col.add_child(head)
	var pages := HBoxContainer.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.add_theme_constant_override("separation", 6)
	col.add_child(pages)
	var left := _paper()
	left.size_flags_stretch_ratio = 0.55
	pages.add_child(left)
	var ls := ScrollContainer.new()
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(ls)
	_index = VBoxContainer.new()
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index.add_theme_constant_override("separation", 4)
	ls.add_child(_index)
	var right := _paper()
	pages.add_child(right)
	var rs := ScrollContainer.new()
	rs.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(rs)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	rs.add_child(_page)


func _paper() -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.93, 0.85)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	p.add_theme_stylebox_override("panel", sb)
	return p


func _ink(text: String, size := 18, color := Color(0.16, 0.12, 0.1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _show_category(i: int) -> void:
	_category = i
	for k in _cat_buttons.size():
		_cat_buttons[k].button_pressed = k == i
	for c in _index.get_children():
		c.queue_free()
	var first: MenuItem = null
	for m: MenuItem in _economy.menu:
		if m.category != i:
			continue
		if first == null:
			first = m
		var b := Button.new()
		b.text = "%s   %s" % [m.display_name, UiStyle.money(m.price)]
		if Gm.g() and not Gm.g().sells(m):
			b.text += "   (locked: %s)" % Gm.g().licence_for(m)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		b.add_theme_color_override("font_color", Color(0.2, 0.14, 0.1))
		b.add_theme_color_override("font_hover_color", Color(0.55, 0.25, 0.1))
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void:
			Snd.play(&"paper", null, -8.0)
			_show_recipe(m))
		_index.add_child(b)
	if first:
		_show_recipe(first)


func _show_recipe(m: MenuItem) -> void:
	for c in _page.get_children():
		c.queue_free()
	_page.add_child(_ink(m.display_name, 30, Color(0.35, 0.12, 0.06)))
	_page.add_child(_ink("%s  ·  %s" % [CATEGORIES[m.category], UiStyle.money(m.price)], 17, Color(0.4, 0.33, 0.28)))
	if m.serve_bottle:
		_page.add_child(_ink("Serve the sealed bottle at the table (carry it by hand), with glasses.", 19))
	elif not m.glasses.is_empty():
		var names: PackedStringArray = []
		for g in m.glasses:
			names.append(GLASS_NAMES.get(g, g))
		var alt := "" if names.size() == 1 else "  (also: %s)" % ", ".join(names.slice(1))
		_page.add_child(_ink("Glass: %s%s" % [names[0], alt], 19))
	_page.add_child(_ink("Ingredients", 22, Color(0.35, 0.12, 0.06)))
	for id in m.recipe:
		_page.add_child(_ink("  •  " + _ingredient(id, m.recipe[id]), 19))
	_page.add_child(_ink("Method", 22, Color(0.35, 0.12, 0.06)))
	var steps: Array = COFFEE_METHOD.get(m.display_name, _bar_method(m))
	for i in steps.size():
		_page.add_child(_ink("%d.  %s" % [i + 1, steps[i]], 18))
	_page.add_child(_ink("Serve it on a tray%s.  Guests drink it in about %d min." % [
		" with a glass of water" if m.category == 0 else "", maxi(1, roundi(m.drink_minutes))], 16, Color(0.4, 0.33, 0.28)))


func _ingredient(id: StringName, n: int) -> String:
	if id == &"hot_water":
		return "hot water (machine tap)"
	var s: StockItem = _economy.get_stock(id)
	if s == null:
		return String(id)
	if id == &"coffee_beans":
		return "%d dose%s of espresso" % [n, "" if n == 1 else "s"]
	var where := "fridge" if s.item == null else "bottle"
	if id == &"milk":
		where = "fridge, or the milk machine for coffee"
	return "%s %s  (%s)" % [_amount(s, n), s.display_name.to_lower(), where]


func _amount(s: StockItem, n: int) -> String:
	if n == 1:
		return s.serving_name
	var ml := s.serving_ml * n
	return "%d x %s (%s)" % [n, s.serving_name, "%d cl" % (ml / 10) if ml < 1000 else "%.1f L" % (ml / 1000.0)]


## Steps for a drink poured at the bar.
func _bar_method(m: MenuItem) -> Array:
	var bottles: PackedStringArray = []
	var fridge: PackedStringArray = []
	for id in m.recipe:
		var s: StockItem = _economy.get_stock(id)
		if s == null:
			continue
		if s.item == null:
			fridge.append(s.display_name.to_lower())
		else:
			bottles.append(s.display_name.to_lower())
	var steps := ["Take a clean %s." % GLASS_NAMES.get(m.glasses[0] if not m.glasses.is_empty() else "", "glass")]
	if not bottles.is_empty():
		steps.append("Bottle in one hand, glass in the other: F pours one measure each of %s." % ", ".join(bottles))
	if not fridge.is_empty():
		steps.append("Fridge (under the counter): top up with %s." % ", ".join(fridge))
	if steps.size() == 1:
		steps.append("Pour it (F).")
	return steps
