class_name BarFridge
extends Station
## Under-counter fridge: milk and mixers (stock without a bottle object) and a
## bottle of still water for the guests' glasses.
##   - hold the milk pitcher: pour cold milk into it (to steam at the machine)
##   - hold a clean glass: still water (free, served with every coffee), or a
##     serving of milk, tonic or cola
##   - carrying a tray with empty glasses on it: fill them all with water at once
##   - hold a carafe: fill it to the top with water (then F pours it into the
##     glasses on a tray, or into a glass in the other hand)
## Filling takes a few seconds (the liquid rises in the glass, a progress bar
## shows under the crosshair); your hands are busy meanwhile.

## Seconds to fill: a glass of still water, one serving of a mixer, and per
## 125 ml of milk poured into the pitcher (1 serving 3 s ... 3 servings 5 s).
@export var water_seconds := 2.0
@export var mixer_seconds := 2.5
@export var milk_base_seconds := 1.2
@export var milk_seconds_per_serving := 0.7

var _filling := false


func get_prompt(player: Node) -> String:
	if _filling:
		return "Filling..."
	var tray := _tray_with_glasses(player)
	if tray:
		var n := tray.empty_glasses().size()
		return "Fridge - fill the %d empty glass%s on the tray with water" % [n, "" if n == 1 else "es"]
	if _held(player, func(it: HoldableItem) -> bool: return it is MilkPitcher):
		return "Fridge - pour milk into the pitcher"
	if _held(player, _is_clean_container):
		return "Fridge - still water, milk or a mixer"
	var e := _economy()
	var parts: PackedStringArray = []
	for s: StockItem in e.stock:
		if s.item == null:
			parts.append("%s %d" % [s.display_name.to_lower(), e.servings(s.id)])
	return "Fridge (%s) - hold a glass or the milk pitcher" % ", ".join(parts)


func can_interact(player: Node) -> bool:
	return super(player) and not _filling and (_held(player, _is_clean_container) != null or _tray_with_glasses(player) != null)


## The tray in hand, if it carries empty glasses to fill with water.
func _tray_with_glasses(player: Node) -> Tray:
	var hands := _hands_of(player)
	var tray := hands.held_tray() if hands else null
	if tray == null or tray.empty_glasses().is_empty():
		return null
	# A glass or pitcher in the other hand comes first.
	if _held(player, func(it: HoldableItem) -> bool: return not (it is Tray) and _is_clean_container(it)):
		return null
	return tray


## All the empty glasses on the tray get water, one after the other.
func _fill_tray(hands: Hands, tray: Tray) -> void:
	var e := _economy()
	var glasses := tray.empty_glasses()
	var each := maxf(water_seconds * 0.45, 0.4)
	_filling = true
	var snd := Snd.play(&"pour_water", global_position + Vector3(0, 0.5, 0))
	var total := each * glasses.size()
	var step := func(k: float) -> void:
		var pos := k * glasses.size()
		for i in glasses.size():
			var g: HoldableItem = glasses[i]
			if is_instance_valid(g):
				g.visual_color = Color(0.62, 0.8, 0.98, 0.55)
				g.visual_ml = e.serving_volume(&"water") * clampf(pos - i, 0.0, 1.0)
				g.refresh_liquid()
	if hands:
		await hands.timed_task(total, "Filling %d glasses with water..." % glasses.size(), step)
	else:
		await get_tree().create_timer(total).timeout
	if snd:
		Snd.stop(snd, 0.2)
	var filled := 0
	for g in glasses:
		if is_instance_valid(g):
			g.visual_ml = -1.0
			if g.add_ingredient(&"water"):
				filled += 1
			g.refresh_liquid()
	_filling = false
	_say("%d glass%s of water on the tray" % [filled, "" if filled == 1 else "es"])


func _interact(player: Node) -> void:
	var e := _economy()
	var hands := _hands_of(player)
	var jug := _held(player, func(it: HoldableItem) -> bool: return it is MilkPitcher) as MilkPitcher
	if jug:
		var left: int = e.servings(&"milk")
		var options := []
		for n in [1, 2, 3]:
			var room: bool = e.volume_ml(jug.contents) + e.serving_volume(&"milk") * n <= jug.data.capacity_ml
			options.append({"label": "%d ml of milk" % (n * 125),
				"detail": ("%d left · %.0f s" % [left, _milk_seconds(n)]) if room else "too much for the pitcher",
				"enabled": left >= n and room, "action": _fill_jug.bind(hands, jug, n)})
		get_tree().call_group(&"choice_menu", &"open", "Fridge - milk pitcher", options)
		return
	var tray := _tray_with_glasses(player)
	if tray:
		_fill_tray(hands, tray)
		return
	var glass := _held(player, _is_clean_container)
	if glass == null:
		return
	if glass.data.container == &"carafe":
		_fill_carafe(hands, glass)
		return
	var options := [{"label": "Still water", "detail": "free · for the guests' table · %.0f s" % water_seconds,
		"enabled": glass.contents.is_empty(), "action": _water.bind(hands, glass)}]
	for s: StockItem in e.stock:
		if s.item != null:
			continue
		var left: int = e.servings(s.id)
		options.append({"label": s.display_name, "detail": "%s · %d left · %.0f s" % [s.serving_name, left, mixer_seconds],
			"enabled": left > 0, "action": _pour.bind(hands, glass, s.id)})
	get_tree().call_group(&"choice_menu", &"open", "Fridge", options)


