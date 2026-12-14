extends SceneTree
## Screenshot of real guests at a table in the bar: user://guest_in_bar.png
##   Godot_v4.7.2-stable_win64_console.exe --path . -s res://scripts/tools/preview_in_bar.gd  (not headless)

func _initialize() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	get_root().add_child(main)
	var service := get_root().get_node("Service")
	service.enabled = false
	for _i in 60:
		await physics_frame
	service.start_event(&"birthday")
	var t: Dictionary = {}
	for k in service.tables:
		if service.tables[k].get("kind") == &"birthday":
			t = service.tables[k]
	var waited := 0.0
	while t.get("state", 0) != service.State.SEATED and waited < 40.0:
		await create_timer(0.5).timeout
		waited += 0.5
	await create_timer(1.5).timeout
	var gt: Node3D = service._table_node(t.number)
	var cam := Camera3D.new()
	cam.fov = 55
	get_root().add_child(cam)
	var centre := gt.global_position + Vector3(0, 0.9, 0)
	var g0: Node3D = t.guest_nodes[0]
	var away := (centre - g0.global_position)
	away.y = 0
	cam.global_position = centre + away.normalized() * 2.0 + Vector3(0, 0.55, 0)
	cam.look_at(centre)
	cam.make_current()
	for _i in 30:
		await process_frame
	get_root().get_texture().get_image().save_png("user://guest_in_bar.png")
	print("saved table %d after %.1fs" % [t.number, waited])
	quit()
