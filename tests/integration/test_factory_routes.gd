extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var state = root.get_node("RunState")
	state.start_run(314)
	for phase in range(2):
		if state.FIGHT_VARIANTS[phase].size() < 6:
			printerr("FAIL: faltan variantes de fábrica")
			quit(1)
			return
		for path in state.FIGHT_VARIANTS[phase]:
			state.current = Vector2i(3, 4)
			state.health = 41
			change_scene_to_file(path)
			await scene_changed
			await physics_frame
			assert(state.in_run_scene(current_scene))
			assert(current_scene.get_node("Playerr").current_health == 41)
			assert(current_scene.get_node("RunDirector").enemies.size() >= 4)
			assert(state.fight_phase_of(path) == phase)
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.6).timeout
	print("RESULTADO: fábricas y persistencia de vida OK")
	quit()
