extends SceneTree
# Con renderer: CAPTURE_DIR=/tmp godot --path . -s res://tools/art/capture_forge.gd
const TYPES := ["chaser_dummy", "shield_bearer", "rifleman", "hound", "hawk", "sentinel", "restorer", "stinger"]

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	root.size = Vector2i(1152, 648)
	root.content_scale_size = root.size
	RenderingServer.set_default_clear_color(Color("283044"))
	var lineup := Node2D.new()
	root.add_child(lineup)
	lineup.scale = Vector2.ONE * 3
	for i in TYPES.size():
		var enemy: Area2D = load("res://%s.gd" % TYPES[i]).new()
		enemy.position = Vector2(48 + 96 * (i % 4), 94 if i < 4 else 165)
		lineup.add_child(enemy)
		enemy.set_physics_process(false)
	for side in [1, -1]:
		for enemy in lineup.get_children():
			enemy.visual.scale.x = absf(enemy.visual.scale.x) * side
		await process_frame
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("CAPTURE_DIR").path_join("forge_%d.png" % side)
		if root.get_texture().get_image().save_png(path) != OK:
			quit(1)
			return
		print(path)
	# Segunda toma: solo texturas, sin rubíes ni armas de polígonos.
	for enemy in lineup.get_children():
		for child in enemy.visual.get_children():
			child.visible = child.get_script() == preload("res://enemy_skin.gd")
		enemy.visual.scale.x = absf(enemy.visual.scale.x)
		for child in enemy.get_children():
			if child is CanvasItem and child != enemy.visual:
				child.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var sample := OS.get_environment("CAPTURE_DIR").path_join("forge_skins.png")
	quit(int(root.get_texture().get_image().save_png(sample) != OK))
