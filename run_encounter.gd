extends "res://gauntlet_director.gd"

# Director de un territorio de combate de la run (RunState). Reutiliza el del Gauntlet: enemigos con
# sigilo, escalado de vida/postura/elementos (round_number = profundidad de la run), Enfoque, aliados,
# guardianes y menú de mejoras. Cada enfrentamiento tiene tres fases, una escena cada una:
#   1. OUTDOOR · afueras de la fábrica: al destruir los extractores de rubí activos se abre la puerta.
#   2. INDOOR · dentro, varios pisos: igual, la puerta del guardián se abre al destruir los extractores.
#   3. BOSS · la sala del guardián: al vencerlo se abre la escotilla de la azotea (RoofHatch) y se activa la
#      antena concentradora (rooftop_antenna.gd); al ejecutarla termina la etapa: mejora gratis y al mapa.
# Speedrun: en las fases 1 y 2 no hace falta matar a nadie. Los extractores (extractor.gd) están en
# recintos con compuerta rompible (breakable_gate.gd); la semilla de la run elige qué puestos están activos
# y cuántos (más con la profundidad), así que hay que buscarlos.
# TOWER es la Torre del final: los tres guardianes juntos y, al vencerlos, el sol que absorbe a Viridy
# (ruby_crystal.gd → RunState.go_to_parkour).
# Los enemigos salen de los Marker2D hijos de "spawns_path": metadata "kind" (tipo) y "min_depth" (desde
# qué enfrentamiento aparece). kind "bush" pone un bush para esconderse.
# Morir termina la run (pantalla de fin con vuelta al Árbol Madre).
# Variantes de nivel: cada cámara de seguridad colocada puede no estar (CAMERA_SKIP_CHANCE), siempre queda
# al menos una, así dos visitas al mismo territorio no se juegan igual.

enum Stage { OUTDOOR, INDOOR, BOSS, TOWER }

const SUN_SCRIPT := preload("res://ruby_crystal.gd")
const POINTER_SCRIPT := preload("res://objective_pointer.gd")
const SPIDER_SCRIPT := preload("res://spider_boss.gd")
const SPIDER_DELAY := 2.6
const CAMERA_SKIP_CHANCE := 0.35
# Las pruebas que cuentan cámaras lo apagan antes de abrir la escena.
static var layout_variants := true
# Vida de la araña: el núcleo central y cada pata (escalan con la profundidad como los guardianes).
const SPIDER_HEALTH := 90
const SPIDER_LEG_HEALTH := 36
const STAGE_NAMES := ["FÁBRICA · AFUERAS", "FÁBRICA · DENTRO", "FÁBRICA · GUARDIÁN", "LA TORRE"]

@export var stage := Stage.OUTDOOR
@export var spawns_path: NodePath
@export var exit_path: NodePath
@export var sun_position := Vector2(3900, 0)
# Afueras trenzadas (factory_braid_*.tscn): "high"/"low" hace que esa ruta convenga en todos los tramos
# menos uno (pilotos); vacío = la semilla de la run decide tramo a tramo.
@export var braid_bias := ""
# Vuelta del León Rojo (factory_*_rev.tscn): se recorre desde la antena o la salida hasta la entrada original.
# Sin extractores ni guardián: el único objetivo es tocar el ReturnExit (return_exit.gd).
@export var return_trip := false

var cleared := false
var exit_door: Node
# Extractores activos de esta etapa (vacío en jefes y en salas sin puestos: entonces vale limpiar enemigos).
var extractors: Array = []
# Tramo → ruta que conviene ("high"/"low") en las afueras trenzadas.
var braid_favored: Dictionary = {}
var extractors_total := 0
var sun: Node2D
var standalone := false
# La Torre: tras el trío llega la araña; el sol aparece al vencerla.
var spider: Node2D
var spider_called := false
# Azotea de la sala del guardián.
var antenna: Node2D
var roof_open := false
var stage_finished := false
var pointer: CanvasLayer

