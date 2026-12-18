extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("OK " if ok else "FAIL ", label)

func _run() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func(): quit(1))
	var scene: Node = load("res://factory_boss.tscn").instantiate()
	var spawner: Node = scene.get_node("BossSpawner")
	check(spawner.factory_roster, "la arena del roguelike usa el reparto nuevo")
	scene.remove_child(spawner)
	root.add_child(spawner)
	scene.free()
	var stats := root.get_node("Stats")
	stats.set_meta(spawner.DEFEATED_META, [0, 1, 2, 3])
	var player: CharacterBody2D = load("res://playerr.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	var encountered: Array[int] = []
	for i in range(3):
		spawner.spawn_round()
		var boss: Area2D = spawner.bosses[0]
		boss.set_physics_process(false)
		var index: int = spawner.boss_index
		check(index in [6, 7, 8] and index not in encountered, "el guardián no se repite")
		check(boss.pattern == index - 6, "patrón registrado para %s" % boss.boss_name)
		encountered.append(index)
		player.global_position = boss.global_position + Vector2(135, 0)
		boss._face(player)
		boss.combat_started = true
		var origin := boss.global_position
		boss._start_warning(player)
		check(boss.is_warning() and boss.warning_label.visible, "muestra el aviso")
		boss._boss_process(1.0, player)
		check(boss.state == boss.State.STRIKE and not boss.warning_label.visible, "ejecuta su ataque")
		boss._boss_process(0.02, player)
		check((boss.global_position != origin) if index == 6 else boss.lanes.size() == 3, "embestida o secuencia de tres zonas")
		boss.on_deflected(player)
		check(boss.state == boss.State.RECOVERY, "parry abre recuperación")
		boss._defeat()
		check(index in stats.get_meta(spawner.DEFEATED_META, []), "su derrota entra al historial de la run")
		await process_frame
	spawner.queue_free()
	player.queue_free()
	await process_frame
	print("RESULTADO: %d fallos" % failures)
	quit(1 if failures else 0)
