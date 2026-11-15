extends SceneTree
## Generates one material per map material into res://resources/materials/map/.
##
## Why: the bar model was authored in 3ds Max with Corona materials. The FBX/OBJ/3DS
## exports lost all of them (every material came in plain grey, with no texture
## links), although the texture files and mesh UVs are present. This script rebuilds
## the materials by hand, matching material names to the textures in
## assets/map/Textures/Maps and choosing PBR values for the rest.
##
## bar_level.gd applies them over the imported meshes at load time, so the original
## map files are never modified. After generation you can tweak any .tres in the
## Inspector; re-running this script OVERWRITES those tweaks.
##
##   Godot_v4.7.2-stable_win64_console.exe --headless --path <project> -s res://scripts/tools/build_map_materials.gd

const MAP_PATH := "res://assets/map/FBX/FBX.fbx"
const TEX := "res://assets/map/Textures/Maps/"
const OUT := "res://resources/materials/map/"
const LEVEL_SCRIPT := preload("res://scripts/level/bar_level.gd")
const FOLIAGE := preload("res://resources/shaders/foliage.gdshader")

# --- Reusable looks --------------------------------------------------------------
# Keys: c=albedo color, t=albedo texture, n=normal texture, r=roughness, m=metallic,
# a=alpha (<1 = transparent), tri=world triplanar scale, uv=UV scale,
# e=emission color, ee=emission energy, op=opacity texture (foliage shader), nocull.
const GLASS := {"c": Color(0.92, 0.95, 0.97), "a": 0.18, "r": 0.04, "spec": 0.7}
const WATER := {"c": Color(0.85, 0.92, 0.95), "a": 0.3, "r": 0.02, "spec": 0.6}
const CHROME := {"c": Color(0.86, 0.86, 0.88), "m": 1.0, "r": 0.12}
const STEEL := {"c": Color(0.7, 0.7, 0.72), "t": "00_brushed_metall_g.jpg", "m": 1.0, "r": 0.3}
const BLACK_METAL := {"c": Color(0.06, 0.06, 0.065), "m": 0.85, "r": 0.4}
const BLACK_PLASTIC := {"c": Color(0.04, 0.04, 0.045), "r": 0.45}
const BRASS := {"c": Color(1.0, 0.86, 0.6), "t": "Brass2.png", "m": 1.0, "r": 0.3}
const GOLD := {"c": Color(0.95, 0.75, 0.4), "m": 1.0, "r": 0.28}
const SMOKED_MIRROR := {"c": Color(0.12, 0.1, 0.09), "m": 1.0, "r": 0.08}
const BRONZE := {"c": Color(0.32, 0.22, 0.14), "m": 1.0, "r": 0.42}
const DARK_WOOD := {"c": Color(1, 1, 1), "t": "Wood FGQ2.jpg", "n": "Walnut_23.jpg", "r": 0.55}
const LIGHT_WOOD := {"c": Color(0.95, 0.82, 0.66), "t": "Wood FGQ4.jpg", "r": 0.6}
const MARBLE := {"c": Color(1, 1, 1), "t": "white marble D 0.jpg", "r": 0.18}
const CERAMIC := {"c": Color(0.95, 0.94, 0.91), "r": 0.25}
const RATTAN := {"c": Color(0.74, 0.56, 0.34), "r": 0.75}
const CUSHION := {"c": Color(0.93, 0.87, 0.78), "t": "fyb_osn_def_sv.jpg", "r": 0.9}
const LEATHER := {"c": Color(0.36, 0.19, 0.09), "r": 0.5}
const CREAM_LEATHER := {"c": Color(0.86, 0.8, 0.7), "r": 0.5}
const LIQUOR := {"c": Color(0.75, 0.42, 0.12), "a": 0.75, "r": 0.05}
const COFFEE := {"c": Color(0.16, 0.08, 0.04), "r": 0.25}
const ICE := {"c": Color(0.9, 0.96, 1.0), "t": "Ice02.jpg", "a": 0.55, "r": 0.1}
const LAMP_SHADE := {"c": Color(1.0, 0.93, 0.8), "t": "fabric_white_vidja.jpg", "e": Color(1.0, 0.75, 0.45), "ee": 1.5, "r": 0.9}
const PLANT := {"c": Color(0.45, 0.6, 0.3), "t": "leaeves_01.png", "op": "leaeves_01_Opacity.png", "n": "leaeves_01_Normal.png"}
const STEM := {"c": Color(0.35, 0.4, 0.2), "t": "Stem_3 01.jpg", "r": 0.8}

