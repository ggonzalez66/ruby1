extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(15.0, true, false, true).timeout.connect(func(): quit(1))
	var arena := Node2D.new()
	root.add_child(arena)
	var fence: Area2D = load("res://factory_hazard.gd").new()
	fence.kind = "laser"
	arena.add_child(fence)
	fence.set_physics_process(false)
	fence.clock = fence.warn_time + 0.1
	fence._update_shape()
	var p: CharacterBody2D = load("res://playerr.tscn").instantiate()
	arena.add_child(p)
	p.set_physics_process(false)
	await physics_frame
	var first: Area2D = fence.get_node("EmitterLeft")
	var second: Area2D = fence.get_node("EmitterRight")
	p.attack_mode = p.ATTACK_HEAVY_GROUND
	p._hit_area(first)
	var ok: bool = not first.destroyed and fence.is_active()
	p.attack_targets_hit.clear()
	p.attack_mode = p.ATTACK_HEAVY
	p._hit_area(first)
	await process_frame
	ok = ok and first.destroyed and fence.is_active() and p.velocity.y < 0.0
	p.attack_targets_hit.clear()
	p.attack_mode = p.ATTACK_HEAVY
	p._hit_area(second)
	await process_frame
	ok = ok and second.destroyed and not fence.is_active() and not fence.is_warning() and fence.shape.disabled
	fence.clock += fence.period
	fence._update_shape()
	ok = ok and fence.shape.disabled
	print("RESULTADO: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
