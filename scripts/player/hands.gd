class_name Hands
extends Node3D
## The player's two hands. Each holds at most one HoldableItem.
## Lives under the camera so held items stay in view.
## The item placed next is the one picked up most recently.

signal changed

enum Slot { RIGHT, LEFT }

@onready var _anchors: Array[Node3D] = [$Right, $Left]

var _items: Array[HoldableItem] = [null, null]
var _order: Array[int] = []  # slots in pick-up order, most recent last


func has_free_hand() -> bool:
	return _items.has(null)


func is_holding() -> bool:
	return not _order.is_empty()


func get_item(slot: Slot) -> HoldableItem:
	return _items[slot]


## Item that E will put down next (most recently picked up), or null.
func next_to_place() -> HoldableItem:
	return _items[_order.back()] if is_holding() else null


func next_slot() -> int:
	return _order.back() if is_holding() else -1


## Take an item into a free hand (right first). Returns false if both are full.
func hold(item: HoldableItem) -> bool:
	var slot: int = Slot.RIGHT if _items[Slot.RIGHT] == null else (Slot.LEFT if _items[Slot.LEFT] == null else -1)
	if slot == -1:
		return false
	_items[slot] = item
	_order.append(slot)
	item.attach_to_hand(_anchors[slot])
	changed.emit()
	return true


## Remove an item from whichever hand holds it (the caller decides where it goes).
func release(item: HoldableItem) -> void:
	var slot := _items.find(item)
	if slot == -1:
		return
	_items[slot] = null
	_order.erase(slot)
	changed.emit()