# Bottle palette for the anonymous "Alcohol N" materials (see _alcohol()).
const BOTTLE_GLASS := [Color(0.55, 0.32, 0.1), Color(0.2, 0.42, 0.22), Color(0.9, 0.95, 0.95), Color(0.3, 0.18, 0.08), Color(0.12, 0.3, 0.35)]
const LABELS := [Color(0.92, 0.88, 0.78), Color(0.12, 0.12, 0.12), Color(0.7, 0.12, 0.1), Color(0.95, 0.95, 0.95), Color(0.1, 0.2, 0.35)]

# --- Named materials ---------------------------------------------------------------
var specs := {
	# Room
	"03 - Default": {"c": Color(0.9, 0.84, 0.76), "t": "c3b2fdf4355b.jpg", "tri": 0.2, "r": 0.85},  # walls (room box): clean warm plaster
	"L2 Concrete Floor 3": {"c": Color(0.95, 0.92, 0.88), "t": "xmppmax_v5_3_1_3_d.jpg", "tri": 0.3, "r": 0.55},
	"Material Wood 5": DARK_WOOD.merged({"tri": 0.5}),  # wall panels
	"10 - Default": BLACK_METAL,  # glass wall frame
	"Glass Object Solid Simple": GLASS,
	"Combi-Line_Resseced_Light_Closed_Material_1": {"c": Color(0.2, 0.17, 0.15), "t": "combi-line_ceiling_kit_wood2.jpg", "tri": 0.5, "r": 0.7},  # flat ceiling
	# Bar counter (Bar_301) and back shelf (Bar_10)
	"Bar 303": DARK_WOOD.merged({"tri": 0.6}),
	"stone-iland": MARBLE.merged({"tri": 0.5}),
	"Bar 305": BRASS,
	"Bar 306": BLACK_METAL,
	"Bar 14": SMOKED_MIRROR, "Bar 15": SMOKED_MIRROR, "Bar 16": SMOKED_MIRROR, "Bar 17": SMOKED_MIRROR,
	"Bar 18": BRASS,
	"Bar d2": DARK_WOOD.merged({"tri": 0.6}),
	"Bar d3": DARK_WOOD.merged({"tri": 0.6}),
	"Bar d5": BRASS,
	"Bar d4": GLASS,  # shared by most bottles: clear outer glass
	"Christmas Decor B32": {"c": Color(0.1, 0.22, 0.12), "r": 0.8},  # garland above the bar
	"Christmas Decor B33": {"c": Color(1.0, 0.85, 0.55), "e": Color(1.0, 0.7, 0.35), "ee": 2.0, "r": 0.3},  # its bulbs
	# Bar stools
	"Leather ANT": LEATHER,
	"White Part ANT": CREAM_LEATHER,
	"Seams ANT": {"c": Color(0.15, 0.1, 0.07), "r": 0.8},
	"Oil Rubbed Venetian Bronze": BRONZE,
	# Rattan dining sets (Vietnamese material names: Gỗ = wood, Kim loại = metal,
	# Kim loại vàng = gold metal, Mây tre = rattan/bamboo)
	"Gỗ": DARK_WOOD,
	"Kim loai": BLACK_METAL,
	"Kim loai vang": GOLD,
	"Mây tre": RATTAN,
	"Material #2229997": RATTAN,  # chair weave
	"Material #2230000": CUSHION,  # chair cushion
	"Material #2230001": MARBLE,  # table top
	# Big center table/booth (Box190300)
	"Material #240": {"c": Color(0.42, 0.24, 0.13), "r": 0.55},  # sofa: cognac leather
	"Material #257": CUSHION,
	"Material #220": LEATHER,
	"Material #2144544117": BLACK_METAL,
	"Material #2144545071": BRASS,
	# Table settings (g_138_*)
	"00_ceramic_138 0000": CERAMIC,
	"00_water_00_138": WATER,
	"menu clear glass": GLASS,
	"menu golden brass cap": BRASS,
	"menu rubber": BLACK_PLASTIC,
	"b_cutlery_138": STEEL,
	"stone_01124_00": {"c": Color(1, 1, 1), "t": "stone_00_1444_g.jpg", "r": 0.6},
	# Glassware, drinks and snacks on the counter
	"Glass": GLASS, "Glass Clear": GLASS, "Glass j46": GLASS,
	"water": WATER, "Water Clear": WATER, "Water i435": WATER,
	"Ice2": ICE,
	"Beer Pale": {"c": Color(0.95, 0.7, 0.25), "a": 0.8, "r": 0.05},
	"WHISKEY": LIQUOR,
	"444": LIQUOR,
	"Material #8447": DARK_WOOD,
	"Chrome Fingerprints": CHROME,
	"Aluminium Black": BLACK_METAL,
	"olive black": {"c": Color(0.08, 0.06, 0.06), "r": 0.25},
	"olivegreen": {"c": Color(0.42, 0.45, 0.15), "r": 0.3},
	"pepper": {"c": Color(0.7, 0.1, 0.05), "r": 0.3},
	"Bronze": BRONZE,
	"Almond nuts": {"c": Color(1, 1, 1), "t": "almondnut-texture.jpg", "r": 0.7},
	"Cashew nuts": {"c": Color(0.9, 0.78, 0.58), "r": 0.6},
	"Pistachio cen": {"c": Color(0.55, 0.62, 0.25), "r": 0.6},
	"Pistachio cover": {"c": Color(0.85, 0.75, 0.6), "r": 0.6},
	"Sugar ujk4": GLASS,
	# Coffee corner (Bodum presses, Rocket espresso machine)
	"Black jh1": BLACK_PLASTIC,
	"Metall ji45": CHROME,
	"Coffee ko455": COFFEE, "Coffee w9": COFFEE,
	"Pena itr454": {"c": Color(0.85, 0.72, 0.55), "r": 0.8},  # milk foam
	"Bodum jk45": BLACK_PLASTIC,
	"Bodum m3": GLASS, "Bodum m4": CHROME, "Bodum m5": BLACK_PLASTIC,
	"Bodum m10": GLASS, "Bodum m11": CHROME, "Bodum m14": BLACK_PLASTIC, "Bodum m15": CHROME,
	"Rocket mn3": CHROME, "Rocket mn13": CHROME, "Rocket mn12": BLACK_PLASTIC,
	# Floor lamps
	"lamp": {"c": Color(1, 0.9, 0.75), "e": Color(1, 0.75, 0.45), "ee": 4.0},  # bulb
	"chrome": CHROME,
	"grey plast": {"c": Color(0.35, 0.35, 0.36), "r": 0.5},
	"Material #4": LAMP_SHADE,  # glowing fabric column
	# Palm
	"leaf": {"c": Color(0.8, 0.9, 0.7), "t": "leaf-diif.jpg", "n": "leaf-n b.jpg", "r": 0.6, "nocull": true},
	"palm_bark": {"c": Color(1, 1, 1), "t": "palm_bark_01_big.jpg", "n": "palm_bark_01_big_normal.jpg", "r": 0.85},
	"stem": STEM,
	"Ground": {"c": Color(1, 1, 1), "t": "ground_dark.jpg", "r": 0.95},
	"Metal_pot_RaySwitch": {"c": Color(0.5, 0.5, 0.5), "t": "Metal.jpg", "m": 0.8, "r": 0.5},
	# Hanging plants (hidden by default for performance)
	"plant": PLANT,
	" plant": {"c": Color(0.5, 0.62, 0.32), "t": "leavs_01.png", "op": "leavs_01_Opacity.png", "n": "leavs_01_Normal.png"},
	"palnt": {"c": Color(0.5, 0.62, 0.32), "t": "leveses.png", "op": "leveses_Opacity.png", "n": "leveses_Normal.png"},
	"indoor plant": {"c": Color(0.5, 0.62, 0.32), "t": "leavese_001.png", "op": "leavese_001_Opacity.png", "n": "leavese_001_Normal.png"},
	"Indoor plant": {"c": Color(0.5, 0.62, 0.32), "t": "leeaafs.png", "op": "leeaafs_Opacity.png", "n": "leeaafs_Normal.png"},
	"leavese_001": {"c": Color(0.5, 0.62, 0.32), "t": "leavese_001.png", "op": "leavese_001_Opacity.png", "n": "leavese_001_Normal.png"},
	"Material #2147467240": {"c": Color(0.5, 0.62, 0.32), "t": "leavess_a01.png", "op": "leavess_a01_Opacity.png", "n": "leavess_a01_Normal.png"},
	"Material #2147467238": STEM,
	"Material #2147465712": {"c": Color(0.5, 0.62, 0.32), "t": "laefes_001.png", "op": "laefes_001_Opacity.png", "n": "laefes_001_Normal.png"},
	"Material #2147467385": {"c": Color(0.75, 0.75, 0.72), "r": 0.6},  # planter boxes
	"Material #2147467450": BLACK_METAL,
	"Material #2147467463": {"c": Color(0.5, 0.62, 0.32), "t": "LEAFF.jpg", "op": "LEAFF_Opacity.jpg", "n": "LEAFF_Normal.jpg"},
	"Material #2147467360": {"c": Color(0.5, 0.62, 0.32), "t": "leveaes_2.png", "op": "leveaes_2_Opacity.png", "n": "leveaes_2_Normal.png"},
	"Material #2147467368": {"c": Color(0.5, 0.62, 0.32), "t": "01_leaf.jpg", "op": "01_leaf_Opacity.jpg", "n": "01_leaf_Normal.jpg"},
	"Material #2147467369": STEM,
	"Material #2145977392": {"c": Color(0.5, 0.62, 0.32), "t": "leaf_001.jpg", "op": "leaf_Opacity-001.jpg", "n": "leaf_Normal-001.jpg"},
}

