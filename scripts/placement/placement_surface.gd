class_name PlacementSurface
extends Interactable
## A counter top, table, shelf... where held items can be put down.
## Free placement: E puts the next held item exactly where you aim on the
## surface (kept inside its edges and nudged clear of what already stands
## there), previewed by a glowing ring the size of the item. If there's no room
## at that point the ring disappears and the prompt says so.
## PlacementSpot children are still used for start items and deliveries; spots
## for freely placed items are created on the fly.
## Only focusable while the player holds something.

@export var surface_name := "counter"

const PREVIEW_MATERIAL := preload("res://resources/materials/placement_preview.tres")
## Gap kept between two items standing side by side (m).
const GAP := 0.004

var _preview: MeshInstance3D
var _player: Node
var _free_count := 0


func _ready() -> void:
	super()
	outline_on_focus = false
	if prompt_text == "Interact":
		prompt_text = "Place on %s" % surface_name
	_preview = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	ring.rings = 32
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
	if not (super(player) and is_focusable(player)):
		return false
	return _place_point(player, _hands(player).next_to_place()) != null


func get_prompt(player: Node) -> String:
	var hands := _hands(player)
	if hands == null or not hands.is_holding():
		return ""
	if _place_point(player, hands.next_to_place()) == null:
		return "No space there on the %s" % surface_name
	return "Place %s" % hands.next_to_place().item_name.to_lower()


func _interact(player: Node) -> void:
	var hands := _hands(player)
	var item := hands.next_to_place()
	var spot := _target_spot(player)
	if spot and item:
		hands.release(item)
		item.place_on(spot)


func _process(_delta: float) -> void:
	if _player == null:
		return
	var hands := _hands(_player)
	var item := _preview_item(_player)
	var p = _place_point(_player, item) if item else null
	_preview.visible = p != null and hands != null and hands.is_holding()
	if p != null:
		var r := item.footprint()
		_preview.position = (p as Vector3) + Vector3(0, 0.003, 0)
		_preview.scale = Vector3(r, 0.02, r) * 1.02


## The item the preview ring is drawn for (GuestTable shows the tray's next drink).
func _preview_item(player: Node) -> HoldableItem:
	var hands := _hands(player)
	return hands.next_to_place() if hands else null


# --- Free placement -----------------------------------------------------------------

## Where `item` would stand if put down now (local point on the surface), or
## null if there's no room there.
func _place_point(player: Node, item: HoldableItem) -> Variant:
	if item == null:
		return null
	var interactor: Interactor = (player as Player).interactor if player is Player else null
	return _place_point_at(interactor.hit_point if interactor else global_position, item)


## Same, for a world point instead of where the player aims.
func _place_point_at(world: Vector3, item: HoldableItem) -> Variant:
	if item == null:
		return null
	var local := to_local(world)
	local.y = 0.0
	var r := item.footprint()
	local = _clamp_inside(local, r)
	if _overlap(local, r, item).is_empty():
		return local
	# Occupied: the nearest free place around the aimed point (rings of 2 cm, up
	# to 20 cm away), so it lands right next to what is already there.
	for ring in range(1, 11):
		var dist := ring * 0.02
		var steps := 8 + ring * 2
		var best: Variant = null
		var best_d := INF
		for k in steps:
			var a := TAU * k / steps
			var c := _clamp_inside(local + Vector3(cos(a), 0, sin(a)) * dist, r)
			if _overlap(c, r, item).is_empty():
				var d := c.distance_to(local)
				if d < best_d:
					best_d = d
					best = c
		if best != null:
			return best
	return null


## Keeps an item of footprint `r` on the surface (a little overhang is fine).
func _clamp_inside(p: Vector3, r: float) -> Vector3:
	var half := _half_extents()
	var lx := maxf(half.x - r * 0.75, 0.0)
	var lz := maxf(half.y - r * 0.75, 0.0)
	return Vector3(clampf(p.x, -lx, lx), 0.0, clampf(p.z, -lz, lz))


func _half_extents() -> Vector2:
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var s := ((c as CollisionShape3D).shape as BoxShape3D).size
			return Vector2(s.x, s.z) * 0.5
	return Vector2(0.1, 0.1)


## The item standing closest into the circle (local `p`, radius `r`), as
## {pos (local), r}; empty if the place is free. Looks at every item resting
## at this height nearby, whatever surface it stands on.
func _overlap(p: Vector3, r: float, ignore: HoldableItem) -> Dictionary:
	var world := to_global(p)
	var best: Dictionary = {}
	var best_pen := 0.0
	for node in get_tree().get_nodes_in_group(&"items"):
		var it := node as HoldableItem
		if it == null or it == ignore or it.held or it.spot == null or it.is_queued_for_deletion():
			continue
		if it.spot.get_parent() is Tray:
			continue  # cups on a tray: the tray itself is the obstacle
		var q := it.global_position
		if absf(q.y - world.y) > 0.12:
			continue
		var d := Vector2(q.x - world.x, q.z - world.z).length()
		var pen := r + it.footprint() + GAP - d
		if pen > 0.0 and pen > best_pen:
			best_pen = pen
			var lq := to_local(q)
			best = {"pos": Vector3(lq.x, 0, lq.z), "r": it.footprint()}
	return best


## Is a predefined spot covered by something placed freely?
func spot_blocked(spot: PlacementSpot, r := 0.05) -> bool:
	return not _overlap(spot.position, r, null).is_empty()


## The spot to put the next held item on: one at the aimed point (an existing
## free spot right there is reused, otherwise a new one is made).
func _target_spot(player: Node) -> PlacementSpot:
	var hands := _hands(player)
	var item := hands.next_to_place() if hands else null
	var p = _place_point(player, item)
	return _spot_at(p) if p != null else null


func _spot_at(p: Vector3) -> PlacementSpot:
	# Tidy up: free spots made for earlier items that have since been taken away.
	for s in get_spots():
		if s.has_meta(&"free_spot") and s.is_free() and s.position.distance_to(p) > 0.02:
			s.queue_free()
	for s in get_spots():
		if s.is_free() and s.position.distance_to(p) <= 0.02 and not s.is_queued_for_deletion():
			return s
	var spot := PlacementSpot.new()
	_free_count += 1
	spot.name = "Free%d" % _free_count
	spot.set_meta(&"free_spot", true)
	add_child(spot)
	spot.position = p
	return spot


func _hands(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null
