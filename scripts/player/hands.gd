class_name Hands
extends Node3D
## The player's two hands. Each holds at most one HoldableItem.
## Lives under the camera so held items stay in view.
## The item placed next is the one picked up most recently.
## Also shows the waiter's hands (WaiterHand) and moves items to/from the bag.

signal changed

enum Slot { RIGHT, LEFT }

## The waiter's bag (Q stores the item in hand, the bag window takes items out).
@export var bag: Inventory

@onready var _anchors: Array[Node3D] = [$Right, $Left]

var _items: Array[HoldableItem] = [null, null]
var _order: Array[int] = []  # slots in pick-up order, most recent last
var _visuals: Array[WaiterHand] = []


func _ready() -> void:
	add_to_group(&"hands")
	for slot in 2:
		var hand := WaiterHand.new()
		hand.name = "Visual" + ["Right", "Left"][slot]
		hand.side = slot
		add_child(hand)
		hand.setup(_anchors[slot])
		_visuals.append(hand)


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or busy:
		return
	if event.is_action_pressed("stash_item"):
		stash_next()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pour"):
		pour()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("drop_item"):
		_drop_pressed_at = Time.get_ticks_msec() / 1000.0
		get_viewport().set_input_as_handled()
	elif event.is_action_released("drop_item") and _drop_pressed_at >= 0.0:
		# Tap: let it drop. Hold and release: throw, harder the longer you hold (max 0.8 s).
		var held_for := Time.get_ticks_msec() / 1000.0 - _drop_pressed_at
		_drop_pressed_at = -1.0
		drop_next(clampf((held_for - 0.15) / 0.65, 0.0, 1.0))
		get_viewport().set_input_as_handled()


## F: pour one measure from the bottle in one hand into the glass in the other
## (or steamed milk from the pitcher into the cup).
func pour() -> void:
	if busy:
		return
	var a := _items[Slot.RIGHT]
	var b := _items[Slot.LEFT]
	if a is MilkPitcher or b is MilkPitcher:
		_pour_milk(a if a is MilkPitcher else b, b if a is MilkPitcher else a)
		return
	for pair in [[a, b], [b, a]]:
		var c: HoldableItem = pair[0]
		if c and c.is_container() and c.data.container == &"carafe" and c.contents.has(&"water"):
			_pour_carafe(c, pair[1])
			return
	var bottle: HoldableItem = null
	var glass: HoldableItem = null
	for it in [a, b]:
		if it == null:
			continue
		if it.is_stock_unit():
			bottle = it
		elif it.is_container():
			glass = it
	if bottle == null or glass == null:
		_message("To pour: hold a bottle in one hand and a glass in the other, then press F")
		return
	var economy := get_node_or_null(^"/root/Economy")
	if economy:
		var before := glass.contents.duplicate()
		var msg: String = economy.pour(bottle, glass)
		_message(msg)
		if glass.contents != before:
			var s = economy.get_stock(bottle.data.stock_id)
			_pour_fx(bottle, glass, s.liquid_color if s else Color(0.8, 0.7, 0.5, 0.6))
	changed.emit()


## Water from a carafe: into every empty glass on the tray in the other hand,
## or into the one glass held in the other hand.
func _pour_carafe(carafe: HoldableItem, other: HoldableItem) -> void:
	var targets: Array[HoldableItem] = []
	if other is Tray:
		targets = (other as Tray).empty_glasses()
	elif other and other.is_container() and not other.dirty and other.contents.is_empty() and other.data.container != &"carafe":
		targets = [other]
	if targets.is_empty():
		_message("Hold the carafe and a tray with empty glasses (or an empty glass), then press F")
		return
	var filled := 0
	for g in targets:
		if not carafe.contents.has(&"water"):
			break
		if g.add_ingredient(&"water"):
			carafe.take_ingredient(&"water")
			filled += 1
	Snd.play(&"pour_water", carafe.global_position, -3.0)
	var left: int = carafe.contents.get(&"water", 0)
	_message("Poured %d glass%s of water%s" % [filled, "" if filled == 1 else "es",
		(" - %d left in the carafe" % left) if left > 0 else " - the carafe is empty"])
	changed.emit()


