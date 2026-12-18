extends SceneTree

var fails := 0
func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: fails += 1
	print("OK " if ok else "FAIL ", label)

func _run() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func(): quit(1))
	var world := Node2D.new()
	root.add_child(world)
	var upgrades := root.get_node("Upgrades")
	upgrades.active = true
	for id in ["air_step", "wall_recharge", "hop_flow", "stomp_step"]:
		upgrades.owned[id] = 1
	var player: CharacterBody2D = load("res://playerr.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	var dummy: Area2D = load("res://training_dummy.tscn").instantiate()
	world.add_child(dummy)
	dummy.set_physics_process(false)
	await physics_frame
	check(player.air_jumps_remaining == player.max_air_jumps + 1, "Paso en el aire añade una carga real")
	player.dash_cooldown_timer = 0.3
	player._try_wall_recharge()
	check(is_zero_approx(player.dash_cooldown_timer), "el salto de pared recarga dash")
	player.dash_cooldown_timer = 0.3
	player._try_wall_recharge()
	check(is_equal_approx(player.dash_cooldown_timer, 0.3), "no recarga dos veces sin suelo")
	player._land_long_jump(0.0)
	check(player.long_jump_chain_timer > player.long_jump_chain_window, "ventana de bunnyhop más amplia")
	player.global_position = Vector2(0, -4)
	player.velocity = Vector2(320, 280)
	player.air_jumps_remaining = 0
	var health: int = dummy.current_health
	check(player._try_stomp_step(Vector2(0, -160)), "pisotón detecta al caer desde arriba")
	check(player.air_jumps_remaining == 1 and player.velocity.x == 320.0 and player.velocity.y < 0.0 and dummy.current_health == health, "devuelve salto sin perder impulso ni dañar")
	check(not player._try_stomp_step(Vector2(0, 20)), "subir a través del enemigo no activa el pisotón")
	var press: Area2D = load("res://factory_hazard.gd").new()
	press.kind = "crusher"
	press.position = Vector2(320, 80)
	world.add_child(press)
	press.set_physics_process(false)
	await physics_frame
	player.global_position = press.top_platform.global_position - Vector2(0, 30)
	player.air_jumps_remaining = 0
	player.velocity = Vector2(0, 600)
	var bounced := false
	for i in range(20):
		await physics_frame
		player._physics_process(1.0 / 60.0)
		if player.velocity.y < 0.0:
			bounced = true
			break
	check(bounced and player.air_jumps_remaining == 1, "el jugador rebota físicamente sobre la prensa")
	world.queue_free()
	await process_frame
	print("RESULTADO: %d fallos" % fails)
	quit(1 if fails else 0)
