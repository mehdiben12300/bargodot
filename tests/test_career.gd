extends SceneTree
## Test: the career around the shifts - licences gate the menu, buying upgrades,
## levels, the POS staff PIN, a card payment on the terminal, wiping a table,
## closing the day (report, cash-up) and a save/load round trip.
## Uses its own save file (user://test_save.json), never your real save.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_career.gd

var fails := 0


func _initialize() -> void:
	var game := get_root().get_node("Game")
	game.save_path = "user://test_save.json"
	game.new_career()
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	var service := get_root().get_node("Service")
	service.enabled = false
	await _wait(60)
	var economy := get_root().get_node("Economy")
	var player: Player = main.get_node("Player")

	# --- Licences gate the menu ---------------------------------------------------
	_check(game.day_running and game.goals.size() == 3, "day %d running with 3 goals: %s" % [game.day, ", ".join(game.goals.map(func(g: Dictionary) -> String: return g.text))])
	var cats := {}
	for i in 30:
		for m: MenuItem in service._pick_drinks(4):
			cats[m.category] = true
	_check(not cats.has(1) and not cats.has(2) and not cats.has(3), "without licences guests only order coffee / soft drinks: %s" % str(cats.keys()))
	_check(game.can_buy("alcohol") == "Needs level 2", "alcohol licence needs level 2")
	_check(game.buy("card_terminal") and game.has("card_terminal"), "bought the card terminal (€%.0f left)" % economy.money)
	var bag := get_first_node_in_group(&"player_inventory") as Inventory
	_check(bag.get_item_count(load("res://resources/items/card_terminal.tres")) == 1, "the terminal is in the bag")
	var lvl: int = game.level
	game.add_xp(200)
	_check(game.level > lvl, "level up to %d" % game.level)
	economy.money += 500.0  # a few good days of takings
	_check(game.buy("alcohol"), "bought the alcohol licence")
	cats.clear()
	for i in 40:
		for m: MenuItem in service._pick_drinks(4):
			cats[m.category] = true
	_check(cats.has(1) or cats.has(2), "now guests order wine / spirits too: %s" % str(cats.keys()))

	# --- POS staff PIN ----------------------------------------------------------------
	var reg := get_first_node_in_group(&"register_ui") as RegisterUI
	reg.open()
	await _wait(3)
	_check(not reg._lock.visible, "the POS opens straight away (no staff code)")
	reg.close()

	# --- Card payment on the terminal ---------------------------------------------
	var card := get_first_node_in_group(&"card_terminal_ui") as CardTerminalUI
	var result := []
	card.open_card(3, {"amount": 830, "tip": 120}, func(charged: int, tip: int) -> void: result.append([charged, tip]))
	for k in ["9", "9", "9", "OK"]:
		card._key(k)
	_check(card._typed == "" and result.is_empty(), "overcharging is refused by the guest")
	for k in ["8", "3", "0", "OK"]:
		card._key(k)
	await create_timer(5.0).timeout
	_check(result.size() == 1 and result[0] == [830, 120], "card payment approved: %s" % str(result))

	# --- Wiping a table ----------------------------------------------------------------
	var table: GuestTable = null
	for t in get_nodes_in_group(&"guest_tables"):
		if (t as GuestTable).table_number == 4:
			table = t
	table.set_needs_wipe(true)
	_check(not service._is_clean(table), "a table with crumbs isn't ready for guests")
	_check(table.hold_seconds(player) > 0.0 and table.can_interact(player), "hold E to wipe it: '%s'" % table.get_prompt(player))
	table.interact(player)
	await _wait(5)
	_check(service._is_clean(table), "wiped")

	# --- Close the day, save, load ------------------------------------------------------
	_check(game.close_blocker() != "", "can't close before closing time: %s" % game.close_blocker())
	game.day_clock = game.day_length() + 1.0
	await _wait(5)
	_check(game.is_closing() and game.close_blocker() == "", "closing time, no guests left: the day can be closed")
	economy.money += 123.0
	var money: float = economy.money
	var report: Dictionary = game.end_day()
	_check(report.day == 1 and game.day == 2, "day report for day 1, next is day 2")
	_check(FileAccess.file_exists(game.save_path), "saved")
	var lvl_saved: int = game.level
	game.continue_career()
	_check(game.day == 2 and game.level == lvl_saved and game.has("alcohol") and game.has("card_terminal"), "loaded: day %d, level %d, licences kept" % [game.day, game.level])
	game.apply_save()
	_check(absf(economy.money - money) < 0.01, "money restored: €%.2f" % economy.money)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
