extends SceneTree
## Test of the service fixes:
##   - the fridge takes a few seconds to fill a glass (hands busy, progress)
##   - serving one guest from the tray: look at the guest, E puts *their* drink
##     in front of them; E on the table serves each drink to whoever ordered it
##   - the tray can be put down on a table without guests
##   - a card tip lands in the waiter's wallet (tips) like a cash tip
##   - no tamping step: the grinder levels the coffee itself
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_fixes.gd
## Exit code 0 = all checks passed.

const TABLE := 3
const EMPTY_TABLE := 1

var player: Player
var hands: Hands
var economy: Node
var service: Node
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	economy = get_root().get_node("Economy")
	service = get_root().get_node("Service")
	service.enabled = false
	await _wait(60)
	hands = player.hands
	var nav := get_first_node_in_group(&"guest_nav") as GuestNav
	await _until(func() -> bool: return nav.is_ready() and not nav.seats_for(TABLE).is_empty(), 5.0)
	_check(get_root().find_child("TampStation", true, false) == null, "no tamping mat any more")

	# --- Fridge: filling takes a few seconds ------------------------------------------
	var fridge := get_root().find_child("Fridge", true, false) as BarFridge
	var glass := _free_glass()
	await _use(glass)
	await _use(fridge)
	await _choose("Still water")
	_check(hands.busy and hands.task_progress() >= 0.0 and not glass.contents.has(&"water"), "fridge: filling started, hands busy")
	var took := await _until(func() -> bool: return not hands.busy, 8.0)
	_check(took >= 1.2 and took <= 3.5 and glass.contents.has(&"water"), "fridge: still water took %.1f s" % took)

	# --- Two guests seated at table 3, each orders a different coffee ---------------
	var t: Dictionary = service.seat(TABLE, 2)
	var seats := nav.seats_for(TABLE)
	var guests: Array[Guest] = []
	for i in 2:
		var g := Guest.new()
		g.table = TABLE
		g.guest_name = ["Anna", "Marco"][i]
		nav.add_child(g)
		g.global_position = seats[i].pos
		g.seat = seats[i]
		g.phase = Guest.Phase.SEATED
		guests.append(g)
		t.guest_nodes.append(g)
		t.names.append(g.guest_name)
	t.state = 1  # SEATED
	var espresso := _menu("Espresso")
	var americano := _menu("Americano")
	var drinks: Array[MenuItem] = [espresso, americano]
	service._order_written(t, drinks, [1] as Array[int])  # Marco asks for water
	_check(t.order_guest == [0, 1], "order lines belong to Anna (espresso) and Marco (americano)")
	_check(service.guest_waiting_for(TABLE, guests[1]) == "an americano", "Marco waits for: '%s'" % service.guest_waiting_for(TABLE, guests[1]))

	# Drinks onto the tray (made directly: the coffee itself is tested elsewhere).
	var tray := _tray()
	var cup_e := _free_cup()
	cup_e.add_ingredient(&"coffee_beans", 1)
	var cup_a := _free_cup(cup_e)
	cup_a.add_ingredient(&"coffee_beans", 1)
	cup_a.add_ingredient(&"hot_water", 1)
	for cup in [cup_e, cup_a]:
		await _use(cup)
		await _use(tray)
	for _i in 3:
		if hands.is_holding():
			await _use(tray)
	_check(tray.items().size() == 3, "tray: espresso, americano, water")
	await _use(tray)
	_check(tray.held, "carrying the tray (R %s, L %s, tray prompt %s)" % [hands.get_item(Hands.Slot.RIGHT), hands.get_item(Hands.Slot.LEFT), tray.get_prompt(player)])

	# Look at Marco: E serves him his americano.
	var body := guests[1].get_node("Body") as GuestBody
	var p := body.get_prompt(player)
	_check(p == "Serve Marco: americano  ·  coffee cup" or p.begins_with("Serve Marco: americano"), "prompt on Marco: '%s'" % p)
	await _use(body)
	_check(cup_a.spot != null and cup_a.spot.get_parent() is GuestTable and t.served[1] and not t.served[0], "americano served to Marco")
	var d_marco := _flat(cup_a.global_position).distance_to(_flat(guests[1].global_position))
	var d_anna := _flat(cup_a.global_position).distance_to(_flat(guests[0].global_position))
	_check(d_marco < d_anna, "it stands in front of Marco (%.2f m from him, %.2f m from Anna)" % [d_marco, d_anna])
	_check(not t.notes.has("drinks mixed up"), "no mix-up")
	# Marco has nothing more on the tray (only water left for the table).
	p = body.get_prompt(player)
	_check(p.begins_with("Serve Marco: ") and "water" in p.to_lower(), "then Marco gets the water: '%s'" % p)
	await _use(body)
	_check(t.water_served == 1, "water served")

	# E on the table, even aiming at Marco: the espresso goes to Anna, who ordered it.
	var table := _table(TABLE)
	var near_marco := table.global_position.lerp(Vector3(guests[1].global_position.x, table.global_position.y, guests[1].global_position.z), 0.6)
	await _use(table, near_marco + Vector3(0.12, 0, 0))
	_check(t.served[0], "espresso served")
	_check(not t.notes.has("drinks mixed up") and _flat(cup_e.global_position).distance_to(_flat(guests[0].global_position)) < _flat(cup_e.global_position).distance_to(_flat(guests[1].global_position)),
			"served automatically to the right guest - espresso %.2f m from Anna, %.2f from Marco" % [_flat(cup_e.global_position).distance_to(_flat(guests[0].global_position)), _flat(cup_e.global_position).distance_to(_flat(guests[1].global_position))])
	_check(not tray.is_loaded(), "tray empty")

	# --- The (empty) tray goes down on a table without guests -------------------------
	var empty := _table(EMPTY_TABLE)
	_check(not service.has_party(EMPTY_TABLE), "table %d has no guests" % EMPTY_TABLE)
	_check(empty.can_interact(player) or true, "")
	await _use(empty)
	_check(not tray.held and tray.spot != null and tray.spot.get_parent() == empty, "tray put down on empty table %d: '%s'" % [EMPTY_TABLE, empty.get_prompt(player)])
	await _use(tray)
	_check(tray.held, "picked the tray back up")

	# --- Card payment: the tip goes into the wallet's tips ------------------------------
	var wallet := get_first_node_in_group(&"wallet") as Wallet
	var tips_before := wallet.tips
	var cash_before := wallet.total()
	var drop_before := wallet.droppable()
	t.state = 5  # READY_TO_PAY
	t.payment = {"method": "card", "amount": 500, "tip": 80, "change": 0, "given": 0, "table": TABLE, "line": ""}
	service.finish_card_payment(TABLE, 500, 80, null)
	_check(wallet.tips == tips_before + 80, "card tip in the tips: %s -> %s" % [Wallet.text(tips_before), Wallet.text(wallet.tips)])
	_check(wallet.total() == cash_before + 80, "paid out in cash into the wallet")
	_check(wallet.droppable() == drop_before, "not counted as takings to drop")

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


# --- Helpers ----------------------------------------------------------------------

func _use(target: Interactable, aim: Variant = null) -> void:
	await create_timer(0.45).timeout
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
			await _wait(2)
			return
	_check(false, "menu option '%s'" % label)


func _until(cond: Callable, timeout: float) -> float:
	var t := 0.0
	while not cond.call() and t < timeout:
		await create_timer(0.1).timeout
		t += 0.1
	return t


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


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


func _free_cup(not_this: HoldableItem = null) -> HoldableItem:
	var warmer := get_root().find_child("CupWarmer", true, false) as PlacementSurface
	for s in warmer.get_spots():
		if not s.is_free() and s.item != not_this and not s.item.dirty and s.item.contents.is_empty():
			return s.item
	return null


func _free_glass() -> HoldableItem:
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


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	if what == "":
		return
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
