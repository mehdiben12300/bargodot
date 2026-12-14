extends Node
## Autoload "Service": the guests and the waiter's side of a café shift.
##
##   1. guests come in through the front door and walk to a clean table, sit
##      down, look at the menu and raise a hand ("!")
##   2. walk over, E on the table or a guest: out comes the order pad and pen
##      (they must be in your bag, and your hands free); each guest says what
##      they'd like while you write it down
##   3. at the cash register, tap the order in for that table (Tables tab) -
##      exactly what's on the pad: forgotten drinks are lost money, extra ones
##      upset the guests when they read the bill
##   4. make the coffee by hand (grinder -> group head -> shot; milk
##      steamed in the pitcher; hot water for an americano), put the cups and a
##      glass of water for each guest on a tray and serve them from the tray
##   5. they drink; then they ask for the bill: print it at the register (it goes
##      in your bag), put it on their table, and when they're ready E: they hand
##      you cash, you give the change from your wallet (they may tip by telling
##      you to keep some of it)
##   6. they get up and leave; clear the table (onto a tray) for the next guests
## Waiting too long costs tip; guests left without a single drink walk out.

signal tables_changed

enum State { FREE, SEATED, ORDERED, WANTS_BILL, BILL_ON_TABLE, READY_TO_PAY, ARRIVING }

const STATE_TEXT := ["free", "waiting to order", "waiting for drinks", "asks for the bill", "reading the bill", "ready to pay", "coming in"]
## Menu category weights for orders: coffee, wine, spirits, cocktails, soft drinks.
const CATEGORY_WEIGHT := [0.34, 0.2, 0.14, 0.26, 0.06]
## Ingredients of the coffees a guest can order in coffee-only mode.
const COFFEE_INGREDIENTS := [&"coffee_beans", &"milk", &"hot_water"]
const PAD := "res://resources/items/order_pad.tres"
const PEN := "res://resources/items/pen.tres"

const ORDER_LINES := [
	"%s, please.", "Could I have %s?", "I'll have %s, thanks.", "%s for me.", "Hmm... %s, please.",
	"Just %s.", "Can I get %s?",
]
## Chance that a guest ordering a coffee also asks for a glass of water.
const WATER_CHANCE := 0.35
const WATER_LINES := ["And a glass of water, please.", "Some water too, please.", "With a glass of water.", "And water, if you don't mind."]
const GUEST_NAMES := ["Anna", "Marco", "Sofia", "Luca", "Emma", "Karim", "Lea", "Tom", "Ines", "Yusuf", "Mia", "Paul", "Nora", "Sami"]

## Seconds between new guests arriving (randomised +-40 %).
@export var arrival_interval := 55.0
## Tables busy at once at the start; one more every `ramp_minutes`, up to max_busy.
@export var start_busy := 2
@export var max_busy := 5
@export var ramp_minutes := 4.0
## Multiplies every guest timer (1 = realistic-ish, lower = faster guests).
@export var time_scale := 1.0
## New guests arrive (tables already busy keep going either way).
@export var enabled := true
## Guests only order coffees (espresso, double, americano, cappuccino, latte).
@export var coffee_only := false
## Guests expect a glass of water with their coffee.
@export var water_with_coffee := true

var tables: Dictionary[int, Dictionary] = {}
## A regular's usual drink, by name (they order it again on later visits).
var usuals: Dictionary[String, MenuItem] = {}
var _next_arrival := 8.0
var _greet_check := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"service")
	_rng.randomize()


func _economy() -> Node:
	return get_node(^"/root/Economy")


func _nav() -> GuestNav:
	return get_tree().get_first_node_in_group(&"guest_nav") as GuestNav


func _table_node(n: int) -> GuestTable:
	for t in get_tree().get_nodes_in_group(&"guest_tables"):
		if (t as GuestTable).table_number == n:
			return t
	return null


func _state(n: int) -> Dictionary:
	if not tables.has(n):
		tables[n] = {"number": n, "state": State.FREE, "guest_nodes": [], "seated_at": 0.0}
	return tables[n]


func busy_tables() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in tables:
		if tables[n].state != State.FREE:
			out.append(tables[n])
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.number < b.number)
	return out


# --- Clock ----------------------------------------------------------------------

func _process(delta: float) -> void:
	# Only while the bar is loaded (not on the main menu).
	if get_tree().get_first_node_in_group(&"guest_tables") == null:
		return
	_clock += delta
	_next_arrival -= delta
	if enabled and _next_arrival <= 0.0:
		var factor: float = _game().arrival_factor() if _game() and _game().day_running else 1.0
		_next_arrival = arrival_interval * _rng.randf_range(0.6, 1.4) * time_scale * factor
		_seat_guests()
	for n in tables.keys():
		_update_table(tables[n], delta)
	_greet_check -= delta
	if _greet_check <= 0.0:
		_greet_check = 0.4
		_check_greetings()


func _update_table(t: Dictionary, _delta: float) -> void:
	_ambient_chatter(t)
	match t.state:
		State.ORDERED:
			var waited: float = _clock - t.ordered_at
			if t.first_served_at < 0.0 and waited > 420.0 * _pt(t):
				_notify("Table %d left without paying - nobody brought their drinks" % t.number, "bad")
				if _game():
					_game().record("walkout")
				_say(t, _line(t, "walkout"))
				if t.get("kind", &"normal") == &"influencer" and _game():
					_game().influence(-0.4)
					_notify("The influencer posted: %s  (reputation -0.4★)" % GuestTypes.any(GuestTypes.POST_BAD, _rng), "bad")
				_leave(t)
				return
			if t.first_served_at < 0.0 and waited > 240.0 * _pt(t) and not t.get("warned", false):
				t.warned = true
				_say(t, _line(t, "waiting"))
				_notify("Table %d is getting impatient" % t.number, "warning")
		State.BILL_ON_TABLE:
			if _clock >= t.pay_at:
				t.state = State.READY_TO_PAY
				_icon(t, "€")
				_notify("Table %d is ready to pay - go and take the payment" % t.number, "order")
				tables_changed.emit()


# --- Arrivals ---------------------------------------------------------------------

func _seat_guests() -> void:
	var busy := busy_tables().size()
	var allowed := mini(max_busy, start_busy + int(_clock / (ramp_minutes * 60.0)))
	if _game() and _game().day_running:
		allowed += _game().extra_tables()
	if busy >= allowed:
		return
	var free := _free_tables()
	if free.is_empty():
		if busy == 0:
			_notify("Guests are waiting at the door: clear a table for them", "warning")
		return
	var gt := free[_rng.randi() % free.size()]
	var max_guests := _max_guests(gt)
	var kind := GuestTypes.pick_kind(_rng)
	var guests := _rng.randi_range(1, max_guests)
	var rush: Dictionary = _game().current_rush() if _game() else {}
	if rush.get("name", "") == "Morning rush":
		# Commuters: mostly alone, often in a hurry.
		guests = 1 if _rng.randf() < 0.6 else mini(2, max_guests)
		if kind == &"normal" and _rng.randf() < 0.5:
			kind = &"hurry"
	_bring_in(seat(gt.table_number, guests, kind), gt)


func _free_tables() -> Array[GuestTable]:
	var free: Array[GuestTable] = []
	for node in get_tree().get_nodes_in_group(&"guest_tables"):
		var gt := node as GuestTable
		if _state(gt.table_number).state == State.FREE and _is_clean(gt) and not _has_guests(gt.table_number):
			free.append(gt)
	return free


func _max_guests(gt: GuestTable) -> int:
	var n := gt.seats
	var nav := _nav()
	if nav:
		n = mini(n, nav.seats_for(gt.table_number).size())
	return maxi(1, n)


func _bring_in(t: Dictionary, gt: GuestTable) -> void:
	var nav := _nav()
	if nav and not nav.seats_for(gt.table_number).is_empty():
		_walk_in(t, nav)
	else:
		_all_seated(t)


## A scheduled special guest (DayPlan.EVENTS) arrives. False if no clean table is free.
func start_event(id: StringName) -> bool:
	var free := _free_tables()
	if free.is_empty():
		return false
	var gt := free[0]
	match id:
		&"birthday":
			# The biggest free table, full.
			for f in free:
				if _max_guests(f) > _max_guests(gt):
					gt = f
			_bring_in(seat(gt.table_number, _max_guests(gt), &"birthday"), gt)
		&"inspector", &"influencer":
			gt = free[_rng.randi() % free.size()]
			_bring_in(seat(gt.table_number, 1, id), gt)
		_:
			return false
	Snd.play(&"door_chime")
	return true


