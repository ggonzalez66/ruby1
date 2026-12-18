extends SceneTree

# Respiradero de vapor: tiene que lanzar a Viridy aunque llegue corriendo (antes la carrera pegada al
# suelo anulaba el chorro), caminando o en el combo; el dash lo atraviesa sin activarlo (ruta alternativa).
const VENT_X := 600.0
var checks := 0
var fails := 0
var arena: Node2D
var player: CharacterBody2D
var vent: Area2D

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	fails += 0 if ok else 1
	print("  OK   " if ok else "  FAIL ", label)

func release_all() -> void:
	for action in ["dash", "move_right", "move_left", "jump", "attack"]:
		Input.action_release(action)

func reset(x: float) -> void:
	release_all()
	player.global_position = Vector2(x, -2.0)
	player.velocity = Vector2.ZERO
	player._stop_sprint()
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	player.vent_lift_timer = 0.0
	vent.hit_cooldown = 0.0
	vent.burst_left = 0.0
	for i in 20:
		await physics_frame

# Avanza hacia la derecha hasta pasar el respiradero. Devuelve [altura máxima subida, x al terminar, disparó].
func run_through(max_ticks: int) -> Array:
	var start_y := player.global_position.y
	var rise := 0.0
	var fired := false
	for tick in max_ticks:
		await physics_frame
		rise = maxf(rise, start_y - player.global_position.y)
		fired = fired or vent.burst_left > 0.0
		if player.global_position.x > VENT_X + 200.0 and player.is_on_floor():
			break
		if rise > 200.0:
			break
	return [rise, player.global_position.x, fired]

func _run() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func(): quit(1))
	arena = Node2D.new()
	root.add_child(arena)
	var ground = load("res://platform.gd").new()
	ground.position = Vector2(800, 50)
	ground.size = Vector2(3000, 100)
	ground.collision_layer = 2
	arena.add_child(ground)
	vent = load("res://factory_hazard.gd").new()
	vent.kind = "steam"
	vent.size = Vector2(80, 260)
	vent.position = Vector2(VENT_X, 0)
	arena.add_child(vent)
	player = load("res://playerr.tscn").instantiate()
	player.position = Vector2(100, -2.0)
	arena.add_child(player)
	for i in 10:
		await physics_frame

	print("== Corriendo (RT mantenido)")
	await reset(VENT_X - 700.0)
	Input.action_press("move_right")
	Input.action_press("dash")
	# Deja que el dash inicial termine y quede en carrera antes de llegar al respiradero.
	for i in 40:
		await physics_frame
	check(player.is_sprinting and player.dash_timer <= 0.0 and player.global_position.x < VENT_X - 60.0, "llega corriendo, sin dash (x %.0f, sprint %s)" % [player.global_position.x, player.is_sprinting])
	var sprint: Array = await run_through(120)
	check(sprint[2] and sprint[0] > 150.0, "corriendo, el vapor la lanza hacia arriba (sube %.0f px)" % sprint[0])
	check(player.is_sprinting or absf(player.velocity.x) >= player.sprint_speed - 1.0, "y conserva la carrera en el aire (vx %.0f)" % player.velocity.x)
	release_all()

	print("== Caminando")
	await reset(VENT_X - 160.0)
	Input.action_press("move_right")
	var walk: Array = await run_through(120)
	check(walk[2] and walk[0] > 150.0, "caminando, el vapor la lanza (sube %.0f px)" % walk[0])
	release_all()

	for case in [["dash suelto", false], ["dash y sigue corriendo (RT mantenido)", true]]:
		print("== " + case[0])
		# Arranca justo antes de la boca: el dash (~106 px) termina encima del respiradero.
		await reset(VENT_X - 75.0)
		Input.action_press("move_right")
		Input.action_press("dash")
		player._start_dash()
		if not case[1]:
			Input.action_release("dash")
		check(player.dash_timer > 0.0, "arranca el dash")
		var rise := 0.0
		var fired := false
		var ended_over_vent := false
		for i in 60:
			await physics_frame
			rise = maxf(rise, -2.0 - player.global_position.y)
			fired = fired or vent.burst_left > 0.0
			if player.dash_timer <= 0.0 and not ended_over_vent:
				ended_over_vent = vent.get_overlapping_bodies().has(player)
			if player.global_position.x > VENT_X + 140.0:
				break
		check(ended_over_vent or not case[1], "el dash termina encima del respiradero")
		check(not fired and rise < 10.0, "lo atraviesa sin activarlo (sube %.0f px, disparó %s)" % [rise, fired])
		release_all()
		if not case[1]:
			# Quieta encima tras el dash: ya salió del dash, al volver a pisarlo sí la lanza.
			await reset(VENT_X - 160.0)
			Input.action_press("move_right")
			var again: Array = await run_through(120)
			check(again[2] and again[0] > 150.0, "después, entrando sin dash, vuelve a lanzar (sube %.0f px)" % again[0])
			release_all()

	print("RESULTADO: %d/%d %s" % [checks - fails, checks, "OK" if fails == 0 else "FAIL"])
	quit(0 if fails == 0 else 1)
