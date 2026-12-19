extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	create_timer(12.0, true, false, true).timeout.connect(func(): quit(1))
	var foes: Array[Area2D] = []
	for script in ["chaser_dummy", "shield_bearer"]:
		var foe: Area2D = load("res://%s.gd" % script).new()
		foe.position = Vector2(300.0 * foes.size(), 100.0)
		root.add_child(foe)
		foe.set_physics_process(false)
		foes.append(foe)
	await physics_frame
	var ok := true
	for foe in foes:
		foe.lunge_left = 30.0
		for side in [-1, 1]:
			foe.facing = side
			var segment: PackedVector2Array = foe._reach_warning_segment() if foe.has_method("_reach_warning_segment") else PackedVector2Array()
			var aligned: bool = segment.size() == 2 and is_equal_approx(segment[0].y - foe.global_position.y, foe.arm.position.y) and is_equal_approx(segment[1].y, segment[0].y) and is_equal_approx((segment[1].x - segment[0].x) * side, foe.attack_reach + 30.0)
			ok = ok and aligned
			print(foe.get_script().resource_path, " lado ", side, ": ", "OK" if aligned else "FAIL")
		foe.queue_free()
	await process_frame
	print("RESULTADO: ", "OK" if ok else "FAIL")
	quit(0 if ok else 1)
