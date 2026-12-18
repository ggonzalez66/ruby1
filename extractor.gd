extends Area2D

# Extractor de rubíes: la maquinaria que la fábrica esconde en sus recintos. Romperlos es el objetivo de las
# etapas normales de la run (run_encounter.gd): cuando no queda ninguno activo se abre la salida, aunque
# los guardias sigan en pie. Cada extractor roto suelta rubíes.
# Un puesto inactivo (active = false) es solo la losa vacía con los cables cortados: no se puede golpear
# y su chimenea está fría. Los activos echan una columna de humo rojizo que se ve desde lejos: es la
# pista para elegir ruta sin marcar en qué piso ni detrás de qué puerta está.

signal destroyed(extractor: Node)

@export var active := true
@export var max_health := 12
@export var ruby_reward := 3

const BODY := Vector2(110, 170)
const STEEL := Color(0.3, 0.32, 0.36)
const STEEL_LIGHT := Color(0.52, 0.55, 0.6)
const STEEL_DARK := Color(0.14, 0.15, 0.18)
const RUBY := Color(1.0, 0.12, 0.24)
const HAZARD_YELLOW := Color(0.95, 0.72, 0.12)

var health := 0
var broken := false
var clock := 0.0
var flash_left := 0.0
var shake_left := 0.0
var impact_offset := Vector2(0, -90)
var plume: Node2D

func _ready() -> void:
	add_to_group(&"extractors")
	health = max_health
	collision_layer = 8 if active else 0
	collision_mask = 0
	monitoring = false
	monitorable = active
	z_index = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = BODY
	shape.shape = rect
	shape.position = Vector2(0, -BODY.y * 0.5)
	add_child(shape)
	if active:
		plume = Node2D.new()
		plume.name = "Plume"
		plume.z_index = 6
		plume.draw.connect(_draw_plume)
		add_child(plume)

func set_active(value: bool) -> void:
	active = value
	collision_layer = 8 if active else 0
	monitorable = active
	if active and not is_instance_valid(plume):
		plume = Node2D.new()
		plume.name = "Plume"
		plume.z_index = 6
		plume.draw.connect(_draw_plume)
		add_child(plume)
	elif not active and is_instance_valid(plume):
		plume.queue_free()
		plume = null
	queue_redraw()

func is_active() -> bool:
	return active and not broken

func take_hit(_source_position: Vector2, _direction: int = 1, damage: int = 1, _play_sound: bool = true) -> void:
	if not is_active():
		return
	health = maxi(health - maxi(damage, 1), 0)
	flash_left = 0.09
	shake_left = 0.18
	Fx.impact(get_parent(), global_position + impact_offset + Vector2(randf_range(-20, 20), randf_range(-30, 30)), Fx.GOLD, 1.3)
	Sfx.play("guard_break", -4.0, 1.4 + randf() * 0.1)
	if health <= 0:
		_break_apart()

func _break_apart() -> void:
	broken = true
	collision_layer = 0
	set_deferred("monitorable", false)
	var center := global_position + impact_offset
	var parent := get_parent()
	Fx.big_explosion(parent, center, 1.1)
	Fx.ruby_burst(parent, center, RUBY, 90.0)
	Fx.shockwave(parent, center, RUBY.lightened(0.3), 1.2)
	Sfx.play("enemy_die", 3.0, 0.6)
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if Upgrades.active:
		Upgrades.add_rubies(ruby_reward)
	if player != null:
		Fx.absorb_orbs(parent, center, player, RUBY.lightened(0.15), 6 + 2 * ruby_reward)
		if player.has_method("_camera_kick"):
			player._camera_kick(0.35, 0.03)
	Fx.text(parent, center + Vector2(0, -70), "¡EXTRACTOR DESTRUIDO!  +%d RUBÍES" % ruby_reward, RUBY.lightened(0.35))
	Stats.add("extractors_destroyed")
	destroyed.emit(self)
	queue_redraw()

func _process(delta: float) -> void:
	clock += delta
	flash_left = maxf(flash_left - delta, 0.0)
	shake_left = maxf(shake_left - delta, 0.0)
	queue_redraw()
	if is_instance_valid(plume):
		plume.queue_redraw()

