class_name Guest
extends Node3D
## One guest: an animated mannequin (Quaternius Universal Animation Library,
## CC0, from opencity in git-resources) who walks in through the front door,
## finds their chair, sits, talks, orders, drinks, pays and walks out.
## The Service autoload decides *what* happens; the guest only acts it out.
##
## Movement follows a navigation path (GuestNav) at a natural walking pace and
## turns smoothly; footsteps are timed to the walk cycle. Looking at a guest
## and pressing E is the same as using their table (take the order, pay...).

signal seated
signal gone

const MODEL := preload("res://assets/models/characters/guest/UAL1_Standard.glb")
const WALK_SPEED := 1.25        # m/s, matches the Walk clip's stride
const TURN_SPEED := 7.0
const SEAT_DROP := 0.0          # fine-tune if the seated pose floats/sinks
const PEOPLE_FORWARD := 0.06    # GuestLook bodies sit this far forward of the mannequin

enum Phase { WALKING_IN, SITTING_DOWN, SEATED, STANDING_UP, WALKING_OUT }

var table := 0
var phase := Phase.WALKING_IN
## {pos: Vector3 (seat, floor level), yaw: float (facing the table), approach: Vector3, sit: bool}
var seat: Dictionary = {}
var guest_name := "Guest"
## "regular", "in a hurry", "food critic"... ("" = an ordinary guest).
var kind_label := ""

var _model: Node3D
var _anim: AnimationPlayer
var _path: PackedVector3Array = []
var _path_i := 0
var _on_arrive: Callable
var _bubble: Label3D
var _icon: Label3D
var _bubble_until := 0.0
var _step_timer := 0.0
var _talk_until := 0.0
var _body: Area3D
var _idle_clip := &"Idle"


func _ready() -> void:
	add_to_group(&"guests")
	_model = MODEL.instantiate() as Node3D
	add_child(_model)
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in [&"Walk", &"Idle", &"Idle_Talking", &"Sitting_Idle", &"Sitting_Talking"]:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_dress()
	_bubble = _label(2.05, 30, Color(1, 1, 1))
	_icon = _label(1.95, 56, Color(1.0, 0.82, 0.4))
	_body = GuestBody.new()
	_body.guest = self
	_body.name = "Body"
	add_child(_body)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.5
	cs.shape = cap
	cs.position.y = 0.9
	_body.add_child(cs)
	_play(&"Walk")


## A real person (GuestLook: face, hair, clothes) if the character pack is
## there; otherwise random clothes colours on the mannequin.
func _dress() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if GuestLook.apply(_model, rng, GuestLook.body_for(guest_name)):
		var hs := rng.randf_range(0.95, 1.05)
		# These bodies are broader than the mannequin: a little slimmer front to
		# back and a few cm forward, so the chair back doesn't show through.
		_model.scale = Vector3(hs * 0.97, hs, hs * 0.9)
		_model.position.z = PEOPLE_FORWARD
		return
	var palette := [Color(0.18, 0.24, 0.38), Color(0.45, 0.12, 0.12), Color(0.2, 0.35, 0.25), Color(0.55, 0.48, 0.38),
		Color(0.12, 0.12, 0.14), Color(0.62, 0.62, 0.66), Color(0.42, 0.3, 0.5), Color(0.7, 0.45, 0.2)]
	var skin := [Color(0.96, 0.8, 0.68), Color(0.85, 0.65, 0.5), Color(0.62, 0.43, 0.3), Color(0.42, 0.28, 0.2)]
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var base := mi.get_active_material(s)
			if base is StandardMaterial3D:
				var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = (palette[rng.randi() % palette.size()] if s == 0 else skin[rng.randi() % skin.size()])
				mi.set_surface_override_material(s, m)
	var h := rng.randf_range(0.94, 1.06)
	_model.scale = Vector3(h, h, h)


