extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node("RunState")
	state.start_run(223)
	for row in range(6):
		if row == 0:
			state.current = Vector2i(3, 3)
			change_scene_to_file("res://run_map.tscn")
		else:
			state.current = Vector2i(3, row)
			change_scene_to_file("res://factory_outdoor.tscn")
		await scene_changed
		if row == 0:
			current_scene.selected = Vector2i(3, 4)
			current_scene._refresh_ui()
		await create_timer(0.45).timeout
		await RenderingServer.frame_post_draw
		var path := "user://district%d.png" % row
		var err := root.get_texture().get_image().save_png(path)
		if err != OK:
			push_error("No se pudo guardar %s: %s" % [path, error_string(err)])
			quit(1)
			return
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.4).timeout
	quit()
