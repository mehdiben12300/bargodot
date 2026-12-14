extends SceneTree
## Turns the downloaded models into game objects. Every model or pack in PACKS is
## split into its objects; each object is scaled to real size, re-centred so its
## origin is the centre of its base, and saved as:
##
##   holdable (glasses, bottles, coffee bags) - things the waiter carries:
##     assets/models/<dir>/items/<id>.res       mesh (with LODs)
##     scenes/items/<dir>/<id>.tscn              HoldableItem (pick up / place / bag)
##     resources/items/<id>.tres                 ItemData (bag + stock link)
##     resources/items/icons/<id>.png            bag icon (only when run with a window)
##   prop (chairs, tables) - furniture:
##     assets/models/<dir>/items/<id>.res + scenes/props/<dir>/<id>.tscn
##     (StaticBody3D with a simple collision; chairs are turned so they face -Z)
##
## Run WITHOUT --headless so the bag icons can be rendered. New icons must be
## imported before items can use them, so after adding models run it twice:
##   Godot_v4.7.2-stable_win64_console.exe --path <project> -s res://scripts/tools/build_items.gd
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> --import
##   Godot_v4.7.2-stable_win64_console.exe --path <project> -s res://scripts/tools/build_items.gd
## Then run build_furnishing.gd, which places these in the bar.

const ITEM_SCRIPT := preload("res://scripts/items/holdable_item.gd")
const GLASS_MATERIAL := preload("res://resources/materials/items/glass.tres")
const BILL_SCRIPT := preload("res://scripts/service/bill.gd")
const CERAMIC := preload("res://resources/materials/items/ceramic.tres")
const ITEM_DATA_DIR := "res://resources/items/"
## Capacity (ml) of each kind of glass.
const CAPACITY := {
	"Wine glass": 350, "Brandy glass": 300, "Cocktail glass": 220, "Champagne flute": 200,
	"Highball glass": 350, "Small glass": 180, "Tumbler": 300, "Rocks glass": 250,
	"Shot glass": 50, "Carafe": 1000, "Coffee cup": 300,
}
const ICON_DIR := "res://resources/items/icons/"

## Generic names for the branded bottles of the liquor pack: node -> [stock id, name].
const LIQUOR := {
	"Cointreau": ["orange_liqueur", "Orange liqueur"], "Olmeca": ["tequila", "Tequila"],
	"Becherovka": ["herbal_bitter", "Herbal bitter"], "Sortilege": ["maple_liqueur", "Maple whisky liqueur"],
	"Havana_Club": ["rum", "White rum"], "Kahlua": ["coffee_liqueur", "Coffee liqueur"],
	"Molinari_Sambuka": ["sambuca", "Sambuca"], "Pernod": ["anise", "Anise spirit"],
	"Chivas": ["scotch", "Scotch whisky"], "Crema_di_Limoncino": ["limoncello", "Limoncello cream"],
	"Baileys": ["irish_cream", "Irish cream"], "Absolut Vodka": ["vodka", "Vodka"],
	"Jagermeister": ["herbal_liqueur", "Herbal liqueur"], "Martel": ["cognac", "Cognac"],
	"Malibu": ["coconut_rum", "Coconut rum"], "Ramazzotti": ["amaro", "Amaro"],
	"Beefeater": ["gin", "London dry gin"], "Jameson": ["irish_whiskey", "Irish whiskey"],
	"Jack_Daniel's": ["tennessee_whiskey", "Tennessee whiskey"], "Curacao": ["blue_curacao", "Blue curaçao"],
}
## The glass pack's corked bottles used as stock: classified id -> [stock id, name].
const PACK_BOTTLES := {
	"bottle_01": ["syrup", "Sugar syrup"], "bottle_02": ["red_wine", "Red wine"],
	"bottle_03": ["red_wine", "Red wine"], "bottle_04": ["white_wine", "White wine"],
	"bottle_05": ["sparkling_wine", "Sparkling wine"],
}

