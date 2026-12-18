extends SceneTree

var failures := 0
func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, desc: String) -> void:
	if not ok: failures += 1
	print("OK " if ok else "FAIL ", desc)

func _run() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func(): quit(1))
	var world := Node2D.new()
	root.add_child(world)
	var player: CharacterBody2D = load("res://playerr.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	var wrath: Node = player.wrath
	var upgrades := root.get_node("Upgrades")
	upgrades.active = true
	upgrades.owned["wrath_chain"] = 1
	var bosses: Array[Area2D] = []
	for x in [230, 680]:
		var boss: Area2D = load("res://boss_heavy.gd").new()
		boss.position.x = x
		world.add_child(boss)
		boss.set_physics_process(false)
		bosses.append(boss)
	await physics_frame
	player.current_health = 40
	root.get_node("Ferocity")._set_points(650)
	wrath.arm()
	wrath.launch(Vector2.RIGHT)
	for i in range(14):
		wrath.tick(1.0 / 60.0)
		if player.execution_core != null: break
	var first := bosses[0]
	check(player.execution_core == first.ruby_core, "Wrath convierte la captura del primer jefe en Rush")
	if player.execution_core != first.ruby_core:
		quit(1)
		return
	await process_frame
	check(first.current_health < first.max_health and not first.is_defeated(), "impacto inicial no ejecuta")
	var first_hit: int = first.current_health
	Input.action_press("heavy_attack")
	await physics_frame
	player._update_execution(0.5)
	Input.action_release("heavy_attack")
	check(first.current_health < first_hit, "una pulsación quita vida inmediatamente")
	player._update_execution(1.4)
	check(player.execution_core != null, "ventana mayor que el Rush normal de 1,8 s")
	player._update_execution(0.4)
	check(wrath.state == wrath.State.AIM and player.current_health == 40, "sin cura, reanuda la cadena")
	check(not first.ruby_core.locked and not first.ruby_core.stolen and not first.is_defeated(), "el jefe que sobrevive recupera su estado")
	check(wrath.launch(Vector2.RIGHT, true), "sale al siguiente Ruby")
	check(wrath._capture_segment(Vector2(190, -42), Vector2(280, -42)) == 0, "no recaptura al mismo jefe")
	for i in range(35):
		await physics_frame
		wrath.tick(1.0 / 60.0)
		if player.execution_core != null: break
	check(player.execution_core == bosses[1].ruby_core, "otro Ruby abre un segundo Rush (x=%.0f, jefe=%.0f, estado=%s)" % [player.position.x, bosses[1].position.x, wrath.state])
	player._cancel_execution()
	check(not bosses[1].ruby_core.stolen and wrath.state == wrath.State.IDLE, "cancelar restaura stasis y termina cadena")
	upgrades.owned.erase("wrath_chain")
	player.position = Vector2.ZERO
	await physics_frame
	root.get_node("Ferocity")._set_points(650)
	wrath.arm()
	wrath.launch(Vector2.RIGHT)
	for i in range(25):
		await physics_frame
		wrath.tick(1.0 / 60.0)
		if player.execution_core != null: break
	check(player.execution_core == first.ruby_core, "otra activación puede capturar al mismo jefe")
	await process_frame
	if player.execution_core == first.ruby_core:
		player._update_execution(2.3)
		check(wrath.state == wrath.State.SHATTER and not first.is_defeated() and player.current_health == 40, "sin mejora el Rush termina la cadena, sin ejecución ni cura")
	wrath.cancel()
	world.queue_free()
	await process_frame
	print("RESULTADO: %d fallos" % failures)
	quit(1 if failures else 0)
