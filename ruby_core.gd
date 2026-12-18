extends Node2D

# Núcleo común de los autómatas. El daño ordinario nunca inicia una ejecución:
# solo un pesado de Viridy (o el recall de su lanza) reclama un núcleo que YA estuviera OPEN o DYING al conectar.
const LOW_HEALTH_RATIO := 0.30
const NORMAL_OPEN_TIME := 2.0
const DYING_TIME := 4.0
const DYING_HIT_TIME := 1.4
const MOTION := preload("res://enemy_launch_motion.gd")
const POSTURE_MAX := 100.0
const POSTURE_HIT := POSTURE_MAX / 3.0
const BOSS_OPEN_TIME := 2.5
const BOSS_FINAL_OPEN_TIME := 5.0
const BOSS_RECOVERY_RATIO := 0.20
const BLAST_RADIUS := 125.0
const BLAST_DAMAGE := 1
const BLAST_PUSH := 450.0
const RED := Color(1.0, 0.08, 0.15)

var enemy: Node2D
var boss := false
var open_time := 0.0
var dying := false
var dying_left := 0.0
var stagger_left := 0.0
var posture := POSTURE_MAX
var final_open := false
var broken := false
var locked := false
var claimant: WeakRef
var cracks := 0
var clock := 0.0
var spawn_grace_left := 0.0
var parried_attacks := {}
var stolen := false
var stasis_mode := Node.PROCESS_MODE_INHERIT
var stasis_tint := Color.WHITE
# Lo mueve su agente de sigilo: la IA propia no corre hasta que descubre a Viridy.
var ai_suspended := false
# Ralentizado por hielo: se salta un tick de cada dos.
var slow_skip := false
# Hechizo de Enfoque con Reloj detenido: quieto, con todos sus temporizadores parados.
var time_stopped := false
# Gauntlet: parries que aguanta un enemigo normal antes de abrirse; en un guardián, cuántas veces dura más.
var posture_toughness := 1.0

func _ready() -> void:
	enemy = get_parent()
	spawn_grace_left = maxf(float(enemy.get_meta(&"spawn_grace", 0.0)), 0.0)
	ai_suspended = enemy.has_meta(&"stealth_agent")
	boss = enemy.is_in_group(&"boss")
	enemy.add_to_group(&"ruby_enemies")
	position = enemy.impact_offset
	z_index = 4
	if not boss and enemy.get("health_fill") != null:
		# La vida se lee en el núcleo; conservar los nodos antiguos para resets existentes.
		enemy.health_fill.get_parent().hide()

func reset_core() -> void:
	_restore_stasis()
	open_time = 0.0
	dying = false
	dying_left = 0.0
	stagger_left = 0.0
	spawn_grace_left = 0.0
	posture = POSTURE_MAX
	final_open = false
	broken = false
	locked = false
	claimant = null
	cracks = 0
	parried_attacks.clear()
	stolen = false
	z_index = 4
	show()

func alive() -> bool:
	return is_instance_valid(enemy) and enemy.visible and not broken and (not boss or not enemy.is_defeated())

func is_open() -> bool:
	if not alive() or locked:
		return false
	if boss:
		return final_open or open_time > 0.0
	return open_time > 0.0

func holds_actor() -> bool:
	return locked or dying or final_open or open_time > 0.0 or stagger_left > 0.0 or spawn_grace_left > 0.0 or time_stopped

func skips_tick() -> bool:
	return holds_actor() or ai_suspended or slow_skip

func apply_element_burn(damage: int) -> void:
	# Fuego de las mejoras: a diferencia de la quemadura de la lanza, sí puede dejarlo en DYING.
	if boss:
		apply_spirit_burn(damage)
		return
	if not alive() or locked or dying:
		return
	enemy.current_health = maxi(enemy.current_health - maxi(damage, 0), 0)
	enemy._update_health_bar()
	queue_redraw()
	if enemy.current_health == 0:
		enter_dying()

func apply_spirit_burn(damage: int) -> int:
	# La quemadura no cuenta como golpe: no empuja, rompe guardia ni corta ataques.
	# Tampoco puede resolver una baja ni alterar una captura/crítico en curso.
	if not alive() or locked or final_open or enemy.current_health <= 1:
		return 0
	var applied := mini(maxi(damage, 0), enemy.current_health - 1)
	if applied > 0:
		enemy.current_health -= applied
		enemy._update_health_bar()
		queue_redraw()
	return applied

