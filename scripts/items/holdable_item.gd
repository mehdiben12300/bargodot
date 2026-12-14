class_name HoldableItem
extends Interactable
## An item the player can pick up (E), carry in one hand and put down on a
## PlacementSpot: glasses, cups, bottles, coffee bags, bills...
##
## Scene layout: an Area3D root with this script, a CollisionShape3D, and the
## meshes as children. The root origin is the item's base (where it touches the
## surface), so placing it on a spot needs no offsets.
##
## Drink state (glasses and cups): `contents` is what has been poured in
## (stock id -> servings); the Economy autoload names it ("Gin & tonic") and a
## liquid level is drawn inside the glass. A glass guests drank from is `dirty`
## until it goes through the glass washer. Stock bottles keep `servings_left`.

signal state_changed

## Name shown in prompts and the hands HUD.
@export var item_name := "Item"
## Bag/stock definition. Items without data cannot go in the bag.
@export var data: ItemData
## Extra offset applied when held, for items that need adjusting in the hand.
@export var hold_offset := Vector3.ZERO
@export var hold_rotation_degrees := Vector3.ZERO

const MOVE_TIME := 0.15

## Spot the item is resting on (null while held or loose).
var spot: PlacementSpot
var held := false
## Poured ingredients: stock id (or free ingredient like hot_water) -> servings.
var contents: Dictionary[StringName, int] = {}
var dirty := false
## Servings left in a stock bottle/bag (-1 = still sealed/full).
var servings_left := -1
## Can't be picked up right now (brewing, guests drinking...), with the reason.
var locked := false
var lock_reason := ""
## Table number the drink was served to (0 = none).
var served_table := 0
## How the drink was made, for the guests' verdict ("weak shot", "cold milk"...).
var quality_notes: PackedStringArray = []
## While a machine is filling it: liquid drawn at this volume/colour instead of
## `contents` (-1 = off). Lets the espresso visibly rise in the cup.
var visual_ml := -1.0
var visual_color := Color(0.3, 0.17, 0.08, 0.98)

var _tween: Tween
var _liquid: MeshInstance3D

static var _profiles := {}  # mesh -> inner profile (see _profile)


func _ready() -> void:
	super()
	add_to_group(&"items")
	if data and data.stock_id != &"":
		add_to_group(&"stock_units")
	highlight_target = NodePath(".")  # outline the item's own meshes
	_update_liquid()


# --- Names and prompts ----------------------------------------------------------

func is_container() -> bool:
	return data != null and data.capacity_ml > 0


func is_stock_unit() -> bool:
	return data != null and data.stock_id != &""


func is_empty_bottle() -> bool:
	return is_stock_unit() and servings_left == 0


func full_servings() -> int:
	var s = _economy().get_stock(data.stock_id) if is_stock_unit() and _economy() else null
	return s.servings_per_unit if s else 1


## Servings this unit still holds (sealed = full).
func servings() -> int:
	return full_servings() if servings_left < 0 else servings_left


func is_opened() -> bool:
	return servings_left >= 0


## Name as shown in prompts/HUD: "Gin & tonic", "Dirty wine glass", "Gin (12/17)".
func display_name() -> String:
	if is_stock_unit():
		if is_empty_bottle():
			return "Empty %s %s" % [item_name.to_lower(), "bag" if data.stock_id == &"coffee_beans" else "bottle"]
		if is_opened():
			return "%s (%d/%d)" % [item_name, servings_left, full_servings()]
		return item_name
	if is_container():
		if dirty:
			return "Dirty " + item_name.to_lower()
		if not contents.is_empty() and _economy():
			var temp := temperature_text()
			return "%s%s  ·  %s" % [_economy().drink_name(contents), " (%s)" % temp if temp != "" else "", item_name.to_lower()]
		return "Clean " + item_name.to_lower() if item_name != "Carafe" else item_name
	return item_name


func get_prompt(player: Node) -> String:
	if locked:
		return lock_reason
	var tray := _held_tray(player)
	if tray and _can_go_on_tray(tray):
		return "Put the %s on the tray" % display_name().to_lower()
	return "Pick up " + display_name().to_lower()


