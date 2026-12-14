extends Node
## Autoload "Game": the career around each shift.
##
##   - Days: the bar opens at 08:00 and closes at 20:00 (one real minute = one hour,
##     12 minutes a day). At closing no new guests come in; serve the last ones,
##     then close the day at the register: the day report shows takings, tips,
##     rating, goals, XP; the game saves and the next day starts.
##   - Level and XP: every drink served, table paid, good rating and daily goal
##     gives XP. Levels unlock what you can buy.
##   - Licences and upgrades (register > Business): the café starts selling only
##     coffee and soft drinks. Buy the alcohol licence for wine and spirits, then
##     the cocktail course, a card terminal, more tables, better beans...
##   - Goals: three goals each day plus the next career goal, always on screen.
##   - Saving: user://save.json (money, stock, levels, unlocks, day, wallet) at the
##     end of each day and on "Save & quit". Settings in user://settings.cfg.
## Running Main.tscn directly (editor F5, tests) starts a fresh day without
## touching the save; the main menu starts career mode.

signal changed
signal level_up(level: int)
signal day_ended(report: Dictionary)

var save_path := "user://save.json"
## End the shift by itself once closing time has passed and the café is empty.
var auto_end_shift := true
const SETTINGS_PATH := "user://settings.cfg"
const VERSION := "1.0.0"
const DAY_SECONDS := 720.0
const OPEN_HOUR := 8
const CLOSE_HOUR := 20

## What can be bought (register > Business): id -> {name, price, level, needs, text}.
const UPGRADES := {
	"card_terminal": {"name": "Card terminal", "price": 250, "level": 1, "needs": "",
		"text": "Guests who want to pay by card can. Without it they grumble and pay cash."},
	"alcohol": {"name": "Alcohol licence", "price": 900, "level": 2, "needs": "",
		"text": "Sell wine, sparkling wine and spirits."},
	"more_tables": {"name": "More tables", "price": 600, "level": 2, "needs": "",
		"text": "Two more tables busy at once: more guests, more takings."},
	"premium_beans": {"name": "Premium beans", "price": 400, "level": 3, "needs": "",
		"text": "Specialty roast: coffee guests tip about 30 % more."},
	"cocktails": {"name": "Cocktail course", "price": 700, "level": 3, "needs": "alcohol",
		"text": "Sell cocktails: gin & tonic, margarita, espresso martini..."},
	"evening": {"name": "Evening licence", "price": 1200, "level": 5, "needs": "alcohol",
		"text": "Open until 22:00: two more hours of guests each day."},
}

## The waiter's training (register > Business), three levels each, paid from
## the drawer: id -> {name, text}. Prices in SKILL_PRICES by level.
const SKILLS := {
	"legs": {"name": "Quick feet", "text": "Walk and hurry 8 % faster per level."},
	"barista": {"name": "Barista training", "text": "Grinder, espresso shots, steam wand and milk machine: 18 % faster per level."},
	"hands": {"name": "Fast hands", "text": "Fridge filling, hot water and the glass washer: 20 % faster per level."},
}
const SKILL_MAX := 3
const SKILL_PRICES := [200, 450, 800]

const GOAL_KINDS := ["takings", "served", "rating", "coffees", "no_breaks", "tips", "tables"]

var career := false
var day := 1
var xp := 0
var level := 1
var unlocks: Dictionary[String, bool] = {}
var skills: Dictionary[String, int] = {}
var day_running := false
## Each day starts with the café closed: get ready (coffee, glasses, tables),
## then open it (register > Business > Open the café). The clock only runs
## and guests only come in while it is open.
var cafe_open := false
## Seconds since closing with nobody left in the café (the shift ends by itself).
var _empty_for := 0.0
var day_clock := 0.0
var closing_announced := false
var today: Dictionary = {}
var goals: Array[Dictionary] = []
var lifetime := {"days": 0, "served": 0, "takings": 0.0, "tips": 0.0}
var settings := {"music_db": -10.0, "sfx_db": 0.0, "sensitivity": 1.0, "quality": 1, "fullscreen": false, "head_bob": true}
## Save data waiting for the bar to be built (applied by apply_save()).
var _pending: Dictionary = {}
var _rng := RandomNumberGenerator.new()

