class_name Inventory
extends Node
## The waiter's bag: a fixed number of slots with stacking. Data only; the bag
## window (ui/inventory/bag_ui.gd) listens to inventory_changed and redraws.
##
## Adapted from godot-inventory-system's Inventory (MIT, CodingQuests).

signal inventory_changed
signal item_added(item: ItemData, quantity: int)
signal item_removed(item: ItemData, quantity: int)

@export var inventory_size := 12

var slots: Array[InventorySlot] = []


# Slots exist before any _ready(), so other nodes can add items in theirs.
func _enter_tree() -> void:
	add_to_group("player_inventory")
	if not slots.is_empty():
		return
	for i in inventory_size:
		var slot := InventorySlot.new()
		slot.item_changed.connect(_on_slot_changed)
		slots.append(slot)


func _on_slot_changed() -> void:
	inventory_changed.emit()


## Adds items, stacking first. Returns how many did not fit.
func add_item(item: ItemData, quantity := 1) -> int:
	if item == null:
		return quantity
	var remaining := quantity
	if item.stackable:
		for slot in slots:
			if slot.item == item and slot.quantity < item.max_stack:
				remaining = slot.add_quantity(remaining)
				if remaining == 0:
					break
	if remaining > 0:
		for slot in slots:
			if slot.is_empty():
				var n := mini(remaining, item.max_stack) if item.stackable else 1
				slot.set_item(item, n)
				remaining -= n
				if remaining == 0:
					break
	if quantity - remaining > 0:
		item_added.emit(item, quantity - remaining)
	return remaining


func can_fit(item: ItemData) -> bool:
	for slot in slots:
		if slot.is_empty() or (slot.item == item and item.stackable and slot.quantity < item.max_stack):
			return true
	return false


## Removes up to `quantity`. Returns how many were removed.
func remove_item(item: ItemData, quantity := 1) -> int:
	var total := 0
	for slot in slots:
		if slot.item == item:
			total += slot.remove_quantity(quantity - total)
			if total >= quantity:
				break
	if total > 0:
		item_removed.emit(item, total)
	return total


func get_item_count(item: ItemData) -> int:
	var count := 0
	for slot in slots:
		if slot.item == item:
			count += slot.quantity
	return count


## Units of a stock item (any ItemData with that stock_id) in the bag.
func count_stock(stock_id: StringName) -> int:
	var count := 0
	for slot in slots:
		if not slot.is_empty() and slot.item.stock_id == stock_id:
			count += slot.quantity
	return count


## Removes one unit of a stock item. Returns true if one was found.
func remove_stock_unit(stock_id: StringName) -> bool:
	for slot in slots:
		if not slot.is_empty() and slot.item.stock_id == stock_id:
			var item := slot.item
			slot.remove_quantity(1)
			item_removed.emit(item, 1)
			return true
	return false


func get_slot(index: int) -> InventorySlot:
	return slots[index] if index >= 0 and index < slots.size() else null


## Drag and drop: stack onto the same item, otherwise swap.
func move_slot(from_index: int, to_index: int) -> void:
	var from := get_slot(from_index)
	var to := get_slot(to_index)
	if from == null or to == null or from == to:
		return
	if to.can_merge_with(from):
		to.merge_with(from)
	else:
		var it := to.item
		var q := to.quantity
		to.set_item(from.item, from.quantity)
		from.set_item(it, q)


const BILL := "res://resources/items/bill.tres"


func save_data() -> Dictionary:
	var out := []
	for slot in slots:
		if slot.is_empty():
			out.append(null)
		elif slot.item.resource_path == "" and not slot.item.properties.is_empty():
			# A printed bill (made at run time, no file): keep its table and amount.
			out.append({"item_path": BILL, "props": slot.item.properties.duplicate(), "name": slot.item.name, "quantity": slot.quantity})
		else:
			out.append({"item_path": slot.item.resource_path, "quantity": slot.quantity})
	return {"size": inventory_size, "slots": out}


func load_data(data: Dictionary) -> void:
	for slot in slots:
		slot.clear()
	var saved: Array = data.get("slots", [])
	for i in mini(saved.size(), slots.size()):
		if saved[i] != null:
			var item := load(saved[i]["item_path"]) as ItemData
			if item and saved[i].has("props"):
				item = item.duplicate() as ItemData
				item.properties = saved[i]["props"]
				item.name = String(saved[i].get("name", item.name))
			if item:
				slots[i].set_item(item, saved[i]["quantity"])