## Seats `guests` at table n (fresh state). Without a GuestNav in the scene
## they are seated at once (no bodies); otherwise they walk in first.
func seat(n: int, guests: int, kind: StringName = &"normal") -> Dictionary:
	var t := _state(n)
	t.state = State.ARRIVING
	t.kind = kind
	t.chats = {}
	t.greeted = false
	t.next_chatter = _clock + _rng.randf_range(15.0, 35.0)
	t.guests = guests
	t.seated_at = _clock
	t.ordered_at = _clock
	t.order = [] as Array[MenuItem]
	t.served = [] as Array[bool]
	t.order_guest = [] as Array[int]  # who ordered each line (-1 = for the table)
	t.tab = [] as Array[MenuItem]
	t.rung_from = 0
	t.first_served_at = -1.0
	t.satisfaction = 1.0
	t.drinking = 0
	t.rounds = 0
	t.rounds_rung = 0
	t.bill_printed = false
	t.warned = false
	t.notes = [] as PackedStringArray
	t.water_needed = 0
	t.water_served = 0
	t.water_for = []  # seat indices of the guests who asked for water
	t.guest_nodes = []
	t.names = []
	t.payment = {}
	tables_changed.emit()
	return t


## Test/fallback: seat immediately, ready to order.
func seat_now(n: int, guests: int, kind: StringName = &"normal") -> Dictionary:
	var t := seat(n, guests, kind)
	_all_seated(t)
	return t


func _walk_in(t: Dictionary, nav: GuestNav) -> void:
	var seats := nav.seats_for(t.number)
	seats.shuffle()
	Snd.play(&"door_chime", nav.entrance_inside())
	Snd.play(&"door_open", nav.entrance_inside(), -6.0)
	get_tree().call_group(&"ambience", &"door_opened")
	var waiting := [t.guests]
	for i in t.guests:
		var g := Guest.new()
		g.table = t.number
		g.guest_name = _new_name(t, i)
		g.kind_label = GuestTypes.label(t.kind) if i == 0 else ""
		t.names.append(g.guest_name)
		nav.add_child(g)
		g.global_position = nav.entrance_outside() + Vector3(_rng.randf_range(-0.2, 0.2), 0, -0.3 * i)
		g.walk_to_seat(nav.path(g.global_position, seats[i].approach, true), seats[i])
		t.guest_nodes.append(g)
		g.seated.connect(func() -> void:
			waiting[0] -= 1
			if waiting[0] == 0 and t.state == State.ARRIVING:
				_all_seated(t))
		await get_tree().create_timer(0.9).timeout
	Snd.play(&"door_close", nav.entrance_inside(), -8.0)


func _all_seated(t: Dictionary) -> void:
	t.state = State.SEATED
	t.seated_at = _clock
	_icon(t, "!")
	_notify("%d guest%s sat at table %d%s - take their order" % [t.guests, "" if t.guests == 1 else "s", t.number, _kind_note(t)], "order")
	tables_changed.emit()


func _has_guests(n: int) -> bool:
	for g in get_tree().get_nodes_in_group(&"guests"):
		if (g as Guest).table == n:
			return true
	return false


## A table is clean when it has been wiped and only carafes (table water) stand on it.
func _is_clean(gt: GuestTable) -> bool:
	if gt.needs_wipe:
		return false
	for it in gt.items_on():
		if not (it.is_container() and it.data.container == &"carafe" and not it.dirty):
			return false
	return true


# --- Taking the order -------------------------------------------------------------

func table_needs_waiter(n: int) -> bool:
	return tables.has(n) and tables[n].state == State.SEATED


func table_prompt(n: int) -> String:
	return "Take the order of table %d (%d guest%s)" % [n, tables[n].guests, "" if tables[n].guests == 1 else "s"]


## Why the order can't be taken right now ("" = it can).
func order_blocker(player: Node) -> String:
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	if bag and (not _bag_has(bag, PAD) or not _bag_has(bag, PEN)):
		return "You need your order pad and pen (in your bag) to take the order"
	if player is Player and (player as Player).hands.is_holding():
		return "Put down what you're holding to write the order"
	return ""


func _bag_has(bag: Inventory, path: String) -> bool:
	for slot in bag.slots:
		if not slot.is_empty() and slot.item.resource_path == path:
			return true
	return false


## E on a table/guest that is waiting to order: the guests order one by one
## while the waiter writes it on the pad.
func waiter_at_table(n: int, player: Node = null) -> void:
	var t := _state(n)
	if t.state != State.SEATED or t.get("ordering", false):
		return
	if _closed():
		on_closing()
		return
	if player == null:
		player = get_tree().get_first_node_in_group(&"player")
	var why := order_blocker(player)
	if why != "":
		_notify(why, "warning")
		Snd.play(&"error")
		return
	var waited: float = _clock - t.seated_at
	if waited > 120.0 * _pt(t):
		t.satisfaction -= 0.1
		t.notes.append("waited to order")
	var drinks := _pick_drinks(t.guests)
	var usual := _regular_usual(t, drinks)
	t.ordering = true
	_icon(t, "")
	var lines := []
	for i in drinks.size():
		var who: String = t.names[i] if i < t.names.size() else "Guest %d" % (i + 1)
		var phrase: String = ORDER_LINES[_rng.randi() % ORDER_LINES.size()] % _article(drinks[i].display_name)
		phrase = phrase.substr(0, 1).to_upper() + phrase.substr(1)
		if i == 0 and usual != "":
			phrase = usual
		lines.append({"who": who, "text": phrase, "item": drinks[i], "guest": t.guest_nodes[i] if i < t.guest_nodes.size() else null})
	# Each coffee drinker decides for themselves whether they'd like a glass of
	# water with it - and says so. Only those glasses are needed.
	var water_for: Array[int] = []
	for i in lines.size():
		if water_with_coffee and drinks[i].category == 0 and _rng.randf() < WATER_CHANCE:
			lines[i].text += " " + WATER_LINES[_rng.randi() % WATER_LINES.size()]
			water_for.append(i)
	var ui := get_tree().get_first_node_in_group(&"order_pad_ui")
	if ui and player is Player:
		ui.write_order(n, lines, player, func() -> void: _order_written(t, drinks, water_for))
	else:
		_order_written(t, drinks, water_for)


## `water_for`: the guests (seat index) who asked for a glass of water.
func _order_written(t: Dictionary, drinks: Array[MenuItem], water_for: Array[int] = []) -> void:
	t.ordering = false
	if t.state != State.SEATED:
		return
	t.rung_from = t.order.size()
	# One drink per guest, in seat order; a bottle for the group is for the table.
	var shared: bool = drinks.size() == 1 and drinks[0].serve_bottle and t.guests > 1
	for i in drinks.size():
		t.order.append(drinks[i])
		t.served.append(false)
		t.order_guest.append(-1 if shared else i)
	t.state = State.ORDERED
	t.ordered_at = _clock
	t.first_served_at = -1.0 if t.rounds == 0 else t.first_served_at
	t.round_start = _clock
	t.warned = false
	t.rounds += 1
	t.water_needed += water_for.size()
	var wf: Array = t.get("water_for", [])
	wf.append_array(water_for)
	t.water_for = wf
	var water := ""
	if not water_for.is_empty():
		water = " + %d glass%s of water" % [water_for.size(), "" if water_for.size() == 1 else "es"]
	_notify("Table %d: %s%s - tap it into the register" % [t.number, _summary(drinks), water], "order")
	tables_changed.emit()


func _article(drink: String) -> String:
	var low := drink.to_lower()
	return ("an " if low[0] in "aeiou" else "a ") + low


## One drink per guest, from what the bar can currently make.
func _pick_drinks(guests: int) -> Array[MenuItem]:
	var e := _economy()
	var out: Array[MenuItem] = []
	if coffee_only:
		var options: Array[MenuItem] = []
		for m: MenuItem in e.menu:
			if _is_coffee(m):
				options.append(m)
		for g in guests:
			if not options.is_empty():
				out.append(options[_rng.randi() % options.size()])
		return out
	if guests >= 3 and _rng.randf() < 0.15:
		for m: MenuItem in e.menu:
			if m.serve_bottle and _sold(m) and e.units(m.recipe.keys()[0]) > 0:
				out.append(m)
				return out
	var special := _special_item()
	for g in guests:
		# The drink of the day sells: about one guest in four goes for it.
		if special and _rng.randf() < 0.25:
			out.append(special)
			continue
		var cat := _weighted_category()
		var options: Array[MenuItem] = []
		for m: MenuItem in e.menu:
			if m.category == cat and not m.serve_bottle and _sold(m) and _in_stock(m):
				options.append(m)
		if options.is_empty():
			for m: MenuItem in e.menu:
				if not m.serve_bottle and _sold(m) and _in_stock(m):
					options.append(m)
		if not options.is_empty():
			out.append(options[_rng.randi() % options.size()])
	return out


## On sale with the licences bought (Game autoload).
func _sold(m: MenuItem) -> bool:
	var game := get_node_or_null(^"/root/Game")
	return game == null or game.sells(m)


