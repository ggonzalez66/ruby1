extends Area2D

# Extractor de rubíes: la maquinaria que la fábrica esconde en sus recintos. Romperlos es el objetivo de las
# etapas normales de la run (run_encounter.gd): cuando no queda ninguno activo se abre la salida, aunque
# los guardias sigan en pie.
# La vida se lee en el líquido rojo del tanque: cada golpe lo vacía un poco. Con el tanque seco queda
# expuesto (chispas y el núcleo latiendo) y hay que EJECUTARLO con un ataque fuerte, como a un enemigo
# (extractor_core.gd hace de núcleo). Entonces revienta a lo grande, suelta rubíes y la ejecución cura.
# Un puesto inactivo (active = false) es solo la losa vacía con los cables cortados: no se puede golpear
# y su chimenea está fría. Los activos echan una columna de humo rojizo que se ve desde lejos: es la
# pista para elegir ruta sin marcar en qué piso ni detrás de qué puerta está.

signal destroyed(extractor: Node)

const CORE_SCRIPT := preload("res://extractor_core.gd")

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
var exposed := false
var clock := 0.0
var flash_left := 0.0
var shake_left := 0.0
var spark_left := 0.0
# Nivel visible del líquido (persigue a health/max_health con un poco de oleaje).
var liquid := 1.0
var slosh := 0.0
var impact_offset := Vector2(0, -90)
var plume: Node2D
var core: Node2D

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
	rect.size = _body_size()
	shape.shape = rect
	shape.position = Vector2(0, -_body_size().y * 0.5)
	add_child(shape)
	core = CORE_SCRIPT.new()
	core.name = "RubyCore"
	add_child(core)
	if active:
		_make_plume()

func _body_size() -> Vector2:
	return BODY

func _make_plume() -> void:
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
		_make_plume()
	elif not active and is_instance_valid(plume):
		plume.queue_free()
		plume = null
	queue_redraw()

func is_active() -> bool:
	return active and not broken

func health_ratio() -> float:
	return float(health) / float(maxi(max_health, 1))

func take_hit(_source_position: Vector2, _direction: int = 1, damage: int = 1, _play_sound: bool = true) -> void:
	if not is_active() or exposed:
		if exposed:
			flash_left = 0.06
		return
	health = maxi(health - maxi(damage, 1), 0)
	flash_left = 0.09
	shake_left = 0.18
	slosh = 1.0
	Fx.impact(get_parent(), global_position + impact_offset + Vector2(randf_range(-20, 20), randf_range(-30, 30)), Fx.GOLD, 1.3)
	Sfx.play("guard_break", -4.0, 1.4 + randf() * 0.1)
	if health <= 0:
		_expose()

# Tanque seco: queda a merced de una ejecución.
func _expose() -> void:
	exposed = true
	Fx.zap(get_parent(), global_position + impact_offset, Color(1.0, 0.4, 0.45), 1.0)
	Fx.text(get_parent(), global_position + impact_offset + Vector2(0, -150), "¡EJECÚTALO!", RUBY.lightened(0.4))
	Sfx.play("enemy_charge", -2.0, 0.7)

func on_execution_started() -> void:
	shake_left = 2.0

# Pruebas y rutas especiales: rompe sin ejecución.
func force_break() -> void:
	if not is_active():
		return
	health = 0
	exposed = true
	execute_break(null)

# La ejecución terminó (extractor_core.complete): explosión en cadena y rubíes.
func execute_break(by: Node) -> void:
	if broken:
		return
	broken = true
	exposed = false
	collision_layer = 0
	set_deferred("monitorable", false)
	var center := global_position + impact_offset
	var parent := get_parent()
	Fx.big_explosion(parent, center, 1.4)
	Fx.ruby_burst(parent, center, RUBY, 140.0)
	Fx.shockwave(parent, center, RUBY.lightened(0.3), 1.8)
	for index in range(4):
		var offset := Vector2(randf_range(-60, 60), randf_range(-120, 20))
		get_tree().create_timer(0.08 + 0.09 * index, false).timeout.connect(func():
			if is_instance_valid(parent):
				Fx.explosion(parent, center + offset, 0.7)
				Fx.ruby_burst(parent, center + offset, RUBY, 50.0))
	Sfx.play("enemy_die", 3.0, 0.6)
	Sfx.play("grenade_blast", 0.0, 0.8)
	var player := (by if by != null else get_tree().get_first_node_in_group(&"player")) as Node2D
	if Upgrades.active:
		Upgrades.add_rubies(ruby_reward)
	if player != null:
		Fx.absorb_orbs(parent, center, player, RUBY.lightened(0.15), 6 + 2 * ruby_reward)
		if player.has_method("_camera_kick"):
			player._camera_kick(0.5, 0.04)
		if player.has_method("_apply_hitstop"):
			player._apply_hitstop(0.09)
	Fx.text(parent, center + Vector2(0, -90), _destroyed_text(), RUBY.lightened(0.35))
	Stats.add("extractors_destroyed")
	destroyed.emit(self)
	queue_redraw()