## Steamed milk from the pitcher into the cup, one 125 ml serving per press.
func _pour_milk(jug: MilkPitcher, cup: HoldableItem) -> void:
	if cup == null or not cup.is_container() or cup is MilkPitcher:
		_message("Hold the milk pitcher in one hand and a cup with espresso in the other, then F")
		return
	if cup.dirty:
		_message("That %s is dirty: wash it first" % cup.item_name.to_lower())
		return
	if jug.milk_servings() == 0:
		_message("The pitcher is empty - fill it with milk at the fridge")
		return
	if not cup.add_ingredient(&"milk"):
		_message("The %s is full" % cup.item_name.to_lower())
		return
	var was_steamed := jug.steamed
	jug.take_serving()
	if not was_steamed and not cup.quality_notes.has("cold milk"):
		cup.quality_notes.append("cold milk")
	# Tilt the pitcher over the cup while pouring.
	var rest := jug.rotation
	jug.tilting = true
	var tw := jug.create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(jug, "rotation:z", rest.z + (0.9 if jug.get_parent() == _anchors[Slot.RIGHT] else -0.9), 0.25)
	tw.tween_interval(0.5)
	tw.tween_property(jug, "rotation", rest, 0.3)
	tw.tween_callback(func() -> void: jug.tilting = false)
	Snd.play(&"pour_milk", cup.global_position)
	var e := get_node_or_null(^"/root/Economy")
	_message("Poured %s milk - %s" % ["steamed" if was_steamed else "cold", e.drink_name(cup.contents) if e else ""])
	changed.emit()


## The tray in a hand, if any.
func held_tray() -> Tray:
	for it in _items:
		if it is Tray:
			return it
	return null


## Carrying drinks on a tray: no hurrying (see Player).
func carrying_loaded_tray() -> bool:
	var t := held_tray()
	return t != null and t.is_loaded()


## True during timed hand actions (tamping, writing an order): E/F/Q wait.
var busy := false


func set_busy(value: bool) -> void:
	busy = value


var _task_t := 0.0
var _task_len := 0.0
var _task_label := ""


## A timed hand action (filling a glass at the fridge...): E/F/Q wait and the
## HUD shows a progress bar with `label` under the crosshair. `on_step(k)` is
## called every frame with the progress 0..1 (e.g. to raise the liquid).
func timed_task(seconds: float, label: String, on_step := Callable()) -> void:
	busy = true
	_task_t = 0.0
	_task_len = maxf(seconds, 0.01)
	_task_label = label
	while _task_t < _task_len:
		await get_tree().process_frame
		_task_t += get_process_delta_time()
		if on_step.is_valid():
			on_step.call(clampf(_task_t / _task_len, 0.0, 1.0))
	_task_len = 0.0
	_task_label = ""
	busy = false


## 0..1 while a timed hand action runs, -1 otherwise.
func task_progress() -> float:
	return _task_t / _task_len if _task_len > 0.0 else -1.0


func task_label() -> String:
	return _task_label


var _pad: Node3D
var _pen: Node3D


## Order pad in the left hand and pen in the right while taking an order.
func show_writing(on: bool) -> void:
	if on and _pad == null:
		var paper := StandardMaterial3D.new()
		paper.albedo_color = Color(0.97, 0.96, 0.9)
		paper.roughness = 0.9
		_pad = MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.09, 0.006, 0.12)
		pm.material = paper
		(_pad as MeshInstance3D).mesh = pm
		_pad.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(55), deg_to_rad(18), 0)), Vector3(0.05, 0.12, -0.03))
		_anchors[Slot.LEFT].add_child(_pad)
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color(0.1, 0.2, 0.55)
		_pen = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.004
		cm.bottom_radius = 0.003
		cm.height = 0.14
		cm.material = ink
		(_pen as MeshInstance3D).mesh = cm
		_pen.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50), 0, deg_to_rad(30))), Vector3(-0.05, 0.13, -0.05))
		_anchors[Slot.RIGHT].add_child(_pen)
		_visuals[Slot.LEFT].grip_flat(_pad)
		_visuals[Slot.RIGHT].grip_pen(_pen)
	elif not on and _pad:
		_pad.queue_free()
		_pen.queue_free()
		_pad = null
		_pen = null
		for slot in 2:
			if _items[slot]:
				_visuals[slot].grip(_items[slot])
			else:
				_visuals[slot].relax()


