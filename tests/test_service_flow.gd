extends SceneTree
## End-to-end test of a table, played through the same interactions as the player
## (E on things, F to pour, the POS and the change window):
##   take the order with the pad -> tap it into the register -> espresso by hand
##   (unlock portafilter, grind, tamp, lock, cup, shot) -> cappuccino (knock out,
##   grind, tamp, shot, milk from the milk machine) ->
##   two glasses of water -> everything on a tray -> serve from the tray ->
##   bill from the bag onto the table -> cash, change from the wallet -> takings
##   dropped into the drawer. Also checks the bag only takes light things.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_service_flow.gd
## Exit code 0 = all checks passed.

const TABLE := 3

var player: Player
var hands: Hands
var economy: Node
var service: Node
var machine: EspressoMachine
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	economy = get_root().get_node("Economy")
	service = get_root().get_node("Service")
	service.enabled = false  # we seat the guests ourselves
	await _wait(40)
	hands = player.hands
	machine = get_root().find_child("EspressoMachineStation", true, false) as EspressoMachine
	var grinder := get_first_node_in_group(&"grinder") as Grinder
	var knock := get_root().find_child("KnockBox", true, false) as KnockBox
	var fridge := get_root().find_child("Fridge", true, false) as BarFridge
	var table := _table(TABLE)
	var wallet := get_first_node_in_group(&"wallet") as Wallet
	var espresso := _menu("Espresso")
	var cappuccino := _menu("Cappuccino")

	# --- The bag holds only light things -------------------------------------------
	var bag := get_first_node_in_group(&"player_inventory") as Inventory
	_check(bag.get_item_count(load("res://resources/items/order_pad.tres")) == 1 and bag.get_item_count(load("res://resources/items/pen.tres")) == 1, "order pad and pen in the bag")
	var cup1 := _free_cup()
	var cup1_at := cup1.global_position
	await _use(cup1)
	_check(cup1.held, "picked up a cup")
	_check(not hands.stash(cup1), "a cup doesn't go in the bag")
	await _use(_spot_surface(cup1, true), cup1_at)  # put it back where it stood on the cup warmer
	_check(not cup1.held, "cup put back")

	# --- Guests sit at table 3 and order --------------------------------------------
	var t: Dictionary = service.seat_now(TABLE, 2)
	_check(t.state == 1, "2 guests at table %d waiting to order" % TABLE)
	await _use(table)
	var waited := await _until(func() -> bool: return t.state == 2, 20.0)
	_check(t.state == 2, "order written on the pad (%.1f s): %s" % [waited, service.summary(t.order)])
	# Make the order known for the rest of the test.
	t.order = [espresso, cappuccino] as Array[MenuItem]
	t.served = [false, false] as Array[bool]
	t.water_needed = 2
	t.rounds = 3  # no extra round: they ask for the bill afterwards
	var check: String = service.ring_up_items(TABLE, service.unrung(TABLE))
	_check(check == "" and service.tab_total(TABLE) > 0.0, "order tapped into the register (tab €%.2f)" % service.tab_total(TABLE))

	# --- Espresso by hand ------------------------------------------------------------
	var head := _head_aim(0)
	await _use(machine, head)
	var pf := hands.get_item(Hands.Slot.RIGHT) as Portafilter
	_check(pf != null and pf.is_empty_basket(), "unlocked the portafilter from group head 1")
	var doses: int = grinder.doses
	await _use(grinder)
	await _choose("Single dose")
	_check(not pf.held and pf.locked, "portafilter in the grinder's fork, grinding")
	await _until(func() -> bool: return grinder.get_prompt(player).begins_with("Take"), 8.0)
	await _use(grinder)
	_check(pf.held and pf.dose == 1 and grinder.doses == doses - 1, "took the ground single dose (hopper %d -> %d)" % [doses, grinder.doses])
	_check(pf.tamped, "levelled by the grinder")
	await _use(machine, head)
	_check(not pf.held and pf.spot != null, "portafilter locked into group head 1")
	cup1 = _free_cup()
	await _use(cup1)
	await _use(machine, head)
	_check(not cup1.held and cup1.spot != null and cup1.spot.get_parent() == machine, "cup under group head 1")
	await _use(machine, head)
	_check(cup1.locked, "shot started")
	await _until(func() -> bool: return not cup1.locked, 20.0)
	_check(economy.identify(cup1.contents) == espresso and pf.used, "espresso in the cup, puck spent: %s" % cup1.display_name())
	await _use(machine, head)
	_check(cup1.held, "took the espresso")
	var tray := _tray()
	await _use(tray)
	_check(not cup1.held and cup1.spot and cup1.spot.get_parent() == tray, "espresso on the tray")

	# --- Cappuccino -------------------------------------------------------------------
	await _use(machine, head)
	_check(pf.held and pf.used, "unlocked the used portafilter")
	await _use(grinder)
	_check(pf.held, "grinder refuses a used portafilter")
	await _use(knock)
	await _until(func() -> bool: return pf.is_empty_basket(), 3.0)
	_check(pf.is_empty_basket(), "puck knocked out")
	await _use(grinder)
	await _choose("Single dose")
	await _until(func() -> bool: return grinder.get_prompt(player).begins_with("Take"), 8.0)
	await _use(grinder)
	await _use(machine, head)
	var cup2 := _free_cup()
	await _use(cup2)
	await _use(machine, head)
	await _use(machine, head)
	await _until(func() -> bool: return not cup2.locked, 20.0)
	await _use(machine, head)
	_check(cup2.held and economy.identify(cup2.contents) == espresso, "second espresso pulled for the cappuccino")
	# Milk machine: choose what the milk is for.
	var mm := get_root().find_child("MilkMachine", true, false) as MilkMachine
	var milk_before := mm.servings
	await _use(mm)
	await _choose("For a cappuccino")
	_check(not cup2.held and cup2.locked, "cup under the milk machine")
	await _until(func() -> bool: return not cup2.locked, 10.0)
	await _use(mm)
	_check(cup2.held and mm.servings == milk_before - 1, "took the cup from the milk machine")
	_check(economy.identify(cup2.contents) == cappuccino and cup2.quality_notes.is_empty(), "cappuccino: %s %s" % [cup2.display_name(), cup2.quality_notes])
	await _use(tray)
	_check(cup2.spot and cup2.spot.get_parent() == tray, "cappuccino on the tray")

	# --- Two glasses of water -------------------------------------------------------
	for i in 2:
		var glass := _free_water_glass()
		await _use(glass)
		await _use(fridge)
		await _choose("Still water")
		_check(hands.busy and not glass.contents.has(&"water"), "filling takes a moment (hands busy)")
		await _until(func() -> bool: return not hands.busy, 6.0)
		_check(glass.contents.has(&"water"), "glass of water %d" % (i + 1))
		await _use(tray)
	_check(tray.items().size() == 4, "tray loaded: %d items" % tray.items().size())

	# --- Serve from the tray ---------------------------------------------------------
	service.time_scale = 0.05  # drink up quickly (patience is scaled too, so reset the clock)
	t.ordered_at = service.clock()
	await _use(tray)
	_check(tray.held and hands.get_item(Hands.Slot.LEFT) == tray, "carrying the tray on the left hand")
	_check(hands.carrying_loaded_tray(), "no hurrying with a loaded tray")
	for i in 4:
		await _use(table, table.global_position + Vector3(0.1 * i, 0, 0))
	_check(t.served.count(true) == 2 and t.water_served == 2, "served 2 coffees + 2 waters from the tray (%d/%d, water %d)" % [t.served.count(true), t.served.size(), t.water_served])
	_check(not tray.is_loaded(), "tray empty")
	await _until(func() -> bool: return t.state == 3, 12.0)
	_check(t.state == 3, "they finished and ask for the bill")
	# Clear the empty cups and glasses onto the tray (makes room for the bill).
	for it in table.items_on():
		if it.dirty:
			await _use(it)
	_check(tray.items().size() == 4 and table.items_on().is_empty(), "cleared the table onto the tray (%d on the tray)" % tray.items().size())

	# --- Bill and cash payment --------------------------------------------------------
	var msg: String = service.print_bill(TABLE)
	_check(msg.begins_with("Bill"), msg)
	var bill_data: ItemData = null
	for s in bag.slots:
		if not s.is_empty() and s.item.properties.get("table", 0) == TABLE:
			bill_data = s.item
	_check(bill_data != null, "bill in the bag")
	hands.take_from_bag(bill_data)
	var bill := hands.next_to_place() as Bill
	_check(bill != null, "bill in hand")
	await _use(table)
	_check(bill.spot != null and t.state == 4, "bill on the table, they're reading it")
	await _until(func() -> bool: return t.state == 5, 5.0)
	_check(t.state == 5, "ready to pay")
	var takings_before := wallet.takings
	var cash_before := wallet.total()
	await _use(bill)
	var pay := get_first_node_in_group(&"payment_ui") as PaymentUI
	_check(pay.visible, "payment window open: %s" % t.payment.get("line", ""))
	var change: int = t.payment.change
	var amount: int = t.payment.amount
	var tip: int = t.payment.tip
	_check(wallet.total() == cash_before + int(t.payment.given), "their cash went into the wallet")
	# Count the change out: biggest pieces first.
	var left := change
	for d in Wallet.DENOMS:
		while left >= d and wallet.count(d) > 0:
			pay._take(d)
			left -= d
	_check(left == 0, "change counted: %s" % Wallet.text(change))
	pay._hand_over()
	await _wait(5)
	_check(not pay.visible and t.state == 0, "paid and leaving")
	_check(wallet.takings == takings_before + amount, "takings in the wallet: %s" % Wallet.text(wallet.takings))
	_check(wallet.total() == cash_before + amount + tip and wallet.tips == tip, "wallet: +%s bill, +%s tip" % [Wallet.text(amount), Wallet.text(tip)])

	# --- Drop the takings into the drawer --------------------------------------------
	var drawer: float = economy.money
	var reg := get_first_node_in_group(&"register_ui") as RegisterUI
	reg._drop_takings()
	_check(economy.money > drawer and wallet.takings == 0, "takings dropped: drawer €%.2f -> €%.2f" % [drawer, economy.money])

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


