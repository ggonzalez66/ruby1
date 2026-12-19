extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var state := root.get_node("RunState")
	var ok := true
	var transitions := 0
	for seed in range(24):
		state.start_run(seed)
		var current: Vector2i = state.TOWER_CELL
		var visits := {current: true}
		var first_options: Array = state.return_moves(current, visits)
		ok = ok and first_options.size() == 3 and first_options.any(func(cell): return not state.visited.has(cell))
		for step in range(state.cells.size()):
			if state.cell_type(current) == state.START:
				break
			var options: Array = state.return_moves(current, visits)
			if options.is_empty():
				break
			for option: Vector2i in options:
				ok = ok and option.y <= current.y and not visits.has(option)
			current = options[(seed + step) % options.size()]
			visits[current] = true
			transitions += 1
			var layout: Array = state.return_layout_for(current)
			ok = ok and layout == state.return_layout_for(current)
			for phase in range(layout.size()):
				ok = ok and layout[phase] in range(state.FIGHT_VARIANTS[phase].size())
		ok = ok and state.cell_type(current) == state.START and state.return_moves(current, visits).is_empty()
		var panel := Vector2i(3, 1)
		state.outbound_layouts[panel] = [1, 2, 0]
		var original: Array = state.return_layout_for(panel)
		ok = ok and original == [1, 2, 0]
		original[0] = 0
		ok = ok and state.return_layout_for(panel) == [1, 2, 0]
	state.abort_run()
	print("RESULTADO: %s · %d transiciones" % ["OK" if ok else "FAIL", transitions])
	quit(0 if ok else 1)
