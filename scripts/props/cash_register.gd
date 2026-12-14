class_name CashRegister
extends Interactable
## The POS terminal on the counter. E opens its screen (ui/register/register_ui.gd):
## selling drinks, stock levels + ordering, and the cash report, all on one device.


func _ready() -> void:
	super()
	if prompt_text == "Interact":
		prompt_text = "Use cash register"


## Height of the POS screen above the register's base (metres).
const SCREEN_HEIGHT := 0.38


func _interact(player: Node) -> void:
	var open := func() -> void: get_tree().call_group(&"register_ui", &"open")
	if player is Player:
		# Lean in to the screen first, then it opens.
		(player as Player).focus_on(global_position + Vector3.UP * SCREEN_HEIGHT, open)
	else:
		open.call()
