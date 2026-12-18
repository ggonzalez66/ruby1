extends Area2D

const RUBY_CORE_SCRIPT := preload("res://ruby_core.gd")
var ruby_core: Node2D

# Base común de los guardianes: hurtbox, nombre y núcleo con vida/postura, aviso "!", inicio de combate,
# daño, bloqueo, derrota (con la pantalla de demo completada) y reinicio.
# Cada guardián implementa _build_body(), _boss_process(), is_warning() y lo que necesite.

@export var max_health := 100
@export var boss_name := "GUARDIÁN"
@export var boss_subtitle := ""
@export var min_x := 0.0
@export var max_x := 10000.0
@export var engage_distance := 750.0
@export var block_chance := 0.0
# Probabilidad de shinear de vuelta proyectiles devueltos y el cuchillo (0 = nunca).
@export var shine_chance := 0.0

signal boss_defeated

const WARNING_COLOR := Color(1.0, 0.25, 0.2)
const HIT_FLASH := Color(1.0, 0.5, 0.45)

var body_size := Vector2(70, 150)
var impact_offset := Vector2(0, -80)
var parry_serial := 0
var current_health := 0
var facing := -1
var flash_timer := 0.0
var spawn_position := Vector2.ZERO
var combat_started := false
var defeated := false
var was_warning := false

# Teletransporte entre los pisos de la arena (Marker2D con metadata boss_perch, ver generate_run_stages.py):
# al cruzar umbrales de vida, si Viridy se queda mucho en otro piso o tras un rato en el mismo sitio.
const TELEPORT_HEALTH_STEPS := [0.66, 0.33]
const TELEPORT_IDLE_INTERVAL := 16.0
const TELEPORT_SPLIT_TIME := 5.0
const TELEPORT_COOLDOWN := 4.0
var teleport_steps_done := 0
var teleport_clock := 0.0
var split_clock := 0.0
var teleport_pending := false
var teleport_cooldown := 0.0
var home_range := Vector2.ZERO
var perch_index := -1

var visual: Node2D
var warning_label: Label
var flash_polys: Array = []
var flash_colors: Array = []

func _ready() -> void:
	add_to_group(&"training_dummies")
	add_to_group(&"boss")
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	monitorable = true
	spawn_position = position
	current_health = max_health
	_configure()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = body_size
	shape.shape = rect
	shape.position = Vector2(0, -body_size.y * 0.5)
	add_child(shape)
	visual = Node2D.new()
	add_child(visual)
	_build_body()
	_build_ui()
	_update_health_bar()
	ruby_core = _core_script().new()
	ruby_core.name = "RubyCore"
	add_child(ruby_core)

func _build_ui() -> void:
	warning_label = Label.new()
	warning_label.text = "!"
	warning_label.add_theme_font_size_override("font_size", 40)
	warning_label.add_theme_color_override("font_color", WARNING_COLOR)
	warning_label.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.02))
	warning_label.add_theme_constant_override("outline_size", 8)
	warning_label.position = Vector2(-8, -body_size.y - 80.0)
	warning_label.visible = false
	add_child(warning_label)

	var bar := Node2D.new()
	bar.position = Vector2(0, -body_size.y - 30.0)
	add_child(bar)
	var name_label := Label.new()
	name_label.text = boss_name
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.7))
	name_label.add_theme_color_override("font_outline_color", Color(0.1, 0.03, 0.02))
	name_label.add_theme_constant_override("outline_size", 5)
	name_label.position = Vector2(-82, -30)
	bar.add_child(name_label)

func _physics_process(delta: float) -> void:
	if ruby_core.holds_actor() or ruby_core.slow_skip:
		return
	flash_timer = max(flash_timer - delta, 0.0)
	for index in range(flash_polys.size()):
		flash_polys[index].color = HIT_FLASH if flash_timer > 0.0 else flash_colors[index]
	if defeated:
		return
	# El "!" de cualquier ataque avisado suena una vez al aparecer.
	var warning: bool = is_warning()
	if warning and not was_warning:
		Sfx.play("boss_alert")
	was_warning = warning
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if not combat_started and (_player_engaged(player) or _ally_in_combat()):
		combat_started = true
	_update_teleport(delta, player)
	_boss_process(delta, player)