func _game() -> Node:
	return get_node_or_null(^"/root/Game")


func _is_coffee(m: MenuItem) -> bool:
	if m.category != 0 or m.serve_bottle:
		return false
	for id in m.recipe:
		if not (id in COFFEE_INGREDIENTS):
			return false
	return true


func _in_stock(m: MenuItem) -> bool:
	var e := _economy()
	for id in m.recipe:
		if e.get_stock(id) and e.servings(id) < m.recipe[id]:
			return false
	return true


func _weighted_category() -> int:
	# The weather shifts what people want (coffee when it's cold, soft drinks when it's hot).
	var mult: Array = [1.0, 1.0, 1.0, 1.0, 1.0]
	if _game() and _game().day_running:
		mult = DayPlan.weather(_game().weather_id()).cat
	var w: Array[float] = []
	var total := 0.0
	for i in CATEGORY_WEIGHT.size():
		w.append(CATEGORY_WEIGHT[i] * float(mult[i]))
		total += w[i]
	var r := _rng.randf() * total
	for i in w.size():
		r -= w[i]
		if r <= 0.0:
			return i
	return 0


## Today's drink of the day, if it can be made now.
func _special_item() -> MenuItem:
	var g := _game()
	if g == null or not g.day_running or g.special_drink() == "":
		return null
	var m := _menu_named(g.special_drink())
	return m if m and _sold(m) and _in_stock(m) else null


func is_special(m: MenuItem) -> bool:
	return m != null and _game() != null and _game().day_running and m.display_name == _game().special_drink()


# --- Guests as interaction targets ------------------------------------------------

## What E on a guest of table n would do ("" = nothing).
func guest_prompt(n: int, player: Node) -> String:
	if not tables.has(n):
		return ""
	var t: Dictionary = tables[n]
	if t.state == State.SEATED and not t.get("ordering", false):
		var why := order_blocker(player)
		return why if why != "" else table_prompt(n)
	if t.state == State.READY_TO_PAY:
		return "Take the payment from table %d" % n
	return ""


func guest_action(n: int, player: Node) -> void:
	if not tables.has(n):
		return
	var t: Dictionary = tables[n]
	if t.state == State.SEATED:
		waiter_at_table(n, player)
	elif t.state == State.READY_TO_PAY:
		var bill := _bill_on(n)
		if bill:
			collect_payment(bill)


func table_mood_text(n: int) -> String:
	if not tables.has(n):
		return "Guest"
	var t: Dictionary = tables[n]
	var s: float = t.get("satisfaction", 1.0)
	var mood := "happy" if s >= 0.95 else ("fine" if s >= 0.75 else ("annoyed" if s >= 0.5 else "unhappy"))
	return "Guest, %s - %s" % [mood, STATE_TEXT[t.state]]


func _bill_on(n: int) -> Bill:
	var gt := _table_node(n)
	if gt == null:
		return null
	for it in gt.items_on():
		if it is Bill and (it as Bill).table() == n:
			return it
	return null


# --- Serving ----------------------------------------------------------------------

## Called by every HoldableItem put down on a spot.
func on_item_placed(item: HoldableItem) -> void:
	var gt := _surface_of(item)
	if gt == null:
		return
	var t := _state(gt.table_number)
	if item is Bill:
		_bill_placed(item as Bill, gt, t)
		return
	if t.state != State.ORDERED:
		return
	if _is_water(item):
		t.water_served += 1
		item.served_table = t.number
		item.set_locked(true, "Table %d's water" % t.number)
		_notify("Table %d: water served" % t.number, "good")
		tables_changed.emit()
		return
	# Who gets it: the guest it was handed to, else whoever sits nearest.
	var to_guest := _recipient(t, item)
	var idx := _match_order(t, item, to_guest)
	if idx == -1:
		if item.is_container() and not item.contents.is_empty():
			t.satisfaction -= 0.05
			_say(t, "Sorry, we didn't order this.")
			_notify("Table %d didn't order %s" % [t.number, _economy().drink_name(item.contents).to_lower()], "bad")
		return
	var m: MenuItem = t.order[idx]
	t.served[idx] = true
	var orderer: int = t.order_guest[idx] if idx < t.order_guest.size() else -1
	var wrong_person := orderer != -1 and to_guest != -1 and orderer != to_guest
	var fast := false
	if wrong_person:
		# Handed to the wrong guest: they pass it across, a little less impressed.
		t.satisfaction -= 0.04
		if not t.notes.has("drinks mixed up"):
			t.notes.append("drinks mixed up")
	if t.first_served_at < 0.0:
		t.first_served_at = _clock
		var wait: float = _clock - t.ordered_at
		if wait < 150.0 * _pt(t):
			t.satisfaction += 0.1
			fast = true
		elif wait > 360.0 * _pt(t):
			t.satisfaction -= 0.3
			t.notes.append("slow drinks")
		elif wait > 240.0 * _pt(t):
			t.satisfaction -= 0.15
	if item.contents.has(&"coffee_beans") and m.category == 0 and item.is_cold() and not item.quality_notes.has("cold coffee"):
		item.quality_notes.append("cold coffee")
	var glass_note := _glass_quality(t, m, item)
	var quality := ""
	for q in item.quality_notes:
		t.satisfaction -= 0.12 * _strict(t)
		t.notes.append(q)
		quality = " - " + q
	item.served_table = t.number
	item.set_locked(true, "Table %d is drinking their %s" % [t.number, m.display_name.to_lower()])
	t.drinking += 1
	var done: int = t.served.count(true)
	var line := _line(t, "served_fast" if fast else "served")
	if quality != "":
		line = _line(t, "served_bad") % m.display_name.to_lower()
	var who := ""
	if wrong_person:
		line = "That's not mine - it's %s's." % _guest_name(t, orderer)
		who = " (to the wrong guest)"
	elif orderer != -1:
		who = " to %s" % _guest_name(t, orderer)
	_say_by(t, to_guest if to_guest != -1 else orderer, line)
	if quality == "" and is_special(m):
		t.satisfaction += 0.05
		t.specials = int(t.get("specials", 0)) + 1
		if _game():
			_game().add_xp(5)
		popup(t.number, "Drink of the day! +5 XP", Color(1.0, 0.82, 0.4))
	elif fast:
		popup(t.number, "Quick service!", Color(0.6, 0.92, 0.55))
	elif quality != "":
		popup(t.number, quality.trim_prefix(" - "), Color(1.0, 0.5, 0.45))
	_notify("Table %d: %s served%s%s%s  (%d/%d)" % [t.number, m.display_name, who, glass_note, quality, done, t.served.size()],
			"good" if quality == "" and not wrong_person else "warning")
	tables_changed.emit()
	if _game():
		_game().record("served")
		if m.category == 0:
			_game().record("coffee")
		_game().record("drink", m.display_name)
		t.had_coffee = t.get("had_coffee", false) or m.category == 0
	_drink(t, item, m)


func _is_water(item: HoldableItem) -> bool:
	return item.is_container() and not item.dirty and item.contents.size() == 1 and item.contents.has(&"water") 			and item.data.container != &"carafe"  # a carafe is table water, not a glass


## The unserved order line `item` fulfils: preferably one ordered by guest
## `guest` (seat index; -1 = anyone), else anyone's. -1 if nobody ordered it.
func _match_order(t: Dictionary, item: HoldableItem, guest := -1, only_guest := false) -> int:
	var fallback := -1
	for i in t.order.size():
		if t.served[i] or not _fulfils(t.order[i], item):
			continue
		var orderer: int = t.order_guest[i] if i < t.get("order_guest", []).size() else -1
		if guest == -1 or orderer == guest or orderer == -1:
			return i
		if fallback == -1:
			fallback = i
	return -1 if only_guest else fallback


func _fulfils(m: MenuItem, item: HoldableItem) -> bool:
	if m.serve_bottle:
		return item.is_stock_unit() and not item.is_opened() and m.recipe.has(item.data.stock_id)
	return item.is_container() and not item.dirty and _economy().identify(item.contents) == m


## Index of the first unserved order the item would fulfil (for the tray).
func wanted_index(n: int, item: HoldableItem) -> int:
	if not tables.has(n) or tables[n].state != State.ORDERED:
		return -1
	return _match_order(tables[n], item)


## Same, but only what guest `guest` (a Guest node) ordered themselves.
func wanted_index_for(n: int, guest: Guest, item: HoldableItem) -> int:
	if not tables.has(n) or tables[n].state != State.ORDERED:
		return -1
	var t: Dictionary = tables[n]
	return _match_order(t, item, _guest_index(t, guest), true)


