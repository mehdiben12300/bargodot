class_name EspressoMachine
extends Station
## The 3-group espresso machine, worked like the real thing. Where you aim on
## the machine picks the part you use:
##
##   group head 1-3  - lock / unlock a portafilter (metal latch)
##                   - put a clean cup on the drip tray under it
##                   - start the shot when a dosed portafilter is locked in and a
##                     cup stands under it: pump buzz, the espresso runs from the
##                     spouts and rises in the cup; single dose = espresso,
##                     double = double espresso. Afterwards the puck is spent.
##   hot water tap   - (centre) put a cup under it to top up with hot water
##                     (espresso + hot water = americano)
##   steam wands     - (both ends) put a milk pitcher under one to steam it
##
## Each group head starts with a clean, empty portafilter locked in.

## Seconds a shot takes (the espresso_shot sound is made to match).
@export var shot_seconds := 10.0
@export var hot_water_seconds := 3.0
@export var steam_seconds := 4.5

## Group heads: where cups stand while brewing (PlacementSpot children).
@export var group_heads: Array[NodePath] = []

const STRIPPED_MESH := "res://assets/models/coffee/sanremo_body_no_portafilters.res"
## Height of the group heads' gasket (measured on the Sanremo model) and how far
## the basket centre sits behind the original cup spots.
const GROUP_SEAL_Y := 1.0
const BASKET_Z_OFFSET := 0.045
## Half the distance between two cups standing under one head.
const TWIN_CUP_X := 0.07

var _heads: Array[Dictionary] = []   # {cup: PlacementSpot, lock: PlacementSpot, busy, end, label}
var _water: Dictionary = {}
var _wands: Array[Dictionary] = []


func _ready() -> void:
	super()
	for i in group_heads.size():
		var cup := get_node(group_heads[i]) as PlacementSpot
		# Cups stand right under the spouts (the basket centre).
		cup.global_position.z += BASKET_Z_OFFSET
		var lock := PlacementSpot.new()
		lock.name = "Lock%d" % (i + 1)
		add_child(lock)
		lock.global_position = Vector3(cup.global_position.x, GROUP_SEAL_Y - Portafilter.RIM, cup.global_position.z)
		var stream := _make_stream()
		add_child(stream)
		var stream2 := _make_stream()
		add_child(stream2)
		# Two cups side by side under the twin spouts (a double dose split in two).
		var sides: Array[PlacementSpot] = []
		for side in [-1.0, 1.0]:
			var s := PlacementSpot.new()
			s.name = "Cup%d%s" % [i + 1, "L" if side < 0.0 else "R"]
			add_child(s)
			s.global_position = cup.global_position + Vector3(side * TWIN_CUP_X, 0, 0)
			sides.append(s)
		_heads.append({"cup": cup, "cup_l": sides[0], "cup_r": sides[1], "lock": lock, "busy": false, "end": 0.0,
			"label": "group head %d" % (i + 1), "x": cup.global_position.x, "stream": stream, "stream2": stream2})
	_strip_model_portafilters()
	var tray_y: float = _heads[0].cup.global_position.y if not _heads.is_empty() else global_position.y
	var front_z: float = _heads[0].cup.global_position.z if not _heads.is_empty() else global_position.z
	_water = _make_zone("hot water tap", Vector3(-0.345, tray_y, front_z))
	for x in [-0.06, -0.98]:
		var w := _make_zone("steam wand", Vector3(x, tray_y, front_z - 0.02))
		var puff := _make_steam()
		add_child(puff)
		puff.global_position = Vector3(x, tray_y + 0.13, front_z - 0.02)
		w.puff = puff
		_wands.append(w)
	_build_zone_markers(tray_y, front_z)


# --- Zone markers: which part of the machine E will use -----------------------------

const ZONE_COLOR := Color(1.0, 0.72, 0.3)

var _zone_box: MeshInstance3D
var _zone_title: Label3D
var _cup_ring: MeshInstance3D
var _focus_player: Node
var _tray_y := 0.0


