extends Area2D

# Peligros de la fábrica para las etapas de speedrun: la movilidad tiene desafío sin llenar la sala de
# enemigos. Cada uno avisa antes de activarse y daña a Viridy (no a los enemigos).
#   steam   · chorro de vapor vertical periódico: daña y lanza hacia arriba (sirve de impulso si se calcula).
#   laser   · barrera eléctrica entre dos postes que se enciende y se apaga.
#   crusher · prensa que cae de golpe sobre su franja y vuelve a subir.
#   saw     · sierra que recorre un riel de ida y vuelta.
# "size" es el área afectada (origen abajo al centro, como el resto de piezas del nivel).

@export_enum("steam", "laser", "crusher", "saw") var kind := "steam"
@export var size := Vector2(80, 260)
@export var period := 2.6
@export var phase := 0.0
@export var active_time := 0.9
@export var warn_time := 0.55
@export var damage := 14
# Sierra: recorrido horizontal total del riel.
@export var travel := 400.0
# Vapor: velocidad con la que lanza hacia arriba.
@export var launch_speed := 980.0

const STEEL := Color(0.3, 0.32, 0.36)
const STEEL_DARK := Color(0.12, 0.13, 0.16)
const WARN := Color(1.0, 0.72, 0.2)
const STEAM := Color(0.92, 0.95, 1.0)
const ARC := Color(0.55, 0.9, 1.0)
const HAZARD_YELLOW := Color(0.95, 0.72, 0.12)
const SAW_RADIUS := 34.0

var clock := 0.0
var shape: CollisionShape2D
var rect: RectangleShape2D
var hit_cooldown := 0.0

func _ready() -> void:
	add_to_group(&"factory_hazards")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	z_index = 3
	clock = phase
	shape = CollisionShape2D.new()
	rect = RectangleShape2D.new()
	shape.shape = rect
	add_child(shape)
	_update_shape()

func cycle() -> float:
	return fposmod(clock, period)

func is_warning() -> bool:
	var t := cycle()
	return t < warn_time

func is_active() -> bool:
	if kind == "saw":
		return true
	var t := cycle()
	return t >= warn_time and t < warn_time + active_time

# Altura actual de la prensa: 0 arriba (recogida), 1 abajo (aplastando).
func crusher_drop() -> float:
	var t := cycle() - warn_time
	if t < 0.0:
		return 0.0
	if t < 0.12:
		return t / 0.12
	if t < active_time:
		return 1.0
	return clampf(1.0 - (t - active_time) / maxf(period - warn_time - active_time, 0.1), 0.0, 1.0)

func saw_offset() -> float:
	return sin(clock * TAU / maxf(period, 0.1)) * travel * 0.5

func _update_shape() -> void:
	match kind:
		"saw":
			rect.size = Vector2(SAW_RADIUS * 1.6, SAW_RADIUS * 1.6)
			shape.position = Vector2(saw_offset(), -SAW_RADIUS)
			shape.disabled = false
		"crusher":
			var head := 50.0
			var bottom := -size.y + (size.y - head) * crusher_drop() + head
			rect.size = Vector2(size.x - 10.0, head)
			shape.position = Vector2(0, bottom - head * 0.5)
			shape.disabled = crusher_drop() < 0.6
		_:
			rect.size = Vector2(size.x * (0.6 if kind == "steam" else 1.0), size.y)
			shape.position = Vector2(0, -size.y * 0.5)
			shape.disabled = not is_active()

func _physics_process(delta: float) -> void:
	clock += delta
	hit_cooldown = maxf(hit_cooldown - delta, 0.0)
	_update_shape()
	if shape.disabled or hit_cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player") and body.has_method("take_damage") and not body.get("dead"):
			hit_cooldown = 0.5
			var from := Vector2(global_position.x + shape.position.x, global_position.y + shape.position.y + 40.0)
			if kind == "crusher":
				from = Vector2(body.global_position.x, body.global_position.y - 80.0)
			body.take_damage(damage, from)
			if kind == "steam" and body.get("velocity") != null:
				body.velocity.y = -launch_speed

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	match kind:
		"steam":
			_draw_steam()
		"laser":
			_draw_laser()
		"crusher":
			_draw_crusher()
		"saw":
			_draw_saw()

