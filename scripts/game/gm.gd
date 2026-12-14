class_name Gm
## Static shortcuts to the "Game" and "Music" autoloads that work from any script
## (also ones compiled before autoloads exist, e.g. under a test runner).


static func g() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Game") if tree else null


static func music() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(^"Music") if tree else null
