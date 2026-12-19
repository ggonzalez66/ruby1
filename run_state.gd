extends Node

# Autoload "RunState": la run al estilo Slay the Spire que empieza al salir del Árbol Madre por la derecha.
# Guarda el mapa de hexágonos (tipo de cada territorio, visitados y posición), la vida de Viridy entre
# escenas y lleva las transiciones: mapa → territorio → mapa … → Torre (los tres guardianes) → el sol →
# parkour final → el Ruby. Las mejoras y los rubíes siguen en Upgrades (activo durante toda la run).
#
# Territorios: "fight" (campamento de enfrentamiento: fábrica en tres fases), "fountain" (fuente de
# curación) y "shop" (el zorro comerciante). "start" es la casilla de salida y la Torre está encima de la
# última fila, unida a sus casillas centrales.

signal map_changed

const HUB_SCENE := "res://mother_tree.tscn"
const MAP_SCENE := "res://run_map.tscn"
const MAIN_MENU := "res://main_menu.tscn"
const FIGHT_SCENES := ["res://factory_outdoor.tscn", "res://factory_indoor.tscn", "res://factory_boss.tscn"]
const FOUNTAIN_SCENE := "res://fountain.tscn"
const SHOP_SCENE := "res://fox_shop.tscn"
const TOWER_SCENE := "res://tower_finale.tscn"
const PARKOUR_SCENE := "res://sun_world.tscn"
const RED_RETURN_SCENE := "res://red_return.tscn"
const LION_DUEL_SCENE := "res://lion_duel.tscn"
# Variantes de nivel: cada enfrentamiento elige una versión de las afueras y otra de dentro de la fábrica
# con mazos independientes para las dos fases.
const FIGHT_VARIANTS := [
	["res://factory_outdoor.tscn", "res://factory_outdoor_b.tscn", "res://factory_outdoor_c.tscn",
		"res://factory_outdoor_d.tscn", "res://factory_outdoor_e.tscn", "res://factory_outdoor_f.tscn"],
	["res://factory_indoor.tscn", "res://factory_indoor_b.tscn", "res://factory_indoor_c.tscn",
		"res://factory_indoor_d.tscn", "res://factory_indoor_e.tscn", "res://factory_indoor_f.tscn"],
	["res://factory_boss.tscn"],
]
const RUN_SCENES := FIGHT_VARIANTS[0] + FIGHT_VARIANTS[1] + FIGHT_VARIANTS[2] + [
	FOUNTAIN_SCENE, SHOP_SCENE, TOWER_SCENE, PARKOUR_SCENE, LION_DUEL_SCENE, RED_RETURN_SCENE]

const START := "start"
const FIGHT := "fight"
const FOUNTAIN := "fountain"
const SHOP := "shop"
const TOWER := "tower"
const TYPE_NAMES := {
	START: "Inicio", FIGHT: "Campamento · Enfrentamiento", FOUNTAIN: "Fuente de curación",
	SHOP: "Zorro comerciante", TOWER: "La Torre",
}
# Filas del panal de abajo (inicio) hacia arriba: [primera columna, última columna] en coordenadas
# "odd-r" (las filas impares van media casilla a la derecha).
# Con el rework de speedrun la run es más larga: ocho filas de paneles entre el Árbol y la Torre.
const ROWS := [[3, 3], [2, 4], [1, 5], [0, 6], [0, 6], [0, 6], [0, 6], [1, 5]]
# La Torre se alcanza desde estas columnas de la última fila.
const TOWER_COLUMNS := [2, 3, 4]
const TOWER_CELL := Vector2i(3, 8)
# Distrito (índice de DISTRICTS) de cada fila; la Torre es el último.
const ZONE_OF_ROW := [0, 1, 1, 2, 3, 4, 4, 5, 6]
# Primera fila dentro de la Ciudad Negra y su distrito.
const CITY_ROW := 5
const CITY_ZONE := 4
const SPECIALISTS := ["", "", "stinger", "hound", "shield", "restorer"]
const TACTICS := ["", "Dos parries cargan un hechizo.", "Aguijón: corta su embestida.",
	"Sabueso: usa parry, no bloqueo.", "Escudero: ataca por detrás.", "Reparador: derríbalo primero."]
