extends "res://tests/integration/test_movement_polish.gd"

func _run() -> void:
	arena = Node2D.new()
	root.add_child(arena)
	for side in [-1, 1]:
		var wall = load("res://platform.gd").new()
		wall.size = Vector2(80, 6000)
		wall.position = Vector2(220 * side, 0)
		arena.add_child(wall)
	player = load("res://playerr.tscn").instantiate()
	arena.add_child(player)
	for side in [-1, 1]:
		var toward := "move_right" if side == 1 else "move_left"
		var away := "move_left" if side == 1 else "move_right"
		player._respawn_player()
		player.position = Vector2(162 * side, -350)
		player.velocity = Vector2(150 * side, 80)
		Input.action_press(toward)
		await frames(9)
		check(player._is_wall_sliding(), "contacto real con pared %d" % side)
		var start: float = player.position.y
		Input.action_press("dash")
		await frames(3)
		Input.action_release("dash")
		check(player.wallride_active and player.animated_sprite.animation == player.ANIMATION_WALLRIDE, "dash en pared usa wallrun")
		await frames(15)
		var rise: float = start - player.position.y
		check(rise > 55 and rise < 100, "ascenso corto, no horizontal: %.1f" % rise)
		for i in range(5):
			Input.action_press("dash")
			await frames(3)
			Input.action_release("dash")
			await frames(6)
		check(not player.wallride_active and player.position.y >= start - rise - 1, "no se escala machacando dash")
		Input.action_press("jump")
		await frames(3)
		Input.action_release("jump")
		check(player.velocity.x * side < 0 and player.velocity.y < 0, "salto real se despega")
		for i in range(100):
			await frames(1)
			if player._is_wall_sliding():
				break
		Input.action_press("dash")
		await frames(3)
		check(player.wallride_active, "volver a la misma pared tras saltar permite encadenar")
		Input.action_release("dash")
		await frames(20)
		Input.action_release(toward)
		Input.action_press(away)
		Input.action_press("dash")
		await frames(3)
		check(player.velocity.x * side < 0 and not player.wallride_active, "dash hacia afuera sigue disponible")
		release_all()
		await frames(5)
	player._respawn_player()
	player.position = Vector2(162, -350)
	player.velocity = Vector2(150, 80)
	Input.action_press("move_right")
	await frames(9)
	player.dash_cooldown_timer = 0.36
	Input.action_press("dash")
	await frames(3)
	check(player.wallride_active and not player.wall_dash_ready, "trepada independiente de la recarga del dash horizontal")
	Input.action_press("jump")
	await frames(2)
	check(player.wall_dash_ready and player.velocity.x < 0 and player.velocity.y < 0, "saltar durante la trepada rearma al instante")
	release_all()
	arena.queue_free()
	await frames(12)
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