func register_parry(token: int = -1) -> bool:
	if not alive() or locked or dying or final_open or open_time > 0.0:
		return false
	if not boss:
		posture = maxf(posture - POSTURE_MAX / posture_toughness, 0.0)
		if posture > 0.01:
			Fx.text(enemy.get_parent(), global_position + Vector2(0, -35), "POSTURA", Color(1.0, 0.7, 0.3))
			queue_redraw()
			return false
		posture = POSTURE_MAX
		open_time = NORMAL_OPEN_TIME
		if enemy.get("knock_velocity") != null:
			enemy.knock_velocity = 0.0
		if enemy.get("warning_label") != null:
			enemy.warning_label.hide()
		Fx.text(enemy.get_parent(), global_position + Vector2(0, -35), "OPEN", RED.lightened(0.4))
		return true
	# Una ráfaga, un giro o su arco asociado solo cuentan una vez.
	if token >= 0 and parried_attacks.has(token):
		return false
	if token >= 0:
		parried_attacks[token] = true
	var loss: float = POSTURE_HIT / posture_toughness
	posture = maxf(posture - loss, 0.0)
	if posture <= 0.01:
		open_time = BOSS_OPEN_TIME
		enemy._on_posture_broken()
		Fx.text(enemy.get_parent(), global_position + Vector2(0, -100), "¡POSTURA ROTA!", Color(1.0, 0.78, 0.3))
		return true
	Fx.text(enemy.get_parent(), global_position + Vector2(0, -70), "POSTURA −%d" % roundi(loss), Color(1.0, 0.7, 0.3))
	return false

func enter_final_open() -> void:
	final_open = true
	posture = 0.0
	open_time = BOSS_FINAL_OPEN_TIME
	enemy._on_posture_broken()
	Fx.text(enemy.get_parent(), global_position + Vector2(0, -100), "¡ROMPE EL RUBY!", RED.lightened(0.3))

func is_executable() -> bool:
	return alive() and not locked and (is_open() or dying or _sneak_exposed())

func _sneak_exposed() -> bool:
	# Sigilo: sin saberse descubierto (o con Viridy invisible) se le puede ejecutar a cualquier enemigo normal.
	var agent: Node = enemy.get_node_or_null("StealthAgent")
	return agent != null and agent.can_be_assassinated()

func enter_dying() -> void:
	if boss or dying or broken:
		return
	dying = true
	dying_left = DYING_TIME
	open_time = 0.0
	if enemy.get("warning_label") != null:
		enemy.warning_label.hide()
	Fx.text(enemy.get_parent(), global_position + Vector2(0, -35), "DYING", Color(1.0, 0.65, 0.3))

func hit_while_dying() -> void:
	if not dying or locked or broken:
		return
	dying_left = maxf(dying_left - DYING_HIT_TIME, 0.0)
	# Cada golpe suena más agudo según se acerca el final.
	Sfx.play("enemy_hurt", 0.0, lerpf(1.6, 1.0, dying_left / DYING_TIME))
	queue_redraw()
	# Margen para que 4.0 − 5 × 0.8 no deje un residuo de coma flotante.
	if dying_left <= 0.01:
		_expire_dying()

func refresh_dying() -> void:
	dying_left = DYING_TIME
	Fx.text(enemy.get_parent(), global_position + Vector2(0, -35), "¡CADENA!", Color(1.0, 0.65, 0.3))
	queue_redraw()

func _expire_dying() -> void:
	dying = false
	broken = true
	hide()
	var center := global_position
	enemy._die()
	_blast(center)

func stagger(seconds: float) -> void:
	if not alive() or locked or dying or final_open or open_time > 0.0 or seconds <= 0.0:
		return
	stagger_left = maxf(stagger_left, seconds * (0.35 if boss else 1.0))
	if enemy.has_method("on_stagger"):
		enemy.on_stagger()
	if enemy.get("warning_label") != null:
		enemy.warning_label.hide()

func claim(by: Node) -> bool:
	if not is_executable():
		return false
	locked = true
	z_index = 13
	claimant = weakref(by)
	return true

