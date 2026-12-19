extends Area2D

const PLATFORM_SCRIPT := preload("res://platform.gd")

const RUBY_CORE_SCRIPT := preload("res://ruby_core.gd")
const LAUNCH_MOTION := preload("res://enemy_launch_motion.gd")
var ruby_core: Node2D

# Dummy perseguidor cuerpo a cuerpo: persigue a Rengar por el suelo (sin tirarse por bordes),
# avisa su zarpazo (parpadeo rojo y "!") y ataca. Se puede parrear con el rugido.
# Le afecta la gravedad: si cae de muy alto, explota.

@export var max_health := 8
@export var speed := 150.0
@export var detect_range := 520.0
# Empieza a atacar desde lejos (el triple que al principio) para que dé tiempo a leerlo y parrearlo; al
# soltar el zarpazo avanza de golpe hasta quedar a "strike_distance", así el golpe sigue llegando.
@export var attack_range := 255.0
@export var attack_reach := 104.0
@export var strike_distance := 70.0
@export var max_lunge := 200.0
@export var attack_damage := 12
@export var telegraph_time := 0.45
@export var swing_time := 0.12
@export var recover_time := 0.6
@export var stagger_time := 1.0

const BODY_COLOR := Color(0.55, 0.12, 0.14)
const BODY_HIT_COLOR := Color(1.0, 0.5, 0.45)
const WARNING_COLOR := Color(1.0, 0.85, 0.3)
const BAND_COLOR := Color(0.25, 0.05, 0.06)
const BLADE_COLOR := Color(0.85, 0.88, 0.95)
const GRAVITY := 1500.0
const MAX_FALL_SPEED := 900.0
const FALL_DEATH_HEIGHT := 260.0

enum State { IDLE, CHASE, TELEGRAPH, SWING, RECOVER, STAGGER, DEAD }

var impact_offset := Vector2(0, -26)
# Color del cuerpo (las variantes, como el escudero, ponen el suyo).
var body_color := BODY_COLOR
var state := State.IDLE
var state_timer := 0.0
var current_health := 0
var facing := -1
var fall_velocity := 0.0
var fall_distance := 0.0
var knock_velocity := 0.0
var flash_timer := 0.0
var swing_hit_done := false
var lunge_left := 0.0
const MISS_PENALTY := 0.25
const SWING_HEIGHT := 44.0
var spawn_position := Vector2.ZERO
# Lanzado por un uppercut: sube hasta un punto, flota un momento y cae (esa caída no lo revienta).
var launched := false
var launch_elapsed := 0.0
var launch_from := Vector2.ZERO
var launch_target := Vector2.ZERO
var launch_rise := 0.0
var launch_hang := 0.0
var juggle_fall := false
# Alarma de un centinela: hasta este instante ve a Viridy desde mucho más lejos.
var alert_until_msec := 0

const ENEMY_SKIN := preload("res://enemy_skin.gd")
var visual: Node2D
var body_poly: Polygon2D
var arm: Node2D
var warning_label: Label
var health_fill: Polygon2D
var collision_shape: CollisionShape2D

func _ready() -> void:
	add_to_group(&"training_dummies")
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	monitorable = true
	spawn_position = position
	_build()
	reset_dummy()
	ruby_core = RUBY_CORE_SCRIPT.new()
	ruby_core.name = "RubyCore"
	add_child(ruby_core)

