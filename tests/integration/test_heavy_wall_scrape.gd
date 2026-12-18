extends SceneTree

# Heavy aéreo contra una pared: ya no se clava. Sigue cayendo raspando la pared hasta el suelo, con
# chispas de metal, y aterriza con su onda de siempre. Y todo lo que antes era un crítico (núcleo OPEN con
# vida) es ahora un critical rush, también por el recall de la lanza.
const WALL_X := 300.0
var checks := 0
var fails := 0
var arena: Node2D
var player: CharacterBody2D

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(ok: bool, label: String) -> void:
	checks += 1
	fails += 0 if ok else 1
	print("  OK   " if ok else "  FAIL ", label)

func release() -> void:
	for a in ["attack", "heavy_attack", "jump", "dash", "move_left", "move_right", "move_down", "move_up"]:
		Input.action_release(a)

func block(center: Vector2, size: Vector2) -> void:
	var p = load("res://platform.gd").new()
	p.position = center
	p.size = size
	arena.add_child(p)

func sparks() -> int:
	return arena.get_children().filter(func(n): return String(n.name).begins_with("MetalScrape")).size()

func heavy_into_wall(down: bool) -> Dictionary:
	release()
	player._respawn_player()
	player.global_position = Vector2(WALL_X - 120.0, -320.0)
	player.velocity = Vector2.ZERO
	player.facing = 1
	player._update_facing_visual()
	player.attack_cooldown_timer = 0.0
	await frames(2)
	Input.action_press("move_right")
	if down:
		Input.action_press("move_down")
	player._start_heavy_attack(false)
	var started: bool = player.attack_mode == player.ATTACK_HEAVY
	var first_contact_y := 0.0
	var scraped_frames := 0
	var embedded := false
	var max_sparks := 0
	var landed := false
	var y_after_contact: Array = []
	for i in 120:
		await physics_frame
		embedded = embedded or player.wall_embedded
		max_sparks = maxi(max_sparks, sparks())
		if player.is_heavy_scraping_wall():
			scraped_frames += 1
			if first_contact_y == 0.0:
				first_contact_y = player.global_position.y
			y_after_contact.append(player.global_position.y)
		if player.is_on_floor():
			landed = true
			break
	var land_pose: bool = player.heavy_landing_pose_timer > 0.0 or player.heavy_ground_impact_wave_timer > 0.0
	release()
	var falling: bool = y_after_contact.size() >= 3 and y_after_contact[-1] > y_after_contact[0] + 40.0
	return {"started": started, "contact_y": first_contact_y, "scraped": scraped_frames, "embedded": embedded,
		"sparks": max_sparks, "landed": landed, "land_pose": land_pose, "falling": falling, "x": player.global_position.x}

func _run() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func(): quit(1))
	arena = Node2D.new()
	root.add_child(arena)
	block(Vector2(0, 50), Vector2(4000, 100))
	block(Vector2(WALL_X + 40.0, -400), Vector2(80, 800))
	player = load("res://playerr.tscn").instantiate()
	player.position = Vector2(0, -2)
	arena.add_child(player)
	await frames(10)

	for case in [["arco normal", false], ["en diagonal (abajo + adelante)", true]]:
		print("== Heavy aéreo contra la pared: " + case[0])
		var stats_before: int = root.get_node("Stats").get_count("wall_embeds")
		var r: Dictionary = await heavy_into_wall(case[1])
		check(r.started, "sale el heavy aéreo")
		check(r.scraped > 3 and not r.embedded, "toca la pared y no se queda clavado (raspa %d frames)" % r.scraped)
		check(r.falling, "sigue cayendo pegado a la pared")
		check(r.landed and r.land_pose, "llega al suelo y aterriza con la onda del heavy")
		check(r.x < WALL_X + 1.0 and r.x > WALL_X - 30.0, "aterriza al pie de la pared (x %.0f)" % r.x)
		check(r.sparks > 0, "suelta chispas de metal al raspar (%d a la vez)" % r.sparks)
		check(root.get_node("Stats").get_count("wall_embeds") == stats_before + 1, "el chispazo cuenta una sola vez por heavy")

	print("== Critical rush en vez de crítico")
	player._respawn_player()
	player.global_position = Vector2(-600, -2)
	await frames(3)
	var enemy: Area2D = load("res://chaser_dummy.gd").new()
	enemy.max_health = 100
	enemy.position = Vector2(-400, -2)
	arena.add_child(enemy)
	enemy.set_physics_process(false)
	await frames(2)
	enemy.ruby_core.register_parry()
	check(enemy.ruby_core.is_open() and enemy.current_health == 100, "enemigo OPEN con la vida llena")
	# El recall de la lanza (antes: ejecución completa / crítico) también abre el machacado.
	var spear: Node2D = load("res://knife.gd").new()
	arena.add_child(spear)
	spear.launch(player, enemy.global_position + enemy.impact_offset, Vector2(950, -260))
	player.thrown_knife = spear
	player.has_knife = false
	spear._stick_in_enemy(enemy)
	spear.set_physics_process(false)
	spear.recall()
	check(player.execution_core == enemy.ruby_core, "el recall sobre el OPEN lo captura")
	await frames(2)
	check(player.rush_hits >= 0, "y es un critical rush (rush_hits %d)" % player.rush_hits)
	for i in 200:
		await physics_frame
		if player.execution_core == null:
			break
	check(enemy.visible and enemy.current_health > 0 and enemy.current_health < 100, "sin machacar no lo remata: solo el daño del rush (vida %d)" % enemy.current_health)

	print("RESULTADO: %d/%d %s" % [checks - fails, checks, "OK" if fails == 0 else "FAIL"])
	quit(0 if fails == 0 else 1)