func claimed_by(by: Node) -> bool:
	return locked and claimant != null and claimant.get_ref() == by and alive()

func release_claim(by: Node) -> void:
	if claimant != null and claimant.get_ref() == by:
		_restore_stasis()
		locked = false
		z_index = 4
		claimant = null

func claim_wrath(by: Node) -> bool:
	if not alive() or locked:
		return false
	locked = true
	stolen = true
	claimant = weakref(by)
	stasis_mode = enemy.process_mode
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	if enemy.get("visual") != null:
		stasis_tint = enemy.visual.modulate
		enemy.visual.modulate = Color(0.45, 0.75, 0.65, 0.65)
	queue_redraw()
	return true

func _restore_stasis() -> void:
	if not stolen:
		return
	stolen = false
	if is_instance_valid(enemy):
		enemy.process_mode = stasis_mode
		if enemy.get("visual") != null:
			enemy.visual.modulate = stasis_tint
	queue_redraw()

func complete_wrath(by: Node, mouth: Vector2) -> bool:
	if not stolen or not claimed_by(by):
		return false
	_restore_stasis()
	if boss:
		final_open = true
	# La ultimate sí arranca el núcleo incluso con vida; no exige un segundo heavy al jefe.
	var original_position := position
	global_position = mouth
	var executed := complete(by)
	position = original_position
	return executed

# Machacado del crítico: el total máximo coincide con el crítico anterior (normal 4 + 2 × 6 = 16 de vida;
# guardián 22 % + 3 % × 6 = 40 %), repartido entre el golpe de entrada (index 0) y cada pulsación.
const RUSH_NORMAL_TOTAL := 16
const RUSH_BOSS_TOTAL_PERCENT := 40.0
const RUSH_OPENING_SHARE := 0.4
var rush_dealt := 0

# Aplica un golpe del machacado al instante. Devuelve {damage, lethal}: lethal = el golpe acabaría con un
# enemigo normal, que entonces se ejecuta en el acto (complete con lethal).
func rush_strike(by: Node, index: int, limit: int) -> Dictionary:
	if not claimed_by(by) or not is_instance_valid(enemy):
		return {"damage": 0, "lethal": false}
	if index == 0:
		rush_dealt = 0
	var total: int = ceili(enemy.max_health * RUSH_BOSS_TOTAL_PERCENT / 100.0) if boss else RUSH_NORMAL_TOTAL
	var opening: int = maxi(1, roundi(total * RUSH_OPENING_SHARE))
	var damage: int = opening if index == 0 else ceili(float(total - opening) / maxi(limit, 1))
	damage = clampi(damage, 0, maxi(total - rush_dealt, 0))
	if damage <= 0:
		return {"damage": 0, "lethal": false}
	if not boss and enemy.current_health <= damage:
		return {"damage": damage, "lethal": true}
	rush_dealt += damage
	# El núcleo está reclamado (los take_hit normales lo ignoran): se descuenta directamente.
	enemy.current_health = maxi(enemy.current_health - damage, 0)
	if enemy.has_method("_update_health_bar"):
		enemy._update_health_bar()
	if enemy.get("flash_timer") != null:
		enemy.flash_timer = 0.08
	return {"damage": damage, "lethal": false}

func complete(by: Node, rush_hits := -1, rush_lethal := false) -> bool:
	if not claimed_by(by):
		return false
	var center := global_position
	z_index = 4
	locked = false
	claimant = null
	if not boss and rush_hits >= 0 and not rush_lethal and enemy.current_health > 0:
		# El daño ya entró golpe a golpe; aquí solo se cierra el crítico.
		open_time = 0.0
		enemy.take_hit(by.global_position, by.facing, 0)
		Stats.add("ruby_criticals")
		_impact_feedback(center)
		_essence(by, center)
		return false
	if boss and not final_open:
		# El crítico puede dejarlo a cero, pero exige OTRO heavy para romper el núcleo.
		cracks += 1
		open_time = 0.0
		posture = POSTURE_MAX
		parried_attacks.clear()
		if rush_hits < 0:
			# Remate convencional sin machacado (Wrath u otros caminos): el crítico de siempre.
			enemy.take_hit(by.global_position, by.facing, maxi(1, ceili(enemy.max_health * 22 / 100.0)), false)
		elif enemy.current_health <= 0:
			enter_final_open()
		if not final_open:
			enemy._on_reset()
		Stats.add("ruby_criticals")
		enemy.play_ruby_completion_sound()
		_impact_feedback(center)
		_essence(by, center)
		return false
	broken = true
	dying = false
	dying_left = 0.0
	final_open = false
	open_time = 0.0
	hide()
	enemy.current_health = 0
	enemy._update_health_bar()
	if boss:
		enemy._defeat()
	else:
		enemy._die()
	Stats.add("ruby_executions")
	_essence(by, center)
	_blast(center, true)
	return true

