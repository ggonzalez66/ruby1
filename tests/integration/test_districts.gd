extends SceneTree

func _initialize() -> void:
	call_deferred("run")
	create_timer(18.0, true, false, true).timeout.connect(func(): quit(1))

func run() -> void:
	var state = root.get_node("RunState")
	if not state.has_method("inside_city"):
		printerr("Falta frontera de la Ciudad Negra")
		quit(1)
		return
	state.start_run(223)
	var names := {}
	for cell in state.cells:
		assert(state.inside_city(cell) == (cell.y >= state.CITY_ROW))
		if state.zone(cell.y) in range(1, 6):
			names[state.district(cell)] = true
	assert(names.size() == 5)
	assert(state.inside_city(state.TOWER_CELL))
	for phase in [0, 1]:
		var seen := {}
		for i in range(state.FIGHT_VARIANTS[phase].size()):
			state._pick_fight_layout()
			seen[state.fight_scene(phase)] = true
		assert(seen.size() == state.FIGHT_VARIANTS[phase].size(), "Se repitió una sala antes de agotar el mazo")
	var board = load("res://run_map.tscn").instantiate()
	root.add_child(board)
	board.selected = Vector2i(3, 5)
	board._refresh_ui()
	assert("Ciudad Negra" in board.selection_label.text, "El mapa no avisa del cruce")
	state.current = Vector2i(3, 6)
	board.selected = Vector2i(3, 7)
	state.cells[board.selected] = state.FIGHT
	board._refresh_ui()
	assert("Reparador" in board.selection_label.text, "Avisar quién protege la fundición")
	board.queue_free()
	await process_frame
	# Una fila representativa de cada distrito (las ocho filas se reparten entre cinco distritos).
	for row in [1, 3, 4, 5, 7]:
		var zone: int = state.zone(row)
		state.current = Vector2i(3, row)
		change_scene_to_file("res://factory_outdoor.tscn")
		await scene_changed
		await physics_frame
		var director = current_scene.get_node("RunDirector")
		assert(current_scene.has_node("DistrictSky"), "Falta paisaje del distrito")
		assert(director.enemies.size() == 5)
		assert(director.banner.position.y < 125, "El título tapa el tutorial")
		assert((current_scene.get_node("Ground").style == 5) == (zone >= 4))
		var scripts := []
		for enemy in director.enemies:
			scripts.append(enemy.get_script().resource_path.get_file())
		var signature := ["", "chaser_dummy.gd", "stinger.gd", "hound.gd", "shield_bearer.gd", "restorer.gd"]
		assert(signature[zone] in scripts, str(scripts))
	state.abort_run()
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.6).timeout
	print("RESULTADO: frontera y biomas OK")
	quit()
