class_name InventorySlot
extends Resource
## One bag slot: an item and how many of it. Emits item_changed whenever either
## changes, which is what the slot's UI listens to.
##
## Adapted from godot-inventory-system's InventorySlot (MIT, CodingQuests).

signal item_changed

@export var item: ItemData = null
@export var quantity := 0


func set_item(new_item: ItemData, new_quantity := 1) -> void:
	item = new_item
	quantity = new_quantity
	item_changed.emit()


## Adds to the stack. Returns what did not fit.
func add_quantity(amount: int) -> int:
	if item == null or not item.stackable:
		return amount
	var space_left := item.max_stack - quantity
	if amount <= space_left:
		quantity += amount
		item_changed.emit()
		return 0
	quantity = item.max_stack
	item_changed.emit()
	return amount - space_left


## Removes up to `amount`. Returns how many were removed.
func remove_quantity(amount: int) -> int:
	var removed := mini(quantity, amount)
	quantity -= removed
	if quantity <= 0:
		clear()
	else:
		item_changed.emit()
	return removed


func clear() -> void:
	item = null
	quantity = 0
	item_changed.emit()


func is_empty() -> bool:
	return item == null or quantity <= 0


func can_merge_with(other: InventorySlot) -> bool:
	if is_empty() or other.is_empty():
		return true
	return item == other.item and item.stackable and quantity < item.max_stack


func merge_with(other: InventorySlot) -> void:
	if is_empty():
		set_item(other.item, other.quantity)
		other.clear()
	elif other.item == item and item.stackable:
		var overflow := add_quantity(other.quantity)
		if overflow == 0:
			other.clear()
		else:
			other.quantity = overflow
			other.item_changed.emit()
