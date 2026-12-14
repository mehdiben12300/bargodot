class_name MilkPitcher
extends HoldableItem
## Stainless steel milk jug. Fill it with cold milk at the fridge, steam it at
## the espresso machine's steam wand, then pour it into the cup (pitcher in one
## hand, cup in the other, F). Unsteamed milk makes a sad, cold cappuccino.

const CAPACITY := 600

var steamed := false


func _init() -> void:
	item_name = "Milk pitcher"


func _ready() -> void:
	if data == null:
		data = ItemData.new()
		data.name = "Milk pitcher"
		data.container = &"pitcher"
		data.capacity_ml = CAPACITY
		data.stackable = false
	_build()
	super()


func _build() -> void:
	if get_node_or_null(^"Mesh"):
		return
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.8, 0.8, 0.82)
	steel.metallic = 1.0
	steel.roughness = 0.18
	var body := CylinderMesh.new()
	body.top_radius = 0.036
	body.bottom_radius = 0.046
	body.height = 0.115
	body.radial_segments = 32
	body.cap_top = false
	body.material = steel
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = body
	mesh.position.y = body.height * 0.5
	add_child(mesh)
	# Spout lip and handle.
	var lip := MeshInstance3D.new()
	var lb := PrismMesh.new()
	lb.size = Vector3(0.03, 0.02, 0.018)
	lb.material = steel
	lip.mesh = lb
	lip.position = Vector3(0, 0.108, -0.04)
	lip.rotation.x = PI
	add_child(lip)
	var handle := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.022
	t.outer_radius = 0.03
	t.material = steel
	handle.mesh = t
	handle.position = Vector3(0, 0.065, 0.048)
	handle.rotation = Vector3(0, 0, PI / 2)
	handle.scale = Vector3(1.0, 1.0, 0.6)
	add_child(handle)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var shape := CylinderShape3D.new()
	shape.radius = 0.05
	shape.height = 0.12
	cs.shape = shape
	cs.position.y = 0.06
	add_child(cs)


func place_sound() -> StringName:
	return &"metal_click"


func tray_friendly() -> bool:
	return false


func milk_servings() -> int:
	return contents.get(&"milk", 0)


func add_milk(servings_count: int) -> bool:
	if not add_ingredient(&"milk", servings_count):
		return false
	steamed = false  # fresh cold milk mixed in
	return true


## Takes one serving of milk out (poured into a cup).
func take_serving() -> bool:
	var n := milk_servings()
	if n <= 0:
		return false
	if n == 1:
		contents.erase(&"milk")
	else:
		contents[&"milk"] = n - 1
	if contents.is_empty():
		steamed = false
	_changed()
	return true


func display_name() -> String:
	var n := milk_servings()
	if n == 0:
		return "Milk pitcher (empty)"
	return "Milk pitcher (%d ml, %s)" % [n * 125, "steamed" if steamed else "cold"]
