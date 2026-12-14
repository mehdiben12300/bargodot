class_name Station
extends Interactable
## Base for bar equipment the waiter uses with what is in their hands
## (grinder, espresso machine, fridge, glass washer, bottle bin).


func _hands_of(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null


## The held item E would act with: the most recently picked up one that passes
## `filter`, else the other hand's.
func _held(player: Node, filter: Callable) -> HoldableItem:
	var hands := _hands_of(player)
	if hands == null:
		return null
	var first := hands.next_to_place()
	if first and filter.call(first):
		return first
	for slot in [Hands.Slot.RIGHT, Hands.Slot.LEFT]:
		var it := hands.get_item(slot)
		if it and filter.call(it):
			return it
	return null


func _economy() -> Node:
	return get_node_or_null(^"/root/Economy")


func _say(text: String, kind := "") -> void:
	if kind == "":
		get_tree().call_group(&"hud", &"show_message", text)
	else:
		get_tree().call_group(&"hud", &"notify", text, kind)


## A station is usable while holding things, so keep it focusable either way.
func is_focusable(_player: Node) -> bool:
	return enabled
