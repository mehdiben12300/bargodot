class_name BagSlot
extends Panel
## One cell of the bag grid: icon + count, click to take the item into a hand,
## drag onto another cell to move/stack (Godot's built-in GUI drag and drop).
##
## Adapted from godot-inventory-system's InventoryUISlot (MIT, CodingQuests).

signal clicked(index: int)
signal dropped(from_index: int, to_index: int)

var index := 0
var slot: InventorySlot

var _icon := TextureRect.new()
var _count := Label.new()
var _normal := UiStyle.box(UiStyle.BG, 6, 1, UiStyle.LINE, 4)
var _hover := UiStyle.box(UiStyle.PANEL_LIGHT, 6, 2, UiStyle.ACCENT, 4)


func _ready() -> void:
	custom_minimum_size = Vector2(84, 84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", _normal)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	_count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_count.add_theme_font_size_override("font_size", 15)
	_count.add_theme_color_override("font_color", UiStyle.ACCENT)
	_count.add_theme_color_override("font_outline_color", Color.BLACK)
	_count.add_theme_constant_override("outline_size", 4)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	mouse_entered.connect(func() -> void: add_theme_stylebox_override("panel", _hover))
	mouse_exited.connect(func() -> void: add_theme_stylebox_override("panel", _normal))


func set_slot(s: InventorySlot) -> void:
	if slot and slot.item_changed.is_connected(refresh):
		slot.item_changed.disconnect(refresh)
	slot = s
	if slot:
		slot.item_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var empty := slot == null or slot.is_empty()
	_icon.texture = null if empty else slot.item.icon
	_count.text = "" if empty or slot.quantity <= 1 else "x%d" % slot.quantity
	tooltip_text = "" if empty else "%s\n%s\nClick: take into your hand" % [slot.item.name, slot.item.description]


var _press_pos := Vector2.INF


## Click = press and release without moving (a press that moves becomes a drag).
func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_press_pos = mb.position
	elif _press_pos != Vector2.INF and mb.position.distance_to(_press_pos) < 6.0:
		_press_pos = Vector2.INF
		clicked.emit(index)


func _get_drag_data(_pos: Vector2) -> Variant:
	if slot == null or slot.is_empty():
		return null
	var preview := TextureRect.new()
	preview.texture = slot.item.icon
	preview.custom_minimum_size = Vector2(56, 56)
	preview.size = Vector2(56, 56)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.modulate.a = 0.85
	var holder := Control.new()
	holder.add_child(preview)
	preview.position = Vector2(-28, -28)
	set_drag_preview(holder)
	return {"bag_slot": index}


func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).has("bag_slot")


func _drop_data(_pos: Vector2, data: Variant) -> void:
	var from: int = data["bag_slot"]
	if from != index:
		dropped.emit(from, index)
