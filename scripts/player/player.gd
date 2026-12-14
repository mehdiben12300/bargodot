class_name Player
extends CharacterBody3D
## First-person controller for the bar.
##
## Movement model originally adapted from opencity's on-foot player (MIT,
## Charan Raj Kandula): gravity + move_toward acceleration towards a target
## velocity. Tuned for a realistic feel: brisk walking pace, a little weight when
## starting/stopping, step-synced head bob with side sway, a slight lean when
## strafing, and a small FOV kick while sprinting.

@export_group("Movement")
## Indoor walk (m/s). Real people walk ~1.4 m/s; a little quicker feels right in a game.
@export var walk_speed := 2.6
## Light jog/hurry behind the bar (m/s).
@export var sprint_speed := 4.2
## Backwards and sideways are slower than forwards, like real walking.
@export_range(0.3, 1.0) var backward_factor := 0.7
@export_range(0.3, 1.0) var strafe_factor := 0.85
## m/s² when speeding up. ~0.3 s to full walking speed.
@export var acceleration := 11.0
## m/s² when letting go of the keys. Slightly quicker than speeding up.
@export var deceleration := 14.0

@export_group("Look")
## Vertical field of view in degrees (Godot keeps height fixed, so 70° vertical
## is ~100° horizontal on 16:9). 65-75 feels natural for first person.
@export_range(50.0, 90.0) var base_fov := 70.0:
	set(value):
		base_fov = value
		if camera:
			camera.fov = value
## Extra FOV while sprinting (0 to disable).
@export_range(0.0, 15.0) var sprint_fov_boost := 5.0
## Radians per pixel of mouse motion.
@export var mouse_sensitivity := 0.0022
@export_range(10.0, 89.0) var max_pitch_degrees := 85.0

@export_group("Head bob")
@export var head_bob_enabled := true
## Metres per footstep. Bob dips once per step, sways once per stride (2 steps).
@export var step_length := 0.75
## Up/down bob in metres at walking speed (scales up when sprinting).
@export var bob_vertical := 0.03
## Side-to-side sway in metres.
@export var bob_horizontal := 0.015
## Camera lean in degrees when strafing.
@export var strafe_tilt_degrees := 1.2

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var hands: Hands = $Head/Camera3D/Hands
@onready var interactor: Interactor = $Head/Camera3D/Interactor

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _camera_rest := Vector3.ZERO
var _bob_phase := 0.0
var _bob_weight := 0.0
## True while a window (bag, cash register) is open: no walking or looking.
var ui_open := false
## True during a timed action at a spot (writing an order): can look, not walk.
var frozen := false
var _last_step_sign := 1.0
## Camera leaning in to a device (register screen, recipe book): see focus_on().
var _focused := false
var _focus_tween: Tween


func _ready() -> void:
	add_to_group("player")
	_camera_rest = camera.position
	camera.fov = base_fov
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Called by the bag / register windows when they open or close.
func set_ui_open(open: bool) -> void:
	ui_open = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


## Smoothly turns to look at `point` and leans the camera in towards it (a bit
## of zoom too), then calls `then` - used before a screen opens (register,
## recipe book). release_focus() eases back when the screen closes.
func focus_on(point: Vector3, then: Callable = Callable(), duration := 0.45) -> void:
	if _focus_tween:
		_focus_tween.kill()
	_focused = true
	ui_open = true  # no walking or looking while the camera moves
	var eye := camera.global_position
	var flat := Vector3(point.x - eye.x, 0.0, point.z - eye.z)
	var dist := Vector3(point - eye).length()
	var yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.05 else rotation.y
	var pitch := clampf(atan2(point.y - eye.y, flat.length()), -deg_to_rad(max_pitch_degrees), deg_to_rad(max_pitch_degrees))
	var lean := minf(0.4, maxf(0.0, dist - 0.45) * 0.5)  # metres forward, never closer than ~45 cm
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(a: float) -> void: rotation.y = a, rotation.y, rotation.y + wrapf(yaw - rotation.y, -PI, PI), duration)
	tw.tween_property(head, "rotation:x", pitch, duration)
	tw.tween_property(camera, "position", _camera_rest + Vector3(0, 0, -lean), duration)
	tw.tween_property(camera, "rotation:z", 0.0, duration)
	tw.tween_property(camera, "fov", base_fov - 8.0, duration)
	_focus_tween = tw
	await tw.finished
	if _focus_tween == tw and then.is_valid():
		then.call()


