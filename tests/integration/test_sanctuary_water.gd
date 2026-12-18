extends SceneTree

const ZONE := preload("res://water_zone.gd")

func _initialize() -> void:
	call_deferred("run")
	create_timer(15.0, true, false, true).timeout.connect(func(): quit(1))

func run() -> void:
	for scene in ["sanctuary", "mother_tree"]:
		change_scene_to_file("res://%s.tscn" % scene)
		await scene_changed
		await physics_frame
		var pool := ZONE.at(self, Vector2(2460, 154))
		if pool == null:
			printerr("FAIL: falta agua de etapa en ", scene)
			quit(1)
			return
		assert(pool.surface_y() == 96 and pool.draw_body)
		assert(pool.contains(Vector2(4010, 216)))
		assert(not pool.contains(Vector2(2020, 240)))
		assert(not pool.contains(Vector2(4380, 240)))
		assert(not pool.contains(Vector2(3000, 90)))
		var player = current_scene.player
		var dry_speed: float = player.max_speed
		assert(not player.in_water)
		for x in [2440, 3990]:
			player.position = Vector2(x, 175)
			await physics_frame
			await physics_frame
			assert(player.in_water and player.max_speed < dry_speed)
			player.position = Vector2(2940, -70)
			await physics_frame
			await physics_frame
			assert(not player.in_water and is_equal_approx(player.max_speed, dry_speed))
		assert(current_scene.has_node("SpringWaterfall"))
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.4).timeout
	print("RESULTADO: laguna, ambas orillas, física y cascada OK en santuario y hub")
	quit()
