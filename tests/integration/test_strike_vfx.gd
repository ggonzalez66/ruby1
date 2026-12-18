extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("OK " if ok else "FAIL ", label)

func _run() -> void:
	var arena := Node2D.new()
	root.add_child(arena)
	for side in [-1, 1]:
		var p: CharacterBody2D = load("res://playerr.tscn").instantiate()
		arena.add_child(p)
		await physics_frame
		p.facing = side
		p._update_facing_visual()
		p.velocity.x = 720 * side
		p._start_uppercut_attack(true)
		for i in 4:
			await physics_frame
		var trail: Line2D = p.get_node_or_null("UppercutTrail")
		check(trail != null and trail.get_point_count() >= 3, "estela continua, lado %d" % side)
		if trail != null and trail.get_point_count() >= 3:
			var old := trail.to_global(trail.points[-1])
			var start := p.global_position
			for i in 3:
				await physics_frame
			var tip := trail.to_global(trail.points[-1])
			var offset := tip - p.global_position
			check(offset.x * side > 26 and offset.x * side < 33 and offset.y < -95 and offset.y > -101, "punta adelantada al guante")
			check(absf(start.x - p.global_position.x) > 20 and (tip - old).is_equal_approx(p.global_position - start), "sigue el avance lateral")
			check(trail.to_local(old) in trail.points, "la muestra anterior queda en el mundo")
			p._cancel_all_states()
			await physics_frame
			check(is_instance_valid(trail) and trail.to_global(trail.points[-1]).is_equal_approx(tip), "al cancelar deja de emitir sin arrastrar la cola")
			for i in 24:
				await physics_frame
			check(is_instance_valid(trail) and trail.visible and trail.modulate.a >= 0.7, "sigue visible tras 0,4 s")
			if is_instance_valid(trail):
				check(trail.to_global(trail.points[-1]).is_equal_approx(tip), "la estela persistente no sigue al jugador")
			for i in 48:
				await physics_frame
			check(not is_instance_valid(trail), "libera la estela tras disiparse")
		p._cancel_all_states()
		p.attack_cooldown_timer = 0.0
		for hit in 2:
			check(p.combo.request(), "inicia zarpazo %d" % (hit + 1))
			for pose in 2:
				p.combo.elapsed = p.combo.startup + p.combo.active_time * (0.05 if pose == 0 else 0.68)
				p._update_attack_animation()
				p._update_character_animation()
				var slash: Sprite2D = p.claw_slash_sprite
				var hand: Vector2 = [[Vector2(44,-39), Vector2(32,-32)], [Vector2(28,-72), Vector2(30,-81)]][hit][pose]
				hand.x *= side
				check(slash.visible and slash.global_position.distance_to(p.global_position + hand) < 7, "corte en la garra, lado %d golpe %d pose %d" % [side, hit + 1, pose])
				var axis := slash.global_transform.basis_xform(Vector2(1, 1 if slash.flip_v else -1)).normalized()
				check(axis.x * side > 0.45 and axis.y * (1 if hit == 0 else -1) > 0.48, "baja y luego sube hacia delante")
			p.combo._finish()
		p.queue_free()
		await process_frame
	print("RESULTADO: %d fallos" % failures)
	quit(1 if failures else 0)
