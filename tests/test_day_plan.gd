extends SceneTree
## Test of what makes each day different:
##   - the day's plan: weather, drink of the day, rush hours, events
##   - weather shifts what guests order; the drink of the day is ordered more
##   - rush hours and reputation change how fast guests arrive
##   - the streak of happy tables and its tip bonus
##   - special guests: the health inspector (fine / bonus), the influencer
##     (reputation), the birthday party (biggest table, full)
##   - floating popups over a table; the day report's reputation and streak
## Uses its own save file (user://test_save.json), never your real save.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_day_plan.gd

var fails := 0
var game: Node
var service: Node
var economy: Node


func _initialize() -> void:
	game = get_root().get_node("Game")
	game.save_path = "user://test_save.json"
	game.new_career()
	game.day = 3
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	service = get_root().get_node("Service")
	economy = get_root().get_node("Economy")
	await _wait(60)
	service.enabled = false
	var nav := get_first_node_in_group(&"guest_nav") as GuestNav
	await _until(func() -> bool: return nav.is_ready(), 5.0)

	# --- The plan -------------------------------------------------------------------------
	var p: Dictionary = game.plan
	_check(DayPlan.WEATHER.has(StringName(str(p.get("weather", "")))), "today's weather: %s" % p.get("weather"))
	_check(game.special_drink() != "", "drink of the day: %s" % game.special_drink())
	_check(not (p.get("events", []) as Array).is_empty(), "day 3 has an event: %s" % str(p.get("events")))
	var rng := RandomNumberGenerator.new()
	var day1 := DayPlan.roll(1, false, rng, [] as Array[MenuItem])
	_check((day1.events as Array).is_empty(), "no events on day 1")
	_check(not (day1.rushes as Array).has("Aperitivo"), "no aperitivo hour without the alcohol licence")

	# --- Weather changes what is ordered --------------------------------------------------
	game.plan.weather = "cold"
	var cold := _share(0)
	game.plan.weather = "hot"
	var hot := _share(0)
	_check(cold > hot + 0.15, "coffee is ordered more on a cold day (%.0f%%) than a hot one (%.0f%%)" % [cold * 100.0, hot * 100.0])
	game.plan.weather = "cloudy"
	game.plan.special = "Cappuccino"
	var n := 0
	var total := 0
	for i in 200:
		for m: MenuItem in service._pick_drinks(2):
			total += 1
			if m.display_name == "Cappuccino":
				n += 1
	_check(float(n) / total > 0.25, "the drink of the day is ordered often (%d of %d)" % [n, total])

	# --- Rushes and reputation -------------------------------------------------------------
	game.open_cafe()
	game.day_clock = _clock_at(11.0)
	var calm: float = game.arrival_factor()
	_check(game.current_rush().is_empty(), "no rush at 11:00")
	game.day_clock = _clock_at(8.5)
	_check(game.current_rush().get("name", "") == "Morning rush", "morning rush at 08:30")
	_check(game.arrival_factor() < calm * 0.6 and game.extra_tables() == 1, "guests come faster in a rush (%.2f vs %.2f)" % [game.arrival_factor(), calm])
	game.day_clock = _clock_at(11.0)
	game.reputation = 1.0
	var low: float = game.arrival_factor()
	game.reputation = 5.0
	_check(game.arrival_factor() < low * 0.6, "a 5★ reputation brings more guests than 1★ (%.2f vs %.2f)" % [game.arrival_factor(), low])
	game.reputation = 3.0

	# --- Streak ---------------------------------------------------------------------------
	for i in 3:
		game.table_rated(4.5)
	_check(game.streak == 3 and is_equal_approx(game.streak_tip_bonus(), 0.06), "3 happy tables: streak x3, tips +6% of the bill")
	var t: Dictionary = service.seat_now(2, 1, &"normal")
	t.satisfaction = 1.0
	var with_streak: int = _tip_rate_sample(t)
	game.streak = 0
	var without: int = _tip_rate_sample(t)
	_check(with_streak > without, "the streak raises tips (%d vs %d cents on €40)" % [with_streak, without])
	game.streak = 3
	game.table_rated(2.0)
	_check(game.streak == 0, "an unhappy table ends the streak")
	service._leave(t)

	# --- Health inspector ------------------------------------------------------------------
	for gt in get_nodes_in_group(&"guest_tables"):
		(gt as GuestTable).set_needs_wipe(false)
	_check(service.start_event(&"inspector"), "the inspector comes in")
	var it: Dictionary = _table_of(&"inspector")
	_check(not it.is_empty() and it.guests == 1, "the inspector sits at table %s" % str(it.get("number")))
	var money: float = economy.money
	service._inspection(it)
	_check(economy.money > money + 59.0, "clean café: hygiene bonus (€%.0f -> €%.0f)" % [money, economy.money])
	var dirty_tables := 0
	for gt in get_nodes_in_group(&"guest_tables"):
		if (gt as GuestTable).table_number != it.number and dirty_tables < 3:
			(gt as GuestTable).set_needs_wipe(true)
			dirty_tables += 1
	money = economy.money
	service._inspection(it)
	_check(economy.money < money - 50.0, "3 unwiped tables: a fine (€%.0f -> €%.0f)" % [money, economy.money])
	service._leave(it)
	for gt in get_nodes_in_group(&"guest_tables"):
		(gt as GuestTable).set_needs_wipe(false)
	await _wait(5)

	# --- Influencer --------------------------------------------------------------------------
	_check(service.start_event(&"influencer"), "the influencer comes in")
	var inf: Dictionary = _table_of(&"influencer")
	var rep: float = game.reputation
	var ratings: int = game.today.ratings.size()
	service._after_payment(inf, 5.0, 100)
	_check(game.reputation > rep + 0.25, "a 5★ influencer post lifts the reputation (%.2f -> %.2f)" % [rep, game.reputation])
	_check(game.today.ratings.size() == ratings + 2, "the influencer's rating counts three times today")
	var pops := get_root().find_children("*", "Label3D", true, false).filter(
			func(l: Node) -> bool: return (l as Label3D).text.contains("tip"))
	_check(not pops.is_empty(), "a floating tip popup over the table: '%s'" % ((pops[0] as Label3D).text if not pops.is_empty() else ""))
	service._leave(inf)
	for gt in get_nodes_in_group(&"guest_tables"):
		(gt as GuestTable).set_needs_wipe(false)
	await _wait(5)

	# --- Birthday party -----------------------------------------------------------------------
	_check(service.start_event(&"birthday"), "the birthday party comes in")
	var b: Dictionary = _table_of(&"birthday")
	var biggest := 0
	for gt in get_nodes_in_group(&"guest_tables"):
		biggest = maxi(biggest, service._max_guests(gt))
	_check(not b.is_empty() and b.guests == biggest, "they take the biggest table, full (%s guests)" % str(b.get("guests")))
	_check(float(GuestTypes.stat(&"birthday", "tip")) >= 2.0, "birthday parties tip double")
	service._leave(b)

	# --- Day report ----------------------------------------------------------------------------
	game.record("rating", 5.0)
	var report: Dictionary = game.end_day()
	_check(report.has("reputation") and report.has("best_streak") and report.has("weather"),
			"the report shows reputation %.2f (%+.2f), best streak x%d, %s" % [report.reputation, report.reputation_change, report.best_streak, report.weather])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))

	print("\n%s" % ("ALL CHECKS PASSED" if fails == 0 else "%d CHECK(S) FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _share(cat: int) -> float:
	var hit := 0
	for i in 2000:
		if service._weighted_category() == cat:
			hit += 1
	return hit / 2000.0


func _clock_at(h: float) -> float:
	return (h - game.OPEN_HOUR) / float(game.CLOSE_HOUR - game.OPEN_HOUR) * game.DAY_SECONDS


## Average tip (cents) a happy table plans on a €10 bill.
func _tip_rate_sample(t: Dictionary) -> int:
	var sum := 0
	for i in 300:
		t.notes.clear()
		t.satisfaction = 1.0
		sum += int(service._plan_payment(t, 40.0).get("tip", 0))
	return sum / 300


func _table_of(kind: StringName) -> Dictionary:
	for k in service.tables:
		var t: Dictionary = service.tables[k]
		if t.get("kind", &"") == kind and t.state != service.State.FREE:
			return t
	return {}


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