## source: model; dir: output folder name; split: one object per RootNode child
## (else the whole model is one object); scale: model units -> metres, or height:
## target height in metres; kind: holdable/prop; namer: how objects are named.
var PACKS := [
	{"source": "res://assets/models/glassware/the_ultimate_glass_pack_cups_and_bottles.glb",
		"dir": "glassware", "split": true, "scale": 0.08, "kind": "holdable", "namer": "glass"},
	{"source": "res://assets/models/bottles/20_liquor_bottles.glb",
		"dir": "bottles", "split": true, "scale": 0.01, "kind": "holdable", "namer": "liquor"},
	{"source": "res://assets/models/coffee/coffee_pack.glb",
		"dir": "coffee", "split": false, "height": 0.22, "kind": "holdable", "namer": "coffee"},
	{"source": "procedural:coffee_cup", "dir": "coffee", "split": false, "scale": 1.0, "kind": "holdable", "namer": "cup"},
	{"source": "procedural:bill", "dir": "service", "split": false, "scale": 1.0, "kind": "holdable", "namer": "bill"},
	{"source": "res://assets/models/furniture/chairs_pack.glb",
		"dir": "furniture", "split": true, "scale": 0.82, "kind": "prop", "namer": "chair"},
	{"source": "res://assets/models/furniture/ladder_chair.glb",
		"dir": "furniture", "split": false, "height": 0.92, "kind": "prop", "namer": "ladder_chair"},
	{"source": "res://assets/models/furniture/pedestal_table.glb",
		"dir": "furniture", "split": false, "height": 0.75, "kind": "prop", "namer": "pedestal_table"},
	{"source": "res://assets/models/furniture/bistro_table.glb",
		"dir": "furniture", "split": false, "height": 0.75, "kind": "prop", "namer": "bistro_table"},
	{"source": "res://assets/models/furniture/pub_table.glb",
		"dir": "furniture", "split": false, "height": 0.76, "kind": "prop", "namer": "pub_table"},
]
## The glass pack's glasses and its bottles are not to the same real scale.
const GLASS_PACK_BOTTLE_SCALE := 0.065 / 0.08

var _icon_jobs: Array = []  # [mesh, icon path]
var _report: PackedStringArray = []


