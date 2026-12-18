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
		check(slots.size() >= 5 and gates.size() == slots.size() * 2, "%s: %d puestos, cada uno con dos compuertas" % [path.get_file(), slots.size()])
		check(slots.any(func(s): return s.get_meta(&"route", "") == "risk") and slots.any(func(s): return s.get_meta(&"route", "") == "safe"), "%s: puestos en ruta segura y arriesgada" % path.get_file())
		check(get_nodes_in_group(&"factory_hazards").size() >= 5, "%s: peligros en la sala (%d)" % [path.get_file(), get_nodes_in_group(&"factory_hazards").size()])
		var bounds: StaticBody2D = current_scene.get_node("BoundaryRight")
		check(bounds.global_position.x > 6000.0, "%s: sala grande (%.0f px)" % [path.get_file(), bounds.global_position.x])
		check(director.objective_mode() and director.remaining_extractors() == director.extractors_total, "%s: objetivo de extractores" % path.get_file())

	print("== Compuerta y extractor")
	await open("res://factory_outdoor.tscn")
	await quiet()
	var player: CharacterBody2D = get_first_node_in_group(&"player")
	var gate: Area2D = get_nodes_in_group(&"breakable_gates")[0]
	check(is_instance_valid(gate.blocker), "la compuerta cerrada bloquea el paso")
	gate.take_hit(gate.global_position - Vector2(80, 0), 1, 1)
	await frames(2)
	check(gate.broken and gate.blocker == null and gate.debris.size() > 3, "un solo golpe la revienta y vuelan los pedazos")
	var second: Area2D = get_nodes_in_group(&"breakable_gates")[2]
	player.global_position = second.global_position + Vector2(-55, -2)
	await frames(2)
	player.velocity = Vector2(900, 0)
	second._physics_process(0.016)
	check(second.broken, "entrar a toda carrera también la rompe")
	var slot: Area2D = get_first_node_in_group(&"gauntlet_director").extractors[0]
	slot.take_hit(Vector2.ZERO, 1, 3)
	check(slot.is_active() and slot.health < slot.max_health, "el extractor aguanta algunos golpes")
	slot.take_hit(Vector2.ZERO, 1, 99)
	check(not slot.is_active(), "y se rompe")

	print("== Peligros")
	var steam: Area2D = get_nodes_in_group(&"factory_hazards").filter(func(h): return h.kind == "steam")[0]
	player.global_position = steam.global_position + Vector2(0, -2)
	player.velocity = Vector2.ZERO
	player.invulnerability_timer = 0.0
	var before: int = player.current_health
	steam.clock = steam.warn_time + 0.05
	await frames(3)
	check(player.current_health < before and player.velocity.y < -500.0, "el vapor quema y lanza hacia arriba")

	print("== Arena con pisos y teletransporte")
	await open("res://factory_boss.tscn")
	var arena_director: Node = get_first_node_in_group(&"gauntlet_director")
	var perches: Array = current_scene.get_children().filter(func(n): return n is Marker2D and n.has_meta(&"boss_perch"))
	check(perches.size() == 4, "cuatro pisos de destino en la arena")
	check(current_scene.has_node("ShaftPillarLeft") and current_scene.has_node("Bridge"), "pozos de walljump y puente alto")
	arena_director.spawner.spawn_round()
	await frames(10)
	var boss: Node2D = get_nodes_in_group(&"boss")[0]
	boss.combat_started = true
	boss.ruby_core.spawn_grace_left = 0.0
	boss.set("state", 0)
	var y0: float = boss.global_position.y
	boss.current_health = int(boss.max_health * 0.6)
	boss._update_teleport(0.016, null)
	if absf(boss.global_position.y - y0) < 100.0:
		print("DEBUG warn=%s holds=%s open=%s state=%s pending=%s perches=%d" % [boss.is_warning(), boss.ruby_core.holds_actor(), boss.ruby_core.is_open(), boss.get("state"), boss.teleport_pending, boss.perches().size()])
	check(absf(boss.global_position.y - y0) > 100.0, "con poca vida se teletransporta a otro piso (%.0f → %.0f)" % [y0, boss.global_position.y])
	check(boss.min_x >= 300.0 and boss.max_x - boss.min_x < 3400.0, "y queda limitado al tramo de ese piso")
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
