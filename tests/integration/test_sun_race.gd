extends SceneTree

# Carrera al Ruby dentro del sol contra el León Blanco (sun_race.gd + generate_sun_world.py) y el vapor como
# jump pad (factory_hazard.gd).
var checks := 0
var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for _i in range(count):
		await physics_frame

func check(ok: bool, label: String) -> void:
	checks += 1
	fails += 0 if ok else 1
	print("  OK   " if ok else "  FAIL ", label)

func open(path: String) -> void:
	change_scene_to_file(path)
	for _i in range(60):
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == path:
			break
	await frames(10)

func player() -> CharacterBody2D:
	return get_first_node_in_group(&"player")

func _run() -> void:
	root.size = Vector2i(1152, 648)
	# Sin récords previos (en una carpeta de pruebas): la primera carrera es contra el León de referencia.
	load("res://sun_race.gd").storage_dir = "user://test_records"
	DirAccess.make_dir_recursive_absolute("user://test_records")
	var records := DirAccess.open("user://test_records")
	if records != null:
		for file in records.get_files():
			if file.begins_with("sun_race"):
				records.remove(file)
	await open("res://sun_world.tscn")
	var race: Node = current_scene.get_node("SunRace")
	var hero := player()

	print("== Circuito")
	check(race.lion_mode == "reference" and race.lion_time > 25.0 and race.lion_time < 60.0, "primera carrera: León de referencia moderado (%.1f s)" % race.lion_time)
	var checkpoints := get_nodes_in_group(&"checkpoints")
	check(checkpoints.size() >= 4 and checkpoints.all(func(c): return c.heal_fraction == 0.0), "%d checkpoints que no curan" % checkpoints.size())
	for name in ["TitleSaws", "TitleSteam", "TitleCrushers", "TitleFinal"]:
		check(current_scene.has_node(name), "tramo %s" % name)

	print("== El León corre")
	await frames(60)
	var x0: float = race.lion_feet().x
	check(race.running and race.elapsed > 0.5 and is_instance_valid(race.lion), "el reloj corre y el León está en pista")
	await frames(120)
	check(race.lion_feet().x > x0 + 400.0, "el León avanza (%.0f → %.0f)" % [x0, race.lion_feet().x])

	print("== Checkpoint: posición, no vida")
	var checkpoint: Area2D = current_scene.get_node("CheckpointSteam")
	hero.current_health = 60
	hero.global_position = checkpoint.global_position + Vector2(0, -2)
	await frames(6)
	check(hero.current_health == 60 and hero.spawn_position.distance_to(checkpoint.global_position) < 2.0, "el checkpoint guarda la posición y no cura")
	hero.global_position = Vector2(5600, -400)
	hero._respawn_player()
	await frames(2)
	check(hero.current_health == 60 and hero.global_position.distance_to(checkpoint.global_position) < 4.0, "reaparecer en el checkpoint conserva la vida (%d)" % hero.current_health)

	print("== Morir: a la salida, con el reloj corriendo")
	var before: float = race.elapsed
	var lion_before: float = race.lion_feet().x
	hero.invulnerability_timer = 0.0
	hero.take_damage(999, hero.global_position + Vector2(40, 0))
	check(hero.dead, "Viridy cae")
	# La cinemática de muerte ralentiza el tiempo: se espera a la reaparición (con tope), no un número fijo de cuadros.
	for _i in range(900):
		await frames(1)
		if not hero.dead and race.deaths == 1 and not race.restarting:
			break
	await frames(2)
	check(not hero.dead and hero.global_position.distance_to(race.start_position) < 4.0, "vuelve a la salida del sol")
	check(hero.current_health == hero.max_health, "con la vida llena")
	check(race.elapsed > before + race.RESTART_DELAY and race.deaths == 1, "el reloj siguió corriendo (%.1f → %.1f s)" % [before, race.elapsed])
	check(race.lion_feet().x > lion_before, "y el León también")
	check(checkpoints.all(func(c): return not c.active), "los checkpoints se apagan")

	print("== Vapor como jump pad")
	var steam: Area2D = get_nodes_in_group(&"factory_hazards").filter(func(h): return h.kind == "steam")[0]
	hero.global_position = steam.global_position + Vector2(-260, -2)
	hero.velocity = Vector2.ZERO
	await frames(4)
	# Pasar saltando por encima (a 50 px de la rejilla) no lo activa.
	hero.global_position = steam.global_position + Vector2(-60, -50)
	hero.velocity = Vector2(500, -120)
	var launched_over := false
	for _i in range(12):
		await frames(1)
		launched_over = launched_over or steam.burst_left > 0.0
	check(not launched_over, "saltar por encima no lo activa")
	# Aterrizar sobre la rejilla sí.
	steam.hit_cooldown = 0.0
	hero.global_position = steam.global_position + Vector2(0, -40)
	hero.velocity = Vector2(0, 200)
	var launched := false
	for _i in range(20):
		await frames(1)
		if hero.velocity.y < -600.0:
			launched = true
			break
	check(launched, "aterrizar en la rejilla lanza (vy %.0f)" % hero.velocity.y)
	hero.global_position = steam.global_position + Vector2(-200, -2)
	hero.velocity = Vector2.ZERO
	await frames(40)
	Input.action_press("move_right")
	var walked := false
	for _i in range(90):
		await frames(1)
		if hero.velocity.y < -600.0:
			walked = true
			break
	Input.action_release("move_right")
	check(walked, "y caminando sobre ella también")

	print("== Meta")
	var lion_time: float = race.lion_time
	race.elapsed = lion_time - 5.0
	var ruby: Node2D = current_scene.get_node("Ruby1")
	hero.current_health = 70
	hero.global_position = ruby.global_position + Vector2(0, -4)
	await frames(8)
	check(race.finished and race.result.get("won", false), "llegar antes que el León gana la carrera")
	check(int(race.result.get("health", 0)) == 70, "y guarda con cuánta vida llegaste (%d)" % int(race.result.get("health", 0)))
	check(FileAccess.file_exists(race.record_path()), "el récord queda guardado (por versión del circuito)")
	check(FileAccess.file_exists(race.history_path()), "y en el historial")
	var state: Node = root.get_node("RunState")
	check(not state.sun_race.is_empty() and state.sun_race.get("won", false), "el resultado queda para el duelo final")
	check(state.sun_race.has("moves"), "con los movimientos que usaste (%s)" % str(state.sun_race.get("moves", {})))
	var reached_duel := false
	for _i in range(400):
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == "res://lion_duel.tscn":
			reached_duel = true
			break
	check(reached_duel, "tras la meta llega el duelo con el León Blanco")

	print("== Segunda carrera: corre tu mejor tiempo")
	paused = false
	await open("res://sun_world.tscn")
	race = current_scene.get_node("SunRace")
	check(race.lion_mode == "replay" and race.lion_time < lion_time, "el León corre tu récord (%.1f s)" % race.lion_time)
	await frames(30)
	check(is_instance_valid(race.lion) and race.lion.visible, "con tu recorrido grabado")
	race.elapsed = race.lion_time + 0.5
	await frames(3)
	check(race.lion_arrived, "si llega antes, te espera junto al Ruby")
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
