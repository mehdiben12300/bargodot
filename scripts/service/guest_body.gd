class_name GuestBody
extends Interactable
## The clickable body of a Guest. Looking at a guest does what their table does
## for the people sitting at it: take the order, take the payment...
## (Putting drinks down still happens on the table itself.) When there is
## nothing to do for them, E has a little chat.

var guest: Guest


func _ready() -> void:
	super()
	outline_on_focus = true
	highlight_target = NodePath("..")
	cooldown = 0.4


func _table() -> GuestTable:
	for t in get_tree().get_nodes_in_group(&"guest_tables"):
		if (t as GuestTable).table_number == guest.table:
			return t
	return null


func _service() -> Node:
	return get_node_or_null(^"/root/Service")


func is_focusable(_player: Node) -> bool:
	return enabled and guest != null and guest.is_seated()


func get_prompt(player: Node) -> String:
	var t := _table()
	var s := _service()
	if t == null or s == null:
		return ""
	var p: String = s.guest_prompt(guest.table, player)
	if p != "":
		return p
	var wants: String = s.guest_waiting_for(guest.table, guest)
	var hands := _hands(player)
	var it := t.item_for(hands, guest) if hands else null
	if it:
		return "Serve %s: %s" % [guest.display_name(), it.display_name().to_lower()]
	if _tray(player) and wants != "":
		return "%s ordered %s - not on your tray" % [guest.display_name(), wants]
	var about: String = ("waiting for %s" % wants) if wants != "" \
			else String(s.table_mood_text(guest.table)).trim_prefix("Guest, ")
	if _can_chat(player):
		return "Chat with %s  (%s, table %d)" % [guest.display_name(), about, guest.table]
	return "%s - %s (table %d)" % [guest.display_name(), about, guest.table]


func can_interact(player: Node) -> bool:
	var s := _service()
	if not super(player) or s == null:
		return false
	if s.guest_prompt(guest.table, player) != "":
		return true
	var t := _table()
	var hands := _hands(player)
	if t != null and hands != null and t.item_for(hands, guest) != null:
		return true
	return _can_chat(player)


func _interact(player: Node) -> void:
	var s := _service()
	if s == null:
		return
	if s.guest_prompt(guest.table, player) != "":
		s.guest_action(guest.table, player)
		return
	var t := _table()
	var hands := _hands(player)
	if t and hands and t.item_for(hands, guest):
		var why := t.serve_guest(player, guest)
		if why != "":
			get_tree().call_group(&"hud", &"show_message", why)
		return
	if _can_chat(player):
		_chat()


## Chatting is what E does when there's nothing to serve or take: no tray with
## drinks in hand.
func _can_chat(player: Node) -> bool:
	var s := _service()
	if s == null or not s.can_chat(guest.table, guest):
		return false
	var hands := _hands(player)
	return hands == null or not hands.is_holding()


func _chat() -> void:
	var opener: String = GuestTypes.any(GuestTypes.WAITER_OPENERS, RandomNumberGenerator.new())
	get_tree().call_group(&"hud", &"show_message", "You: \"%s\"" % opener, 1.6)
	guest.face_player()
	await get_tree().create_timer(0.9).timeout
	if not is_instance_valid(guest):
		return
	var result: String = _service().chat_with(guest.table, guest)
	if result != "":
		get_tree().call_group(&"hud", &"show_message", result, 2.5)


## The tray in hand, if the next thing E puts down is that tray.
func _tray(player: Node) -> Tray:
	var hands: Hands = (player as Player).hands if player is Player else null
	if hands == null:
		return null
	var tray := hands.held_tray()
	return tray if tray and hands.next_to_place() == tray else null


func _hands(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null