const DISTRICTS := ["Árbol Madre", "Bosque de savia", "Marisma azul", "Tala de ceniza",
	"Muralla de escoria", "Fundición de rubíes", "La Torre"]
const DISTRICT_COLORS := [Color("a1e891"), Color("b5e481"), Color("64dfed"), Color("ffbf72"),
	Color("ff8560"), Color("ff638a"), Color("ffdc72")]
const FADE_TIME := 0.22

var active := false
var map_seed := 0
# Vector2i(columna, fila) -> tipo.
var cells := {}
var visited := {}
# Las variantes de ida se conservan por panel, no por posición en el mazo.
var outbound_layouts := {}
var outbound_depths := {}
var returning := false
var return_visited := {}
var return_phase := -1
var return_elapsed := 0.0
var return_shortcut := false
var current := Vector2i(3, 0)
var fights_cleared := 0
# Resultado de la carrera al Ruby contra el León Blanco (sun_race.gd): tiempo, si ganaste y la vida.
var sun_race: Dictionary = {}
# Resumen de la run completada para la cinemática del Árbol Madre (mother_tree_ending.gd).
var ending: Dictionary = {}
# Intentos del duelo contra el León Blanco (lion_duel.gd).
var duel_attempts := 0
# Vida guardada entre escenas (-1 = llena).
var health := -1
var max_health := 100
var finished := false
var fade_layer: CanvasLayer
var fade_rect: ColorRect
var changing := false
# Variante elegida para cada fase del enfrentamiento actual; las pruebas la fijan apagando layout_variants.
var layout_variants := true
var layout_decks := {}
var fight_layout: Array = [0, 0, 0]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	fade_layer = CanvasLayer.new()
	fade_layer.layer = 90
	add_child(fade_layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade_rect)

# ---------- Ciclo de la run

func start_run(seed_value: int = -1) -> void:
	_clear_return()
	# Al salir del Árbol Madre: estadísticas, estilo y mejoras desde cero y un mapa nuevo.
	Stats.reset()
	Ferocity.reset()
	Stats.set_meta(&"defeated_bosses", [])
	Stats.set_meta(&"last_boss", -1)
	Upgrades.begin_run()
	active = true
	finished = false
	fights_cleared = 0
	sun_race = {}
	ending = {}
	duel_attempts = 0
	layout_decks.clear()
	health = -1
	map_seed = seed_value if seed_value >= 0 else randi()
	generate_map(map_seed)
	map_changed.emit()

func abort_run() -> void:
	# Menú principal, abandonar o morir: se pierde todo lo de la run.
	active = false
	finished = false
	Upgrades.end_run()
	_clear_return()

