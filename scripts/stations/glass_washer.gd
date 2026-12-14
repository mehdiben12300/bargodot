class_name GlassWasher
extends Station
## Under-counter glass washer. E with a glass/cup in hand loads it (any leftover
## drink is poured away); E with empty hands starts the cycle; when it is done,
## E takes the clean glasses out one by one.
## With a tray in hand it all goes in one press: E loads every dirty glass and
## cup on the tray at once, and when the wash is done E puts the clean ones
## back onto the tray (as many as fit).

@export var capacity := 16
@export var cycle_seconds := 12.0

enum State { LOADING, WASHING, CLEAN }

var state := State.LOADING
var _rack: Array[HoldableItem] = []
var _time_left := 0.0


func get_prompt(player: Node) -> String:
	match state:
		State.WASHING:
			return "Glass washer - washing, %d s left" % ceili(_time_left)
		State.CLEAN:
			var tray := _tray(player)
			if tray and _fits_on(tray) > 0:
				return "Put the clean glasses on the tray (%d of %d fit)" % [_fits_on(tray), _rack.size()]
			if _hands_of(player) and _hands_of(player).has_free_hand():
				return "Take out a clean %s (%d left)" % [_rack[0].item_name.to_lower(), _rack.size()]
			return "Glass washer - %d clean glasses, free a hand (or bring a tray) to take them" % _rack.size()
	var dirty := _dirty_on_tray(player)
	if not dirty.is_empty():
		if _rack.size() >= capacity:
			return "Glass washer is full - start it with empty hands"
		var n := mini(dirty.size(), capacity - _rack.size())
		return "Load the %d dirty glass%s and cups from the tray (%d/%d)" % [n, "" if n == 1 else "es", _rack.size() + n, capacity]
	var glass := _held(player, _is_container)
	if glass:
		if _rack.size() >= capacity:
			return "Glass washer is full - start it with empty hands"
		var what := "pour away and load" if not glass.contents.is_empty() else "load"
		return "%s the %s (%d/%d)" % [what.capitalize(), glass.display_name().to_lower(), _rack.size(), capacity]
	if _rack.is_empty():
		return "Glass washer (empty)"
	return "Start the glass washer (%d glasses)" % _rack.size()


func can_interact(player: Node) -> bool:
	if not super(player) or state == State.WASHING:
		return false
	if state == State.CLEAN:
		var tray := _tray(player)
		return (tray != null and _fits_on(tray) > 0) or (_hands_of(player) != null and _hands_of(player).has_free_hand())
	if not _dirty_on_tray(player).is_empty():
		return _rack.size() < capacity
	return _held(player, _is_container) != null or not _rack.is_empty()


func _interact(player: Node) -> void:
	var hands := _hands_of(player)
	if state == State.CLEAN:
		var tray := _tray(player)
		if tray and _fits_on(tray) > 0:
			_unload_to_tray(tray)
			return
		var it: HoldableItem = _rack.pop_front()
		it.visible = true
		it.collision_layer = 1 << (LAYER - 1)
		hands.hold(it)
		if _rack.is_empty():
			state = State.LOADING
		return
	# A tray of dirty glasses and cups: all in at once.
	var dirty := _dirty_on_tray(player)
	if not dirty.is_empty():
		var loaded := 0
		for it in dirty:
			if _rack.size() >= capacity:
				break
			if it.spot:
				it.spot.item = null
				it.spot = null
			_load(it)
			loaded += 1
		Snd.play(&"glass", global_position, -4.0)
		var left := dirty.size() - loaded
		_say("%d loaded into the glass washer (%d/%d)%s" % [loaded, _rack.size(), capacity,
			" - full, %d still on the tray" % left if left > 0 else " - E with empty hands starts it"])
		return
	var glass := _held(player, _is_container)
	if glass and _rack.size() < capacity:
		hands.release(glass)
		_load(glass)
	elif not _rack.is_empty() and glass == null:
		state = State.WASHING
		_time_left = cycle_seconds
		_say("Glass washer started (%d glasses)" % _rack.size())


## Into the rack (leftovers poured away), out of sight until it's washed.
func _load(glass: HoldableItem) -> void:
	glass.held = false
	glass.empty_contents()
	glass.set_locked(false)
	glass.served_table = 0
	glass.reparent(self, false)
	glass.visible = false
	glass.collision_layer = 0
	_rack.append(glass)


## A glass back into the rack as it was (loading a save).
func rack_add(glass: HoldableItem) -> void:
	if glass.get_parent():
		glass.reparent(self, false)
	else:
		add_child(glass)
	glass.visible = false
	glass.collision_layer = 0
	_rack.append(glass)


## The tray in hand (E would act with it), if any.
func _tray(player: Node) -> Tray:
	var hands := _hands_of(player)
	return hands.held_tray() if hands else null


## The dirty glasses and cups on the tray in hand.
func _dirty_on_tray(player: Node) -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	var tray := _tray(player)
	if tray == null:
		return out
	for it in tray.items():
		if it.is_container() and it.dirty and not it.locked:
			out.append(it)
	return out


## How many clean glasses from the rack fit on the tray.
func _fits_on(tray: Tray) -> int:
	var room := 1.0001 - tray.used_load()
	var n := 0
	for it in _rack:
		var l := Tray.load_of(it)
		if l > room:
			break
		room -= l
		n += 1
	return n


func _unload_to_tray(tray: Tray) -> void:
	var moved := 0
	while not _rack.is_empty():
		var it: HoldableItem = _rack[0]
		if not tray.has_room(it):
			break
		_rack.pop_front()
		it.visible = true
		tray.load_item(it, tray.global_position)
		moved += 1
	if _rack.is_empty():
		state = State.LOADING
	Snd.play(&"glass", global_position, -4.0)
	_say("%d clean glass%s on the tray%s" % [moved, "" if moved == 1 else "es",
		(" - %d still in the washer" % _rack.size()) if not _rack.is_empty() else ""])


func _process(delta: float) -> void:
	if state != State.WASHING:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		for it in _rack:
			it.set_dirty(false)
		state = State.CLEAN
		_say("Glass washer done: %d clean glasses" % _rack.size(), "info")


func _is_container(it: HoldableItem) -> bool:
	return it.is_container()