func _initialize() -> void:
	for d in [ITEM_DATA_DIR, ICON_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	for pack in PACKS:
		await _build_pack(pack)
	if DisplayServer.get_name() == "headless":
		push_warning("Headless run: bag icons were not rendered (run without --headless).")
	else:
		await _render_icons()
	print("\n".join(_report))
	quit()


func _build_pack(pack: Dictionary) -> void:
	var model: Node3D
	if (pack.source as String).begins_with("procedural:"):
		model = _procedural((pack.source as String).trim_prefix("procedural:"))
	else:
		model = (load(pack.source) as PackedScene).instantiate() as Node3D
	get_root().add_child(model)
	await process_frame  # global transforms are only valid once in the tree
	var objects: Array[Node] = []
	if pack.split:
		objects = model.find_child("RootNode", true, false).get_children()
		objects.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	else:
		objects = [model]
	var mesh_dir := "res://assets/models/%s/items/" % pack.dir
	var scene_dir := "res://scenes/%s/%s/" % ["items" if pack.kind == "holdable" else "props", pack.dir]
	for d in [mesh_dir, scene_dir]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
	var used := {}
	for obj in objects:
		var surfaces := _baked_surfaces(obj)
		if surfaces.is_empty():
			continue
		var bounds := _bounds(surfaces)
		var k: float = pack.get("scale", 1.0)
		if pack.has("height"):
			k = pack.height / bounds.size.y
		var info := _name(pack.namer, obj, surfaces, AABB(bounds.position * k, bounds.size * k), obj.find_children("*", "MeshInstance3D", true, false).size())
		if info.get("bottle_scale", false):
			k *= GLASS_PACK_BOTTLE_SCALE
		var base: String = info.id
		used[base] = used.get(base, 0) + 1
		var id: String = base if info.get("unique", false) and used[base] == 1 else "%s_%02d" % [base, used[base]]
		var yaw := _chair_yaw(surfaces, bounds) if pack.namer in ["chair", "ladder_chair"] else 0.0
		var mesh := _build_mesh(surfaces, bounds, k, yaw)
		var mesh_path := mesh_dir + id + ".res"
		ResourceSaver.save(mesh, mesh_path)
		mesh = load(mesh_path)
		var size := mesh.get_aabb().size
		if pack.kind == "holdable":
			_save_holdable(id, info, mesh, size, scene_dir)
		else:
			_save_prop(id, info, mesh, size, scene_dir, pack.namer)
		_report.append("%-28s %-22s %5.1f x %5.1f x %5.1f cm  %6d tris" % [id, String(obj.name).left(22), size.x * 100, size.y * 100, size.z * 100, _tris(mesh)])
	model.queue_free()
	await process_frame


## Name, id and stock link of one object.
func _name(namer: String, obj: Node, surfaces: Array, bb: AABB, parts: int) -> Dictionary:
	match namer:
		"glass":
			var label := _classify_glass(surfaces, bb, parts)
			var info := {"id": label.to_snake_case().replace(" ", "_"), "name": label, "stack": 6}
			if label in ["Bottle", "Carafe"]:
				info.bottle_scale = true
			if label != "Bottle":
				info.container = label.to_snake_case().replace(" ", "_")
				info.capacity = CAPACITY.get(label, 250)
			return info
		"cup":
			return {"id": "coffee_cup", "name": "Coffee cup", "unique": true, "stack": 6,
				"container": "cup", "capacity": CAPACITY["Coffee cup"], "desc": "Porcelain cup and saucer."}
		"bill":
			return {"id": "bill", "name": "Bill", "unique": true, "stack": 1, "script": BILL_SCRIPT,
				"desc": "A table's bill in its folder. Put it on the table, then collect the payment."}
		"liquor":
			var l: Array = LIQUOR.get(String(obj.name), [String(obj.name).to_snake_case(), String(obj.name)])
			return {"id": l[0] + "_bottle", "name": l[1], "stock": l[0], "unique": true, "stack": 4,
				"desc": "70 cl bottle. Stock item: the register counts it and pours from it."}
		"coffee":
			return {"id": "coffee_beans_bag", "name": "Coffee beans (1 kg)", "stock": "coffee_beans",
				"unique": true, "stack": 4, "desc": "1 kg bag of espresso beans, about 55 doses."}
		"chair":
			return {"id": "dining_chair", "name": "Chair"}
		_:
			return {"id": namer, "name": namer.capitalize(), "unique": true}


## Stock bottles of the glass pack get their stock name after the ids are known.
func _pack_bottle_info(id: String, info: Dictionary) -> Dictionary:
	if PACK_BOTTLES.has(id):
		var b: Array = PACK_BOTTLES[id]
		info = info.duplicate()
		info.stock = b[0]
		info.name = b[1]
		info.desc = "75 cl bottle. Stock item: the register counts it and pours from it."
		info.stack = 4
	return info


func _save_holdable(id: String, info: Dictionary, mesh: Mesh, size: Vector3, scene_dir: String) -> void:
	info = _pack_bottle_info(id, info)
	var data_path := ITEM_DATA_DIR + id + ".tres"
	var icon_path := ICON_DIR + id + ".png"
	var data := ItemData.new()
	data.name = info.name
	data.description = info.get("desc", "")
	data.max_stack = info.get("stack", 6)
	data.stock_id = StringName(info.get("stock", ""))
	data.scene_path = scene_dir + id + ".tscn"
	data.container = StringName(info.get("container", ""))
	data.capacity_ml = info.get("capacity", 0)
	data.stackable = info.get("stack", 6) > 1
	if ResourceLoader.exists(icon_path):
		data.icon = load(icon_path)
	ResourceSaver.save(data, data_path)
	_icon_jobs.append([mesh, icon_path, data_path])

	var root := Area3D.new()
	root.name = id.to_pascal_case()
	root.set_script(info.get("script", ITEM_SCRIPT))
	root.set("item_name", info.name)
	root.set("data", load(data_path))
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var shape := CylinderShape3D.new()
	shape.radius = maxf(size.x, size.z) * 0.5
	shape.height = size.y
	cs.shape = shape
	cs.position.y = size.y * 0.5
	_add(root, cs)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	_add(root, mi)
	_pack_and_save(root, data.scene_path)


func _save_prop(id: String, _info: Dictionary, mesh: Mesh, size: Vector3, scene_dir: String, namer: String) -> void:
	var root := StaticBody3D.new()
	root.name = id.to_pascal_case()
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	if namer.ends_with("table"):
		var cyl := CylinderShape3D.new()
		cyl.radius = minf(size.x, size.z) * 0.5
		# Stop just under the top so items standing on it stay reachable.
		cyl.height = size.y - 0.02
		cs.shape = cyl
		cs.position.y = cyl.height * 0.5
	else:
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
	_add(root, cs)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	_add(root, mi)
	_pack_and_save(root, scene_dir + id + ".tscn")


func _add(root: Node, child: Node) -> void:
	root.add_child(child)
	child.owner = root


func _pack_and_save(root: Node, path: String) -> void:
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, path)
	root.free()