func generate_map(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	cells.clear()
	visited.clear()
	outbound_layouts.clear()
	outbound_depths.clear()
	for row in range(ROWS.size()):
		for column in range(ROWS[row][0], ROWS[row][1] + 1):
			cells[Vector2i(column, row)] = FIGHT
	current = Vector2i(ROWS[0][0], 0)
	cells[current] = START
	visited[current] = true
	# Primera fila: siempre enfrentamientos (hacen falta rubíes antes del primer zorro).
	for row in range(2, ROWS.size()):
		var row_cells: Array = cells.keys().filter(func(cell): return cell.y == row)
		for cell in row_cells:
			var roll := rng.randf()
			cells[cell] = FOUNTAIN if roll < 0.2 else (SHOP if roll < 0.4 else FIGHT)
		# Cada fila trae al menos una fuente, un zorro y dos enfrentamientos.
		for kind in [FOUNTAIN, SHOP]:
			if not row_cells.any(func(cell): return cells[cell] == kind):
				var fights: Array = row_cells.filter(func(cell): return cells[cell] == FIGHT)
				cells[fights[rng.randi() % fights.size()]] = kind
		while row_cells.filter(func(cell): return cells[cell] == FIGHT).size() < 2:
			var others: Array = row_cells.filter(func(cell): return cells[cell] != FIGHT)
			cells[others[rng.randi() % others.size()]] = FIGHT
	# Dos zorros juntos no aportan nada: el segundo pasa a ser un enfrentamiento.
	for cell in cells.keys():
		if cells[cell] == SHOP:
			for other in neighbors(cell):
				if cells.get(other, "") == SHOP:
					cells[other] = FIGHT

func neighbors(cell: Vector2i) -> Array:
	# Vecinos en un panal "odd-r" (columna, fila con la fila 0 abajo).
	var odd := cell.y % 2 == 1
	var deltas := [Vector2i(1, 0), Vector2i(-1, 0)]
	if odd:
		deltas += [Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, -1)]
	else:
		deltas += [Vector2i(-1, 1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(0, -1)]
	var result := []
	for delta in deltas:
		var other: Vector2i = cell + delta
		if cells.has(other):
			result.append(other)
	if cell.y == ROWS.size() - 1 and cell.x in TOWER_COLUMNS:
		result.append(TOWER_CELL)
	return result

func cell_type(cell: Vector2i) -> String:
	return TOWER if cell == TOWER_CELL else String(cells.get(cell, ""))

func available_moves() -> Array:
	# Se avanza a un hexágono vecino sin visitar, hacia arriba o de lado (nunca hacia abajo), y solo si
	# desde él la Torre sigue alcanzable: nunca hay callejones sin salida.
	var moves := []
	if active and returning:
		return return_moves(current, return_visited)
	if not active or current == TOWER_CELL:
		return moves
	for cell in neighbors(current):
		if cell == TOWER_CELL:
			moves.append(cell)
		elif not visited.has(cell) and cell.y >= current.y and _tower_reachable(cell):
			moves.append(cell)
	return moves

# El mapa de vuelta usa otro conjunto de visitas: la ida solo informa el dibujo.
func return_moves(from: Vector2i, returning_visited: Dictionary) -> Array:
	var candidates: Array = _return_neighbors(from)
	return candidates.filter(func(cell): return not returning_visited.has(cell) and _tree_reachable(cell, returning_visited))

func _return_neighbors(from: Vector2i) -> Array:
	if from == TOWER_CELL:
		return TOWER_COLUMNS.map(func(column): return Vector2i(column, ROWS.size() - 1))
	if not cells.has(from) or cell_type(from) == START:
		return []
	return neighbors(from).filter(func(cell): return cell.y <= from.y)

func _tree_reachable(from: Vector2i, returning_visited: Dictionary) -> bool:
	var seen := {from: true}
	var queue := [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell_type(cell) == START:
			return true
		for next in _return_neighbors(cell):
			if not seen.has(next) and not returning_visited.has(next):
				seen[next] = true
				queue.append(next)
	return false

func return_layout_for(cell: Vector2i) -> Array:
	if outbound_layouts.has(cell):
		return outbound_layouts[cell].duplicate()
	var layout := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([map_seed, cell, "red_return"])
	for options in FIGHT_VARIANTS:
		layout.append(rng.randi_range(0, options.size() - 1))
	return layout

func _tower_reachable(from: Vector2i) -> bool:
	var seen := {from: true}
	var queue := [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for other in neighbors(cell):
			if other == TOWER_CELL:
				return true
			if not seen.has(other) and not visited.has(other) and other.y >= cell.y:
				seen[other] = true
				queue.append(other)
	return false

func enter(cell: Vector2i) -> bool:
	if changing or not cell in available_moves():
		return false
	if returning:
		_enter_return_panel(cell)
		return true
	current = cell
	visited[cell] = true
	map_changed.emit()
	match cell_type(cell):
		FIGHT:
			_pick_fight_layout()
			outbound_layouts[cell] = fight_layout.duplicate()
			outbound_depths[cell] = fights_cleared
			change_scene(fight_scene(0))
		FOUNTAIN:
			change_scene(FOUNTAIN_SCENE)
		SHOP:
			change_scene(SHOP_SCENE)
		TOWER:
			change_scene(TOWER_SCENE)
	return true

func inside_city(cell: Vector2i) -> bool:
	return cell.y >= CITY_ROW

func zone(row: int) -> int:
	return ZONE_OF_ROW[clampi(row, 0, ZONE_OF_ROW.size() - 1)]

func district(cell: Vector2i) -> String:
	return DISTRICTS[zone(cell.y)]

func depth() -> int:
	# Dificultad de los enfrentamientos: 1 en el primero y sube con cada uno superado.
	return fights_cleared + 1

func _pick_fight_layout() -> void:
	for phase in range(FIGHT_VARIANTS.size()):
		if not layout_variants or FIGHT_VARIANTS[phase].size() == 1:
			fight_layout[phase] = 0
			continue
		var deck: Array = layout_decks.get(phase, [])
		if deck.is_empty():
			deck = range(FIGHT_VARIANTS[phase].size())
			deck.shuffle()
			if layout_decks.has(phase) and deck.back() == fight_layout[phase]:
				deck.push_front(deck.pop_back())
			layout_decks[phase] = deck
		fight_layout[phase] = deck.pop_back()

func fight_scene(phase: int) -> String:
	var options: Array = FIGHT_VARIANTS[phase]
	return options[clampi(int(fight_layout[phase]), 0, options.size() - 1)]

func fight_phase_of(scene_path: String) -> int:
	for phase in range(FIGHT_VARIANTS.size()):
		if scene_path in FIGHT_VARIANTS[phase]:
			return phase
	return -1

func next_fight_phase(scene_path: String) -> void:
	# Afueras → dentro de la fábrica → el guardián (en la variante elegida para este enfrentamiento).
	var index := fight_phase_of(scene_path)
	if index >= 0 and index + 1 < FIGHT_VARIANTS.size():
		change_scene(fight_scene(index + 1))

func complete_fight() -> void:
	fights_cleared += 1
	return_to_map()

func return_to_map() -> void:
	change_scene(MAP_SCENE)

func go_to_parkour() -> void:
	# Tras los tres guardianes, el sol absorbe a Viridy y, desde el blanco, aparece el camino al Ruby.
	fade_rect.color = Color(1.0, 0.97, 0.85, 1.0)
	change_scene(PARKOUR_SCENE, false)

func go_to_lion_duel() -> void:
	# Tras la carrera del sol: el duelo contra el León Blanco (con la vida con la que llegaste).
	fade_rect.color = Color(1.0, 0.97, 0.85, 1.0)
	change_scene(LION_DUEL_SCENE, false)

func go_to_red_return() -> void:
	if not active or finished or changing:
		return
	returning = true
	return_visited = {TOWER_CELL: true}
	return_phase = -1
	return_elapsed = 0.0
	current = TOWER_CELL
	Ferocity.set_ruby_return(true)
	fade_rect.color = Color(1.0, 0.84, 0.81, 1.0)
	change_scene(RED_RETURN_SCENE, false)

func _process(delta: float) -> void:
	if active and returning and not get_tree().paused:
		return_elapsed += delta

func _clear_return() -> void:
	returning = false
	return_visited.clear()
	return_phase = -1
	return_elapsed = 0.0
	return_shortcut = false
	Ferocity.set_ruby_return(false)

func finish_return_prologue(shortcut: bool) -> void:
	if not active or not returning or changing:
		return
	return_shortcut = shortcut
	return_to_map()

func _enter_return_panel(cell: Vector2i) -> void:
	current = cell
	return_visited[cell] = true
	map_changed.emit()
	match cell_type(cell):
		START:
			go_to_ending({"return_time": return_elapsed, "shortcut": return_shortcut, "return_panels": return_visited.size() - 1})
		FIGHT:
			fight_layout = return_layout_for(cell)
			_enter_reverse_stage(FIGHT_VARIANTS.size() - 1)
		FOUNTAIN:
			change_scene(FOUNTAIN_SCENE)
		SHOP:
			change_scene(SHOP_SCENE)

func _enter_reverse_stage(phase: int) -> void:
	return_phase = phase
	Ferocity.return_wrath_used = false
	change_scene(_reverse_scene(fight_scene(phase)))

func _reverse_scene(path: String) -> String:
	return path.replace(".tscn", "_rev.tscn")

func stage_seed_depth() -> int:
	return int(outbound_depths.get(current, fights_cleared)) if returning else fights_cleared

func _finish_reverse_stage(room: Node) -> void:
	if not active or not returning or changing or return_phase < 0 or room != get_tree().current_scene:
		return
	var player := room.get_node_or_null("Playerr")
	if player == null or player.dead:
		return
	if return_phase > 0:
		_enter_reverse_stage(return_phase - 1)
	else:
		return_phase = -1
		return_to_map()


func go_to_ending(extra: Dictionary = {}) -> void:
	# Al salir de la vuelta del León Rojo: se guarda el resumen, se cierra la run y, en el Árbol Madre,
	# la cinemática de devolver el Ruby1 (mother_tree_ending.gd, la crea sanctuary.gd).
	ending = {"fights": fights_cleared, "sun_race": sun_race.duplicate(), "duel_attempts": duel_attempts}
	ending.merge(extra)
	abort_run()
	fade_rect.color = Color(0.85, 1.0, 0.9, 1.0)
	change_scene(HUB_SCENE, false)

func finish_victory(screen: Node) -> void:
	# Al fundirse con el Ruby: pantalla de run completada y fin de la run.
	finished = true
	screen.title_text = "¡RUN COMPLETADA!"
	screen.title_label.text = screen.title_text
	screen.message_text = "Llegaste al Ruby1 · Enfrentamientos superados: %d" % fights_cleared
	if not sun_race.is_empty():
		screen.message_text += "\nCarrera al Ruby: %.1f s · %s" % [float(sun_race.get("time", 0.0)),
			"le ganaste al León Blanco" if sun_race.get("won", false) else "el León Blanco llegó primero (%.1f s)" % float(sun_race.get("lion_time", 0.0))]
	screen.show_custom_buttons([["Volver al Árbol Madre", return_to_hub], ["Menú principal", go_to_main_menu]])
	abort_run()

func show_defeat(screen: Node) -> void:
	screen.title_text = "FIN DE LA RUN"
	screen.title_label.text = screen.title_text
	screen.message_text = "Enfrentamientos superados: %d · Hexágonos recorridos: %d" % [fights_cleared, visited.size() - 1]
	if returning:
		screen.message_text += "\nVuelta del León Rojo: %.2f s · Paneles: %d" % [return_elapsed, return_visited.size() - 1]
	screen.show_custom_buttons([["Volver al Árbol Madre", return_to_hub], ["Menú principal", go_to_main_menu]])
	abort_run()
	screen.show_results()

func return_to_hub() -> void:
	abort_run()
	change_scene(HUB_SCENE)

func go_to_main_menu() -> void:
	abort_run()
	change_scene(MAIN_MENU)

# ---------- Viridy entre escenas

func in_run_scene(node: Node) -> bool:
	return active and node != null and (node.scene_file_path in RUN_SCENES or (returning and return_phase >= 0 and node.scene_file_path == _reverse_scene(fight_scene(return_phase))))

func attach_player(player: Node) -> void:
	# Lo llama cada Viridy al entrar al árbol: en una escena de la run recupera la vida guardada.
	if not is_instance_valid(player) or not in_run_scene(player.get_parent()):
		return
	if returning:
		player.charge_glow_material.set_shader_parameter("ruby_amount", 1.0)
		if return_phase >= 0:
			player.facing = -1
			player._update_facing_visual()
			var scene: Node = player.get_parent()
			var exit := scene.get_node_or_null("ReturnExit")
			if exit != null:
				exit.reached.connect(_finish_reverse_stage.bind(scene), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	max_health = player.max_health
	if health > 0:
		player.current_health = mini(health, player.max_health)
		player.health_changed.emit(player.current_health, player.max_health)
	if not player.health_changed.is_connected(_on_health_changed):
		player.health_changed.connect(_on_health_changed)

func _on_health_changed(value: int, maximum: int) -> void:
	if active:
		health = value
		max_health = maximum

func stored_health() -> int:
	return max_health if health < 0 else health

# ---------- Transiciones

func change_scene(path: String, fade := true) -> void:
	if changing:
		return
	changing = true
	var tree := get_tree()
	# Con pantalla, la transición de fuego jade (SceneFade); sin ella (pruebas), el fundido a negro.
	if fade and SceneFade.available() and fade_rect.color.a <= 0.0:
		await SceneFade.cover()
		tree.paused = false
		Engine.time_scale = TimeControl.base_scale()
		tree.change_scene_to_file(path)
		changing = false
		SceneFade.reveal()
		return
	if fade:
		fade_rect.color = Color(0.0, 0.0, 0.0, fade_rect.color.a)
		var tween := create_tween()
		tween.tween_property(fade_rect, "color:a", 1.0, FADE_TIME)
		await tween.finished
	tree.paused = false
	Engine.time_scale = TimeControl.base_scale()
	tree.change_scene_to_file(path)
	changing = false
	if fade_rect.color.a > 0.0:
		var back := create_tween()
		back.tween_interval(0.05)
		back.tween_property(fade_rect, "color:a", 0.0, FADE_TIME)
