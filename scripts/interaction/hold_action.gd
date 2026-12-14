class_name HoldAction
## Shared helpers for "hold E" chores (wiping a table, mopping a spill): the
## waiter needs the bar cloth in the bag and both hands free.

const CLOTH := "res://resources/items/cloth.tres"


static func blocker(player: Node) -> String:
	var hands: Hands = (player as Player).hands if player is Player else null
	if hands == null:
		return "?"
	if hands.is_holding():
		return "Put down what you're holding first"
	var bag := player.get_tree().get_first_node_in_group(&"player_inventory") as Inventory
	var cloth := load(CLOTH) as ItemData
	if bag and cloth and bag.get_item_count(cloth) == 0:
		return "You need the bar cloth (in your bag)"
	return ""


static var _crumbs: Texture2D


## Crumbs, sugar and coffee rings left on a table (a decal texture).
static func crumbs_texture() -> Texture2D:
	if _crumbs == null:
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		# Coffee rings.
		for r in 3:
			var c := Vector2(rng.randf_range(60, 196), rng.randf_range(60, 196))
			var rad := rng.randf_range(16, 24)
			for a in 720:
				var ang := TAU * a / 720.0
				for w in 3:
					var p := c + Vector2(cos(ang), sin(ang)) * (rad + w)
					if p.x >= 0 and p.y >= 0 and p.x < 256 and p.y < 256:
						img.set_pixelv(Vector2i(p), Color(0.35, 0.2, 0.1, rng.randf_range(0.25, 0.55)))
		# Crumbs and sugar grains.
		for i in 220:
			var p := Vector2i(rng.randi_range(10, 245), rng.randi_range(10, 245))
			var col := Color(0.95, 0.93, 0.88, 0.9) if rng.randf() < 0.4 else Color(0.62, 0.45, 0.25, 0.9)
			img.set_pixelv(p, col)
			if rng.randf() < 0.5:
				img.set_pixelv(p + Vector2i(1, 0), col)
		img.generate_mipmaps()
		_crumbs = ImageTexture.create_from_image(img)
	return _crumbs
