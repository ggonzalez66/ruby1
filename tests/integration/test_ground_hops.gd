extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func(): quit(1))
	var arena := Node2D.new()
	root.add_child(arena)
	var ground = load("res://platform.gd").new()
	ground.position = Vector2(0, 50)
	ground.size = Vector2(1600, 100)
	ground.collision_layer = 2
	arena.add_child(ground)
	var player: CharacterBody2D = load("res://playerr.tscn").instantiate()
	player.position.y = -2.0
	arena.add_child(player)
	for i in 8:
		await physics_frame
	var full := await measure_hop(player, 0)
	var short := await measure_hop(player, 2)
	var delayed := await measure_hop(player, 7)
	var ok := full.x >= 126.0 and full.x <= 143.0 and absf(full.y - 24.0) <= 1.0
	ok = ok and absf(short.x - 109.0) <= 3.0 and absf(delayed.x - 109.0) <= 3.0
	print("Altura en px, ápice en ticks: full ", full, ", tap ", short, ", suelta 7 ", delayed)
	print("RESULTADO: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)

func measure_hop(player: CharacterBody2D, release_tick: int) -> Vector2:
	if not player.is_on_floor():
		return Vector2(-1, -1)
	var start_y := player.position.y
	var height := 0.0
	var apex_tick := 0
	Input.action_press("jump")
	for tick in range(1, 90):
		await physics_frame
		var rise := start_y - player.position.y
		if rise > height:
			height = rise
			apex_tick = tick
		if tick == release_tick:
			Input.action_release("jump")
		if height > 0.0 and player.is_on_floor():
			Input.action_release("jump")
			await physics_frame
			await physics_frame
			return Vector2(height, apex_tick)
	Input.action_release("jump")
	return Vector2(-1, -1)
