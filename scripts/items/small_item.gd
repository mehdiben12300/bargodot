class_name SmallItem
extends HoldableItem
## Small, light things the waiter keeps in the bag: the order pad and the pen.
## Meshes are built in code (no model needed).

@export_enum("Pad", "Pen", "Card terminal", "Cloth") var kind := 0


func _ready() -> void:
	_build()
	super()


func _build() -> void:
	if get_node_or_null(^"Mesh"):
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if kind == 2:
		var black := StandardMaterial3D.new()
		black.albedo_color = Color(0.08, 0.08, 0.09)
		black.roughness = 0.4
		var bm := BoxMesh.new()
		bm.size = Vector3(0.075, 0.02, 0.15)
		bm.material = black
		mesh.mesh = bm
		mesh.position.y = 0.01
		var screen := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, 0.002, 0.05)
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(0.2, 0.45, 0.6)
		glow.emission_enabled = true
		glow.emission = Color(0.15, 0.35, 0.5)
		sm.material = glow
		screen.mesh = sm
		screen.position = Vector3(0, 0.021, -0.04)
		add_child(screen)
		box.size = Vector3(0.08, 0.03, 0.16)
	elif kind == 3:
		var towel := StandardMaterial3D.new()
		towel.albedo_color = Color(0.85, 0.85, 0.8)
		towel.roughness = 1.0
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.012, 0.1)
		bm.material = towel
		mesh.mesh = bm
		mesh.position.y = 0.006
		box.size = Vector3(0.15, 0.02, 0.11)
	elif kind == 0:
		var paper := StandardMaterial3D.new()
		paper.albedo_color = Color(0.97, 0.96, 0.9)
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 0.008, 0.12)
		bm.material = paper
		mesh.mesh = bm
		mesh.position.y = 0.004
		box.size = Vector3(0.1, 0.02, 0.13)
	else:
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color(0.1, 0.2, 0.55)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.004
		cm.bottom_radius = 0.004
		cm.height = 0.14
		cm.material = ink
		mesh.mesh = cm
		mesh.rotation.z = PI / 2
		mesh.position.y = 0.004
		box.size = Vector3(0.15, 0.02, 0.03)
	add_child(mesh)
	cs.shape = box
	cs.position.y = 0.01
	add_child(cs)