func _build() -> void:
	collision_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(26, 50)
	collision_shape.shape = rect
	collision_shape.position = Vector2(0, -25)
	add_child(collision_shape)

	visual = Node2D.new()
	add_child(visual)
	body_poly = _poly([Vector2(-13, 0), Vector2(13, 0), Vector2(11, -50), Vector2(-11, -50)], BODY_COLOR)
	visual.add_child(body_poly)
	var band := _poly([Vector2(-12, -40), Vector2(12, -40), Vector2(12, -34), Vector2(-12, -34)], BAND_COLOR)
	visual.add_child(band)
	var eye := _poly([Vector2(3, -46), Vector2(10, -46), Vector2(10, -42), Vector2(3, -42)], WARNING_COLOR)
	visual.add_child(eye)
	ENEMY_SKIN.new().dress(visual, body_poly, "chaser", [body_poly, band, eye])
	# Brazo con cuchilla: pivota en el hombro y apunta hacia delante (+x).
	arm = Node2D.new()
	arm.position = Vector2(8, -32)
	arm.rotation = 0.9
	visual.add_child(arm)
	arm.add_child(_poly([Vector2(0, -3), Vector2(14, -3), Vector2(14, 3), Vector2(0, 3)], BAND_COLOR))
	# Hoja larga: su alcance visual coincide con attack_reach.
	arm.add_child(_poly([Vector2(14, -6), Vector2(80, -3), Vector2(94, 0), Vector2(80, 3), Vector2(14, 6)], BLADE_COLOR))

	warning_label = Label.new()
	warning_label.text = "!"
	warning_label.add_theme_font_size_override("font_size", 24)
	warning_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.2))
	warning_label.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.02))
	warning_label.add_theme_constant_override("outline_size", 6)
	warning_label.position = Vector2(-5, -92)
	warning_label.visible = false
	add_child(warning_label)

	var bar := Node2D.new()
	bar.position = Vector2(0, -62)
	add_child(bar)
	bar.add_child(_poly([Vector2(-17, -4), Vector2(17, -4), Vector2(17, 4), Vector2(-17, 4)], Color(0.16, 0.15, 0.16, 0.8)))
	health_fill = _poly([], Color(0.95, 0.35, 0.3))
	bar.add_child(health_fill)

func reset_dummy() -> void:
	if is_instance_valid(ruby_core):
		ruby_core.reset_core()
	launched = false
	juggle_fall = false
	position = spawn_position
	current_health = max_health
	state = State.IDLE
	state_timer = 0.0
	fall_velocity = 0.0
	fall_distance = 0.0
	knock_velocity = 0.0
	flash_timer = 0.0
	visible = true
	visual.rotation = 0.0
	arm.rotation = 0.9
	warning_label.visible = false
	set_deferred("monitorable", true)
	collision_shape.set_deferred("disabled", false)
	_update_health_bar()

func _physics_process(delta: float) -> void:
	if ruby_core.skips_tick():
		return
	if state == State.DEAD:
		return
	flash_timer = max(flash_timer - delta, 0.0)
	state_timer -= delta
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if launched:
		_update_launch(delta)
		return
	_escape_terrain()
	var grounded := _apply_gravity(delta)
	if state == State.DEAD:
		return

	# Retroceso al recibir golpes.
	if abs(knock_velocity) > 1.0:
		_move_horizontally(knock_velocity * delta, false)
		knock_velocity = move_toward(knock_velocity, 0.0, 900.0 * delta)

	match state:
		State.IDLE, State.CHASE:
			if player and _can_see(player):
				state = State.CHASE
				_face(player)
				var dx: float = player.global_position.x - global_position.x
				if grounded and absf(dx) <= attack_range and _can_strike(player):
					# El aviso fija tanto el lado como el alcance de la zancada.
					lunge_left = clampf(dx * facing - strike_distance, 0.0, max_lunge)
					_start_telegraph()
					if state == State.TELEGRAPH and not warning_label.draw.is_connected(_draw_reach):
						warning_label.draw.connect(_draw_reach)
				elif grounded:
					_move_horizontally(sign(dx) * speed * delta, true)
			else:
				state = State.IDLE
		State.TELEGRAPH:
			warning_label.queue_redraw()
			var progress: float = 1.0 - state_timer / telegraph_time
			arm.rotation = lerp(0.9, -1.9, ease(clamp(progress * 1.5, 0.0, 1.0), 0.5))
			if state_timer <= 0.0:
				state = State.SWING
				state_timer = swing_time
				Sfx.play("enemy_swing")
				swing_hit_done = false
				warning_label.visible = false
		State.SWING:
			var progress: float = clamp(1.0 - state_timer / swing_time, 0.0, 1.0)
			arm.rotation = lerp(-1.9, 1.3, progress)
			if lunge_left > 0.0:
				var step: float = min(lunge_left, max_lunge / swing_time * delta)
				lunge_left -= step
				_move_horizontally(facing * step, true)
			_check_swing_hit(player)
			if state == State.SWING and state_timer <= 0.0:
				state = State.RECOVER
				state_timer = recover_time + (0.0 if swing_hit_done else MISS_PENALTY)
		State.RECOVER, State.STAGGER:
			arm.rotation = lerp_angle(arm.rotation, 0.9, 6.0 * delta)
			visual.rotation = lerp(visual.rotation, 0.0, 6.0 * delta)
			if state_timer <= 0.0:
				state = State.IDLE

	var blink: bool = state == State.TELEGRAPH and int(state_timer * 20.0) % 2 == 0
	body_poly.color = BODY_HIT_COLOR if flash_timer > 0.0 else (WARNING_COLOR if blink else body_color)

