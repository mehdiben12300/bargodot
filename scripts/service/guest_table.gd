class_name GuestTable
extends PlacementSurface
## A guests' table. E on it, depending on the moment:
##   - guests waiting to order: take the order (pad + pen, hands free)
##   - carrying a loaded tray: serve everything on it the table ordered, each
##     drink in front of the guest who ordered it, plus their glasses of water
##   - a drink in the bare hand: served to whoever ordered it (no tray needed)
##   - anything else (the bill, an empty glass...): put it down as usual
## The Service autoload runs the guests; Guest nodes are their bodies.

@export var table_number := 1
@export var seats := 4


func _ready() -> void:
	super()
	add_to_group(&"guest_tables")


func _service() -> Node:
	return get_node_or_null(^"/root/Service")


func is_focusable(player: Node) -> bool:
	var s := _service()
	if s and s.table_needs_waiter(table_number):
		return enabled
	if needs_wipe and _hands(player) and not _hands(player).is_holding():
		return enabled
	return super(player)


func can_interact(player: Node) -> bool:
	var s := _service()
	if s and s.table_needs_waiter(table_number):
		return enabled and s.order_blocker(player) == ""
	var hands := _hands(player)
	if needs_wipe and hands and not hands.is_holding():
		return HoldAction.blocker(player) == ""
	if hands == null or not enabled:
		return false
	var tray := _serving_tray(hands)
	if tray and hands.next_to_place() == tray:
		return not _plan(tray.items()).is_empty() or _tray_item(tray) != null
	var hand_drink := _hand_drink(hands)
	if hand_drink and not _plan([hand_drink]).is_empty():
		return true
	return super(player)


func get_prompt(player: Node) -> String:
	var s := _service()
	if s and s.table_needs_waiter(table_number):
		var why: String = s.order_blocker(player)
		return why if why != "" else s.table_prompt(table_number)
	var hands := _hands(player)
	if needs_wipe and hands and not hands.is_holding():
		var why := HoldAction.blocker(player)
		return why if why != "" else "Hold E: wipe table %d (crumbs and coffee rings)" % table_number
	if hands == null or not hands.is_holding():
		return ""
	var tray := _serving_tray(hands)
	if tray and hands.next_to_place() == tray:
		var plan := _plan(tray.items())
		if not plan.is_empty():
			return "Serve table %d: %s" % [table_number, _plan_text(plan)]
		var it := _tray_item(tray)
		if it == null:
			return "Nothing on the tray for table %d" % table_number if tray.is_loaded() else ""
		if _place_point(player, it) == null:
			return "No space there on table %d" % table_number
		return "Put the %s on table %d (they didn't order it)" % [it.display_name().to_lower(), table_number]
	var hand_drink := _hand_drink(hands)
	if hand_drink:
		var plan := _plan([hand_drink])
		if not plan.is_empty():
			return "Serve table %d: %s" % [table_number, _plan_text(plan)]
	var base := super(player)
	return base + "  (table %d)" % table_number if base != "" else ""


func _interact(player: Node) -> void:
	var s := _service()
	if s and s.table_needs_waiter(table_number):
		s.waiter_at_table(table_number, player)
		return
	var hands := _hands(player)
	if needs_wipe and hands and not hands.is_holding():
		set_needs_wipe(false)
		Snd.play(&"cloth", global_position)
		var game := get_node_or_null(^"/root/Game")
		if game:
			game.record("clean")
		return
	var tray := _serving_tray(hands) if hands else null
	if tray and hands.next_to_place() == tray:
		var plan := _plan(tray.items())
		if not plan.is_empty():
			var n := _serve_plan(hands, plan)
			if n < plan.size():
				get_tree().call_group(&"hud", &"show_message", "No more space on table %d" % table_number)
			return
		var it := _tray_item(tray)
		var p = _place_point(player, it) if it else null
		if it and p != null:
			var spot := _spot_at(p)
			it.spot.item = null
			it.spot = null
			it.place_on(spot)
			hands.reach(Hands.Slot.RIGHT)
		return
	var hand_drink := _hand_drink(hands) if hands else null
	if hand_drink:
		var plan := _plan([hand_drink])
		if not plan.is_empty():
			_serve_plan(hands, plan)
			return
	super(player)


## With a tray, the ring previews the drink that would be served.
func _preview_item(player: Node) -> HoldableItem:
	var hands := _hands(player)
	if hands and _serving_tray(hands):
		return _tray_item(_serving_tray(hands))
	return super(player)


## The tray in hand when E would serve from it: only at a table with guests.
## At an empty table E puts the tray itself down (handy while clearing up).
func _serving_tray(hands: Hands) -> Tray:
	var tray := hands.held_tray()
	if tray == null or hands.next_to_place() != tray:
		return null
	var s := _service()
	return tray if s and s.has_party(table_number) else null


## A drink in the bare hand that E would put down next.
func _hand_drink(hands: Hands) -> HoldableItem:
	var it := hands.next_to_place() if hands else null
	return it if it and not (it is Tray) and _is_drink(it) else null


func _plan(items: Array[HoldableItem]) -> Array[Dictionary]:
	var s := _service()
	return s.plan_serving(table_number, items) if s else ([] as Array[Dictionary])


