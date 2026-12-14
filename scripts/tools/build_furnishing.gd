extends SceneTree
## Furnishes the bar: writes res://scenes/level/furnishing.tscn (instanced by
## bar_level.tscn) and res://scenes/props/cash_register.tscn.
##
## What goes where (world coordinates, metres; the map is bar_map.glb):
##   - bar station: espresso machine + grinder on the back cabinet, cash register
##     on the counter, coffee bags beside the grinder, glasses on the back cabinet,
##     bottles on the back-bar shelves (where the original model's bottles stood)
##   - delivery area: the counter's left end; ordered stock arrives there
##   - dining room: pedestal tables + ladder chairs (west), pub tables + chairs
##     (east), bistro tables (centre), the long high table by the front wall
##   - a PlacementSurface with spots on every table, shelf and counter
## Re-running OVERWRITES furnishing.tscn (move things there in the editor only if
## you won't re-run this). Needs build_items.gd to have run first.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> -s res://scripts/tools/build_furnishing.gd

const OUT := "res://scenes/level/furnishing.tscn"
const REGISTER_OUT := "res://scenes/props/cash_register.tscn"
const SURFACE := preload("res://scripts/placement/placement_surface.gd")
const SPOT := preload("res://scripts/placement/placement_spot.gd")
const REGISTER_SCRIPT := preload("res://scripts/props/cash_register.gd")
const GUEST_TABLE := preload("res://scripts/service/guest_table.gd")
const GRINDER := preload("res://scripts/stations/grinder.gd")
const MACHINE := preload("res://scripts/stations/espresso_machine.gd")
const FRIDGE := preload("res://scripts/stations/fridge.gd")
const WASHER := preload("res://scripts/stations/glass_washer.gd")
const BIN := preload("res://scripts/stations/bottle_bin.gd")
## Inner face of the counter (bartender side), where the under-counter units are.
const COUNTER_INNER_Z := -0.22
const ITEMS := "res://scenes/items/"
const PROPS := "res://scenes/props/furniture/"

const COUNTER_TOP := 0.961
const CABINET_TOP := 0.74
const SHELF_Z := 1.07

## Back-bar shelves: [name, y, x from, x to, free height above]. Measured from the
## bottle groups of the original model (removed by build_optimized_map.gd).
const SHELVES := [
	["ShelfA", 1.055, -2.11, -1.45, 0.43], ["ShelfB", 1.055, -1.42, -1.06, 0.36],
	["ShelfC", 1.34, -2.91, -2.25, 0.30], ["ShelfD", 1.435, -0.35, 0.05, 0.48],
	["ShelfE", 1.44, -1.035, -0.505, 0.27], ["ShelfF", 1.505, -2.205, -1.455, 0.40],
	["ShelfG", 1.575, 0.115, 0.465, 0.60], ["ShelfH", 1.66, -2.93, -2.27, 0.60],
	["ShelfI", 1.725, -1.025, -0.515, 0.48],
]

var _root: Node3D
var _surfaces: Node3D
var _report: PackedStringArray = []


func _initialize() -> void:
	_root = Node3D.new()
	_root.name = "Furnishing"
	get_root().add_child(_root)
	await process_frame
	_build_register_scene()

	_surfaces = _group("Surfaces")
	var station := _group("BarStation")
	var machine := _glb(station, "res://assets/models/coffee/sanremo_opera_coffee_machine.glb", "EspressoMachine", 0.72, PI)
	_seat_back(machine, -0.52, CABINET_TOP, 1.215)
	var grinder := _glb(station, "res://assets/models/coffee/mahlkonig_ek43_coffee_grinder.glb", "CoffeeGrinder", 1.0, PI / 2)
	(grinder.find_child("Plane_0", true, false) as Node3D).visible = false  # showroom floor plane
	_seat_back(grinder, 0.24, CABINET_TOP, 1.215)
	_build_coffee_station(station, machine, grinder)
	_build_under_counter(station)
	var register := _instance(station, REGISTER_OUT, "CashRegister")
	register.position = Vector3(0.42, COUNTER_TOP, -0.455)

	_build_bar_surfaces()
	_build_dining()
	_build_lights()

	var ps := PackedScene.new()
	var err := ps.pack(_root)
	if err == OK:
		err = ResourceSaver.save(ps, OUT)
	_report.append("Wrote %s (err=%d)" % [OUT, err])
	print("\n".join(_report))
	quit()


# --- Cash register ------------------------------------------------------------------

