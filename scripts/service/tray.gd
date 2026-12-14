class_name Tray
extends HoldableItem
## A round serving tray. Drinks go to the guests on a tray, never in the bare hand:
##   - on the counter: hold a cup/glass and E on the tray puts it on. How many
##     fit depends on their size: 5 coffee cups, 8 tumblers of water, 6 wine or
##     cocktail glasses... (see LOAD); they spread out evenly on the tray
##   - carrying it with empty glasses on it: E at the fridge fills them all with
##     water, and F with a carafe of water in the other hand does the same
##   - E with a free hand picks the tray up (left hand, flat under it) with
##     everything on it; walk carefully, no hurrying with a loaded tray
##   - at a table: E serves every drink on the tray that the table ordered, each
##     in front of the guest who ordered it (and their water); E on one guest
##     serves just theirs. Empty/dirty cups and glasses are cleared back onto it
## Built in code (no model needed): black non-slip top, brushed steel rim.

const RADIUS := 0.185
const SPOT_RING := 0.1
const TOP := 0.014  # items stand on the tray's top surface

## Share of the tray each kind of item takes (1.0 = a full tray).
const LOAD := {&"cup": 0.2, &"shot_glass": 0.1, &"tumbler": 0.125, &"highball_glass": 0.14,
	&"wine_glass": 0.166, &"champagne_flute": 0.14, &"cocktail_glass": 0.166, &"brandy_glass": 0.166,
	&"carafe": 0.34, &"bottle": 0.25}
const LOAD_DEFAULT := 0.2

var _spots: Array[PlacementSpot] = []
var _layout_key := ""


func _init() -> void:
	item_name = "Serving tray"
	hold_offset = Vector3(0.05, -0.05, -0.05)


func _ready() -> void:
	_build()
	super()


func _build() -> void:
	if get_node_or_null(^"Mesh"):
		return
	var top := StandardMaterial3D.new()
	top.albedo_color = Color(0.05, 0.05, 0.055)
	top.roughness = 0.9
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.75, 0.75, 0.77)
	steel.metallic = 1.0
	steel.roughness = 0.32
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS - 0.006
	disc.bottom_radius = RADIUS - 0.012
	disc.height = TOP
	disc.radial_segments = 48
	disc.material = top
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = disc
	mesh.position.y = TOP * 0.5
	add_child(mesh)
	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS - 0.008
	torus.outer_radius = RADIUS
	torus.rings = 48
	torus.ring_segments = 8
	torus.material = steel
	rim.mesh = torus
	rim.position.y = TOP
	add_child(rim)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = 0.05  # a bit above the counter surface, so the crosshair finds the tray first
	cs.shape = shape
	cs.position.y = 0.025
	add_child(cs)


func place_sound() -> StringName:
	return &"tray"


func tray_friendly() -> bool:
	return false


func is_tray() -> bool:
	return true


# --- What is on it ----------------------------------------------------------------

func items() -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for s in _spots:
		if is_instance_valid(s) and not s.is_queued_for_deletion() and not s.is_free():
			out.append(s.item)
	return out


## Share of the tray an item takes.
static func load_of(item: HoldableItem) -> float:
	if item == null:
		return LOAD_DEFAULT
	if item.is_stock_unit():
		return LOAD[&"bottle"]
	if item.data:
		return float(LOAD.get(item.data.container, LOAD_DEFAULT))
	return LOAD_DEFAULT


func used_load() -> float:
	var total := 0.0
	for it in items():
		total += load_of(it)
	return total


## Room left for this item (or for a coffee cup when no item is given).
func has_room(item: HoldableItem = null) -> bool:
	return used_load() + load_of(item) <= 1.0001


## "3 of 5 cups" style capacity hint for prompts.
func room_text(item: HoldableItem) -> String:
	var per := load_of(item)
	var fits := int(floor(1.0001 / per))
	var more := int(floor((1.0001 - used_load()) / per))
	return "room for %d more (max %d)" % [maxi(more, 0), fits]


func is_loaded() -> bool:
	return not items().is_empty()


## A place for `item` on the tray (null if it is full). Places are made as
## needed and spread out evenly by _arrange().
func free_spot(aim: Vector3, item: HoldableItem = null) -> PlacementSpot:
	if not has_room(item):
		return null
	_spots = _spots.filter(func(s: PlacementSpot) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())
	for s in _spots:
		if s.is_free():
			return s
	var s := PlacementSpot.new()
	s.name = "TraySpot%d" % (_spots.size() + 1)
	add_child(s)
	s.position = to_local(aim)
	s.position.y = TOP
	_spots.append(s)
	return s


## Puts `item` (from a hand, a table or a counter) onto the tray.
func load_item(item: HoldableItem, aim: Vector3) -> bool:
	var s := free_spot(aim, item)
	if s == null:
		return false
	var hands := get_tree().get_first_node_in_group(&"hands") as Hands
	if item.held and hands:
		hands.release(item)
	item.place_on(s)
	if held:
		item.collision_layer = 0
	_arrange()
	return true