func launch_to(point: Vector2, rise_time: float, hang_time: float) -> void:
	if ruby_core != null and ruby_core.locked:
		return
	if state == State.DEAD:
		return
	launched = true
	launch_elapsed = 0.0
	launch_from = global_position
	launch_target = point
	launch_rise = max(rise_time, 0.01)
	launch_hang = hang_time
	knock_velocity = 0.0
	state = State.STAGGER
	state_timer = rise_time + hang_time + 0.3
	warning_label.visible = false

func _update_launch(delta: float) -> void:
	launch_elapsed += delta
	var t: float = clamp(launch_elapsed / launch_rise, 0.0, 1.0)
	if LAUNCH_MOTION.move_to(self, collision_shape, launch_from.lerp(launch_target, ease(t, 0.4))):
		launch_target = global_position
		launch_from = global_position
		launch_elapsed = maxf(launch_elapsed, launch_rise)
	visual.rotation = lerp(visual.rotation, -0.35 * facing, 8.0 * delta)
	arm.rotation = lerp_angle(arm.rotation, 0.9, 6.0 * delta)
	body_poly.color = BODY_HIT_COLOR if flash_timer > 0.0 else body_color
	if launch_elapsed >= launch_rise + launch_hang:
		launched = false
		fall_velocity = 0.0
		fall_distance = 0.0
		juggle_fall = true

func _can_see(player: Node2D) -> bool:
	var offset := player.global_position - global_position
	var alerted: bool = Time.get_ticks_msec() < alert_until_msec
	return abs(offset.x) < detect_range * (2.5 if alerted else 1.0) and abs(offset.y) < (320.0 if alerted else 140.0) and player.current_health > 0

func alert(duration: float) -> void:
	alert_until_msec = Time.get_ticks_msec() + int(duration * 1000.0)

func _face(player: Node2D) -> void:
	facing = 1 if player.global_position.x >= global_position.x else -1
	visual.scale.x = facing

func _start_telegraph() -> void:
	Sfx.play("enemy_alert")
	state = State.TELEGRAPH
	state_timer = telegraph_time
	warning_label.visible = true

# Dibujar sobre el propio aviso lo oculta también al interrumpir, lanzar o reiniciar.
func _reach_warning_segment() -> PackedVector2Array:
	# La guía horizontal nace a la altura del brazo/arma, no cerca del suelo.
	var origin := to_global(Vector2(0.0, arm.position.y))
	var tip := origin + Vector2(facing * (lunge_left + attack_reach), 0.0)
	var wall := terrain_ray(origin, tip)
	if not wall.is_empty():
		tip = wall.position
	return PackedVector2Array([origin, tip])

