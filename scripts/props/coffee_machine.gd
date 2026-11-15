class_name CoffeeMachine
extends Interactable
## Example of a stateful interactable: brewing takes time and the prompt changes.
## (Placeholder until the drink/order system exists.)

@export var brew_seconds := 3.0

var _brewing := false


func get_prompt(_player: Node) -> String:
	return "Brewing..." if _brewing else prompt_text


func can_interact(player: Node) -> bool:
	return super(player) and not _brewing


func _interact(_player: Node) -> void:
	_brewing = true
	get_tree().call_group("hud", "show_message", "Brewing espresso...", brew_seconds)
	await get_tree().create_timer(brew_seconds).timeout
	_brewing = false
	get_tree().call_group("hud", "show_message", "Espresso ready")
