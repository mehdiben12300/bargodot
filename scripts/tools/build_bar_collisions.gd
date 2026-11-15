extends SceneTree
## Generates res://scenes/level/bar_collisions.tscn from the imported bar map.
##
## The map (assets/map/FBX/FBX.fbx, ~36M triangles) has no collisions, and it is far
## too dense for trimesh collision. This script measures the real geometry and
## writes simple boxes/cylinders instead. The original map files are not touched.
##
## Re-run after changing the map:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> -s res://scripts/tools/build_bar_collisions.gd

const MAP_PATH := "res://assets/map/FBX/FBX.fbx"
const OUT_PATH := "res://scenes/level/bar_collisions.tscn"
const WALL := 0.5  # wall/floor thickness, extruded outwards from the room interior

var _map: Node3D
var _body: StaticBody3D
var _count := 0


func _init() -> void:
	_map = (load(MAP_PATH) as PackedScene).instantiate()
	_body = StaticBody3D.new()
	_body.name = "BarCollisions"

	# --- Room shell (Box001 is the walls/floor/ceiling box) ----------------
	var room := _aabb(_map.get_node("Box001"))
	var lo := room.position
	var hi := room.end
	# The right side is a glass wall (Box1578965410) slightly inside the shell.
	var glass := _aabb(_map.get_node("Box1578965410"))
	_add_box("Floor", AABB(Vector3(lo.x - WALL, -WALL, lo.z - WALL), Vector3(hi.x - lo.x + 2 * WALL, WALL, hi.z - lo.z + 2 * WALL)))
	_add_box("Ceiling", AABB(Vector3(lo.x - WALL, hi.y, lo.z - WALL), Vector3(hi.x - lo.x + 2 * WALL, WALL, hi.z - lo.z + 2 * WALL)))
	_add_box("WallLeft", AABB(Vector3(lo.x - WALL, 0, lo.z), Vector3(WALL, hi.y, hi.z - lo.z)))
	_add_box("WallRight", AABB(Vector3(glass.position.x, 0, lo.z), Vector3(hi.x - glass.position.x + WALL, hi.y, hi.z - lo.z)))
	_add_box("WallFront", AABB(Vector3(lo.x, 0, lo.z - WALL), Vector3(hi.x - lo.x, hi.y, WALL)))
	_add_box("WallBack", AABB(Vector3(lo.x, 0, hi.z), Vector3(hi.x - lo.x, hi.y, WALL)))
	# Wood wall panels standing slightly in front of the walls (one box each;
	# they sit on different walls, so they must not be merged).
	for n in _map.get_children():
		if String(n.name).begins_with("Panel_w"):
			_add_box(String(n.name), _aabb(n))

	# --- Bar counter (J-shaped, measured from Bar_301's vertices) -----------
	# Front bar along the customer side, a full-length return on the left and a
	# short return on the right. The bartender walks in from the right end.
	var c := _aabb(_map.get_node("Bar/Bar_301"))
	var h := c.size.y
	_add_box("CounterFront", AABB(Vector3(c.position.x, 0, c.position.z), Vector3(c.size.x, h, 0.47)))
	_add_box("CounterLeftReturn", AABB(Vector3(c.position.x, 0, c.position.z), Vector3(0.45, h, c.size.z)))
	_add_box("CounterRightReturn", AABB(Vector3(c.end.x - 0.55, 0, c.position.z), Vector3(0.55, h, 0.88)))
	# Back bar: a solid lower cabinet (worktop at ~0.74 m, where the coffee machine
	# sits) plus a thin back panel. Not one solid box: the cubbies above must stay
	# open so the interaction ray can reach bottles/glasses/machines inside them.
	var shelf := _aabb(_map.get_node("Bar/Bar_10"))
	_add_box("BackCabinet", AABB(shelf.position, Vector3(shelf.size.x, 0.74, shelf.size.z)))
	_add_box("BackPanel", AABB(Vector3(shelf.position.x, 0, shelf.end.z - 0.08), Vector3(shelf.size.x, shelf.size.y, 0.08)))

	# --- Furniture -----------------------------------------------------------
	for n in _map.get_children():
		var nm := String(n.name)
		if nm.begins_with("Stool_ANT"):
			_add_cylinder(nm, _aabb(n))
		elif nm.begins_with("Desk"):
			for part in n.get_children():
				var pn := String(part.name)
				if pn.begins_with("crp_Chair"):
					_add_box(pn, _aabb(part))
				elif pn.begins_with("Dining_table"):
					_add_cylinder(pn, _aabb(part))
		elif nm.begins_with("vidja_light"):
			_add_box(nm, _aabb(n))
	_add_box("CenterTable", _aabb(_map.get_node("Box190300")))
	# Palm: only the pot/trunk blocks, not the leaves.
	var palm := _aabb(_map.get_node("palm"))
	_add_cylinder("Palm", AABB(palm.get_center() - Vector3(0.45, palm.get_center().y, 0.45), Vector3(0.9, 1.5, 0.9)))

	var packed := PackedScene.new()
	var err := packed.pack(_body)
	if err == OK:
		err = ResourceSaver.save(packed, OUT_PATH)
	print("Wrote %s with %d shapes (err=%d)" % [OUT_PATH, _count, err])
	_body.free()
	_map.free()
	quit(0 if err == OK else 1)


func _add_box(label: String, box: AABB) -> void:
	var shape := BoxShape3D.new()
	shape.size = box.size
	_add_shape(label, shape, box.get_center())


## Vertical cylinder that fits inside the AABB footprint (stools, round tables).
func _add_cylinder(label: String, box: AABB) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = minf(box.size.x, box.size.z) * 0.5
	shape.height = box.size.y
	_add_shape(label, shape, box.get_center())


func _add_shape(label: String, shape: Shape3D, center: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = label
	cs.shape = shape
	cs.position = center
	_body.add_child(cs)
	cs.owner = _body
	_count += 1


## World-space AABB of every mesh under `n`. Transforms are accumulated by hand
## because the map is never added to the scene tree here.
func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in _meshes(n):
		var wa := _xf(mi) * mi.mesh.get_aabb()
		out = wa if first else out.merge(wa)
		first = false
	return out


func _xf(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D and p != _map:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return _map.transform * t


func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out