func _draw_reach() -> void:
	var segment := _reach_warning_segment()
	var localize := warning_label.get_global_transform().affine_inverse()
	var start := localize * segment[0]
	var tip := localize * segment[1]
	var progress := clampf(1.0 - state_timer / telegraph_time, 0.0, 1.0)
	warning_label.draw_line(start, tip, Color(0.9, 0.25, 0.12, 0.45), 3.0)
	warning_label.draw_line(start, start.lerp(tip, progress), WARNING_COLOR, 3.0)
	warning_label.draw_line(tip, tip + Vector2.UP * 9.0, WARNING_COLOR, 3.0)

func _clear_strike_path(player: Node2D) -> bool:
	return terrain_ray(global_position + impact_offset, player.global_position + Vector2(0, -24)).is_empty()

func _can_strike(player: Node2D) -> bool:
	return absf(player.global_position.y - global_position.y) < SWING_HEIGHT and _clear_strike_path(player)

func _check_swing_hit(player: Node2D) -> void:
	if swing_hit_done or player == null or not _clear_strike_path(player):
		return
	var dx: float = (player.global_position.x - global_position.x) * facing
	var dy: float = player.global_position.y - global_position.y
	# Con el rugido activo, que la cuchilla toque su aura ya cuenta (el golpe se parrea).
	var blade_reaches_aura: bool = player.has_method("parry_reaches") and player.parry_reaches(arm.global_position, arm.to_global(Vector2(94, 0)))
	if blade_reaches_aura or (dx > -10.0 and dx < attack_reach and absf(dy) < SWING_HEIGHT):
		swing_hit_done = true
		player.take_damage(attack_damage, global_position + Vector2(0, -26), self)

func _apply_gravity(delta: float) -> bool:
	var reach: float = max(fall_velocity * delta, 0.0) + 2.0
	var query := PhysicsRayQueryParameters2D.create(global_position + Vector2(0, -4), global_position + Vector2(0, reach), 2)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		if fall_distance > FALL_DEATH_HEIGHT and not juggle_fall:
			_explode()
			return true
		juggle_fall = false
		global_position.y = hit.position.y
		fall_velocity = 0.0
		fall_distance = 0.0
		return true
	fall_velocity = min(fall_velocity + GRAVITY * delta, MAX_FALL_SPEED)
	global_position.y += fall_velocity * delta
	fall_distance += fall_velocity * delta
	if fall_distance > 3000.0:
		_die()
	return false

func _move_horizontally(amount: float, stop_at_ledges: bool) -> void:
	if amount == 0.0:
		return
	var direction: float = sign(amount)
	var space := get_world_2d().direct_space_state
	# Pared delante: no avanza (las pasarelas atravesables no cuentan como pared).
	if not terrain_ray(global_position + Vector2(0, -20), global_position + Vector2(direction * 16.0 + amount, -20)).is_empty():
		return
	# Y el cuerpo entero no puede acabar dentro de un bloque (contenedores bajos, bordes de losas).
	if _body_in_terrain(global_position + Vector2(amount, 0.0)) and not _body_in_terrain(global_position):
		return
	# Sin suelo delante: al perseguir no se tira (el retroceso sí puede tirarlo).
	if stop_at_ledges:
		var ahead := global_position + Vector2(direction * 16.0 + amount, 0)
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(ahead + Vector2(0, -4), ahead + Vector2(0, 30), 2))
		if floor_hit.is_empty():
			return
	global_position.x += amount

# Rayo contra el terreno (capa 2) que atraviesa las pasarelas one_way: no son paredes ni techos.
func terrain_ray(from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, 2)
	var excluded: Array[RID] = []
	for _i in range(4):
		query.exclude = excluded
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or not PLATFORM_SCRIPT.is_one_way(hit.collider):
			return hit
		excluded.append(hit.rid)
	return {}

