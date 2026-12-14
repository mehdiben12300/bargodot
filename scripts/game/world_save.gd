class_name WorldSave
extends RefCounted
## Saving and restoring what stands around the café in the middle of a shift:
## cups, glasses, carafes, trays and bills - where they are (on which counter,
## table, tray or in which hand), what's in them, dirty or not, hot or not,
## served to which table. Bottles are saved by the Economy (fill levels).
##
## Used by Game.snapshot() / Game.apply_save() together with Service's tables
## and guests, so "Save & main menu" and "Continue" bring the café back as it was.

## The bar always has at least this much drinkware (kind -> [count, scene]):
## after loading, anything missing is put back out (a broken or old save can
## never leave the café without cups and glasses).
const MINIMUM := {
	&"cup": [12, "res://scenes/items/coffee/coffee_cup.tscn"],
	&"tumbler": [14, "res://scenes/items/glassware/tumbler_01.tscn"],
	&"carafe": [3, "res://scenes/items/glassware/carafe_01.tscn"],
}

## Item scripts that are saved here (plain drinkware, trays, bills).
const SAVED := ["HoldableItem", "Tray", "Bill"]


static func _kind(it: Node) -> String:
	var sc := it.get_script() as Script
	return String(sc.get_global_name()) if sc else ""


static func _saved(it: HoldableItem) -> bool:
	if not (_kind(it) in SAVED) or it.is_queued_for_deletion():
		return false
	if it is Tray or it is Bill:
		return true
	return it.is_container() and not it.is_stock_unit() and it.data != null and it.data.scene_path != ""


## Everything to save, as plain JSON-friendly data.
static func save(tree: SceneTree) -> Array:
	var root := tree.current_scene
	var hands := tree.get_first_node_in_group(&"hands") as Hands
	if root == null:
		return []
	var trays: Array[Tray] = []
	for it in tree.get_nodes_in_group(&"items"):
		if it is Tray:
			trays.append(it)
	var now := Time.get_ticks_msec() / 1000.0
	var out := []
	for node in tree.get_nodes_in_group(&"items"):
		var it := node as HoldableItem
		if it == null or not _saved(it):
			continue
		var e := {"kind": _kind(it)}
		if not (it is Tray):
			e.scene = it.data.scene_path
		if it is Bill:
			e.props = (it.data.properties as Dictionary).duplicate()
			e.name = it.data.name
		var c := {}
		for k in it.contents:
			c[String(k)] = it.contents[k]
		e.contents = c
		e.dirty = it.dirty
		e.hot = it.made_hot
		e.hot_left = it.hot_until - now
		e.served_table = it.served_table
		e.notes = Array(it.quality_notes)
		e.locked = it.locked
		e.lock_reason = it.lock_reason
		# Where it is.
		if it.held and hands:
			e.where = "hand"
			e.slot = 0 if hands.get_item(Hands.Slot.RIGHT) == it else 1
		elif it.get_parent() is GlassWasher:
			e.where = "washer"
		elif it.spot and it.spot.get_parent() is Tray:
			e.where = "tray"
			e.tray = trays.find(it.spot.get_parent())
		elif it.spot and it.spot.is_inside_tree():
			e.where = "spot"
			e.spot = String(root.get_path_to(it.spot))
			e.surface = String(root.get_path_to(it.spot.get_parent()))
			var p := it.spot.position
			e.pos = [p.x, p.y, p.z]
		else:
			e.where = "floor"
			var g := it.global_position
			e.pos = [g.x, g.y, g.z]
		if it is Tray:
			e.tray_index = trays.find(it)
		out.append(e)
	return out


