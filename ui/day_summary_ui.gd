class_name DaySummaryUI
extends CanvasLayer
## The end-of-day report (after "Close the day" at the register): takings, tips,
## tables, rating, goals ticked off, XP and level, money in the bank, the next
## career goal. Then: next day (the bar reopens, everything saved) or main menu.

var _root := Control.new()
var _box: VBoxContainer
## The report scrolls; the buttons under it always stay on screen.
var _scroll: ScrollContainer
var _buttons: HBoxContainer


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"day_summary_ui")
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(UiStyle.BG, 12, 2, UiStyle.ACCENT.darkened(0.4), 28))
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	panel.add_child(outer)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_box)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 16)
	outer.add_child(_buttons)
	for spec in [["Next day  ▶", _next_day], ["Main menu", _menu]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(280, 58)
		b.add_theme_font_size_override("font_size", 22)
		if spec[0].begins_with("Next"):
			b.add_theme_stylebox_override("normal", UiStyle.box(UiStyle.GOOD.darkened(0.5), 8, 1, UiStyle.GOOD))
			b.add_theme_stylebox_override("hover", UiStyle.box(UiStyle.GOOD.darkened(0.35), 8, 1, UiStyle.GOOD))
		b.pressed.connect(spec[1])
		_buttons.add_child(b)
	visible = false


func show_report(r: Dictionary) -> void:
	for c in _box.get_children():
		c.queue_free()
	_box.add_child(UiStyle.label("Day %d closed" % int(r.day), 32, UiStyle.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 4  # two stats per row, to leave room for drinks and reviews
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 6)
	var ratings: Array = r.get("ratings", [])
	var rows := [
		["Takings", UiStyle.money(float(r.get("takings", 0.0)))],
		["Tips", UiStyle.money(float(r.get("tips", 0.0)))],
		["Tables served", str(r.get("tables", 0))],
		["Drinks served", str(r.get("served", 0))],
		["Average rating", "%.1f ★" % float(r.rating) if not ratings.is_empty() else "-"],
		["Walk-outs", str(r.get("walkouts", 0))],
		["Broken", str(r.get("broken", 0))],
		["XP today", "+%d" % int(r.get("xp", 0))],
		["Money in the bank", UiStyle.money(float(r.money))],
		["Best streak", "x%d" % int(r.get("best_streak", 0))],
		["Reputation", "%.1f ★ (%+.2f)" % [float(r.get("reputation", 3.0)), float(r.get("reputation_change", 0.0))]],
		["Weather", String(r.get("weather", "-"))],
	]
	for row in rows:
		grid.add_child(UiStyle.label(row[0], 18, UiStyle.MUTED))
		grid.add_child(UiStyle.label(row[1], 20))
	_box.add_child(grid)
	# Top drinks of the shift.
	var top: Array = r.get("top_drinks", [])
	_box.add_child(UiStyle.label("Top drinks", 20, UiStyle.ACCENT))
	if top.is_empty():
		_box.add_child(UiStyle.label("No drinks served today.", 17, UiStyle.MUTED))
	for i in top.size():
		_box.add_child(UiStyle.label("%d.  %s  ×%d" % [i + 1, top[i][0], int(top[i][1])], 18, [UiStyle.ACCENT, UiStyle.TEXT, UiStyle.MUTED][mini(i, 2)]))
	# What the guests said.
	var reviews: Array = r.get("reviews", [])
	_box.add_child(UiStyle.label("Guest reviews  (%d)" % reviews.size(), 20, UiStyle.ACCENT))
	if reviews.is_empty():
		_box.add_child(UiStyle.label("No reviews yet.", 17, UiStyle.MUTED))
	for rv: Dictionary in reviews.slice(maxi(0, reviews.size() - 5)):
		var stars := float(rv.get("stars", 0.0))
		var l := UiStyle.label("%s  %s - \"%s\"" % [_stars(stars), rv.get("who", "Guest"), rv.get("text", "")], 16,
				UiStyle.GOOD if stars >= 4.0 else (UiStyle.TEXT if stars >= 3.0 else UiStyle.BAD))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 600
		_box.add_child(l)
	if reviews.size() > 5:
		_box.add_child(UiStyle.label("...and %d more" % (reviews.size() - 5), 15, UiStyle.MUTED))
	_box.add_child(UiStyle.label("Goals  (%d / %d)" % [int(r.goals_done), (r.goals as Array).size()], 20, UiStyle.ACCENT))
	for g: Dictionary in r.goals:
		_box.add_child(UiStyle.label(("✔  " if g.done else "✘  ") + g.text, 18, UiStyle.GOOD if g.done else UiStyle.BAD))
	var bar := ProgressBar.new()
	bar.max_value = int(r.xp_next)
	bar.value = int(r.xp)
	bar.show_percentage = false
	bar.custom_minimum_size.y = 14
	_box.add_child(UiStyle.label("Level %d  ·  %d / %d XP" % [int(r.level), int(r.xp), int(r.xp_next)], 18))
	_box.add_child(bar)
	_box.add_child(UiStyle.label("Next: " + Gm.g().career_goal(), 17, UiStyle.GOOD))
	_box.add_child(UiStyle.label("Game saved." if Gm.g().career else "Quick play: not saved.", 15, UiStyle.MUTED))
	# Fit the screen: the report scrolls if it is taller than the window.
	var screen_h := get_viewport().get_visible_rect().size.y
	var max_h := maxf(240.0, screen_h - 230.0)
	_scroll.custom_minimum_size = Vector2(760, max_h)
	_scroll.scroll_vertical = 0
	visible = true
	_fit_height.call_deferred(max_h)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## As tall as the report, but never taller than the screen allows.
func _fit_height(max_h: float) -> void:
	await get_tree().process_frame
	_scroll.custom_minimum_size.y = minf(_box.get_combined_minimum_size().y, max_h)


static func _stars(s: float) -> String:
	var full := int(s)
	var half := s - full >= 0.5
	return "★".repeat(full) + ("½" if half else "") + "☆".repeat(5 - full - (1 if half else 0))


func _next_day() -> void:
	get_tree().paused = false
	Gm.g().prepare_next_day()
	get_tree().reload_current_scene()


func _menu() -> void:
	get_tree().paused = false
	Gm.music().stop(0.5)
	get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")
