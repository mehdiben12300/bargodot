class_name Grinder
extends Station
## The burr grinder. Two jobs:
##   - hold a bag of beans, E: pour it into the hopper
##   - hold an empty portafilter, E: choose a single or double dose; the
##     portafilter sits in the grinder's fork under the chute while it grinds
##     (motor + burr sound, grounds falling), then E with a free hand takes it.
## One dose = one espresso's worth of beans (the coffee_beans stock serving).

@export var capacity := 80  # doses (~1.4 kg)
@export var start_doses := 24
## Seconds to grind a single / double dose (match the sound lengths).
@export var single_seconds := 3.0
@export var double_seconds := 4.0

var doses := 0

var _fork: PlacementSpot
var _grounds: CPUParticles3D
var _grinding := false
var _grind_end := 0.0


func _ready() -> void:
	super()
	add_to_group(&"grinder")
	doses = start_doses
	_fork = PlacementSpot.new()
	_fork.name = "Fork"
	add_child(_fork)
	_grounds = CPUParticles3D.new()
	_grounds.name = "Grounds"
	_grounds.emitting = false
	_grounds.amount = 160
	_grounds.lifetime = 0.35
	_grounds.direction = Vector3.DOWN
	_grounds.spread = 6.0
	_grounds.initial_velocity_min = 0.1
	_grounds.initial_velocity_max = 0.25
	_grounds.gravity = Vector3(0, -6.0, 0)
	_grounds.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_grounds.emission_sphere_radius = 0.008
	var quad := QuadMesh.new()
	quad.size = Vector2(0.003, 0.003)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.27, 0.16, 0.09)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = m
	_grounds.mesh = quad
	add_child(_grounds)


## Places the fork (where the portafilter rests) and the chute above it, in
## world space. Called by the coffee bar setup once the model is measured.
func set_fork(fork_world: Vector3, chute_world: Vector3) -> void:
	_fork.global_position = fork_world
	_grounds.global_position = chute_world


func get_prompt(player: Node) -> String:
	if _grinding:
		return "Grinding... %d s" % ceili(maxf(_grind_end - _now(), 0.0))
	var waiting := _fork_item()
	if waiting and _has_free_hand(player):
		return "Take the %s" % waiting.display_name().to_lower()
	var pf := _held(player, func(it: HoldableItem) -> bool: return it is Portafilter) as Portafilter
	if pf:
		if pf.used:
			return "Knock the used puck out first (knock box)"
		if pf.dose > 0:
			return "Already dosed - lock it into a group head"
		if doses <= 0:
			return "The hopper is empty - fill it with a bag of beans"
		return "Grind coffee into the portafilter"
	var bag := _held(player, _is_bean_bag)
	if bag:
		if doses >= capacity:
			return "Hopper is full"
		return "Fill the hopper with %s" % bag.display_name().to_lower()
	return "Grinder - hopper %d doses%s  ·  hold a portafilter to grind" % [doses, "  ·  low!" if doses < 6 else ""]


func can_interact(player: Node) -> bool:
	if not super(player) or _grinding:
		return false
	if _fork_item() and _has_free_hand(player):
		return true
	var pf := _held(player, func(it: HoldableItem) -> bool: return it is Portafilter) as Portafilter
	if pf:
		return pf.is_empty_basket() and doses > 0 and _fork.is_free()
	return _held(player, _is_bean_bag) != null and doses < capacity


func _interact(player: Node) -> void:
	var waiting := _fork_item()
	if waiting and _has_free_hand(player):
		waiting.set_locked(false)
		waiting._interact(player)
		return
	var pf := _held(player, func(it: HoldableItem) -> bool: return it is Portafilter) as Portafilter
	if pf:
		var options := []
		for spec in [["Single dose", 1, single_seconds], ["Double dose", 2, double_seconds]]:
			var n: int = spec[1]
			options.append({"label": spec[0], "detail": "%d dose%s · %.0f s" % [n, "" if n == 1 else "s", spec[2]] if doses >= n else "not enough beans",
				"enabled": doses >= n, "action": _grind.bind(player, pf, n, spec[2])})
		get_tree().call_group(&"choice_menu", &"open", "Grinder", options)
		return
	var bag := _held(player, _is_bean_bag)
	if bag == null:
		return
	var add := mini(capacity - doses, bag.servings())
	doses += add
	_economy().pour_out(bag, add)
	Snd.play(&"pour_water", global_position + Vector3(0, 0.6, 0), -6.0, 0.2)
	if bag.is_empty_bottle():
		bag.remove_from_world()
		_say("Hopper filled (+%d doses). Empty bag thrown away." % add)
	else:
		_say("Hopper filled (+%d doses). %d left in the bag." % [add, bag.servings()])


func _grind(player: Node, pf: Portafilter, n: int, seconds: float) -> void:
	var hands := _hands_of(player)
	if hands == null or not pf.held or doses < n or not _fork.is_free():
		return
	use_doses(n)
	hands.release(pf)
	pf.place_on(_fork)
	pf.set_locked(true, "Grinding...")
	_grinding = true
	_grind_end = _now() + seconds
	var snd := Snd.play(&"grinder" if n == 1 else &"grinder_long", _grounds.global_position)
	await get_tree().create_timer(0.35).timeout
	_grounds.emitting = true
	pf.grow_mound(n, seconds - 0.8)
	await get_tree().create_timer(seconds - 0.8).timeout
	_grounds.emitting = false
	await get_tree().create_timer(0.45).timeout
	_grinding = false
	if is_instance_valid(pf):
		# The grinder doses and levels the bed itself (no separate tamping step).
		pf.tamp()
		pf.set_locked(true, "Ground - take it")
		pf.state_changed.emit()
	_say("%s ground and levelled - take the portafilter and lock it into a group head" % ("Double dose" if n == 2 else "Single dose"))
	if snd:
		Snd.stop(snd, 0.1)


func use_doses(n: int) -> void:
	doses = maxi(doses - n, 0)
	if doses < 6:
		_say("Grinder hopper is running low - fill it with a bag of beans", "warning")
	var e := _economy()
	if e:
		e.stock_changed.emit()


func _fork_item() -> HoldableItem:
	return null if _fork.is_free() else _fork.item


func _has_free_hand(player: Node) -> bool:
	var hands := _hands_of(player)
	return hands != null and hands.has_free_hand()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _is_bean_bag(it: HoldableItem) -> bool:
	return it.is_stock_unit() and it.data.stock_id == &"coffee_beans" and not it.is_empty_bottle()
