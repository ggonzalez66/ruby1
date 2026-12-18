extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	var dir := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dir)
	root.size = Vector2i(1152, 648)
	var arena := Node2D.new()
	root.add_child(arena)
	var camera := Camera2D.new()
	arena.add_child(camera)
	camera.zoom = Vector2(2, 2)
	var actors := []
	for side in [1, -1]:
		var p: CharacterBody2D = load("res://playerr.tscn").instantiate()
		arena.add_child(p)
		p.position = Vector2(-180 * side, 140)
		p.facing = side
		p._update_facing_visual()
		p.velocity.x = 720 * side
		p._start_uppercut_attack(true)
		actors.append(p)
	for i in 23:
		await physics_frame
		if i in [5, 11, 17]:
			await snap(dir, "upper%d" % i)
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	for p in actors:
		p._cancel_all_states()
		p.attack_cooldown_timer = 0.0
		p.position = Vector2(-110 * p.facing, 52)
	for hit in 2:
		for p in actors:
			p.combo.request()
		for tick in 3:
			for p in actors:
				p.combo.elapsed = p.combo.startup + tick / 60.0
				p._update_attack_animation()
				p._update_character_animation()
			await snap(dir, "light%d_%d" % [hit+1, tick])
		for p in actors:
			p.combo._finish()
	quit()

func snap(dir: String, title: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	print(title, " ", img.get_size(), " ", img.save_png(dir.path_join(title + ".png")))
