class_name RecipeBook
extends Interactable
## The leather recipe book lying on the counter. E opens it (as does B anywhere).


func _ready() -> void:
	_build()
	super()
	prompt_text = "Read the recipe book  (or B)"
	highlight_target = NodePath(".")


func _build() -> void:
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.3, 0.12, 0.07)
	leather.roughness = 0.55
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(0.94, 0.9, 0.8)
	paper.roughness = 0.9
	for spec in [[Vector3(0.17, 0.006, 0.24), 0.003, leather], [Vector3(0.16, 0.022, 0.23), 0.017, paper], [Vector3(0.17, 0.006, 0.24), 0.031, leather]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		bm.material = spec[2]
		mi.mesh = bm
		mi.position.y = spec[1]
		add_child(mi)
	var title := Label3D.new()
	title.text = "RECIPES"
	title.font_size = 40
	title.pixel_size = 0.0009
	title.modulate = Color(0.92, 0.78, 0.45)
	title.outline_size = 0
	title.rotation_degrees = Vector3(-90, 0, 0)
	title.position.y = 0.0345
	add_child(title)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.18, 0.05, 0.25)
	cs.shape = shape
	cs.position.y = 0.02
	add_child(cs)


func _interact(player: Node) -> void:
	var open := func() -> void: get_tree().call_group(&"recipe_book_ui", &"open")
	if player is Player:
		# Look down at the book first, then it opens.
		(player as Player).focus_on(global_position + Vector3.UP * 0.03, open)
	else:
		open.call()
