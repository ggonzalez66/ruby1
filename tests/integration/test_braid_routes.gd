extends SceneTree

# Afueras trenzadas (factory_braid_*.tscn + run_encounter._resolve_braid): cada tramo se abre en ruta alta y
# baja que vuelven a juntarse; la semilla decide cuál conviene y los extractores salen en esa ruta.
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

func alive(name: String) -> bool:
	var node := current_scene.get_node_or_null(name)
	return node != null and not node.is_queued_for_deletion() and node.visible

func _run() -> void:
	root.size = Vector2i(1152, 648)
	load("res://run_encounter.gd").layout_variants = false
	for pilot in [["a", "high"], ["b", "low"]]:
		print("== factory_braid_%s (conviene la ruta %s)" % pilot)
		await open("res://factory_braid_%s.tscn" % pilot[0])
		var director: Node = current_scene.get_node("RunDirector")
		var favored: Dictionary = director.braid_favored
		var other := "low" if pilot[1] == "high" else "high"
		var count_bias: int = favored.values().count(pilot[1])
		check(favored.size() == 4 and count_bias == 3, "4 tramos, 3 favorecen la %s (%s)" % [pilot[1], str(favored)])
		var consistent := true
		for seg in favored:
			var high: bool = favored[seg] == "high"
			consistent = consistent and alive("S%dGeyser" % seg) == high and alive("S%dCrusher0" % seg) == high
			consistent = consistent and alive("S%dHighLaser" % seg) == (not high) and alive("S%dHighSaw" % seg) == (not high)
		check(consistent, "cada tramo solo conserva su variante: géiser y prensas si conviene la alta; láser y sierra si conviene la baja")
		var chosen: Array = director.extractors
		check(chosen.size() == 3 and chosen.all(func(e): return favored[int(e.get_meta(&"braid_segment"))] == String(e.get_meta(&"braid_route"))),
			"los 3 extractores están en la ruta que conviene de su tramo")
		for e in get_nodes_in_group(&"enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		var hero: CharacterBody2D = get_first_node_in_group(&"player")
		if pilot[1] == "high":
			# Géiser de un tramo que favorece la alta: lanza hasta la pasarela alta.
			var seg: int = favored.keys().filter(func(k): return favored[k] == "high")[0]
			var geyser: Node2D = current_scene.get_node("S%dGeyser" % seg)
			hero.global_position = geyser.global_position + Vector2(-60, -2)
			hero.velocity = Vector2.ZERO
			Input.action_press("move_right")
			var top := 0.0
			var landed_high := false
			for _i in range(150):
				await frames(1)
				top = minf(top, hero.global_position.y)
				if hero.is_on_floor() and hero.global_position.y < -500.0:
					landed_high = true
					break
			Input.action_release("move_right")
			check(landed_high, "el géiser lanza a la ruta alta (pico %.0f)" % top)
		else:
			# Ruta baja despejada: se cruza un tramo entero corriendo por el suelo, rompiendo compuertas.
			var seg: int = favored.keys().filter(func(k): return favored[k] == "low")[0]
			var x0: float = 1500.0 + seg * 2600.0
			hero.global_position = Vector2(x0 + 100, -2)
			hero.velocity = Vector2.ZERO
			hero.current_health = hero.max_health
			Input.action_press("move_right")
			Input.action_press("dash")
			var crossed := false
			for _i in range(600):
				await frames(1)
				if hero.global_position.x > x0 + 2500:
					crossed = true
					break
			Input.action_release("move_right")
			Input.action_release("dash")
			check(crossed and hero.global_position.y > -10.0, "la ruta baja se cruza de punta a punta por el suelo (x %.0f)" % hero.global_position.x)
	print("RESULTADO: %d/%d" % [checks - fails, checks])
	quit(1 if fails else 0)