## What makes today different (DayPlan.roll): weather, drink of the day, rushes, events.
var plan: Dictionary = {}
## The café's name around town, 1-5 stars: carries over from day to day and
## sets how many guests come in. Moves towards each day's average rating; an
## influencer's post moves it a lot.
var reputation := 3.0
## Tables in a row that paid 4 stars or more; tips grow with it.
var streak := 0
var best_streak := 0
var _rush_name := ""
const STREAK_TIP_STEP := 0.02
const STREAK_TIP_MAX := 6


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	load_settings()
	_reset_today()
	if DisplayServer.get_name() != "headless":
		add_child(Ambience.new())


# --- Levels -----------------------------------------------------------------------

## XP needed to go from `lvl` to the next level.
static func xp_for(lvl: int) -> int:
	return 150 + (lvl - 1) * 100


func add_xp(amount: int, _why := "") -> void:
	if amount <= 0:
		return
	xp += amount
	today.xp = today.get("xp", 0) + amount
	while xp >= xp_for(level):
		xp -= xp_for(level)
		level += 1
		level_up.emit(level)
		_notify("LEVEL UP! You are now level %d - new things to buy at the register (Business)" % level, "good")
		Snd.play(&"till")
	changed.emit()


# --- Unlocks ----------------------------------------------------------------------

func has(id: String) -> bool:
	return unlocks.get(id, false)


func can_buy(id: String) -> String:
	var u: Dictionary = UPGRADES[id]
	if has(id):
		return "Owned"
	if level < u.level:
		return "Needs level %d" % u.level
	if u.needs != "" and not has(u.needs):
		return "Needs %s" % UPGRADES[u.needs].name
	var e := _economy()
	if e and e.money < u.price:
		return "Needs €%d in the drawer" % u.price
	return ""


func buy(id: String) -> bool:
	if can_buy(id) != "":
		return false
	var e := _economy()
	e.spend(float(UPGRADES[id].price), "Bought: %s" % UPGRADES[id].name)
	unlocks[id] = true
	add_xp(25)
	_notify("%s bought!" % UPGRADES[id].name, "good")
	if id == "card_terminal":
		_give_card_terminal()
	changed.emit()
	return true


## Is this drink on sale with the licences you have?
func sells(m: MenuItem) -> bool:
	match m.category:
		0, 4:
			# Coffees with alcohol in them count as cocktails.
			for id in m.recipe:
				if not (id in [&"coffee_beans", &"milk", &"hot_water", &"syrup", &"cola", &"tonic"]):
					return has("cocktails")
			return true
		1, 2:
			return has("alcohol")
		3:
			return has("cocktails")
	return true


## The licence a drink needs ("" if none).
func licence_for(m: MenuItem) -> String:
	if sells(m):
		return ""
	return "Cocktail course" if m.category == 3 or m.category == 0 else "Alcohol licence"


func unlock_all() -> void:
	for id in UPGRADES:
		unlocks[id] = true
	changed.emit()


# --- Skills -----------------------------------------------------------------------

func skill(id: String) -> int:
	return skills.get(id, 0)


func skill_price(id: String) -> int:
	return SKILL_PRICES[mini(skill(id), SKILL_MAX - 1)]


func can_train(id: String) -> String:
	if skill(id) >= SKILL_MAX:
		return "Maxed"
	var e := _economy()
	if e and e.money < skill_price(id):
		return "Needs €%d in the drawer" % skill_price(id)
	return ""


func train(id: String) -> bool:
	if can_train(id) != "":
		return false
	var price := skill_price(id)
	_economy().spend(float(price), "Training: %s" % SKILLS[id].name)
	skills[id] = skill(id) + 1
	add_xp(15)
	_notify("%s level %d!" % [SKILLS[id].name, skill(id)], "good")
	apply_skills()
	changed.emit()
	return true


## Speed (legs) or time (barista, hands) multiplier from training.
func skill_factor(id: String) -> float:
	match id:
		"legs":
			return 1.0 + 0.08 * skill(id)
		"barista":
			return pow(0.82, skill(id))
		"hands":
			return pow(0.8, skill(id))
	return 1.0