## Model (front = its +X) turned to face the bartender (+Z), plus the
## Interactable that opens the POS screen.
func _build_register_scene() -> void:
	var root := Node3D.new()
	root.name = "CashRegister"
	get_root().add_child(root)
	var model := (load("res://assets/models/props/cash_register.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	model.name = "Model"
	root.add_child(model)
	model.owner = root
	model.transform = Transform3D(Basis(Vector3.UP, -PI / 2).scaled(Vector3.ONE * 0.17), Vector3.ZERO)
	var bb := _aabb(model)
	model.position -= Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	bb = _aabb(model)
	var area := Area3D.new()
	area.name = "Interact"
	area.set_script(REGISTER_SCRIPT)
	area.set("highlight_target", NodePath("../Model"))
	root.add_child(area)
	area.owner = root
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = bb.size
	cs.shape = box
	cs.position = bb.get_center()
	area.add_child(cs)
	cs.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, REGISTER_OUT)
	_report.append("Wrote %s (model %s m)" % [REGISTER_OUT, bb.size.snappedf(0.01)])
	root.free()


# --- Bar station surfaces ---------------------------------------------------------

func _build_bar_surfaces() -> void:
	# Items to place, by kind.
	var glass_dir := ITEMS + "glassware/"
	var bottles: Array[String] = []
	for f in _scenes(ITEMS + "bottles/"):
		bottles.append(f)
	for i in range(1, 6):
		bottles.append(glass_dir + "bottle_%02d.tscn" % i)  # wine, sparkling, syrup
	var carafes: Array[String] = []
	var glasses: Array[String] = []
	for f in _scenes(glass_dir):
		if f.get_file().begins_with("carafe"):
			carafes.append(f)
		elif not f.get_file().begins_with("bottle"):
			glasses.append(f)

	# Bottles onto the shelves, tallest bottles where there is room.
	bottles.sort_custom(func(a: String, b: String) -> bool: return _height(a) > _height(b))
	var shelf_spots: Array = []  # [spot, free height]
	for sh in SHELVES:
		var spots := _surface_row(sh[0], "shelf", sh[1], sh[2], sh[3], SHELF_Z, 0.11, 0.2)
		for s in spots:
			shelf_spots.append([s, sh[4]])
	shelf_spots.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var placed := 0
	for path in bottles:
		for entry in shelf_spots:
			var spot: Node3D = entry[0]
			if spot.get("initial_item") == null and _height(path) <= entry[1] - 0.02:
				spot.set("initial_item", load(path))
				placed += 1
				break
	_report.append("Shelves: %d spots, %d bottles placed (of %d)" % [shelf_spots.size(), placed, bottles.size()])

	# Coffee beans beside the grinder.
	var coffee := _surface_row("CoffeeCorner", "back bar", CABINET_TOP, 0.40, 0.80, 1.0, 0.13, 0.3)
	for s in coffee:
		s.set("initial_item", load(ITEMS + "coffee/coffee_beans_bag.tscn"))

	# Glass stock on the back cabinet, two rows.
	var back := _surface_rows("BackBar", "back bar", CABINET_TOP, -2.92, -1.16, [0.88, 1.01, 1.14], 0.12)
	var gi := 0
	for s in back:
		if gi < glasses.size() and gi < back.size() - 4:
			s.set("initial_item", load(glasses[gi]))
			gi += 1

	# Counter: one row along the front bar (the register stands at x 0.12..0.72).
	var counter_spots := []
	var x := -3.3
	while x <= -0.14:
		counter_spots.append(x)
		x += 0.15
	counter_spots.append_array([0.9, 1.05, 1.2])
	var counter := _surface_points("Counter", "counter", Vector3(-1.04, COUNTER_TOP, -0.455), Vector3(4.8, 0.05, 0.47),
			counter_spots.map(func(px: float) -> Vector3: return Vector3(px + 1.04, 0, 0)))
	for i in counter.size():
		if gi < glasses.size() and i % 3 == 1 and i < 22:
			counter[i].set("initial_item", load(glasses[gi]))
			gi += 1

	# Delivery area: the counter's left return. Orders arrive here.
	var zs := []
	var z := -0.05
	while z <= 1.12:
		zs.append(z)
		z += 0.13
	var delivery := _surface_points("Delivery", "delivery area", Vector3(-3.215, COUNTER_TOP, 0.5), Vector3(0.45, 0.05, 1.4),
			zs.map(func(pz: float) -> Vector3: return Vector3(0, 0, pz - 0.5)))
	delivery[0].get_parent().add_to_group(&"delivery_surface", true)
	_report.append("Back bar %d spots, counter %d, delivery %d, glasses placed %d/%d" % [back.size(), counter.size(), delivery.size(), gi, glasses.size()])
	_carafes = carafes


var _carafes: Array[String] = []


# --- Dining room ------------------------------------------------------------------

func _build_dining() -> void:
	var dining := _group("Dining")
	var chairs := _scenes(PROPS).filter(func(f: String) -> bool: return f.get_file().begins_with("dining_chair"))
	# West: pedestal tables with ladder chairs.
	var west := [Vector3(-5.6, 0, -2.0), Vector3(-5.6, 0, -4.8)]
	for i in 2:
		_table_set(dining, "pedestal_table", west[i], ["ladder_chair", "ladder_chair", "ladder_chair", "ladder_chair"], 5, 1 + i)
	# East: pub tables, four matching chairs each from the chairs pack.
	var east_types := [chairs[2], chairs[6]]  # upholstered: pink, teal
	for i in 2:
		var name: String = east_types[i].get_file().get_basename()
		_table_set(dining, "pub_table", [Vector3(4.4, 0, -2.2), Vector3(4.4, 0, -5.0)][i], [name, name, name, name], 4, 6 + i)
	# Centre: bistro tables for two.
	var bistro_types := [chairs[3], chairs[4], chairs[20]]  # wooden
	var centres := [Vector3(-2.3, 0, -3.2), Vector3(0.2, 0, -3.9), Vector3(2.3, 0, -3.2)]
	for i in 3:
		var name: String = bistro_types[i].get_file().get_basename()
		_table_set(dining, "bistro_table", centres[i], [name, name], 3, 3 + i)
	# The long high table by the front wall (comes with its own stools).
	var long_table := _glb(dining, "res://assets/models/furniture/bar_table.glb", "LongTable", 0.01, 0.0)
	var bb := _aabb(long_table)
	long_table.position += Vector3(-0.5, 0, -6.6) - Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	bb = _aabb(long_table)
	var body := StaticBody3D.new()
	body.name = "LongTableCollision"
	dining.add_child(body)
	body.owner = _root
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(bb.size.x, 1.1, bb.size.z)  # below the top, so items on it stay reachable
	cs.shape = box
	cs.position = Vector3(bb.get_center().x, 0.55, bb.get_center().z)
	body.add_child(cs)
	cs.owner = _root
	var top_y := 1.128
	var pts: Array = []
	for row in [-0.12, 0.12]:
		for i in 10:
			pts.append(Vector3(-1.35 + i * 0.3, 0, row))
	var spots := _surface_points("LongTableTop", "table", Vector3(-0.5, top_y, -6.505), Vector3(3.0, 0.05, 0.6), pts, 8, 4)
	if not _carafes.is_empty():
		spots[4].set("initial_item", load(_carafes.pop_back()))


## A table with chairs around it and a PlacementSurface on top.
func _table_set(parent: Node3D, table: String, centre: Vector3, chair_names: Array, spot_count: int, number: int) -> void:
	var t := _instance(parent, PROPS + table + ".tscn", "%s_%d" % [table.to_pascal_case(), parent.get_child_count()])
	t.position = centre
	var top := _aabb(t)
	var r := minf(top.size.x, top.size.z) * 0.5
	for i in chair_names.size():
		var angle := TAU * i / chair_names.size() + (PI / 4 if chair_names.size() == 4 else 0.0)
		var chair := _instance(parent, PROPS + chair_names[i] + ".tscn", "Chair_%d" % parent.get_child_count())
		var dist := r + _aabb(chair).size.z * 0.5 + 0.05
		var p := centre + Vector3(sin(angle), 0, cos(angle)) * dist
		var d := (centre - p).normalized()
		chair.transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p)
	# Spots: a small ring on the table top.
	var pts: Array = []
	var ring := minf(r * 0.55, 0.28)
	for i in spot_count:
		var a := TAU * i / spot_count + PI / 4
		pts.append(Vector3(sin(a) * ring, 0, cos(a) * ring))
	pts.append(Vector3.ZERO)  # centre: the bill, a carafe...
	var spots := _surface_points(t.name + "Top", "table", Vector3(centre.x, top.end.y, centre.z), Vector3(r * 1.4, 0.05, r * 1.4), pts, number, chair_names.size())
	if spot_count >= 4 and not _carafes.is_empty():  # table water on the bigger tables
		spots[0].set("initial_item", load(_carafes.pop_back()))


