class_name GuestLook
extends RefCounted
## Turns the animation mannequin into a person: the Quaternius Universal Base
## Characters (CC0, same 65-bone skeleton as the Universal Animation Library, so
## every clip works) with a face, eyes, eyebrows and a hairstyle, dressed in
## clothes painted over the body by a shader.
##
## The free pack has the bodies in underwear only, so the clothes are generated:
## every vertex of the body gets a mask from its rest-pose (T-pose) position -
## shirt (torso + sleeves), trousers, shoes - baked once per body into the vertex
## colours. guest_clothes.gdshader paints the cloth colours over the skin there,
## flattens the muscles under the fabric and adds a weave.
##
## GuestLook.apply(model, rng) replaces the mannequin's mesh in `model` (an
## instance of UAL1_Standard.glb); returns false if the people assets are missing.

const DIR := "res://assets/models/characters/people/"
const BODIES := {
	&"male": {"scene": DIR + "Superhero_Male_FullBody.gltf", "skins": [DIR + "T_Superhero_Male_Ligh.png", DIR + "T_Superhero_Male_Dark.png"],
		"hair": ["Hair_SimpleParted", "Hair_Buzzed", "Hair_SimpleParted", "Hair_Long", "Hair_Buzzed"], "beard": 0.35},
	&"female": {"scene": DIR + "Superhero_Female_FullBody.gltf", "skins": [DIR + "T_Superhero_Female_Light_BaseColor.png", DIR + "T_Superhero_Female_Dark_BaseColor.png"],
		"hair": ["Hair_Long", "Hair_Buns", "Hair_Long", "Hair_BuzzedFemale"], "beard": 0.0},
}
const SHADER := preload("res://resources/shaders/guest_clothes.gdshader")

const SHIRTS := [Color(0.92, 0.92, 0.9), Color(0.16, 0.22, 0.4), Color(0.55, 0.12, 0.14), Color(0.22, 0.38, 0.28),
	Color(0.1, 0.1, 0.11), Color(0.62, 0.55, 0.42), Color(0.45, 0.32, 0.55), Color(0.78, 0.5, 0.22), Color(0.55, 0.68, 0.82),
	Color(0.85, 0.75, 0.55), Color(0.35, 0.35, 0.38), Color(0.7, 0.3, 0.4)]
const TROUSERS := [Color(0.16, 0.22, 0.36), Color(0.2, 0.28, 0.45), Color(0.08, 0.08, 0.09), Color(0.42, 0.36, 0.27),
	Color(0.3, 0.3, 0.32), Color(0.55, 0.5, 0.4), Color(0.22, 0.2, 0.18)]
const SHOES := [Color(0.06, 0.05, 0.05), Color(0.3, 0.18, 0.1), Color(0.88, 0.88, 0.86), Color(0.18, 0.18, 0.2)]
## Black, dark brown, brown, chestnut, auburn, blonde, light brown, grey (rarer).
const HAIR_TINT := [Color(0.07, 0.06, 0.06), Color(0.2, 0.12, 0.07), Color(0.36, 0.22, 0.12), Color(0.45, 0.25, 0.12),
	Color(0.55, 0.2, 0.08), Color(0.85, 0.68, 0.4), Color(0.55, 0.4, 0.26), Color(0.07, 0.06, 0.06), Color(0.2, 0.12, 0.07),
	Color(0.7, 0.68, 0.66)]

## Baked (masked) body meshes, one per body kind.
static var _meshes: Dictionary = {}
static var _scenes: Dictionary = {}


const FEMALE_NAMES := ["Anna", "Sofia", "Emma", "Lea", "Ines", "Mia", "Nora", "Giulia", "Mrs. Okafor", "Frau Lenz", "Rosa",
	"Inspector Moreau", "@coffee.with.zoe", "@latteluna"]
const MALE_NAMES := ["Marco", "Luca", "Karim", "Tom", "Yusuf", "Paul", "Sami", "Mr. Weber", "Old Henri", "Dimitri",
	"Professor Amin", "Inspector Brandt", "Inspector Kowalski", "@marco_eats"]


## Body to match the name ("" = random).
static func body_for(guest_name: String) -> StringName:
	if guest_name in FEMALE_NAMES:
		return &"female"
	if guest_name in MALE_NAMES:
		return &"male"
	return &""


static func available() -> bool:
	return ResourceLoader.exists(BODIES[&"male"].scene) and ResourceLoader.exists(BODIES[&"female"].scene)


