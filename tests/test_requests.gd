extends SceneTree
## Test of the round of requested changes:
##   - the tray holds by size: 5 coffee cups, 8 tumblers
##   - a tray of empty glasses is filled with water at the fridge in one go;
##     a carafe filled at the fridge pours into every glass on the tray (F)
##   - E at the table serves every drink on the tray to the guest who ordered it
##   - a drink in the bare hand can be served (no tray needed)
##   - coffee cools down (hot / warm / cold) but stays hot on the cup warmer
##   - a served table drops off the order board ("drinking")
##   - after closing time guests can't order any more
##   - caffe latte goes in the same cup as a cappuccino
##   - no staff code on the register
##   - skills: training makes the waiter and the machines faster
##   - day report: top drinks and guest reviews
##   - saving halfway through a day keeps the time of day
##   - a tray of dirty glasses goes into the glass washer in one press, and back
##   - a wrong bill can be fixed at the register (old bill cancelled, guests happy)
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_requests.gd
## Exit code 0 = all checks passed.

const TABLE := 3

var player: Player
var hands: Hands
var economy: Node
var service: Node
var game: Node
var nav: GuestNav
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	economy = get_root().get_node("Economy")
	service = get_root().get_node("Service")
	game = get_root().get_node("Game")
	service.enabled = false
	game.auto_end_shift = false
	await _wait(60)
	hands = player.hands
	nav = get_first_node_in_group(&"guest_nav") as GuestNav
	await _until(func() -> bool: return nav.is_ready() and not nav.seats_for(TABLE).is_empty(), 5.0)

	# --- The day starts with the café closed ---------------------------------------------
	_check(game.day_running and not game.cafe_open and not service.enabled, "the day starts with the café closed")
	var clock0: float = game.day_clock
	await create_timer(0.6).timeout
	_check(is_equal_approx(game.day_clock, clock0), "the clock waits while closed (%s)" % game.clock_text())
	var reg0 := get_first_node_in_group(&"register_ui") as RegisterUI
	reg0.open()
	await _wait(2)
	_check(reg0._tabs.get_current_tab_control().name == "Business", "the register opens on Business while closed")
	var open_btn: Button = null
	for b in reg0.find_children("*", "Button", true, false):
		if (b as Button).text == "Open the café":
			open_btn = b
	_check(open_btn != null, "an 'Open the café' button")
	if open_btn:
		open_btn.pressed.emit()
	reg0.close()
	_check(game.cafe_open and service.enabled, "opened: guests can come in")
	await create_timer(0.6).timeout
	_check(game.day_clock > clock0, "the clock runs once open (%s)" % game.clock_text())
	service.enabled = false

	# --- More cups, glasses and carafes -----------------------------------------------
	var cups := 0
	var tumblers := 0
	var carafes := 0
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and h.data and h.is_container():
			match h.data.container:
				&"cup": cups += 1
				&"tumbler": tumblers += 1
				&"carafe": carafes += 1
	_check(cups >= 10 and tumblers >= 12 and carafes >= 3, "plenty of cups (%d), tumblers (%d), carafes (%d)" % [cups, tumblers, carafes])

	# --- Tray capacity by size ---------------------------------------------------------
	var tray := _tray()
	var cup_list := _items_of(&"cup", 6)
	var glass_list := _items_of(&"tumbler", 9)
	for i in 6:
		tray.load_item(cup_list[i], tray.global_position)
	_check(tray.items().size() == 5, "tray holds 5 cups (has %d)" % tray.items().size())
	_unload(tray)
	_check(tray.items().is_empty(), "tray cleared")
	for i in 9:
		tray.load_item(glass_list[i], tray.global_position)
	_check(tray.items().size() == 8, "tray holds 8 tumblers (has %d)" % tray.items().size())
	var spread := 0.0
	for it in tray.items():
		spread = maxf(spread, _flat(it.global_position).distance_to(_flat(tray.global_position)))
	await _wait(20)
	var min_gap := INF
	var its := tray.items()
	for a in its.size():
		for b in range(a + 1, its.size()):
			min_gap = minf(min_gap, _flat(its[a].global_position).distance_to(_flat(its[b].global_position)))
	_check(min_gap > 0.06, "glasses spread out on the tray (closest %.3f m apart)" % min_gap)
	_unload(tray)

	# --- Fill a tray of glasses at the fridge in one go -----------------------------------
	for i in 6:
		tray.load_item(glass_list[i], tray.global_position)
	await _use(tray)
	_check(tray.held, "carrying a tray of 6 empty glasses")
	var fridge := get_root().find_child("Fridge", true, false) as BarFridge
	_check(fridge.get_prompt(player).contains("6 empty glasses"), "fridge prompt: '%s'" % fridge.get_prompt(player))
	await _use(fridge)
	await _until(func() -> bool: return not hands.busy, 10.0)
	var full := 0
	for it in tray.items():
		if it.contents.has(&"water"):
			full += 1
	_check(full == 6, "all 6 glasses on the tray filled with water (%d)" % full)

	# --- Carafe: filled at the fridge, poured into the glasses on the tray (F) --------------
	for it in tray.items():
		it.empty_contents()
	var carafe := _items_of(&"carafe", 1)[0]
	hands.hold(carafe)
	await _use(fridge)
	await _until(func() -> bool: return not hands.busy, 10.0)
	_check(carafe.contents.get(&"water", 0) >= 5, "carafe filled at the fridge (%d glasses)" % carafe.contents.get(&"water", 0))
	hands.pour()
	full = 0
	for it in tray.items():
		if it.contents.has(&"water"):
			full += 1
	_check(full >= 5, "F with the carafe fills the glasses on the tray (%d)" % full)
	var counter := get_root().find_child("Counter", true, false) as PlacementSurface
	hands.release(carafe)
	carafe.place_on(counter._spot_at(counter.to_local(carafe.global_position) * Vector3(1, 0, 1)))

	# --- Guests: serve everything at once ---------------------------------------------------
	var t: Dictionary = service.seat(TABLE, 2)
	var guests := _bodies(t, ["Anna", "Marco"])
	t.state = 1
	var espresso := _menu("Espresso")
	var latte := _menu("Caffe latte")
	service._order_written(t, [espresso, latte] as Array[MenuItem], [0, 1] as Array[int])  # both ask for water
	_check(latte.glasses[0] == "cup", "caffe latte goes in the coffee cup like a cappuccino")
	var board_before: bool = service.needs_attention(t)
	# Tray down, clear it, then: espresso, latte (in a cup), 2 waters.
	await _unload_held_tray(tray, counter)
	var c1 := _free_cup()
	c1.add_ingredient(&"coffee_beans")
	c1.make_hot()
	var c2 := _free_cup(c1)
	c2.add_ingredient(&"coffee_beans")
	c2.add_ingredient(&"milk", 2)
	c2.make_hot()
	_check(c2.contents.get(&"milk", 0) == 2, "a whole latte fits in the cup")
	var w1 := glass_list[0]
	var w2 := glass_list[1]
	for g in [w1, w2]:
		g.empty_contents()
		g.add_ingredient(&"water")
	for it in [c2, w1, c1, w2]:
		tray.load_item(it, tray.global_position)
	await _use(tray)
	var table := _table(TABLE)
	var p := table.get_prompt(player)
	_check(p.contains("espresso to Anna") and p.to_lower().contains("latte to marco") and p.contains("2 waters"), "table prompt: '%s'" % p)
	await _use(table, table.global_position)
	_check(not t.served.has(false) and t.water_served == 2, "one E: everything served (%s, water %d)" % [t.served, t.water_served])
	_check(_flat(c1.global_position).distance_to(_flat(guests[0].global_position)) < _flat(c1.global_position).distance_to(_flat(guests[1].global_position)),
			"espresso in front of Anna")
	_check(_flat(c2.global_position).distance_to(_flat(guests[1].global_position)) < _flat(c2.global_position).distance_to(_flat(guests[0].global_position)),
			"latte in front of Marco")
	_check(not t.notes.has("drinks mixed up"), "no mix-ups")
	_check(service.needs_attention(t), "still on the board until tapped in: '%s'" % service.state_text(t))
	service.ring_up(TABLE)
	_check(board_before and not service.needs_attention(t) and service.state_text(t) == "drinking",
			"served table leaves the order board: '%s'" % service.state_text(t))

	# --- Serving by hand (no tray) ----------------------------------------------------------
	service._leave(t)
	await _wait(5)
	_clear_guests()
	t = service.seat(TABLE, 1)
	guests = _bodies(t, ["Lea"])
	t.state = 1
	service._order_written(t, [espresso] as Array[MenuItem])
	t.water_needed = 0
	await _unload_held_tray(tray, counter)
	var c3 := _free_cup()
	c3.add_ingredient(&"coffee_beans")
	c3.make_hot()
	await _use(c3)
	_check(hands.next_to_place() == c3, "espresso in the bare hand")
	var lea := guests[0].get_node("Body") as GuestBody
	_check(lea.get_prompt(player).begins_with("Serve Lea"), "prompt on Lea: '%s'" % lea.get_prompt(player))
	await _use(lea)
	_check(t.served[0] and not hands.is_holding(), "served by hand, no tray")

	# --- Temperature --------------------------------------------------------------------------
	var c4 := _free_cup()
	var warm_spot := c4.spot
	c4.spot.item = null
	c4.spot = null
	hands.hold(c4)  # off the cup warmer, in the hand
	c4.add_ingredient(&"coffee_beans")
	c4.make_hot(0.5)
	_check(c4.temperature_text() == "hot" and c4.display_name().contains("(hot)"), "fresh coffee is hot: '%s'" % c4.display_name())
	await create_timer(0.7).timeout
	_check(c4.temperature_text() == "warm", "then warm (%s)" % c4.temperature_text())
	c4.hot_until -= 200.0
	_check(c4.is_cold(), "and later cold (%s)" % c4.temperature_text())
	hands.release(c4)
	c4.place_on(warm_spot)
	c4.hot_until = Time.get_ticks_msec() / 1000.0 + 0.2
	await create_timer(0.5).timeout
	_check(c4.on_warmer() and c4.temperature_text() == "hot", "on the cup warmer it stays hot (%s)" % c4.temperature_text())
	c4.empty_contents()

	# --- Closing: no more orders ------------------------------------------------------------
	service._leave(t)
	await _wait(5)
	_clear_guests()
	game.closing_announced = true
	t = service.seat_now(TABLE, 2)
	game.day_running = true
	service.waiter_at_table(TABLE, player)
	await _wait(3)
	_check(t.state == 0 and t.order.is_empty(), "after closing, guests can't order (state %d)" % t.state)
	game.closing_announced = false
	_clear_guests()

	# --- Register: no staff code -------------------------------------------------------------
	var reg := get_first_node_in_group(&"register_ui") as RegisterUI
	reg.open()
	_check(not reg._lock.visible, "register opens without a staff code")
	reg.close()

	# --- Skills -------------------------------------------------------------------------------
	economy.money = 5000.0
	var walk_before := player.walk_speed
	var shot_before: float = (get_root().find_child("EspressoMachineStation", true, false) as EspressoMachine).shot_seconds
	_check(game.train("legs") and game.train("barista"), "trained: quick feet, barista")
	_check(player.walk_speed > walk_before * 1.05, "walks faster (%.2f -> %.2f m/s)" % [walk_before, player.walk_speed])
	var shot_after: float = (get_root().find_child("EspressoMachineStation", true, false) as EspressoMachine).shot_seconds
	_check(shot_after < shot_before * 0.9, "shots pull faster (%.1f -> %.1f s)" % [shot_before, shot_after])

	# --- Day report: top drinks and reviews ---------------------------------------------------
	game._reset_today()
	for d in ["Espresso", "Espresso", "Cappuccino", "Espresso", "Caffe latte", "Cappuccino", "Cola"]:
		game.record("drink", d)
	game.record("review", {"who": "Anna", "stars": 4.5, "text": "Lovely service!"})
	var top: Array = game.top_drinks(3)
	_check(top.size() == 3 and top[0][0] == "Espresso" and top[0][1] == 3 and top[1][0] == "Cappuccino", "top 3 drinks: %s" % str(top))
	var summary := get_first_node_in_group(&"day_summary_ui") as DaySummaryUI
	summary.show_report({"day": 1, "goals": [], "goals_done": 0, "level": 1, "xp": 0, "xp_next": 150, "money": 100.0, "rating": 4.5,
		"ratings": [4.5], "tips": 3.2, "top_drinks": top, "reviews": game.today.reviews})
	await _wait(2)
	var text := ""
	for l in summary.find_children("*", "Label", true, false):
		text += (l as Label).text + "\n"
	_check(text.contains("Top drinks") and text.contains("Espresso  ×3") and text.contains("Lovely service!") and text.contains("Tips"),
			"day report shows tips, top drinks and reviews")
	await process_frame
	await process_frame
	var next_btn: Button = null
	for b in summary.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Next day"):
			next_btn = b
	var screen := summary.get_viewport().get_visible_rect()
	_check(next_btn != null and next_btn.is_visible_in_tree() and screen.encloses(next_btn.get_global_rect()),
			"the 'Next day' button is on screen (%s in %s)" % [next_btn.get_global_rect() if next_btn else "-", screen.size])
	summary.visible = false
	paused = false

	# --- Saving mid-day keeps the clock -----------------------------------------------------
	game.day_running = true
	game.day_clock = 333.0
	var snap: Dictionary = game.snapshot()
	_check(snap.has("shift") and is_equal_approx(float(snap.shift.clock), 333.0), "a mid-day save stores the time of day")
	game.day_clock = 0.0
	game._resume(JSON.parse_string(JSON.stringify(snap.shift)))
	_check(is_equal_approx(game.day_clock, 333.0) and game.clock_text() != "08:00", "Continue resumes at %s" % game.clock_text())

	# --- Glass washer: a whole tray of dirty glasses in one press ----------------------
	_clear_guests()
	service.tables.clear()
	while hands.is_holding():
		var held_it := hands.next_to_place()
		hands.release(held_it)
		held_it.place_on(counter._spot_at(counter._place_point_at(counter.global_position + Vector3(randf_range(-2.0, 2.0), 0, 0), held_it)))
	await _wait(3)
	var wtray := _tray()
	if wtray.held:
		hands.release(wtray)
	_unload(wtray)
	var dirty_items: Array[HoldableItem] = []
	dirty_items.append_array(_items_of(&"tumbler", 4))
	dirty_items.append_array(_items_of(&"cup", 2))
	for it in dirty_items:
		it.set_dirty(true)
		wtray.load_item(it, wtray.global_position)
	_check(wtray.items().size() == 6, "tray with 4 dirty tumblers and 2 dirty cups (%d)" % wtray.items().size())
	if not wtray.held:
		if wtray.spot:
			wtray.spot.item = null
			wtray.spot = null
		hands.hold(wtray)
	var washer := get_root().find_child("GlassWasher", true, false) as GlassWasher
	washer.cycle_seconds = 0.5
	_check(washer.get_prompt(player).begins_with("Load the 6 dirty"), "washer prompt: '%s'" % washer.get_prompt(player))
	await _use(washer)
	_check(wtray.items().is_empty() and washer._rack.size() == 6, "one E: all 6 in the washer (rack %d, tray %d)" % [washer._rack.size(), wtray.items().size()])
	await _use(washer)  # nothing dirty left on the tray: E starts it
	_check(washer.state == GlassWasher.State.WASHING, "washer started with the tray in hand")
	await create_timer(0.8).timeout
	_check(washer.state == GlassWasher.State.CLEAN, "washed")
	await _use(washer)
	var clean_back := 0
	for it in wtray.items():
		if not it.dirty and it.contents.is_empty():
			clean_back += 1
	_check(clean_back == 6 and washer._rack.is_empty(), "one E: the 6 clean ones back on the tray (%d)" % clean_back)

	# --- A wrong bill, fixed at the register --------------------------------------------
	_clear_guests()
	service.tables.clear()
	paused = false
	game.closing_announced = false
	t = service.seat_now(TABLE, 1)
	_bodies(t, ["Nora"])
	t.state = 1
	service._order_written(t, [espresso] as Array[MenuItem])
	# Oops: an espresso AND a cola tapped in.
	service.ring_up_items(TABLE, [espresso, _menu("Cola")] as Array[MenuItem])
	var chk: Dictionary = service.tab_check(TABLE)
	_check(chk.extra.size() == 1 and chk.missing.is_empty(), "the register sees the wrong bill (extra: %s)" % service.summary(chk.extra))
	t.served = [true] as Array[bool]
	t.state = 3  # asks for the bill
	t.bill_asked_at = service.clock()
	var bag := get_first_node_in_group(&"player_inventory") as Inventory
	service.print_bill(TABLE)
	var bills_in_bag := func() -> int:
		var c := 0
		for slot in bag.slots:
			if not slot.is_empty() and int(slot.item.properties.get("table", 0)) == TABLE:
				c += slot.quantity
		return c
	_check(bills_in_bag.call() == 1, "wrong bill printed into the bag")
	# They get it on their table and notice the cola.
	var sat_before: float = t.satisfaction
	hands.take_from_bag(bag.slots.filter(func(sl: InventorySlot) -> bool: return not sl.is_empty() and int(sl.item.properties.get("table", 0)) == TABLE)[0].item)
	var bill_item := hands.next_to_place() as Bill
	var tbl := _table(TABLE)
	hands.release(bill_item)
	bill_item.place_on(tbl._spot_at(tbl._place_point_at(tbl.global_position, bill_item)))
	await _wait(3)
	_check(t.state == 4 and t.satisfaction < sat_before - 0.15 and t.get("overcharged", false), "guests notice they were charged for a cola (%.2f -> %.2f)" % [sat_before, t.satisfaction])
	# Fix it: void the cola, save.
	var msg: String = service.correct_tab(TABLE, [espresso] as Array[MenuItem])
	_check(msg.contains("corrected"), "bill corrected: '%s'" % msg)
	_check(not is_instance_valid(bill_item) or bill_item.is_queued_for_deletion(), "the wrong bill is taken off their table")
	_check(t.state == 3 and not t.bill_printed, "they wait for the new bill")
	_check(t.satisfaction > sat_before - 0.1 and not ", ".join(t.notes).contains("charged for"), "fixing it wins them back (%.2f -> %.2f)" % [sat_before, t.satisfaction])
	_check(service.tab_check(TABLE).extra.is_empty() and is_equal_approx(service.tab_total(TABLE), espresso.price), "the tab is just the espresso (%.2f)" % service.tab_total(TABLE))
	service.print_bill(TABLE)
	var amount := 0.0
	for slot in bag.slots:
		if not slot.is_empty() and int(slot.item.properties.get("table", 0)) == TABLE:
			amount = float(slot.item.properties.amount)
	_check(bills_in_bag.call() == 1 and is_equal_approx(amount, espresso.price), "the corrected bill is printed (%.2f)" % amount)

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