# --- Coffee station and under-counter units -------------------------------------

## Grinder hopper, the machine with its 3 group heads, and the cup warmer on top.
func _build_coffee_station(station: Node3D, machine: Node3D, grinder: Node3D) -> void:
	var gb := _aabb(grinder)
	var g := _station_area(station, "GrinderHopper", GRINDER, gb.get_center(), gb.size)
	g.set("highlight_target", g.get_path_to(grinder))

	var mb := _aabb(machine)
	var m := _station_area(station, "EspressoMachineStation", MACHINE, mb.get_center(), mb.size)
	m.set("highlight_target", m.get_path_to(machine))
	# Drip tray height: the highest machine vertex low down at the front.
	var tray_y := mb.position.y + 0.06
	for mi in machine.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = (mi as MeshInstance3D).global_transform
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			for v: Vector3 in mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				var w := xf * v
				if w.z > mb.position.z + 0.06 and w.z < mb.position.z + 0.24 and absf(w.x - mb.get_center().x) < 0.3 \
						and w.y < mb.position.y + 0.16:
					tray_y = maxf(tray_y, w.y)
	var heads: Array[NodePath] = []
	for i in 3:
		var spot := Marker3D.new()
		spot.name = "GroupHead%d" % (i + 1)
		spot.set_script(SPOT)
		m.add_child(spot)
		spot.owner = _root
		spot.global_position = Vector3(mb.position.x + mb.size.x * [0.22, 0.5, 0.78][i], tray_y, mb.position.z + 0.15)
		heads.append(m.get_path_to(spot))
	m.set("group_heads", heads)
	_report.append("Espresso machine: drip tray at y %.3f" % tray_y)
	# Cup warmer on top: 8 cups.
	var cup := load(ITEMS + "coffee/coffee_cup.tscn")
	var warmer := _surface_rows("CupWarmer", "cup warmer", mb.end.y, mb.position.x + 0.12, mb.end.x - 0.12, [mb.position.z + 0.42, mb.position.z + 0.6], 0.15)
	for i in warmer.size():
		if i < 8:
			warmer[i].set("initial_item", cup)