## Puts the training into the bar: player speed, machine and fridge timings.
## Base values are remembered on each node the first time.
func apply_skills() -> void:
	if not is_inside_tree():
		return
	var legs := skill_factor("legs")
	var barista := skill_factor("barista")
	var hands := skill_factor("hands")
	for node in _all_nodes(get_tree().root):
		if node is Player:
			_scale(node, "walk_speed", legs)
			_scale(node, "sprint_speed", legs)
		elif node is EspressoMachine:
			_scale(node, "shot_seconds", barista, 3.0)
			_scale(node, "steam_seconds", barista, 1.5)
			_scale(node, "hot_water_seconds", hands, 1.0)
		elif node is Grinder:
			_scale(node, "single_seconds", barista, 1.5)
			_scale(node, "double_seconds", barista, 1.8)
		elif node is MilkMachine:
			_scale(node, "dispense_seconds", barista, 1.2)
		elif node is BarFridge:
			_scale(node, "water_seconds", hands, 0.6)
			_scale(node, "mixer_seconds", hands, 0.8)
			_scale(node, "milk_base_seconds", hands, 0.5)
			_scale(node, "milk_seconds_per_serving", hands, 0.3)
		elif node is GlassWasher:
			_scale(node, "cycle_seconds", hands, 4.0)


static func _scale(node: Node, prop: String, factor: float, min_value := 0.0) -> void:
	var key := StringName("base_" + prop)
	if not node.has_meta(key):
		node.set_meta(key, node.get(prop))
	node.set(prop, maxf(float(node.get_meta(key)) * factor, min_value))


func _all_nodes(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_all_nodes(c))
	return out


func _give_card_terminal() -> void:
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	var data := load("res://resources/items/card_terminal.tres") as ItemData
	if bag and data and bag.get_item_count(data) == 0:
		bag.add_item(data)


# --- The day ----------------------------------------------------------------------

func close_hour() -> int:
	return CLOSE_HOUR + (2 if has("evening") else 0)


func day_length() -> float:
	return DAY_SECONDS * (close_hour() - OPEN_HOUR) / float(CLOSE_HOUR - OPEN_HOUR)


func begin_day() -> void:
	_reset_today()
	day_running = true
	day_clock = 0.0
	closing_announced = false
	cafe_open = false
	goals = _make_goals()
	streak = 0
	_rush_name = ""
	plan = DayPlan.roll(day, has("alcohol"), _rng, _special_candidates())
	var service := _service()
	if service:
		service.max_busy = 4 if has("more_tables") else 3
		service.max_busy += mini(level / 3, 2)
		service.enabled = false
	changed.emit()
	_announce_plan()
	_notify("Day %d - the café is still CLOSED. Get ready, then open it at the register (Business > Open the café). %s" % [day, "Goals: " + ", ".join(goals.map(func(g: Dictionary) -> String: return g.text))], "warning")


## Opens the doors: the clock starts at 08:00 and guests begin to arrive.
func open_cafe() -> void:
	if not day_running or cafe_open or closing_announced:
		return
	cafe_open = true
	var service := _service()
	if service:
		service.enabled = true
		service._next_arrival = 6.0
	Snd.play(&"door_chime")
	_notify("The café is OPEN (%s) - guests are coming in" % clock_text(), "good")
	changed.emit()


func _process(delta: float) -> void:
	if not day_running or get_tree().paused:
		return
	if cafe_open:
		day_clock += delta
		if not closing_announced:
			_update_rush()
			_run_events()
	if day_clock >= day_length() and not closing_announced:
		closing_announced = true
		var service := _service()
		if service:
			service.enabled = false
			service.on_closing()
		_notify("Closing time (%02d:00): no new guests. Serve the last tables, then close the day at the register." % close_hour(), "warning")
		Snd.play(&"door_chime")
	if today.get("_tick", 0.0) < day_clock - 1.0:
		today._tick = day_clock
		_check_goals()
	# After closing, once the last guests have gone: the shift ends by itself
	# and the day report comes up (as if closed at the register).
	if closing_announced and auto_end_shift:
		var service := _service()
		var empty: bool = service == null or (service.busy_tables().is_empty() and get_tree().get_nodes_in_group(&"guests").is_empty())
		_empty_for = _empty_for + delta if empty else 0.0
		if _empty_for >= 4.0 and not _any_window_open():
			_empty_for = 0.0
			_notify("The last guests have left - shift over!", "good")
			var report := end_day()
			get_tree().call_group(&"day_summary_ui", &"show_report", report)


