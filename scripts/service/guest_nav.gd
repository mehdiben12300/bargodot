class_name GuestNav
extends Node3D
## Where guests can walk and sit:
##   - bakes a navigation mesh at startup from the bar's static colliders
##     (walls, counter, tables, chairs), so guests walk around the furniture
##   - knows the entrance (the right-hand doorway in the front wall)
##   - finds the chairs around every numbered table; the long high table has
##     standing places instead (its stools are too close together)
## The Service autoload asks it for paths and seats.

## Front door: just outside (in the dark doorway) and the first step inside.
@export var door_outside := Vector3(3.27, 0.0, -8.05)
@export var door_inside := Vector3(3.27, 0.0, -7.05)
@export var agent_radius := 0.2

var _region: NavigationRegion3D
var _seats: Dictionary[int, Array] = {}
var _baked := false


func _ready() -> void:
	add_to_group(&"guest_nav")
	_region = NavigationRegion3D.new()
	_region.name = "GuestNavRegion"
	add_child(_region)
	# Wait for every static body to be in the physics world.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_bake()
	# Path queries need the map to have synced the new region.
	for i in 4:
		await get_tree().physics_frame
	_find_seats()


func _bake() -> void:
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.1
	nm.agent_radius = agent_radius
	nm.agent_height = 1.6
	nm.agent_max_climb = 0.2
	nm.agent_max_slope = 30.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	var root := get_parent()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	_region.navigation_mesh = nm
	_baked = nm.get_polygon_count() > 0


func is_ready() -> bool:
	return _baked


func entrance_outside() -> Vector3:
	return door_outside


func entrance_inside() -> Vector3:
	return door_inside


## Path between two floor points. `from_outside`: starts at the door, outside
## the navigation mesh; otherwise it ends there (leaving).
func path(from: Vector3, to: Vector3, from_outside: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var map := get_world_3d().navigation_map
	if from_outside:
		out.append(door_inside)
		out.append_array(_nav_path(map, door_inside, to))
	else:
		out.append_array(_nav_path(map, from, door_inside))
		out.append(door_outside)
	return out


func _nav_path(map: RID, a: Vector3, b: Vector3) -> PackedVector3Array:
	if not _baked:
		return PackedVector3Array([b])
	var p := NavigationServer3D.map_get_path(map, a, b, true)
	if p.is_empty():
		return PackedVector3Array([b])
	for i in p.size():
		p[i].y = 0.0
	# Finish exactly at the requested point (it can be just off the mesh, e.g.
	# right beside a chair).
	p.append(Vector3(b.x, 0.0, b.z))
	return p


## Seats of table n: [{pos, yaw, approach, sit}].
func seats_for(n: int) -> Array:
	return _seats.get(n, []).duplicate()


func _find_seats() -> void:
	var tables: Array[GuestTable] = []
	for t in get_tree().get_nodes_in_group(&"guest_tables"):
		tables.append(t)
	var chairs: Array[Node3D] = []
	for n in get_tree().root.find_children("Chair_*", "Node3D", true, false):
		chairs.append(n)
	var map := get_world_3d().navigation_map
	for c in chairs:
		var p := Vector3(c.global_position.x, 0.0, c.global_position.z)
		var best: GuestTable = null
		var best_d := 1.4
		for t in tables:
			var d := Vector2(t.global_position.x - p.x, t.global_position.z - p.z).length()
			if d < best_d:
				best_d = d
				best = t
		if best == null:
			continue
		var to_table := Vector3(best.global_position.x - p.x, 0, best.global_position.z - p.z).normalized()
		var right := to_table.cross(Vector3.UP).normalized()
		# Step in beside the chair, on whichever side has room.
		var approach := p + right * 0.5 - to_table * 0.1
		var other := p - right * 0.5 - to_table * 0.1
		if _baked:
			var ca := NavigationServer3D.map_get_closest_point(map, approach)
			var co := NavigationServer3D.map_get_closest_point(map, other)
			if ca.distance_to(approach) > co.distance_to(other):
				approach = other
		_add_seat(best.table_number, {"pos": p, "yaw": atan2(to_table.x, to_table.z), "approach": approach, "sit": true})
	# Long high table: standing places on the room side.
	for t in tables:
		if _seats.has(t.table_number):
			continue
		var centre := t.global_position
		for dx in [-1.05, -0.05, 0.85]:
			var pos := Vector3(centre.x + dx, 0.0, centre.z + 0.5)
			_add_seat(t.table_number, {"pos": pos, "yaw": PI, "approach": pos + Vector3(0, 0, 0.45), "sit": false})


func _add_seat(n: int, s: Dictionary) -> void:
	if not _seats.has(n):
		_seats[n] = []
	_seats[n].append(s)