## Fridge, glass washer and bottle bin fronts on the counter's inner face.
func _build_under_counter(station: Node3D) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.72, 0.74)
	steel.metallic = 1.0
	steel.roughness = 0.35
	var fridge_glass := StandardMaterial3D.new()
	fridge_glass.albedo_color = Color(0.06, 0.08, 0.1)
	fridge_glass.metallic = 0.4
	fridge_glass.roughness = 0.08
	var bin_mat := StandardMaterial3D.new()
	bin_mat.albedo_color = Color(0.12, 0.22, 0.15)
	bin_mat.roughness = 0.7
	for spec in [["Fridge", FRIDGE, -2.7, 0.6, fridge_glass, "FRIDGE"], ["GlassWasher", WASHER, -1.95, 0.6, steel, "GLASS WASHER"],
			["BottleBin", BIN, -1.3, 0.45, bin_mat, "EMPTY BOTTLES"]]:
		var size := Vector3(spec[3], 0.72, 0.03)
		var centre := Vector3(spec[2], 0.46, COUNTER_INNER_Z + 0.018)
		var area := _station_area(station, spec[0], spec[1], centre + Vector3(0, 0, 0.02), size + Vector3(0, 0, 0.06))
		var front := MeshInstance3D.new()
		front.name = "Front"
		var box := BoxMesh.new()
		box.size = size
		box.material = spec[4]
		front.mesh = box
		area.add_child(front)
		front.owner = _root
		front.global_position = centre
		var handle := MeshInstance3D.new()
		handle.name = "Handle"
		var bar := BoxMesh.new()
		bar.size = Vector3(spec[3] * 0.6, 0.02, 0.025)
		bar.material = steel
		handle.mesh = bar
		area.add_child(handle)
		handle.owner = _root
		handle.global_position = centre + Vector3(0, 0.28, 0.025)
		var sign := Label3D.new()
		sign.name = "Sign"
		sign.text = spec[5]
		sign.font_size = 40
		sign.pixel_size = 0.0012
		sign.outline_size = 8
		sign.modulate = Color(0.95, 0.9, 0.8)
		area.add_child(sign)
		sign.owner = _root
		sign.global_position = centre + Vector3(0, 0.2, 0.02)
		area.set("highlight_target", NodePath("Front"))


## An Area3D with a station script and a box collision of `size` at `centre`.
func _station_area(parent: Node3D, name: String, script: Script, centre: Vector3, size: Vector3) -> Area3D:
	var area := Area3D.new()
	area.name = name
	area.set_script(script)
	parent.add_child(area)
	area.owner = _root
	area.global_position = centre
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	area.add_child(cs)
	cs.owner = _root
	return area