## "13:40"
func clock_text() -> String:
	var minutes := int(day_clock / DAY_SECONDS * (CLOSE_HOUR - OPEN_HOUR) * 60.0)
	var h := OPEN_HOUR + minutes / 60
	return "%02d:%02d" % [mini(h, 23), minutes % 60]


func is_closing() -> bool:
	return closing_announced


## Why the day can't be closed yet ("" = it can).
func close_blocker() -> String:
	if not day_running:
		return "The day isn't running"
	if not cafe_open and not closing_announced:
		return "The café hasn't opened yet"
	if not closing_announced:
		return "Open until %02d:00 (now %s)" % [close_hour(), clock_text()]
	var service := _service()
	if service and not service.busy_tables().is_empty():
		return "Guests are still here"
	return ""


## The most served drinks today: [[name, count], ...] best first.
func top_drinks(n: int) -> Array:
	var d: Dictionary = today.get("drinks", {})
	var rows: Array = []
	for k in d:
		rows.append([k, int(d[k])])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1] or (a[1] == b[1] and String(a[0]) < String(b[0])))
	return rows.slice(0, n)


func _any_window_open() -> bool:
	for g in [&"register_ui", &"payment_ui", &"card_terminal_ui", &"day_summary_ui", &"pause_menu"]:
		for node in get_tree().get_nodes_in_group(g):
			if node is CanvasLayer and (node as CanvasLayer).visible:
				return true
	return get_tree().paused


## Ends the day: cash-up (takings into the drawer), report, XP, save.
func end_day() -> Dictionary:
	day_running = false
	var e := _economy()
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if wallet and e:
		var drop := wallet.take_amount(wallet.droppable())
		if drop > 0:
			wallet.takings = maxi(0, wallet.takings - drop)
			e.deposit(drop / 100.0, "End of day cash-up")
	_check_goals()
	var done := 0
	for g in goals:
		if g.done:
			done += 1
	if done == goals.size() and not goals.is_empty():
		add_xp(60, "all goals")
	var report := today.duplicate()
	report.day = day
	report.goals = goals.duplicate(true)
	report.goals_done = done
	report.level = level
	report.xp = xp
	report.xp_next = xp_for(level)
	report.money = e.money if e else 0.0
	report.rating = _avg(today.get("ratings", []))
	report.top_drinks = top_drinks(3)
	var rep_before := reputation
	if not today.get("ratings", []).is_empty():
		reputation = clampf(lerpf(reputation, report.rating, 0.35), 1.0, 5.0)
	reputation = clampf(reputation - 0.1 * int(today.get("walkouts", 0)), 1.0, 5.0)
	report.reputation = reputation
	report.reputation_change = reputation - rep_before
	report.best_streak = int(today.get("best_streak", 0))
	report.weather = DayPlan.weather(plan.get("weather", "cloudy")).label
	report.special = plan.get("special", "")
	best_streak = maxi(best_streak, report.best_streak)
	lifetime.days += 1
	lifetime.served += today.get("served", 0)
	lifetime.takings += today.get("takings", 0.0)
	lifetime.tips += today.get("tips", 0.0)
	day += 1
	_next_day_state = snapshot()
	if career:
		save_game()
	day_ended.emit(report)
	return report


# --- Today's stats and goals ---------------------------------------------------------

func _reset_today() -> void:
	today = {"served": 0, "takings": 0.0, "tips": 0.0, "ratings": [], "broken": 0, "coffees": 0, "tables": 0,
		"walkouts": 0, "xp": 0, "_tick": 0.0, "drinks": {}, "reviews": []}


