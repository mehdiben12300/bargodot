extends SceneTree
## Test of guest kinds, small talk and the camera lean-in:
##   - kinds change patience, strictness and tips (a guest in a hurry gets
##     impatient sooner; a critic's review counts double)
##   - a regular orders their usual on a later visit
##   - E on a seated guest with nothing to do starts a chat; the first chat
##     cheers them up, too many annoy them; a guest in a hurry dislikes it
##   - guests greet the waiter when they come close
##   - the register leans the camera in before the POS opens, and back after
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_guests.gd
## Exit code 0 = all checks passed.

const TABLE := 3

var player: Player
var service: Node
var economy: Node
var nav: GuestNav
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	economy = get_root().get_node("Economy")
	service = get_root().get_node("Service")
	service.enabled = false
	await _wait(60)
	nav = get_first_node_in_group(&"guest_nav") as GuestNav
	await _until(func() -> bool: return nav.is_ready() and not nav.seats_for(TABLE).is_empty(), 5.0)

	# --- Kinds: data ------------------------------------------------------------------
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for i in 400:
		seen[GuestTypes.pick_kind(rng)] = true
	_check(seen.size() == GuestTypes.random_kinds().size(), "all %d kinds come up (%s)" % [GuestTypes.random_kinds().size(), ", ".join(seen.keys())])
	_check(GuestTypes.line(&"critic", "reply", rng) != "", "a kind without its own lines falls back to the normal ones")

	# --- In a hurry: impatient sooner ---------------------------------------------------
	var t := _seat(&"hurry", ["Lea"])
	var g: Guest = t.guest_nodes[0]
	_check(g.display_name() == "Lea (in a hurry)", "shown as '%s'" % g.display_name())
	t.state = service.State.ORDERED
	t.ordered_at = service.clock() - 140.0  # past 240 s x 0.55 patience
	service._update_table(t, 0.0)
	_check(t.warned, "a guest in a hurry complains after 140 s (normal guests wait 240 s)")
	_check(service.can_chat(TABLE, g), "can chat with a seated guest")
	var before: float = t.satisfaction
	var result: String = service.chat_with(TABLE, g)
	_check(t.satisfaction < before and result.contains("left alone"), "chatting to someone in a hurry annoys them: '%s'" % result)
	service._leave(t)
	await _wait(5)
	_clear_guests()

	# --- Ordinary guests: enjoy a chat, but not endless ones --------------------------------
	t = _seat(&"normal", ["Tom", "Mia"])
	g = t.guest_nodes[0]
	before = t.satisfaction
	result = service.chat_with(TABLE, g)
	_check(t.satisfaction > before and g.is_speaking(), "first chat cheers them up (+%.2f), they answer" % (t.satisfaction - before))
	before = t.satisfaction
	service.chat_with(TABLE, g)
	_check(is_equal_approx(t.satisfaction, before), "second chat: no more bonus")
	service.chat_with(TABLE, g)
	_check(t.satisfaction < before and t.notes.has("too much chatting"), "third chat: too much")
	t.state = service.State.ORDERED  # ordered already: nothing to take, so E chats
	var body := g.get_node("Body") as GuestBody
	_check(body.can_interact(player) and body.get_prompt(player).begins_with("Chat with Tom"), "prompt on a waiting guest: '%s'" % body.get_prompt(player))

	# --- Greeting when the waiter comes near ------------------------------------------------
	t.greeted = false
	var player_at := player.global_position
	player.global_position = Vector3(g.global_position.x + 1.0, player.global_position.y, g.global_position.z)
	service._check_greetings()
	_check(t.greeted, "guests greet the waiter coming close")
	player.global_position = player_at
	service._leave(t)
	await _wait(5)
	_clear_guests()

	# --- Regular: the usual -------------------------------------------------------------
	var espresso := _menu("Espresso")
	service.usuals["Giulia"] = espresso
	t = _seat(&"regular", ["Giulia"])
	var drinks: Array[MenuItem] = [_menu("Americano")]
	var said: String = service._regular_usual(t, drinks)
	_check(drinks[0] == espresso and said.begins_with("The usual"), "regular orders the usual: '%s'" % said)
	service._leave(t)
	await _wait(5)
	_clear_guests()

	# --- Critic: strict, and the review counts double ----------------------------------------
	t = _seat(&"critic", ["Paul"])
	_check(service._strict(t) > 1.0 and service._pt(t) < 1.0 * service.time_scale, "critic: stricter and a little less patient")
	var game := get_root().get_node_or_null("Game")
	if game:
		var n_before: int = game.today.ratings.size()
		service._critic_review(t, 4.5)
		_check(game.today.ratings.size() == n_before + 1, "critic's review adds a second rating")
	service._leave(t)
	await _wait(5)
	_clear_guests()

	# --- Camera: lean in to the register, then back ---------------------------------------
	var register := get_root().find_child("CashRegister", true, false)
	var interact := register.get_node("Interact") as CashRegister
	var reg_ui := get_first_node_in_group(&"register_ui") as CanvasLayer
	player.global_position = Vector3(interact.global_position.x, player.global_position.y, interact.global_position.z + 0.9)
	await _wait(30)
	var p0 := player.global_position
	interact._interact(player)
	await _wait(2)
	_check(not reg_ui.visible and player.is_focusing(), "camera moves first, POS not open yet")
	await _until(func() -> bool: return reg_ui.visible, 2.0)
	_check(reg_ui.visible, "POS opens after the camera move")
	var to_reg := (interact.global_position + Vector3.UP * CashRegister.SCREEN_HEIGHT - player.camera.global_position)
	var looking := -player.camera.global_basis.z
	print("     player moved %.2f m during the move; cam %s target %s" % [player.global_position.distance_to(p0), player.camera.global_position, interact.global_position])
	_check(looking.dot(to_reg.normalized()) > 0.97, "looking at the register (dot %.2f)" % looking.dot(to_reg.normalized()))
	_check(player.camera.fov < player.base_fov, "zoomed in a little (fov %.0f)" % player.camera.fov)
	reg_ui.call("close")
	await create_timer(0.6).timeout
	_check(not player.is_focusing() and is_equal_approx(player.camera.fov, player.base_fov) and not player.ui_open,
			"camera back after closing (fov %.0f)" % player.camera.fov)

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


# --- Helpers ----------------------------------------------------------------------

func _seat(kind: StringName, names: Array) -> Dictionary:
	var t: Dictionary = service.seat(TABLE, names.size(), kind)
	var seats := nav.seats_for(TABLE)
	for i in names.size():
		var g := Guest.new()
		g.table = TABLE
		g.guest_name = names[i]
		g.kind_label = GuestTypes.label(kind) if i == 0 else ""
		nav.add_child(g)
		g.global_position = seats[i].pos
		g.seat = seats[i]
		g.phase = Guest.Phase.SEATED
		t.guest_nodes.append(g)
		t.names.append(g.guest_name)
	service._all_seated(t)
	return t


func _clear_guests() -> void:
	for g in get_nodes_in_group(&"guests"):
		g.free()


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
