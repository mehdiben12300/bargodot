class_name Interactable
extends Area3D
## Makes anything interactable: add an Interactable (with a CollisionShape3D child)
## to a glass, the coffee machine, a table, a customer...
##
## Two ways to react:
##   - connect the `interacted(player)` signal (no code on the object needed), or
##   - extend this script and override `_interact(player)` / `get_prompt(player)` /
##     `can_interact(player)` for objects with their own behaviour.
##
## The player's Interactor ray only sees physics layer 2 ("interactable") plus the
## world layer, so walls still block it.

signal interacted(player: Node)
signal focused(player: Node)
signal unfocused(player: Node)

const LAYER := 2  # physics layer "interactable" (see Project Settings > Layer Names)
const OUTLINE := preload("res://resources/materials/interaction_outline.tres")

## Text shown after the key, e.g. "E - Make espresso".
@export var prompt_text := "Interact"
@export var enabled := true
## Node whose meshes get outlined when looked at. Empty = this node's parent.
@export var highlight_target: NodePath
## Minimum seconds between two interactions (stops accidental double use).
@export var cooldown := 0.25
## Draw the outline on focus. Turn off for big surfaces (counters/tables), which
## show their own placement preview instead.
@export var outline_on_focus := true

var _highlighted: Array[GeometryInstance3D] = []
var _next_allowed := 0.0


func _ready() -> void:
	collision_layer = 1 << (LAYER - 1)
	collision_mask = 0
	monitoring = false  # nothing needs to enter it; only rays query it


## Override for state-dependent text ("Pick up glass" / "Glass is full").
func get_prompt(_player: Node) -> String:
	return prompt_text


## Override to add conditions (e.g. "needs an empty hand").
func can_interact(_player: Node) -> bool:
	return enabled


## Whether the crosshair should stop on this object at all. Return false to let
## the ray look *through* it (e.g. an item you can't pick up because your hands
## are full lets you aim at the counter behind it to place something).
func is_focusable(_player: Node) -> bool:
	return enabled


## Called by the Interactor. Don't override; override _interact() instead.
func interact(player: Node) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not can_interact(player) or now < _next_allowed:
		return
	_next_allowed = now + cooldown
	_interact(player)
	interacted.emit(player)


## Override in subclasses.
func _interact(_player: Node) -> void:
	pass


func set_highlighted(on: bool, player: Node = null) -> void:
	_clear_highlight()
	if on:
		var target := get_node_or_null(highlight_target) if not highlight_target.is_empty() else get_parent()
		if target and outline_on_focus:
			_collect_geometry(target)
		for g in _highlighted:
			g.material_overlay = OUTLINE
		focused.emit(player)
	else:
		unfocused.emit(player)


func _clear_highlight() -> void:
	for g in _highlighted:
		if is_instance_valid(g) and g.material_overlay == OUTLINE:
			g.material_overlay = null
	_highlighted.clear()


func _collect_geometry(n: Node) -> void:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visible:
		_highlighted.append(n)
	for c in n.get_children():
		if c != self:
			_collect_geometry(c)


func _exit_tree() -> void:
	_clear_highlight()
