extends SceneTree
## Builds res://assets/map/bar_map.glb, the game's bar map, from the original FBX.
##
## The FBX is a ~36.5M-triangle render scene full of props. The game only keeps
## the room and the bar station; everything else (props, bottles, glasses,
## furniture, plants, lamps, the ceiling kit, render cameras...) is dropped, since
## the bar is furnished with separate, interactive assets (scenes/level/furnishing.tscn).
## Kept:
##   - the room shell: walls/floor (Box001, Plane001), ceiling (Rectangle001,
##     Box190301), wood wall panels (Panel_w*), the glass wall (Box1578965410/11)
##   - the bar station: counter (Bar/Bar_301), back-bar unit (Bar/Bar_10) and the
##     globe pendants hanging above it (Bar/Christmas_Decor_B80)
## Meshes above SIMPLIFY_ABOVE triangles are simplified (meshoptimizer, via Godot's
## LOD generator). Material names are kept, so bar_level.gd still applies the
## rebuilt materials from resources/materials/map/.
##
## Source: the original FBX if it is still in assets/map/FBX/, otherwise the current
## bar_map.glb itself (same node and material names, so the keep lists still apply).
## Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> -s res://scripts/tools/build_optimized_map.gd
## Then re-run build_bar_collisions.gd (it measures this map).

const FBX_SOURCE := "res://assets/map/FBX/FBX.fbx"
const OUT := "res://assets/map/bar_map.glb"

## Top-level map nodes kept (a trailing "*" matches by prefix). Everything else goes.
const KEEP_TOP: PackedStringArray = [
	"Box001", "Plane001", "Rectangle001", "Box190301", "Panel_w*",
	"Box1578965410", "Box1578965411", "Bar",
]
## Children of "Bar" kept.
const KEEP_BAR: PackedStringArray = ["Bar_301", "Bar_10", "Christmas_Decor_B80"]

## Meshes with more triangles than this are simplified to SIMPLIFY_RATIO of it.
## (200k: already-simplified meshes in bar_map.glb stay below it, so re-runs are stable.)
const SIMPLIFY_ABOVE := 200000
const SIMPLIFY_RATIO := 0.15


func _initialize() -> void:
	var source := FBX_SOURCE if ResourceLoader.exists(FBX_SOURCE) else OUT
	print("Source: ", source)
	var map := (load(source) as PackedScene).instantiate() as Node3D
	get_root().add_child(map)
	var before := _tris(map)

	_keep_only(map, KEEP_TOP)
	_keep_only(map.get_node("Bar"), KEEP_BAR)

	var cache := {}  # original mesh -> simplified mesh (meshes can be shared)
	for mi in map.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh as ArrayMesh
		if m and _mesh_tris(m) > SIMPLIFY_ABOVE:
			if not cache.has(m):
				cache[m] = _simplify(m, SIMPLIFY_RATIO)
				print("  simplified %s: %d -> %d tris" % [mi.name, _mesh_tris(m), _mesh_tris(cache[m])])
			(mi as MeshInstance3D).mesh = cache[m]

	var after := _tris(map)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(map, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(OUT))
	print("Wrote %s: %d -> %d triangles (err=%d)" % [OUT, before, after, err])
	quit(0 if err == OK else 1)


## Frees every child of `parent` whose name matches none of `keep`.
func _keep_only(parent: Node, keep: PackedStringArray) -> void:
	for c in parent.get_children():
		var kept := false
		for k in keep:
			if String(c.name) == k or (k.ends_with("*") and String(c.name).begins_with(k.trim_suffix("*"))):
				kept = true
		if not kept:
			parent.remove_child(c)
			c.free()


## Simplified copy of `m` keeping about `ratio` of its triangles (per surface).
func _simplify(m: ArrayMesh, ratio: float) -> ArrayMesh:
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(m.surface_get_primitive_type(s), m.surface_get_arrays(s), [], {},
				m.surface_get_material(s), m.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	var out := ArrayMesh.new()
	for s in im.get_surface_count():
		var arrays := im.get_surface_arrays(s)
		var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var best := full
		for l in im.get_surface_lod_count(s):  # LODs go from fine to coarse
			var idx := im.get_surface_lod_indices(s, l)
			if idx.size() >= full.size() * ratio:
				best = idx
		arrays = _compact(arrays, best)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, im.get_surface_material(s))
		out.surface_set_name(s, im.get_surface_name(s))
	return out


## Surface arrays using only the vertices referenced by `indices`.
func _compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var vcount: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(vcount)
	remap.fill(-1)
	var order := PackedInt32Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(indices.size())
	for i in indices.size():
		var v := indices[i]
		if remap[v] == -1:
			remap[v] = order.size()
			order.append(v)
		new_idx[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		var src = arrays[a]
		if a == Mesh.ARRAY_INDEX:
			out[a] = new_idx
		elif src == null or src.size() == 0 or a >= Mesh.ARRAY_CUSTOM0:
			out[a] = src if a < Mesh.ARRAY_CUSTOM0 else null
		else:
			var stride: int = src.size() / vcount
			var dst = src.duplicate()
			dst.resize(order.size() * stride)
			for i in order.size():
				for k in stride:
					dst[i * stride + k] = src[order[i] * stride + k]
			out[a] = dst
	return out


func _tris(n: Node) -> int:
	var t := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		t += _mesh_tris((mi as MeshInstance3D).mesh)
	return t


func _mesh_tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