func _physics_process(delta: float) -> void:
	if time_stopped:
		return
	if dying and not locked and not broken:
		dying_left = maxf(dying_left - delta, 0.0)
		if dying_left <= 0.0:
			_expire_dying()
	if stagger_left > 0.0:
		stagger_left = maxf(stagger_left - delta, 0.0)
		if not locked and not dying and open_time <= 0.0 and enemy.get("knock_velocity") != null and enemy.get("collision_shape") != null:
			MOTION.move_to(enemy, enemy.collision_shape, enemy.global_position + Vector2(enemy.knock_velocity * delta, 0))
			enemy.knock_velocity = move_toward(enemy.knock_velocity, 0.0, 900.0 * delta)
	spawn_grace_left = maxf(spawn_grace_left - delta, 0.0)
	clock += delta
	if locked and (claimant == null or not is_instance_valid(claimant.get_ref())):
		locked = false
		z_index = 4
		claimant = null
	if open_time > 0.0 and not locked:
		open_time = maxf(open_time - delta, 0.0)
		if open_time == 0.0 and boss:
			if final_open:
				final_open = false
				enemy.current_health = maxi(1, ceili(enemy.max_health * BOSS_RECOVERY_RATIO))
				enemy._update_health_bar()
			posture = POSTURE_MAX
			parried_attacks.clear()
			enemy._on_reset()
		elif open_time == 0.0 and enemy.get("state_timer") != null:
			enemy.state_timer = 0.0
	# El pulso solo reconstruye geometría cerca de la pantalla. Los timers siguen activos
	# fuera de cámara: una apertura o una captura no depende de dónde esté mirando Viridy.
	if is_visible_in_tree() and get_viewport_rect().grow(64.0).has_point(get_global_transform_with_canvas().origin):
		queue_redraw()

func core_radius() -> float:
	# Un enemigo puede pedir un núcleo más grande (la araña y sus patas).
	var custom: Variant = enemy.get("core_size")
	if custom != null:
		return custom
	return 15.0 if boss else (7.0 if enemy.get("patrol_width") != null else 9.0)

func health_polygon(radius: float, ratio: float) -> PackedVector2Array:
	var diamond := PackedVector2Array([Vector2(0, -radius), Vector2(radius * 0.65, 0), Vector2(0, radius), Vector2(-radius * 0.65, 0)])
	if ratio <= 0.0:
		return PackedVector2Array()
	if ratio >= 1.0:
		return diamond
	var top := radius * (1.0 - 2.0 * ratio)
	var half_width := radius * 0.65 * (1.0 - absf(top) / radius)
	var filled := PackedVector2Array([Vector2(-half_width, top), Vector2(half_width, top)])
	if top < 0.0:
		filled.append(diamond[1])
	filled.append(diamond[2])
	if top < 0.0:
		filled.append(diamond[3])
	return filled

func posture_outline(radius: float, ratio: float) -> PackedVector2Array:
	var corners := PackedVector2Array([Vector2(0, -radius), Vector2(radius * 0.65, 0), Vector2(0, radius), Vector2(-radius * 0.65, 0), Vector2(0, -radius)])
	var points := PackedVector2Array([corners[0]])
	var remaining := clampf(ratio, 0.0, 1.0) * 4.0
	for edge in range(4):
		if remaining <= 0.0:
			break
		points.append(corners[edge].lerp(corners[edge + 1], minf(remaining, 1.0)))
		remaining -= 1.0
	return points