func _ready() -> void:
	add_to_group(&"gauntlet_director")
	if not spawner_path.is_empty():
		spawner = get_node(spawner_path)
	round_number = RunState.depth() if RunState.active else 1
	# Abierta directamente (editor o pruebas): una run de mejoras propia para que los rubíes cuenten.
	standalone = not RunState.active and not Upgrades.active
	if standalone:
		Upgrades.begin_run()
	_build_banner()
	if layout_variants:
		_vary_layout()
	_resolve_braid()
	_setup_extractors()
	stealth = STEALTH_SCRIPT.new()
	add_child(stealth)
	var bush_points: Array = _markers().filter(func(marker): return marker.get_meta(&"kind", "") == "bush").map(func(marker): return marker.global_position)
	if not bush_points.is_empty():
		stealth.spawn_bushes(bush_points, get_parent())
	upgrade_menu = UPGRADE_MENU_SCRIPT.new()
	upgrade_menu.free_only = true
	add_child(upgrade_menu)
	upgrade_menu.closed.connect(_on_upgrades_closed)
	focus = FOCUS_SCRIPT.new()
	add_child(focus)
	Upgrades.rubies_changed.connect(_on_rubies_changed)
	_on_rubies_changed(Upgrades.rubies, 0)
	exit_door = get_node_or_null(exit_path)
	if exit_door != null:
		exit_door.entered.connect(_on_exit_entered)
	if stage == Stage.BOSS:
		antenna = get_parent().get_node_or_null("RooftopAntenna")
	pointer = POINTER_SCRIPT.new()
	pointer.visible = false
	add_child(pointer)
	_start.call_deferred()

func _vary_layout() -> void:
	var cameras: Array = get_parent().get_children().filter(func(node): return node.is_in_group(&"security_cameras"))
	cameras.shuffle()
	for index in range(1, cameras.size()):
		if randf() < CAMERA_SKIP_CHANCE:
			cameras[index].remove_from_group(&"security_cameras")
			cameras[index].queue_free()

# Cuántos extractores hay que destruir según la profundidad de la run: 1, 2, 2, 3, 3, 4...
static func extractors_for_depth(depth_value: int, slots: int) -> int:
	var wanted := 1 + int((maxi(depth_value, 1)) / 2)
	# Siempre queda al menos un puesto vacío: hay que buscar.
	return clampi(wanted, 1, maxi(slots - 1, 1))

