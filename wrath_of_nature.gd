extends Node2D

enum State { IDLE, CHARGING, READY, AIM, RUSH, RECOIL, SHATTER, RECOVERY, BOSS_RUSH }
const SSS_COLOR := Color(1.0, 0.18, 0.4)
const JADE := Color(0.22, 0.65, 0.43)
@export var charge_duration := 1.0
@export var ready_duration := 4.0
@export var aim_duration := 0.50
@export var rush_speed := 1850.0
@export var max_distance := 4800.0
@export var max_rush_duration := 3.0
@export var recoil_duration := 0.12
@export var shatter_duration := 0.30
@export var recovery_duration := 0.18
@export var brake_duration := 0.45
@export var brake_speed_ratio := 0.5
@export var wall_bounce_speed := 1100.0
@export var wall_bounce_duration := 0.4
# Bestia: ancho en pantalla de la celda de 768 px (antes 185) y fauces por delante de Viridy.
const BEAST_WIDTH := 300.0
const CELL_CENTER := Vector2(384, 256)
const MOUTH_X := 660.0
const MOUTH_AHEAD := 56.0
const CENTER := Vector2(0, -42)
# Fila de las patas de cada frame de galope y de los agachados (píxeles de la hoja).
const GALLOP_FEET := [355.0, 358.0, 365.0, 364.0]
const CROUCH_FEET := 353.0
const CAPTURE_RADIUS := 58.0
# Mejora "wrath_chain" (Ira encadenada): al morder a un enemigo la bestia se detiene, se elige otra de las
# 8 direcciones y se vuelve a lanzar, cada vez más rápido. Mantener el ataque ligero pasa de largo.
const CHAIN_SPEEDUP := 0.22
const CHAIN_AIM_TIME := 0.34
const MAX_CHAINS := 12

var player: CharacterBody2D
var state := State.IDLE
var elapsed := 0.0
var ready_left := 0.0
var distance := 0.0
var direction := Vector2.RIGHT
var recoil := Vector2.ZERO
var recoil_time := 0.12
var braking := false
var captured: Array[Node2D] = []
var seen_bosses := {}
var pending_boss: Node2D
var resume_after_boss := false
var afterimage_wait := 0.0
var trail_wait := 0.0
var clock := 0.0
var landed := false
# Avance horizontal apoyado en el suelo: galopa y deja polvo en cada pisada.
var galloping := false
var gallop_frame := -1
var aura: Node2D
var recovery_ghost: Sprite2D
var chain_count := 0
var current_speed := 0.0
var aim_time := 0.5
# No convertir el stick de apuntado ni el gatillo sostenido en una carrera al salir.
var held_axis := 0.0
var held_sprint := false

func _ready() -> void:
	player = get_parent()
	z_index = 3
	aura = Node2D.new()
	aura.z_index = -6
	aura.draw.connect(_draw_aura)
	add_child(aura)

func movement_axis(axis: float) -> float:
	if signf(axis) != held_axis or Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("move_right"):
		held_axis = 0.0
	return axis if held_axis == 0.0 else 0.0

func controls_movement() -> bool:
	return state in [State.AIM, State.RUSH, State.RECOIL, State.SHATTER, State.RECOVERY]

func uses_beast() -> bool:
	# En la Ira encadenada la bestia sigue a la vista mientras se elige la siguiente dirección.
	return state in [State.RUSH, State.RECOIL, State.SHATTER] or (state == State.AIM and chain_count > 0)

func invulnerable() -> bool:
	return controls_movement() or state == State.BOSS_RUSH

func is_ready() -> bool:
	return state in [State.READY, State.AIM]

