extends SceneTree

var arena: Node2D
var player: CharacterBody2D
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await physics_frame

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("  OK   " if ok else "  FAIL ", label, " ", player.velocity, " ", player.animated_sprite.animation)

func release_inputs() -> void:
	for action in ["move_right", "move_left", "dash", "attack", "jump", "move_up", "heavy_attack"]:
		Input.action_release(action)

func start_run(direction: String) -> void:
	release_inputs()
	if is_instance_valid(player):
		player.queue_free()
	await frames(2)
	player = load("res://playerr.tscn").instantiate()
	player.position.y = -2
	arena.add_child(player)
	await frames(6)
	Input.action_press(direction)
	Input.action_press("dash")
	await frames(20)
	check(player.is_on_floor() and player.is_sprinting, "carrera en suelo")

func screw_jump(delay: int, direction: String) -> void:
	await start_run(direction)
	await tap("attack")
	check(player.attack_mode == player.ATTACK_GROUND_CHARGED, "estocada en suelo")
	Input.action_press("jump")
	await frames(2)
	var launch := player.velocity.x
	check(player.attack_mode == player.ATTACK_SPIN and absf(launch) >= player.spin_launch_speed, "primer salto: screw")
	await frames(delay)
	Input.action_release("jump")
	await physics_frame
	check(player.air_jumps_remaining == 1 and not player.frontflip_active, "mantener salto no anticipa la segunda vuelta")
	await tap("jump")
	await frames(4)
	check(player.animated_sprite.animation == &"frontflip" and player.air_jumps_remaining == 0 and player.velocity.y < 0, "segundo salto con giro a los %d frames" % delay)
	check(is_equal_approx(player.velocity.x, launch), "mantiene el impulso del screw")
	await tap("jump")
	check(player.jump_buffer_timer == 0 and player.air_jumps_remaining == 0, "no guarda un tercer salto del screw")

func uppercut(from_air: bool) -> void:
	await start_run("move_left" if from_air else "move_right")
	if from_air:
		await tap("jump")
		await frames(8)
	else:
		await tap("attack")
		await tap("jump")
		for i in 60:
			if player.is_on_floor():
				break
			await physics_frame
	var launch := player.velocity.x
	check(player.is_on_floor() != from_air and absf(launch) > player.sprint_speed, "entrada rápida al uppercut: aire=%s" % from_air)
	Input.action_press("move_up")
	await tap("heavy_attack")
	check(player.attack_mode == player.ATTACK_UPPERCUT and is_equal_approx(player.velocity.x, launch), "uppercut conserva la velocidad de entrada")
	await frames(9)
	await tap("jump")
	await frames(10)
	check(player.air_jumps_remaining == 1, "un salto bloqueado durante el uppercut no se dispara al terminar")
	check(is_equal_approx(player.velocity.x, launch), "mantiene el impulso tras la fase activa del uppercut")

func _run() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func(): quit(1))
	arena = Node2D.new()
	root.add_child(arena)
	var floor_body: StaticBody2D = load("res://platform.gd").new()
	floor_body.position = Vector2(0, 50)
	floor_body.size = Vector2(30000, 100)
	floor_body.collision_layer = 2
	arena.add_child(floor_body)
	await screw_jump(0, "move_right")
	await screw_jump(23, "move_left")
	await uppercut(false)
	await uppercut(true)
	release_inputs()
	await frames(90)
	arena.queue_free()
	await frames(4)
	print("RESULTADO: %d fallos" % failures)
	quit(1 if failures else 0)
