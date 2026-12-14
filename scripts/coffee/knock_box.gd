class_name KnockBox
extends Station
## The knock box next to the grinder: bang the portafilter on its rubber bar to
## drop the spent puck. Hold a used portafilter and press E.

var pucks := 0


func _ready() -> void:
	_build()
	super()
	prompt_text = "Knock box"
	highlight_target = NodePath(".")


func _build() -> void:
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.06, 0.06, 0.065)
	black.roughness = 0.55
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.12, 0.12, 0.12)
	rubber.roughness = 0.95
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.15, 0.11, 0.17)
	bm.material = black
	box.mesh = bm
	box.position.y = 0.055
	add_child(box)
	var inner := MeshInstance3D.new()
	var im := BoxMesh.new()
	im.size = Vector3(0.13, 0.002, 0.15)
	var grounds := StandardMaterial3D.new()
	grounds.albedo_color = Color(0.13, 0.08, 0.05)
	grounds.roughness = 1.0
	im.material = grounds
	inner.mesh = im
	inner.position.y = 0.1105
	add_child(inner)
	var bar := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.011
	cm.bottom_radius = 0.011
	cm.height = 0.15
	cm.material = rubber
	bar.mesh = cm
	bar.rotation.z = PI / 2
	bar.position.y = 0.118
	add_child(bar)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.16, 0.14, 0.18)
	cs.shape = shape
	cs.position.y = 0.07
	add_child(cs)


func get_prompt(player: Node) -> String:
	var pf := _held(player, _is_portafilter) as Portafilter
	if pf == null:
		return "Knock box - hold a used portafilter"
	if pf.used or pf.dose > 0:
		return "Knock out the %s" % ("spent puck" if pf.used else "coffee")
	return "The portafilter is already empty"


func can_interact(player: Node) -> bool:
	var pf := _held(player, _is_portafilter) as Portafilter
	return super(player) and pf != null and (pf.used or pf.dose > 0)


func _interact(player: Node) -> void:
	var pf := _held(player, _is_portafilter) as Portafilter
	if pf == null:
		return
	var hand := pf.get_parent() as Node3D
	# Two firm knocks on the bar.
	for i in 2:
		var tw := pf.create_tween()
		tw.tween_property(pf, "position:y", pf.position.y - 0.05, 0.07).set_ease(Tween.EASE_IN)
		tw.tween_property(pf, "position:y", pf.position.y, 0.12).set_ease(Tween.EASE_OUT)
		Snd.play(&"knock", global_position + Vector3(0, 0.12, 0))
		await get_tree().create_timer(0.24).timeout
		if not is_instance_valid(pf) or pf.get_parent() != hand:
			return
	pf.knock_out()
	pucks += 1
	_say("Puck knocked out - the portafilter is ready for fresh coffee")


func _is_portafilter(it: HoldableItem) -> bool:
	return it is Portafilter