## Little scribbling motion of the pen while writing.
func _process(_delta: float) -> void:
	if _pen:
		var t := Time.get_ticks_msec() / 1000.0
		_pen.position = Vector3(-0.05 + sin(t * 9.0) * 0.012, 0.13 + sin(t * 23.0) * 0.004, -0.05 + cos(t * 6.0) * 0.006)


## The hand reaches forward a little (picking up, placing, pressing).
func reach(slot: int) -> void:
	if slot >= 0 and slot < _visuals.size():
		_visuals[slot].reach()


func has_free_hand() -> bool:
	return _items.has(null)


func is_holding() -> bool:
	return not _order.is_empty()


func get_item(slot: Slot) -> HoldableItem:
	return _items[slot]


## Item that E will put down next (most recently picked up), or null.
func next_to_place() -> HoldableItem:
	return _items[_order.back()] if is_holding() else null


func next_slot() -> int:
	return _order.back() if is_holding() else -1


## Take an item into a free hand (right first; a tray goes on the flat left
## hand). Returns false if both are full.
func hold(item: HoldableItem) -> bool:
	var slot: int = Slot.RIGHT if _items[Slot.RIGHT] == null else (Slot.LEFT if _items[Slot.LEFT] == null else -1)
	if item is Tray and _items[Slot.LEFT] == null:
		slot = Slot.LEFT
	if slot == -1:
		return false
	_items[slot] = item
	_order.append(slot)
	item.attach_to_hand(_anchors[slot])
	_visuals[slot].grip(item)
	_visuals[slot].reach()
	changed.emit()
	get_tree().call_group(&"economy", &"notify_stock_moved")
	return true


## Remove an item from whichever hand holds it (the caller decides where it goes).
func release(item: HoldableItem) -> void:
	var slot := _items.find(item)
	if slot == -1:
		return
	_items[slot] = null
	_order.erase(slot)
	_visuals[slot].relax()
	_visuals[slot].reach()
	changed.emit()


## Q: put the item that would be placed next into the bag.
func stash_next() -> bool:
	var item := next_to_place()
	return stash(item) if item else false


## Put a held item into the bag (it leaves the world; its ItemData goes in a slot).
func stash(item: HoldableItem) -> bool:
	if item == null or not _items.has(item):
		return false
	if bag == null or item.data == null:
		_message("%s can't go in the bag" % item.display_name())
		return false
	if not item.data.light:
		_message("The %s is too big for the bag - carry it (only small things: pad, pen, bills)" % item.item_name.to_lower())
		Snd.play(&"error")
		return false
	if not bag.can_fit(item.data):
		_message("Bag is full")
		return false
	bag.add_item(item.data)
	Snd.play(&"cloth")
	release(item)
	item.held = false
	item.queue_free()
	get_tree().call_group(&"economy", &"notify_stock_moved")
	_message("%s stored in the bag" % item.display_name())
	return true


## Take one `data` item out of the bag into a free hand.
func take_from_bag(data: ItemData) -> bool:
	if bag == null or data == null or data.scene_path == "" or not has_free_hand():
		return false
	if bag.remove_item(data, 1) == 0:
		return false
	var item := data.instantiate()
	item.data = data  # keeps per-item data (e.g. a bill's table and amount)
	add_child(item)  # needs a parent before attach_to_hand reparents it
	hold(item)
	return true


func _message(text: String) -> void:
	get_tree().call_group("hud", "show_message", text)


var _stream: MeshInstance3D
var _splash: CPUParticles3D


