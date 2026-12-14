extends SceneTree
## Prepares assets for the hands-on coffee and service workflow:
##   1. The Sanremo Opera model has its three portafilters baked into one mesh.
##      This splits that mesh into connected pieces, drops the pieces that form
##      each portafilter (handle, basket ring, spouts - found by their position
##      under the group heads) and saves the rest as
##      res://assets/models/coffee/sanremo_body_no_portafilters.res.
##      EspressoMachine swaps it in at runtime so removable portafilters fit.
##   2. Bag icons for the order pad and pen (drawn, 64x64 PNG).
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://scripts/tools/build_coffee_props.gd

const MACHINE := "res://assets/models/coffee/sanremo_opera_coffee_machine.glb"
const OUT_MESH := "res://assets/models/coffee/sanremo_body_no_portafilters.res"
const ICONS := "res://resources/items/icons/"

var _parent: PackedInt32Array


func _initialize() -> void:
	_strip_portafilters()
	_icons()
	quit()


func _strip_portafilters() -> void:
	# The machine exactly as placed in the bar, so the measured world zones line up.
	# (Not added to the tree: the stations' scripts would swap the mesh first.)
	var furnishing := (load("res://scenes/level/furnishing.tscn") as PackedScene).instantiate() as Node3D
	var model := furnishing.find_child("EspressoMachine", true, false) as Node3D
	var target: MeshInstance3D = null
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("Black_02_0"):
			target = mi
	if target == null:
		push_error("machine body mesh not found")
		return
	# Mesh data straight from the model file (the scene copy may be stored differently).
	var glb := (load(MACHINE) as PackedScene).instantiate()
	var mesh: Mesh = target.mesh
	for mi: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("Black_02_0"):
			mesh = mi.mesh
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Connected pieces (vertices welded by position).
	_parent.resize(verts.size())
	for i in verts.size():
		_parent[i] = i
	var weld := {}
	for i in verts.size():
		var k := (verts[i] * 10000.0).round()
		if weld.has(k):
			_union(i, weld[k])
		else:
			weld[k] = i
	for t in range(0, idx.size(), 3):
		_union(idx[t], idx[t + 1])
		_union(idx[t], idx[t + 2])
	var boxes := {}
	for i in verts.size():
		var r := _find(i)
		boxes[r] = AABB(verts[i], Vector3.ZERO) if not boxes.has(r) else (boxes[r] as AABB).expand(verts[i])
	# The portafilter pieces, measured in the bar (world metres): per group head
	# (x -0.84, -0.52, -0.20) a handle (0.04 x 0.058 x 0.152), the basket ring
	# (0.076 x 0.023 x 0.099) and the spouts (0.058 x 0.042 x 0.015), all between
	# y 0.93 and 1.005 and in front of z 0.64.
	var drop := {}
	var xf := Transform3D.IDENTITY
	var n: Node = target
	while n != furnishing and n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	for r in boxes:
		var wb: AABB = xf * (boxes[r] as AABB)
		var c := wb.get_center()
		var near_head := false
		for hx in [-0.84, -0.52, -0.2]:
			if absf(c.x - hx) < 0.07:
				near_head = true
		if near_head and wb.position.y > 0.93 and wb.end.y < 1.006 and wb.position.z < 0.64 \
				and wb.size.x < 0.09 and wb.size.z < 0.16:
			drop[r] = true
	print("Machine body: %d pieces, removing %d portafilter pieces" % [boxes.size(), drop.size()])
	# Rebuild the index buffer without the dropped pieces.
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if not drop.has(_find(idx[t])):
			kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
	arrays[Mesh.ARRAY_INDEX] = kept
	# Custom vertex channels need their format flags; the material doesn't use them.
	for ai in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arrays[ai] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, mesh.surface_get_material(0))
	out.resource_name = "sanremo_body_no_portafilters"
	var err := ResourceSaver.save(out, OUT_MESH)
	print("Wrote %s (%d -> %d triangles, err=%d)" % [OUT_MESH, idx.size() / 3, kept.size() / 3, err])
	furnishing.free()
	glb.free()


func _find(i: int) -> int:
	while _parent[i] != i:
		_parent[i] = _parent[_parent[i]]
		i = _parent[i]
	return i


func _union(a: int, b: int) -> void:
	var ra := _find(a)
	var rb := _find(b)
	if ra != rb:
		_parent[rb] = ra


# --- Icons --------------------------------------------------------------------------

func _icons() -> void:
	var pad := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	pad.fill(Color(0, 0, 0, 0))
	pad.fill_rect(Rect2i(14, 8, 36, 50), Color(0.96, 0.94, 0.86))
	pad.fill_rect(Rect2i(14, 8, 36, 6), Color(0.25, 0.35, 0.55))
	for y in range(20, 54, 6):
		pad.fill_rect(Rect2i(18, y, 28, 1), Color(0.55, 0.65, 0.8))
	for x in range(18, 48, 6):
		pad.fill_rect(Rect2i(x, 5, 2, 6), Color(0.6, 0.6, 0.62))
	pad.save_png(ICONS + "order_pad.png")
	var pen := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	pen.fill(Color(0, 0, 0, 0))
	for i in 44:
		var x := 12 + i
		var y := 52 - i
		pen.fill_rect(Rect2i(x - 2, y - 2, 5, 5), Color(0.1, 0.2, 0.55) if i > 6 else Color(0.75, 0.75, 0.78))
	pen.fill_rect(Rect2i(10, 52, 3, 3), Color(0.1, 0.1, 0.1))
	pen.fill_rect(Rect2i(44, 10, 3, 14), Color(0.8, 0.8, 0.82))
	pen.save_png(ICONS + "pen.png")
	var term := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	term.fill(Color(0, 0, 0, 0))
	term.fill_rect(Rect2i(18, 4, 28, 56), Color(0.1, 0.1, 0.11))
	term.fill_rect(Rect2i(22, 8, 20, 14), Color(0.25, 0.55, 0.75))
	for yy in range(28, 54, 8):
		for xx in range(22, 42, 7):
			term.fill_rect(Rect2i(xx, yy, 5, 5), Color(0.6, 0.6, 0.62))
	term.save_png(ICONS + "card_terminal.png")
	var cloth := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	cloth.fill(Color(0, 0, 0, 0))
	cloth.fill_rect(Rect2i(8, 16, 48, 34), Color(0.88, 0.88, 0.84))
	for yy in range(18, 50, 6):
		cloth.fill_rect(Rect2i(8, yy, 48, 1), Color(0.7, 0.3, 0.3))
	cloth.save_png(ICONS + "cloth.png")
	print("Wrote order_pad.png, pen.png")