func _draw_steam() -> void:
	var half := size.x * 0.5
	draw_rect(Rect2(-half, -14, size.x, 14), STEEL_DARK)
	draw_rect(Rect2(-half * 0.6, -22, size.x * 0.6, 10), STEEL)
	if is_warning():
		var shake := sin(clock * 60.0) * 2.0
		for index in range(3):
			draw_circle(Vector2(shake + (index - 1) * 12, -30 - index * 6), 6 + index * 2, Color(STEAM, 0.35))
		draw_circle(Vector2(0, -18), 6, WARN)
	elif is_active():
		var reach := size.y
		for index in range(10):
			var t := fmod(clock * 3.0 + index * 0.1, 1.0)
			draw_circle(Vector2(sin(index * 1.7 + clock * 9.0) * half * 0.35, -22 - t * reach), 14 + 22 * t, Color(STEAM, 0.65 * (1.0 - t)))
		draw_rect(Rect2(-half * 0.3, -reach, size.x * 0.3, reach - 22), Color(STEAM, 0.35))

func _draw_laser() -> void:
	var half := size.x * 0.5
	for x in [-half, half]:
		draw_rect(Rect2(x - 8, -size.y - 12, 16, size.y + 12), STEEL_DARK)
		draw_circle(Vector2(x, -size.y - 12), 9, ARC if is_active() else (WARN if is_warning() else STEEL))
	if is_active():
		for line in range(4):
			var y := -size.y * (0.15 + 0.23 * line)
			var points := PackedVector2Array()
			for step in range(13):
				var x := -half + size.x * step / 12.0
				points.append(Vector2(x, y + randf_range(-6.0, 6.0)))
			draw_polyline(points, ARC, 3.0)
			draw_polyline(points, Color(1, 1, 1, 0.8), 1.0)
		draw_rect(Rect2(-half, -size.y, size.x, size.y), Color(ARC, 0.08))
	elif is_warning() and int(clock * 12.0) % 2 == 0:
		draw_dashed_line(Vector2(-half, -size.y * 0.5), Vector2(half, -size.y * 0.5), Color(WARN, 0.7), 2.0, 10.0)

func _draw_crusher() -> void:
	var half := size.x * 0.5
	var head := 50.0
	var drop := crusher_drop()
	var top := -size.y
	var head_top := top + (size.y - head) * drop
	# Riel y vástago.
	draw_rect(Rect2(-12, top - 30, 24, head_top - top + 30), STEEL_DARK)
	draw_rect(Rect2(-half, head_top, size.x, head), STEEL)
	var x := -half
	var index := 0
	while x < half:
		draw_rect(Rect2(x, head_top + head - 10, minf(12.0, half - x), 10), HAZARD_YELLOW if index % 2 == 0 else STEEL_DARK)
		x += 12.0
		index += 1
	# Sombra de aviso en el suelo.
	var alpha := 0.15 + (0.45 if is_warning() and int(clock * 14.0) % 2 == 0 else 0.0)
	draw_rect(Rect2(-half, -6, size.x, 6), Color(WARN, alpha))

func _draw_saw() -> void:
	var half := travel * 0.5
	draw_rect(Rect2(-half - SAW_RADIUS, -10, travel + SAW_RADIUS * 2.0, 10), STEEL_DARK)
	var center := Vector2(saw_offset(), -SAW_RADIUS)
	var teeth := PackedVector2Array()
	for index in range(24):
		var radius := SAW_RADIUS if index % 2 == 0 else SAW_RADIUS * 0.78
		teeth.append(center + Vector2.from_angle(clock * 14.0 + TAU * index / 24.0) * radius)
	draw_colored_polygon(teeth, Color(0.78, 0.8, 0.84))
	draw_circle(center, SAW_RADIUS * 0.45, STEEL)
	draw_circle(center, 6, HAZARD_YELLOW)
