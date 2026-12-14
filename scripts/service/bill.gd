class_name Bill
extends HoldableItem
## A printed bill in its folder. Its ItemData carries the table and amount
## (properties.table / properties.amount). Put it on the right table; once the
## guests are ready, E on it collects the payment (and the tip).


func table() -> int:
	return int(data.properties.get("table", 0)) if data else 0


func amount() -> float:
	return float(data.properties.get("amount", 0.0)) if data else 0.0


func display_name() -> String:
	return "Bill for table %d (€%.2f)" % [table(), amount()] if table() > 0 else "Bill"


func _service() -> Node:
	return get_node_or_null(^"/root/Service")


func _ready_to_pay() -> bool:
	var s := _service()
	return s != null and not held and s.bill_ready(self)


func get_prompt(player: Node) -> String:
	if _ready_to_pay():
		return "Collect payment from table %d (€%.2f)" % [table(), amount()]
	return super(player)


func is_focusable(player: Node) -> bool:
	return _ready_to_pay() or super(player)


func _interact(player: Node) -> void:
	if _ready_to_pay():
		_service().collect_payment(self)
		return
	super(player)
