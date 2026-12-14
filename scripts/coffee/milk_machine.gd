class_name MilkMachine
extends Station
## Automatic milk frother (like the fresh-milk units next to café machines):
## fill its cooled tank with milk from the fridge stock, then hold the cup with
## the espresso, press E and choose what the milk is for. The cup goes under the
## spout, the machine heats/foams the right amount (steam hiss, the milk rises)
## and E takes the finished drink.
##   - Cappuccino: 125 ml of milk foam
##   - Caffe latte: 250 ml of hot milk (in the same coffee cup as a cappuccino)
##   - Macchiato / extra: 125 ml hot milk
## The steam wand + pitcher still works for doing it by hand.

const SERVING_ML := 125
@export var capacity := 24       # servings (3 L)
@export var start_servings := 16
@export var dispense_seconds := 3.5

var servings := 0

var _spot: PlacementSpot
var _display: Label3D
var _busy := false
var _end := 0.0
var _foam: CPUParticles3D

const PROGRAMS := [
	["For a cappuccino", "125 ml milk foam", 1],
	["For a caffe latte", "250 ml hot milk", 2],
	["Hot milk", "125 ml", 1],
]


func _ready() -> void:
	_build()
	super()
	add_to_group(&"milk_machine")
	highlight_target = NodePath("Body")
	servings = start_servings
	_refresh_display()


func _build() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.78, 0.8)
	steel.metallic = 1.0
	steel.roughness = 0.28
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.05, 0.055)
	black.roughness = 0.4
	var body := Node3D.new()
	body.name = "Body"
	add_child(body)
	# Housing (0.2 wide, 0.36 high, 0.24 deep), front facing -Z (the barista).
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.36, 0.2)
	bm.material = steel
	box.mesh = bm
	box.position = Vector3(0, 0.18, 0.03)
	body.add_child(box)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.2, 0.06, 0.08)
	hm.material = steel
	head.mesh = hm
	head.position = Vector3(0, 0.33, -0.1)
	body.add_child(head)
	var panel := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.16, 0.12, 0.004)
	pm.material = black
	panel.mesh = pm
	panel.position = Vector3(0, 0.22, -0.072)
	body.add_child(panel)
	var spout := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.008
	sm.bottom_radius = 0.006
	sm.height = 0.03
	sm.material = black
	spout.mesh = sm
	spout.position = Vector3(0, 0.285, -0.11)
	body.add_child(spout)
	var grid := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.18, 0.012, 0.1)
	gm.material = black
	grid.mesh = gm
	grid.position = Vector3(0, 0.006, -0.11)
	body.add_child(grid)
	_display = Label3D.new()
	_display.font_size = 28
	_display.pixel_size = 0.0007
	_display.modulate = Color(0.55, 0.9, 1.0)
	_display.outline_size = 0
	_display.position = Vector3(0, 0.235, -0.075)
	_display.rotation.y = PI
	body.add_child(_display)
	var label := Label3D.new()
	label.text = "MILK"
	label.font_size = 26
	label.pixel_size = 0.0008
	label.modulate = Color(0.9, 0.9, 0.92)
	label.position = Vector3(0, 0.185, -0.075)
	label.rotation.y = PI
	body.add_child(label)
	_spot = PlacementSpot.new()
	_spot.name = "CupSpot"
	_spot.position = Vector3(0, 0.012, -0.12)
	add_child(_spot)
	_foam = CPUParticles3D.new()
	_foam.emitting = false
	_foam.amount = 40
	_foam.lifetime = 1.0
	_foam.direction = Vector3.UP
	_foam.spread = 30.0
	_foam.initial_velocity_min = 0.05
	_foam.initial_velocity_max = 0.15
	_foam.gravity = Vector3(0, 0.2, 0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = m
	_foam.mesh = quad
	_foam.position = Vector3(0, 0.12, -0.12)
	add_child(_foam)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.21, 0.37, 0.3)
	cs.shape = shape
	cs.position = Vector3(0, 0.185, -0.02)
	add_child(cs)


func _refresh_display() -> void:
	if _display:
		_display.text = "%.1f L" % (servings * SERVING_ML / 1000.0)


