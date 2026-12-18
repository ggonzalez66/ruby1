extends SceneTree

# Capturas del rework de speedrun: mapa de ocho filas, recinto con extractor, compuerta rota, peligros,
# arena con pisos y el aviso de machacado. Guarda PNG en RUBY1_CAPTURE_DIR (o user://).

func _initialize() -> void:
	call_deferred("run")

func shot(name: String) -> void:
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("RUBY1_CAPTURE_DIR")
	var path := (folder if not folder.is_empty() else "user://") + "/speedrun_%s.png" % name
	root.get_texture().get_image().save_png(path)
	print("CAPTURA ", path)

func focus(point: Vector2) -> void:
	var player: Node2D = get_first_node_in_group(&"player")
	player.global_position = point
	player.set_physics_process(false)
	for enemy in get_nodes_in_group(&"ruby_enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED

func run() -> void:
	root.size = Vector2i(1152, 648)
	var state = root.get_node("RunState")
	state.start_run(223)
	change_scene_to_file("res://run_map.tscn")
	await scene_changed
	await shot("map")
	state.current = Vector2i(3, 2)
	change_scene_to_file("res://factory_outdoor.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	var director: Node = get_first_node_in_group(&"gauntlet_director")
	var slot: Node2D = director.extractors[0]
	focus(slot.global_position + Vector2(-330, -2))
	await shot("extractor")
	var gate: Node = get_nodes_in_group(&"breakable_gates").filter(func(g): return absf(g.global_position.x - slot.global_position.x) < 300)[0]
	gate.smash(1)
	await create_timer(0.12).timeout
	await shot("gate_smash")
	var hazards: Array = get_nodes_in_group(&"factory_hazards")
	var high: Node2D = hazards.filter(func(h): return h.kind == "laser")[0]
	focus(high.global_position + Vector2(-250, -2))
	await shot("high_route")
	change_scene_to_file("res://factory_indoor.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	var crusher: Node2D = get_nodes_in_group(&"factory_hazards").filter(func(h): return h.kind == "crusher")[0]
	focus(crusher.global_position + Vector2(-200, -2))
	await shot("indoor")
	change_scene_to_file("res://factory_boss.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	focus(Vector2(1900, -910))
	var camera := get_first_node_in_group(&"player").get_viewport().get_camera_2d()
	if camera != null:
		camera.zoom = Vector2(0.45, 0.45)
	await shot("arena")
	var prompt: Node2D = load("res://mash_prompt.gd").new()
	current_scene.add_child(prompt)
	prompt.global_position = Vector2(1900, -1010)
	prompt.hits = 3
	prompt.progress = 0.4
	if camera != null:
		camera.zoom = Vector2.ONE
	await shot("mash")
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.3).timeout
	quit()