func _milk_seconds(n: int) -> float:
	return milk_base_seconds + milk_seconds_per_serving * n


func _fill_jug(hands: Hands, jug: MilkPitcher, n: int) -> void:
	var e := _economy()
	if e.servings(&"milk") < n:
		_say("Out of milk - order more at the register")
		return
	await _fill(hands, jug, _milk_seconds(n), "Pouring %d ml of cold milk..." % (n * 125),
		e.serving_volume(&"milk") * n, Color(0.95, 0.94, 0.9, 0.95), &"pour_milk")
	if not is_instance_valid(jug) or not e.consume(&"milk", n):
		return
	jug.add_milk(n)
	_say("%d ml of cold milk in the pitcher - steam it at the steam wand" % (n * 125))


func _water(hands: Hands, glass: HoldableItem) -> void:
	var e := _economy()
	await _fill(hands, glass, water_seconds, "Filling the glass with still water...",
		e.serving_volume(&"water"), Color(0.75, 0.85, 0.95, 0.3), &"pour_water")
	if not is_instance_valid(glass):
		return
	if not glass.add_ingredient(&"water"):
		_say("The %s is too small for water" % glass.item_name.to_lower())
		return
	_say("Glass of water - put it on the tray with the coffee")


## A carafe is filled to the top with still water.
func _fill_carafe(hands: Hands, carafe: HoldableItem) -> void:
	var e := _economy()
	var per: int = e.serving_volume(&"water")
	var room := int((carafe.data.capacity_ml - e.volume_ml(carafe.contents)) / per)
	if room <= 0 or (not carafe.contents.is_empty() and not carafe.contents.has(&"water")) or carafe.contents.size() > 1:
		_say("The carafe is already full" if room <= 0 else "Empty the carafe first")
		return
	await _fill(hands, carafe, water_seconds * 1.5, "Filling the carafe with still water...",
		per * room, Color(0.62, 0.8, 0.98, 0.55), &"pour_water")
	if is_instance_valid(carafe):
		carafe.add_ingredient(&"water", room)
		_say("Carafe of water (%d glasses) - F pours it into the glasses on your tray" % carafe.contents.get(&"water", 0))


func _pour(hands: Hands, glass: HoldableItem, id: StringName) -> void:
	var e := _economy()
	var s: StockItem = e.get_stock(id)
	if e.volume_ml(glass.contents) + e.serving_volume(id) > glass.data.capacity_ml * 1.02:
		_say("The %s is full" % glass.item_name.to_lower())
		return
	await _fill(hands, glass, mixer_seconds, "Pouring %s..." % s.display_name.to_lower(),
		e.serving_volume(id), s.liquid_color, &"pour_milk" if id == &"milk" else &"pour_water")
	if is_instance_valid(glass):
		_say(e.pour_from_fridge(id, glass))


## The timed part: the liquid rises from what's in the container by `add_ml`
## while the hands are busy. The real contents change afterwards.
func _fill(hands: Hands, container: HoldableItem, seconds: float, label: String, add_ml: float, color: Color, sound: StringName) -> void:
	_filling = true
	var e := _economy()
	var start := float(e.volume_ml(container.contents))
	var from_color: Color = e.liquid_color(container.contents) if not container.contents.is_empty() else color
	var snd := Snd.play(sound, global_position + Vector3(0, 0.5, 0))
	var step := func(k: float) -> void:
		if is_instance_valid(container):
			container.visual_color = from_color.lerp(color, k * 0.6)
			container.visual_ml = start + add_ml * k
			container.refresh_liquid()
	if hands:
		await hands.timed_task(seconds, label, step)
	else:
		await get_tree().create_timer(seconds).timeout
	if snd:
		Snd.stop(snd, 0.2)
	if is_instance_valid(container):
		container.visual_ml = -1.0
		container.refresh_liquid()
	_filling = false


func _is_clean_container(it: HoldableItem) -> bool:
	return it.is_container() and not it.dirty
