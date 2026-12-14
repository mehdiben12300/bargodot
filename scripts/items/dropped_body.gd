class_name DroppedBody
extends RigidBody3D
## A held item that was dropped (G) or thrown (hold G, release): it becomes a
## real physics body (Jolt), tumbles, bounces off the counter and the floor and
## comes to rest wherever it lands - then it can be picked up again.
## Glass, cups and bottles that hit something hard enough shatter: physics
## shards scatter over the floor, the drink splashes and leaves a puddle.

const LAYER := 3  # physics layer for loose objects (bodies collide with the world and each other)
## Impact speed (m/s) above which glass breaks. A glass dropped from the hand
## (~1.3 m) hits at ~5 m/s, so a drop usually breaks it; set down gently it won't.
@export var break_speed := 3.4

var item: HoldableItem
var _last_speed := 0.0
var _broken := false
var _knock_cooldown := 0.0


static func spawn(it: HoldableItem, velocity: Vector3) -> DroppedBody:
	var body := DroppedBody.new()
	body.name = "Dropped_" + String(it.name)
	var world: Node = it.get_tree().current_scene if it.get_tree().current_scene else it.get_tree().root
	world.add_child(body)
	body.global_transform = it.global_transform
	body._take(it, velocity)
	return body


func _take(it: HoldableItem, velocity: Vector3) -> void:
	item = it
	collision_layer = 1 << (LAYER - 1)
	collision_mask = 1 | (1 << (LAYER - 1))
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = true
	# Rolling resistance: a cup on its side doesn't roll forever.
	angular_damp = 1.6
	linear_damp = 0.15
	mass = _mass_of(it)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.15 if _breakable() else 0.3
	pm.friction = 0.7
	physics_material_override = pm
	# Same shape as the item's interaction shape (cylinder/box around it).
	var src: CollisionShape3D = null
	for c in it.get_children():
		if c is CollisionShape3D:
			src = c
			break
	var cs := CollisionShape3D.new()
	if src and src.shape:
		cs.shape = src.shape.duplicate()
		cs.transform = src.transform
	else:
		var s := SphereShape3D.new()
		s.radius = 0.04
		cs.shape = s
	add_child(cs)
	it.reparent(self, true)
	it.collision_layer = 0
	linear_velocity = velocity
	angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3)) * (0.3 + velocity.length() * 0.15)
	body_entered.connect(_on_hit)
	sleeping_state_changed.connect(_on_sleep)


func _mass_of(it: HoldableItem) -> float:
	if it is Tray:
		return 0.6
	if it.is_stock_unit():
		return 1.1 if it.data.stock_id != &"coffee_beans" else 1.0
	if it.is_container():
		return 0.3 if it.data.container == &"cup" else 0.22
	return 0.2


func _breakable() -> bool:
	if item == null or item is Tray or item is Portafilter or item is MilkPitcher:
		return false
	if item.data and item.data.light:
		return false
	if item.is_stock_unit() and item.data.stock_id == &"coffee_beans":
		return false
	return item.is_container() or item.is_stock_unit()


func _physics_process(delta: float) -> void:
	_last_speed = linear_velocity.length()
	_knock_cooldown -= delta
	# Settled (still for a moment) even if the solver never puts it to sleep.
	if _last_speed < 0.12 and angular_velocity.length() < 0.6:
		_still += delta
		if _still > 0.4 and not _settled:
			_settle()
	else:
		_still = 0.0


var _still := 0.0
var _settled := false


func _on_hit(_other: Node) -> void:
	if _broken or item == null:
		return
	var impact := _last_speed
	if _breakable() and impact > break_speed:
		_shatter(impact)
		return
	if impact > 0.6 and _knock_cooldown <= 0.0:
		_knock_cooldown = 0.12
		Snd.play(item.place_sound() if item.is_container() or item is Tray else &"knock", global_position, linear_to_db(clampf(impact / 4.0, 0.15, 1.0)))


## Resting: it can be picked up again (a glass off the floor counts as dirty).
func _on_sleep() -> void:
	if sleeping:
		_settle()


func _settle() -> void:
	if _settled or item == null or _broken:
		return
	_settled = true
	item.collision_layer = 1 << (Interactable.LAYER - 1)
	if item.is_container() and not item.dirty and global_position.y < 0.3:
		if not item.contents.is_empty():
			_puddle(item, global_position)
		item.set_dirty(true)