func get_prompt(player: Node) -> String:
	if _busy:
		return "Milk machine... %d s" % ceili(maxf(_end - _now(), 0.0))
	var done := _cup()
	if done and _has_free_hand(player):
		return "Take the %s" % _economy().drink_name(done.contents).to_lower()
	var cup := _held(player, _is_cup)
	if cup:
		if servings <= 0:
			return "The milk machine is empty - E with a free hand to fill it"
		return "Milk machine - add milk to the %s" % cup.display_name().to_lower()
	if servings < capacity and not _hands_of(player).is_holding():
		return "Fill the milk machine (%.1f / %.1f L)" % [servings * SERVING_ML / 1000.0, capacity * SERVING_ML / 1000.0]
	return "Milk machine (%.1f L) - hold a cup with espresso" % (servings * SERVING_ML / 1000.0)


func can_interact(player: Node) -> bool:
	if not super(player) or _busy:
		return false
	if _cup() and _has_free_hand(player):
		return true
	if _held(player, _is_cup) and servings > 0 and _cup() == null:
		return true
	return servings < capacity and _has_free_hand(player) and not _hands_of(player).is_holding()


func _interact(player: Node) -> void:
	var done := _cup()
	if done and _has_free_hand(player):
		done.set_locked(false)
		done._interact(player)
		return
	var cup := _held(player, _is_cup)
	var e := _economy()
	if cup and servings > 0:
		var options := []
		for p in PROGRAMS:
			var n: int = p[2]
			var room: bool = e.volume_ml(cup.contents) + e.serving_volume(&"milk") * n <= cup.data.capacity_ml * 1.02
			options.append({"label": p[0], "detail": p[1] if room and servings >= n else ("too much for this %s" % cup.item_name.to_lower() if not room else "not enough milk"),
				"enabled": room and servings >= n, "action": _dispense.bind(player, cup, n)})
		get_tree().call_group(&"choice_menu", &"open", "Milk machine", options)
		return
	# Fill the tank from the fridge's milk.
	var room := capacity - servings
	var options := []
	for litres in [1, 2]:
		var n := mini(litres * 8, room)
		var have: int = e.servings(&"milk")
		options.append({"label": "Pour in %d L of milk" % litres, "detail": "%d ml in stock" % (have * SERVING_ML),
			"enabled": n > 0 and have >= n, "action": _fill.bind(n)})
	get_tree().call_group(&"choice_menu", &"open", "Milk machine - fill", options)


func _fill(n: int) -> void:
	if not _economy().consume(&"milk", n):
		_say("Not enough milk - order more at the register")
		return
	servings += n
	_refresh_display()
	Snd.play(&"pour_milk", global_position + Vector3(0, 0.35, 0))
	_say("Milk machine filled (%.1f L)" % (servings * SERVING_ML / 1000.0))


func _dispense(player: Node, cup: HoldableItem, n: int) -> void:
	var hands := _hands_of(player)
	if hands == null or not cup.held or servings < n or _cup() != null:
		return
	var e := _economy()
	servings -= n
	_refresh_display()
	hands.release(cup)
	cup.place_on(_spot)
	cup.set_locked(true, "Milk machine...")
	_busy = true
	_end = _now() + dispense_seconds
	_foam.emitting = true
	var snd := Snd.play(&"steam_wand", global_position + Vector3(0, 0.2, -0.1), -4.0)
	var start: float = e.volume_ml(cup.contents)
	var color: Color = e.liquid_color(cup.contents) if not cup.contents.is_empty() else Color(0.95, 0.93, 0.88, 0.97)
	var t := 0.0
	while t < dispense_seconds:
		await get_tree().process_frame
		if not is_instance_valid(cup):
			break
		t += get_process_delta_time()
		var k := clampf(t / (dispense_seconds - 0.5), 0.0, 1.0)
		cup.visual_color = color.lerp(Color(0.86, 0.72, 0.55, 0.98), k)
		cup.visual_ml = start + e.serving_volume(&"milk") * n * k
		cup.refresh_liquid()
	_foam.emitting = false
	_busy = false
	if snd:
		Snd.stop(snd, 0.25)
	if not is_instance_valid(cup):
		return
	cup.visual_ml = -1.0
	cup.add_ingredient(&"milk", n)
	cup.make_hot()
	cup.set_locked(false)
	_say("%s ready at the milk machine" % e.drink_name(cup.contents))


func _cup() -> HoldableItem:
	return null if _spot.is_free() else _spot.item


func _has_free_hand(player: Node) -> bool:
	var hands := _hands_of(player)
	return hands != null and hands.has_free_hand()


func _is_cup(it: HoldableItem) -> bool:
	return it.is_container() and not it.dirty and not (it is MilkPitcher) and it.data.container != &"carafe"


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