func _build_lights() -> void:
	var lights := _group("DiningLights")
	# The floor lamps of the original model are gone; warm fills over each area.
	for spec in [["West", Vector3(-5.6, 2.6, -3.4)], ["Centre", Vector3(0.0, 2.6, -3.6)], ["East", Vector3(4.4, 2.6, -3.6)], ["LongTable", Vector3(-0.5, 2.6, -6.1)]]:
		var l := OmniLight3D.new()
		l.name = spec[0]
		l.position = spec[1]
		l.light_color = Color(1, 0.74, 0.48)
		l.light_energy = 1.1
		l.omni_range = 4.2
		l.shadow_enabled = spec[0] == "LongTable"
		lights.add_child(l)
		l.owner = _root


# --- Surfaces -----------------------------------------------------------------------

## A row of spots from x0 to x1 at height y (world). Returns the spots.
func _surface_row(name: String, label: String, y: float, x0: float, x1: float, z: float, step: float, depth: float) -> Array:
	var pts: Array = []
	var cx := (x0 + x1) * 0.5
	var x := x0 + 0.06
	while x <= x1 - 0.06 + 0.001:
		pts.append(Vector3(x - cx, 0, 0))
		x += step
	return _surface_points(name, label, Vector3(cx, y, z), Vector3(x1 - x0, 0.05, depth), pts)


func _surface_rows(name: String, label: String, y: float, x0: float, x1: float, zs: Array, step: float) -> Array:
	var pts: Array = []
	var cx := (x0 + x1) * 0.5
	var cz: float = (zs[0] + zs[-1]) * 0.5
	for z in zs:
		var x := x0 + 0.06
		while x <= x1 - 0.06 + 0.001:
			pts.append(Vector3(x - cx, 0, z - cz))
			x += step
	return _surface_points(name, label, Vector3(cx, y, cz), Vector3(x1 - x0, 0.05, zs[-1] - zs[0] + 0.14), pts)


## PlacementSurface at `pos` with a box of `size` and spots at local `pts`.
## With table > 0 it is a numbered GuestTable (guests sit, order and pay there).
func _surface_points(name: String, label: String, pos: Vector3, size: Vector3, pts: Array, table := 0, seats := 4) -> Array:
	var area := Area3D.new()
	area.name = name
	area.set_script(GUEST_TABLE if table > 0 else SURFACE)
	area.set("surface_name", label if table == 0 else "table %d" % table)
	if table > 0:
		area.set("table_number", table)
		area.set("seats", seats)
		var card := Label3D.new()
		card.name = "Number"
		card.text = str(table)
		card.font_size = 64
		card.pixel_size = 0.0018
		card.outline_size = 12
		card.modulate = Color(0.98, 0.86, 0.6)
		card.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		card.position = Vector3(0, 0.16, 0)
		area.add_child(card)
	area.position = pos
	_surfaces.add_child(area)
	area.owner = _root
	for c in area.get_children():
		c.owner = _root  # the table number card
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = 0.005
	area.add_child(cs)
	cs.owner = _root
	var spots := []
	for i in pts.size():
		var s := Marker3D.new()
		s.name = "Spot%d" % (i + 1)
		s.set_script(SPOT)
		s.position = pts[i]
		area.add_child(s)
		s.owner = _root
		spots.append(s)
	return spots


# --- Helpers ------------------------------------------------------------------------

func _group(name: String) -> Node3D:
	var n := Node3D.new()
	n.name = name
	_root.add_child(n)
	n.owner = _root
	return n


func _instance(parent: Node, path: String, name: String) -> Node3D:
	var n := (load(path) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	n.name = name
	parent.add_child(n)
	n.owner = _root
	return n


func _glb(parent: Node, path: String, name: String, s: float, yaw: float) -> Node3D:
	var n := _instance(parent, path, name)
	n.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3.ZERO)
	_root.set_editable_instance(n, true)
	return n


## Bottom at y, centred on x, back face against z_back.
func _seat_back(n: Node3D, x: float, y: float, z_back: float) -> void:
	var bb := _aabb(n)
	n.global_position += Vector3(x - bb.get_center().x, y - bb.position.y, z_back - bb.end.z)


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in [n] + n.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D and (mi as MeshInstance3D).is_visible_in_tree():
			var bb: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			out = bb if first else out.merge(bb)
			first = false
	return out


func _scenes(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with(".tscn"):
			out.append(dir + f)
	out.sort()
	return out


var _heights := {}


func _height(scene_path: String) -> float:
	if not _heights.has(scene_path):
		var n := (load(scene_path) as PackedScene).instantiate()
		var mi := n.find_child("Mesh", true, false) as MeshInstance3D
		_heights[scene_path] = mi.mesh.get_aabb().size.y if mi else 0.3
		n.free()
	return _heights[scene_path]