## Every surface under `obj`, with vertices/normals/tangents moved into world
## space (model units, +Y up). Returns [{arrays, material}].
func _baked_surfaces(obj: Node) -> Array:
	var out := []
	var meshes: Array = obj.find_children("*", "MeshInstance3D", true, false)
	if obj is MeshInstance3D:
		meshes.append(obj)
	for mi: MeshInstance3D in meshes:
		if not mi.is_visible_in_tree():
			continue
		var xf := mi.global_transform
		var nb := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in verts.size():
				verts[i] = xf * verts[i]
			arrays[Mesh.ARRAY_VERTEX] = verts
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for i in normals.size():
				normals[i] = (nb * normals[i]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = normals
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var tan: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				for i in tan.size() / 4:
					var t := (xf.basis * Vector3(tan[i * 4], tan[i * 4 + 1], tan[i * 4 + 2])).normalized()
					tan[i * 4] = t.x
					tan[i * 4 + 1] = t.y
					tan[i * 4 + 2] = t.z
				arrays[Mesh.ARRAY_TANGENT] = tan
			# Bone weights and custom channels are meaningless once baked (and custom
			# channels would need their format flags carried over).
			for a in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
				arrays[a] = null
			out.append({"arrays": arrays, "material": mi.get_active_material(s)})
	return out


func _bounds(surfaces: Array) -> AABB:
	var bb := AABB()
	var first := true
	for s in surfaces:
		for v: Vector3 in s.arrays[Mesh.ARRAY_VERTEX]:
			if first:
				bb = AABB(v, Vector3.ZERO)
				first = false
			else:
				bb = bb.expand(v)
	return bb


## Yaw that turns a chair so its backrest is on +Z (the sitter faces -Z): the
## backrest is where the vertices high above the seat are.
func _chair_yaw(surfaces: Array, bb: AABB) -> float:
	var c := bb.get_center()
	var sum := Vector2.ZERO
	var n := 0
	for s in surfaces:
		for v: Vector3 in s.arrays[Mesh.ARRAY_VERTEX]:
			if v.y > bb.position.y + bb.size.y * 0.75:
				sum += Vector2(v.x - c.x, v.z - c.z)
				n += 1
	if n == 0 or sum.length() < 0.0001:
		return 0.0
	var d := sum / n
	return -atan2(d.x, d.y)


## Final mesh: rotated by `yaw` about the footprint centre, origin at the base
## centre, scaled by `k`, with generated LODs.
func _build_mesh(surfaces: Array, bb: AABB, k: float, yaw: float) -> ArrayMesh:
	var rot := Basis(Vector3.UP, yaw)
	var pivot := Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	var im := ImporterMesh.new()
	var moved := []
	var nb := AABB()
	var first := true
	for s in surfaces:
		var arrays: Array = (s.arrays as Array).duplicate()
		var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for i in verts.size():
			verts[i] = rot * (verts[i] - pivot) * k
			nb = AABB(verts[i], Vector3.ZERO) if first else nb.expand(verts[i])
			first = false
		arrays[Mesh.ARRAY_VERTEX] = verts
		if yaw != 0.0:
			var normals: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
			for i in normals.size():
				normals[i] = rot * normals[i]
			arrays[Mesh.ARRAY_NORMAL] = normals
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var tan: PackedFloat32Array = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
				for i in tan.size() / 4:
					var t := rot * Vector3(tan[i * 4], tan[i * 4 + 1], tan[i * 4 + 2])
					tan[i * 4] = t.x
					tan[i * 4 + 1] = t.y
					tan[i * 4 + 2] = t.z
				arrays[Mesh.ARRAY_TANGENT] = tan
		moved.append([arrays, s.material])
	# Re-centre after rotation (the footprint centre moves when turned).
	var fix := Vector3(-nb.get_center().x, -nb.position.y, -nb.get_center().z)
	for m in moved:
		var verts: PackedVector3Array = m[0][Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] += fix
		m[0][Mesh.ARRAY_VERTEX] = verts
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, m[0], [], {}, m[1])
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


