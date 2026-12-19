extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(12.0, true, false, true).timeout.connect(func(): quit(1))
	var arena := Node2D.new()
	root.add_child(arena)
	var player: CharacterBody2D = load("res://playerr.tscn").instantiate()
	arena.add_child(player)
	await physics_frame
	player._start_ground_charged_attack()
	var ground: float = player.attack_cooldown_timer
	player._cancel_all_states()
	player._start_light_charged_air_attack()
	var air: float = player.attack_cooldown_timer
	player._cancel_all_states()
	player._start_uppercut_attack(true)
	var upper: float = player.attack_cooldown_timer
	var ok: bool = is_equal_approx(ground, 0.38) and is_equal_approx(air, ground) and is_equal_approx(upper, 0.5) and ground > player.charged_ground_duration
	print("Reutilización: suelo %.2f, aire %.2f, uppercut %.2f" % [ground, air, upper])
	print("RESULTADO: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