## Called by Service / Economy / DroppedBody as things happen.
func record(kind: String, value: Variant = 1) -> void:
	match kind:
		"served":
			today.served += 1
			add_xp(8)
		"coffee":
			today.coffees += 1
		"paid":
			today.tables += 1
			today.takings += float(value)
			add_xp(15)
		"tip":
			today.tips += float(value)
		"rating":
			today.ratings.append(float(value))
			add_xp(int(float(value) * 4.0))
		"broken":
			today.broken += 1
		"walkout":
			today.walkouts += 1
			_break_streak("a table walked out")
			reputation = clampf(reputation - 0.05, 1.0, 5.0)
		"clean":
			add_xp(3)
		"drink":
			var d: Dictionary = today.get("drinks", {})
			d[String(value)] = int(d.get(String(value), 0)) + 1
			today.drinks = d
		"review":
			var r: Array = today.get("reviews", [])
			r.append(value)
			today.reviews = r
	_check_goals()
	changed.emit()


func _make_goals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := float(day)
	var pool := GOAL_KINDS.duplicate()
	pool.shuffle()
	for kind in pool.slice(0, 3):
		var g := {"kind": kind, "done": false}
		match kind:
			"takings":
				g.target = snappedf(60.0 + d * 25.0 + (80.0 if has("alcohol") else 0.0), 10.0)
				g.text = "Take €%d" % int(g.target)
			"served":
				g.target = 6 + day * 2
				g.text = "Serve %d drinks" % g.target
			"rating":
				g.target = 4.0 if day < 5 else 4.5
				g.text = "Average rating %.1f★ or better" % g.target
			"coffees":
				g.target = 4 + day
				g.text = "Serve %d coffees" % g.target
			"no_breaks":
				g.target = 0
				g.text = "Break nothing all day"
			"tips":
				g.target = snappedf(5.0 + d * 2.0, 1.0)
				g.text = "Earn €%d in tips" % int(g.target)
			"tables":
				g.target = 2 + day
				g.text = "Serve %d tables to the end" % g.target
		out.append(g)
	return out


func _check_goals() -> void:
	for g in goals:
		if g.done:
			continue
		var ok := false
		match g.kind:
			"takings": ok = today.takings >= g.target
			"served": ok = today.served >= g.target
			"coffees": ok = today.coffees >= g.target
			"tips": ok = today.tips >= g.target
			"tables": ok = today.tables >= g.target
			"rating": ok = today.ratings.size() >= 2 and _avg(today.ratings) >= g.target
			"no_breaks": ok = closing_announced and today.broken == 0
		if ok:
			g.done = true
			add_xp(40)
			_notify("Goal done: %s  (+40 XP)" % g.text, "good")
			Snd.play(&"till", null, -6.0)


## The next thing to aim for in the career (always one).
func career_goal() -> String:
	for id in ["card_terminal", "alcohol", "more_tables", "cocktails", "premium_beans", "evening"]:
		if has(id):
			continue
		var u: Dictionary = UPGRADES[id]
		var bits: PackedStringArray = []
		if level < u.level:
			bits.append("reach level %d" % u.level)
		var e := _economy()
		if e and e.money < u.price:
			bits.append("have €%d" % u.price)
		if bits.is_empty():
			return "Buy the %s at the register (Business)" % u.name
		return "%s: %s" % [u.name, " and ".join(bits)]
	return "Run the best café in town: keep a 5★ rating"


static func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var t := 0.0
	for v in a:
		t += float(v)
	return t / a.size()


# --- Saving -------------------------------------------------------------------------

func has_save() -> bool:
	return FileAccess.file_exists(save_path)


func save_summary() -> String:
	if not has_save():
		return ""
	var d := _read_save()
	return "Day %d  ·  Level %d  ·  €%.0f" % [int(d.get("day", 1)), int(d.get("level", 1)), float(d.get("economy", {}).get("money", 0.0))]


func new_career() -> void:
	career = true
	_fresh()
	day = 1
	xp = 0
	level = 1
	unlocks = {}
	skills = {}
	lifetime = {"days": 0, "served": 0, "takings": 0.0, "tips": 0.0}
	reputation = 3.0
	best_streak = 0
	_pending = {}
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func continue_career() -> void:
	career = true
	_fresh()
	var d := _read_save()
	day = int(d.get("day", 1))
	xp = int(d.get("xp", 0))
	level = int(d.get("level", 1))
	unlocks = {}
	for k in d.get("unlocks", {}):
		unlocks[String(k)] = true
	skills = {}
	for k in d.get("skills", {}):
		skills[String(k)] = int(d.skills[k])
	lifetime = d.get("lifetime", lifetime)
	reputation = float(d.get("reputation", 3.0))
	best_streak = int(d.get("best_streak", 0))
	_pending = d


