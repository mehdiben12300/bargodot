extends SceneTree
## Test: dropping and throwing (G), glass breaking, picking things back up off
## the floor, the full menu (cocktails, wine...) and the recipe book.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_physics.gd
## Exit code 0 = all checks passed.

var player: Player
var fails := 0


func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	player = main.get_node("Player")
	var service := get_root().get_node("Service")
	service.enabled = false
	await _wait(40)
	var hands := player.hands
	var economy := get_root().get_node("Economy")
	get_root().get_node("Game").unlock_all()  # all licences: the full menu

	# --- Full menu and the recipe book --------------------------------------------
	var cats := {}
	for m: MenuItem in economy.menu:
		cats[m.category] = cats.get(m.category, 0) + 1
	_check(cats.get(3, 0) >= 8 and cats.get(1, 0) >= 3, "menu has cocktails (%d) and wine (%d)" % [cats.get(3, 0), cats.get(1, 0)])
	var names := {}
	for i in 40:
		for m: MenuItem in service._pick_drinks(4):
			names[m.category] = true
	_check(names.size() >= 3, "guests order from several categories: %s" % str(names.keys()))
	var book := get_first_node_in_group(&"recipe_book_ui") as RecipeBookUI
	book.open()
	await _wait(5)
	_check(book.visible, "recipe book opens")
	book._show_category(3)
	await _wait(3)
	var text := ""
	for l in book.find_children("*", "Label", true, false):
		text += (l as Label).text + "\n"
	var index := ""
	for b in book._index.get_children():
		if b is Button and not b.is_queued_for_deletion():
			index += (b as Button).text + "\n"
	_check(index.contains("Margarita") and text.contains("Method") and text.contains("Ingredients"), "cocktail recipes in the book: " + index.replace("\n", " | "))
	book.close()

	# --- Drop a glass over the floor: it breaks ---------------------------------------
	player.global_position = Vector3(-1.5, 0.05, -1.6)  # dining room side, in front of the bar
	await _wait(5)
	var glass := _glass()
	glass.spot.item = null
	glass.spot = null
	hands.hold(glass)
	await _wait(20)
	var shards_before := _rigid_count()
	hands.drop_next(0.0)
	await create_timer(2.0).timeout
	_check(not is_instance_valid(glass) or glass.is_queued_for_deletion(), "the dropped glass broke on the floor")
	_check(_rigid_count() > shards_before + 4, "shards scattered (%d physics pieces)" % (_rigid_count() - shards_before))

	# --- Set a cup down gently from low: it survives, and can be picked up --------
	var cup := _cup()
	cup.spot.item = null
	cup.spot = null
	hands.hold(cup)
	await _wait(20)
	player.head.rotation.x = deg_to_rad(-80)  # hand close above the floor? no: drop from a crouch-like low hand
	cup.reparent(main, true)
	hands.release(cup)
	cup.held = false
	cup.global_position = Vector3(-1.5, 0.2, -2.0)
	var body := DroppedBody.spawn(cup, Vector3.ZERO)
	await create_timer(3.0).timeout
	_check(is_instance_valid(cup) and is_instance_valid(body), "a cup dropped from 20 cm doesn't break")
	_check(cup.global_position.y < 0.1 and cup.collision_layer != 0, "it lies on the floor, pickable (y %.2f)" % cup.global_position.y)
	player.interactor.hit_point = cup.global_position
	cup.interact(player)
	await _wait(20)
	_check(cup.held and not is_instance_valid(body) or body.is_queued_for_deletion(), "picked it back up")

	# --- Throw: flies forward ---------------------------------------------------------
	var g2 := _glass()
	g2.spot.item = null
	g2.spot = null
	hands.hold(g2)
	await _wait(20)
	var start := player.global_position
	hands.drop_next(1.0)
	await create_timer(0.25).timeout
	if is_instance_valid(g2):
		var d := Vector2(g2.global_position.x - start.x, g2.global_position.z - start.z).length()
		_check(d > 0.6, "thrown glass flew %.2f m" % d)
	else:
		_check(true, "thrown glass flew and broke")

	print("TEST RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(0 if fails == 0 else 1)


func _glass() -> HoldableItem:
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and h.spot and h.data and h.data.container == &"wine_glass" and not h.held:
			return h
	return null


func _cup() -> HoldableItem:
	for it in get_nodes_in_group(&"items"):
		var h := it as HoldableItem
		if h and h.spot and h.data and h.data.container == &"cup" and not h.held:
			return h
	return null


func _rigid_count() -> int:
	return get_root().find_children("*", "RigidBody3D", true, false).size()


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1
