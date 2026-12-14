class_name BagUI
extends CanvasLayer
## The bag window (Tab): the waiter's bag slots plus both hands.
##   - click a bag slot: take that item into a free hand
##   - click a hand: put what it holds into the bag (same as Q in game)
##   - drag between bag slots: move / stack
##
## Layout and drag/drop adapted from godot-inventory-system's InventoryUI (MIT,
## CodingQuests); the data side is scripts/inventory/inventory.gd.

@export var inventory: Inventory
@export var hands: Hands

const COLUMNS := 6

var _root := Control.new()
var _slots: Array[BagSlot] = []
var _hand_buttons: Array[Button] = []
var _info: Label


func _ready() -> void:
	layer = 5
	add_to_group(&"bag_ui")
	_build()
	visible = false
	if inventory:
		inventory.inventory_changed.connect(_refresh)
	if hands:
		hands.changed.connect(_refresh_hands)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_inventory"):
		# Don't open over another window (the register handles its own keys).
		if visible or not _other_window_open():
			toggle()
			get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	visible = true
	_refresh()
	_refresh_hands()
	get_tree().call_group(&"player", &"set_ui_open", true)


func close() -> void:
	visible = false
	get_tree().call_group(&"player", &"set_ui_open", false)


func _other_window_open() -> bool:
	for n in get_tree().get_nodes_in_group(&"register_ui"):
		if (n as CanvasLayer).visible:
			return true
	return false


func _build() -> void:
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks never fall through to the game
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
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)

	var head := HBoxContainer.new()
	head.add_child(UiStyle.label("Waiter's bag", 26, UiStyle.ACCENT))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "Close  (Tab)"
	close_btn.pressed.connect(close)
	head.add_child(close_btn)
	col.add_child(head)

	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var count := inventory.inventory_size if inventory else 12
	for i in count:
		var s := BagSlot.new()
		s.index = i
		s.clicked.connect(_on_slot_clicked)
		s.dropped.connect(func(a: int, b: int) -> void: inventory.move_slot(a, b))
		grid.add_child(s)
		_slots.append(s)

	col.add_child(UiStyle.label("In your hands  (click to put in the bag)", 16, UiStyle.MUTED))
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 8)
	col.add_child(hand_row)
	for slot in [Hands.Slot.LEFT, Hands.Slot.RIGHT]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(260, 64)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_hand_pressed.bind(slot))
		hand_row.add_child(b)
		_hand_buttons.append(b)

	_info = UiStyle.label("", 16, UiStyle.MUTED)
	_info.text = "Click an item to take it out · drag to move or stack · Q in game stores what you hold"
	col.add_child(_info)


func _refresh() -> void:
	if inventory == null:
		return
	for i in _slots.size():
		_slots[i].set_slot(inventory.get_slot(i))


func _refresh_hands() -> void:
	if hands == null or _hand_buttons.is_empty():
		return
	var order := [Hands.Slot.LEFT, Hands.Slot.RIGHT]
	for i in 2:
		var item := hands.get_item(order[i])
		var side := "Left hand" if order[i] == Hands.Slot.LEFT else "Right hand"
		_hand_buttons[i].text = "%s:  %s" % [side, item.display_name() if item else "empty"]
		_hand_buttons[i].icon = item.data.icon if item and item.data else null
		_hand_buttons[i].disabled = item == null


func _on_slot_clicked(index: int) -> void:
	var slot := inventory.get_slot(index)
	if slot == null or slot.is_empty():
		return
	if not hands.has_free_hand():
		_flash("Both hands are full: put something down or in the bag first")
		return
	hands.take_from_bag(slot.item)


func _on_hand_pressed(slot: int) -> void:
	var item := hands.get_item(slot)
	if item == null:
		return
	# Store this hand's item even if it is not the one E would place next.
	if not hands.stash(item):
		_flash("That can't go in the bag" if item.data == null else "The bag is full")


func _flash(text: String) -> void:
	_info.text = text
	_info.add_theme_color_override("font_color", UiStyle.BAD)
	await get_tree().create_timer(2.5).timeout
	_info.add_theme_color_override("font_color", UiStyle.MUTED)
	_info.text = "Click an item to take it out · drag to move or stack · Q in game stores what you hold"
