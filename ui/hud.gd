extends CanvasLayer
## Crosshair + "E - action" prompt + hands display + short feedback messages,
## plus the cash drawer and tips (top right), the order board (top left: every
## table with guests and what they are waiting for), notifications (orders,
## deliveries, payments) under the order board, and a key hint line.
##   get_tree().call_group("hud", "notify", "Table 3 orders ...", "order")
## kinds: order, info, good, bad, warning.
## Any script can show a message with:
##   get_tree().call_group("hud", "show_message", "Espresso ready")

@export var interactor: Interactor
@export var hands: Hands

@onready var _crosshair: Crosshair = $Crosshair
@onready var _prompt: Label = $Prompt
@onready var _message: Label = $Message
@onready var _left_slot: Label = $HandsPanel/Left/Label
@onready var _right_slot: Label = $HandsPanel/Right/Label
@onready var _left_panel: PanelContainer = $HandsPanel/Left
@onready var _right_panel: PanelContainer = $HandsPanel/Right

var _message_tween: Tween
var _cash := Label.new()
var _tips := Label.new()
var _board := VBoxContainer.new()
var _feed := VBoxContainer.new()
var _board_timer := 0.0

const KIND_COLOR := {
	"order": Color(0.98, 0.8, 0.45), "info": Color(0.75, 0.85, 1.0), "good": Color(0.6, 0.92, 0.55),
	"bad": Color(1.0, 0.5, 0.45), "warning": Color(1.0, 0.72, 0.35),
}


func _ready() -> void:
	add_to_group("hud")
	_prompt.text = ""
	_message.modulate.a = 0.0
	if interactor:
		interactor.focus_changed.connect(_on_focus_changed)
	if hands:
		hands.changed.connect(_update_hands)
	_update_hands()
	_add_corner_labels()
	_add_board()
	_add_career()


func _add_board() -> void:
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_board.add_theme_constant_override("separation", 4)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_board)
	_feed.add_theme_constant_override("separation", 4)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_feed)


## A notification line under the order board; fades after a while.
func notify(text: String, kind := "info") -> void:
	# A soft chime so table events are noticed while busy at the machine.
	var now := Time.get_ticks_msec()
	if now - _last_alert_ms > 600:
		var snd: StringName = {"order": &"alert_order", "good": &"alert_good", "bad": &"alert_bad", "warning": &"alert_bad"}.get(kind, &"")
		if snd != &"":
			_last_alert_ms = now
			Snd.play(snd)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.06, 0.05, 0.045, 0.82), 6, 0, UiStyle.LINE, 8))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiStyle.label(text, 17, KIND_COLOR.get(kind, UiStyle.TEXT))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 430
	panel.add_child(l)
	_feed.add_child(panel)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).free()
	var tw := panel.create_tween()
	tw.tween_interval(9.0 if kind == "order" else 6.0)
	tw.tween_property(panel, "modulate:a", 0.0, 0.8)
	tw.tween_callback(panel.queue_free)


func refresh_hands() -> void:
	_update_hands()


func _refresh_board() -> void:
	var service := get_node_or_null(^"/root/Service")
	for c in _board.get_children():
		c.free()
	if service == null:
		return
	for t: Dictionary in service.busy_tables():
		# Only tables that need the waiter: once everything is served they just
		# sit and drink, and drop off the board.
		if not service.needs_attention(t):
			continue
		var mins := int((service.clock() - (t.get("ordered_at", t.seated_at) if t.state == 2 else t.seated_at)) / 60.0)
		var head := "Table %d  ·  %s" % [t.number, service.state_text(t)]
		if t.state == 2:
			head += "  ·  %d min" % mins
		var lines: PackedStringArray = [head]
		if t.state == 2:
			for i in t.order.size():
				if not t.served[i]:
					lines.append("   • %s" % (t.order[i] as MenuItem).display_name)
			if t.water_served < t.water_needed:
				lines.append("   • %d glass%s of water" % [t.water_needed - t.water_served, "" if t.water_needed - t.water_served == 1 else "es"])
			if service.unrung(t.number).size() > 0:
				lines.append("   ! not rung up on the register")
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.06, 0.05, 0.045, 0.72), 6, 1, UiStyle.ACCENT.darkened(0.4) if t.state in [1, 3, 5] else UiStyle.LINE, 8))
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(UiStyle.label("\n".join(lines), 16, UiStyle.ACCENT if t.state in [1, 3, 5] else UiStyle.TEXT))
		_board.add_child(panel)


func _add_corner_labels() -> void:
	_cash.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_cash.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_cash.add_theme_font_size_override("font_size", 24)
	_cash.add_theme_color_override("font_color", UiStyle.ACCENT)
	_cash.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_cash.add_theme_constant_override("outline_size", 6)
	_cash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cash)
	_tips.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	_tips.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tips.position.y += 34
	_tips.add_theme_font_size_override("font_size", 19)
	_tips.add_theme_color_override("font_color", UiStyle.GOOD)
	_tips.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_tips.add_theme_constant_override("outline_size", 5)
	_tips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tips)
	var economy := get_node_or_null("/root/Economy")
	if economy:
		economy.money_changed.connect(_on_money)
		_on_money(economy.money)
	var hint := Label.new()
	hint.text = "E  use / pick up / place / serve     F  pour (bottle or milk pitcher + cup)     Q  put in bag (pad, pen, bills)     Tab  bag     Esc  free mouse"
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	hint.add_theme_constant_override("outline_size", 4)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


func _on_money(money: float) -> void:
	_cash.text = "Cash drawer  " + UiStyle.money(money)


