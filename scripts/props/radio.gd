class_name BarRadio
extends Interactable
## A small radio on the back bar: E plays the next song; looking at it shows
## what's playing. (Volume: Settings in the pause menu.)


func _ready() -> void:
	_build()
	super()
	highlight_target = NodePath(".")


func _build() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.32, 0.18, 0.1)
	wood.roughness = 0.5
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.75, 0.66, 0.5)
	cloth.roughness = 1.0
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.8, 0.62, 0.3)
	brass.metallic = 1.0
	brass.roughness = 0.3
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.15, 0.1)
	bm.material = wood
	body.mesh = bm
	body.position.y = 0.075
	add_child(body)
	var grille := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.14, 0.1, 0.004)
	gm.material = cloth
	grille.mesh = gm
	grille.position = Vector3(-0.04, 0.075, -0.051)
	add_child(grille)
	for x in [0.075, 0.105]:
		var knob := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.012
		cm.bottom_radius = 0.012
		cm.height = 0.012
		cm.material = brass
		knob.mesh = cm
		knob.rotation.x = PI / 2
		knob.position = Vector3(x, 0.075, -0.055)
		add_child(knob)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.27, 0.16, 0.12)
	cs.shape = shape
	cs.position.y = 0.08
	add_child(cs)


func _music() -> Node:
	return get_node_or_null(^"/root/Music")


func get_prompt(_player: Node) -> String:
	var m := _music()
	if m == null:
		return "Radio"
	return "Radio - next song  (now: %s)" % m.title() if m.on else "Radio - turn on"


func _interact(_player: Node) -> void:
	var m := _music()
	if m == null:
		return
	Snd.play(&"click", global_position)
	if not m.on:
		m.toggle()
	else:
		m.next()
	get_tree().call_group(&"hud", &"show_message", "Playing: %s" % m.title())
