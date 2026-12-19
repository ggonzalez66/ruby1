extends SceneTree

# Rework de speedrun: compuertas rompibles, extractores como objetivo, peligros de la fábrica y
# teletransporte de los guardianes entre los pisos de la arena.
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
	for _i in range(60):
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == path:
			break
	await frames(10)

func quiet() -> Node:
	var director: Node = get_first_node_in_group(&"gauntlet_director")
	for enemy in director.enemies:
		if is_instance_valid(enemy):
			enemy.queue_free()
	var stealth: Node = get_first_node_in_group(&"stealth_director")
	if stealth != null:
		stealth.set_physics_process(false)
	await frames(2)
	return director

func _run() -> void:
	root.size = Vector2i(1152, 648)
	var encounter: GDScript = load("res://run_encounter.gd")
	encounter.layout_variants = false
	var counts := []
	for depth in range(1, 8):
		counts.append(encounter.extractors_for_depth(depth, 6))
	check(counts == [1, 2, 2, 3, 3, 4, 4], "los extractores crecen con la profundidad %s" % [counts])
	check(encounter.extractors_for_depth(9, 3) == 2, "siempre queda al menos un puesto vacío")

	for path in ["res://factory_outdoor.tscn", "res://factory_outdoor_d.tscn", "res://factory_indoor.tscn", "res://factory_indoor_e.tscn"]:
		await open(path)
		var director: Node = await quiet()
		var slots: Array = get_nodes_in_group(&"extractors")
		var gates: Array = get_nodes_in_group(&"breakable_gates")
		var outdoor: bool = path.contains("outdoor")
		check(slots.size() >= 5 and gates.size() == slots.size() * 2 + (1 if outdoor else 0), "%s: %d puestos, cada uno con dos compuertas" % [path.get_file(), slots.size()])
		check(slots.any(func(s): return s.get_meta(&"route", "") == "risk") and slots.any(func(s): return s.get_meta(&"route", "") == "safe"), "%s: puestos en ruta segura y arriesgada" % path.get_file())
		check(get_nodes_in_group(&"factory_hazards").size() >= 5, "%s: peligros en la sala (%d)" % [path.get_file(), get_nodes_in_group(&"factory_hazards").size()])
		var bounds: StaticBody2D = current_scene.get_node("BoundaryRight")
		check(bounds.global_position.x > (12000.0 if outdoor else 8500.0), "%s: sala más larga (%.0f px)" % [path.get_file(), bounds.global_position.x])
		var nearest: float = slots.map(func(s): return s.global_position.x).min()
		check(nearest >= bounds.global_position.x * 0.3, "%s: ningún extractor cerca del inicio (el más cercano en %.0f)" % [path.get_file(), nearest])
		check(director.objective_mode() and director.remaining_extractors() == director.extractors_total, "%s: objetivo de extractores" % path.get_file())
		check(get_nodes_in_group(&"turrets").size() >= 1, "%s: hay torretas" % path.get_file())
		if outdoor:
			check(current_scene.has_node("EntranceGate") and current_scene.has_node("CompoundWall"), "%s: se empieza fuera y se entra por una compuerta" % path.get_file())
			var start_gap: float = current_scene.get_node("EntranceGate").global_position.x - get_first_node_in_group(&"player").global_position.x
			check(start_gap >= 2000.0, "%s: carrera larga hasta la compuerta (%.0f px)" % [path.get_file(), start_gap])
		else:
			var steps: Array = current_scene.get_children().filter(func(n): return String(n.name).match("F?Step*") and n is StaticBody2D)
			check(not steps.is_empty() and steps.all(func(n): return n.is_in_group(&"one_way_platforms") or n.get("one_way") == true), "%s: escalones atravesables (%d)" % [path.get_file(), steps.size()])

	print("== Compuerta y extractor")
	await open("res://factory_outdoor.tscn")
	var director: Node = await quiet()
	var player: CharacterBody2D = get_first_node_in_group(&"player")
	var gate: Area2D = current_scene.get_node("GroundPost0GateL")
	check(is_instance_valid(gate.blocker), "la compuerta cerrada bloquea el paso")
	gate.take_hit(gate.global_position - Vector2(80, 0), 1, 1)
	await frames(2)
	check(gate.broken and gate.blocker == null and gate.debris.size() > 3, "un solo golpe la revienta y vuelan los pedazos")
	var entrance: Area2D = current_scene.get_node("EntranceGate")
	player.global_position = entrance.global_position + Vector2(-420, -2)
	await frames(2)
	Input.action_press("move_right")
	for _i in range(120):
		await frames(1)
		if entrance.broken:
			break
	check(entrance.broken, "caminando también se rompe al tocarla")
	await frames(20)
	Input.action_release("move_right")
	check(player.velocity.x >= 300.0 and player.global_position.x > entrance.global_position.x + 10.0, "y no frena: sigue de largo (vx %.0f, x %.0f)" % [player.velocity.x, player.global_position.x - entrance.global_position.x])
	var slot: Area2D = director.extractors[0]
	slot.take_hit(Vector2.ZERO, 1, 3)
	await frames(30)
	check(slot.is_active() and slot.health < slot.max_health and slot.liquid < 1.0, "cada golpe vacía el líquido del tanque (%.2f)" % slot.liquid)
	slot.take_hit(Vector2.ZERO, 1, 99)
	check(slot.is_active() and slot.exposed, "con el tanque seco no explota: queda expuesto")
	slot.take_hit(Vector2.ZERO, 1, 99)
	check(slot.is_active(), "golpes normales no lo rematan")
	player.global_position = slot.global_position + Vector2(-60, -2)
	player.current_health = 40
	await frames(2)
	var health_before: int = player.current_health
	player._queue_execution(slot.get_node("RubyCore"))
	check(slot.get_node("RubyCore").claim(player) or slot.get_node("RubyCore").locked, "un ataque fuerte lo reclama para ejecutarlo")
	player.execution_core = slot.get_node("RubyCore")
	for _i in range(120):
		await frames(1)
		if not slot.is_active():
			break
	check(not slot.is_active() and slot.broken, "la ejecución lo revienta")
	check(player.current_health > health_before, "y cura (%d → %d)" % [health_before, player.current_health])

	print("== Vapor, sierra, prensa y torreta")
	var hazards: Array = get_nodes_in_group(&"factory_hazards")
	var steam: Area2D = hazards.filter(func(h): return h.kind == "steam")[0]
	player.global_position = steam.global_position + Vector2(0, -2)
	player.velocity = Vector2.ZERO
	player.invulnerability_timer = 0.0
	player.current_health = 50
	await frames(4)
	check(player.current_health == 50 and player.velocity.y < -500.0, "el vapor no daña y lanza al tocarlo (vy %.0f)" % player.velocity.y)
	var saw: Area2D = hazards.filter(func(h): return h.kind == "saw")[0]
	var start_dir: float = saw.saw_dir
	saw.deflect_from(saw.saw_center() + Vector2(start_dir * 50.0, 0))
	check(saw.saw_dir == -start_dir and saw.saw_deflected, "parrear la sierra la devuelve")
	var x0: float = saw.saw_x
	await frames(6)
	check(signf(saw.saw_x - x0) == -start_dir, "y sigue en esa dirección")
	saw.saw_x = saw.travel * 0.5 * saw.saw_dir - 1.0
	await frames(3)
	check(saw.saw_dir == start_dir and not saw.saw_deflected, "hasta el extremo, donde vuelve a girar")
	check(not saw.deflect_by_attack(player, false) and saw.deflect_by_attack(player, true), "el heavy aéreo la devuelve; un golpe ligero no")
	player.global_position = saw.saw_center() + Vector2(-10, 20)
	player.roar_active = true
	player.roar_explosive_timer = 0.2
	saw.parry_lock = 0.0
	var dir_before: float = saw.saw_dir
	await frames(1)
	player.roar_active = false
	player.roar_explosive_timer = 0.0
	check(saw.saw_dir != dir_before or saw.saw_deflected, "con el rugido se parrea")
	var crusher: Area2D = hazards.filter(func(h): return h.kind == "crusher")[0]
	check(is_instance_valid(crusher.top_platform) and crusher.top_platform.is_in_group(&"one_way_platforms"), "la prensa tiene plataforma encima")
	crusher.clock = 0.0
	player.global_position = crusher.global_position + Vector2(0, crusher.crusher_head_top() - 20.0)
	player.velocity = Vector2.ZERO
	await frames(25)
	check(player.is_on_floor() and absf(player.global_position.y - (crusher.global_position.y + crusher.crusher_head_top())) < 12.0, "Viridy puede pararse sobre la prensa")
	var turret: Area2D = get_nodes_in_group(&"turrets")[0]
	player.global_position = turret.global_position + Vector2.from_angle(deg_to_rad(turret.aim_angle)) * 200.0 + Vector2(0, 40)
	player.velocity = Vector2.ZERO
	var fired := false
	for _i in range(120):
		player.global_position = turret.global_position + Vector2.from_angle(deg_to_rad(turret.aim_angle)) * 200.0 + Vector2(0, 40)
		player.velocity = Vector2.ZERO
		await frames(1)
		fired = get_nodes_in_group(&"projectiles").any(func(shot): return shot.shooter == turret and shot.style == "bullet")
		if fired:
			break
	check(fired, "la torreta dispara sus propias balas al ver a Viridy")
	var angle_at_first: float = turret.angle
	check(fired and turret.turret_shots_left == 2 and turret.turret_locked, "primer disparo fija la mira para una ráfaga de tres")
	for _i in range(22):
		player.global_position = turret.global_position + Vector2.from_angle(deg_to_rad(turret.aim_angle) + 0.035) * 200.0 + Vector2(0, 40)
		await frames(1)
		if turret.turret_shots_left == 0:
			break
	check(turret.turret_shots_left == 0 and not turret.turret_locked and is_equal_approx(turret.angle, angle_at_first), "completa la ráfaga sin corregir la mira")

	print("== Uppercut a través de pasarelas")
	var walk: StaticBody2D = current_scene.get_node("S0Stair1")
	player.global_position = Vector2(walk.global_position.x, -2)
	player.velocity = Vector2.ZERO
	await frames(6)
	player._start_uppercut_attack(false)
	var highest := player.global_position.y
	for _i in range(40):
		await frames(1)
		highest = minf(highest, player.global_position.y)
	check(highest < walk.global_position.y - 10.0, "el uppercut atraviesa la pasarela desde abajo (ápice %.0f, pasarela %.0f)" % [highest, walk.global_position.y])

	print("== Indicador de salida")
	for remaining in director.extractors:
		remaining.force_break()
	await frames(4)
	check(director.cleared and director.pointer.visible and director.pointer.target == director.exit_door, "con la puerta abierta, el indicador marca la salida")

	print("== Saltos y critical rush")
	var full_hop: float = -player.jump_velocity * player.full_hop_scale
	full_hop = full_hop * full_hop / (2.0 * player.gravity * player.full_hop_scale)
	var double: float = -player.jump_velocity * sqrt(player.full_hop_scale)
	double = double * double / (2.0 * player.gravity)
	check(absf(full_hop - double) < 1.0, "el doble salto sube lo mismo que el full hop (%.0f / %.0f)" % [double, full_hop])
	check(player.RUSH_DURATION >= 1.6, "más tiempo para el critical rush (%.1f s)" % player.RUSH_DURATION)

	print("== Arena con pisos, azotea y teletransporte")
	await open("res://factory_boss.tscn")
	var arena_director: Node = get_first_node_in_group(&"gauntlet_director")
	var perches: Array = current_scene.get_children().filter(func(n): return n is Marker2D and n.has_meta(&"boss_perch"))
	check(perches.size() == 4, "cuatro pisos de destino en la arena")
	check(current_scene.has_node("ShaftPillarLeft") and current_scene.has_node("Bridge") and current_scene.has_node("RoofShaftL"), "pozos de walljump, puente alto y pozo a la azotea")
	var hatch: Area2D = current_scene.get_node("RoofHatch")
	hatch.take_hit(hatch.global_position, 1, 99)
	check(hatch.locked and not hatch.broken, "la escotilla no cede mientras vive el guardián")
	check(not current_scene.get_node("RooftopAntenna").is_active() or not current_scene.get_node("RooftopAntenna").active, "la antena está apagada")
	arena_director.spawner.spawn_round()
	await frames(10)
	var boss: Node2D = get_nodes_in_group(&"boss")[0]
	boss.combat_started = true
	boss.ruby_core.spawn_grace_left = 0.0
	boss.set("state", 0)
	var y0: float = boss.global_position.y
	boss.current_health = int(boss.max_health * 0.6)
	boss._update_teleport(0.016, null)
	check(absf(boss.global_position.y - y0) > 100.0, "con poca vida se teletransporta a otro piso (%.0f → %.0f)" % [y0, boss.global_position.y])
	check(boss.min_x >= 300.0 and boss.max_x - boss.min_x < 4000.0, "y queda limitado al tramo de ese piso")
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
