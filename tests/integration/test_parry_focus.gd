extends SceneTree

func _initialize() -> void:
	call_deferred("run")
	create_timer(18.0, true, false, true).timeout.connect(func(): quit(1))

func run() -> void:
	var state = root.get_node("RunState")
	var upgrades = root.get_node("Upgrades")
	state.start_run(427)
	state.current = Vector2i(3, 1)
	change_scene_to_file("res://factory_outdoor.tscn")
	await scene_changed
	await physics_frame
	var player = current_scene.get_node("Playerr")
	var guard = current_scene.get_node("RunDirector").enemies[0]
	upgrades.focus = 0
	player._start_roar()
	player.take_damage(1, guard.global_position, guard)
	assert(upgrades.focus == 10, "El parry debe recargar medio lanzamiento")
	player.on_projectile_reflected(true)
	assert(upgrades.focus == 10, "Una ráfaga no debe multiplicar el premio")
	player._end_roar()
	player._start_roar()
	player.on_projectile_reflected(false)
	assert(upgrades.focus == 10)
	player.on_projectile_reflected(true)
	assert(upgrades.focus == 20)
	state.abort_run()
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.6).timeout
	print("RESULTADO: parry, reflexión y límite por rugido OK")
	quit()