## Everything that carries over to the next day.
func snapshot() -> Dictionary:
	var e := _economy()
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	var grinder := get_tree().get_first_node_in_group(&"grinder")
	var mm := get_tree().get_first_node_in_group(&"milk_machine")
	var d := {
		"version": VERSION, "day": day, "xp": xp, "level": level, "unlocks": unlocks, "lifetime": lifetime,
		"economy": e.save_data() if e else {},
		"wallet": {"counts": wallet.counts, "tips": wallet.tips, "takings": wallet.takings} if wallet else {},
		"bag": bag.save_data() if bag else {},
		"grinder": grinder.doses if grinder else 24,
		"milk_machine": mm.servings if mm else 16,
		"skills": skills,
		"reputation": reputation, "best_streak": best_streak,
	}
	# Saved in the middle of a shift: the clock, today's stats and goals too, so
	# Continue picks the day up where it was left (guests in the café go home).
	if day_running:
		d.shift = {"clock": day_clock, "closing": closing_announced, "open": cafe_open, "today": today, "goals": goals,
			"plan": plan, "streak": streak}
		# ...and the café itself: guests at their tables, cups and glasses where
		# they stand (what's in them, served to whom), trays, bills.
		var service := _service()
		if service:
			d.service = service.save_data()
		d.world = WorldSave.save(get_tree())
		if wallet:
			d.wallet.tips = wallet.tips
			d.wallet.takings = wallet.takings
	return d


func save_game() -> void:
	var d := snapshot()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))
		_notify("Game saved", "info")


func _read_save() -> Dictionary:
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


## Called once the bar is built: puts the saved money, stock, wallet... back.
func apply_save() -> void:
	if _pending.is_empty():
		return
	var d := _pending
	_pending = {}
	_resume_shift = d.get("shift", {})
	_resume_cafe = {}
	if not _resume_shift.is_empty():
		_resume_cafe = {"world": d.get("world", []), "service": d.get("service", {})}
	var e := _economy()
	if e and d.has("economy"):
		e.load_data(d.economy)
	var wallet := get_tree().get_first_node_in_group(&"wallet") as Wallet
	if wallet and d.has("wallet"):
		wallet.counts.clear()
		for k in d.wallet.get("counts", {}):
			wallet.counts[int(k)] = int(d.wallet.counts[k])
		# Tips go into the bar's money at the end of each day; mid-shift saves keep them.
		wallet.tips = int(d.wallet.get("tips", 0)) if d.has("shift") else 0
		wallet.takings = int(d.wallet.get("takings", 0)) if d.has("shift") else 0
		wallet.changed.emit()
	var bag := get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	if bag and d.has("bag") and not (d.bag as Dictionary).is_empty():
		bag.load_data(d.bag)
	var grinder := get_tree().get_first_node_in_group(&"grinder")
	if grinder and d.has("grinder"):
		grinder.doses = int(d.grinder)
	var mm := get_tree().get_first_node_in_group(&"milk_machine")
	if mm and d.has("milk_machine"):
		mm.servings = int(d.milk_machine)
		mm._refresh_display()


# --- Settings -------------------------------------------------------------------------

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		for k in settings:
			settings[k] = cfg.get_value("settings", k, settings[k])
	apply_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in settings:
		cfg.set_value("settings", k, settings[k])
	cfg.save(SETTINGS_PATH)


func apply_settings() -> void:
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	if music >= 0:
		AudioServer.set_bus_volume_db(music, float(settings.music_db))
		AudioServer.set_bus_mute(music, float(settings.music_db) <= -39.0)
	if sfx >= 0:
		AudioServer.set_bus_volume_db(sfx, float(settings.sfx_db))
		AudioServer.set_bus_mute(sfx, float(settings.sfx_db) <= -39.0)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	var player := get_tree().get_first_node_in_group(&"player") if is_inside_tree() else null
	if player:
		player.mouse_sensitivity = 0.0022 * float(settings.sensitivity)
		player.head_bob_enabled = bool(settings.head_bob)
	var lighting := get_tree().get_first_node_in_group(&"bar_lighting") if is_inside_tree() else null
	if lighting:
		lighting.set_quality(int(settings.quality), false)