# --- Helpers ----------------------------------------------------------------------

## E on `target`, aiming at `aim` (defaults to the target's position).
func _use(target: Interactable, aim: Variant = null) -> void:
	await create_timer(0.3).timeout  # E has a short cooldown, like a real key press
	player.interactor.hit_point = aim if aim is Vector3 else target.global_position
	if not target.can_interact(player):
		print("     (can't use %s: '%s')" % [target.name, target.get_prompt(player)])
	target.interact(player)
	await _wait(14)


func _choose(label: String) -> void:
	await _wait(3)
	var menu := get_first_node_in_group(&"choice_menu") as ChoiceMenu
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(label) and not (b as Button).disabled:
			(b as Button).pressed.emit()
			await _wait(5)
			return
	_check(false, "menu option '%s'" % label)


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _head_aim(i: int) -> Vector3:
	var spot: PlacementSpot = machine.get_node(machine.group_heads[i])
	return spot.global_position + Vector3(0, 0.08, -0.05)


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


func _free_cup() -> HoldableItem:
	var warmer := get_root().find_child("CupWarmer", true, false) as PlacementSurface
	for s in warmer.get_spots():
		if not s.is_free() and not s.item.dirty and s.item.contents.is_empty():
			return s.item
	return null


func _free_water_glass() -> HoldableItem:
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and not h.held and h.spot and h.data and h.data.container == &"tumbler" and h.contents.is_empty() \
				and h.spot.get_parent().name == "Counter":
			return h
	return null


func _tray() -> Tray:
	for it in get_nodes_in_group(&"items"):
		if it is Tray:
			return it
	return null


func _pitcher() -> MilkPitcher:
	for it in get_nodes_in_group(&"items"):
		if it is MilkPitcher and not (it as MilkPitcher).held:
			return it
	return null


## The surface an item came from (to put it back): its spot's PlacementSurface.
var _origins := {}


func _spot_surface(item: HoldableItem, _remember: bool) -> PlacementSurface:
	return _origins.get(item, _nearest_surface(item))


func _nearest_surface(item: HoldableItem) -> PlacementSurface:
	var best: PlacementSurface = null
	var best_d := INF
	for s in get_root().find_children("*", "Area3D", true, false):
		if s is PlacementSurface and not (s is GuestTable):
			var free := false
			for sp in (s as PlacementSurface).get_spots():
				if sp.is_free():
					free = true
			if free:
				var d := (s as Node3D).global_position.distance_to(item.global_position)
				if d < best_d:
					best_d = d
					best = s
	return best


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