var _made := 0
var _fallbacks: Array[String] = []


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var map: Node = (load(MAP_PATH) as PackedScene).instantiate()
	var names: Dictionary[String, int] = {}
	_collect(map, names)
	var keys: Array[String] = names.keys()
	keys.sort()
	for name: String in keys:
		var mat := _build(name, names[name])
		var err := ResourceSaver.save(mat, OUT + LEVEL_SCRIPT.material_file_name(name))
		if err != OK:
			push_error("Could not save material for %s (err %d)" % [name, err])
		_made += 1
	print("Wrote %d materials to %s" % [_made, OUT])
	print("Generic fallback used for %d: %s" % [_fallbacks.size(), ", ".join(_fallbacks)])
	map.free()
	quit()


## name -> total triangle count (used to guess roles of anonymous bottle materials)
func _collect(n: Node, names: Dictionary[String, int]) -> void:
	var mi := n as MeshInstance3D
	if mi and mi.mesh is ArrayMesh:
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var m := mesh.surface_get_material(s)
			if m:
				names[m.resource_name] = names.get(m.resource_name, 0) + mesh.surface_get_array_index_len(s) / 3
	for c in n.get_children():
		_collect(c, names)


func _build(name: String, tris: int) -> Material:
	var spec: Dictionary
	if specs.has(name):
		spec = specs[name]
	elif name.begins_with("Alcohol "):
		spec = _alcohol(name, tris)
	elif name.begins_with("Rocket mn"):
		spec = CHROME if tris > 1000 else BLACK_PLASTIC
	elif name.begins_with("Combi-Line"):
		spec = _ceiling_kit(name)
	elif name.begins_with("Material #6903"):
		spec = BLACK_METAL
	else:
		spec = {"c": Color(0.6, 0.58, 0.55), "r": 0.6}
		_fallbacks.append(name)
	var mat: Material = _foliage(spec) if spec.has("op") else _standard(spec)
	mat.resource_name = name
	return mat