func tick(delta: float) -> void:
	clock += delta
	if not Input.is_action_pressed("dash") or Input.is_action_just_pressed("dash"):
		held_sprint = false
	if player.dead:
		cancel()
		return
	if state in [State.IDLE, State.CHARGING]:
		var can_charge: bool = player.is_crouching() and Ferocity.can_arm_wrath()
		if can_charge:
			if state != State.CHARGING:
				Sfx.start_loop("wrath_charge")
			state = State.CHARGING
			Ferocity.drain_locked = true
			elapsed += delta
			if elapsed >= charge_duration:
				arm()
		elif state == State.CHARGING:
			Sfx.stop_loop("wrath_charge")
			state = State.IDLE
			elapsed = 0.0
			Ferocity.drain_locked = false
	elif state == State.READY:
		ready_left = maxf(ready_left - delta, 0.0)
		Ferocity.special_progress = ready_left / ready_duration
		_destroy_projectiles()
		if ready_left <= 0.0:
			cancel()
	elif controls_movement():
		player._update_timers(delta)
		elapsed += delta
		_destroy_projectiles()
		match state:
			State.AIM:
				var input_direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
				if input_direction.length_squared() >= 0.01:
					var candidate := Vector2(signf(input_direction.x), signf(input_direction.y)).normalized()
					if not (landed and _blocked_on_ground(candidate)):
						direction = candidate
				player.velocity = Vector2.ZERO
				Ferocity.special_progress = maxf(1.0 - elapsed / aim_time, 0.0)
				if elapsed >= aim_time:
					launch(direction, chain_count > 0)
			State.RUSH:
				if Input.is_action_just_pressed("heavy_attack"):
					_brake()
				else:
					_rush(delta)
			State.RECOIL:
				var left := 1.0 - clampf(elapsed / recoil_time, 0.0, 1.0)
				player.velocity = recoil * left * left
				var bump := player.move_and_collide(player.velocity * delta)
				if bump != null and braking and absf(bump.get_normal().x) > 0.7:
					_wall_bounce(bump.get_normal(), bump.get_position())
				elif elapsed >= recoil_time:
					state = State.SHATTER
					elapsed = 0.0
			State.SHATTER:
				player.velocity = Vector2.ZERO
				if elapsed >= shatter_duration:
					_shatter()
			State.RECOVERY:
				var progress := clampf(elapsed / recovery_duration, 0.0, 1.0)
				player.animated_sprite.self_modulate.a = progress
				if is_instance_valid(recovery_ghost):
					recovery_ghost.modulate.a = 1.0 - progress
				if progress >= 1.0:
					player.velocity = Vector2.ZERO
					player.move_and_slide()
					cancel()
					held_axis = signf(Input.get_axis("move_left", "move_right"))
					held_sprint = Input.is_action_pressed("dash")
					return
		if uses_beast():
			_pose()
		player.shadow.visible = landed
		Ferocity.update_airtime(delta, landed, false)
	aura.queue_redraw()
	queue_redraw()

func arm() -> void:
	if state not in [State.IDLE, State.CHARGING] or not Ferocity.can_arm_wrath():
		return
	Ferocity.spend_wrath()
	Ferocity.style_locked = true
	Ferocity.special_name = "Wrath of Nature"
	Ferocity.special_progress = 1.0
	state = State.READY
	elapsed = 0.0
	ready_left = ready_duration
	Sfx.stop_loop("wrath_charge")
	Sfx.play("wrath_ready")
	Fx.text(player.get_parent(), player.global_position + Vector2(0, -80), "WRATH OF NATURE", SSS_COLOR)
	Stats.add("wrath_charged")

func begin_aim() -> bool:
	if state != State.READY or player.execution_core != null:
		return false
	direction = Vector2(player.facing, 0)
	player._cancel_all_states()
	player._cancel_attack_for_chain()
	player._update_roar_aura()
	player.velocity = Vector2.ZERO
	player.knife_throw_pose_timer = 0.0
	state = State.AIM
	elapsed = 0.0
	aim_time = aim_duration
	chain_count = 0
	landed = player.is_on_floor()
	var pose: StringName = player.ANIMATION_CROUCH if landed else player.ANIMATION_AERIAL_STALL
	player.animated_sprite.play(pose)
	player._align_character_animation(pose)
	Sfx.play("wrath_aim")
	return true

func launch(input_direction: Vector2, keep_captured: bool = false) -> bool:
	if not is_ready() or input_direction.length_squared() < 0.01 or player.execution_core != null:
		return false
	direction = Vector2(signf(input_direction.x), signf(input_direction.y)).normalized()
	player._cancel_all_states()
	player._cancel_attack_for_chain()
	player._update_roar_aura()
	if player.knife_scrape.active:
		player.knife_scrape.end()
	player.knife_throw_pose_timer = 0.0
	player.animated_sprite.modulate = Color.WHITE
	player.charge_glow_material.set_shader_parameter("glow_amount", 0.0)
	if not keep_captured:
		chain_count = 0
	current_speed = rush_speed * (1.0 + CHAIN_SPEEDUP * chain_count)
	player.velocity = direction * current_speed
	player.facing = -1 if direction.x < -0.01 else (1 if direction.x > 0.01 else player.facing)
	player._update_facing_visual()
	state = State.RUSH
	elapsed = 0.0
	distance = 0.0
	landed = false
	galloping = _touches_ground()
	gallop_frame = -1
	afterimage_wait = 0.0
	trail_wait = 0.0
	if not keep_captured:
		captured.clear()
		seen_bosses.clear()
	_pose()
	Sfx.play("wrath_launch", 0.0, 1.0 + 0.06 * chain_count)
	Sfx.start_loop("wrath_rush")
	Stats.add("wrath_launched")
	return true