func _process(delta: float) -> void:
	_board_timer -= delta
	if _board_timer <= 0.0:
		_board_timer = 0.5
		_refresh_board()
		_refresh_wallet()
		_refresh_career()
	_refresh_hold()
	# Prompt can change while looking at the same object (e.g. "Brewing...").
	if interactor and interactor.current:
		_prompt.text = interactor.get_prompt_text()


func _on_focus_changed(target: Interactable) -> void:
	_crosshair.active = target != null
	_prompt.text = interactor.get_prompt_text() if target else ""


func _update_hands() -> void:
	var next := hands.next_slot() if hands else -1
	_fill(_left_panel, _left_slot, "L", hands.get_item(Hands.Slot.LEFT) if hands else null, next == Hands.Slot.LEFT)
	_fill(_right_panel, _right_slot, "R", hands.get_item(Hands.Slot.RIGHT) if hands else null, next == Hands.Slot.RIGHT)


func _fill(panel: PanelContainer, label: Label, side: String, item: HoldableItem, is_next: bool) -> void:
	label.text = "%s  %s" % [side, item.display_name() if item else "—"]
	# Dim empty hands; the hand that E will put down next is highlighted.
	panel.modulate = Color(1, 0.85, 0.55) if is_next else (Color(1, 1, 1, 0.9) if item else Color(1, 1, 1, 0.45))


func show_message(text: String, seconds := 2.0) -> void:
	_message.text = text
	if _message_tween:
		_message_tween.kill()
	_message.modulate.a = 1.0
	_message_tween = create_tween()
	_message_tween.tween_interval(seconds)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.4)


## Wallet (always on the waiter): cash and tips, under the drawer amount.
func _refresh_wallet() -> void:
	var w := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if w == null:
		_tips.text = ""
		return
	_tips.text = "Wallet  %s   ·   tips %s" % [Wallet.text(w.total()), Wallet.text(w.tips)]


# --- Career bar (top centre) and chores --------------------------------------------

var _career_title := Label.new()
var _xp_bar := ProgressBar.new()
var _goals := Label.new()
var _hold_bar := ProgressBar.new()
var _hold_label := Label.new()
var _last_alert_ms := -10000


func _add_career() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 10)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 3)
	add_child(box)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box(Color(0.06, 0.05, 0.045, 0.72), 8, 1, UiStyle.LINE, 8))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(panel)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	panel.add_child(col)
	for l: Label in [_career_title, _goals]:
		l.add_theme_font_size_override("font_size", 17 if l == _career_title else 14)
		l.add_theme_color_override("font_color", UiStyle.ACCENT if l == _career_title else UiStyle.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_career_title)
	_xp_bar.custom_minimum_size = Vector2(420, 8)
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.add_theme_stylebox_override("background", UiStyle.box(Color(0.2, 0.17, 0.14), 4, 0, UiStyle.LINE, 0))
	_xp_bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.GOOD, 4, 0, UiStyle.GOOD, 0))
	col.add_child(_xp_bar)
	col.add_child(_goals)
	# Chore progress, under the crosshair.
	_hold_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hold_bar.custom_minimum_size = Vector2(160, 10)
	_hold_bar.position += Vector2(-80, 46)
	_hold_bar.show_percentage = false
	_hold_bar.max_value = 1.0
	_hold_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.ACCENT, 4, 0, UiStyle.ACCENT, 0))
	_hold_bar.visible = false
	add_child(_hold_bar)
	# What a timed hand action is doing ("Filling the glass with cola..."), over the bar.
	_hold_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hold_label.custom_minimum_size = Vector2(320, 20)
	_hold_label.position += Vector2(-160, 22)
	_hold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold_label.add_theme_font_size_override("font_size", 15)
	_hold_label.add_theme_color_override("font_color", UiStyle.TEXT)
	_hold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hold_label.add_theme_constant_override("outline_size", 4)
	_hold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_label.visible = false
	add_child(_hold_label)


func _refresh_career() -> void:
	var game := get_node_or_null(^"/root/Game")
	if game == null:
		return
	var status := ""
	if game.is_closing():
		status = "   ·   CLOSING"
	elif game.day_running and not game.cafe_open:
		status = "   ·   CLOSED - open the café at the register (Business)"
	_career_title.text = "Day %d   ·   %s   ·   Level %d%s" % [game.day, game.clock_text(), game.level, status]
	_xp_bar.max_value = game.xp_for(game.level)
	_xp_bar.value = game.xp
	var lines: PackedStringArray = []
	for g: Dictionary in game.goals:
		lines.append(("✔ " if g.done else "○ ") + g.text)
	# Today: weather, drink of the day, reputation, rush, streak.
	var day_bits: PackedStringArray = []
	if not game.plan.is_empty():
		day_bits.append(DayPlan.weather(game.weather_id()).label)
		if game.special_drink() != "":
			day_bits.append("Drink of the day: " + game.special_drink())
	day_bits.append("Reputation %.1f★" % game.reputation)
	var rush: Dictionary = game.current_rush()
	if not rush.is_empty():
		day_bits.append(String(rush.name).to_upper() + "!")
	if game.streak >= 2:
		day_bits.append("Streak x%d (tips +%d%% of the bill)" % [game.streak, int(game.streak_tip_bonus() * 100.0)])
	_goals.text = "   ·   ".join(day_bits) + "\n" + "   ".join(lines) + ("\nNext: " + game.career_goal())


func _refresh_hold() -> void:
	var p := interactor.hold_progress() if interactor else -1.0
	var label := ""
	if p < 0.0 and hands:
		p = hands.task_progress()
		label = hands.task_label()
	_hold_bar.visible = p >= 0.0
	_hold_label.visible = p >= 0.0 and label != ""
	_hold_label.text = label
	if p >= 0.0:
		_hold_bar.value = p
