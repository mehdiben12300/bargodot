class_name CoffeeServiceSetup
extends Node3D
## Adds the hands-on coffee and table-service kit to the bar at startup, so the
## generated furnishing scene doesn't need to be rebuilt:
##   - a clean portafilter locked into each group head of the espresso machine
##   - the grinder's fork (where the portafilter sits while grinding)
##   - knock box on the back counter, beside the grinder
##   - the automatic milk machine next to them (and optional milk pitchers)
##   - serving trays on the counter (the pass), and water glasses
##   - guest navigation (front door, walkable floor, chairs)
##   - the order pad and pen in the waiter's bag
## Positions are world coordinates measured on the bar map (metres).

const CABINET_TOP := 0.74
const COUNTER_TOP := 0.961
const COUNTER_Z := -0.455

## Grinder: portafilter origin (spout tips) in the fork, and the chute mouth.
@export var grinder_fork := Vector3(0.262, 0.835, 0.765)
@export var grinder_chute := Vector3(0.262, 0.912, 0.78)
@export var knock_box_at := Vector3(0.44, CABINET_TOP, 0.64)
## Automatic milk machine (front faces the barista).
@export var milk_machine_at := Vector3(0.56, CABINET_TOP, 0.97)
## Milk pitchers for steaming by hand (none by default: the milk machine does it).
@export var pitcher_spots: Array[Vector3] = []
@export var tray_spots: Array[Vector3] = [Vector3(1.0, COUNTER_TOP, COUNTER_Z), Vector3(-0.32, COUNTER_TOP, COUNTER_Z)]
@export var water_glasses := 14
## Coffee cups: every free place on the cup warmer gets one (keeps them hot).
@export var fill_cup_warmer := true
## Carafes for filling a tray of water glasses at once.
@export var carafes := 3
## The recipe book on the counter, between the second tray and the register.
@export var recipe_book_at := Vector3(-0.01, COUNTER_TOP, -0.4)
## The radio on the back cabinet, at the far left beside the glasses.
@export var radio_at := Vector3(-2.75, CABINET_TOP, 0.75)


func _ready() -> void:
	# Let the level (stations, surfaces, start items) finish its own _ready first.
	await get_tree().process_frame
	_setup_machine()
	_setup_prep_area()
	_setup_trays()
	_setup_bag()
	var radio := BarRadio.new()
	radio.name = "Radio"
	add_child(radio)
	radio.global_position = radio_at
	var book := RecipeBook.new()
	book.name = "RecipeBook"
	add_child(book)
	book.global_position = recipe_book_at
	book.rotation.y = deg_to_rad(-8)
	var nav := GuestNav.new()
	nav.name = "GuestNav"
	get_parent().add_child(nav)
	await get_tree().process_frame
	var game := get_node_or_null(^"/root/Game")
	if game:
		game.start_shift()


func _setup_machine() -> void:
	var machine := get_tree().root.find_child("EspressoMachineStation", true, false) as EspressoMachine
	if machine:
		machine.fit_portafilters()
	var grinder := get_tree().get_first_node_in_group(&"grinder") as Grinder
	if grinder:
		grinder.set_fork(grinder_fork, grinder_chute)


func _setup_prep_area() -> void:
	var kb := KnockBox.new()
	kb.name = "KnockBox"
	add_child(kb)
	kb.global_position = knock_box_at
	_move_bean_bags()
	var mm := MilkMachine.new()
	mm.name = "MilkMachine"
	add_child(mm)
	mm.global_position = milk_machine_at
	for s in _surfaces("PitcherRail", "milk station", pitcher_spots, Vector3(0.12, 0.05, 0.12)):
		var jug := MilkPitcher.new()
		s.add_child(jug)
		jug.spot = s
		s.item = jug


func _setup_trays() -> void:
	# Free the counter where the trays stand (no glasses under a tray).
	var counter := get_tree().root.find_child("Counter", true, false) as PlacementSurface
	if counter:
		for s in counter.get_spots():
			for p in tray_spots:
				if Vector2(s.global_position.x - p.x, s.global_position.z - p.z).length() < Tray.RADIUS + 0.04:
					if not s.is_free():
						s.item.queue_free()
					s.queue_free()
					break
	for s in _surfaces("TrayPass", "tray place", tray_spots, Vector3(0.38, 0.05, 0.38)):
		var tray := Tray.new()
		s.add_child(tray)
		tray.spot = s
		s.item = tray
	# Water glasses on free counter spots near the machine end of the bar.
	if counter == null:
		return
	await get_tree().process_frame
	var free: Array[PlacementSpot] = []
	for s in counter.get_spots():
		if s.is_free() and not s.is_queued_for_deletion():
			free.append(s)
	free.sort_custom(func(a: PlacementSpot, b: PlacementSpot) -> bool:
		return absf(a.global_position.x + 0.9) < absf(b.global_position.x + 0.9))
	var glass := load("res://scenes/items/glassware/tumbler_01.tscn") as PackedScene
	var n := mini(water_glasses, free.size())
	for i in n:
		free[i].spawn(glass)
	var carafe := load("res://scenes/items/glassware/carafe_01.tscn") as PackedScene
	for i in mini(carafes, free.size() - n):
		free[n + i].spawn(carafe)
	_more_cups()


## Fills the free places on the cup warmer (top of the espresso machine) with
## cups, so there are plenty for a busy day.
func _more_cups() -> void:
	if not fill_cup_warmer:
		return
	var warmer := get_tree().root.find_child("CupWarmer", true, false) as PlacementSurface
	if warmer == null:
		return
	var cup := load("res://scenes/items/coffee/coffee_cup.tscn") as PackedScene
	for s in warmer.get_spots():
		if s.is_free() and not s.has_meta(&"free_spot"):
			s.spawn(cup)


func _setup_bag() -> void:
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	if bag == null:
		return
	for path in ["res://resources/items/order_pad.tres", "res://resources/items/pen.tres", "res://resources/items/cloth.tres"]:
		var data := load(path) as ItemData
		if data and bag.get_item_count(data) == 0:
			bag.add_item(data)


## One small PlacementSurface (box `box`) with a single spot per world point.
func _surfaces(name: String, label: String, points: Array[Vector3], box: Vector3) -> Array[PlacementSpot]:
	var out: Array[PlacementSpot] = []
	var root := Node3D.new()
	root.name = name + "Group"
	add_child(root)
	for i in points.size():
		var area := PlacementSurface.new()
		area.name = "%s%d" % [name, i + 1]
		area.surface_name = label
		root.add_child(area)
		area.global_position = points[i]
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box
		cs.shape = shape
		cs.position.y = 0.005
		area.add_child(cs)
		var spot := PlacementSpot.new()
		spot.name = "Spot"
		area.add_child(spot)
		out.append(spot)
	return out


## The milk machine takes the back corner where the bean bags stood: the bags
## go to the delivery shelf (where new ones arrive anyway).
func _move_bean_bags() -> void:
	var corner := get_tree().root.find_child("CoffeeCorner", true, false) as PlacementSurface
	if corner == null:
		return
	var free: Array[PlacementSpot] = []
	for d in get_tree().get_nodes_in_group(&"delivery_surface"):
		for s in (d as PlacementSurface).get_spots():
			if s.is_free():
				free.append(s)
	for s in corner.get_spots():
		if not s.is_free() and not free.is_empty():
			var bag := s.item
			var to: PlacementSpot = free.pop_back()
			s.item = null
			bag.reparent(to, false)
			bag.transform = Transform3D.IDENTITY
			bag.spot = to
			to.item = bag
	corner.enabled = false