## Small tags in front of the drip tray ("1", "2", "3", "HOT WATER", "STEAM") and
## a glowing box around the part you aim at, so you always know which group
## head (and which cup place) E will use.
func _build_zone_markers(tray_y: float, front_z: float) -> void:
	outline_on_focus = false  # the zone box replaces the whole-machine outline
	_tray_y = tray_y
	for i in _heads.size():
		_heads[i].tag = _tag(str(i + 1), Vector3(_heads[i].x, tray_y - 0.035, front_z - 0.115), 64)
	_water.tag = _tag("HOT WATER", Vector3(_water.x, tray_y - 0.035, front_z - 0.115), 26)
	for w in _wands:
		w.tag = _tag("STEAM", Vector3(w.x, tray_y - 0.035, front_z - 0.115), 26)
		w.tag.visible = false  # only when a milk pitcher is in the bar
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(ZONE_COLOR, 0.13)
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_zone_box = MeshInstance3D.new()
	_zone_box.mesh = BoxMesh.new()
	_zone_box.material_override = glow
	_zone_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone_box.visible = false
	add_child(_zone_box)
	_zone_title = Label3D.new()
	_zone_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zone_title.font_size = 30
	_zone_title.pixel_size = 0.0012
	_zone_title.outline_size = 8
	_zone_title.modulate = ZONE_COLOR
	_zone_title.no_depth_test = true
	_zone_title.visible = false
	add_child(_zone_title)
	var ring_mat := glow.duplicate() as StandardMaterial3D
	ring_mat.albedo_color = Color(ZONE_COLOR, 0.75)
	_cup_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.034
	ring.outer_radius = 0.042
	ring.rings = 24
	ring.ring_segments = 6
	_cup_ring.mesh = ring
	_cup_ring.material_override = ring_mat
	_cup_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cup_ring.visible = false
	add_child(_cup_ring)
	focused.connect(func(p: Node) -> void: _focus_player = p)
	unfocused.connect(func(_p: Node) -> void:
		_focus_player = null
		_zone_box.visible = false
		_zone_title.visible = false
		_cup_ring.visible = false)


