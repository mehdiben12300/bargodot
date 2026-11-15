@tool
class_name PlacementSpot
extends Marker3D
## A spot where one item can stand (on the counter, a table, a tray...).
## Put several under a PlacementSurface. Its origin is where the item's base goes.

## Optional item spawned here when the game starts (e.g. glasses for testing).
@export var initial_item: PackedScene

var item: HoldableItem


func _ready() -> void:
	gizmo_extents = 0.06
	if Engine.is_editor_hint() or initial_item == null:
		return
	var it := initial_item.instantiate() as HoldableItem
	if it:
		add_child(it)
		it.spot = self
		item = it


func is_free() -> bool:
	return item == null or not is_instance_valid(item) or item.spot != self