func is_focusable(player: Node) -> bool:
	# With both hands full, look through items so the counter behind can be used.
	if held or not enabled or _hands(player) == null:
		return false
	if _on_held_tray():
		return false
	var tray := _held_tray(player)
	if tray and _can_go_on_tray(tray):
		return true
	return locked or _hands(player).has_free_hand()


func can_interact(player: Node) -> bool:
	return super(player) and not locked


func _interact(player: Node) -> void:
	var hands := _hands(player)
	# Carrying a tray: clear things straight onto it (bussing a table).
	var tray := _held_tray(player)
	if tray and _can_go_on_tray(tray):
		var from := spot
		if from:
			from.item = null
			spot = null
		tray.load_item(self, global_position)
		get_tree().call_group(&"service", &"on_item_taken", self)
		return
	if hands and hands.has_free_hand():
		if spot:
			spot.item = null
			spot = null
		hands.hold(self)
		_sfx(&"paper_take" if data and data.light else place_sound())
		get_tree().call_group(&"service", &"on_item_taken", self)


## Sound when it is put down or picked up (Sfx library name).
func place_sound() -> StringName:
	if data:
		if data.light:
			return &"paper"
		if data.container == &"cup":
			return &"saucer"
		if data.capacity_ml > 0:
			return &"glass"
	return &"glass"


## Things that can ride on a serving tray: drinks, cups, glasses.
func tray_friendly() -> bool:
	return is_container()


func _held_tray(player: Node) -> Node:
	var hands := _hands(player)
	return hands.held_tray() if hands else null


func _can_go_on_tray(tray: Node) -> bool:
	return tray != self and tray_friendly() and not locked and tray.has_room(self)


## True while this item stands on a tray the waiter is carrying.
func _on_held_tray() -> bool:
	var p := spot.get_parent() if spot else null
	return p is HoldableItem and (p as HoldableItem).held


func _sfx(name: StringName) -> void:
	var s := get_node_or_null(^"/root/Sfx")
	if s and is_inside_tree():
		s.play(name, global_position, -4.0)


# --- Drink state ----------------------------------------------------------------

## Adds `servings` of `id`. Returns false if the glass would overflow.
func add_ingredient(id: StringName, servings_count := 1) -> bool:
	var e := _economy()
	var vol: int = e.volume_ml(contents) + e.serving_volume(id) * servings_count if e else 0
	if data and data.capacity_ml > 0 and vol > data.capacity_ml * 1.02:
		return false
	contents[id] = contents.get(id, 0) + servings_count
	_changed()
	return true


## Takes up to `n` servings of `id` out (pouring from a carafe). Returns how many.
func take_ingredient(id: StringName, n := 1) -> int:
	var have: int = contents.get(id, 0)
	var got := mini(have, n)
	if got <= 0:
		return 0
	if have - got <= 0:
		contents.erase(id)
	else:
		contents[id] = have - got
	if contents.is_empty():
		made_hot = false
	_changed()
	return got


func empty_contents() -> void:
	contents.clear()
	made_hot = false
	quality_notes.clear()
	_changed()


func set_dirty(value: bool) -> void:
	dirty = value
	if dirty:
		contents.clear()
		made_hot = false
		quality_notes.clear()
	_changed()


func set_locked(value: bool, reason := "") -> void:
	locked = value
	lock_reason = reason


func refresh_liquid() -> void:
	_update_liquid()


func _changed() -> void:
	_update_liquid()
	state_changed.emit()
	get_tree().call_group(&"hud", &"refresh_hands")


# --- Moving ---------------------------------------------------------------------

## Called by Hands: move into the hand anchor.
func attach_to_hand(anchor: Node3D) -> void:
	var loose := get_parent() as DroppedBody
	held = true
	collision_layer = 0  # the interaction ray must not hit the item in our hand
	set_highlighted(false)
	var pose := Transform3D(Basis.from_euler(hold_rotation_degrees * PI / 180.0), hold_offset)
	_move_to(anchor, pose)
	# Picked up off the floor: the physics body it was lying in goes away.
	if loose:
		loose.item = null
		loose.queue_free()


## Put the item down on a spot.
func place_on(target: PlacementSpot) -> void:
	held = false
	spot = target
	target.item = self
	_move_to(target, Transform3D.IDENTITY)
	collision_layer = 1 << (LAYER - 1)
	_play_place_sound()
	get_tree().call_group(&"service", &"on_item_placed", self)