func _stage_rng(salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if RunState.active:
		rng.seed = hash([RunState.map_seed, RunState.current, int(stage), RunState.stage_seed_depth(), salt])
	elif layout_variants:
		rng.randomize()
	else:
		rng.seed = 7 + salt
	return rng

# Decide qué ruta conviene en cada tramo y quita los elementos de la otra variante.
func _resolve_braid() -> void:
	var tagged: Array = get_parent().get_children().filter(func(node): return node.has_meta(&"braid_when"))
	if tagged.is_empty():
		return
	var segments: Array = []
	for node in tagged:
		var seg := int(node.get_meta(&"braid_segment"))
		if not seg in segments:
			segments.append(seg)
	segments.sort()
	var rng := _stage_rng(31)
	var odd_one := rng.randi_range(0, segments.size() - 1)
	for index in range(segments.size()):
		var favored := "high" if rng.randf() < 0.5 else "low"
		if braid_bias in ["high", "low"]:
			favored = braid_bias
			if index == odd_one:
				favored = "low" if braid_bias == "high" else "high"
		braid_favored[segments[index]] = favored
	for node in tagged:
		if String(node.get_meta(&"braid_when")) != braid_favored[int(node.get_meta(&"braid_segment"))]:
			for group in node.get_groups():
				node.remove_from_group(group)
			node.process_mode = Node.PROCESS_MODE_DISABLED
			node.visible = false
			node.queue_free()

func braid_route_favored(segment: int) -> String:
	return braid_favored.get(segment, "")

func _setup_extractors() -> void:
	var slots: Array = get_parent().get_children().filter(func(node): return node.is_in_group(&"extractors"))
	if return_trip:
		for slot in slots:
			slot.set_active(false)
		return
	if slots.is_empty() or stage in [Stage.BOSS, Stage.TOWER]:
		return
	var rng := RandomNumberGenerator.new()
	if RunState.active:
		rng.seed = hash([RunState.map_seed, RunState.current, int(stage), RunState.fights_cleared])
	elif layout_variants:
		rng.randomize()
	else:
		rng.seed = 7
	var order: Array = slots.duplicate()
	for index in range(order.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held = order[index]
		order[index] = order[other]
		order[other] = held
	var count := extractors_for_depth(round_number, slots.size())
	if standalone and braid_bias != "":
		# Piloto de afueras trenzadas: tres extractores, para que se note qué ruta conviene.
		count = mini(3, slots.size() - 1)
	if not braid_favored.is_empty():
		# Afueras trenzadas: los extractores salen primero en la ruta que conviene de cada tramo.
		var favored_slots: Array = order.filter(func(slot): return braid_favored.get(int(slot.get_meta(&"braid_segment", -1)), "") == String(slot.get_meta(&"braid_route", "")))
		order = favored_slots + order.filter(func(slot): return not slot in favored_slots)
	var chosen: Array = order.slice(0, count)
	# Con dos o más, al menos uno está en una ruta arriesgada (hazards): la ruta segura nunca basta sola.
	if braid_favored.is_empty() and count >= 2 and not chosen.any(func(slot): return slot.get_meta(&"route", "") == "risk"):
		for slot in order.slice(count):
			if slot.get_meta(&"route", "") == "risk":
				chosen[chosen.size() - 1] = slot
				break
	for slot in slots:
		slot.set_active(slot in chosen)
		if slot in chosen:
			slot.destroyed.connect(_on_extractor_destroyed)
	extractors = chosen
	extractors_total = chosen.size()

func objective_mode() -> bool:
	return extractors_total > 0

func remaining_extractors() -> int:
	return extractors.filter(func(slot): return is_instance_valid(slot) and slot.is_active()).size()

func _on_extractor_destroyed(_slot: Node) -> void:
	if cleared:
		return
	var left := remaining_extractors()
	if left > 0:
		_show_banner("EXTRACTOR DESTRUIDO · QUEDAN %d" % left, Color(1.0, 0.45, 0.5))

func _exit_tree() -> void:
	if standalone:
		Upgrades.end_run()

func _markers() -> Array:
	var holder := get_node_or_null(spawns_path)
	return holder.get_children() if holder != null else []

# ---------- Fases

func _start_wave() -> void:
	_clear_wave()
	_clear_portals()
	if spawner != null:
		spawner.clear_bosses()
	phase = Phase.WAVE
	spawn_grace_left = 0.0
	stealth.begin_wave()
	_sync_allies()
	if return_trip:
		_start_return()
		return
	if stage in [Stage.BOSS, Stage.TOWER]:
		phase = Phase.BOSS_INTRO
		phase_timer = boss_intro_time
		_show_banner("¡LOS TRES GUARDIANES!" if stage == Stage.TOWER else "¡EL GUARDIÁN DE LA FÁBRICA!", Color(1.0, 0.75, 0.4))
		return
	var heading: String = STAGE_NAMES[stage]
	var tint := Color(1.0, 0.9, 0.55)
	var row := RunState.zone(RunState.current.y) if RunState.active else 0
	if row in range(1, 6):
		tint = RunState.DISTRICT_COLORS[row]
		if stage == Stage.OUTDOOR:
			preload("res://district_sky.gd").install(get_parent())
			banner.position.y = 99
			banner.add_theme_font_size_override("font_size", 28)
			heading = RunState.district(RunState.current).to_upper()
			if RunState.inside_city(RunState.current):
				heading = "CIUDAD NEGRA · " + heading
				const BLOCK := preload("res://platform.gd")
				for block in get_parent().get_children():
					if block.get_script() == BLOCK and block.style == BLOCK.Style.GROUND:
						block.style = BLOCK.Style.METAL
		else:
			get_parent().get_node("FactoryDecor").self_modulate = Color.WHITE.lerp(tint, 0.28)
	_show_banner(heading, tint)
	if objective_mode():
		var goal := "DESTRUYE %d EXTRACTOR%s DE RUBÍ" % [extractors_total, "" if extractors_total == 1 else "ES"]
		get_tree().create_timer(1.7, false).timeout.connect(func():
			if not cleared and is_instance_valid(banner):
				_show_banner(goal, Color(1.0, 0.5, 0.55)))
	var specialist := false
	for marker in _markers():
		var kind: String = marker.get_meta(&"kind", "")
		if kind != "bush" and round_number >= int(marker.get_meta(&"min_depth", 1)):
			var at: Vector2 = marker.global_position
			# Sustituir un solo puesto de suelo, sin inflar la oleada ni mover a los tiradores altos.
			if not specialist and kind == "melee" and row in range(2, 6):
				specialist = true
				kind = RunState.SPECIALISTS[row]
				if kind in ["stinger", "restorer"]:
					at.y -= 120.0
			_spawn_kind(kind, at)

# Vuelta: los guardias de la sala siguen ahí (sin especialistas extra) y la flecha apunta a la entrada.
func _start_return() -> void:
	_show_banner("LA VUELTA · %s → ENTRADA" % STAGE_NAMES[stage], Color(1.0, 0.42, 0.32))
	for marker in _markers():
		var kind: String = marker.get_meta(&"kind", "")
		if kind != "bush" and round_number >= int(marker.get_meta(&"min_depth", 1)):
			_spawn_kind(kind, marker.global_position)
	var goal: Node2D = get_parent().get_node_or_null("ReturnExit")
	if goal != null:
		pointer.point_at(goal, "ENTRADA")

func _spawn_kind(kind: String, at: Vector2) -> void:
	match kind:
		"melee":
			_add_chaser(at)
		"shooter":
			_add_shooter(at, false, 0.0)
		"shooter_high":
			_add_shooter(at, false, 0.35)
		"flyer":
			_add_shooter(at, true, 0.25)
		"shield":
			var shield: Area2D = SHIELD_SCRIPT.new()
			shield.position = at
			_add_enemy(shield)
		"rifleman":
			_add_scripted(RIFLEMAN_SCRIPT, at)
		"hound":
			_add_scripted(HOUND_SCRIPT, at)
		"sentinel":
			_add_scripted(SENTINEL_SCRIPT, at)
		"stinger":
			_add_scripted(STINGER_SCRIPT, at)
		"restorer":
			_add_scripted(RESTORER_SCRIPT, at)
		"hawk":
			var hawk: Area2D = HAWK_SCRIPT.new()
			hawk.position = at
			hawk.patrol_direction = -1.0 if enemies.size() % 2 == 0 else 1.0
			_add_enemy(hawk)
		_:
			push_warning("Tipo de enemigo desconocido en la run: %s" % kind)

func _physics_process(delta: float) -> void:
	if phase == Phase.WAVE:
		spawn_grace_left = maxf(spawn_grace_left - delta, 0.0)
		_call_down_stragglers()
		if not cleared and not return_trip and (remaining_extractors() == 0 if objective_mode() else _alive_enemies() == 0):
			_on_area_cleared()
		return
	super(delta)

func _on_area_cleared() -> void:
	cleared = true
	phase = Phase.PORTALS
	stealth.stand_down()
	if exit_door != null:
		exit_door.open()
		pointer.point_at(exit_door, "SALIDA" if stage == Stage.OUTDOOR else "GUARDIÁN")
	_show_banner("¡LA PUERTA SE ABRE!" if stage == Stage.OUTDOOR else "¡EL GUARDIÁN TE ESPERA!", Color(0.6, 1.0, 0.6))

func _on_exit_entered() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	focus.cancel()
	RunState.next_fight_phase(get_parent().scene_file_path)

func on_bosses_defeated() -> void:
	if phase != Phase.BOSS:
		return
	rounds_cleared = round_number
	if stage == Stage.TOWER:
		# Cada guardián del trío avisa al caer: solo cuenta la araña vencida para pasar al sol.
		if not (is_instance_valid(spider) and spider.is_defeated()):
			if not spider_called:
				spider_called = true
				_show_banner("¡ALGO ENORME SE ACERCA!", Color(1.0, 0.45, 0.35))
				Sfx.play("boss_alert", 2.0, 0.6)
				get_tree().create_timer(SPIDER_DELAY).timeout.connect(_spawn_spider)
			return
		phase = Phase.PORTALS
		_show_banner("¡EL SOL TE LLAMA!", Color(1.0, 0.85, 0.4))
		_spawn_sun()
		return
	if stage == Stage.BOSS and is_instance_valid(antenna) and not roof_open:
		_open_roof()
		return
	# Solo los guardianes dan una mejora gratis; el resto de rubíes se guarda para el zorro.
	phase = Phase.REWARD
	phase_timer = reward_delay
	_show_banner("¡GUARDIÁN VENCIDO!", Color(0.6, 1.0, 0.6))

# El guardián cayó: la escotilla del techo revienta y la antena de la azotea queda expuesta.
func _open_roof() -> void:
	roof_open = true
	phase = Phase.PORTALS
	var hatch := get_parent().get_node_or_null("RoofHatch")
	if hatch != null and hatch.has_method("unlock"):
		hatch.unlock(true)
	antenna.set_active(true)
	antenna.destroyed.connect(_on_antenna_destroyed)
	pointer.point_at(antenna, "ANTENA", Vector2(0, -420))
	Sfx.play("boss_alert", 0.0, 1.2)
	_show_banner("¡GUARDIÁN VENCIDO!  SUBE A LA AZOTEA", Color(0.6, 1.0, 0.6))
	get_tree().create_timer(2.0, false).timeout.connect(func():
		if not stage_finished and is_instance_valid(banner):
			_show_banner("DESTRUYE LA ANTENA DE RUBÍES", Color(1.0, 0.5, 0.55)))

func _on_antenna_destroyed(_slot: Node) -> void:
	if stage_finished:
		return
	stage_finished = true
	pointer.clear()
	phase = Phase.REWARD
	phase_timer = reward_delay
	_show_banner("¡ETAPA SUPERADA!", Color(0.6, 1.0, 0.6))

func _on_upgrades_closed() -> void:
	_sync_allies()
	var player := get_tree().get_first_node_in_group(&"player")
	if player:
		player.sync_ranged_weapon()
	if stage_finished:
		# La antena era el final de la etapa: directo al mapa.
		_back_to_map()
		return
	_spawn_portal(right_portal_x, "AL MAPA", Color(0.4, 0.8, 1.0), _back_to_map)

func _back_to_map() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	focus.cancel()
	RunState.complete_fight()

func _spawn_spider() -> void:
	if phase != Phase.BOSS or is_instance_valid(spider):
		return
	var scale_factor: float = 1.0 + GUARDIAN_HEALTH_PER_ROUND * (round_number - 1)
	spider = Area2D.new()
	spider.set_script(SPIDER_SCRIPT)
	spider.boss_name = "LA ARAÑA COLOSAL"
	spider.boss_subtitle = "Cuatro patas, cinco rubíes"
	spider.max_health = ceili(SPIDER_HEALTH * scale_factor)
	spider.leg_health = ceili(SPIDER_LEG_HEALTH * scale_factor)
	spider.min_x = spawner.arena_min_x if spawner != null else 300.0
	spider.max_x = spawner.arena_max_x if spawner != null else 3600.0
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	# Entra por el lado contrario al de Viridy.
	var middle: float = (spider.min_x + spider.max_x) * 0.5
	var from_right: bool = player == null or player.global_position.x < middle
	spider.position = Vector2(spider.max_x - 400.0 if from_right else spider.min_x + 400.0, ground_y)
	spider.facing = -1 if from_right else 1
	spider.set_meta(&"spawn_grace", spawn_grace_time)
	get_parent().add_child(spider)
	Fx.big_explosion(get_parent(), spider.position, 0.9)
	_show_banner("¡LA ARAÑA COLOSAL!", Color(1.0, 0.45, 0.35))

func _spawn_sun() -> void:
	sun = SUN_SCRIPT.new()
	sun.goal_style = "sun"
	sun.position = sun_position
	sun.scale = Vector2.ONE * 0.1
	get_parent().add_child(sun)
	sun.create_tween().tween_property(sun, "scale", Vector2.ONE, 1.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _show_death_screen() -> void:
	var screen := get_tree().get_first_node_in_group(&"demo_complete")
	if screen == null:
		return
	if RunState.active:
		RunState.show_defeat(screen)
		return
	super()

# ---------- Contador

func _update_counter() -> void:
	var text: String = STAGE_NAMES[stage]
	if stage != Stage.TOWER:
		text += "  ·  ENFRENTAMIENTO %d" % round_number
	match phase:
		Phase.WAVE:
			if objective_mode():
				text += "  ·  EXTRACTORES: %d/%d" % [extractors_total - remaining_extractors(), extractors_total]
			else:
				text += "  ·  ENEMIGOS: %d" % _alive_enemies()
		Phase.BOSS_INTRO:
			text += "  ·  GUARDIÁN EN CAMINO"
		Phase.BOSS:
			var standing := 0
			for boss in get_tree().get_nodes_in_group(&"boss"):
				if not boss.is_defeated():
					standing += 1
			text += "  ·  GUARDIANES: %d" % standing
			if spawn_grace_left > 0.0:
				text += "  ·  PREPARACIÓN: %.1f s" % spawn_grace_left
		Phase.PORTALS, Phase.REWARD:
			if roof_open and not stage_finished:
				text += "  ·  AZOTEA ABIERTA: DESTRUYE LA ANTENA"
			else:
				text += "  ·  ¡SUPERADO!" if stage in [Stage.BOSS, Stage.TOWER] else "  ·  ¡PUERTA ABIERTA!"
		Phase.DONE:
			text += "  ·  FIN"
	counter_label.text = text