## The bottle tips over the glass, a stream runs from its neck into the glass
## (in the drink's colour), with a little splash and the pouring sound.
func _pour_fx(bottle: HoldableItem, glass: HoldableItem, color: Color) -> void:
	busy = true
	bottle.tilting = true
	var right := bottle.get_parent() == _anchors[Slot.RIGHT]
	var rest := bottle.transform
	var lean := Transform3D(Basis(Vector3.BACK, deg_to_rad(105.0 if right else -105.0)), rest.origin + Vector3(-0.13 if right else 0.13, 0.13, -0.02))
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(bottle, "transform", lean, 0.28)
	await tw.finished
	if _stream == null:
		_stream = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.004
		cyl.bottom_radius = 0.0025
		cyl.height = 1.0
		cyl.radial_segments = 8
		_stream.mesh = cyl
		_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var world: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		world.add_child(_stream)
		_splash = CPUParticles3D.new()
		_splash.amount = 24
		_splash.lifetime = 0.35
		_splash.explosiveness = 0.0
		_splash.direction = Vector3.UP
		_splash.spread = 70.0
		_splash.initial_velocity_min = 0.2
		_splash.initial_velocity_max = 0.45
		_splash.gravity = Vector3(0, -9.8, 0)
		_splash.scale_amount_min = 0.5
		_splash.scale_amount_max = 1.0
		var quad := QuadMesh.new()
		quad.size = Vector2(0.004, 0.004)
		var sm := StandardMaterial3D.new()
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.vertex_color_use_as_albedo = true
		quad.material = sm
		_splash.mesh = quad
		_stream.add_child(_splash)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, clampf(color.a + 0.25, 0.4, 0.95))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.05
	m.metallic_specular = 0.8
	_stream.material_override = m
	_splash.color = m.albedo_color
	Snd.play(&"pour_water", glass.global_position, -4.0, 0.15)
	var t := 0.0
	_stream.visible = true
	while t < 0.55:
		await get_tree().process_frame
		t += get_process_delta_time()
		if not is_instance_valid(bottle) or not is_instance_valid(glass):
			break
		var neck := bottle.to_global(Vector3(0, bottle.height(), 0))
		var into := glass.global_position + Vector3(0, glass.height() * 0.45, 0)
		_aim_column(_stream, neck, into)
		_splash.global_position = into
		_splash.emitting = true
	_stream.visible = false
	_splash.emitting = false
	if is_instance_valid(bottle):
		var back := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		back.tween_property(bottle, "transform", rest, 0.3)
		await back.finished
		if is_instance_valid(bottle):
			bottle.tilting = false
	busy = false


static func _aim_column(mi: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var dir := from - to
	var length := maxf(dir.length(), 0.01)
	var y := dir / length
	var x := y.cross(Vector3.BACK)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	mi.global_transform = Transform3D(Basis(x, y * length, x.cross(y).normalized()), (from + to) * 0.5)


var _drop_pressed_at := -1.0


## G: drop (strength 0) or throw (up to 1) the item that would be placed next.
## It becomes a physics object (DroppedBody): glass that lands hard breaks.
func drop_next(strength: float) -> void:
	var item := next_to_place()
	if item == null or busy:
		return
	if item is Tray and (item as Tray).is_loaded():
		_message("Put the drinks down before you drop the tray")
		return
	release(item)
	item.held = false
	item.spot = null
	var cam := get_parent() as Node3D
	var fwd := -cam.global_basis.z
	var vel := fwd * lerpf(0.6, 6.5, strength) + Vector3.UP * lerpf(0.2, 1.2, strength)
	var player := get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if player:
		vel += player.velocity
	DroppedBody.spawn(item, vel)
	Snd.play(&"cloth", item.global_position, -10.0)
	changed.emit()
	get_tree().call_group(&"economy", &"notify_stock_moved")


var _cloth: MeshInstance3D


## The bar cloth in the right hand, wiping in circles (hold-E chores).
func show_cloth(on: bool) -> void:
	if on and _cloth == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.88, 0.88, 0.84)
		m.roughness = 1.0
		_cloth = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.13, 0.015, 0.1)
		bm.material = m
		_cloth.mesh = bm
		_anchors[Slot.RIGHT].add_child(_cloth)
		_cloth.position = Vector3(-0.04, -0.05, -0.12)
		_visuals[Slot.RIGHT].grip_down(_cloth)
		Snd.play(&"cloth")
	elif not on and _cloth:
		_cloth.queue_free()
		_cloth = null
		if _items[Slot.RIGHT]:
			_visuals[Slot.RIGHT].grip(_items[Slot.RIGHT])
		else:
			_visuals[Slot.RIGHT].relax()


func _physics_process(_delta: float) -> void:
	if _cloth:
		var t := Time.get_ticks_msec() / 1000.0
		_cloth.position = Vector3(-0.04 + cos(t * 7.0) * 0.06, -0.06, -0.14 + sin(t * 7.0) * 0.04)
		_visuals[Slot.RIGHT].grip_down(_cloth)
