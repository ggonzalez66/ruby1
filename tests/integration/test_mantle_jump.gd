extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(12.0, true, false, true).timeout.connect(func(): quit(1))
	var made_jump := await trial(1, true)
	var made_left_jump := await trial(-1, true)
	var automatic := await trial(1, false)
	var ok := made_jump and made_left_jump and automatic
	print("RESULTADO: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)

func trial(side: int, press: bool) -> bool:
	var arena := Node2D.new()
	root.add_child(arena)
	var ledge := StaticBody2D.new()
	ledge.collision_layer = 2
	ledge.position = Vector2(side * 200, 20)
	var col := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(80, 120)
	col.shape = rectangle
	ledge.add_child(col)
	arena.add_child(ledge)
	var p: CharacterBody2D = load("res://playerr.tscn").instantiate()
	arena.add_child(p)
	p.set_physics_process(false)
	await physics_frame
	p.global_position = Vector2(146 * side, -14)
	var action := "move_right" if side == 1 else "move_left"
	Input.action_press(action)
	p.velocity = Vector2(720 * side, 0)
	p._physics_process(1.0 / 60.0)
	var began: bool = p.mantle_active
	if press:
		Input.action_press("jump")
	if began:
		for i in range(13):
			await physics_frame
			p._physics_process(1.0 / 60.0)
			if press and i == 0:
				Input.action_release("jump")
			if not p.mantle_active:
				break
	var launch := p.velocity
	if press:
		await physics_frame
		p._physics_process(1.0 / 60.0)
	var carried: float = p.velocity.x * side
	Input.action_release(action)
	Input.action_release("jump")
	print("manto=%s dirección=%d salto=%s salida=%s vx siguiente=%.0f" % [began, side, press, launch, carried])
	arena.queue_free()
	await process_frame
	return began and ((launch.y < -250.0 and launch.x * side > 650.0 and carried > 650.0) if press else launch.y >= 0.0)
