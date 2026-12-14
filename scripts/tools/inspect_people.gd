extends SceneTree
func _initialize() -> void:
	for p in ["res://assets/models/characters/guest/UAL1_Standard.glb", "res://assets/models/characters/people/Superhero_Male_FullBody.gltf", "res://assets/models/characters/people/Superhero_Female_FullBody.gltf", "res://assets/models/characters/people/hair/Hair_Long.gltf"]:
		var n := (load(p) as PackedScene).instantiate()
		print("== ", p)
		_dump(n, 0)
		for sk: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
			var names := PackedStringArray()
			for i in sk.get_bone_count():
				names.append(sk.get_bone_name(i))
			print("bones ", sk.get_bone_count(), ": ", ", ".join(names.slice(0, 70)))
			var head := sk.find_bone("head")
			if head == -1: head = sk.find_bone("Head")
			if head != -1: print("head rest y ", sk.get_bone_global_rest(head).origin.y * (sk.get_parent() as Node3D).scale.y if sk.get_parent() is Node3D else 0.0, "  raw ", sk.get_bone_global_rest(head).origin)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			print("mesh ", mi.name, " surfaces ", mi.mesh.get_surface_count(), " aabb ", mi.get_aabb(), " skin binds ", mi.skin.get_bind_count() if mi.skin else 0, " first bind ", mi.skin.get_bind_name(0) if mi.skin else "")
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				print("   mat ", s, " ", m.resource_name if m else "none", " ", (m as BaseMaterial3D).albedo_texture.resource_path if m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture else "")
		n.free()
	quit()
func _dump(n: Node, d: int) -> void:
	if d > 4: return
	print("  ".repeat(d), n.name, " (", n.get_class(), ")", " scale ", (n as Node3D).scale if n is Node3D else "")
	for c in n.get_children():
		_dump(c, d + 1)