func _shatter(impact: float) -> void:
	_broken = true
	var at := global_position
	var it := item
	item = null
	Snd.play(&"glass_shatter", at, linear_to_db(clampf(impact / 6.0, 0.5, 1.2)), 0.1)
	Snd.play(&"glass_impact", at, -4.0)
	var glass_color := Color(0.85, 0.92, 0.96, 0.35)
	if it.is_stock_unit():
		glass_color = Color(0.25, 0.4, 0.3, 0.7)  # bottle glass
	elif it.data and it.data.container == &"cup":
		glass_color = Color(0.95, 0.94, 0.9, 1.0)  # porcelain
	_shards(at, glass_color, impact, 12 if it.is_stock_unit() else 9)
	var economy := get_node_or_null(^"/root/Economy")
	var had_liquid := not it.contents.is_empty() or (it.is_stock_unit() and it.servings() > 0)
	if had_liquid:
		var color: Color = economy.liquid_color(it.contents) if economy and not it.contents.is_empty() else Color(0.6, 0.4, 0.2, 0.7)
		if it.is_stock_unit() and economy and economy.get_stock(it.data.stock_id):
			color = economy.get_stock(it.data.stock_id).liquid_color
		_splash(at, color)
		_puddle(it, at, color)
	get_tree().call_group(&"hud", &"notify", "You broke %s!" % _a(it.display_name().to_lower()), "bad")
	if Gm.g():
		Gm.g().record("broken")
	it.remove_from_world()
	if economy:
		economy.notify_stock_moved()
	queue_free()


func _a(name: String) -> String:
	return ("an " if name[0] in "aeiou" else "a ") + name


## Physics shards: small rigid slivers that scatter and settle, then fade away.
func _shards(at: Vector3, color: Color, impact: float, count: int) -> void:
	var world := get_parent()
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.roughness = 0.05
	m.metallic_specular = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in count:
		var s := RigidBody3D.new()
		s.collision_layer = 1 << (LAYER - 1)
		s.collision_mask = 1
		s.mass = 0.01
		var size := Vector3(randf_range(0.01, 0.03), 0.002, randf_range(0.008, 0.025))
		var mesh := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = size
		pm.left_to_right = randf()
		pm.material = m
		mesh.mesh = pm
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.add_child(mesh)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		s.add_child(cs)
		world.add_child(s)
		s.global_position = at + Vector3(randf_range(-0.03, 0.03), 0.03, randf_range(-0.03, 0.03))
		var out := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		s.linear_velocity = out * randf_range(0.6, 1.4) * clampf(impact / 4.0, 0.6, 1.6) + Vector3.UP * randf_range(0.6, 1.6)
		s.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))
		var tw := s.create_tween()
		tw.tween_interval(randf_range(40.0, 60.0))
		tw.tween_callback(s.queue_free)


## Droplets of the drink flying out on impact.
func _splash(at: Vector3, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 40
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.8
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	var quad := QuadMesh.new()
	quad.size = Vector2(0.008, 0.008)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, clampf(color.a, 0.5, 0.9))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.roughness = 0.1
	quad.material = m
	p.mesh = quad
	get_parent().add_child(p)
	p.global_position = at + Vector3(0, 0.02, 0)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(2.0)
	tw.tween_callback(p.queue_free)


static var _puddle_tex: Texture2D


## A wet puddle decal on the floor that slowly dries out.
static func _puddle(it: HoldableItem, at: Vector3, color := Color(0.5, 0.35, 0.2, 0.6)) -> void:
	if _puddle_tex == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.frequency = 0.04
		for y in 128:
			for x in 128:
				var d := Vector2(x - 63.5, y - 63.5).length() / 63.5
				var edge := 0.75 + noise.get_noise_2d(x, y) * 0.35
				var a := clampf((edge - d) * 6.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		_puddle_tex = ImageTexture.create_from_image(img)
	var decal := Decal.new()
	decal.texture_albedo = _puddle_tex
	decal.modulate = Color(color.r * 0.8, color.g * 0.8, color.b * 0.8, 0.75)
	decal.albedo_mix = 0.6
	var ml := 150.0
	var e := it.get_node_or_null(^"/root/Economy")
	if e and not it.contents.is_empty():
		ml = e.volume_ml(it.contents)
	var r := clampf(0.12 + ml / 1500.0, 0.12, 0.5)
	decal.size = Vector3(r * 2.0, 0.2, r * 2.0)
	var world: Node = it.get_tree().current_scene if it.get_tree().current_scene else it.get_tree().root
	world.add_child(decal)
	decal.global_position = Vector3(at.x, 0.0, at.z)
	decal.rotation.y = randf() * TAU
	# Something to mop: hold E on it with the cloth.
	var mop := Puddle.new()
	mop.decal = decal
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(r * 1.6, 0.04, r * 1.6)
	cs.shape = shape
	mop.add_child(cs)
	decal.add_child(mop)
	var tw := decal.create_tween()
	tw.tween_interval(90.0)
	tw.tween_property(decal, "modulate:a", 0.0, 30.0)
	tw.tween_callback(decal.queue_free)
