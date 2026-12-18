extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var state = root.get_node("RunState")
	var upgrades = root.get_node("Upgrades")
	state.start_run(812)
	change_scene_to_file("res://factory_boss.tscn")
	await scene_changed
	await physics_frame
	var director = current_scene.get_node("RunDirector")
	director.phase = director.Phase.BOSS
	# Sin azotea: prueba el camino clásico (mejora y portal); la antena se prueba en test_run_map.
	director.antenna = null
	director.on_bosses_defeated()
	var menu = director.upgrade_menu
	for tick in range(200):
		if menu.is_open():
			break
		await physics_frame
	if not menu.is_open() or not menu.continue_button.is_visible_in_tree():
		printerr("FAIL: no aparece la opción de continuar sin mejora")
		quit(1)
		return
	var before := [upgrades.rubies, upgrades.owned.duplicate(true), upgrades.element_slots.duplicate(true), upgrades.weapon]
	assert(root.gui_get_focus_owner() != menu.continue_button)
	menu.continue_button.grab_focus()
	var event := InputEventAction.new()
	event.action = "ui_accept"
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame
	await physics_frame
	assert(not paused and not menu.is_open() and director.portals.size() == 1)
	assert(director.portals[0].is_inside_tree())
	assert(director.portals[0].label_text == "AL MAPA")
	assert(before == [upgrades.rubies, upgrades.owned, upgrades.element_slots, upgrades.weapon])
	menu = load("res://upgrade_menu.gd").new()
	current_scene.add_child(menu)
	menu.open()
	menu.continue_button.pressed.emit()
	assert(menu.is_open() and menu.stage == menu.Stage.SHOP and paused)
	assert(before == [upgrades.rubies, upgrades.owned, upgrades.element_slots, upgrades.weapon])
	root.get_node("Music").stop()
	paused = false
	unload_current_scene()
	await create_timer(0.4).timeout
	print("RESULTADO: sin mejora, portal y tienda OK")
	quit()
