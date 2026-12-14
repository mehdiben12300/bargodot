class_name BarLighting
extends Node3D
## Working light for the bar, added on top of the map's pendants and fills:
## soft rectangular area lights (Godot 4.7 AreaLight3D) like the LED strips
## real bars use, so glasses, cups and the coffee station read clearly:
##   - under the back-bar shelf, over the glass stock on the back cabinet
##   - over the coffee station (machine, grinder, milk machine)
##   - along the counter (the pass, trays, the register)
## plus a reflection probe around the bar for the glass, steel and marble.
## Positions are world coordinates on the bar map (metres).

## Multiplies every light here (quick overall tuning).
@export var intensity := 1.0
## Floating dust specks in the light (off by default: subtle but busy).
@export var dust_enabled := false

const WARM := Color(1.0, 0.86, 0.7)
const NEUTRAL := Color(1.0, 0.93, 0.84)


func _ready() -> void:
	add_to_group(&"bar_lighting")
	# [name, centre, size (w, h), energy, colour, pitch (deg, -90 = straight down)]
	for spec in [
		["GlassShelfStrip", Vector3(-2.04, 1.03, 0.93), Vector2(1.8, 0.12), 1.0, NEUTRAL, -90.0],
		["CoffeeStation", Vector3(-0.2, 1.95, 0.25), Vector2(1.9, 0.35), 1.2, NEUTRAL, -62.0],
		["CounterStrip", Vector3(-1.0, 2.35, -0.6), Vector2(4.4, 0.18), 0.9, WARM, -90.0],
	]:
		_area(spec[0], spec[1], spec[2], spec[3] * intensity, spec[4], spec[5])
	_soft_shadows()
	if dust_enabled:
		_dust()
	var probe := ReflectionProbe.new()
	probe.name = "BarProbe"
	probe.position = Vector3(-1.0, 1.25, 0.35)
	probe.size = Vector3(5.6, 2.5, 2.4)
	probe.box_projection = true
	probe.interior = true
	probe.enable_shadows = false
	probe.max_distance = 8.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.32, 0.25, 0.19)
	probe.ambient_color_energy = 0.6
	add_child(probe)


func _area(name: String, at: Vector3, size: Vector2, energy: float, color: Color, pitch: float) -> void:
	var l := AreaLight3D.new()
	l.name = name
	l.set("area_size", size)
	l.set("area_range", 4.0)
	l.light_color = color
	l.light_energy = energy
	l.light_specular = 0.6
	l.shadow_enabled = false
	add_child(l)
	l.global_position = at
	l.rotation_degrees = Vector3(pitch, 0, 0)


## Every lamp of the room casts soft shadows (the light's size gives the
## penumbra), and lights the fog a little for visible light cones.
func _soft_shadows() -> void:
	await get_tree().process_frame
	for l in get_tree().root.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		# Shadows from the lamps over the bar and tables; the big room fills stay soft without.
		o.shadow_enabled = o.omni_range <= 4.5
		o.light_size = 0.05
		o.shadow_bias = 0.04
		o.shadow_normal_bias = 1.2


## Specks of dust drifting slowly through the air, catching the lamp light.
func _dust() -> void:
	var p := GPUParticles3D.new()
	p.name = "Dust"
	p.amount = 600
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.visibility_aabb = AABB(Vector3(-8, -1.5, -5), Vector3(16, 4, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(7.5, 1.4, 4.5)
	pm.gravity = Vector3(0, -0.002, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.02
	pm.direction = Vector3(1, 0.2, 0)
	pm.spread = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_speed = Vector3(0.02, 0.01, 0.02)
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.05
	pm.scale_min = 0.4
	pm.scale_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.0025, 0.0025)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 0.95, 0.85, 0.35)
	m.roughness = 1.0
	quad.material = m
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = Vector3(-0.5, 1.6, -3.0)


# --- Graphics quality (F2) ------------------------------------------------------

const QUALITY_NAMES := ["Ultra", "High", "Low"]
## Start on High: clean and calm. Ultra adds global illumination (SDFGI).
var quality := 1


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F2:
		set_quality((quality + 1) % QUALITY_NAMES.size())
		get_viewport().set_input_as_handled()


## Ultra: everything. High: no global illumination (SDFGI) and lighter fog.
## Low: no GI, fog, reflections or indirect light, fewer shadows.
func set_quality(q: int, announce := true) -> void:
	quality = q
	var we := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		var env := we.environment
		env.sdfgi_enabled = q == 0
		env.volumetric_fog_enabled = false
		env.ssr_enabled = q <= 1
		env.ssil_enabled = q <= 1
		env.ssao_enabled = true
		env.ambient_light_energy = 0.4 if q == 0 else 0.55
	for l in get_tree().root.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		# Low keeps the shadows of the four main bar pendants only.
		o.shadow_enabled = o.omni_range <= 4.5 and (q <= 1 or String(o.name) in ["Pendant00", "Pendant02", "Pendant07", "Pendant11"])
	var d := get_node_or_null(^"Dust") as GPUParticles3D
	if d:
		d.emitting = q <= 1
	if announce:
		get_tree().call_group(&"hud", &"show_message", "Graphics: %s  (F2)" % QUALITY_NAMES[q], 2.5)
		var game := get_node_or_null(^"/root/Game")
		if game:
			game.settings.quality = q
			game.save_settings()