func _rush(delta: float) -> void:
	var from := player.global_position
	var remaining := minf(current_speed * delta, maxf(max_distance - distance, 0.0))
	player.velocity = direction * current_speed
	var collision := player.move_and_collide(direction * remaining)
	var to := player.global_position
	distance += from.distance_to(to)
	galloping = _touches_ground()
	var caught := _capture_segment(from + CENTER, to + CENTER + direction * MOUTH_AHEAD)
	if is_instance_valid(pending_boss):
		_begin_boss_rush(collision == null and _chains())
		return
	if collision == null and caught > 0 and _chains():
		_start_chain()
		return
	Ferocity.special_progress = maxf(1.0 - distance / max_distance, 0.0)
	afterimage_wait -= delta
	if afterimage_wait <= 0.0:
		afterimage_wait = 0.035
		player.unstoppable_glow = true
		player.afterimage_unstoppable_material.set_shader_parameter("glow_color", SSS_COLOR)
		player._spawn_afterimage()
	trail_wait -= delta
	if trail_wait <= 0.0:
		trail_wait = 0.045
		Fx.jade_splash(player.get_parent(), to + CENTER, -direction, 0.50, 0.65)
	if galloping and player.animated_sprite.animation == player.ANIMATION_WRATH_GALLOP and player.animated_sprite.frame != gallop_frame:
		gallop_frame = player.animated_sprite.frame
		# Pisada: polvo bajo las patas y un golpe grave.
		Fx.dust(player.get_parent(), to + Vector2(player.facing * 30.0, 0), Vector2(-player.facing, -0.4), 6, 1.6)
		Sfx.play("step", 4.0, 0.55, true)
	if collision != null or distance >= max_distance - 0.1 or elapsed >= max_rush_duration:
		Sfx.stop_loop("wrath_rush")
		if collision != null and absf(collision.get_normal().x) > 0.7:
			_wall_bounce(collision.get_normal(), collision.get_position())
			return
		if collision != null:
			Fx.jade_burst(player.get_parent(), collision.get_position(), 1.3)
		landed = galloping or (collision != null and collision.get_normal().y < -0.7)
		recoil = (collision.get_normal() if collision != null else -direction) * 190.0
		recoil_time = recoil_duration
		braking = false
		state = State.RECOIL
		elapsed = 0.0
		Sfx.play("wrath_impact")
		player._camera_kick(0.55, 0.045)

func _touches_ground() -> bool:
	return absf(direction.y) < 0.01 and player.test_move(player.global_transform, Vector2.DOWN * 6.0)

func _blocked_on_ground(candidate: Vector2) -> bool:
	# Desde el suelo no se apunta hacia abajo (abajo-adelante, abajo, abajo-atrás) ni hacia atrás.
	return candidate.y > 0.01 or (absf(candidate.y) < 0.01 and signf(candidate.x) == -player.facing)

func _brake() -> void:
	# Heavy durante el avance: frena deslizándose hacia delante y ejecuta ahí lo capturado.
	Sfx.stop_loop("wrath_rush")
	Sfx.play("skid")
	Sfx.play("wrath_impact", -4.0, 0.85)
	Fx.jade_burst(player.get_parent(), player.global_position + Vector2(0, -42), 0.8)
	landed = player.test_move(player.global_transform, Vector2.DOWN * 4.0)
	# Frenada gradual: parte de la mitad de la velocidad del avance y se apaga con suavidad.
	recoil = direction * current_speed * brake_speed_ratio
	recoil_time = brake_duration
	braking = true
	state = State.RECOIL
	elapsed = 0.0
	player._camera_kick(0.3, 0.03)

func _wall_bounce(normal: Vector2, point: Vector2) -> void:
	# Contra una pared el peso lo devuelve varios metros antes de romper los Rubies.
	Fx.jade_burst(player.get_parent(), point, 1.3)
	Sfx.play("wrath_impact")
	player._camera_kick(0.55, 0.045)
	landed = false
	recoil = Vector2(signf(normal.x), -0.18).normalized() * wall_bounce_speed
	recoil_time = wall_bounce_duration
	braking = false
	state = State.RECOIL
	elapsed = 0.0

func _chains() -> bool:
	return Upgrades.has("wrath_chain") and not Input.is_action_pressed("attack") and chain_count < MAX_CHAINS

