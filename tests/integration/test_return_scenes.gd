extends SceneTree

# Vuelta del León Rojo: las salas *_rev.tscn arrancan donde terminaba la ida, sin extractores ni guardián, y
# tocar el ReturnExit de la entrada original emite `reached` sin condición de combate.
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
	await frames(30)

func _run() -> void:
	root.size = Vector2i(1152, 648)
	load("res://run_encounter.gd").layout_variants = false
	var paths: Array = []
	for suffix in ["", "_b", "_c", "_d", "_e", "_f"]:
		paths.append("res://factory_outdoor%s_rev.tscn" % suffix)
		paths.append("res://factory_indoor%s_rev.tscn" % suffix)
	paths.append("res://factory_boss_rev.tscn")
	for path in paths:
		var name: String = path.get_file()
		await open(path)
		var director: Node = current_scene.get_node("RunDirector")
		var goal: Area2D = current_scene.get_node_or_null("ReturnExit")
		var hero: CharacterBody2D = get_first_node_in_group(&"player")
		check(goal != null and director.return_trip, "%s: tiene ReturnExit y el director en modo vuelta" % name)
		if goal == null:
			continue
		var active := get_nodes_in_group(&"extractors").filter(func(e): return e.is_active())
		check(active.is_empty() and director.extractors.is_empty(), "%s: sin extractores activos" % name)
		check(get_nodes_in_group(&"bosses").is_empty(), "%s: sin guardián" % name)
		var start_gap: float = hero.global_position.distance_to(goal.global_position)
		var climb: float = goal.global_position.y - hero.global_position.y
		check(start_gap > 3000.0 or climb > 1000.0, "%s: Viridy arranca lejos de la entrada (%.0f px, %.0f px más arriba)" % [name, start_gap, climb])
		if name == "factory_boss_rev.tscn":
			var hatch: Node = current_scene.get_node("RoofHatch")
			check(hero.global_position.y < -1600.0 and not hatch.locked, "factory_boss_rev: arranca en la azotea con la escotilla rompible")
		for e in get_nodes_in_group(&"enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		var reached := [false]
		goal.reached.connect(func(): reached[0] = true)
		await frames(60)
		check(not director.cleared and not reached[0], "%s: no se da por terminada sola" % name)
		hero.global_position = goal.global_position + Vector2(0, -4)
		hero.velocity = Vector2.ZERO
		for _i in range(30):
			await frames(1)
			if reached[0]:
				break
		check(reached[0], "%s: tocar la entrada emite reached, con los enemigos vivos" % name)
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
