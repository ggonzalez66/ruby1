extends SceneTree

const SKIN := preload("res://enemy_skin.gd")
const TYPES := ["chaser", "shield_bearer", "rifleman", "sentinel", "hawk", "hound", "restorer", "stinger", "mecha"]

func _initialize() -> void:
	var errors := 0
	for art in TYPES:
		var visual := Node2D.new()
		var body := Polygon2D.new()
		visual.add_child(body)
		var original: Texture2D = load("res://assets/sprites/enemies/%s.png" % art)
		var skin := SKIN.new().dress(visual, body, art, [body], body, 16.0)
		var expected := original.resource_path if art == "mecha" else "res://assets/sprites/enemies/forge_v3/%s.png" % art
		var ok := skin.texture.resource_path == expected and skin.texture.get_size() == original.get_size()
		ok = ok and skin.offset == Vector2(0, -original.get_height() * 0.5) and skin.position.y == 16.0
		ok = ok and not body.visible and skin.scale.is_equal_approx(Vector2.ONE / 3.0)
		body.rotation = 0.25
		body.color = Color.RED
		skin._process(0.0)
		ok = ok and skin.scale.y > skin.scale.x and skin.modulate.g == 0.0
		if not ok:
			print("FALLO ", art, " ", skin.texture.resource_path)
			errors += 1
		visual.free()
	print("RESULTADO pieles: ", errors, " errores")
	quit(int(errors > 0))
