extends SceneTree

# Duelo contra el León Blanco (boss_white_lion.gd + lion_duel.gd): ventaja según la carrera, repertorio
# según tus movimientos, ataques anunciados, parry que rompe la ventaja y fusión con el Ruby → León Rojo.
var checks := 0
var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for _i in range(count):
		await physics_frame

func check(ok: bool, label: String) -> void:
	checks += 1
	fails += 0 if ok else 1
	print("  OK   " if ok else "  FAIL ", label)

func open(path: String) -> void:
	change_scene_to_file(path)
	for _i in range(120):
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == path:
			break
	await frames(10)

func wait_scene(path: String, limit := 600) -> bool:
	for _i in range(limit):
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == path:
			return true
	return false

func _run() -> void:
	root.size = Vector2i(1152, 648)
	load("res://sun_race.gd").storage_dir = "user://test_records"
	var state: Node = root.get_node("RunState")

	print("== Ganaste la carrera: sin ventaja")
	state.sun_race = {"won": true, "time": 30.0, "lion_time": 37.4, "health": 25, "moves": {"dash": 9, "uppercut": 0, "heavy": 1}}
	await open("res://lion_duel.tscn")
	var lion: Area2D = current_scene.get_node("WhiteLion")
	var hero: CharacterBody2D = current_scene.get_node("Playerr")
	check(not lion.buffed and not lion.aura.visible, "sin ventaja ni aura")
	check(lion.max_health == 160, "vida normal (%d)" % lion.max_health)
	var dashes := 0
	for _i in range(200):
		dashes += 1 if lion.pick_move() == lion.Move.DASH else 0
	check(dashes > 120, "con muchos dashes en la carrera, abre sobre todo embistiendo (%d/200)" % dashes)

	print("== Ataques anunciados")
	hero.global_position = lion.global_position + Vector2(-300, -2)
	hero.current_health = 100
	hero.invulnerability_timer = 0.0
	lion.combat_started = true
	lion.ruby_core.spawn_grace_left = 0.0
	lion._face(hero)
	lion._start_warning(hero, lion.Move.HEAVY)
	check(lion.is_warning() and lion.warning_label.visible, "el pesado se anuncia con \"!\" (%.2f s)" % lion.telegraph_time(lion.Move.HEAVY))
	hero.set_physics_process(false)
	for _i in range(120):
		await frames(1)
		if lion.state == lion.State.RECOVERY:
			break
	hero.set_physics_process(true)
	check(lion.global_position.distance_to(lion.aim) < 2.0, "cae donde estabas")
	check(hero.current_health == 100 - lion.damage_of(lion.Move.HEAVY), "y la onda te alcanza (%d)" % hero.current_health)

	print("== Perdiste la carrera: ventaja hasta el parry")
	state.sun_race = {"won": false, "time": 45.0, "lion_time": 37.4, "health": 80, "moves": {"uppercut": 5}}
	await open("res://lion_duel.tscn")
	lion = current_scene.get_node("WhiteLion")
	hero = current_scene.get_node("Playerr")
	check(lion.buffed and lion.aura.visible, "empieza con ventaja (aura dorada)")
	check(lion.max_health == 160, "pero no con más vida")
	check(lion.telegraph_time(lion.Move.DASH) < lion.TELEGRAPH[lion.Move.DASH] and lion.damage_of(lion.Move.DASH) > lion.DAMAGE[lion.Move.DASH], "anuncia más rápido y pega más fuerte")
	# Parry real: el rugido de Viridy recibe la embestida.
	hero.global_position = lion.global_position + Vector2(-260, -2)
	hero.velocity = Vector2.ZERO
	await frames(4)
	lion.combat_started = true
	lion._face(hero)
	lion._start_warning(hero, lion.Move.DASH)
	hero.current_health = 100
	var parried := false
	for _i in range(90):
		hero.roar_active = true
		hero.roar_explosive_timer = 0.2
		await frames(1)
		if not lion.buffed:
			parried = true
			break
	hero.roar_active = false
	hero.roar_explosive_timer = 0.0
	check(parried and not lion.aura.visible and hero.current_health == 100, "parrearlo con el rugido rompe la ventaja sin recibir daño (vida %d)" % hero.current_health)

	print("== Caer reinicia el duelo")
	lion.current_health = 50
	hero.invulnerability_timer = 0.0
	hero.take_damage(999, hero.global_position + Vector2(40, 0))
	var duel: Node = current_scene.get_node("LionDuel")
	for _i in range(600):
		await frames(1)
		if not hero.dead:
			break
	await frames(2)
	check(not hero.dead and hero.current_health == hero.max_health and duel.attempts == 2, "vuelves con la vida llena (intento %d)" % duel.attempts)
	check(lion.current_health == lion.max_health and lion.buffed, "y el León vuelve a empezar, con su ventaja")

	print("== Vencerlo: el Ruby1 y la vuelta del León Rojo")
	state.start_run(5)
	state.sun_race = {"won": true}
	state.go_to_lion_duel()
	check(await wait_scene("res://lion_duel.tscn"), "la run lleva al duelo")
	await frames(10)
	lion = current_scene.get_node("WhiteLion")
	hero = current_scene.get_node("Playerr")
	lion.combat_started = true
	lion.ruby_core.spawn_grace_left = 0.0
	lion.take_hit(Vector2.ZERO, 1, 9999)
	lion.ruby_core.claim(hero)
	lion.ruby_core.complete(hero)
	duel = current_scene.get_node("LionDuel")
	for _i in range(200):
		await frames(1)
		if duel.ruby != null:
			break
	check(lion.is_defeated() and duel.ruby != null, "vencido el León aparece el Ruby1")
	hero.global_position = duel.ruby.global_position + Vector2(0, -4)
	check(await wait_scene(state.RED_RETURN_SCENE, 900), "fundirse con el Ruby1 empieza la vuelta del León Rojo")
	state.abort_run()
	paused = false
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