func _tag(text: String, at: Vector3, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0008
	l.outline_size = 6
	l.modulate = Color(0.95, 0.9, 0.8, 0.9)
	l.rotation.y = PI  # read from the barista's side of the machine
	add_child(l)
	l.global_position = at
	return l


func _process(_delta: float) -> void:
	if _zone_box == null:
		return
	if Engine.get_process_frames() % 30 == 0:
		var pitchers := _pitcher_in_bar()
		for w in _wands:
			(w.tag as Label3D).visible = pitchers
	if _focus_player == null:
		return
	var z := _zone(_focus_player)
	_zone_box.visible = not z.is_empty()
	_zone_title.visible = not z.is_empty()
	_cup_ring.visible = false
	if z.is_empty():
		return
	var head := _is_head(z)
	var top: float = GROUP_SEAL_Y if head else _tray_y + 0.26
	var width := 0.25 if head else 0.1
	var front_z: float = (z.cup as Node3D).global_position.z if head else (z.spot as Node3D).global_position.z
	_zone_box.scale = Vector3(width, top - _tray_y + 0.02, 0.17)
	_zone_box.global_position = Vector3(float(z.x), (_tray_y + top) * 0.5, front_z)
	_zone_box.global_rotation = Vector3.ZERO
	var title := "Group %d" % (_heads.find(z) + 1) if head else ("Hot water" if z == _water else "Steam wand")
	if z.busy:
		title += "  ·  %d s" % ceili(maxf(float(z.end) - _now(), 0.0))
	_zone_title.text = title
	_zone_title.global_position = Vector3(float(z.x), top + 0.06, front_z - 0.08)
	# Which cup place: where a held cup would go, or the cup E would take.
	var ring_at: Variant = _cup_target(_focus_player, z)
	if ring_at != null:
		_cup_ring.visible = true
		_cup_ring.global_position = (ring_at as Vector3) + Vector3(0, 0.004, 0)
		_cup_ring.global_rotation = Vector3.ZERO


## Where the ring goes under head/tap `z`: the place a held cup would be put,
## or the cup that E would take. null = no ring.
func _cup_target(player: Node, z: Dictionary) -> Variant:
	var hands := _hands_of(player)
	if hands == null:
		return null
	var cup := _held(player, _is_clean_container)
	if _is_head(z):
		var cups := _cups(z)
		if cup and not (cup is MilkPitcher) and cups.size() < 2:
			if cups.is_empty():
				return (z.cup as Node3D).global_position
			return (z.cup_r as Node3D).global_position
		var aimed := _aimed_cup(player, z)
		if aimed and hands.has_free_hand():
			return aimed.global_position
		return null
	var s: PlacementSpot = z.spot
	return s.global_position


## Spawns an empty portafilter locked into every group head.
func fit_portafilters() -> void:
	for h in _heads:
		var lock: PlacementSpot = h.lock
		if lock.is_free():
			var pf := Portafilter.new()
			lock.add_child(pf)
			pf.spot = lock
			lock.item = pf
			pf.set_locked(true, "")


func _make_zone(label: String, at: Vector3) -> Dictionary:
	var spot := PlacementSpot.new()
	spot.name = label.to_pascal_case()
	add_child(spot)
	spot.global_position = at
	return {"spot": spot, "busy": false, "end": 0.0, "label": label, "x": at.x}


## Thin brown column from the spouts to the cup, shown while a shot runs.
func _make_stream() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0022
	cyl.bottom_radius = 0.0016
	cyl.height = 1.0
	cyl.radial_segments = 8
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.36, 0.2, 0.08, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	cyl.material = m
	mi.mesh = cyl
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _make_steam() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 60
	p.lifetime = 1.2
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.35
	p.gravity = Vector3(0, 0.25, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.12)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = m
	p.mesh = quad
	return p


## The machine model has its three portafilters baked into the mesh; swap in
## the copy without them (scripts/tools/build_coffee_props.gd) so the real,
## removable portafilters take their place.
func _strip_model_portafilters() -> void:
	if not ResourceLoader.exists(STRIPPED_MESH):
		return
	var model := get_node_or_null(highlight_target)
	if model == null:
		return
	var stripped := load(STRIPPED_MESH) as Mesh
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("Black_02_0"):
			mi.mesh = stripped


# --- Which part is aimed at -------------------------------------------------------

## The part nearest to where the player aims: a head, the water tap or a wand.
func _zone(player: Node) -> Dictionary:
	var aim := global_position
	if player is Player and (player as Player).interactor:
		aim = (player as Player).interactor.hit_point
	var best: Dictionary = {}
	var best_d := INF
	var zones: Array = _heads + [_water]
	if _pitcher_in_bar():
		zones += _wands
	for z in zones:
		# A group head is as wide as its two cups; the tap and wands are points.
		var d := absf(aim.x - float(z.x))
		if _is_head(z):
			d = maxf(0.0, d - 0.08)
		if d < best_d:
			best_d = d
			best = z
	return best


func _is_head(z: Dictionary) -> bool:
	return z.has("lock")


func _lock_item(z: Dictionary) -> Portafilter:
	var lock: PlacementSpot = z.lock
	return null if lock.is_free() else lock.item as Portafilter


## Cups standing under a group head (one in the middle, or two side by side).
func _cups(z: Dictionary) -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for key in ["cup", "cup_l", "cup_r"]:
		var s: PlacementSpot = z[key]
		if not s.is_free():
			out.append(s.item)
	return out


## The cup under head `z` nearest to where the player aims.
func _aimed_cup(player: Node, z: Dictionary) -> HoldableItem:
	var aim := global_position
	if player is Player and (player as Player).interactor:
		aim = (player as Player).interactor.hit_point
	var best: HoldableItem = null
	var best_d := INF
	for c in _cups(z):
		var d := absf(c.global_position.x - aim.x)
		if d < best_d:
			best_d = d
			best = c
	return best


func _spot_item(z: Dictionary) -> HoldableItem:
	if _is_head(z):
		var cups := _cups(z)
		return cups[0] if not cups.is_empty() else null
	var s: PlacementSpot = z.spot
	return null if s.is_free() else s.item


# --- Prompts and actions --------------------------------------------------------

func get_prompt(player: Node) -> String:
	var z := _zone(player)
	if z.is_empty():
		return ""
	if z.busy:
		var verb := "Pulling the shot" if _is_head(z) else ("Pouring hot water" if z == _water else "Steaming the milk")
		return "%s... %d s" % [verb, ceili(maxf(float(z.end) - _now(), 0.0))]
	var action := _action(player, z)
	if action.is_empty():
		return _status(z)
	return action.text


func can_interact(player: Node) -> bool:
	if not super(player):
		return false
	var z := _zone(player)
	return not z.is_empty() and not z.busy and not _action(player, z).is_empty()


func _interact(player: Node) -> void:
	var z := _zone(player)
	if z.is_empty() or z.busy:
		return
	var action := _action(player, z)
	if not action.is_empty():
		(action.run as Callable).call()


## What E would do at zone `z` right now: {text, run} or {} if nothing.
func _action(player: Node, z: Dictionary) -> Dictionary:
	var hands := _hands_of(player)
	if hands == null:
		return {}
	if _is_head(z):
		var pf := _lock_item(z)
		var cups := _cups(z)
		var held_pf := _held(player, func(it: HoldableItem) -> bool: return it is Portafilter) as Portafilter
		if held_pf and pf == null:
			return {"text": "Lock the portafilter into %s" % z.label, "run": _lock_in.bind(hands, held_pf, z)}
		var cup := _held(player, _is_clean_container)
		if cup and cups.size() < 2 and not (cup is MilkPitcher):
			var text := "Put the %s under %s" % [cup.item_name.to_lower(), z.label]
			if cups.size() == 1:
				text = "Put a second %s under %s (a double dose makes two espressos)" % [cup.item_name.to_lower(), z.label]
			return {"text": text, "run": _put_under.bind(hands, cup, z)}
		if pf and pf.ready_to_brew() and not cups.is_empty() and not (cups.size() == 2 and pf.dose < 2):
			var what := "double, 2 cups" if cups.size() == 2 else ("double" if pf.dose >= 2 else "single")
			return {"text": "Start the shot (%s, %s)" % [z.label, what], "run": _brew.bind(z, pf, cups)}
		var aimed := _aimed_cup(player, z)
		if aimed and hands.has_free_hand():
			return {"text": "Take the %s" % _label(aimed), "run": _take.bind(player, aimed)}
		if pf and hands.has_free_hand():
			return {"text": "Unlock the portafilter from %s" % z.label, "run": _unlock.bind(player, pf)}
		return {}
	var on_spot := _spot_item(z)
	if z == _water:
		var cup := _held(player, _is_clean_container)
		if cup and on_spot == null and not (cup is MilkPitcher):
			return {"text": "Put the %s under the hot water tap" % cup.item_name.to_lower(), "run": _hot_water.bind(hands, cup)}
		if on_spot and hands.has_free_hand():
			return {"text": "Take the %s" % _label(on_spot), "run": _take.bind(player, on_spot)}
		return {}
	# Steam wand.
	var jug := _held(player, func(it: HoldableItem) -> bool: return it is MilkPitcher) as MilkPitcher
	if jug and on_spot == null:
		if jug.milk_servings() == 0:
			return {}
		return {"text": "Steam the milk in the pitcher", "run": _steam.bind(hands, jug, z)}
	if on_spot and hands.has_free_hand():
		return {"text": "Take the %s" % _label(on_spot), "run": _take.bind(player, on_spot)}
	return {}


## Prompt text when nothing can be done: what this part needs.
func _status(z: Dictionary) -> String:
	if _is_head(z):
		var pf := _lock_item(z)
		var cups := _cups(z)
		if pf == null:
			return "%s - no portafilter (lock one in)" % z.label.capitalize()
		if pf.used:
			return "%s - used puck in the portafilter: unlock it and knock it out" % z.label.capitalize()
		if not pf.ready_to_brew():
			return "%s - the portafilter is empty: grind coffee into it first" % z.label.capitalize()
		if cups.is_empty():
			return "%s - ready: put a cup under it (or two, with a double dose)" % z.label.capitalize()
		if cups.size() == 2 and pf.dose < 2:
			return "%s - a single dose is for one cup: grind a double dose for two" % z.label.capitalize()
		return z.label.capitalize()
	if z == _water:
		return "Hot water tap - hold a cup"
	return "Steam wand - hold a milk pitcher with milk (or use the milk machine)"


func _lock_in(hands: Hands, pf: Portafilter, z: Dictionary) -> void:
	hands.release(pf)
	pf.place_on(z.lock)
	pf.set_locked(true, "")
	# Twist in: it arrives turned out a little, then swings into the lock.
	await get_tree().create_timer(HoldableItem.MOVE_TIME + 0.02).timeout
	if not is_instance_valid(pf) or pf.spot != z.lock:
		return
	pf.rotation.y = deg_to_rad(-22)
	var tw := pf.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pf, "rotation:y", 0.0, 0.25)
	Snd.play(&"metal_lock", (z.lock as Node3D).global_position)
	if not pf.ready_to_brew():
		_say("Locked in %s - %s" % [z.label, "it has a used puck in it" if pf.used else "it's empty (that keeps it warm)"])


