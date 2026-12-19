extends SceneTree

# Pozos de la fábrica (dentro) y de la arena del guardián: las paredes con enredaderas que cuelgan son
# cortas. Los bunnyhops y saltos de carrera pasan por debajo sin engancharse; trepar exige subir con
# doble salto (frontflip) y entonces sí se engancha y llega al piso de arriba.
var checks := 0
var fails := 0
var player: CharacterBody2D
var arena: Node2D
var left_wall: Rect2
var right_wall: Rect2
var upper_top := 0.0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	fails += 0 if ok else 1
	print("  OK   " if ok else "  FAIL ", label)

func rect_of(node: Node) -> Rect2:
	return Rect2(node.position - node.size * 0.5, node.size)

func block(r: Rect2, style: int) -> void:
	var p = load("res://platform.gd").new()
	p.position = r.get_center()
	p.size = r.size
	p.style = style
	arena.add_child(p)

func release_all() -> void:
	for a in ["dash", "move_right", "move_left", "jump"]:
		Input.action_release(a)

func reset(x: float) -> void:
	release_all()
	player.global_position = Vector2(x, -2)
	player.velocity = Vector2.ZERO
	player._stop_sprint()
	player.long_jump_active = false
	player.long_jump_chain_timer = 0.0
	player.bunnyhop_bonus = 0.0
	player.wallride_active = false
	player.wall_cling_timer = 0.0
	player.dash_timer = 0.0
	player.dash_cooldown_timer = 0.0
	for i in 30:
		await physics_frame

# Corre hacia la derecha encadenando bunnyhops. flip_at_x: al pasar esa x en el aire, frontflip mantenido.
func run_hops(flip_at_x: float, ticks: int) -> Dictionary:
	Input.action_press("move_right")
	Input.action_press("dash")
	var touched := false
	var climbed := false
	var flipped := false
	var min_speed := INF
	var hold := 0
	for i in ticks:
		await physics_frame
		if hold > 0:
			hold -= 1
			if hold == 0:
				Input.action_release("jump")
		var x := player.global_position.x
		if i > 40 and player.is_on_floor() and hold == 0 and not flipped:
			Input.action_press("jump")
			hold = 2
		if flip_at_x > 0.0 and not flipped and not player.is_on_floor() and x >= flip_at_x and player.velocity.y >= -40.0:
			Input.action_release("jump")
			await physics_frame
			Input.action_press("jump")
			hold = 20
			flipped = true
		if OS.get_environment("TRACE") != "" and flip_at_x > 0.0 and x > left_wall.position.x - 200.0 and i % 2 == 0:
			print("%3d x%6.0f y%6.0f vx%6.0f vy%6.0f fl%s wall%s ride%s cling%s mantle%s spr%s long%s flip%s jumps%d" % [i, x, player.global_position.y, player.velocity.x, player.velocity.y, player.is_on_floor(), player.is_on_wall(), player.wallride_active, player.wall_cling_timer > 0.0, player.mantle_active, player.is_sprinting, player.long_jump_active, player.frontflip_active, player.air_jumps_remaining])
		# En el pozo: running walljumps de pared a pared (pulsar salto al quedar enganchada).
		if flipped and hold == 0 and (player.wall_cling_timer > 0.0 or (player.wallride_active and player.velocity.y > -200.0)):
			Input.action_press("jump")
			hold = 3
		touched = touched or player.is_on_wall() or player.wallride_active or player.wall_cling_timer > 0.0
		if i > 40 and x < left_wall.position.x and player.is_on_floor():
			min_speed = minf(min_speed, absf(player.velocity.x))
		if player.is_on_floor() and player.global_position.y <= upper_top + 2.0:
			climbed = true
			break
		if flip_at_x <= 0.0 and x > right_wall.end.x + 300.0:
			break
	release_all()
	return {"touched": touched, "climbed": climbed, "flipped": flipped, "x": player.global_position.x, "y": player.global_position.y}

func _run() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func(): quit(1))
	# Geometría real del pozo del piso 1 (factory_indoor.tscn, generada por tools/generate_run_stages.py).
	var level: Node = load("res://factory_indoor.tscn").instantiate()
	var shafts := level.get_children().filter(func(n): return String(n.name).begins_with("F1Shaft"))
	check(shafts.size() == 2, "el piso 1 tiene un pozo con dos paredes (%d)" % shafts.size())
	left_wall = rect_of(shafts[0] if shafts[0].position.x < shafts[1].position.x else shafts[1])
	right_wall = rect_of(shafts[1] if shafts[0].position.x < shafts[1].position.x else shafts[0])
	var slab_l: Rect2
	var slab_r: Rect2
	for n in level.get_children():
		if String(n.name).begins_with("F2Slab"):
			var r := rect_of(n)
			if is_equal_approx(r.end.x, left_wall.end.x):
				slab_l = r
			if is_equal_approx(r.position.x, right_wall.position.x):
				slab_r = r
	level.free()
	upper_top = slab_r.position.y
	var clearance := -left_wall.end.y
	check(clearance >= 170.0 and clearance <= 240.0, "las paredes terminan a %.0f px del suelo (antes 150)" % clearance)
	for name in ["factory_boss.tscn", "tower_finale.tscn"]:
		var boss: Node = load("res://" + name).instantiate()
		var pillar: Node = boss.get_node("ShaftPillarLeft")
		var rect := rect_of(pillar)
		check(rect.size.y <= 140.0 and -rect.end.y > clearance, "%s: el pilar del pozo es una pared corta de enredaderas (%.0f px de largo)" % [name, rect.size.y])
		boss.free()

	arena = Node2D.new()
	root.add_child(arena)
	block(Rect2(0, 0, 9000, 300), 5)
	block(slab_l, 5)
	block(slab_r, 5)
	block(left_wall, 4)
	block(right_wall, 4)
	player = load("res://playerr.tscn").instantiate()
	arena.add_child(player)
	for i in 10:
		await physics_frame

	print("== Bunnyhops por debajo del pozo")
	await reset(left_wall.position.x - 1500.0)
	var hops := await run_hops(-1.0, 400)
	check(not hops.touched, "encadena bunnyhops sin tocar las paredes del pozo (x %.0f)" % hops.x)
	check(hops.x > right_wall.end.x + 300.0, "y sigue de largo")

	print("== Full hop debajo de la pared")
	await reset(left_wall.get_center().x)
	Input.action_press("jump")
	var touched := false
	for i in 50:
		await physics_frame
		touched = touched or player.is_on_ceiling() or player.is_on_wall()
	release_all()
	check(not touched, "un full hop justo debajo no se golpea con la pared")

	print("== Doble salto para trepar")
	await reset(left_wall.position.x - 1500.0)
	var climb := await run_hops(left_wall.end.x + 60.0, 500)
	check(climb.flipped, "hace el frontflip dentro del pozo")
	check(climb.climbed, "con el doble salto se engancha y sube al piso de arriba (y %.0f, piso %.0f)" % [climb.y, upper_top])

	print("RESULTADO: %d/%d %s" % [checks - fails, checks, "OK" if fails == 0 else "FAIL"])
	quit(0 if fails == 0 else 1)
