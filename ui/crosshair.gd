class_name Crosshair
extends Control
## Small dot in the screen centre that grows into a ring over interactables.

@export var color := Color(1, 1, 1, 0.85)
@export var active_color := Color(1, 0.82, 0.45, 1)
@export var dot_radius := 2.5
@export var ring_radius := 9.0

var active := false:
	set(value):
		if active != value:
			active = value
			var tw := create_tween()
			tw.tween_property(self, "_t", 1.0 if value else 0.0, 0.12)

var _t := 0.0:
	set(value):
		_t = value
		queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var col := color.lerp(active_color, _t)
	# Dark halo keeps the dot visible on bright marble.
	draw_circle(c, dot_radius + 1.0, Color(0, 0, 0, 0.35 * col.a))
	draw_circle(c, dot_radius, col)
	if _t > 0.01:
		draw_arc(c, lerpf(dot_radius, ring_radius, _t), 0.0, TAU, 32, Color(col, _t), 2.0, true)