# ---------- Para sobrescribir

func _core_script() -> Script:
	return RUBY_CORE_SCRIPT

func _configure() -> void:
	pass

func _build_body() -> void:
	pass

func _boss_process(_delta: float, _player: Node2D) -> void:
	pass

func is_warning() -> bool:
	return false

func _can_block() -> bool:
	return false

func _on_block() -> void:
	pass

func _on_hit(_damage: int) -> void:
	pass

func _on_defeat() -> void:
	pass

func _on_reset() -> void:
	pass

func _on_shine() -> void:
	pass

func _shine_color() -> Color:
	return Color(1.0, 0.45, 0.8)

func on_deflected(_by: Node) -> void:
	ruby_core.register_parry(parry_serial)

func on_projectile_parried(token: int) -> void:
	ruby_core.register_parry(token)

func _on_posture_broken() -> void:
	warning_label.hide()

# ---------- Común

func is_defeated() -> bool:
	return defeated

func take_hit(_source_position: Vector2, _direction: int = 1, damage: int = 1, play_hit_sound: bool = true) -> void:
	if ruby_core != null and ruby_core.locked:
		return
	if defeated or ruby_core.final_open:
		return
	current_health = max(current_health - max(damage, 0), 0)
	flash_timer = 0.08
	if current_health > 0 and play_hit_sound:
		Sfx.play("boss_hurt")
	_update_health_bar()
	_on_hit(damage)
	if current_health == 0:
		ruby_core.enter_final_open()

func on_shine_hit(direction: int, strength: float) -> void:
	if ruby_core != null and ruby_core.holds_actor():
		return
	# El golpe del shine no interrumpe al guardián: solo lo empuja un poco hacia atrás.
	if defeated:
		return
	flash_timer = 0.08
	var target_x: float = clamp(position.x + direction * strength * 0.07, min_x, max_x)
	var tween := create_tween()
	tween.tween_property(self, "position:x", target_x, 0.15).set_ease(Tween.EASE_OUT)

func try_shine(_thing: Node) -> bool:
	if defeated or ruby_core.holds_actor() or shine_chance <= 0.0 or randf() >= shine_chance:
		return false
	Sfx.play("shine", 0.0, 0.75)
	Fx.shine(get_parent(), global_position + impact_offset, _shine_color(), 48.0)
	Shine.enemy_feedback(get_tree(), global_position + impact_offset)
	_on_shine()
	return true

func try_block(_source_position: Vector2) -> bool:
	# Bloquea algunos golpes ligeros sin cargar cuando no está atacando.
	if defeated or ruby_core.holds_actor() or block_chance <= 0.0 or not _can_block() or randf() >= block_chance:
		return false
	_on_block()
	return true

func play_ruby_completion_sound() -> void:
	Sfx.play("enemy_die", 4.0, 0.7)

func _defeat() -> void:
	defeated = true
	play_ruby_completion_sound()
	Ferocity.add("boss_kill", 200.0, "GUARDIÁN CAÍDO", Ferocity.BONUS_COLOR)
	warning_label.visible = false
	set_deferred("monitorable", false)
	_on_defeat()
	boss_defeated.emit()
	if not get_tree().get_first_node_in_group(&"gauntlet_director") and get_tree().get_nodes_in_group(&"boss").all(func(b): return b.is_defeated()):
		RunSession.finish_stage()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "rotation", 1.4 * -facing, 0.6)
	tween.tween_property(visual, "modulate:a", 0.25, 0.8)
	Fx.text(get_parent(), global_position + Vector2(0, -body_size.y - 70.0), "¡VICTORIA!", Color(1.0, 0.92, 0.5))
	# Tras un momento, pantalla de demo completada.
	get_tree().create_timer(1.6).timeout.connect(_show_demo_complete)