func _play_place_sound() -> void:
	await get_tree().create_timer(MOVE_TIME * 0.8).timeout
	if is_instance_valid(self) and is_inside_tree():
		_sfx(place_sound())


## Delete the item (stored in the bag, thrown away...), freeing its spot.
func remove_from_world() -> void:
	if spot and spot.item == self:
		spot.item = null
	spot = null
	if held:
		var hands := get_tree().get_first_node_in_group(&"hands") as Hands
		if hands:
			hands.release(self)
	held = false
	remove_from_group(&"stock_units")
	remove_from_group(&"items")
	queue_free()


func _move_to(new_parent: Node3D, local_pose: Transform3D) -> void:
	if get_parent() == null:
		new_parent.add_child(self)
	else:
		reparent(new_parent, true)  # keep world position, then glide
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "transform", local_pose, MOVE_TIME)


## While held, cups and glasses are kept upright (no tilting with the camera
## when you look down) - a waiter keeps drinks level. `tilting` lets a pour
## animation take over.
var tilting := false


func _process(delta: float) -> void:
	if is_container():
		_liquid_fx(delta)
	if not held or tilting or not is_container() or (_tween and _tween.is_running()):
		return
	var parent := get_parent() as Node3D
	if parent == null:
		return
	var fwd := -parent.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	var level := Basis.looking_at(fwd.normalized(), Vector3.UP) * Basis.from_euler(hold_rotation_degrees * PI / 180.0)
	var k := 1.0 - exp(-14.0 * delta)
	global_basis = global_basis.orthonormalized().slerp(level, k)


## Radius of the item's footprint on a surface (for free placement).
func footprint() -> float:
	if _footprint < 0.0:
		var r := 0.03
		for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if mi.name == "Liquid":
				continue
			var bb := mi.transform * mi.get_aabb()
			for corner in [bb.position, bb.end]:
				r = maxf(r, maxf(absf(corner.x), absf(corner.z)))
		_footprint = r
	return _footprint


var _footprint := -1.0


func _hands(player: Node) -> Hands:
	return (player as Player).hands if player is Player else null


func _economy() -> Node:
	return get_node_or_null(^"/root/Economy") if is_inside_tree() else null


# --- Liquid ---------------------------------------------------------------------

## Draws the drink as a tapered column inside the glass, up to its fill level.
func _update_liquid() -> void:
	if not is_container() or not is_inside_tree():
		return
	var e := _economy()
	var vol: float = e.volume_ml(contents) if e and not contents.is_empty() else 0.0
	if visual_ml >= 0.0:
		vol = visual_ml
	var frac := clampf(vol / float(data.capacity_ml), 0.0, 0.95)
	if dirty:
		frac = 0.03  # a little residue
	if frac <= 0.001:
		if _liquid:
			_liquid.visible = false
		return
	var p := _profile()
	if p.is_empty():
		return
	var bottom: float = p.bottom
	var level: float = lerpf(bottom, p.top, sqrt(frac))  # bowls widen upwards
	var cyl := CylinderMesh.new()
	cyl.bottom_radius = _radius_at(p, bottom) * 0.86
	cyl.top_radius = _radius_at(p, level) * 0.9
	cyl.height = maxf(level - bottom, 0.002)
	cyl.radial_segments = 24
	cyl.rings = 1
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var col: Color = Color(0.45, 0.35, 0.25, 0.35) if dirty else (visual_color if visual_ml >= 0.0 else e.liquid_color(contents))
	# Clear drinks (water, tonic) would vanish inside a clear glass: give them a
	# minimum body and a faint glow so a full glass never looks empty.
	if not dirty:
		col.a = maxf(col.a, 0.55)
		mat.emission_enabled = true
		mat.emission = Color(col.r, col.g, col.b) * 0.12
	mat.albedo_color = col
	mat.roughness = 0.08
	mat.metallic_specular = 0.7
	mat.render_priority = 2  # drawn after the glass around it
	cyl.material = mat
	if _liquid == null:
		_liquid = MeshInstance3D.new()
		_liquid.name = "Liquid"
		_liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_liquid)
	_liquid.mesh = cyl
	_liquid.position = Vector3(0, bottom + cyl.height * 0.5, 0)
	_liquid.visible = true
	_update_surface(cyl.top_radius, cyl.height * 0.5)
	_liquid_top_y = level