func _draw() -> void:
	var shake := Vector2(randf_range(-3, 3), 0) if shake_left > 0.0 else Vector2.ZERO
	# Losa con franjas de peligro.
	draw_rect(Rect2(-80, -14, 160, 14), STEEL_DARK)
	var x := -80.0
	while x < 80.0:
		draw_rect(Rect2(x, -14, 10, 5), HAZARD_YELLOW if int((x + 80.0) / 10.0) % 2 == 0 else STEEL_DARK)
		x += 10.0
	if not active:
		# Puesto vacío: cables cortados, sin máquina.
		for side in [-1.0, 1.0]:
			draw_line(Vector2(side * 40, -14), Vector2(side * 52, -40), STEEL_DARK, 5.0)
			draw_line(Vector2(side * 52, -40), Vector2(side * 46, -48), Color(0.9, 0.6, 0.2, 0.6), 2.0)
		return
	if broken:
		# Restos humeantes.
		draw_colored_polygon(PackedVector2Array([Vector2(-60, -14), Vector2(-40, -60), Vector2(-10, -36), Vector2(20, -74), Vector2(56, -14)]), STEEL_DARK)
		for index in range(3):
			var t := fmod(clock * 0.6 + index * 0.33, 1.0)
			draw_circle(Vector2(-20 + index * 22, -60 - t * 90), 10 + 16 * t, Color(0.2, 0.2, 0.22, 0.5 * (1.0 - t)))
		return
	var tint := Color(1.6, 1.3, 1.3) if flash_left > 0.0 else Color.WHITE
	var base := shake
	# Cuerpo de la bomba de extracción.
	draw_rect(Rect2(base + Vector2(-50, -150), Vector2(100, 136)), STEEL * tint)
	draw_rect(Rect2(base + Vector2(-50, -150), Vector2(100, 8)), STEEL_LIGHT * tint)
	draw_rect(Rect2(base + Vector2(-56, -40), Vector2(112, 26)), STEEL_DARK)
	# Tanque de rubí que late.
	var pulse := 0.55 + 0.45 * sin(clock * 5.0)
	draw_rect(Rect2(base + Vector2(-24, -126), Vector2(48, 70)), Color(0.08, 0.02, 0.04))
	var level := 0.5 + 0.35 * sin(clock * 1.7)
	draw_rect(Rect2(base + Vector2(-20, -60 - 62 * level), Vector2(40, 62 * level)), RUBY.lerp(Color(1, 0.6, 0.65), 0.3 * pulse))
	draw_circle(base + Vector2(0, -92), 30, Color(RUBY, 0.12 * pulse))
	# Pistón y engranaje.
	var stroke := 14.0 * absf(sin(clock * 4.2))
	draw_rect(Rect2(base + Vector2(-8, -186 + stroke), Vector2(16, 40)), STEEL_LIGHT * tint)
	draw_rect(Rect2(base + Vector2(-26, -194 + stroke), Vector2(52, 10)), STEEL_DARK)
	var gear_center := base + Vector2(38, -150)
	draw_circle(gear_center, 18, STEEL_DARK)
	for index in range(8):
		var angle := clock * 3.0 + TAU * index / 8.0
		draw_line(gear_center, gear_center + Vector2.from_angle(angle) * 22.0, STEEL_LIGHT * tint, 5.0)
	draw_circle(gear_center, 6, RUBY)
	# Chimenea.
	draw_rect(Rect2(base + Vector2(-46, -210), Vector2(18, 70)), STEEL_DARK)
	# Barra de integridad.
	if health < max_health:
		draw_rect(Rect2(base + Vector2(-50, -232), Vector2(100, 8)), Color(0.05, 0.02, 0.03))
		draw_rect(Rect2(base + Vector2(-49, -231), Vector2(98.0 * health / max_health, 6)), RUBY.lightened(0.2))

# Columna de humo rojizo, por encima del techo del recinto: se ve desde lejos.
func _draw_plume() -> void:
	if broken or not active or not is_instance_valid(plume):
		return
	for index in range(9):
		var t := fmod(clock * 0.35 + index / 9.0, 1.0)
		var at := Vector2(-37 + sin(clock * 1.3 + index) * 18.0 * t, -214 - t * 560.0)
		var radius := 10.0 + 34.0 * t
		plume.draw_circle(at, radius, Color(0.55, 0.16, 0.2, 0.42 * (1.0 - t)))
		plume.draw_circle(at + Vector2(6, -4), radius * 0.6, Color(1.0, 0.35, 0.35, 0.18 * (1.0 - t)))