func _draw() -> void:
	if broken or stolen:
		return
	var exposed := is_executable() or locked
	var pulse := 0.5 + 0.5 * sin(clock * (18.0 if exposed else 4.0))
	var radius := core_radius()
	for layer in range(3):
		draw_circle(Vector2.ZERO, radius + 3.0 + layer * 3.0, Color(RED, (0.10 + pulse * (0.08 if exposed else 0.02)) / (layer + 1)))
	var diamond := PackedVector2Array([Vector2(0, -radius), Vector2(radius * 0.65, 0), Vector2(0, radius), Vector2(-radius * 0.65, 0)])
	# El oscuro es la vida perdida; el rojo claro baja dentro del mismo rombo.
	draw_colored_polygon(diamond, Color(0.25, 0.01, 0.035))
	var ratio := clampf(float(enemy.current_health) / maxf(float(enemy.max_health), 1.0), 0.0, 1.0)
	var filled := health_polygon(radius, ratio)
	if filled.size() >= 3:
		draw_colored_polygon(filled, RED.lerp(Color(1.0, 0.55, 0.55), pulse * (0.6 if exposed else 0.15)))
	diamond.append(diamond[0])
	draw_polyline(diamond, Color(0.10, 0.005, 0.015), 2.0, true)
	if boss or posture_toughness > 1.0:
		var outline := posture_outline(radius + 5.0, 1.0)
		draw_polyline(outline, Color(0.10, 0.06, 0.015), 5.0, true)
		var remaining := posture_outline(radius + 5.0, posture / POSTURE_MAX)
		if remaining.size() > 1:
			draw_polyline(remaining, Color(1.0, 0.67, 0.15), 2.5, true)
	if exposed:
		draw_polyline(posture_outline(radius + 9.0 + pulse * 2.0, 1.0), Color(1.0, 0.35, 0.3, 0.45), 1.5, true)
	if dying:
		draw_arc(Vector2.ZERO, radius + 15, -PI * 0.5, -PI * 0.5 + TAU * dying_left / DYING_TIME, 32, Color(1.0, 0.7, 0.25), 3, true)
	if cracks > 0 or final_open:
		draw_polyline(PackedVector2Array([Vector2(1, -radius), Vector2(-2, -2), Vector2(3, 2), Vector2(-1, radius)]), Color(0.10, 0.0, 0.01), 2.0)

func _essence(by: Node2D, center: Vector2) -> void:
	# La energía del ruby roto: orbes rojos que salen despedidos y se curvan hasta Viridy, que los absorbe.
	Fx.collect(enemy.get_parent(), center, RED.lightened(0.15), 0.8)
	Fx.absorb_orbs(enemy.get_parent(), center, by, RED.lightened(0.1), 12 if boss else 8)

func _impact_feedback(center: Vector2) -> void:
	Sfx.play("guard_break", 1.0, 1.25)
	# Nube en forma de rombo, como la gema.
	Fx.ruby_burst(enemy.get_parent(), center, RED, BLAST_RADIUS)
	Fx.impact(enemy.get_parent(), center, [RED.darkened(0.6), RED, Color(1.0, 0.9, 0.85)], 1.8)
	Fx.ruby_critical(enemy.get_parent(), center, RED)

func _blast(center: Vector2, executed := false) -> void:
	# El estallido de una ejecución reinicia el DYING de los vecinos para encadenar otra;
	# el de un DYING que expira solo los golpea.
	_impact_feedback(center)
	for target in get_tree().get_nodes_in_group(&"ruby_enemies"):
		if target == enemy or not is_instance_valid(target) or not target.visible:
			continue
		var core: Node = target.get_node_or_null("RubyCore")
		if core == null or core.locked or core.broken:
			continue
		var point: Vector2 = target.global_position + target.impact_offset
		if point.distance_to(center) > BLAST_RADIUS:
			continue
		var ray := PhysicsRayQueryParameters2D.create(center, point, 2)
		if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		var direction := 1 if point.x >= center.x else -1
		if executed and core.dying:
			core.refresh_dying()
			continue
		target.take_hit(center, direction, BLAST_DAMAGE)
		if target.get("knock_velocity") != null:
			target.on_shine_hit(direction, BLAST_PUSH)
		elif target.has_method("pull_towards"):
			var away := (point - center).normalized()
			if away == Vector2.ZERO:
				away = Vector2.RIGHT
			target.pull_towards(point + away * 180.0, 110.0)
		elif target.has_method("on_shine_hit"):
			target.on_shine_hit(direction, BLAST_PUSH)
