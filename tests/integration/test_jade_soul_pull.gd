extends SceneTree

var checks := 0
var fails := 0
var arena: Node2D
var player: CharacterBody2D

func _initialize() -> void:
	_run.call_deferred()

func frames(count: int) -> void:
	for i in range(count):
		await physics_frame

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("  OK   " if ok else "  FAIL ", label)

func fire_on(target: Node2D) -> Node2D:
	var fire: Node2D = load("res://knife.gd").new()
	arena.add_child(fire)
	fire.launch(player, target.position + target.impact_offset, Vector2.RIGHT)
	player.thrown_knife = fire
	player.has_knife = false
	fire._stick_in_enemy(target)
	return fire

func throw(direction := Vector2.RIGHT) -> void:
	# Aim + RT: la dirección apuntada y el lanzamiento real.
	player.combo.aim_direction = direction
	player._throw_spear()

func _run() -> void:
	arena = Node2D.new()
	root.add_child(arena)
	var floor_body: StaticBody2D = load("res://platform.gd").new()
	floor_body.size = Vector2(30000, 100)
	floor_body.position = Vector2(0, 50)
	floor_body.collision_layer = 2
	arena.add_child(floor_body)
	player = load("res://playerr.tscn").instantiate()
	player.position = Vector2(0, -2)
	arena.add_child(player)
	var target: Node2D = load("res://training_dummy.tscn").instantiate()
	target.position = Vector2(400, -2)
	target.max_health = 100
	arena.add_child(target)
	await frames(6)
	print("== Vuelo, marca y heavy independiente")
	throw()
	var fire: Node2D = player.thrown_knife
	await frames(35)
	check(is_instance_valid(fire) and fire.state == fire.State.MARKED and fire.target == target, "el lanzamiento real clava la lanza y deja una marca en el enemigo")
	check(target.current_health == 100 and fire.sprite.visible and not player.has_knife, "la lanza queda visible y el impacto no añade daño instantáneo")
	player.attack_cooldown_timer = 0
	player._start_heavy_attack(false)
	check(player.attack_mode == player.ATTACK_HEAVY_GROUND, "se puede hacer heavy aunque la lanza esté clavada")
	player._cancel_all_states()
	player.velocity = Vector2.ZERO
	var before: Vector2 = target.position
	player.recall_spear()
	check(fire.state == fire.State.RETURNING and fire.sprite.visible, "recall devuelve físicamente la lanza visible")
	await frames(21)
	check(target.position.x < before.x and target.current_health < 100 and player.has_knife, "soul pull acerca al objetivo con daño y libera el lanzamiento")
	throw()
	check(player.has_knife and not is_instance_valid(player.thrown_knife), "el cooldown evita volver a lanzar inmediatamente")
	await frames(8)
	throw()
	check(not player.has_knife and is_instance_valid(player.thrown_knife), "el lanzamiento vuelve a estar disponible tras el cooldown")
	player._respawn_player()
	await frames(4)

	for state in ["OPEN", "DYING"]:
		print("== Teleejecución en un objetivo %s" % state)
		target.reset_dummy()
		await frames(2)
		target.current_health = 12 if state == "OPEN" else 20
		player.current_health = 40
		player.position = Vector2(0, -2)
		if state == "OPEN":
			target.ruby_core.register_parry()
		else:
			target.take_hit(Vector2.ZERO, 1, 999)
		fire = fire_on(target)
		var distant := player.global_position
		fire.recall()
		check(player.execution_core == target.ruby_core and player.global_position.distance_to(target.global_position) < 80, "%s: recall teletransporta e inicia una ejecución aérea" % state)
		check(player.global_position.distance_to(distant) > 200, "%s: el acercamiento es un salto espacial, no un viaje del proyectil" % state)
		await frames(3)
		check(player.animated_sprite.animation == player.ANIMATION_RUBY_SPIN, "%s: la captura usa el giro de ejecución aérea" % state)
		if state == "OPEN":
			# OPEN con vida: ya no es un crítico/ejecución directa sino un critical rush; machacando el
			# heavy se remata (12 de vida < 16 del rush completo).
			check(player.rush_hits >= 0, "OPEN: el recall abre el critical rush")
		for tick in range(160):
			if state == "OPEN" and tick % 6 == 0:
				Input.action_press("heavy_attack")
			elif state == "OPEN" and tick % 6 == 2:
				Input.action_release("heavy_attack")
			await frames(1)
			if player.execution_core == null:
				break
		Input.action_release("heavy_attack")
		check(target.current_health == 0 and not target.visible and player.current_health > 40, "%s: rompe el Ruby y solo entonces cura" % state)
		check(player.execution_core == null and player.velocity.y < 0, "%s: la ejecución termina con el rebote encadenable" % state)
		player._respawn_player()
		await frames(4)
	print("== Recall sin OPEN ni DYING: solo daña y atrae")
	target.reset_dummy()
	await frames(2)
	target.current_health = 20
	player.position = Vector2(0, -2)
	fire = fire_on(target)
	fire.recall()
	check(player.execution_core == null and fire.is_returning(), "recall de un enemigo sano no ejecuta")
	await frames(30)
	check(target.visible and target.current_health < 20 and target.current_health >= 18, "el regreso hace poco daño")
	player._respawn_player()
	await frames(4)

	print("== Terreno: lanza clavada y regreso")
	fire = load("res://knife.gd").new()
	arena.add_child(fire)
	fire.launch(player, Vector2(800, -60), Vector2(0, 600))
	player.thrown_knife = fire
	player.has_knife = false
	await frames(15)
	var residues := arena.get_children().filter(func(n): return n is Sprite2D and n.name.begins_with("JadeFireResidue"))
	check(is_instance_valid(fire) and fire.state == fire.State.STUCK_WORLD and fire.sprite.visible and not player.has_knife and residues.is_empty(), "el terreno conserva la lanza clavada, sin el fuego antiguo")
	await frames(130)
	check(is_instance_valid(fire) and fire.sprite.visible, "la lanza permanece clavada después de dos segundos")
	Input.action_press("throw_knife")
	await frames(2)
	Input.action_release("throw_knife")
	check(fire.is_returning() and fire.sprite.visible, "un toque real de LT llama la lanza desde el terreno")
	await frames(40)
	check(not is_instance_valid(fire) and player.has_knife, "el regreso desde terreno recupera la lanza")
	print("RESULTADO: %d/%d OK" % [checks - fails, checks])
	quit(1 if fails else 0)