static func apply(model: Node3D, rng: RandomNumberGenerator, body_kind: StringName = &"") -> bool:
	if not available():
		return false
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	if body_kind == &"":
		body_kind = &"male" if rng.randf() < 0.5 else &"female"
	var b: Dictionary = BODIES[body_kind]
	for mi: MeshInstance3D in skel.find_children("*", "MeshInstance3D", false, false):
		mi.visible = false  # the mannequin
	# Body, eyes and eyebrows from the character file, re-parented onto the
	# mannequin's animated skeleton (same bone names).
	var src := _scene(b.scene).instantiate()
	var sleeves := rng.randf() < 0.55  # long sleeves
	# The hair textures are grey, made to be tinted (eyebrows too).
	var tint: Color = HAIR_TINT[rng.randi() % HAIR_TINT.size()]
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var copy := MeshInstance3D.new()
		copy.name = mi.name
		copy.skin = mi.skin
		copy.mesh = mi.mesh
		var mat := mi.get_active_material(0)
		if mi.name.begins_with("Super"):
			copy.mesh = _body_mesh(body_kind, mi.mesh)
			copy.material_override = _clothes(mat as BaseMaterial3D, b, rng, sleeves)
		elif mi.name == "Eyebrows" and mat is BaseMaterial3D:
			var m := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			m.albedo_color = tint * 0.8
			copy.material_override = m
		elif mat:
			copy.material_override = mat
		skel.add_child(copy)
		copy.skeleton = copy.get_path_to(skel)
	src.free()
	# Hairstyle (+ a beard for some men), tinted.
	var styles: Array = b.hair
	var parts: Array[String] = [styles[rng.randi() % styles.size()]]
	if rng.randf() < float(b.beard):
		parts.append("Hair_Beard")
	for part in parts:
		_add_hair(skel, part, tint)
	return true


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


static func _add_hair(skel: Skeleton3D, part: String, tint: Color) -> void:
	var path := DIR + "hair/" + part + ".gltf"
	if not ResourceLoader.exists(path):
		return
	var src := _scene(path).instantiate()
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var copy := MeshInstance3D.new()
		copy.name = part
		copy.skin = mi.skin
		copy.mesh = mi.mesh
		var base := mi.get_active_material(0) as BaseMaterial3D
		if base:
			var m := base.duplicate() as BaseMaterial3D
			m.albedo_color = tint
			copy.material_override = m
		skel.add_child(copy)
		copy.skeleton = copy.get_path_to(skel)
	src.free()


## The body's material swapped for the clothes shader, with this guest's outfit.
static func _clothes(base: BaseMaterial3D, b: Dictionary, rng: RandomNumberGenerator, long_sleeves: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var skins: Array = b.skins
	var skin_path: String = skins[rng.randi() % skins.size()]
	m.set_shader_parameter(&"skin_tex", load(skin_path) if ResourceLoader.exists(skin_path) else (base.albedo_texture if base else null))
	if base:
		m.set_shader_parameter(&"normal_tex", base.normal_texture)
		m.set_shader_parameter(&"rough_tex", base.roughness_texture)
	m.set_shader_parameter(&"skin_tint", Color(1, 1, 1).lerp(Color(0.86, 0.74, 0.66), rng.randf() * 0.6))
	m.set_shader_parameter(&"shirt", SHIRTS[rng.randi() % SHIRTS.size()])
	m.set_shader_parameter(&"trousers", TROUSERS[rng.randi() % TROUSERS.size()])
	m.set_shader_parameter(&"shoes", SHOES[rng.randi() % SHOES.size()])
	m.set_shader_parameter(&"long_sleeves", long_sleeves)
	m.set_shader_parameter(&"pattern", rng.randi_range(0, 3) if rng.randf() < 0.35 else 0)
	return m


## The body mesh with the clothing masks in its vertex colours:
##   r = shirt torso, g = trousers, b = shoes, a = sleeve (0 at the shoulder,
##   1 at the wrist: the shader cuts short sleeves at 0.35).
static func _body_mesh(kind: StringName, mesh: Mesh) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var aabb := mesh.get_aabb()
	var h := aabb.size.y
	var y0 := aabb.position.y
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var y := (v.y - y0) / h        # 0 = soles, 1 = top of the head (T-pose)
		var ax := absf(v.x)
		var c := Color(0, 0, 0, 0)
		var on_arm := ax > 0.17 and y > 0.74
		# Neckline: just under the neck in the middle, rising over the shoulders
		# (trapezius) so no skin shows between the collar and the sleeves.
		var front := smoothstep(0.0, 0.06, v.z)
		var neck := 0.805 + 0.06 * smoothstep(0.055, 0.12, ax) - 0.025 * front * (1.0 - smoothstep(0.0, 0.09, ax))
		# Each channel is a distance to its edge (0.5 = on the edge), so the
		# shader can cut a clean line between the vertices.
		c.b = clampf(0.5 + (0.075 - y) * 10.0, 0.0, 1.0)                   # shoes (to the ankle)
		if not on_arm:
			c.g = clampf(0.5 + (0.565 - y) * 10.0, 0.0, 1.0)               # trousers (to the waist)
			c.r = clampf(0.5 + (neck - y) * 10.0, 0.0, 1.0)                # shirt
		else:
			# Along the arm: 0 at the shoulder (x 0.17) to 1 at the wrist (~0.4 of the span).
			var span := aabb.size.x * 0.5
			c.a = clampf((ax - 0.17) / (span * 0.78 - 0.17), 0.0, 1.0)
			c.r = 1.0
		colors[i] = c
	arrays[Mesh.ARRAY_COLOR] = colors
	for ch in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		arrays[ch] = null  # unused extra channels (the female body has two)
	var out := ArrayMesh.new()
	var flags := 0
	var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
	if weights is PackedFloat32Array and (weights as PackedFloat32Array).size() == verts.size() * 8:
		flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	if flags != 0:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	else:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[kind] = out
	return out
