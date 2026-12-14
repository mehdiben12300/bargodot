extends SceneTree
## Save in the middle of a shift, go to the menu, Continue: the café comes back
## as it was - the time of day, the guests at their table (what they ordered,
## what's served), the drinks on their table, a dirty glass on the counter, a
## carafe of water in the hand, a printed bill in the bag.
## Uses its own save file (user://test_save_mid.json), never your real save.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_save.gd
## Exit code 0 = all checks passed.

const TABLE := 3

var game: Node
var service: Node
var economy: Node
var fails := 0


func _initialize() -> void:
	game = get_root().get_node("Game")
	service = get_root().get_node("Service")
	economy = get_root().get_node("Economy")
	game.save_path = "user://test_save_mid.json"
	game.new_career()
	game.auto_end_shift = false
	var main := await _load_bar()
	service.enabled = false
	var nav := get_first_node_in_group(&"guest_nav") as GuestNav
	var player := main.get_node("Player") as Player

	# --- A café in the middle of a shift --------------------------------------------------
	game.day_clock = 300.0
	var t: Dictionary = service.seat(TABLE, 2, &"regular")
	var seats := nav.seats_for(TABLE)
	for i in 2:
		var g := Guest.new()
		g.table = TABLE
		g.guest_name = ["Giulia", "Tom"][i]
		nav.add_child(g)
		g.seat = seats[i]
		g.global_position = seats[i].pos
		g.phase = Guest.Phase.SEATED
		t.guest_nodes.append(g)
		t.names.append(g.guest_name)
	service._all_seated(t)
	service._order_written(t, [_menu("Espresso"), _menu("Cappuccino")] as Array[MenuItem])
	service.ring_up(TABLE)
	# The espresso is served (Giulia is drinking it); the cappuccino isn't made yet.
	var table := _table(TABLE)
	var cup := _free_cup()
	cup.add_ingredient(&"coffee_beans")
	cup.make_hot()
	cup.spot.item = null
	cup.spot = null
	cup.set_meta(&"for_guest", t.guest_nodes[0])
	var p = table._place_point_at(table.global_position.lerp(t.guest_nodes[0].global_position, 0.6), cup)
	cup.place_on(table._spot_at(p))
	await _wait(5)
	_check(t.served[0] and not t.served[1], "espresso served, cappuccino still to come")
	# A dirty glass on the counter, a carafe of water in the hand, a bill in the bag.
	var glass := _item(&"tumbler")
	glass.set_dirty(true)
	var glass_at := glass.global_position
	var carafe := _item(&"carafe")
	carafe.spot.item = null
	carafe.spot = null
	player.hands.hold(carafe)
	carafe.add_ingredient(&"water", 4)
	var bag := get_first_node_in_group(&"player_inventory") as Inventory
	var bill_data := (load("res://resources/items/bill.tres") as ItemData).duplicate() as ItemData
	bill_data.properties = {"table": 5, "amount": 7.5}
	bill_data.name = "Bill table 5 (€7.50)"
	bag.add_item(bill_data)
	var money: float = economy.money

	game.save_game()
	_check(FileAccess.file_exists(game.save_path), "saved mid-shift")

	# --- Main menu, Continue ------------------------------------------------------------------
	main.queue_free()
	await _wait(5)
	for g in get_nodes_in_group(&"guests"):
		g.free()
	game.continue_career()
	main = await _load_bar()
	player = main.get_node("Player") as Player
	await _until(func() -> bool: return not get_nodes_in_group(&"guests").is_empty(), 6.0)
	await _wait(10)

	_check(absf(game.day_clock - 300.0) < 3.0, "same time of day (%s)" % game.clock_text())
	_check(is_equal_approx(economy.money, money), "same money")
	t = service.tables.get(TABLE, {})
	_check(not t.is_empty() and t.state == 2, "table %d still waiting for its drinks (state %s)" % [TABLE, t.get("state", "-")])
	var guests := get_nodes_in_group(&"guests")
	_check(guests.size() == 2 and (guests[0] as Guest).is_seated(), "both guests back on their chairs (%d)" % guests.size())
	_check(t.get("names", []) == ["Giulia", "Tom"] and t.get("kind") == &"regular", "same guests: %s (%s)" % [t.get("names", []), t.get("kind")])
	_check(Array(t.get("served", [])) == [true, false] and service.guest_waiting_for(TABLE, t.guest_nodes[1]) == "a cappuccino",
			"Tom still waits for his cappuccino")
	var on_table := 0
	for it in _table(TABLE).items_on():
		if it.contents.has(&"coffee_beans") and it.locked:
			on_table += 1
	_check(on_table == 1 and t.drinking == 1, "Giulia's espresso is back on the table, being drunk")
	var dirty_near := false
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and h.dirty and h.data and h.data.container == &"tumbler" and h.global_position.distance_to(glass_at) < 0.05:
			dirty_near = true
	_check(dirty_near, "the dirty glass is where it was")
	var held := player.hands.next_to_place()
	_check(held != null and held.data.container == &"carafe" and held.contents.get(&"water", 0) == 4, "carafe with 4 glasses of water in the hand")
	bag = get_first_node_in_group(&"player_inventory") as Inventory
	var bill_ok := false
	for slot in bag.slots:
		if not slot.is_empty() and int(slot.item.properties.get("table", 0)) == 5:
			bill_ok = is_equal_approx(float(slot.item.properties.amount), 7.5)
	_check(bill_ok, "the printed bill is still in the bag")

	# --- A broken save from an older version: only the trays, no cups or glasses -------
	game.save_game()
	var f := FileAccess.open(game.save_path, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	d.world = (d.world as Array).filter(func(e: Dictionary) -> bool: return e.get("kind") == "Tray")
	f = FileAccess.open(game.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	main.queue_free()
	await _wait(5)
	for g in get_nodes_in_group(&"guests"):
		g.free()
	game.continue_career()
	main = await _load_bar()
	await _wait(10)
	var counts := {}
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and h.data and h.is_container() and not h.is_stock_unit():
			counts[h.data.container] = int(counts.get(h.data.container, 0)) + 1
	_check(int(counts.get(&"cup", 0)) >= 12 and int(counts.get(&"tumbler", 0)) >= 14 and int(counts.get(&"carafe", 0)) >= 3,
			"a save without drinkware still gives a full bar: %s" % str(counts))

	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


func _load_bar() -> Node:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	current_scene = main
	await _wait(60)
	var nav := get_first_node_in_group(&"guest_nav") as GuestNav
	await _until(func() -> bool: return nav != null and nav.is_ready(), 6.0)
	return main


func _item(kind: StringName) -> HoldableItem:
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and not h.held and h.data and h.is_container() and h.data.container == kind and h.contents.is_empty() and not h.dirty \
				and h.spot and not (h.spot.get_parent() is Tray) and h.spot.get_parent().name == "Counter":
			return h
	return null


func _free_cup() -> HoldableItem:
	var warmer := get_root().find_child("CupWarmer", true, false) as PlacementSurface
	for s in warmer.get_spots():
		if not s.is_free() and not s.item.dirty and s.item.contents.is_empty():
			return s.item
	return null


func _table(n: int) -> GuestTable:
	for g in get_nodes_in_group(&"guest_tables"):
		if (g as GuestTable).table_number == n:
			return g
	return null


func _menu(name: String) -> MenuItem:
	for m: MenuItem in economy.menu:
		if m.display_name == name:
			return m
	return null


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