func _unlock(player: Node, pf: Portafilter) -> void:
	Snd.play(&"metal_click", pf.global_position)
	pf.set_locked(false)
	pf._interact(player)


## One cup goes in the middle; a second one makes the first slide to the left
## spout and stands under the right one.
func _put_under(hands: Hands, cup: HoldableItem, z: Dictionary) -> void:
	hands.release(cup)
	var centre: PlacementSpot = z.cup
	if _cups(z).is_empty():
		cup.place_on(centre)
		return
	if not centre.is_free():
		var first := centre.item
		centre.item = null
		first.place_on(z.cup_l)
	var right: PlacementSpot = z.cup_r
	cup.place_on(right if right.is_free() else z.cup_l)


func _take(player: Node, item: HoldableItem) -> void:
	item.set_locked(false)
	item._interact(player)


## Pulls the shot into one cup (single dose = espresso, double = double
## espresso) or splits a double dose between two cups (two espressos).
func _brew(z: Dictionary, pf: Portafilter, cups: Array[HoldableItem]) -> void:
	var e := _economy()
	var dose := pf.dose
	var per_cup: int = dose if cups.size() == 1 else maxi(1, dose / cups.size())
	var add_ml: float = e.serving_volume(&"coffee_beans") * per_cup
	for cup in cups:
		if e.volume_ml(cup.contents) + add_ml > cup.data.capacity_ml * 1.02:
			_say("That %s is too full for another shot" % cup.item_name.to_lower())
			return
	z.busy = true
	z.end = _now() + shot_seconds
	pf.set_locked(true, "")
	var starts: Array[float] = []
	var colors: Array[Color] = []
	for cup in cups:
		cup.set_locked(true, "Pulling the shot...")
		starts.append(e.volume_ml(cup.contents))
		colors.append(e.liquid_color(cup.contents) if not cup.contents.is_empty() else Color(0.3, 0.17, 0.08, 0.98))
	var snd := Snd.play(&"espresso_shot", (z.lock as Node3D).global_position)
	var streams: Array[MeshInstance3D] = [z.stream, z.stream2]
	var top: Vector3 = (z.lock as Node3D).global_position + Vector3(0, 0.002, 0)
	# Pre-infusion (3.5 s), then the espresso flows and the cups fill.
	var t := 0.0
	var flow_from := 3.5
	var flow_to := shot_seconds - 1.0
	while t < shot_seconds:
		await get_tree().process_frame
		var alive := is_instance_valid(pf)
		for cup in cups:
			alive = alive and is_instance_valid(cup)
		if not alive:
			break
		t += get_process_delta_time()
		var k := clampf((t - flow_from) / (flow_to - flow_from), 0.0, 1.0)
		var flowing := t > flow_from and t < flow_to
		for i in cups.size():
			var cup := cups[i]
			var stream := streams[i]
			stream.visible = flowing
			if flowing:
				# From the spout (one each side of the basket) to the cup's surface.
				var spout := top
				if cups.size() == 2:
					spout.x += 0.011 if cup.global_position.x > top.x else -0.011
				var level := cup.global_position + Vector3(0, 0.02 + 0.05 * k, 0)
				_aim_stream(stream, spout, level)
			cup.visual_color = colors[i].lerp(Color(0.32, 0.18, 0.08, 0.98), 0.8)
			cup.visual_ml = starts[i] + add_ml * k
			cup.refresh_liquid()
	for s in streams:
		s.visible = false
	z.busy = false
	if snd:
		Snd.stop(snd, 0.4)
	if not is_instance_valid(pf):
		return
	var names: PackedStringArray = []
	for cup in cups:
		if not is_instance_valid(cup):
			continue
		cup.visual_ml = -1.0
		cup.add_ingredient(&"coffee_beans", per_cup)
		cup.make_hot()
		if not pf.tamped:
			cup.quality_notes.append("watery shot (not tamped)")
		cup.set_locked(false)
		names.append(e.drink_name(cup.contents))
	pf.spend()
	_say("%s ready under %s" % [" + ".join(names), z.label], "info")


