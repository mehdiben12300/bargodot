class_name BottleBin
extends Station
## Glass recycling bin under the counter: E throws away the empty bottle in hand.

var thrown := 0


func get_prompt(player: Node) -> String:
	var empty := _held(player, _is_empty)
	if empty:
		return "Throw away the %s" % empty.display_name().to_lower()
	if _held(player, func(it: HoldableItem) -> bool: return it.is_stock_unit()):
		return "Bottle bin - only empty bottles"
	return "Bottle bin (%d bottles)" % thrown


func can_interact(player: Node) -> bool:
	return super(player) and _held(player, _is_empty) != null


func _interact(player: Node) -> void:
	var empty := _held(player, _is_empty)
	if empty:
		empty.remove_from_world()
		thrown += 1
		_say("Empty bottle in the bin")


func _is_empty(it: HoldableItem) -> bool:
	return it.is_empty_bottle()