## Puts the saved items back. The fresh scene's own cups, glasses, carafes and
## bills go first; trays are the ones the scene made, moved where they were.
static func restore(tree: SceneTree, data: Array) -> void:
	var root := tree.current_scene
	var hands := tree.get_first_node_in_group(&"hands") as Hands
	if root == null:
		return
	# A save without any cups or glasses in it (made by an older version) keeps
	# the bar's own fresh ones instead of wiping them.
	var has_drinkware := false
	for e: Dictionary in data:
		if e.get("kind") != "Tray" and e.get("kind") != "Bill":
			has_drinkware = true
	var trays: Array[Tray] = []
	for node in tree.get_nodes_in_group(&"items"):
		var it := node as HoldableItem
		if it is Tray:
			trays.append(it)
		elif it and _saved(it) and (has_drinkware or it is Bill):
			it.remove_from_world()
	if has_drinkware:
		for t in trays:
			for it in t.items():
				it.remove_from_world()
	# Trays first (their items go on them after).
	var held: Array = [null, null]
	for e: Dictionary in data:
		if e.get("kind") != "Tray":
			continue
		var idx := int(e.get("tray_index", -1))
		if idx < 0 or idx >= trays.size():
			continue
		var tray := trays[idx]
		if tray.held and hands:
			hands.release(tray)
			tray.held = false
		if tray.spot and tray.spot.item == tray:
			tray.spot.item = null
		tray.spot = null
		if e.where == "hand":
			held[int(e.get("slot", 1))] = tray
		else:
			_put(tree, root, tray, e)
	var now := Time.get_ticks_msec() / 1000.0
	for e: Dictionary in data:
		if e.get("kind") == "Tray":
			continue
		var scene := load(String(e.get("scene", ""))) as PackedScene
		if scene == null:
			continue
		var it := scene.instantiate() as HoldableItem
		if it == null:
			continue
		if e.get("kind") == "Bill" and it.data:
			var d := it.data.duplicate() as ItemData
			d.properties = e.get("props", {})
			d.name = String(e.get("name", d.name))
			it.data = d
		for k in e.get("contents", {}):
			it.contents[StringName(k)] = int(e.contents[k])
		it.dirty = bool(e.get("dirty", false))
		it.made_hot = bool(e.get("hot", false))
		it.hot_until = now + float(e.get("hot_left", -999.0))
		it.served_table = int(e.get("served_table", 0))
		it.quality_notes = PackedStringArray(e.get("notes", []))
		it.locked = bool(e.get("locked", false))
		it.lock_reason = String(e.get("lock_reason", ""))
		match String(e.get("where", "")):
			"hand":
				held[int(e.get("slot", 0))] = it
			"tray":
				var ti := int(e.get("tray", -1))
				if ti >= 0 and ti < trays.size():
					var tray := trays[ti]
					var s := tray.free_spot(tray.global_position, it)
					if s:
						s.add_child(it)
						it.spot = s
						s.item = it
						continue
				_put(tree, root, it, {})
			"washer":
				var washer := root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is GlassWasher)
				if not washer.is_empty():
					(washer[0] as GlassWasher).rack_add(it)
				else:
					_put(tree, root, it, {})
			_:
				_put(tree, root, it, e)
	# Into the hands last (right first, so the order of placing stays sensible).
	if hands:
		for slot in [0, 1]:
			var it: HoldableItem = held[slot]
			if it == null:
				continue
			if it.get_parent() == null:
				hands.add_child(it)
			hands.hold(it)
	tree.call_group(&"hud", &"refresh_hands")
	top_up(tree)


## Puts out cups, tumblers and carafes until the bar has its minimum of each
## (counting everything: on counters, tables, trays, in hands, dirty or not).
static func top_up(tree: SceneTree) -> int:
	var root := tree.current_scene
	if root == null:
		return 0
	var have := {}
	for node in tree.get_nodes_in_group(&"items"):
		var it := node as HoldableItem
		if it and not it.is_queued_for_deletion() and it.data and it.is_container() and not it.is_stock_unit():
			have[it.data.container] = int(have.get(it.data.container, 0)) + 1
	var free: Array[PlacementSpot] = []
	var warmer_free: Array[PlacementSpot] = []
	var warmer := root.find_child("CupWarmer", true, false) as PlacementSurface
	if warmer:
		for s in warmer.get_spots():
			if s.is_free() and not s.is_queued_for_deletion():
				warmer_free.append(s)
	var counter := root.find_child("Counter", true, false) as PlacementSurface
	if counter:
		for s in counter.get_spots():
			if s.is_free() and not s.is_queued_for_deletion() and not counter.spot_blocked(s, 0.04):
				free.append(s)
	var added := 0
	for kind: StringName in MINIMUM:
		var want: int = MINIMUM[kind][0]
		var scene := load(String(MINIMUM[kind][1])) as PackedScene
		for i in maxi(0, want - int(have.get(kind, 0))):
			var pool := warmer_free if kind == &"cup" and not warmer_free.is_empty() else free
			if pool.is_empty():
				break
			pool.pop_front().spawn(scene)
			added += 1
	return added


## Puts an item on the spot / surface it stood on (without telling the guests:
## nothing is "served" again), else on the floor or a free counter place.
static func _put(tree: SceneTree, root: Node, it: HoldableItem, e: Dictionary) -> void:
	var spot: PlacementSpot = null
	if e.get("where") == "spot":
		var s := root.get_node_or_null(NodePath(String(e.get("spot", "")))) as PlacementSpot
		if s and s.is_free() and not s.is_queued_for_deletion():
			spot = s
		else:
			var surface := root.get_node_or_null(NodePath(String(e.get("surface", "")))) as PlacementSurface
			var pos: Array = e.get("pos", [0, 0, 0])
			if surface:
				spot = surface._spot_at(Vector3(float(pos[0]), float(pos[1]), float(pos[2])))
	if spot == null and e.get("where") == "floor":
		var pos: Array = e.get("pos", [0, 1, 0])
		root.add_child(it)
		it.global_position = Vector3(float(pos[0]), float(pos[1]) + 0.05, float(pos[2]))
		DroppedBody.spawn(it, Vector3.ZERO)
		return
	if spot == null:
		var counter := root.find_child("Counter", true, false) as PlacementSurface
		if counter:
			for s in counter.get_spots():
				if s.is_free() and not s.is_queued_for_deletion():
					spot = s
					break
	if spot == null:
		it.queue_free()
		return
	if it.get_parent():
		it.reparent(spot, false)
	else:
		spot.add_child(it)
	it.transform = Transform3D.IDENTITY
	it.spot = spot
	spot.item = it
	it.collision_layer = 1 << (HoldableItem.LAYER - 1)
