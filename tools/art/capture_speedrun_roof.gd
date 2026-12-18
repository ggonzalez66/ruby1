extends SceneTree

# Capturas de la segunda tanda del rework de speedrun: entrada al recinto, extractor con líquido y expuesto,
# prensa con plataforma, sierra, torreta, indicador de salida y la azotea con la antena.
# Guarda PNG en RUBY1_CAPTURE_DIR (o user://).

func _initialize() -> void:
	call_deferred("run")

func shot(name: String) -> void:
	await create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var folder := OS.get_environment("RUBY1_CAPTURE_DIR")
	var path := (folder if not folder.is_empty() else "user://") + "/speedrun2_%s.png" % name
	root.get_texture().get_image().save_png(path)
	print("CAPTURA ", path)

func focus(point: Vector2) -> void:
	var player: CharacterBody2D = get_first_node_in_group(&"player")
	player.global_position = point
	player.velocity = Vector2.ZERO
	for enemy in get_nodes_in_group(&"ruby_enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED

func run() -> void:
	root.size = Vector2i(1152, 648)
	load("res://run_encounter.gd").layout_variants = false
	change_scene_to_file("res://factory_outdoor.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	var entrance: Node2D = current_scene.get_node("EntranceGate")
	focus(entrance.global_position + Vector2(-260, -2))
	await shot("entrance")
	var director: Node = get_first_node_in_group(&"gauntlet_director")
	var slot: Node2D = director.extractors[0]
	focus(slot.global_position + Vector2(-220, -2))
	slot.take_hit(Vector2.ZERO, 1, 6)
	await create_timer(0.8).timeout
	await shot("extractor_half")
	slot.take_hit(Vector2.ZERO, 1, 99)
	await shot("extractor_exposed")
	var crusher: Node2D = get_nodes_in_group(&"factory_hazards").filter(func(h): return h.kind == "crusher")[0]
	focus(crusher.global_position + Vector2(0, crusher.crusher_head_top() - 10))
	await shot("crusher_top")
	var turret: Node2D = get_nodes_in_group(&"turrets")[0]
	focus(turret.global_position + Vector2.from_angle(deg_to_rad(turret.aim_angle)) * 220.0 + Vector2(0, 60))
	await create_timer(0.8).timeout
	await shot("turret")
	for remaining in director.extractors:
		remaining.force_break()
	focus(Vector2(5000, -2))
	await shot("pointer")
	change_scene_to_file("res://factory_boss.tscn")
	await scene_changed
	await create_timer(0.3).timeout
	var hatch: Node = current_scene.get_node("RoofHatch")
	hatch.unlock(true)
	var antenna: Node2D = current_scene.get_node("RooftopAntenna")
	antenna.set_active(true)
	focus(antenna.global_position + Vector2(-380, -2))
	await shot("rooftop")
	focus(Vector2(2200, -1240))
	await shot("hatch")
	root.get_node("Music").stop()
	unload_current_scene()
	await create_timer(0.3).timeout
	quit()