func _destroyed_text() -> String:
	return "¡EXTRACTOR DESTRUIDO!  +%d RUBÍES" % ruby_reward

func _process(delta: float) -> void:
	clock += delta
	flash_left = maxf(flash_left - delta, 0.0)
	shake_left = maxf(shake_left - delta, 0.0)
	slosh = maxf(slosh - delta * 1.6, 0.0)
	liquid = move_toward(liquid, health_ratio(), delta * 1.8)
	if exposed and is_active():
		spark_left -= delta
		if spark_left <= 0.0:
			spark_left = randf_range(0.18, 0.4)
			if is_visible_in_tree():
				Fx.zap(get_parent(), global_position + impact_offset + Vector2(randf_range(-40, 40), randf_range(-50, 40)), Color(1.0, 0.45, 0.5), 0.35)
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
	# Tanque de vidrio: el líquido rojo ES la vida del extractor.
	var pulse := 0.55 + 0.45 * sin(clock * 5.0)
	var tank := Rect2(base + Vector2(-26, -130), Vector2(52, 80))
	draw_rect(tank.grow(3.0), STEEL_DARK)
	draw_rect(tank, Color(0.08, 0.02, 0.04))
	if liquid > 0.04:
		var level_height := (tank.size.y - 4.0) * liquid
		var surface_y := tank.end.y - 2.0 - level_height
		var wave := PackedVector2Array()
		for step in range(9):
			var px := tank.position.x + 2.0 + (tank.size.x - 4.0) * step / 8.0
			var amplitude := minf(1.5 + 5.0 * slosh, level_height * 0.4)
			wave.append(Vector2(px, surface_y + sin(clock * 7.0 + step * 0.9) * amplitude))
		wave.append(Vector2(tank.end.x - 2.0, tank.end.y - 2.0))
		wave.append(Vector2(tank.position.x + 2.0, tank.end.y - 2.0))
		draw_colored_polygon(wave, RUBY.lerp(Color(1, 0.6, 0.65), 0.3 * pulse))
		# Burbujas.
		for index in range(3):
			var t := fmod(clock * 0.9 + index * 0.37, 1.0)
			var bubble_y := tank.end.y - 6.0 - t * level_height
			if bubble_y > surface_y + 3.0:
				draw_circle(Vector2(tank.position.x + 12.0 + index * 14.0, bubble_y), 2.5, Color(1, 0.7, 0.75, 0.6))
	# Brillo del vidrio.
	draw_rect(Rect2(tank.position + Vector2(5, 4), Vector2(5, tank.size.y - 8)), Color(1, 1, 1, 0.12))
	if exposed:
		# Tanque seco: el núcleo al descubierto late en rojo.
		var core_pulse := 0.5 + 0.5 * sin(clock * 12.0)
		draw_circle(base + impact_offset, 34.0 + 6.0 * core_pulse, Color(RUBY, 0.18 + 0.2 * core_pulse))
		draw_circle(base + impact_offset, 13.0, RUBY.lightened(0.3 * core_pulse))
	else:
		draw_circle(base + Vector2(0, -92), 30, Color(RUBY, 0.1 * pulse * liquid))
	# Pistón y engranaje (se paran con el tanque seco).
	var speed := 0.0 if exposed else 1.0
	var stroke := 14.0 * absf(sin(clock * 4.2 * speed))
	draw_rect(Rect2(base + Vector2(-8, -186 + stroke), Vector2(16, 40)), STEEL_LIGHT * tint)
	draw_rect(Rect2(base + Vector2(-26, -194 + stroke), Vector2(52, 10)), STEEL_DARK)
	var gear_center := base + Vector2(38, -150)
	draw_circle(gear_center, 18, STEEL_DARK)
	for index in range(8):
		var angle := clock * 3.0 * speed + TAU * index / 8.0
		draw_line(gear_center, gear_center + Vector2.from_angle(angle) * 22.0, STEEL_LIGHT * tint, 5.0)
	draw_circle(gear_center, 6, RUBY)
	# Chimenea.
	draw_rect(Rect2(base + Vector2(-46, -210), Vector2(18, 70)), STEEL_DARK)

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