## Inner shape of the glass: bowl bottom/top heights and radius per height band.
func _profile() -> Dictionary:
	var mi := get_node_or_null(^"Mesh") as MeshInstance3D
	if mi == null or mi.mesh == null:
		return {}
	if _profiles.has(mi.mesh):
		return _profiles[mi.mesh]
	var out := {}
	if data.container == &"cup":
		out = {"bottom": 0.013, "top": 0.077, "bands": PackedFloat32Array([0.029, 0.04]), "y0": 0.013, "h": 0.064}
	else:
		var bb := mi.mesh.get_aabb()
		var n := 20
		var bands := PackedFloat32Array()
		bands.resize(n)
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var b := clampi(int((v.y - bb.position.y) / bb.size.y * n), 0, n - 1)
				bands[b] = maxf(bands[b], Vector2(v.x, v.z).length())
		var widest := 0.0
		for r in bands:
			widest = maxf(widest, r)
		# Stemmed glass: the bowl starts above the narrow stem.
		var bottom_band := 1
		var narrow := -1
		for i in range(1, n / 2 + 2):
			if bands[i] < widest * 0.35:
				narrow = i
		if narrow != -1:
			bottom_band = narrow + 1
			while bottom_band < n - 2 and bands[bottom_band] < widest * 0.4:
				bottom_band += 1
		var y0 := bb.position.y
		var h := bb.size.y
		out = {"bottom": y0 + h * (bottom_band + 0.3) / n, "top": y0 + h * 0.96, "bands": bands, "y0": y0, "h": h}
	_profiles[mi.mesh] = out
	return out


func _radius_at(p: Dictionary, y: float) -> float:
	var bands: PackedFloat32Array = p.bands
	var t := clampf((y - p.y0) / p.h, 0.0, 0.999)
	return bands[int(t * bands.size())]


# --- Drink surface, slosh and steam ------------------------------------------------

var _surface: MeshInstance3D
var _liquid_top_y := 0.0
var _slosh := Vector3.ZERO      # current tilt (x, z) of the liquid
var _slosh_vel := Vector3.ZERO
var _last_pos := Vector3.ZERO
var _last_vel := Vector3.ZERO
## Steam rises from a hot drink until this time (seconds, engine clock).
var hot_until := 0.0
var _steam: CPUParticles3D

static var _surface_mats := {}


## Crema on an espresso, microfoam on a milk coffee: a disc on the drink.
func _update_surface(radius: float, half_height: float) -> void:
	var kind := ""
	if not dirty and visual_ml < 0.0 and contents.has(&"coffee_beans"):
		kind = "foam" if contents.has(&"milk") else ("americano" if contents.has(&"hot_water") else "crema")
	if kind == "":
		if _surface:
			_surface.visible = false
		return
	if _surface == null:
		_surface = MeshInstance3D.new()
		_surface.name = "DrinkSurface"
		_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_liquid.add_child(_surface)
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius, radius) * 2.0
	plane.material = _surface_material(kind)
	_surface.mesh = plane
	_surface.position = Vector3(0, half_height + 0.0008, 0)
	_surface.visible = true


static func _surface_material(kind: String) -> StandardMaterial3D:
	if _surface_mats.has(kind):
		return _surface_mats[kind]
	var g := Gradient.new()
	match kind:
		"foam":  # white microfoam with a latte-art heart of crema around it
			g.set_color(0, Color(0.97, 0.95, 0.9, 1))
			g.set_offset(1, 1.0)
			g.set_color(1, Color(0.62, 0.42, 0.24, 1))
			g.add_point(0.55, Color(0.95, 0.92, 0.86, 1))
			g.add_point(0.8, Color(0.74, 0.54, 0.34, 1))
		"crema":  # golden-brown crema, darker at the rim, tiger-striped look
			g.set_color(0, Color(0.82, 0.6, 0.34, 1))
			g.set_color(1, Color(0.42, 0.25, 0.12, 1))
			g.add_point(0.6, Color(0.7, 0.47, 0.25, 1))
		_:  # americano: thin broken crema
			g.set_color(0, Color(0.55, 0.36, 0.2, 1))
			g.set_color(1, Color(0.3, 0.17, 0.08, 1))
	# Paint the disc: the gradient from the centre out, transparent outside the circle.
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash()
	for y in 128:
		for x in 128:
			var d := Vector2(x - 63.5, y - 63.5).length() / 63.5
			if d > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# A little speckle (bubbles in foam, tiger stripes in crema).
			var c := g.sample(clampf(d + rng.randf_range(-0.04, 0.04), 0.0, 1.0))
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.55 if kind == "foam" else 0.3
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	_surface_mats[kind] = m
	return m


