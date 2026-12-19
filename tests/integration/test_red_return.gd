extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("OK " if ok else "FAIL ", label)

func _run() -> void:
	create_timer(28.0, true, false, true).timeout.connect(func(): quit(1))
	var state := root.get_node("RunState")
	var style := root.get_node("Ferocity")
	state.active = true
	state.health = 46
	state.go_to_red_return()
	await scene_changed
	await physics_frame
	var room := current_scene
	var p: CharacterBody2D = room.get_node("Playerr")
	check(p.current_health == 46 and p.facing == -1, "hereda vida del duelo y mira hacia la salida")
	check(style.rank == 6 and p.charge_glow_material.get_shader_parameter("ruby_amount") == 1.0, "León Rojo y SSS al entrar")
	p.take_damage(5, p.global_position)
	check(p.current_health == 41 and style.rank == 6, "el daño conserva SSS sin quitar el riesgo")
	p.wrath.arm()
	check(p.wrath.is_ready() and style.rank == 6, "Wrath una vez sin perder SSS")
	p.wrath.cancel()
	p.wrath.arm()
	check(not p.wrath.is_ready() and style.rank == 6, "SSS fijo no concede Wrath infinito")
	p._respawn_player()
	check(style.rank == 6 and not style.can_arm_wrath(), "respawn mantiene poder y no devuelve Wrath")
	Input.action_press("move_left")
	var used_vent := false
	for i in range(130):
		await physics_frame
		used_vent = used_vent or room.get_node("MaintenanceVent").burst_left > 0.0
		if room.used_shortcut:
			break
	Input.action_release("move_left")
	check(used_vent and room.used_shortcut, "la entrada real por vapor permite abrir la compuerta elevada")
	check(p.global_position.y < -300.0, "la línea rápida pasa por arriba de los hazards")
	p.global_position = Vector2(105, -2)
	p.velocity = Vector2.ZERO
	var rifleman_alive: bool = room.get_node("Rifleman").current_health > 0
	var result_time := -1.0
	for i in range(8):
		await physics_frame
		if is_instance_valid(room) and room.finished and result_time < 0.0:
			result_time = room.elapsed
	check(result_time >= 0.0 and not state.active and rifleman_alive, "la salida termina la vuelta con el fusilero vivo")
	# En la run, salir lleva a la cinemática del Árbol Madre con el tiempo de la vuelta (que ya no corre).
	for i in range(120):
		await process_frame
		if current_scene != null and current_scene.scene_file_path == state.HUB_SCENE:
			break
	var ending: Node = get_first_node_in_group(&"ending_cinematic")
	check(ending != null and is_equal_approx(float(ending.summary.get("return_time", -1.0)), result_time), "el Árbol Madre recibe el tiempo de la vuelta (%.2f s)" % result_time)
	ending.finish()
	paused = false
	change_scene_to_file("res://main_menu.tscn")
	await scene_changed
	check(not style.ruby_return and style.rank != 6, "el estado rojo no se filtra fuera de la sala")
	print("RESULTADO: %d fallos" % failures)
	quit(1 if failures else 0)
