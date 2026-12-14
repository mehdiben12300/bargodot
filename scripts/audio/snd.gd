class_name Snd
## Static shortcut to the "Sfx" autoload that works from any script, including
## ones compiled before autoloads exist (tools, tests):
##   Snd.play(&"cup", global_position)
##   var p := Snd.play(&"espresso_shot", pos)  ...  Snd.stop(p)


static func _bus() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Sfx") if tree else null


static func play(name: StringName, at: Variant = null, volume_db := 0.0, pitch_jitter := 0.06) -> Node:
	var bus := _bus()
	return bus.play(name, at, volume_db, pitch_jitter) if bus else null


static func stop(p: Node, fade := 0.25) -> void:
	var bus := _bus()
	if bus:
		bus.stop(p, fade)