## Who gets what if `items` are all served to table n now: [{item, guest}]
## (guest = the Guest node who ordered it, or null for a drink for the table).
## Ordered drinks go to whoever ordered them; glasses of water to guests who
## still need one. Items nobody wants are left out.
func plan_serving(n: int, items: Array[HoldableItem]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not tables.has(n) or tables[n].state != State.ORDERED:
		return out
	var t: Dictionary = tables[n]
	var nodes: Array = t.get("guest_nodes", [])
	var claimed: Array[int] = []
	var waters: Array[HoldableItem] = []
	for it in items:
		if it.dirty or it.contents.is_empty() or it.locked:
			continue
		var idx := -1
		for i in t.order.size():
			if t.served[i] or claimed.has(i) or not _fulfils(t.order[i], it):
				continue
			idx = i
			break
		if idx == -1:
			if _is_water(it):
				waters.append(it)
			continue
		claimed.append(idx)
		var who: int = t.order_guest[idx] if idx < t.order_guest.size() else -1
		var g: Variant = nodes[who] if who >= 0 and who < nodes.size() and is_instance_valid(nodes[who]) else null
		out.append({"item": it, "guest": g})
	# Water: one glass per coffee drinker, those without one first.
	var need: int = t.water_needed - t.water_served
	var gi := 0
	for w in waters:
		if need <= 0:
			break
		need -= 1
		var g: Variant = null
		var wf: Array = t.get("water_for", [])
		var k: int = t.water_served + gi
		if k < wf.size() and int(wf[k]) < nodes.size() and is_instance_valid(nodes[int(wf[k])]):
			g = nodes[int(wf[k])]
		gi += 1
		out.append({"item": w, "guest": g})
	return out


## Guests (or anyone) at table n: arriving, seated, eating... not yet gone.
func has_party(n: int) -> bool:
	return (tables.has(n) and tables[n].state != State.FREE) or _has_guests(n)


## Seat index of a Guest node at table t (-1 if not one of them).
func _guest_index(t: Dictionary, guest: Node) -> int:
	return t.get("guest_nodes", []).find(guest) if guest else -1


## Who a drink put down on the table is for: the guest it was handed to, or
## the guest sitting nearest to where it stands.
func _recipient(t: Dictionary, item: HoldableItem) -> int:
	var nodes: Array = t.get("guest_nodes", [])
	if item.has_meta(&"for_guest"):
		var g: Variant = item.get_meta(&"for_guest")
		item.remove_meta(&"for_guest")
		var i := nodes.find(g)
		if i != -1:
			return i
	# Where it will stand (it is still gliding there from the hand/tray).
	var at: Vector3 = item.spot.global_position if item.spot else item.global_position
	var best := -1
	var best_d := 0.9  # metres from the drink to the guest's seat
	for i in nodes.size():
		if not is_instance_valid(nodes[i]):
			continue
		var p: Vector3 = (nodes[i] as Node3D).global_position
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func _guest_name(t: Dictionary, i: int) -> String:
	var names: Array = t.get("names", [])
	return names[i] if i >= 0 and i < names.size() else "Guest %d" % (i + 1)


## What guest `guest` at table n still waits for ("" = nothing), e.g. "a cappuccino".
func guest_waiting_for(n: int, guest: Guest) -> String:
	if not tables.has(n) or tables[n].state != State.ORDERED:
		return ""
	var t: Dictionary = tables[n]
	var gi := _guest_index(t, guest)
	var parts: PackedStringArray = []
	for i in t.order.size():
		var orderer: int = t.order_guest[i] if i < t.order_guest.size() else -1
		if not t.served[i] and (orderer == gi or orderer == -1):
			parts.append(_article((t.order[i] as MenuItem).display_name))
	return " and ".join(parts)


func wants_water(n: int) -> bool:
	return tables.has(n) and tables[n].state == State.ORDERED and tables[n].water_served < tables[n].water_needed


func _glass_quality(t: Dictionary, m: MenuItem, item: HoldableItem) -> String:
	if m.serve_bottle or m.glasses.is_empty():
		return ""
	var kind := String(item.data.container)
	if kind == m.glasses[0]:
		t.satisfaction += 0.03
		return ""
	if kind in m.glasses:
		return ""
	t.satisfaction -= 0.1 * _strict(t)
	t.notes.append("wrong glass")
	return " (in a %s - not the right glass)" % item.item_name.to_lower()


## Guests drink it; the cup/glass stays on the table, empty and dirty.
func _drink(t: Dictionary, item: HoldableItem, m: MenuItem) -> void:
	_talk(t, 3.0)
	var speed := float(GuestTypes.stat(t.get("kind", &"normal"), "drink_speed"))
	if _game() and _game().day_running:
		speed *= float(DayPlan.weather(_game().weather_id()).get("stay", 1.0))
	await get_tree().create_timer(m.drink_minutes * 60.0 * _rng.randf_range(0.75, 1.25) * time_scale * speed).timeout
	if is_instance_valid(item):
		if m.serve_bottle:
			item.servings_left = 0
			item.state_changed.emit()
		else:
			item.set_dirty(true)
		item.set_locked(false)
	t.drinking -= 1
	if t.state == State.ORDERED and t.drinking == 0 and not t.served.has(false):
		_round_finished(t)


func _round_finished(t: Dictionary) -> void:
	var missing: int = t.water_needed - t.water_served
	if missing > 0:
		t.satisfaction -= 0.04 * missing
		if not t.notes.has("no water"):
			t.notes.append("no water")
	_finish_water(t)
	if t.rounds < 3 and not _closed() and _rng.randf() < float(GuestTypes.stat(t.get("kind", &"normal"), "round_chance")):
		_notify("Table %d wants another round - go and take the order" % t.number, "order")
		t.state = State.SEATED
		t.seated_at = _clock
		_icon(t, "!")
	else:
		t.state = State.WANTS_BILL
		t.bill_asked_at = _clock
		_icon(t, "€?")
		_say(t, "Could we have the bill, please?")
		_notify("Table %d asks for the bill - print it at the register" % t.number, "order")
	tables_changed.emit()


## Their water glasses are finished too (dirty, can be cleared).
func _finish_water(t: Dictionary) -> void:
	var gt := _table_node(t.number)
	if gt == null:
		return
	for it in gt.items_on():
		if it.served_table == t.number and _is_water(it):
			it.set_dirty(true)
			it.set_locked(false)


func on_item_taken(_item: HoldableItem) -> void:
	pass


func _surface_of(item: HoldableItem) -> GuestTable:
	if item.spot == null:
		return null
	return item.spot.get_parent() as GuestTable


# --- Register: ringing up and bills ----------------------------------------------

## Items on the pad (latest round) not yet tapped into the register.
func unrung(n: int) -> Array[MenuItem]:
	var t := _state(n)
	var out: Array[MenuItem] = []
	if t.state == State.FREE or t.get("rounds_rung", 0) >= t.get("rounds", 0):
		return out
	for i in range(t.rung_from, t.order.size()):
		out.append(t.order[i])
	return out


## The waiter tapped these items in for table n. Returns a check against the
## pad ("" if it matches exactly).
func ring_up_items(n: int, items: Array[MenuItem]) -> String:
	var t := _state(n)
	if t.state == State.FREE:
		return "No guests at table %d" % n
	var pad := unrung(n)
	for m in items:
		t.tab.append(m)
	t.rounds_rung = t.rounds
	tables_changed.emit()
	var diff := _diff(pad, items)
	var parts: PackedStringArray = []
	if not diff.missing.is_empty():
		parts.append("not entered: " + _summary(diff.missing))
	if not diff.extra.is_empty():
		parts.append("not ordered: " + _summary(diff.extra))
	return "; ".join(parts)


## Old one-button ring-up (tests): enters exactly what's on the pad.
func ring_up(n: int) -> int:
	var items := unrung(n)
	ring_up_items(n, items)
	return items.size()


## {missing: on the pad but not tapped, extra: tapped but not on the pad}
func _diff(pad: Array[MenuItem], tapped: Array[MenuItem]) -> Dictionary:
	var rest: Array[MenuItem] = tapped.duplicate()
	var missing: Array[MenuItem] = []
	for m in pad:
		var i := rest.find(m)
		if i == -1:
			missing.append(m)
		else:
			rest.remove_at(i)
	return {"missing": missing, "extra": rest}


func tab_items(n: int) -> Array[MenuItem]:
	var t := _state(n)
	var out: Array[MenuItem] = []
	if t.state != State.FREE:
		out.assign(t.tab)
	return out


func tab_total(n: int) -> float:
	var total := 0.0
	for m in tab_items(n):
		total += m.price
	return total


## Why a bill can't be printed for table n ("" = it can).
func bill_blocker(n: int) -> String:
	var t := _state(n)
	if t.state == State.FREE:
		return "No guests"
	if t.bill_printed:
		return "Bill already printed"
	if t.state != State.WANTS_BILL:
		return "They haven't asked for the bill"
	if t.rounds_rung < t.rounds:
		return "Tap their order in first"
	return ""


## Prints the bill into the waiter's bag (or a free hand). Returns a message.
func print_bill(n: int) -> String:
	var why := bill_blocker(n)
	if why != "":
		return why
	var template: ItemData = load("res://resources/items/bill.tres")
	var data := template.duplicate() as ItemData
	data.properties = {"table": n, "amount": tab_total(n)}
	data.name = "Bill table %d (€%.2f)" % [n, tab_total(n)]
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	var hands := get_tree().get_first_node_in_group(&"hands") as Hands
	if bag and bag.can_fit(data):
		bag.add_item(data)
	elif hands and hands.has_free_hand():
		var item := data.instantiate()
		item.data = data
		hands.add_child(item)
		hands.hold(item)
	else:
		return "No room in your bag or hands for the bill"
	_state(n).bill_printed = true
	Snd.play(&"printer")
	tables_changed.emit()
	return "Bill for table %d printed (€%.2f) - it's in your bag" % [n, tab_total(n)]


## How the tab differs from what the table actually had: {missing, extra}
## (drinks they had but aren't on the bill, and drinks on the bill they never
## had). Empty lists = the bill is right.
func tab_check(n: int) -> Dictionary:
	if not tables.has(n):
		return {"missing": [], "extra": []}
	var t: Dictionary = tables[n]
	return _diff(t.get("order", []) as Array[MenuItem], tab_items(n))


## Correct a wrong tab at the register: `items` replaces everything tapped in
## for table n. A bill already printed for it is cancelled (taken out of the bag,
## the hands or off the table): print the corrected one. If the guests had
## already seen a bill charging them for something they didn't have, fixing it
## wins most of their goodwill back. Returns a message for the POS.
func correct_tab(n: int, items: Array[MenuItem]) -> String:
	if not tables.has(n) or tables[n].state == State.FREE:
		return "No guests at table %d" % n
	var t: Dictionary = tables[n]
	if _payment_open():
		return "Finish the payment that's open first"
	t.tab = items.duplicate()
	t.rounds_rung = t.rounds
	t.rung_from = t.order.size()
	var cancelled := _cancel_bills(n)
	t.bill_printed = false
	t.payment = {}
	var msg := "Table %d: bill corrected (%s)" % [n, Wallet.text(int(roundf(tab_total(n) * 100.0)))]
	if t.state in [State.BILL_ON_TABLE, State.READY_TO_PAY]:
		# The old bill is gone from their table: they wait for the new one.
		t.state = State.WANTS_BILL
		t.bill_asked_at = _clock
		_icon(t, "€?")
	if t.get("overcharged", false) and tab_check(n).extra.is_empty():
		t.overcharged = false
		t.satisfaction += 0.2
		var kept: PackedStringArray = []
		for note in t.notes:
			if not note.begins_with("charged for"):
				kept.append(note)
		t.notes = kept
		_say(t, "Ah, thank you for fixing it!", 4.0)
		msg += " - they're happy you fixed it"
	if cancelled > 0:
		msg += " - the old bill was cancelled, print the new one"
	tables_changed.emit()
	return msg


func _payment_open() -> bool:
	for g in [&"payment_ui", &"card_terminal_ui"]:
		for node in get_tree().get_nodes_in_group(g):
			if (node as CanvasLayer).visible:
				return true
	return false


## Removes every printed bill for table n: in the bag, in a hand, on a surface.
func _cancel_bills(n: int) -> int:
	var count := 0
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	if bag:
		var old: Array[ItemData] = []
		for slot in bag.slots:
			if not slot.is_empty() and slot.item.properties.has("table") and int(slot.item.properties.table) == n:
				old.append(slot.item)
		for data in old:
			count += bag.remove_item(data, 99)
	for node in get_tree().get_nodes_in_group(&"items"):
		if node is Bill and (node as Bill).table() == n and not node.is_queued_for_deletion():
			(node as Bill).remove_from_world()
			count += 1
	return count


func _bill_placed(bill: Bill, gt: GuestTable, t: Dictionary) -> void:
	if bill.table() != gt.table_number:
		_notify("That's the bill for table %d, not table %d" % [bill.table(), gt.table_number], "bad")
		return
	if t.state != State.WANTS_BILL:
		return
	var waited: float = _clock - t.bill_asked_at
	if waited < 60.0 * _pt(t):
		t.satisfaction += 0.05
	elif waited > 300.0 * _pt(t):
		t.satisfaction -= 0.25
		t.notes.append("slow bill")
	elif waited > 150.0 * _pt(t):
		t.satisfaction -= 0.1
	# Reading the bill: were they charged for something they didn't order?
	var diff := _diff(t.order, tab_items(t.number))
	if not diff.extra.is_empty():
		t.satisfaction -= 0.25
		t.overcharged = true
		t.notes.append("charged for %s" % _summary(diff.extra).to_lower())
		_say(t, "We didn't have the %s..." % (diff.extra[0] as MenuItem).display_name.to_lower(), 5.0)
	t.state = State.BILL_ON_TABLE
	_icon(t, "")
	t.pay_at = _clock + _rng.randf_range(6.0, 12.0) * time_scale
	_notify("Bill on table %d - they're checking it" % t.number, "info")
	tables_changed.emit()


func bill_ready(bill: Bill) -> bool:
	if bill.spot == null:
		return false
	var gt := bill.spot.get_parent() as GuestTable
	return gt != null and gt.table_number == bill.table() and tables.has(gt.table_number) \
			and tables[gt.table_number].state == State.READY_TO_PAY


# --- Payment: cash and change ---------------------------------------------------

## E on the bill (or a guest) when they're ready: they hand over cash and the
## change window opens. The tip is what they tell you to keep.
func collect_payment(bill: Bill) -> void:
	var n := bill.table()
	var t := _state(n)
	if t.state != State.READY_TO_PAY:
		return
	if t.payment.is_empty():
		t.payment = _plan_payment(t, bill.amount())
	if t.payment.get("method", "cash") == "card":
		var card_ui := get_tree().get_first_node_in_group(&"card_terminal_ui")
		if card_ui:
			card_ui.open_card(n, t.payment, func(charged: int, tip: int) -> void: finish_card_payment(n, charged, tip, bill))
		else:
			finish_card_payment(n, t.payment.amount, t.payment.tip, bill)
		return
	var ui := get_tree().get_first_node_in_group(&"payment_ui")
	if ui:
		ui.open_payment(n, t.payment, func(change_given: int) -> void: finish_payment(n, change_given, bill))
	else:
		finish_payment(n, t.payment.change, bill)


## The guests' cash: {amount, given, pay_to, tip, change, line} in cents.
func _plan_payment(t: Dictionary, amount_eur: float) -> Dictionary:
	var amount := int(roundf(amount_eur * 100.0))
	var s: float = clampf(t.satisfaction, 0.0, 1.3)
	var rate := clampf((s - 0.6) * 0.35, 0.0, 0.2)
	if _game() and _game().has("premium_beans") and t.get("had_coffee", false):
		rate *= 1.3
	rate *= float(GuestTypes.stat(t.get("kind", &"normal"), "tip"))
	if rate > 0.0:
		# The drink of the day and a run of happy tables both pay off in tips.
		rate += 0.03 * mini(int(t.get("specials", 0)), 3)
		if _game():
			rate += _game().streak_tip_bonus()
	var tip_budget := int(amount * rate)
	# About four in ten guests want to pay by card.
	if _rng.randf() < 0.4:
		if _game() == null or _game().has("card_terminal"):
			return {"method": "card", "amount": amount, "tip": tip_budget, "change": 0, "given": 0, "table": t.number,
				"line": "By card, please."}
		t.satisfaction -= 0.05
		t.notes.append("no card payment")
	var pay_to := amount
	if tip_budget >= 10:
		# "Make it ..." a round figure near bill + tip: to 50c, or €1 on bigger bills.
		var step := 100 if amount >= 2000 else 50
		pay_to = roundi(float(amount + tip_budget) / step) * step
		if pay_to <= amount:
			pay_to = int(ceil(float(amount + 1) / step)) * step
	var tip := pay_to - amount
	var given := pay_to
	var exact := _rng.randf() < 0.22
	if not exact:
		given = _cash_for(pay_to)
	var line := ""
	var change := given - pay_to
	if t.notes.has("no card payment"):
		line = "No card? Fine, cash then... "
	if change == 0:
		line += "Here you go, %s%s." % [Wallet.text(given), " - keep the change" if tip > 0 else ""]
	elif tip > 0:
		line += "Here's %s. Make it %s, please." % [Wallet.text(given), Wallet.text(pay_to)]
	else:
		line += "Here's %s." % Wallet.text(given)
	return {"amount": amount, "given": given, "pay_to": pay_to,
		"tip": tip, "change": change, "line": line, "table": t.number}


## Smallest set of notes a guest would hand over for `cents`.
func _cash_for(cents: int) -> int:
	for note in [500, 1000, 2000, 5000]:
		if note >= cents:
			return note
	var total := 0
	while total + 5000 <= cents:
		total += 5000
	var rest := cents - total
	for note in [500, 1000, 2000, 5000]:
		if note >= rest:
			return total + note
	return total + 5000


## Change handed over: book the payment, the tip; the guests leave.
func finish_payment(n: int, change_given: int, bill: Bill) -> void:
	var t := _state(n)
	var p: Dictionary = t.payment
	if p.is_empty():
		return
	var tip_eur: float = p.tip / 100.0
	var s: float = clampf(t.satisfaction, 0.0, 1.3)
	var stars := clampf(roundf(s * 4.2 * 2.0) / 2.0, 1.0, 5.0)
	var amount_eur: float = p.amount / 100.0
	_economy().receive_payment("Table %d" % n, tab_items(n), amount_eur, tip_eur, stars, false)
	_record_payment(amount_eur, tip_eur, stars)
	_record_review(t, stars, p.tip > 0)
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if wallet:
		wallet.takings += p.amount
		wallet.tips += p.tip
		wallet.changed.emit()
	var over: int = change_given - int(p.change)
	if is_instance_valid(bill):
		bill.remove_from_world()
	var why := "" if t.notes.is_empty() else "  (" + ", ".join(t.notes) + ")"
	var extra := ""
	if over > 0:
		extra = "  - you gave %s too much change!" % Wallet.text(over)
	_say(t, _line(t, "bye_good" if p.tip > 0 else "bye_bad"))
	_after_payment(t, stars, int(p.tip))
	_notify("Table %d paid %s + %s tip  %s%s%s" % [n, Wallet.text(p.amount), Wallet.text(p.tip), _stars_text(stars), why, extra],
			"good" if p.tip > 0 and over <= 0 else "warning")
	_leave(t)


func _leave(t: Dictionary) -> void:
	t.state = State.FREE
	t.payment = {}
	_icon(t, "")
	var nav := _nav()
	for g in t.get("guest_nodes", []):
		if is_instance_valid(g):
			var guest := g as Guest
			guest.leave(func(from: Vector3) -> PackedVector3Array:
				return nav.path(from, nav.entrance_outside(), false) if nav else PackedVector3Array([from]))
			guest.gone.connect(func() -> void: Snd.play(&"door_close", nav.entrance_inside() if nav else Vector3.ZERO, -10.0))
	t.guest_nodes = []
	var gtw := _table_node(t.number)
	if gtw and t.get("guests", 0) > 0:
		gtw.set_needs_wipe(true)
	var gt := _table_node(t.number)
	if gt and not _is_clean(gt):
		_notify("Clear and wipe table %d before new guests can sit there" % t.number, "info")
	tables_changed.emit()


# --- Guests' bodies ------------------------------------------------------------

func _say(t: Dictionary, text: String, seconds := 3.5) -> void:
	var nodes: Array = t.get("guest_nodes", [])
	if nodes.is_empty():
		return
	var g = nodes[_rng.randi() % nodes.size()]
	if is_instance_valid(g):
		(g as Guest).say(text, seconds)


## Guest number i of the table speaks (anyone if i is -1).
func _say_by(t: Dictionary, i: int, text: String, seconds := 3.5) -> void:
	var nodes: Array = t.get("guest_nodes", [])
	if i >= 0 and i < nodes.size() and is_instance_valid(nodes[i]):
		(nodes[i] as Guest).say(text, seconds)
	else:
		_say(t, text, seconds)


# --- Guest kinds and small talk -----------------------------------------------------

## Waiting limits for this party (the kind's patience times the global scale).
func _pt(t: Dictionary) -> float:
	return time_scale * float(GuestTypes.stat(t.get("kind", &"normal"), "patience"))


func _strict(t: Dictionary) -> float:
	return float(GuestTypes.stat(t.get("kind", &"normal"), "strict"))


func _line(t: Dictionary, key: String) -> String:
	return GuestTypes.line(t.get("kind", &"normal"), key, _rng)


func kind_of(n: int) -> StringName:
	return tables[n].get("kind", &"normal") if tables.has(n) else &"normal"


## " (a regular)", " (a food critic)"... for notifications; "" for ordinary guests.
func _kind_note(t: Dictionary) -> String:
	var k: StringName = t.get("kind", &"normal")
	var label: String = GuestTypes.label(k)
	if label == "":
		return ""
	if k == &"regular" and not t.get("names", []).is_empty():
		return " (%s, a regular)" % t.names[0]
	if k == &"hurry":
		return " (in a hurry!)"
	return " (%s %s)" % ["an" if label[0] in "aeiou" else "a", label]


func _new_name(t: Dictionary, i: int) -> String:
	if i == 0 and t.get("kind", &"normal") == &"regular":
		var taken: Array = []
		for n in tables:
			taken.append_array(tables[n].get("names", []))
		var free: Array = GuestTypes.REGULAR_NAMES.filter(func(x: String) -> bool: return not taken.has(x))
		if not free.is_empty():
			return free[_rng.randi() % free.size()]
	if i == 0 and t.get("kind", &"normal") == &"inspector":
		return GuestTypes.any(["Inspector Brandt", "Inspector Moreau", "Inspector Kowalski"], _rng)
	if i == 0 and t.get("kind", &"normal") == &"influencer":
		return GuestTypes.any(["@coffee.with.zoe", "@marco_eats", "@latteluna", "@cafehopper.sam"], _rng)
	return GUEST_NAMES[_rng.randi() % GUEST_NAMES.size()]


## A regular orders their usual (remembered from an earlier visit). Changes
## drinks[0] and returns what they say, or "" if they order something new.
func _regular_usual(t: Dictionary, drinks: Array[MenuItem]) -> String:
	if t.get("kind", &"normal") != &"regular" or drinks.is_empty() or t.get("names", []).is_empty() or drinks[0].serve_bottle:
		return ""
	var who: String = t.names[0]
	var usual: MenuItem = usuals.get(who)
	if usual and _sold(usual) and _in_stock(usual):
		drinks[0] = usual
		return "The usual, please - %s." % _article(usual.display_name)
	usuals[who] = drinks[0]
	return ""


## Seated guests talk among themselves now and then.
func _ambient_chatter(t: Dictionary) -> void:
	if t.state in [State.FREE, State.ARRIVING] or t.get("ordering", false) or _clock < t.get("next_chatter", INF):
		return
	var chatty: bool = t.get("kind", &"normal") == &"chatty"
	t.next_chatter = _clock + _rng.randf_range(25.0, 55.0) * (0.55 if chatty else 1.0)
	var nodes: Array = t.get("guest_nodes", []).filter(func(g: Variant) -> bool:
		return is_instance_valid(g) and (g as Guest).is_seated())
	if nodes.is_empty():
		return
	for g: Guest in nodes:
		if g.is_speaking():
			return
	nodes.shuffle()
	if nodes.size() == 1 and _rng.randf() < 0.6:
		return  # people alone mostly keep quiet
	var first := nodes[0] as Guest
	first.say(_line(t, "ambient"), 3.5)
	if nodes.size() > 1:
		var second := nodes[1] as Guest
		get_tree().create_timer(2.8).timeout.connect(func() -> void:
			if is_instance_valid(second) and second.is_seated():
				second.say(_line(t, "reply"), 2.5))


## Guests say hello the first time the waiter comes near their table.
func _check_greetings() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return
	for n in tables:
		var t: Dictionary = tables[n]
		if t.get("greeted", true) or not (t.state in [State.SEATED, State.ORDERED]):
			continue
		for g in t.get("guest_nodes", []):
			if not is_instance_valid(g) or not (g as Guest).is_seated():
				continue
			var p := (g as Guest).global_position
			if Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < 2.3:
				t.greeted = true
				(g as Guest).say(_line(t, "greet"), 3.0)
				break


## Whether the waiter can have a chat with this guest right now.
func can_chat(n: int, guest: Guest) -> bool:
	if not tables.has(n) or guest == null or not guest.is_seated():
		return false
	var t: Dictionary = tables[n]
	return not (t.state in [State.FREE, State.ARRIVING]) and not t.get("ordering", false) and _guest_index(t, guest) != -1


## A few words with a guest: the first chat cheers most guests up a little;
## too much talking (or any talk with someone in a hurry) annoys them.
func chat_with(n: int, guest: Guest) -> String:
	if not can_chat(n, guest):
		return ""
	var t: Dictionary = tables[n]
	var gi := _guest_index(t, guest)
	var count: int = t.chats.get(gi, 0) + 1
	t.chats[gi] = count
	var kind: StringName = t.get("kind", &"normal")
	var limit := int(GuestTypes.stat(kind, "chat_limit"))
	var line := ""
	var result := ""
	if count > limit:
		line = _line(t, "chat" if count == 1 else "chat_tired")
		t.satisfaction -= 0.03
		if not t.notes.has("too much chatting"):
			t.notes.append("too much chatting")
		result = "%s would rather be left alone" % guest.guest_name
	elif count == 1:
		line = _line(t, "chat")
		t.satisfaction += float(GuestTypes.stat(kind, "chat_bonus"))
		result = "%s enjoyed the chat" % guest.guest_name
	else:
		line = _line(t, "chat_more")
	guest.say(line, 4.0)
	return result


## The food critic writes a review: it counts twice in today's rating.
func _critic_review(t: Dictionary, stars: float) -> void:
	if t.get("kind", &"normal") != &"critic":
		return
	if _game():
		_game().record("rating", stars)
	var quote: String = GuestTypes.any(GuestTypes.REVIEW_GOOD if stars >= 4.5 else (GuestTypes.REVIEW_MID if stars >= 3.0 else GuestTypes.REVIEW_BAD), _rng)
	_notify("The food critic's review: %s %s  (counts double in today's rating)" % [_stars_text(stars), quote],
			"good" if stars >= 4.5 else ("warning" if stars >= 3.0 else "bad"))


## Everything that follows a payment: a floating "+€1.70 ★★★★" over the table,
## the streak, and what the special guests do (critic, influencer, inspector).
func _after_payment(t: Dictionary, stars: float, tip_cents: int) -> void:
	var kind: StringName = t.get("kind", &"normal")
	var col := Color(0.6, 0.92, 0.55) if stars >= 4.0 else (Color(1.0, 0.82, 0.4) if stars >= 3.0 else Color(1.0, 0.5, 0.45))
	var text := _stars_text(stars)
	if tip_cents > 0:
		text = "+%s tip   %s" % [Wallet.text(tip_cents), text]
	popup(t.number, text, col, 1.6)
	if kind == &"inspector":
		_inspection(t)
	elif _game():
		_game().table_rated(stars)
	_critic_review(t, stars)
	if kind == &"influencer" and _game():
		# Rated three times today, and the post moves the reputation right away.
		_game().record("rating", stars)
		_game().record("rating", stars)
		var change := (stars - 3.0) * 0.15
		_game().influence(change)
		var post: String = GuestTypes.any(GuestTypes.POST_GOOD if stars >= 4.5 else (GuestTypes.POST_MID if stars >= 3.0 else GuestTypes.POST_BAD), _rng)
		_notify("%s posted: %s  %s  (reputation %+.1f★ - %s guests tomorrow)" % [
				t.names[0] if not t.get("names", []).is_empty() else "The influencer", post, _stars_text(stars), change,
				"more" if change > 0.0 else ("fewer" if change < 0.0 else "the same")], "good" if change > 0.0 else ("warning" if change == 0.0 else "bad"))
	if kind == &"birthday" and stars >= 4.5:
		_notify("The birthday party had a wonderful time!", "good")


## The health inspector looks around before leaving: puddles, unwiped tables
## and dirty glasses left on empty tables. Clean = a bonus; dirty = a fine.
func _inspection(t: Dictionary) -> void:
	var issues: PackedStringArray = []
	var puddles := get_tree().get_nodes_in_group(&"puddles").size()
	if puddles > 0:
		issues.append("%d spill%s on the floor" % [puddles, "" if puddles == 1 else "s"])
	var unwiped := 0
	var dirty := 0
	for node in get_tree().get_nodes_in_group(&"guest_tables"):
		var gt := node as GuestTable
		if gt.table_number == t.number:
			continue
		var busy: bool = _state(gt.table_number).state != State.FREE
		if gt.needs_wipe and not busy:
			unwiped += 1
		if not busy:
			for it in gt.items_on():
				if it.dirty:
					dirty += 1
	if unwiped > 0:
		issues.append("%d table%s not wiped" % [unwiped, "" if unwiped == 1 else "s"])
	if dirty > 0:
		issues.append("%d dirty glass%s left out" % [dirty, "" if dirty == 1 else "es"])
	var count := puddles + unwiped + dirty
	var g := _game()
	if count == 0:
		_economy().deposit(60.0, "Health inspection: spotless (bonus)")
		if g:
			g.add_xp(50)
			g.influence(0.1)
		_notify("INSPECTION PASSED - spotless! +€60 hygiene bonus, +50 XP, reputation +0.1★", "good")
		popup(t.number, "SPOTLESS  +€60", Color(0.6, 0.92, 0.55), 2.0)
	elif count <= 2:
		_notify("Inspection passed with remarks: %s. No fine this time." % ", ".join(issues), "warning")
		popup(t.number, "Passed with remarks", Color(1.0, 0.82, 0.4), 2.0)
	else:
		var fine := 40.0 + 15.0 * count
		_economy().spend(fine, "Health inspection fine")
		if g:
			g.influence(-0.15)
			g._break_streak("failed the inspection")
		_notify("INSPECTION FAILED: %s. Fine €%d, reputation -0.15★" % [", ".join(issues), int(fine)], "bad")
		popup(t.number, "FINE  -€%d" % int(fine), Color(1.0, 0.5, 0.45), 2.0)


## A short floating text over table n (tips, stars, "Quick service!"), rising and fading.
func popup(n: int, text: String, color := Color.WHITE, scale_mult := 1.0) -> void:
	var gt := _table_node(n)
	if gt == null or not gt.is_inside_tree():
		return
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.font_size = 56
	l.outline_size = 14
	l.pixel_size = 0.0022 * scale_mult
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.render_priority = 10
	var parent: Node = get_tree().current_scene if get_tree().current_scene else gt
	parent.add_child(l)
	var start := gt.global_position + Vector3(0, 1.55, 0)
	l.global_position = start
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", start + Vector3(0, 0.55, 0), 2.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(1.6)
	tw.chain().tween_callback(l.queue_free)


func _icon(t: Dictionary, text: String) -> void:
	var nodes: Array = t.get("guest_nodes", [])
	for i in nodes.size():
		if is_instance_valid(nodes[i]):
			(nodes[i] as Guest).icon(text if i == 0 else "")


func _talk(t: Dictionary, seconds: float) -> void:
	for g in t.get("guest_nodes", []):
		if is_instance_valid(g):
			(g as Guest).talk(seconds * _rng.randf_range(0.5, 1.5))


# --- Text -----------------------------------------------------------------------

func state_text(t: Dictionary) -> String:
	if t.state == State.ORDERED and not t.served.has(false) and t.water_served >= t.water_needed:
		return "drinking" if t.get("rounds_rung", 0) >= t.get("rounds", 0) else "drinking - tap the order in"
	return STATE_TEXT[t.state]


## Does this table need the waiter right now? (Not while they just sit and
## drink, arrive, or read the bill.) The order board only lists these.
func needs_attention(t: Dictionary) -> bool:
	match t.state:
		State.SEATED, State.WANTS_BILL, State.READY_TO_PAY:
			return true
		State.ORDERED:
			return t.served.has(false) or t.water_served < t.water_needed or t.get("rounds_rung", 0) < t.get("rounds", 0)
	return false


## Closing time: no more orders. Guests still waiting to order go home; those
## who wanted another round ask for the bill instead.
func on_closing() -> void:
	for n in tables.keys():
		var t: Dictionary = tables[n]
		if t.state == State.ARRIVING or (t.state == State.SEATED and t.rounds == 0 and not t.get("ordering", false)):
			_say(t, "Oh, you're closing? Another time then!")
			_leave(t)
		elif t.state == State.SEATED and not t.get("ordering", false):
			t.state = State.WANTS_BILL
			t.bill_asked_at = _clock
			_icon(t, "€?")
			_say(t, "Closing already? The bill then, please.")
			_notify("Table %d asks for the bill (we're closing)" % t.number, "order")
	tables_changed.emit()


func _closed() -> bool:
	var g := _game()
	return g != null and g.day_running and g.is_closing()


## A short review from each table when they pay (day report).
func _record_review(t: Dictionary, stars: float, tipped: bool) -> void:
	var g := _game()
	if g == null:
		return
	var who: String = t.names[0] if not t.get("names", []).is_empty() else "Table %d" % t.number
	var kind := GuestTypes.label(t.get("kind", &"normal"))
	if kind != "":
		who += " (%s)" % kind
	var text := "Lovely service!" if stars >= 4.5 else ("Nice, but could be better." if stars >= 3.5 else ("Not great." if stars >= 2.5 else "Disappointing."))
	if not t.notes.is_empty():
		text += " (" + ", ".join(t.notes) + ")"
	elif tipped and stars >= 4.5:
		text = GuestTypes.any(["Lovely service!", "Perfect coffee, quick and friendly.", "We'll be back!", "Best café around."], _rng)
	g.record("review", {"who": who, "stars": stars, "text": text})


func _summary(drinks: Array[MenuItem]) -> String:
	var counts: Dictionary[String, int] = {}
	for m in drinks:
		counts[m.display_name] = counts.get(m.display_name, 0) + 1
	var parts: PackedStringArray = []
	for k in counts:
		parts.append("%dx %s" % [counts[k], k])
	return ", ".join(parts)


func summary(drinks: Array[MenuItem]) -> String:
	return _summary(drinks)


func _stars_text(stars: float) -> String:
	var full := int(stars)
	return "★".repeat(full) + ("½" if stars - full >= 0.5 else "") + "☆".repeat(5 - full - (1 if stars - full >= 0.5 else 0))


func clock() -> float:
	return _clock


func _notify(text: String, kind: String) -> void:
	get_tree().call_group(&"hud", &"notify", text, kind)


func _record_payment(amount_eur: float, tip_eur: float, stars: float) -> void:
	var g := _game()
	if g:
		g.record("paid", amount_eur)
		g.record("tip", tip_eur)
		g.record("rating", stars)


## Paid on the card terminal: `charged` is what the waiter typed in (cents) and
## `tip` what the guest added. Card money goes straight to the bar's account.
func finish_card_payment(n: int, charged: int, tip: int, bill: Bill) -> void:
	var t := _state(n)
	var p: Dictionary = t.payment
	if p.is_empty():
		return
	var s: float = clampf(t.satisfaction, 0.0, 1.3)
	var stars := clampf(roundf(s * 4.2 * 2.0) / 2.0, 1.0, 5.0)
	var amount: int = p.amount
	var extra := ""
	if charged < amount:
		extra = "  - you charged %s too little!" % Wallet.text(amount - charged)
	_economy().receive_payment("Table %d (card)" % n, tab_items(n), charged / 100.0, tip / 100.0, stars, true)
	_record_payment(charged / 100.0, tip / 100.0, stars)
	_record_review(t, stars, tip > 0)
	# The card tip is the waiter's: the bar pays it out in cash, so it lands in
	# the wallet's tips like a cash tip (and isn't counted as droppable takings).
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if wallet and tip > 0:
		wallet.tips += tip
		wallet.add_amount(tip)
	if is_instance_valid(bill):
		bill.remove_from_world()
	var why := "" if t.notes.is_empty() else "  (" + ", ".join(t.notes) + ")"
	_say(t, _line(t, "bye_good" if tip > 0 else "bye_bad"))
	_after_payment(t, stars, tip)
	_notify("Table %d paid by card %s + %s tip  %s%s%s" % [n, Wallet.text(charged), Wallet.text(tip), _stars_text(stars), why, extra],
			"good" if extra == "" else "warning")
	_leave(t)


## A new day: no guests, the clock back to opening.
func reset_day() -> void:
	tables.clear()
	_clock = 0.0
	_next_arrival = 8.0
	enabled = true


# --- Saving the café mid-shift ------------------------------------------------------

const _SAVE_KEYS := ["state", "guests", "seated_at", "ordered_at", "rung_from", "first_served_at", "satisfaction",
	"rounds", "rounds_rung", "bill_printed", "warned", "water_needed", "water_served", "payment", "had_coffee",
	"bill_asked_at", "pay_at", "round_start", "greeted", "next_chatter", "overcharged", "water_for", "specials"]


## The tables and their guests, for a save in the middle of a shift.
func save_data() -> Dictionary:
	var out := []
	var nav := _nav()
	for n in tables:
		var t: Dictionary = tables[n]
		if t.state == State.FREE:
			continue
		var e := {"number": n, "kind": String(t.get("kind", &"normal"))}
		for k in _SAVE_KEYS:
			if t.has(k):
				e[k] = t[k]
		e.order = (t.get("order", []) as Array).map(func(m: MenuItem) -> String: return m.display_name)
		e.tab = (t.get("tab", []) as Array).map(func(m: MenuItem) -> String: return m.display_name)
		e.served = Array(t.get("served", []))
		e.order_guest = Array(t.get("order_guest", []))
		e.notes = Array(t.get("notes", []))
		e.names = Array(t.get("names", []))
		var chats := {}
		for k in t.get("chats", {}):
			chats[str(k)] = t.chats[k]
		e.chats = chats
		# Which chair each guest sits on.
		var seats: Array = nav.seats_for(n) if nav else []
		var seat_idx := []
		for g in t.get("guest_nodes", []):
			var idx := -1
			if is_instance_valid(g):
				for i in seats.size():
					if (seats[i].pos as Vector3).distance_to((g as Guest).seat.get("pos", Vector3.INF)) < 0.05:
						idx = i
			seat_idx.append(idx)
		e.seats = seat_idx
		out.append(e)
	var u := {}
	for name in usuals:
		u[name] = usuals[name].display_name
	return {"clock": _clock, "next_arrival": _next_arrival, "tables": out, "usuals": u}


## Back from a save: the tables as they were, the guests sitting on their chairs.
func load_data(d: Dictionary) -> void:
	tables.clear()
	_clock = float(d.get("clock", 0.0))
	_next_arrival = float(d.get("next_arrival", 8.0))
	for name in d.get("usuals", {}):
		var m := _menu_named(String(d.usuals[name]))
		if m:
			usuals[String(name)] = m
	var nav := _nav()
	# Wait for the guests' navigation (chairs) to be ready.
	var waited := 0
	while nav and not nav.is_ready() and waited < 300:
		await get_tree().process_frame
		waited += 1
	for e: Dictionary in d.get("tables", []):
		var n := int(e.number)
		var names: Array = e.get("names", [])
		var t := seat(n, maxi(1, int(e.get("guests", names.size()))), StringName(e.get("kind", "normal")))
		for k in _SAVE_KEYS:
			if e.has(k):
				t[k] = e[k]
		t.state = int(e.get("state", State.SEATED))
		if t.state == State.ARRIVING:
			t.state = State.SEATED
		for k in ["rung_from", "rounds", "rounds_rung", "water_needed", "water_served", "guests"]:
			t[k] = int(t.get(k, 0))
		t.order = _menu_list(e.get("order", []))
		t.tab = _menu_list(e.get("tab", []))
		t.served = [] as Array[bool]
		for v in e.get("served", []):
			t.served.append(bool(v))
		t.order_guest = [] as Array[int]
		for v in e.get("order_guest", []):
			t.order_guest.append(int(v))
		t.notes = PackedStringArray(e.get("notes", []))
		t.chats = {}
		for k in e.get("chats", {}):
			t.chats[int(k)] = int(e.chats[k])
		t.ordering = false
		t.drinking = 0
		var pay := {}
		for k in t.get("payment", {}):
			var v: Variant = t.payment[k]
			pay[k] = int(v) if (v is float and k != "line" and k != "method") else v
		t.payment = pay
		# The guests, back on their chairs.
		var seats: Array = nav.seats_for(n) if nav else []
		var seat_idx: Array = e.get("seats", [])
		for i in names.size():
			var g := Guest.new()
			g.table = n
			g.guest_name = String(names[i])
			g.kind_label = GuestTypes.label(t.kind) if i == 0 else ""
			t.names.append(g.guest_name)
			if nav == null or seats.is_empty():
				t.guest_nodes.append(null)
				g.free()
				continue
			var si := int(seat_idx[i]) if i < seat_idx.size() and int(seat_idx[i]) >= 0 else i
			var s: Dictionary = seats[clampi(si, 0, seats.size() - 1)]
			nav.add_child(g)
			g.seat = s
			g.global_position = s.pos
			g.rotation.y = float(s.yaw)
			g.phase = Guest.Phase.SEATED
			t.guest_nodes.append(g)
		match t.state:
			State.SEATED: _icon(t, "!")
			State.WANTS_BILL: _icon(t, "€?")
			State.READY_TO_PAY: _icon(t, "€")
		# Drinks they were drinking: carry on (the cups were restored on the table).
		if t.state == State.ORDERED:
			var gt := _table_node(n)
			if gt:
				for it in gt.items_on():
					if it.served_table == n and it.locked and not it.dirty and not _is_water(it):
						var m: MenuItem = _economy().identify(it.contents)
						if m:
							t.drinking += 1
							_drink(t, it, m)
			if t.drinking == 0 and not t.served.has(false):
				get_tree().create_timer(5.0).timeout.connect(func() -> void:
					if t.state == State.ORDERED and t.drinking == 0:
						_round_finished(t))
	tables_changed.emit()


func _menu_named(name: String) -> MenuItem:
	for m: MenuItem in _economy().menu:
		if m.display_name == name:
			return m
	return null


func _menu_list(names: Array) -> Array[MenuItem]:
	var out: Array[MenuItem] = []
	for nm in names:
		var m := _menu_named(String(nm))
		if m:
			out.append(m)
	return out