func _start_chain() -> void:
	# Se queda mordiendo al enemigo y elige la siguiente dirección.
	Sfx.stop_loop("wrath_rush")
	Sfx.play("wrath_impact", -2.0, 1.0 + 0.08 * chain_count)
	chain_count += 1
	player._camera_kick(0.35, 0.03)
	Fx.text(player.get_parent(), player.global_position + Vector2(0, -96), "CADENA ×%d" % chain_count, SSS_COLOR.lightened(0.3))
	state = State.AIM
	elapsed = 0.0
	aim_time = CHAIN_AIM_TIME
	landed = false
	galloping = false
	player.velocity = Vector2.ZERO
	Stats.add("wrath_chains")

func _capture_segment(from: Vector2, to: Vector2) -> int:
	var caught := 0
	var shape := CapsuleShape2D.new()
	shape.radius = CAPTURE_RADIUS
	shape.height = from.distance_to(to) + CAPTURE_RADIUS * 2.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D((to - from).angle() - PI * 0.5, from.lerp(to, 0.5))
	query.collision_mask = 8
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for hit in player.get_world_2d().direct_space_state.intersect_shape(query, 128):
		var enemy: Node2D = hit.collider
		var core: Node2D = enemy.get_node_or_null("RubyCore")
		if core == null or core in captured:
			continue
		var closest := Geometry2D.get_closest_point_to_segment(core.global_position, from, to)
		var ray := PhysicsRayQueryParameters2D.create(closest, core.global_position, 2)
		if not player.get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		if core.boss and (is_instance_valid(pending_boss) or core.final_open or seen_bosses.has(core.get_instance_id())):
			continue
		if core.claim_wrath(player):
			if core.boss:
				pending_boss = core
				seen_bosses[core.get_instance_id()] = true
			else:
				captured.append(core)
			caught += 1
			Fx.impact(player.get_parent(), core.global_position, [JADE.darkened(0.7), JADE, Color(0.8, 1.0, 0.7)], 1.3)
			Sfx.play("wrath_hit", -2.0, 1.0 + minf(captured.size() * 0.025, 0.2), true)
	return caught

func _begin_boss_rush(resume: bool) -> void:
	Sfx.stop_loop("wrath_rush")
	resume_after_boss = resume
	state = State.BOSS_RUSH
	player._queue_execution(pending_boss, true, true)

func finish_boss_rush(completed: bool) -> void:
	if state != State.BOSS_RUSH:
		return
	pending_boss = null
	if not completed or player.dead:
		cancel()
		return
	if resume_after_boss:
		_start_chain()
	else:
		state = State.SHATTER
		elapsed = shatter_duration

func _shatter() -> void:
	var count := captured.size()
	var mouth := player.global_position + CENTER + direction * MOUTH_AHEAD
	for core in captured:
		if is_instance_valid(core) and core.complete_wrath(player, mouth):
			player.heal(player.boss_execution_heal if core.boss else player.execution_heal)
			player.register_execution(core.boss)
	captured.clear()
	Fx.shatter(player.get_parent(), mouth, Color(1.0, 0.1, 0.18), 70.0)
	Sfx.play("wrath_shatter")
	Stats.add("wrath_rubies", count)
	recovery_ghost = Sprite2D.new()
	recovery_ghost.texture = player.animated_sprite.sprite_frames.get_frame_texture(player.animated_sprite.animation, player.animated_sprite.frame)
	recovery_ghost.transform = player.animated_sprite.transform
	recovery_ghost.flip_h = player.animated_sprite.flip_h
	recovery_ghost.material = player.charge_glow_material.duplicate()
	recovery_ghost.z_index = 2
	player.add_child(recovery_ghost)
	state = State.RECOVERY
	elapsed = 0.0
	player.velocity = Vector2.ZERO
	player.animated_sprite.rotation = 0.0
	player._update_character_animation()
	player.animated_sprite.self_modulate.a = 0.0