# --- Helpers ----------------------------------------------------------------------

func _economy() -> Node:
	return get_node_or_null(^"/root/Economy")


func _service() -> Node:
	return get_node_or_null(^"/root/Service")


func _notify(text: String, kind: String) -> void:
	if is_inside_tree():
		get_tree().call_group(&"hud", &"notify", text, kind)


var _next_day_state: Dictionary = {}


## Before the bar reloads for the next day: carry today's end state over.
func prepare_next_day() -> void:
	_pending = _next_day_state
	_next_day_state = {}
	var service := _service()
	if service:
		service.reset_day()


## Called by the bar once it is built (CoffeeServiceSetup): restore the saved
## state, open the day and start the music.
func start_shift() -> void:
	apply_save()
	var cafe: Dictionary = _resume_cafe
	_resume_cafe = {}
	if _resume_shift.is_empty():
		begin_day()
	else:
		_resume(_resume_shift)
		_resume_shift = {}
	apply_settings()
	apply_skills()
	if not cafe.is_empty():
		# Let the bar finish putting out its own glasses, then swap in the saved ones.
		await get_tree().process_frame
		await get_tree().process_frame
		WorldSave.restore(get_tree(), cafe.get("world", []))
		var service := _service()
		if service and cafe.has("service"):
			service.load_data(cafe.service)
	var music := get_node_or_null(^"/root/Music")
	if music and not music._current.playing:
		music.start()


var _resume_shift: Dictionary = {}
var _resume_cafe: Dictionary = {}


## Continue a shift saved halfway: same time of day, stats and goals.
func _resume(sh: Dictionary) -> void:
	_reset_today()
	var t: Dictionary = sh.get("today", {})
	for k in t:
		today[k] = t[k]
	for k in ["served", "coffees", "tables", "broken", "walkouts", "xp"]:
		today[k] = int(today.get(k, 0))
	goals.clear()
	for g in sh.get("goals", []):
		goals.append((g as Dictionary).duplicate())
	if goals.is_empty():
		goals = _make_goals()
	day_running = true
	day_clock = float(sh.get("clock", 0.0))
	closing_announced = bool(sh.get("closing", false))
	cafe_open = bool(sh.get("open", true))
	today._tick = day_clock
	plan = sh.get("plan", {})
	if plan.is_empty():
		plan = DayPlan.roll(day, has("alcohol"), _rng, _special_candidates())
	streak = int(sh.get("streak", 0))
	_rush_name = ""
	var service := _service()
	if service:
		service.max_busy = (4 if has("more_tables") else 3) + mini(level / 3, 2)
		service.enabled = cafe_open and not closing_announced
	changed.emit()
	_notify("Day %d continues - it's %s%s" % [day, clock_text(), "" if cafe_open else " (still closed: open it at the register)"], "info")


## Quick play: a fresh café for one unsaved day at a time.
func new_quick() -> void:
	career = false
	_fresh()


func _fresh() -> void:
	day = 1
	xp = 0
	level = 1
	unlocks = {}
	skills = {}
	_pending = {}
	_next_day_state = {}
	_resume_shift = {}
	_resume_cafe = {}
	reputation = 3.0
	streak = 0
	best_streak = 0
	plan = {}
	var service := _service()
	if service:
		service.reset_day()  # no tables left over from before the main menu
	var e := _economy()
	if e:
		e.reset_all()


# --- The day's plan: weather, drink of the day, rushes, events, reputation -----------

## Drinks that can be the drink of the day (on sale, not by the bottle).
func _special_candidates() -> Array[MenuItem]:
	var out: Array[MenuItem] = []
	var e := _economy()
	if e == null:
		return out
	for m: MenuItem in e.menu:
		if m.on_menu and not m.serve_bottle and sells(m):
			out.append(m)
	return out