func _body_in_terrain(at: Vector2) -> bool:
	if collision_shape == null or not (collision_shape.shape is RectangleShape2D):
		return false
	var box := RectangleShape2D.new()
	# Un poco más chico que el cuerpo y despegado del suelo: pisar o rozar no cuenta.
	box.size = (collision_shape.shape as RectangleShape2D).size - Vector2(8, 14)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = box
	query.transform = Transform2D(0.0, at + collision_shape.position + Vector2(0, -3))
	query.collision_mask = 2
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 4):
		if not PLATFORM_SCRIPT.is_one_way(hit.collider):
			return true
	return false

# Si algo lo dejó metido dentro de un bloque, sale por el lado libre más cercano (o por encima).
func _escape_terrain() -> void:
	if not _body_in_terrain(global_position):
		return
	for distance in range(8, 260, 8):
		for side in [-1, 1]:
			var spot := global_position + Vector2(side * distance, 0.0)
			if not _body_in_terrain(spot):
				global_position = spot
				return
		var above := global_position + Vector2(0.0, -distance)
		if not _body_in_terrain(above):
			global_position = above
			return

func take_hit(_source_position: Vector2, direction: int = 1, damage: int = 1) -> void:
	if ruby_core != null and ruby_core.locked:
		return
	if ruby_core != null and ruby_core.dying:
		flash_timer = 0.1
		ruby_core.hit_while_dying()
		return
	if state == State.DEAD:
		return
	current_health = max(current_health - max(damage, 0), 0)
	flash_timer = 0.1
	knock_velocity = direction * 200.0
	if current_health > 0:
		Sfx.play("enemy_hurt")
	_update_health_bar()
	# Golpearlo mientras avisa interrumpe su ataque.
	if state == State.TELEGRAPH:
		state = State.STAGGER
		state_timer = 0.3
		warning_label.visible = false
	if current_health == 0:
		ruby_core.enter_dying()

func on_shine_hit(direction: int, strength: float) -> void:
	if ruby_core != null and ruby_core.locked:
		return
	# El golpe del shine no interrumpe su ataque: solo lo empuja (el triple que un golpe normal).
	if state == State.DEAD:
		return
	knock_velocity = direction * strength
	flash_timer = 0.1

func on_deflected(_by: Node) -> void:
	if state != State.SWING:
		return
	ruby_core.register_parry()
	swing_hit_done = true
	state = State.STAGGER
	state_timer = 2.0
	visual.rotation = -0.2 * facing
	Fx.deflect(get_parent(), global_position + Vector2(facing * 24.0, -30))

func pull_towards(point: Vector2, strength: float) -> void:
	if ruby_core != null and ruby_core.locked:
		return
	# El recall del cuchillo lo arrastra hacia Rengar (puede sacarlo de una plataforma).
	knock_velocity = sign(point.x - global_position.x) * strength * 5.0

func _explode() -> void:
	Ferocity.add("void_kill", 40.0, "AL VACÍO", Ferocity.BONUS_COLOR)
	var center := global_position + impact_offset
	Fx.explosion(get_parent(), center, 0.8)
	Fx.text(get_parent(), center + Vector2(0, -30), "¡BOOM!", Color(1.0, 0.75, 0.4))
	current_health = 0
	_die()

func _die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	Stats.add("dummies_killed")
	Sfx.play("enemy_die")
	visible = false
	warning_label.visible = false
	set_deferred("monitorable", false)
	collision_shape.set_deferred("disabled", true)

func _update_health_bar() -> void:
	var ratio: float = float(current_health) / float(max(max_health, 1))
	var right: float = -16.0 + 32.0 * ratio
	health_fill.polygon = PackedVector2Array([Vector2(-16, -3), Vector2(right, -3), Vector2(right, 3), Vector2(-16, 3)])
	health_fill.visible = current_health > 0

func _poly(points: Array, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array(points)
	poly.color = color
	return poly

func on_stagger() -> void:
	if state == State.DEAD:
		return
	state = State.STAGGER
	state_timer = 0.0
	warning_label.hide()