func _show_demo_complete() -> void:
	if not defeated:
		return
	# En el trío, la torre se completa al caer el último.
	for other in get_tree().get_nodes_in_group(&"boss"):
		if not other.is_defeated():
			return
	# En el Gauntlet decide el director de oleadas (portales para seguir o terminar).
	var director := get_tree().get_first_node_in_group(&"gauntlet_director")
	if director:
		director.on_bosses_defeated()
		return
	var screen := get_tree().get_first_node_in_group(&"demo_complete")
	if screen:
		screen.show_results()

func reset_dummy() -> void:
	if is_instance_valid(ruby_core):
		ruby_core.reset_core()
	parry_serial += 1
	position = spawn_position
	if home_range != Vector2.ZERO:
		min_x = home_range.x
		max_x = home_range.y
	teleport_steps_done = 0
	teleport_clock = 0.0
	split_clock = 0.0
	teleport_pending = false
	perch_index = -1
	current_health = max_health
	defeated = false
	combat_started = false
	flash_timer = 0.0
	visual.rotation = 0.0
	visual.modulate.a = 1.0
	visible = true
	warning_label.visible = false
	set_deferred("monitorable", true)
	_update_health_bar()
	_on_reset()

# ---------- Teletransporte entre pisos

func perches() -> Array:
	var holder := get_tree().current_scene if is_inside_tree() else null
	if holder == null:
		return []
	return holder.get_children().filter(func(node): return node is Marker2D and node.has_meta(&"boss_perch"))

func _teleport_allowed() -> bool:
	# Solo entre ataques: en reposo, sin aviso en curso y con el núcleo cerrado.
	if is_warning() or ruby_core.holds_actor() or ruby_core.is_open() or ruby_core.final_open or ruby_core.locked:
		return false
	var current_state = get("state")
	return current_state == null or int(current_state) == 0

func _update_teleport(delta: float, player: Node2D) -> void:
	if not combat_started or defeated:
		return
	var options := perches()
	if options.size() < 2:
		return
	teleport_cooldown = maxf(teleport_cooldown - delta, 0.0)
	teleport_clock += delta
	var ratio := float(current_health) / maxf(float(max_health), 1.0)
	if teleport_steps_done < TELEPORT_HEALTH_STEPS.size() and ratio <= TELEPORT_HEALTH_STEPS[teleport_steps_done]:
		teleport_steps_done += 1
		teleport_pending = true
	if player != null and absf(player.global_position.y - global_position.y) > 220.0:
		split_clock += delta
	else:
		split_clock = 0.0
	if split_clock >= TELEPORT_SPLIT_TIME or teleport_clock >= TELEPORT_IDLE_INTERVAL:
		teleport_pending = true
	if teleport_pending and teleport_cooldown <= 0.0 and _teleport_allowed():
		teleport_to_perch(player)