# --- Helpers ----------------------------------------------------------------------

func _bodies(t: Dictionary, names: Array) -> Array[Guest]:
	var out: Array[Guest] = []
	var seats := nav.seats_for(TABLE)
	for i in names.size():
		var g := Guest.new()
		g.table = TABLE
		g.guest_name = names[i]
		nav.add_child(g)
		g.global_position = seats[i].pos
		g.seat = seats[i]
		g.phase = Guest.Phase.SEATED
		t.guest_nodes.append(g)
		t.names.append(g.guest_name)
		out.append(g)
	return out


func _clear_guests() -> void:
	for g in get_nodes_in_group(&"guests"):
		g.free()


## Everything off the tray standing on the counter back onto the counter.
func _unload(tray: Tray) -> void:
	var counter := get_root().find_child("Counter", true, false) as PlacementSurface
	for it in tray.items():
		var p = null
		for attempt in 40:
			p = counter._place_point_at(counter.global_position + Vector3(randf_range(-2.5, 2.5), 0, randf_range(-0.1, 0.1)), it)
			if p != null:
				break
		if p == null:
			continue
		it.spot.item = null
		it.spot = null
		it.place_on(counter._spot_at(p))


func _unload_held_tray(tray: Tray, counter: PlacementSurface) -> void:
	if tray.held:
		hands.release(tray)
		var p = counter._place_point_at(Vector3(1.0, 0, -0.455), tray)
		tray.place_on(counter._spot_at(p))
	await _wait(2)
	_unload(tray)


func _items_of(kind: StringName, n: int) -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and not h.held and h.data and h.is_container() and h.data.container == kind and h.contents.is_empty() and not h.dirty \
				and not (h.spot and h.spot.get_parent() is Tray):
			out.append(h)
			if out.size() == n:
				break
	return out


func _free_cup(not_this: HoldableItem = null) -> HoldableItem:
	var warmer := get_root().find_child("CupWarmer", true, false) as PlacementSurface
	for s in warmer.get_spots():
		if not s.is_free() and s.item != not_this and not s.item.dirty and s.item.contents.is_empty():
			return s.item
	return null


func _tray() -> Tray:
	for it in get_nodes_in_group(&"items"):
		if it is Tray:
			return it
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


func _use(target: Interactable, aim: Variant = null) -> void:
	await create_timer(0.45).timeout
	player.interactor.hit_point = aim if aim is Vector3 else target.global_position
	if not target.can_interact(player):
		print("     (can't use %s: '%s')" % [target.name, target.get_prompt(player)])
	target.interact(player)
	await _wait(14)


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
