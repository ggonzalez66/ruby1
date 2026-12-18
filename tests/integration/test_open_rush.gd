extends "res://tests/integration/test_executions.gd"

func _run() -> void:
	style = root.get_node("Ferocity")
	stats = root.get_node("Stats")
	arena = Node2D.new()
	root.add_child(arena)
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = 2
	var collision := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(12000, 100)
	collision.shape = rectangle
	collision.position.y = 50
	floor_body.add_child(collision)
	arena.add_child(floor_body)
	player = load("res://playerr.tscn").instantiate()
	player.position = Vector2(0, -2)
	arena.add_child(player)
	await frames(6)
	var boss: Node2D
	for kind in ["boss_heavy", "boss_agile", "boss_archer", "boss_mecha"]:
		boss = make_enemy(kind, Vector2(200, 0), 100)
		player.position = Vector2(0, -180)
		await frames(2)
		Input.action_press("move_up")
		Input.action_press("heavy_attack")
		await frames(2)
		Input.action_release("heavy_attack")
		Input.action_release("move_up")
		await frames(25)
		Input.action_press("move_down")
		Input.action_press("heavy_attack")
		await frames(2)
		Input.action_release("heavy_attack")
		check(player.attack_mode == player.ATTACK_HEAVY, kind + ": uppercut permite el primer picado")
		player._hit_area(boss)
		await frames(1)
		var after_first: int = boss.current_health
		for i in range(5):
			Input.action_press("heavy_attack")
			await frames(1)
			player._hit_area(boss)
			Input.action_release("heavy_attack")
			await frames(1)
		check(player.bounce_chain == 1 and boss.current_health == after_first, kind + ": el hitstop no recicla la cancelación del uppercut: %d rebotes" % player.bounce_chain)
		await clean()
	for taps in [0, 3, 12]:
		boss = make_enemy("boss_heavy", Vector2(75, 0), 100)
		for token in range(3):
			boss.ruby_core.register_parry(token)
		hit(boss, player.ATTACK_HEAVY_GROUND)
		await frames(3)
		if taps == 0:
			# Mantener una nueva pulsación suma una sola vez.
			Input.action_press("heavy_attack")
			await frames(40)
			Input.action_release("heavy_attack")
		else:
			for i in range(taps):
				if player.execution_core == null:
					break
				Input.action_press("heavy_attack")
				await frames(2)
				Input.action_release("heavy_attack")
				await frames(5)
		await wait_execution()
		var loss: int = 100 - boss.current_health
		check(loss == [25, 31, 40][[0, 3, 12].find(taps)], "OPEN: %d pulsaciones, daño %d, máximo 40" % [taps, loss])
		check(boss.ruby_core.cracks == 1 and not boss.ruby_core.is_open(), "una sola resolución sin reabrir")
		await clean()
	var guard := make_enemy("chaser_dummy", Vector2(80, 0), 10)
	guard.ruby_core.register_parry()
	hit(guard, player.ATTACK_HEAVY_GROUND)
	await wait_execution()
	check(guard.visible and guard.current_health == 6 and not guard.ruby_core.is_open(), "OPEN común aguanta un solo golpe si tiene vida")
	await clean()
	guard = make_enemy("chaser_dummy", Vector2(80, 0), 10)
	guard.ruby_core.register_parry()
	Input.action_press("heavy_attack")
	hit(guard, player.ATTACK_HEAVY_GROUND)
	await frames(8)
	check(player.rush_hint.get_child_count() > 0 and player.rush_hint.get_child(0).value < 100, "el indicador descuenta tiempo")
	check(player.rush_hits == 0, "mantener el botón inicial no genera golpes")
	Input.action_release("heavy_attack")
	for i in range(3):
		await frames(5)
		Input.action_press("heavy_attack")
		await frames(2)
		Input.action_release("heavy_attack")
	await wait_execution()
	check(guard.ruby_core.broken and player.rush_hint == null, "tres pulsaciones extra ejecutan al guardia y retiran el aviso")
	await clean()
	guard = make_enemy("chaser_dummy", Vector2(80, 0), 10)
	guard.take_hit(Vector2.ZERO, 1, 999)
	hit(guard, player.ATTACK_HEAVY_GROUND)
	await frames(28)
	check(guard.ruby_core.broken and player.execution_core == null, "DYING conserva el remate rápido")
	arena.queue_free()
	await frames(10)
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