## The drink sways the opposite way when the glass speeds up or stops, then
## settles (a damped spring), and a hot drink steams.
func _liquid_fx(delta: float) -> void:
	if delta <= 0.0:
		return
	var pos := global_position
	var vel := (pos - _last_pos) / delta
	var acc := (vel - _last_vel) / delta
	_last_pos = pos
	_last_vel = vel
	if _liquid and _liquid.visible:
		var a := global_basis.orthonormalized().inverse() * acc
		var target := Vector3(clampf(a.z * 0.012, -0.3, 0.3), 0, clampf(-a.x * 0.012, -0.3, 0.3))
		if acc.length() > 80.0:
			target = Vector3.ZERO  # teleports / snapping into a hand
		_slosh_vel += ((target - _slosh) * 60.0 - _slosh_vel * 5.0) * delta
		_slosh += _slosh_vel * delta
		_liquid.rotation = Vector3(_slosh.x, 0, _slosh.z)
	var now := Time.get_ticks_msec() / 1000.0
	if made_hot and not dirty and not contents.is_empty() and on_warmer():
		hot_until = maxf(hot_until, now + 30.0)
	var steaming := now < hot_until and not dirty and not contents.is_empty()
	if steaming and _steam == null:
		_steam = _make_steam()
		add_child(_steam)
	if _steam:
		_steam.position.y = _liquid_top_y + 0.01
		_steam.emitting = steaming


## Hot drinks steam for a while after they're made.
func make_hot(seconds := HOT_SECONDS) -> void:
	hot_until = Time.get_ticks_msec() / 1000.0 + seconds
	made_hot = true


# --- Temperature ------------------------------------------------------------------
## A coffee is hot (steaming) for HOT_SECONDS after it is made, then warm for
## WARM_SECONDS, then cold - and guests notice a cold coffee. Standing on the
## cup warmer on top of the espresso machine keeps it hot.
const HOT_SECONDS := 120.0
const WARM_SECONDS := 90.0
## Made as a hot drink (the temperature only matters for these).
var made_hot := false


func _is_hot_drink() -> bool:
	return not dirty and made_hot and not contents.is_empty()


func is_cold() -> bool:
	return _is_hot_drink() and Time.get_ticks_msec() / 1000.0 > hot_until + WARM_SECONDS


## "hot", "warm", "cold" for drinks that were made hot; "" for the rest.
func temperature_text() -> String:
	if not _is_hot_drink():
		return ""
	var now := Time.get_ticks_msec() / 1000.0
	return "hot" if now < hot_until else ("warm" if now < hot_until + WARM_SECONDS else "cold")


## On the cup warmer (top of the espresso machine) a drink keeps hot.
func on_warmer() -> bool:
	return spot != null and spot.get_parent() != null and spot.get_parent().name == "CupWarmer"


func _make_steam() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Steam"
	p.amount = 14
	p.lifetime = 2.6
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.07
	p.gravity = Vector3(0, 0.025, 0)
	p.damping_min = 0.01
	p.damping_max = 0.03
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.018
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 0.06))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.05)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	m.albedo_texture = _soft_dot()
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static var _dot: Texture2D


## Soft round puff texture (white, fading to the edge).
static func _soft_dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot


## Height of the item's meshes above its base (for necks, rims, pour points).
func height() -> float:
	if _height < 0.0:
		var h := 0.05
		for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if mi.name in ["Liquid", "DrinkSurface"]:
				continue
			h = maxf(h, (mi.transform * mi.get_aabb()).end.y)
		_height = h
	return _height


var _height := -1.0