func _label(height: float, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = size
	l.pixel_size = 0.0022
	l.outline_size = 10
	l.modulate = color
	l.position.y = height
	l.no_depth_test = false
	l.fixed_size = false
	l.width = 520
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.visible = false
	add_child(l)
	return l


# --- Commands from Service ------------------------------------------------------

## Walk along `path` (world points) to `seat`, then sit down.
func walk_to_seat(path: PackedVector3Array, seat_info: Dictionary) -> void:
	seat = seat_info
	phase = Phase.WALKING_IN
	_walk(path, _sit_down)


## Get up and walk out along `path`; frees itself at the door.
func leave(path_builder: Callable) -> void:
	if phase == Phase.WALKING_OUT:
		return
	icon("")
	if phase == Phase.SEATED and seat.get("sit", true):
		phase = Phase.STANDING_UP
		_play(&"Sitting_Exit", 0.2)
		var tw := create_tween().set_trans(Tween.TRANS_SINE)
		tw.tween_interval(0.5)
		tw.tween_property(self, "global_position", seat.approach as Vector3, 0.9)
		await get_tree().create_timer(1.5).timeout
	phase = Phase.WALKING_OUT
	var path: PackedVector3Array = path_builder.call(global_position)
	_walk(path, func() -> void:
		gone.emit()
		queue_free())


## Speech bubble above the head for `seconds`.
func say(text: String, seconds := 4.0) -> void:
	_bubble.text = text
	_bubble.visible = text != ""
	_bubble_until = _now() + seconds
	if text != "":
		talk(minf(seconds, 3.0))


## Small symbol above the head: what the guest is waiting for ("✋", "🧾"...).
func icon(text: String) -> void:
	_icon.text = text
	_icon.visible = text != "" and not _bubble.visible


## Talking animation for a while (ordering, chatting at the table).
func talk(seconds: float) -> void:
	_talk_until = _now() + seconds


func is_seated() -> bool:
	return phase == Phase.SEATED


## Name for prompts: "Giulia (regular)".
func display_name() -> String:
	return guest_name if kind_label == "" else "%s (%s)" % [guest_name, kind_label]


func is_speaking() -> bool:
	return _bubble.visible


## Turns towards the waiter for a few seconds (a seated guest only turns a bit).
func face_player() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or _model == null:
		return
	var to := player.global_position - global_position
	var want := wrapf(atan2(to.x, to.z) - rotation.y, -PI, PI)
	if phase == Phase.SEATED and seat.get("sit", true):
		want = clampf(want, -0.6, 0.6)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_model, "rotation:y", want, 0.4)
	tw.tween_interval(4.0)
	tw.tween_property(_model, "rotation:y", 0.0, 0.6)


# --- Walking ----------------------------------------------------------------------

func _walk(path: PackedVector3Array, on_arrive: Callable) -> void:
	_path = path
	_path_i = 0
	_on_arrive = on_arrive
	_play(&"Walk")


func _process(delta: float) -> void:
	var now := _now()
	if _bubble.visible and now > _bubble_until:
		_bubble.visible = false
		_icon.visible = _icon.text != ""
	if phase == Phase.WALKING_IN or phase == Phase.WALKING_OUT:
		_follow(delta)
	elif phase == Phase.SEATED:
		var want := (&"Sitting_Talking" if now < _talk_until else &"Sitting_Idle") if seat.get("sit", true) \
				else (&"Idle_Talking" if now < _talk_until else &"Idle")
		if _anim.current_animation != want:
			_play(want, 0.4)


func _follow(delta: float) -> void:
	if _path_i >= _path.size():
		if _on_arrive.is_valid():
			var cb := _on_arrive
			_on_arrive = Callable()
			cb.call()
		return
	var target := _path[_path_i]
	var to := target - global_position
	to.y = 0.0
	var dist := to.length()
	var step := WALK_SPEED * delta
	if dist <= step:
		global_position = Vector3(target.x, global_position.y, target.z)
		_path_i += 1
	else:
		global_position += to / dist * step
	if dist > 0.01:
		var yaw := atan2(to.x, to.z)
		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, TURN_SPEED * delta))
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.52
		Snd.play(&"footstep", global_position, -4.0, 0.15)


func _sit_down() -> void:
	phase = Phase.SITTING_DOWN
	var yaw: float = seat.yaw
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(a: float) -> void: rotation.y = a, rotation.y, _nearest_angle(rotation.y, yaw), 0.35)
	await tw.finished
	if seat.get("sit", true):
		_play(&"Sitting_Enter", 0.15)
		var slide := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		slide.tween_interval(0.25)
		slide.tween_property(self, "global_position", (seat.pos as Vector3) + Vector3(0, SEAT_DROP, 0), 0.8)
		await get_tree().create_timer(1.3).timeout
		_play(&"Sitting_Idle", 0.3)
	else:
		var slide := create_tween()
		slide.tween_property(self, "global_position", seat.pos as Vector3, 0.4)
		await slide.finished
		_play(&"Idle", 0.3)
	phase = Phase.SEATED
	seated.emit()


func _play(clip: StringName, blend := 0.25) -> void:
	if _anim and _anim.has_animation(clip):
		_anim.play(clip, blend)


func _nearest_angle(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