## Stretches a unit-height stream column from `from` down to `to`.
func _aim_stream(stream: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var dir := from - to
	var length := maxf(dir.length(), 0.01)
	var y := dir / length
	var x := y.cross(Vector3.BACK)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var zz := x.cross(y).normalized()
	stream.global_transform = Transform3D(Basis(x, y * length, zz), (from + to) * 0.5)


func _hot_water(hands: Hands, cup: HoldableItem) -> void:
	var e := _economy()
	if e.volume_ml(cup.contents) + e.serving_volume(&"hot_water") > cup.data.capacity_ml * 1.02:
		_say("No room for hot water in that %s" % cup.item_name.to_lower())
		return
	hands.release(cup)
	var spot: PlacementSpot = _water.spot
	cup.place_on(spot)
	cup.set_locked(true, "Hot water...")
	_water.busy = true
	_water.end = _now() + hot_water_seconds
	Snd.play(&"hot_water", spot.global_position + Vector3(0, 0.1, 0))
	var start_ml: float = e.volume_ml(cup.contents)
	var t := 0.0
	while t < hot_water_seconds:
		await get_tree().process_frame
		if not is_instance_valid(cup):
			_water.busy = false
			return
		t += get_process_delta_time()
		cup.visual_color = e.liquid_color(cup.contents).lerp(Color(0.4, 0.26, 0.15, 0.9), 0.5) if not cup.contents.is_empty() else Color(0.75, 0.8, 0.85, 0.25)
		cup.visual_ml = start_ml + e.serving_volume(&"hot_water") * clampf(t / (hot_water_seconds - 0.4), 0.0, 1.0)
		cup.refresh_liquid()
	_water.busy = false
	cup.visual_ml = -1.0
	cup.add_ingredient(&"hot_water", 1)
	cup.make_hot()
	cup.set_locked(false)
	_say("%s - take it from the hot water tap" % e.drink_name(cup.contents))


func _steam(hands: Hands, jug: MilkPitcher, z: Dictionary) -> void:
	hands.release(jug)
	var spot: PlacementSpot = z.spot
	jug.place_on(spot)
	jug.set_locked(true, "Steaming...")
	z.busy = true
	z.end = _now() + steam_seconds
	var puff: CPUParticles3D = z.puff
	puff.emitting = true
	var snd := Snd.play(&"steam_wand", spot.global_position + Vector3(0, 0.12, 0))
	await get_tree().create_timer(steam_seconds).timeout
	puff.emitting = false
	z.busy = false
	if snd:
		Snd.stop(snd, 0.2)
	if not is_instance_valid(jug):
		return
	jug.steamed = true
	jug.state_changed.emit()
	jug.set_locked(false)
	get_tree().call_group(&"hud", &"refresh_hands")
	_say("Milk steamed (65 °C, silky) - pour it into the cup: pitcher + cup in hands, F")


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _is_clean_container(it: HoldableItem) -> bool:
	return it.is_container() and not it.dirty


## What to call a cup/pitcher in prompts: the drink for a full cup.
func _label(it: HoldableItem) -> String:
	if it is MilkPitcher or it.contents.is_empty():
		return it.display_name().to_lower()
	return _economy().drink_name(it.contents).to_lower()


## The steam wands only take part when there is a milk pitcher to use them with
## (the milk machine does the milk otherwise).
func _pitcher_in_bar() -> bool:
	for it in get_tree().get_nodes_in_group(&"items"):
		if it is MilkPitcher:
			return true
	return false