func _pose() -> void:
	var animation: StringName = player.ANIMATION_WRATH_CHEW
	if state == State.RUSH:
		animation = player.ANIMATION_WRATH_GALLOP if galloping else player.ANIMATION_WRATH_RUSH
	player.animated_sprite.play(animation)
	player._align_character_animation(animation)
	var factor := BEAST_WIDTH / (CELL_CENTER.x * 2.0)
	# Las fauces quedan MOUTH_AHEAD por delante: el cuerpo grande se extiende hacia atrás.
	var ahead := (MOUTH_X - CELL_CENTER.x) * factor - MOUTH_AHEAD
	var grounded := galloping if state == State.RUSH else (landed and absf(direction.y) < 0.01)
	if grounded:
		var frame: int = player.animated_sprite.frame
		var feet: float = GALLOP_FEET[mini(frame, GALLOP_FEET.size() - 1)] if animation == player.ANIMATION_WRATH_GALLOP else CROUCH_FEET
		player.animated_sprite.rotation = 0.0
		player.animated_sprite.position = Vector2(-player.facing * ahead, -(feet - CELL_CENTER.y) * factor + 2.0)
	else:
		player.animated_sprite.rotation = direction.angle() - (PI if player.facing < 0 else 0.0)
		player.animated_sprite.position = CENTER - direction * ahead
	player.animated_sprite.flip_h = player.facing < 0
	player.mane_emitter.follow(player.animated_sprite, player.facing, true, SSS_COLOR)

func _destroy_projectiles() -> void:
	var center: Vector2 = player.global_position + CENTER
	for projectile in get_tree().get_nodes_in_group(&"projectiles"):
		if projectile.global_position.distance_to(center) <= 100.0:
			if projectile.has_method("_destroy"):
				projectile._destroy()
			else:
				projectile.queue_free()

func cancel() -> void:
	held_axis = 0.0
	held_sprint = false
	if state == State.RUSH:
		Sfx.stop_loop("wrath_rush")
	if state == State.CHARGING:
		Sfx.stop_loop("wrath_charge")
	for core in captured:
		if is_instance_valid(core):
			core.release_claim(player)
	captured.clear()
	if is_instance_valid(pending_boss):
		pending_boss.release_claim(player)
	pending_boss = null
	seen_bosses.clear()
	resume_after_boss = false
	if is_instance_valid(recovery_ghost):
		recovery_ghost.queue_free()
	recovery_ghost = null
	if is_instance_valid(player):
		player.animated_sprite.self_modulate.a = 1.0
		if controls_movement():
			player.animated_sprite.rotation = 0.0
			player.velocity = Vector2.ZERO
	if state not in [State.IDLE, State.CHARGING]:
		Ferocity.reset()
	Ferocity.drain_locked = false
	state = State.IDLE
	elapsed = 0.0
	ready_left = 0.0
	chain_count = 0
	aura.queue_redraw()
	queue_redraw()

func _draw_aura() -> void:
	if state not in [State.CHARGING, State.READY, State.AIM]:
		return
	var strength := clampf(elapsed / charge_duration, 0.0, 1.0) if state == State.CHARGING else 1.0
	var points := PackedVector2Array([Vector2(-36, 0), Vector2(-45, -24), Vector2(-34, -18), Vector2(-47, -53), Vector2(-32, -43), Vector2(-34, -79), Vector2(-18, -62), Vector2(-10, -99), Vector2(0, -85), Vector2(15, -98), Vector2(18, -62), Vector2(37, -79), Vector2(30, -43), Vector2(46, -49), Vector2(37, -14), Vector2(43, -20), Vector2(34, 0), Vector2(-36, 0)])
	for i in range(1, points.size() - 2):
		points[i].y += sin(clock * 25.0 + i * 2.7) * 3.0
		points[i] *= 0.65 + 0.35 * strength
	aura.draw_colored_polygon(points, Color(0.95, 0.01, 0.04, 0.15 * strength))
	aura.draw_polyline(points, Color(1.0, 0.08, 0.16, 0.8 * strength), 1.8, true)

func _draw() -> void:
	if state == State.AIM:
		var center := Vector2(0, -42)
		var tip := center + direction * 72.0
		var base := tip - direction * 14.0
		draw_line(center + direction * 36.0, tip, SSS_COLOR, 3.0, true)
		draw_colored_polygon(PackedVector2Array([tip, base + direction.orthogonal() * 7.0, base - direction.orthogonal() * 7.0]), SSS_COLOR)
		draw_arc(center, 30.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(1.0 - elapsed / aim_duration, 0.0), 32, SSS_COLOR, 2.0, true)
		return
	if not uses_beast():
		return
	for i in range(mini(captured.size(), 20)):
		var point := CENTER + direction * (MOUTH_AHEAD - 2.0) + direction.orthogonal() * ((i % 5) - 2) * 4.0 - direction * (i / 5) * 7.0
		draw_colored_polygon(PackedVector2Array([point + Vector2(0, -4), point + Vector2(3, 0), point + Vector2(0, 4), point + Vector2(-3, 0)]), Color(1.0, 0.12, 0.22))
