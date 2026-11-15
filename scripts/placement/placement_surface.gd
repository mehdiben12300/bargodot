class_name PlacementSurface
extends Interactable
## A counter top, table, shelf... where held items can be put down.
## Add PlacementSpot children; E places the next held item on the free spot
## nearest to where the player is aiming, previewed by a glowing ring.
## Only focusable while the player holds something.

@export var surface_name := "counter"

const PREVIEW_MATERIAL := preload("res://resources/materials/placement_preview.tres")

var _preview: MeshInstance3D
var _player: Node


func _ready() -> void:
	super()
	outline_on_focus = false
	if prompt_text == "Interact":
		prompt_text = "Place on %s" % surface_name
	_preview = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.055
	ring.rings = 24
	ring.ring_segments = 6
	_preview.mesh = ring
	_preview.material_override = PREVIEW_MATERIAL
	_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview.visible = false
	add_child(_preview)
	focused.connect(func(p: Node) -> void: _player = p)
	unfocused.connect(func(_p: Node) -> void:
		_player = null
		_preview.visible = false)


func get_spots() -> Array[PlacementSpot]:
	var out: Array[PlacementSpot] = []
	for c in get_children():
		if c is PlacementSpot:
			out.append(c)
	return out


func is_focusable(player: Node) -> bool:
	var hands := _hands(player)
	return enabled and hands != null and hands.is_holding()


func can_interact(player: Node) -> bool:
	return super(player) and is_focusable(player) and _target_spot(player) != null


func get_prompt(player: Node) -> String:
	var hands := _hands(player)
	if hands == null or not hands.is_holding():
		return ""
	if _target_spot(player) == null:
		return "No space on the %s" % surface_name
	return "Place %s" % hands.next_to_place().item_name.to_lower()


func _interact(player: Node) -> void:
	var hands := _hands(player)
	var spot := _target_spot(player)
	var item := hands.next_to_place()
	if spot and item:
		hands.release(item)
		item.place_on(spot)


func _process(_delta: float) -> void:
	if _player == null:
		return
	var spot := _target_spot(_player)
	_preview.visible = spot != null
	if spot:
		_preview.global_position = spot.global_position + Vector3(0, 0.003, 0)


## Free spot nearest to where the player aims.
func _target_spot(player: Node) -> PlacementSpot:
	var interactor: Interactor = (player as Player).interactor if player is Player else null
	var aim: Vector3 = interactor.hit_point if interactor else global_position
	var best: PlacementSpot = null
	var best_d := INF
	for s in get_spots():
		if s.is_free():
			var d := s.global_position.distance_squared_to(aim)
			if d < best_d:
				best_d = d
				best = s
	return best


func _hands(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null