func teleport_to_perch(player: Node2D, forced_index := -1) -> bool:
	var options := perches()
	if options.is_empty():
		return false
	if home_range == Vector2.ZERO:
		home_range = Vector2(min_x, max_x)
	var index := forced_index
	if index < 0:
		var candidates: Array = range(options.size()).filter(func(i): return i != perch_index and absf(options[i].global_position.y - global_position.y) > 40.0)
		if candidates.is_empty():
			candidates = range(options.size()).filter(func(i): return i != perch_index)
		if candidates.is_empty():
			return false
		# Si Viridy se quedó en otro piso, va a buscarla; si no, cambia el escenario de la pelea.
		if player != null and split_clock >= TELEPORT_SPLIT_TIME:
			candidates.sort_custom(func(a, b): return absf(options[a].global_position.y - player.global_position.y) < absf(options[b].global_position.y - player.global_position.y))
		else:
			candidates.shuffle()
		index = candidates[0]
	var target: Marker2D = options[index]
	var low := float(target.get_meta(&"min_x", target.global_position.x - 200.0))
	var high := float(target.get_meta(&"max_x", target.global_position.x + 200.0))
	var x := target.global_position.x
	if player != null and absf(player.global_position.y - target.global_position.y) < 120.0:
		# En el mismo piso que Viridy, aparece en el extremo opuesto para avisar antes de atacar.
		x = low + 60.0 if player.global_position.x > (low + high) * 0.5 else high - 60.0
	var parent := get_parent()
	Fx.warp_in(parent, global_position + impact_offset, _shine_color())
	Sfx.play("boss_dash", 0.0, 0.7)
	global_position = Vector2(clampf(x, low, high), target.global_position.y)
	min_x = low
	max_x = high
	perch_index = index
	Fx.warp_in(parent, global_position + impact_offset, _shine_color())
	Fx.text(parent, global_position + Vector2(0, -body_size.y - 70), "¡SE TELETRANSPORTA!", Color(1.0, 0.7, 0.4))
	_face(player)
	teleport_pending = false
	teleport_clock = 0.0
	split_clock = 0.0
	teleport_cooldown = TELEPORT_COOLDOWN
	return true

func _update_health_bar() -> void:
	if is_instance_valid(ruby_core):
		ruby_core.queue_redraw()

# ---------- Utilidades

func _distance_to(player: Node2D) -> float:
	return abs(player.global_position.x - global_position.x)

func _player_engaged(player: Node2D) -> bool:
	if player == null:
		return false
	var offset := player.global_position - global_position
	return abs(offset.x) < engage_distance and abs(offset.y) < 300.0

func _ally_in_combat() -> bool:
	# En el trío, en cuanto uno entra en combate entran todos.
	for other in get_tree().get_nodes_in_group(&"boss"):
		if other != self and other.combat_started and not other.is_defeated():
			return true
	return false

func _face(player: Node2D) -> void:
	if player == null:
		return
	facing = 1 if player.global_position.x >= global_position.x else -1
	visual.scale.x = facing

func _hit_player(player: Node, damage: int) -> void:
	player.take_damage(damage, global_position + Vector2(0, -60), self)

func _segment_hits_player(player: Node2D, from: Vector2, to: Vector2, radius: float) -> bool:
	# ¿Algún punto del cuerpo de Rengar está a menos de "radius" del segmento (coordenadas globales)?
	if player == null:
		return false
	# Con el rugido activo, tocar su aura ya cuenta (el golpe se parrea).
	if player.has_method("parry_reaches") and player.parry_reaches(from, to):
		return true
	for offset in [Vector2(0, -4), Vector2(0, -14), Vector2(0, -26)]:
		var point: Vector2 = player.global_position + offset
		var closest := Geometry2D.get_closest_point_to_segment(point, from, to)
		if closest.distance_to(point) <= radius:
			return true
	return false

func _make_trail() -> Line2D:
	# Estela de los ataques: gruesa en la punta reciente y transparente en la cola.
	var trail := Line2D.new()
	trail.width = 18.0
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 0.35, 0.25, 0.0))
	gradient.set_color(1, Color(1.0, 0.92, 0.85, 0.8))
	trail.gradient = gradient
	var width := Curve.new()
	width.add_point(Vector2(0.0, 0.1))
	width.add_point(Vector2(1.0, 1.0))
	trail.width_curve = width
	trail.top_level = true
	add_child(trail)
	return trail

func _add_flash_poly(poly: Polygon2D) -> Polygon2D:
	flash_polys.append(poly)
	flash_colors.append(poly.color)
	return poly

func _poly(points: Array, color: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array(points)
	poly.color = color
	return poly

func on_stagger() -> void:
	_on_posture_broken()
	# La duración la lleva RubyCore; esto no abre el núcleo ni reduce postura.
	set("state_timer", 0.0)
