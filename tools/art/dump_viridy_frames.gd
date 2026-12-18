extends SceneTree
## Lista los frames de Viridy que usa el juego: una línea "R|animación|frame|res://hoja|x|y|ancho|alto".
## Uso: godot --headless --path . -s tools/art/dump_viridy_frames.gd

func _initialize() -> void:
	var player: Node = load("res://playerr.tscn").instantiate()
	root.add_child(player)
	await process_frame
	var sprite := player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	var frames := sprite.sprite_frames
	for animation in frames.get_animation_names():
		for index in frames.get_frame_count(animation):
			var texture := frames.get_frame_texture(animation, index)
			if texture is AtlasTexture:
				var r: Rect2 = texture.region
				print("R|%s|%d|%s|%d|%d|%d|%d" % [animation, index, texture.atlas.resource_path, r.position.x, r.position.y, r.size.x, r.size.y])
			else:
				print("R|%s|%d|%s|0|0|%d|%d" % [animation, index, texture.resource_path, texture.get_width(), texture.get_height()])
	quit()
