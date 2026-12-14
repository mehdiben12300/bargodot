class_name Puddle
extends Interactable
## A spilled drink on the floor (from a broken glass or bottle). Hold E with the
## bar cloth to mop it up; left alone it dries after a few minutes.

var decal: Decal


func _ready() -> void:
	super()
	add_to_group(&"puddles")  # the health inspector counts them
	outline_on_focus = false
	collision_layer = 1 << (LAYER - 1)


func get_prompt(player: Node) -> String:
	var why := HoldAction.blocker(player)
	return why if why != "" else "Hold E: mop up the spill"


func can_interact(player: Node) -> bool:
	return super(player) and HoldAction.blocker(player) == ""


func hold_seconds(_player: Node) -> float:
	return 3.0


func _interact(_player: Node) -> void:
	Snd.play(&"cloth", global_position)
	var game := get_node_or_null(^"/root/Game")
	if game:
		game.record("clean")
	if is_instance_valid(decal):
		decal.queue_free()
	else:
		queue_free()