func release_focus(duration := 0.35) -> void:
	if not _focused:
		return
	_focused = false
	if _focus_tween:
		_focus_tween.kill()
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(camera, "position", _camera_rest, duration)
	tw.tween_property(camera, "fov", base_fov, duration)
	_focus_tween = tw


func is_focusing() -> bool:
	return _focused


func _unhandled_input(event: InputEvent) -> void:
	if ui_open:
		return
	if event.is_action_pressed("release_mouse") and get_tree().get_first_node_in_group(&"pause_menu") == null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Click back into the game to recapture the mouse.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_head_bob"):
		head_bob_enabled = not head_bob_enabled
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		rotate_y(-motion.relative.x * mouse_sensitivity)
		head.rotation.x = clampf(
			head.rotation.x - motion.relative.y * mouse_sensitivity,
			-deg_to_rad(max_pitch_degrees), deg_to_rad(max_pitch_degrees))


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input := Vector2.ZERO if (ui_open or frozen) else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Sprinting only makes sense going forwards, and never with drinks on a tray.
	var sprinting := Input.is_action_pressed("sprint") and input.y < -0.1 and not hands.carrying_loaded_tray()
	if hands.carrying_loaded_tray() and input != Vector2.ZERO:
		input *= 0.85  # careful steps
	var speed := sprint_speed if sprinting else walk_speed
	# Per-axis speed: slower backwards and sideways.
	var local := Vector3(input.x * strafe_factor, 0.0, input.y * (backward_factor if input.y > 0.0 else 1.0))
	var target := (transform.basis * local) * speed

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var rate := acceleration if input != Vector2.ZERO else deceleration
	if not is_on_floor():
		rate *= 0.2  # little control in the air
	horizontal = horizontal.move_toward(target, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	move_and_slide()

	var ground_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	_update_camera(delta, ground_speed, input, sprinting)


func _update_camera(delta: float, ground_speed: float, input: Vector2, sprinting: bool) -> void:
	if _focused or (_focus_tween and _focus_tween.is_running()):
		return  # the focus tween owns the camera
	# --- Head bob: fades in/out with speed instead of snapping.
	var moving := is_on_floor() and ground_speed > 0.3
	_bob_weight = move_toward(_bob_weight, 1.0 if (moving and head_bob_enabled) else 0.0, delta * 4.0)
	if moving:
		_bob_phase = fmod(_bob_phase + ground_speed * delta / (step_length * 2.0) * TAU, TAU)
		# A footstep each time the bob reaches its low point (sin changes sign).
		var s := signf(cos(_bob_phase))
		if s != _last_step_sign:
			_last_step_sign = s
			Snd.play(&"footstep", global_position, linear_to_db(clampf(ground_speed / walk_speed, 0.4, 1.4)), 0.12)
	var intensity := clampf(ground_speed / walk_speed, 0.0, 1.6) * _bob_weight
	var offset := Vector3(
		cos(_bob_phase) * bob_horizontal,
		-absf(sin(_bob_phase)) * bob_vertical * 2.0 + bob_vertical,  # dips on each footfall
		0.0) * intensity
	camera.position = camera.position.lerp(_camera_rest + offset, minf(1.0, delta * 18.0))

	# --- Slight lean into strafes.
	var tilt := -input.x * deg_to_rad(strafe_tilt_degrees) if head_bob_enabled else 0.0
	camera.rotation.z = lerp_angle(camera.rotation.z, tilt, minf(1.0, delta * 6.0))

	# --- Sprint FOV kick.
	var fov_target := base_fov + (sprint_fov_boost if sprinting and ground_speed > walk_speed else 0.0)
	camera.fov = lerpf(camera.fov, fov_target, minf(1.0, delta * 6.0))