## "espresso to Anna, americano to Marco, 2 waters"
func _plan_text(plan: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	var waters := 0
	for e in plan:
		var it: HoldableItem = e.item
		if it.data.container != &"carafe" and it.contents.size() == 1 and it.contents.has(&"water"):
			waters += 1
			continue
		var name := _service()._economy().drink_name(it.contents).to_lower() as String
		parts.append("%s to %s" % [name, (e.guest as Guest).guest_name] if e.guest else name)
	if waters > 0:
		parts.append("%d water%s" % [waters, "" if waters == 1 else "s"])
	return ", ".join(parts)


## Puts each planned item down in front of its guest (from the tray or the
## hand). Returns how many were served.
func _serve_plan(hands: Hands, plan: Array[Dictionary]) -> int:
	var done := 0
	for e in plan:
		var it: HoldableItem = e.item
		var guest: Guest = e.guest
		var at := global_position
		if guest:
			at = global_position.lerp(Vector3(guest.global_position.x, global_position.y, guest.global_position.z), 0.6)
		var p = _place_point_at(at, it)
		if p == null:
			continue
		var spot := _spot_at(p)
		if it.held:
			hands.release(it)
		elif it.spot:
			it.spot.item = null
			it.spot = null
		if guest:
			it.set_meta(&"for_guest", guest)
		it.place_on(spot)
		done += 1
	if done > 0:
		hands.reach(Hands.Slot.RIGHT)
	return done


## Serve guest `guest` what is for them on the tray, or the drink in the hand.
## Returns a message ("" = served).
func serve_guest(player: Node, guest: Guest) -> String:
	var hands := _hands(player)
	var it := item_for(hands, guest) if hands else null
	if it == null:
		return "Nothing for %s in your hands or on the tray" % guest.guest_name
	var world := global_position.lerp(Vector3(guest.global_position.x, global_position.y, guest.global_position.z), 0.6)
	var p = _place_point_at(world, it)
	if p == null:
		return "No space on the table in front of %s" % guest.guest_name
	var spot := _spot_at(p)
	if it.held:
		hands.release(it)
	else:
		it.spot.item = null
		it.spot = null
	it.set_meta(&"for_guest", guest)
	it.place_on(spot)
	hands.reach(Hands.Slot.RIGHT)
	return ""


## What the waiter can serve this guest now: on the tray, or the drink in hand.
func item_for(hands: Hands, guest: Guest) -> HoldableItem:
	var tray := _serving_tray(hands)
	if tray:
		return tray_item_for(tray, guest)
	var hd := _hand_drink(hands)
	if hd:
		var s := _service()
		if s and (s.wanted_index_for(table_number, guest, hd) != -1 or (s._is_water(hd) and s.wants_water(table_number))):
			return hd
	return null


## What on the tray is for this guest: their ordered drink first, then water.
func tray_item_for(tray: Tray, guest: Guest) -> HoldableItem:
	var s := _service()
	if s == null:
		return null
	var water: HoldableItem = null
	for it in tray.items():
		if it.dirty or it.contents.is_empty() or it.locked:
			continue
		if s.wanted_index_for(table_number, guest, it) != -1:
			return it
		if water == null and it.data.container != &"carafe" and it.contents.size() == 1 and it.contents.has(&"water"):
			water = it
	return water if water and s.wants_water(table_number) else null


## Next thing to serve from the tray: an ordered drink first, then water.
func _tray_item(tray: Tray) -> HoldableItem:
	var s := _service()
	var water: HoldableItem = null
	var other: HoldableItem = null
	for it in tray.items():
		if it.dirty or it.contents.is_empty() or it.locked:
			continue
		if s and s.wanted_index(table_number, it) != -1:
			return it
		if it.data.container != &"carafe" and it.contents.size() == 1 and it.contents.has(&"water"):
			if water == null:
				water = it
		elif other == null:
			other = it
	if water and s and s.wants_water(table_number):
		return water
	return other if other else water


## A full cup/glass (a drink).
func _is_drink(it: HoldableItem) -> bool:
	return it.is_container() and not it.dirty and not it.contents.is_empty() and it.data.container != &"carafe"


## Items standing on this table.
func items_on() -> Array[HoldableItem]:
	var out: Array[HoldableItem] = []
	for spot in get_spots():
		if not spot.is_free():
			out.append(spot.item)
	return out


# --- Wiping ---------------------------------------------------------------------

## Crumbs and rings after guests: new guests only sit at a wiped table.
var needs_wipe := false
var _mess: Decal


## Hold E for this long to wipe it (Interactor hold actions).
func hold_seconds(player: Node) -> float:
	var hands := _hands(player)
	if needs_wipe and hands and not hands.is_holding() and not (_service() and _service().table_needs_waiter(table_number)):
		return 2.4
	return 0.0


func set_needs_wipe(value: bool) -> void:
	needs_wipe = value
	if value and _mess == null:
		_mess = Decal.new()
		_mess.texture_albedo = HoldAction.crumbs_texture()
		var half := Vector2(0.3, 0.3)
		for c in get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var s := ((c as CollisionShape3D).shape as BoxShape3D).size
				half = Vector2(s.x, s.z) * 0.5
		_mess.size = Vector3(half.x * 1.6, 0.12, half.y * 1.6)
		_mess.position = Vector3(0, 0.04, 0)
		_mess.rotation.y = randf() * TAU
		_mess.cull_mask = 1
		add_child(_mess)
	elif not value and _mess:
		var tw := _mess.create_tween()
		tw.tween_property(_mess, "modulate:a", 0.0, 0.3)
		tw.tween_callback(_mess.queue_free)
		_mess = null
