class_name MessageInteractable
extends Interactable
## Simplest reusable interactable: shows a HUD message when used.
## Handy for prototyping before an object gets real behaviour.

@export_multiline var message := ""


func _interact(_player: Node) -> void:
	if message != "":
		get_tree().call_group("hud", "show_message", message)
