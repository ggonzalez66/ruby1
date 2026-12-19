extends SceneTree

# Mide el tiempo por cuadro del mundo del sol (con dibujo activo), entrando como en la run real
# (RunState activo) y corriendo un rato, para ver si el costo crece con el tiempo.
# RUBY1_SKIP_COUNTDOWN=1 godot --path . --disable-vsync --max-fps 0 -s res://tools/profile_sun_world.gd

func _initialize() -> void:
	call_deferred("run")

func sample(label: String) -> void:
	var times: Array = []
	var last := Time.get_ticks_usec()
	for _i in range(120):
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print("PERFIL %s mediana %.2f ms  p90 %.2f ms  nodos %d" % [label, times[60], times[108], get_node_count()])

func run() -> void:
	load("res://sun_race.gd").storage_dir = "user://profile_records"
	root.size = Vector2i(1152, 648)
	var state: Node = root.get_node("RunState")
	if OS.get_environment("RUBY1_PROFILE_RUN") == "1":
		state.start_run(7)
		state.go_to_parkour()
		for _i in range(200):
			await process_frame
			if current_scene != null and current_scene.scene_file_path == "res://sun_world.tscn":
				break
	else:
		change_scene_to_file("res://sun_world.tscn")
	for _i in range(60):
		await process_frame
	var hero: CharacterBody2D = get_first_node_in_group(&"player")
	await sample("inicio")
	for spot in [Vector2(3000, -2), Vector2(6000, -582), Vector2(9300, -802), Vector2(13200, -222)]:
		hero.global_position = spot
		hero.velocity = Vector2.ZERO
		for _i in range(30):
			await process_frame
		await sample("x=%d" % int(spot.x))
	# Corre un rato por la recta (caídas incluidas) y vuelve a medir.
	hero.global_position = Vector2(300, -2)
	Input.action_press("move_right")
	Input.action_press("dash")
	for _i in range(900):
		await process_frame
	Input.action_release("move_right")
	Input.action_release("dash")
	await sample("tras 15 s corriendo")
	quit()