## Simple items modelled in code: a porcelain cup on its saucer, a bill folder.
func _procedural(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = kind.to_pascal_case()
	var parts := []  # [mesh, transform]
	match kind:
		"coffee_cup":
			var saucer := CylinderMesh.new()
			saucer.top_radius = 0.068
			saucer.bottom_radius = 0.05
			saucer.height = 0.01
			saucer.radial_segments = 40
			var body := CylinderMesh.new()
			body.top_radius = 0.042
			body.bottom_radius = 0.03
			body.height = 0.07
			body.cap_top = false  # open, so the coffee inside shows
			body.radial_segments = 40
			var handle := TorusMesh.new()
			handle.inner_radius = 0.011
			handle.outer_radius = 0.019
			for m in [saucer, body, handle]:
				m.material = CERAMIC
			parts = [[saucer, Transform3D(Basis.IDENTITY, Vector3(0, 0.005, 0))],
				[body, Transform3D(Basis.IDENTITY, Vector3(0, 0.045, 0))],
				[handle, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.044, 0.05, 0))]]
		"bill":
			var leather := StandardMaterial3D.new()
			leather.albedo_color = Color(0.08, 0.05, 0.04)
			leather.roughness = 0.55
			var paper := StandardMaterial3D.new()
			paper.albedo_color = Color(0.95, 0.94, 0.9)
			var folder := BoxMesh.new()
			folder.size = Vector3(0.11, 0.012, 0.19)
			folder.material = leather
			var slip := BoxMesh.new()
			slip.size = Vector3(0.085, 0.002, 0.15)
			slip.material = paper
			parts = [[folder, Transform3D(Basis.IDENTITY, Vector3(0, 0.006, 0))],
				[slip, Transform3D(Basis(Vector3.UP, 0.08), Vector3(0, 0.013, 0.005))]]
	for p in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.transform = p[1]
		root.add_child(mi)
	return root


## Glass pack: bottles/carafes by height, stemmed glasses by a narrow waist
## above the foot, the rest by proportions.
func _classify_glass(surfaces: Array, bb: AABB, parts: int) -> String:
	var h := bb.size.y
	var w := maxf(bb.size.x, bb.size.z)
	if h > 0.25:
		return "Bottle" if parts > 1 else "Carafe"
	var bands := PackedFloat32Array()
	bands.resize(10)
	var c := bb.get_center()
	var src_bb := _bounds(surfaces)  # surfaces are still in model units
	var sc := src_bb.get_center()
	for s in surfaces:
		for v: Vector3 in s.arrays[Mesh.ARRAY_VERTEX]:
			var b := clampi(int((v.y - src_bb.position.y) / src_bb.size.y * 10.0), 0, 9)
			bands[b] = maxf(bands[b], Vector2(v.x - sc.x, v.z - sc.z).length())
	var top := bands[9]
	var widest := 0.0
	for b in bands:
		widest = maxf(widest, b)
	var waist := 1e9
	for b in range(1, 5):
		waist = minf(waist, bands[b])
	if waist < 0.35 * widest:  # stem
		if top > bands[6] * 1.3:
			return "Cocktail glass"
		if widest > top * 1.2:
			return "Brandy glass"
		if w / h < 0.38:
			return "Champagne flute"
		return "Wine glass"
	if h < 0.075:
		return "Shot glass" if w < 0.055 else "Rocks glass"
	if h > w * 1.6:
		return "Highball glass" if h >= 0.11 else "Small glass"
	return "Tumbler"


## Bag icons: each holdable mesh rendered on a transparent background.
func _render_icons() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	vp.add_child(cam)
	# Glass is nearly invisible on a transparent icon: draw it frosted instead.
	var frosted := StandardMaterial3D.new()
	frosted.albedo_color = Color(0.78, 0.86, 0.92)
	frosted.roughness = 0.25
	frosted.metallic_specular = 0.9
	var mi := MeshInstance3D.new()
	vp.add_child(mi)
	for job in _icon_jobs:
		var mesh: Mesh = job[0]
		mi.mesh = mesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			mi.set_surface_override_material(s, frosted if m == GLASS_MATERIAL else null)
		var bb := mesh.get_aabb()
		var r := bb.size.length() * 0.5
		cam.position = bb.get_center() + Vector3(0.35, 0.3, 1.0).normalized() * r / tan(deg_to_rad(15.0)) * 1.05
		cam.look_at(bb.get_center())
		for _i in 3:
			await process_frame
		vp.get_texture().get_image().save_png(ProjectSettings.globalize_path(job[1]))
	# New PNGs only become textures once Godot imports them, so ItemData links an
	# icon on the next run (see _save_holdable).
	_report.append("Rendered %d bag icons into %s (new icons are linked on the next run, after an import)" % [_icon_jobs.size(), ICON_DIR])


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += m.surface_get_array_index_len(s) / 3
	return t