## Bottles: big surfaces are tinted glass, mid-size are labels, tiny ones are caps.
func _alcohol(name: String, tris: int) -> Dictionary:
	var i := name.trim_prefix("Alcohol ").to_int()
	if tris > 10000:
		var tint: Color = BOTTLE_GLASS[i % BOTTLE_GLASS.size()]
		return {"c": tint, "a": 0.55, "r": 0.05, "spec": 0.7}
	if tris > 1000:
		return {"c": LABELS[i % LABELS.size()], "r": 0.7}
	return GOLD if i % 2 == 0 else BLACK_METAL


func _ceiling_kit(name: String) -> Dictionary:
	if name.contains("Wood2"):
		return {"c": Color(1, 1, 1), "t": "combi-line_ceiling_kit_wood2.jpg", "r": 0.65}
	if name.contains("Aluminum"):
		return {"c": Color(0.75, 0.75, 0.77), "m": 1.0, "r": 0.35}
	if name.contains("Cylinder_Light_Material_5") or name.contains("Resseced_Light_Closed_Material_2"):
		return {"c": Color(1, 0.95, 0.85), "e": Color(1, 0.8, 0.55), "ee": 3.0}
	return BLACK_METAL


func _standard(s: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = s.get("c", Color(1, 1, 1))
	m.roughness = s.get("r", 0.6)
	m.metallic = s.get("m", 0.0)
	m.metallic_specular = s.get("spec", 0.5)
	if s.has("t"):
		m.albedo_texture = _tex(s, "t")
	if s.has("n"):
		m.normal_enabled = true
		m.normal_texture = _tex(s, "n")
	if s.has("a"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = s["a"]
	if s.has("e"):
		m.emission_enabled = true
		m.emission = s["e"]
		m.emission_energy_multiplier = s.get("ee", 1.0)
	if s.has("tri"):
		# World-space triplanar: big flat surfaces get a consistent texture scale
		# regardless of how the original UVs were laid out (or whether they exist).
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		var tri: float = s["tri"]
		m.uv1_scale = Vector3.ONE * tri
	if s.get("nocull", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _foliage(s: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE
	m.set_shader_parameter("albedo_color", s.get("c", Color(1, 1, 1)))
	m.set_shader_parameter("albedo_texture", _tex(s, "t"))
	m.set_shader_parameter("opacity_texture", _tex(s, "op"))
	if s.has("n"):
		m.set_shader_parameter("normal_texture", _tex(s, "n"))
		m.set_shader_parameter("use_normal", true)
	return m


## Texture from assets/map/Textures/Maps named by spec key key.
func _tex(s: Dictionary, key: String) -> Texture2D:
	return load(TEX + str(s[key])) as Texture2D