## Spreads what is on the tray out evenly: one in the middle; up to five in a
## ring; more: a ring around one in the middle. Re-run whenever the count changes.
func _arrange() -> void:
	var its := items()
	var key := str(its.size()) + ":" + ",".join(its.map(func(i: HoldableItem) -> String: return str(i.get_instance_id())))
	if key == _layout_key:
		return
	_layout_key = key
	var biggest := 0.03
	for it in its:
		biggest = maxf(biggest, it.footprint())
	var n := its.size()
	var centre := n >= 6 or n == 1
	var ring_n := n - 1 if centre else n
	var ring_r := clampf(RADIUS - biggest - 0.004, 0.05, 0.14)
	var placed := 0
	for s in _spots:
		if not is_instance_valid(s) or s.is_free():
			continue
		var pos := Vector3(0, TOP, 0)
		if not (centre and placed == 0):
			var k := placed - (1 if centre else 0)
			var a := TAU * k / maxf(ring_n, 1) + PI / 4.0
			pos = Vector3(sin(a) * ring_r, TOP, cos(a) * ring_r)
		placed += 1
		var tw := s.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(s, "position", pos, 0.15)
	# Drop places nobody stands on any more.
	for s in _spots:
		if is_instance_valid(s) and s.is_free():
			remove_child(s)  # gone at once, so it can never be handed out again
			s.queue_free()
	_spots = _spots.filter(func(s: PlacementSpot) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())


## Empty clean glasses on the tray (not cups or carafes): what a water fill fills.
func empty_glasses() -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for it in items():
		if it.is_container() and not it.dirty and it.contents.is_empty() and not it.locked 				and not (it.data.container in [&"cup", &"carafe"]):
			out.append(it)
	return out


# --- Interaction (tray standing on a counter) ----------------------------------

func get_prompt(player: Node) -> String:
	var hands := _hands(player)
	if hands:
		var it := _item_for_tray(hands)
		if it:
			return ("Put the %s on the tray  (%s)" % [it.display_name().to_lower(), room_text(it)]) if has_room(it) 					else "The tray is full for a %s" % it.item_name.to_lower()
	var n := items().size()
	if n == 0:
		return "Pick up the tray"
	return "Pick up the tray (%d item%s)" % [n, "" if n == 1 else "s"]


func is_focusable(player: Node) -> bool:
	if held or not enabled:
		return false
	var hands := _hands(player)
	if hands == null:
		return false
	return _item_for_tray(hands) != null or hands.has_free_hand()


func can_interact(player: Node) -> bool:
	return enabled and not held and is_focusable(player)


func _interact(player: Node) -> void:
	var hands := _hands(player)
	var it := _item_for_tray(hands)
	if it:
		if not load_item(it, (player as Player).interactor.hit_point if player is Player else global_position):
			_message("The tray is full")
		return
	if hands.has_free_hand() and hands.held_tray() == null:
		if spot:
			spot.item = null
			spot = null
		hands.hold(self)
		_sfx(&"tray")


func _item_for_tray(hands: Hands) -> HoldableItem:
	var next := hands.next_to_place()
	if next and next != self and next.tray_friendly():
		return next
	for slot in [Hands.Slot.RIGHT, Hands.Slot.LEFT]:
		var it := hands.get_item(slot)
		if it and it != self and it.tray_friendly():
			return it
	return null


# --- Carrying -------------------------------------------------------------------

## Where the tray is carried, relative to the waiter's eyes and body facing (not
## the camera's pitch): in front, to the left, at chest height, always level -
## the drinks don't tip when you look down, and looking down shows the tray.
const CARRY := Vector3(-0.25, -0.41, -0.4)


func _process(delta: float) -> void:
	_arrange()
	if not held:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player == null:
		return
	var yaw := Basis(Vector3.UP, player.global_rotation.y)
	var target := Transform3D(yaw, player.head.global_position + yaw * CARRY)
	var k := 1.0 - exp(-16.0 * delta)
	if _tween and _tween.is_running():
		_tween.kill()
	global_transform = global_transform.interpolate_with(target, k)


## The left hand's pose under the tray, in the tray's space: palm up under the
## middle, wrist towards the waiter.
func palm_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.0, -0.016, 0.07))

func attach_to_hand(anchor: Node3D) -> void:
	super(anchor)
	for it in items():
		it.collision_layer = 0
		it.set_highlighted(false)


func place_on(target: PlacementSpot) -> void:
	super(target)
	for it in items():
		it.collision_layer = 1 << (LAYER - 1)


func display_name() -> String:
	var n := items().size()
	return item_name if n == 0 else "%s (%d)" % [item_name, n]


func _message(text: String) -> void:
	get_tree().call_group(&"hud", &"show_message", text)


func footprint() -> float:
	return RADIUS
