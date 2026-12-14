class_name WaiterHand
extends Node3D
## One visible first-person hand of the waiter (white shirt sleeve + skinned hand).
## Relaxed at the bottom of the view when empty; wraps around the item it holds.
##
## The hand meshes are the humanoid hands from Godot's OpenXR hand tracking demo
## (godot-demo-projects, MIT). Their rest pose is a "handshake": palm towards -X
## (right hand) / +X (left hand), thumb up, fingers forward (-Z). Fingers curl
## towards the palm around each bone's local X axis.

@export_enum("Right", "Left") var side := 0
## Where the hand rests when empty, relative to its anchor (the held item's base).
@export var idle_offset := Vector3(0.0, 0.05, 0.05)
## Relaxed: fingers forward and a little down, palm turned towards the floor.
@export var idle_rotation_degrees := Vector3(-12, 8, 62)
## Gap between the palm and the side of a held item.
@export var palm_gap := 0.012
## How fast the hand moves between poses (higher = snappier).
@export var blend_speed := 12.0

const HAND_SCENES := [
	preload("res://assets/models/characters/hands/RightHandHumanoid.gltf"),
	preload("res://assets/models/characters/hands/LeftHandHumanoid.gltf"),
]
const FINGERS := ["Index", "Middle", "Ring", "Little"]
## Curl in degrees per finger joint: [relaxed, full grip].
const CURL := {"Proximal": [12.0, 62.0], "Intermediate": [14.0, 70.0], "Distal": [8.0, 45.0]}
const THUMB_CURL := {"Proximal": [0.0, 25.0], "Distal": [5.0, 35.0]}

var _anchor: Node3D
var _skeleton: Skeleton3D
var _target := Transform3D.IDENTITY
var _curl_target := 0.0
var _curl := 0.0
var _bones: Array = []  # [bone index, rest rotation, relaxed deg, grip deg]


func setup(anchor: Node3D) -> void:
	_anchor = anchor
	var hand := (HAND_SCENES[side] as PackedScene).instantiate() as Node3D
	add_child(hand)
	_skeleton = hand.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for mi: MeshInstance3D in hand.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_sleeve()
	var prefix := "Right" if side == 0 else "Left"
	for f in FINGERS:
		for joint in CURL:
			_add_bone(prefix + f + joint, CURL[joint])
	for joint in THUMB_CURL:
		_add_bone(prefix + "Thumb" + joint, THUMB_CURL[joint])
	relax()
	transform = _anchor.transform * _target
	_apply_curl()


func _add_bone(bone_name: String, degrees: Array) -> void:
	var b := _skeleton.find_bone(bone_name)
	if b != -1:
		_bones.append([b, _skeleton.get_bone_rest(b).basis.get_rotation_quaternion(), degrees[0], degrees[1]])


## White shirt sleeve from the wrist back towards the camera, with a cuff.
func _add_sleeve() -> void:
	var shirt := StandardMaterial3D.new()
	shirt.albedo_color = Color(0.74, 0.74, 0.72)
	shirt.roughness = 0.85
	var cuff := shirt.duplicate() as StandardMaterial3D
	cuff.albedo_color = Color(0.66, 0.66, 0.64)
	var sleeve := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.042
	cyl.height = 0.45
	cyl.material = shirt
	sleeve.mesh = cyl
	# Cylinder axis is Y; lay it along +Z (towards the camera), starting at the wrist.
	sleeve.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, 0.035 + 0.225))
	var band := MeshInstance3D.new()
	var ring := CylinderMesh.new()
	ring.top_radius = 0.035
	ring.bottom_radius = 0.035
	ring.height = 0.03
	ring.material = cuff
	band.mesh = ring
	band.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, 0.045))
	for m: MeshInstance3D in [sleeve, band]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


## Empty hand: lowered, fingers relaxed.
func relax() -> void:
	_follow = null
	var o := idle_offset
	if side == 1:
		o.x = -o.x
	var r := idle_rotation_degrees
	if side == 1:
		r = Vector3(r.x, -r.y, -r.z)  # mirror for the left hand
	_target = Transform3D(Basis.from_euler(r * PI / 180.0), o)
	_curl_target = 0.0


## Hold `item`: palm against its side at about a third of its height
## (a tray rests on the flat, upturned palm).
func grip(item: HoldableItem) -> void:
	if item is Tray:
		_follow = item
		_curl_target = 0.12
		return
	_follow = null
	var bb := _item_bounds(item)
	var radius := maxf(bb.size.x, bb.size.z) * 0.5
	var height := bb.size.y
	var x := radius + palm_gap
	_target = Transform3D(Basis.IDENTITY, Vector3(x if side == 0 else -x, height * 0.33, 0.012))
	# Thin glasses get a tighter fist than wide bottles.
	_curl_target = clampf(0.045 / maxf(radius, 0.001), 0.55, 1.0)


## Palm turned up, fingers forward, slightly open (carrying a tray).
func _palm_up(offset: Vector3) -> void:
	var roll := PI / 2 if side == 1 else -PI / 2
	_target = Transform3D(Basis(Vector3.BACK, roll), offset)
	_curl_target = 0.15


## Holding the order pad (left hand): palm up under it.
func grip_flat(pad: Node3D) -> void:
	_palm_up(pad.position + Vector3(0, -0.012, 0.02))
	_curl_target = 0.35


## Holding the pen (right hand) like writing.
func grip_pen(pen: Node3D) -> void:
	_target = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-40), deg_to_rad(10), deg_to_rad(55))), pen.position + Vector3(0.03, -0.04, 0.03))
	_curl_target = 0.85


var _reach := 0.0
## A held tray the hand stays under (world-space follow), or null.
var _follow: Tray


## A quick reach forward and back (picking something up, putting it down).
func reach() -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "_reach", 1.0, 0.09).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_reach", 0.0, 0.22).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	if _anchor == null:
		return
	var k := 1.0 - exp(-blend_speed * delta)
	if is_instance_valid(_follow):
		# Under the tray: follow it in world space (it stays level as you look around).
		global_transform = global_transform.interpolate_with(_follow.global_transform * _follow.palm_pose(), minf(1.0, k * 1.6))
	else:
		var reach_offset := Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -0.07) * _reach)
		transform = transform.interpolate_with(reach_offset * _anchor.transform * _target, k)
	_curl = lerpf(_curl, _curl_target, k)
	_apply_curl()


func _apply_curl() -> void:
	for b in _bones:
		var deg: float = lerpf(b[2], b[3], _curl)
		_skeleton.set_bone_pose_rotation(b[0], (b[1] as Quaternion) * Quaternion(Vector3.RIGHT, deg_to_rad(deg)))


## Item bounds in the item's own space (origin = base centre).
func _item_bounds(item: HoldableItem) -> AABB:
	var out := AABB(Vector3(-0.03, 0, -0.03), Vector3(0.06, 0.1, 0.06))
	var first := true
	for mi: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
		var bb := mi.transform * mi.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out


## Flat hand pressing down on something (the cloth while wiping).
func grip_down(n: Node3D) -> void:
	var roll := PI / 2 if side == 0 else -PI / 2
	_follow = null
	_target = Transform3D(Basis(Vector3.BACK, roll), n.position + Vector3(0, 0.022, 0.03))
	_curl_target = 0.2
