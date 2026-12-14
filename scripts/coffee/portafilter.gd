class_name Portafilter
extends HoldableItem
## The espresso machine's portafilter: steel basket, two spouts, black handle.
## Life of a shot:
##   empty -> ground (grinder: single or double dose, a loose mound of coffee)
##           (the grinder levels the bed itself, so it is "tamped" at once)
##         -> locked into a group head, shot pulled -> used (a spent puck)
##         -> knocked out in the knock box -> empty again
## Built in code. Origin = bottom of the spouts (it rests on them); the handle
## points along local -Z, so when locked in a head it sticks out to the barista.

## Where the basket's rim is above the origin (the group head seals here).
const RIM := 0.054
const BASKET_R := 0.036

var dose := 0          # doses of ground coffee in the basket (0, 1, 2)
var tamped := false
var used := false      # spent puck after a shot

var _bed: MeshInstance3D
var _bed_mat := StandardMaterial3D.new()


func _init() -> void:
	item_name = "Portafilter"
	hold_offset = Vector3(0.0, 0.0, 0.03)


func _ready() -> void:
	_build()
	super()
	_refresh_bed()


func _build() -> void:
	if get_node_or_null(^"Mesh"):
		return
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.78, 0.78, 0.8)
	steel.metallic = 1.0
	steel.roughness = 0.22
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.04, 0.04, 0.045)
	black.roughness = 0.45
	# Basket / brew group ring.
	var basket := CylinderMesh.new()
	basket.top_radius = BASKET_R + 0.006
	basket.bottom_radius = BASKET_R - 0.004
	basket.height = 0.028
	basket.radial_segments = 32
	basket.material = steel
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = basket
	mesh.position.y = RIM - 0.014
	add_child(mesh)
	# Lugs that lock into the group head.
	for side in [-1.0, 1.0]:
		var lug := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.016, 0.006, 0.012)
		b.material = steel
		lug.mesh = b
		lug.position = Vector3(side * (BASKET_R + 0.01), RIM - 0.004, 0.0)
		add_child(lug)
	# Twin spouts.
	for side in [-1.0, 1.0]:
		var sp := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.006
		c.bottom_radius = 0.004
		c.height = 0.026
		c.material = steel
		sp.mesh = c
		sp.position = Vector3(side * 0.011, 0.013, 0.0)
		add_child(sp)
	var neck := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.03, 0.012, 0.02)
	nb.material = steel
	neck.mesh = nb
	neck.position = Vector3(0, 0.026, 0)
	add_child(neck)
	# Handle: steel shank then a black grip, angled slightly down.
	var handle := Node3D.new()
	handle.name = "Handle"
	handle.position = Vector3(0, RIM - 0.016, -BASKET_R)
	handle.rotation.x = deg_to_rad(10)
	add_child(handle)
	var shank := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.008
	sc.bottom_radius = 0.008
	sc.height = 0.04
	sc.material = steel
	shank.mesh = sc
	shank.rotation.x = PI / 2
	shank.position.z = -0.02
	handle.add_child(shank)
	var grip := MeshInstance3D.new()
	var gc := CylinderMesh.new()
	gc.top_radius = 0.012
	gc.bottom_radius = 0.0145
	gc.height = 0.105
	gc.material = black
	grip.mesh = gc
	grip.rotation.x = PI / 2
	grip.position.z = -0.092
	handle.add_child(grip)
	# Coffee bed inside the basket.
	_bed = MeshInstance3D.new()
	_bed.name = "CoffeeBed"
	_bed_mat.roughness = 1.0
	add_child(_bed)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(0.09, 0.06, 0.2)
	cs.shape = box
	cs.position = Vector3(0, 0.03, -0.06)
	add_child(cs)


func place_sound() -> StringName:
	return &"metal_click"


func tray_friendly() -> bool:
	return false


func is_portafilter() -> bool:
	return true


func is_empty_basket() -> bool:
	return dose == 0 and not used


func ready_to_brew() -> bool:
	return dose > 0 and not used


func fill(doses: int) -> void:
	dose = doses
	tamped = false
	used = false
	_after_change()


func tamp() -> void:
	tamped = true
	_after_change()


func spend() -> void:
	used = true
	_after_change()


func knock_out() -> void:
	dose = 0
	tamped = false
	used = false
	_after_change()


func display_name() -> String:
	if used:
		return "Portafilter (used puck)"
	if dose == 0:
		return "Portafilter (empty)"
	return "Portafilter (%s)" % ("double dose" if dose >= 2 else "single dose")


func _after_change() -> void:
	_refresh_bed()
	state_changed.emit()
	if is_inside_tree():
		get_tree().call_group(&"hud", &"refresh_hands")


## Draws the coffee: a loose mound after grinding, a flat bed once tamped,
## a dark, wet-looking puck after the shot.
func _refresh_bed() -> void:
	if _bed == null:
		return
	if dose == 0 and not used:
		_bed.visible = false
		return
	_bed.visible = true
	if used:
		_bed_mat.albedo_color = Color(0.11, 0.065, 0.04)
		_bed_mat.roughness = 0.6
		var puck := CylinderMesh.new()
		puck.top_radius = BASKET_R - 0.001
		puck.bottom_radius = BASKET_R - 0.003
		puck.height = 0.012
		puck.radial_segments = 24
		puck.material = _bed_mat
		_bed.mesh = puck
		_bed.scale = Vector3.ONE
		_bed.position.y = RIM - 0.012
	elif tamped:
		_bed_mat.albedo_color = Color(0.24, 0.15, 0.09)
		_bed_mat.roughness = 0.85
		var bed := CylinderMesh.new()
		bed.top_radius = BASKET_R
		bed.bottom_radius = BASKET_R - 0.003
		bed.height = 0.008 + 0.004 * dose
		bed.radial_segments = 24
		bed.material = _bed_mat
		_bed.mesh = bed
		_bed.scale = Vector3.ONE
		_bed.position.y = RIM - 0.006 - bed.height * 0.5
	else:
		_bed_mat.albedo_color = Color(0.3, 0.19, 0.11)
		_bed_mat.roughness = 1.0
		var mound := SphereMesh.new()
		mound.radius = BASKET_R
		mound.height = BASKET_R * 2.0
		mound.radial_segments = 20
		mound.rings = 10
		mound.material = _bed_mat
		_bed.mesh = mound
		_bed.scale = Vector3(1.0, 0.22 + 0.12 * dose, 1.0)
		_bed.position.y = RIM - 0.004


## Grinding animation: the mound grows from nothing over `seconds`.
func grow_mound(doses: int, seconds: float) -> void:
	dose = doses
	tamped = false
	used = false
	_refresh_bed()
	if _bed == null:
		return
	var target := _bed.scale
	_bed.scale = Vector3(0.3, 0.02, 0.3)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bed, "scale", target, seconds)
