class_name Interactor
extends RayCast3D
## Ray from the camera that finds the Interactable the player is looking at,
## highlights it and calls interact() when the "interact" action is pressed.
## The HUD listens to `focus_changed` to show the crosshair state and prompt.

signal focus_changed(target: Interactable)

## Reach in metres.
@export var reach := 2.5:
	set(value):
		reach = value
		target_position = Vector3(0, 0, -reach)

## The player (passed to interact()); excluded from the ray.
@export var player: CollisionObject3D

## How many non-focusable interactables the ray may look through per frame.
const MAX_PASS_THROUGH := 4

var current: Interactable
## World position where the ray hit `current` (used e.g. to pick the nearest
## placement spot on a counter).
var hit_point := Vector3.ZERO


func _ready() -> void:
	target_position = Vector3(0, 0, -reach)
	collide_with_areas = true
	collide_with_bodies = true  # so walls/counters block the view
	collision_mask = 1 | (1 << (Interactable.LAYER - 1))
	if player:
		add_exception(player)


func _physics_process(_delta: float) -> void:
	var target := _find_target()
	if target != current:
		if is_instance_valid(current):
			current.set_highlighted(false, player)
		current = target
		if current:
			current.set_highlighted(true, player)
		focus_changed.emit(current)


func _find_target() -> Interactable:
	var skipped: Array[CollisionObject3D] = []
	var found: Interactable = null
	for i in MAX_PASS_THROUGH + 1:
		var hit := get_collider()
		if not (hit is Interactable):
			break  # nothing, or a wall/counter body
		var inter := hit as Interactable
		if inter.is_focusable(player):
			found = inter
			hit_point = get_collision_point()
			break
		# Look through it (focus anything focusable behind it).
		skipped.append(inter)
		add_exception(inter)
		force_raycast_update()
	for s in skipped:
		remove_exception(s)
	if not skipped.is_empty():
		force_raycast_update()
	return found


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and is_instance_valid(current) \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		current.interact(player)
		get_viewport().set_input_as_handled()


## Prompt for the current target, e.g. "E - Make espresso". Empty if none.
func get_prompt_text() -> String:
	if not is_instance_valid(current):
		return ""
	var text := current.get_prompt(player)
	return "%s - %s" % [action_key_label("interact"), text] if text != "" else ""


## Human-readable key for an Input Map action, so rebinding updates the prompt.
static func action_key_label(action: StringName) -> String:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k := ev as InputEventKey
			var code := k.keycode
			if code == KEY_NONE:
				code = DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
			return OS.get_keycode_string(code)
		if ev is InputEventMouseButton:
			return "Mouse %d" % (ev as InputEventMouseButton).button_index
	return "?"
