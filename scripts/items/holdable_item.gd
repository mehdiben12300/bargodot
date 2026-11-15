class_name HoldableItem
extends Interactable
## An item the player can pick up (E), carry in one hand and put down on a
## PlacementSpot. Glasses, cups, bottles, plates... all use this.
##
## Scene layout: an Area3D root with this script, a CollisionShape3D, and the
## meshes as children. The root origin is the item's base (where it touches the
## surface), so placing it on a spot needs no offsets.

## Name shown in prompts and the hands HUD.
@export var item_name := "Item"
## Extra offset applied when held, for items that need adjusting in the hand.
@export var hold_offset := Vector3.ZERO
@export var hold_rotation_degrees := Vector3.ZERO

const MOVE_TIME := 0.15

## Spot the item is resting on (null while held or loose).
var spot: PlacementSpot
var held := false

var _tween: Tween


func _ready() -> void:
	super()
	if prompt_text == "Interact":
		prompt_text = "Pick up %s" % item_name.to_lower()
	highlight_target = NodePath(".")  # outline the item's own meshes


func is_focusable(player: Node) -> bool:
	# With both hands full, look through items so the counter behind can be used.
	return enabled and not held and _hands(player) != null and _hands(player).has_free_hand()


func _interact(player: Node) -> void:
	var hands := _hands(player)
	if hands and hands.has_free_hand():
		if spot:
			spot.item = null
			spot = null
		hands.hold(self)


## Called by Hands: move into the hand anchor.
func attach_to_hand(anchor: Node3D) -> void:
	held = true
	collision_layer = 0  # the interaction ray must not hit the item in our hand
	set_highlighted(false)
	var pose := Transform3D(Basis.from_euler(hold_rotation_degrees * PI / 180.0), hold_offset)
	_move_to(anchor, pose)


## Put the item down on a spot.
func place_on(target: PlacementSpot) -> void:
	held = false
	spot = target
	target.item = self
	_move_to(target, Transform3D.IDENTITY)
	collision_layer = 1 << (LAYER - 1)


func _move_to(new_parent: Node3D, local_pose: Transform3D) -> void:
	if get_parent() == null:
		new_parent.add_child(self)
	else:
		reparent(new_parent, true)  # keep world position, then glide
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "transform", local_pose, MOVE_TIME)


func _hands(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null