func _announce_plan() -> void:
	if plan.is_empty():
		return
	var w := DayPlan.weather(plan.weather)
	var lines: PackedStringArray = ["Weather: %s" % w.intro]
	if plan.special != "":
		lines.append("Drink of the day: %s (guests order it more and tip better for it)." % plan.special)
	if not (plan.get("rushes", []) as Array).is_empty():
		lines.append("Rush hours: " + ", ".join(plan.rushes) + ".")
	_notify("  ".join(lines), "info")
	for ev: Dictionary in plan.get("events", []):
		var text: String = DayPlan.EVENTS[StringName(ev.id)].announce
		_notify(text % DayPlan.hour_text(ev.hour) if text.contains("%s") else text, "warning")


## The hour of the day as a decimal (13.5 = 13:30).
func hour() -> float:
	return OPEN_HOUR + day_clock / DAY_SECONDS * (CLOSE_HOUR - OPEN_HOUR)


## The rush going on now ({} if none).
func current_rush() -> Dictionary:
	if not day_running or not cafe_open or closing_announced:
		return {}
	return DayPlan.rush_at(hour(), has("alcohol"))


func weather_id() -> StringName:
	return StringName(str(plan.get("weather", "cloudy")))


func special_drink() -> String:
	return String(plan.get("special", ""))


## Multiplies the time between arrivals (lower = more guests): weather, reputation, rush.
func arrival_factor() -> float:
	var f := 1.0 / float(DayPlan.weather(weather_id()).arrivals)
	# Reputation 1 star: 40 % slower than normal; 5 stars: 30 % faster.
	f *= lerpf(1.4, 0.7, clampf((reputation - 1.0) / 4.0, 0.0, 1.0))
	if not current_rush().is_empty():
		f *= DayPlan.RUSH_ARRIVAL
	return f


func extra_tables() -> int:
	return DayPlan.RUSH_EXTRA_TABLES if not current_rush().is_empty() else 0


func _update_rush() -> void:
	var r := current_rush()
	var rush_name: String = r.get("name", "")
	if rush_name == _rush_name:
		return
	if rush_name != "":
		_notify(r.text, "warning")
		Snd.play(&"door_chime")
		var service := _service()
		if service:
			service._next_arrival = minf(service._next_arrival, 3.0)
	elif _rush_name != "":
		_notify("The %s is over - time to clear tables and restock." % _rush_name.to_lower(), "info")
	_rush_name = rush_name
	changed.emit()


func _run_events() -> void:
	var service := _service()
	if service == null:
		return
	for ev: Dictionary in plan.get("events", []):
		if ev.done or hour() < float(ev.hour):
			continue
		if service.start_event(StringName(ev.id)):
			ev.done = true
			_notify(DayPlan.EVENTS[StringName(ev.id)].arrive, "warning")
		else:
			# No clean table free: they wait at the door (try again in a while).
			ev.hour = hour() + 0.25
			_notify("Special guests are at the door, but there's no clean free table for them!", "bad")


## A table paid: 4 stars or more keeps the streak going.
func table_rated(stars: float) -> void:
	if stars >= 4.0:
		streak += 1
		today.best_streak = maxi(int(today.get("best_streak", 0)), streak)
		if streak in [3, 5, 8, 12, 20]:
			add_xp(streak * 5)
			_notify("HOT STREAK x%d - %d happy tables in a row! Tips +%d%% of the bill  (+%d XP)" % [streak, streak, int(streak_tip_bonus() * 100.0), streak * 5], "good")
			Snd.play(&"till", null, -4.0)
	else:
		_break_streak("a table wasn't happy")
	changed.emit()


func _break_streak(why: String) -> void:
	if streak >= 3:
		_notify("Streak lost (%s) - it was x%d" % [why, streak], "bad")
	streak = 0


## Extra tip from the streak, as a share of the bill (2 % per table, up to 12 %).
func streak_tip_bonus() -> float:
	return STREAK_TIP_STEP * mini(streak, STREAK_TIP_MAX)


## An influencer's post moves the reputation at once.
func influence(delta_stars: float) -> void:
	reputation = clampf(reputation + delta_stars, 1.0, 5.0)
	changed.emit()
