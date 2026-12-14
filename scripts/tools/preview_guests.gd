extends SceneTree
## Renders a line-up of guests (GuestLook) to user://guest_preview.png.
##   Godot_v4.7.2-stable_win64_console.exe --path . -s res://scripts/tools/preview_guests.gd  (not headless)

const NAMES := ["Anna", "Marco", "Giulia", "Karim", "Mia", "Old Henri", "Nora", "Tom"]


func _initialize() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.3, 0.28)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.5, 0.45)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(20, 20)
	root.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.position = Vector3(0, 1.35, 6.2)
	cam.look_at(Vector3(0, 1.0, 0))
	var sitting := get_root().get_node_or_null("/root/Service")
	for i in NAMES.size():
		var g := Guest.new()
		g.guest_name = NAMES[i]
		g.phase = Guest.Phase.SEATED
		root.add_child(g)
		g.position = Vector3(-3.15 + i * 0.9, 0, 0)
		g.rotation.y = 0.0
		g._play(&"Idle" if i % 2 == 0 else &"Idle_Talking")
	for _i in 90:
		await process_frame
	var img := get_root().get_texture().get_image()
	img.save_png("user://guest_preview.png")
	print("saved ", ProjectSettings.globalize_path("user://guest_preview.png"))
	quit()
