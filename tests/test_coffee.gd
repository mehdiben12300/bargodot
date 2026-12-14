extends SceneTree
## Test: the crosshair finds the right part of the coffee station, played like
## the player (aim the camera, press E): unlock a portafilter from a group head,
## grind into it at the grinder, tamp it, lock it back in, put a cup under it,
## pull the shot and take the espresso. tests/test_service_flow.gd covers the
## whole table service; this one checks the aiming and prompts.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_coffee.gd
## Exit code 0 = all checks passed.

var player: Player
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	get_root().get_node("Service").enabled = false  # no guests during the test
	await _wait(40)
	var hands := player.hands
	var machine := get_root().find_child("EspressoMachineStation", true, false) as EspressoMachine
	var grinder := get_first_node_in_group(&"grinder") as Grinder
	var head_spot: PlacementSpot = machine.get_node(machine.group_heads[0])
	var head := head_spot.global_position

	# 1. Look at group head 1 and unlock its portafilter.
	await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
	_check(player.interactor.current == machine, "looking at the espresso machine")
	_check(_prompt() == "Unlock the portafilter from group head 1", "prompt: '%s'" % _prompt())
	await _press_e()
	var pf := hands.get_item(Hands.Slot.RIGHT) as Portafilter
	_check(pf != null, "portafilter in hand: %s" % (pf.display_name() if pf else "-"))

	# 2. Grinder.
	var g := grinder.global_position
	await _aim(Vector3(g.x, 0.05, 0.1), g + Vector3(0, 0.05, -0.15))
	_check(player.interactor.current == grinder and _prompt() == "Grind coffee into the portafilter", "grinder prompt: '%s'" % _prompt())
	await _press_e()
	var menu := get_first_node_in_group(&"choice_menu") as ChoiceMenu
	var single := _menu_button(menu, "Single dose")
	_check(menu.visible and single != null, "dose menu open")
	single.pressed.emit()
	await create_timer(grinder.single_seconds + 0.6).timeout
	_check(_prompt().begins_with("Take the portafilter"), "ground: '%s'" % _prompt())
	await _press_e()
	_check(pf.held and pf.dose == 1, "took it back: %s" % pf.display_name())

	# 3. The grinder levels the coffee itself (no tamping step).
	_check(pf.tamped, "levelled by the grinder")

	# 4. Lock it in, cup under it, shot.
	await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
	_check(_prompt() == "Lock the portafilter into group head 1", "lock prompt: '%s'" % _prompt())
	await _press_e()
	var warmer := get_root().find_child("CupWarmer", true, false) as PlacementSurface
	var cup: HoldableItem = null
	for s in warmer.get_spots():
		if not s.is_free():
			cup = s.item
			break
	await _aim(Vector3(cup.global_position.x, 0.05, 0.0), cup.global_position + Vector3(0, 0.04, 0))
	await _press_e()
	_check(cup.held, "cup from the cup warmer")
	await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
	_check(_prompt() == "Put the coffee cup under group head 1", "cup prompt: '%s'" % _prompt())
	await _press_e()
	_check(_prompt().begins_with("Start the shot"), "shot prompt: '%s'" % _prompt())
	await _press_e()
	_check(_prompt().begins_with("Pulling the shot"), "brewing: '%s'" % _prompt())
	await create_timer(machine.shot_seconds + 0.5).timeout
	_check(_prompt() == "Take the espresso", "ready: '%s'" % _prompt())
	await _press_e()
	_check(cup.held and cup.display_name().begins_with("Espresso"), "took the espresso: %s" % cup.display_name())
	_check(cup.get_node_or_null(^"Liquid") != null and (cup.get_node(^"Liquid") as Node3D).visible, "coffee visible in the cup")

	# 5. Two espressos from one portafilter: double dose, two cups side by side.
	var counter := get_root().find_child("Counter", true, false) as PlacementSurface
	await _aim(Vector3(-1.6, 0.05, 0.1), Vector3(-1.6, 0.97, -0.38))
	await _press_e()
	_check(not cup.held, "put the espresso down on the counter")
	await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
	await _press_e()
	_check(pf.held and pf.used, "unlocked the used portafilter")
	var kb := get_root().find_child("KnockBox", true, false) as Station
	await _aim(Vector3(kb.global_position.x, 0.05, 0.15), kb.global_position + Vector3(0, 0.1, 0))
	await _press_e()
	await create_timer(0.8).timeout
	_check(pf.is_empty_basket(), "knocked out")
	await _aim(Vector3(g.x, 0.05, 0.1), g + Vector3(0, 0.05, -0.15))
	await _press_e()
	_menu_button(menu, "Double dose").pressed.emit()
	await create_timer(grinder.double_seconds + 0.6).timeout
	await _press_e()
	await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
	await _press_e()
	_check(pf.dose == 2 and not pf.held, "double dose locked in")
	var two: Array[HoldableItem] = []
	for s in warmer.get_spots():
		if not s.is_free() and two.size() < 2:
			two.append(s.item)
	for c in two:
		await _aim(Vector3(c.global_position.x, 0.05, 0.0), c.global_position + Vector3(0, 0.04, 0))
		await _press_e()
		await _aim(Vector3(head.x, 0.05, 0.05), head + Vector3(0, 0.12, 0))
		await _press_e()
	_check(not two[0].held and not two[1].held and absf(two[0].global_position.x - two[1].global_position.x) > 0.1, "two cups side by side under group head 1")
	_check(_prompt() == "Start the shot (group head 1, double, 2 cups)", "two-cup prompt: '%s'" % _prompt())
	await _press_e()
	await create_timer(machine.shot_seconds + 0.5).timeout
	_check(two[0].display_name().begins_with("Espresso") and two[1].display_name().begins_with("Espresso"), "two espressos: %s, %s" % [two[0].display_name(), two[1].display_name()])

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


## E: interact with whatever the crosshair ray targets (as Interactor does).
func _press_e() -> void:
	await create_timer(0.3).timeout
	var target := player.interactor.current
	if target and target.can_interact(player):
		target.interact(player)
	await _wait(20)


func _prompt() -> String:
	var t := player.interactor.current
	return t.get_prompt(player) if t else ""


func _menu_button(menu: ChoiceMenu, label: String) -> Button:
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(label):
			return b
	return null


## Stand at `stand` and turn the camera to look at `target`.
func _aim(stand: Vector3, target: Vector3) -> void:
	player.global_position = stand
	player.velocity = Vector3.ZERO
	for _k in 3:
		var d := (target - player.camera.global_position).normalized()
		player.rotation.y = atan2(-d.x, -d.z)
		player.head.rotation.x = asin(d.y)
		await physics_frame
	await _wait(5)


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
