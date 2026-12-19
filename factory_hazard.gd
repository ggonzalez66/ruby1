extends Area2D

# Piezas de la fábrica para las etapas de speedrun: la movilidad tiene desafío sin llenar la sala de
# enemigos. Solo afectan a Viridy (no a los enemigos).
#   steam   · respiradero de vapor: NO daña. Funciona como un jump pad: al pisar la rejilla (a ras de
#             suelo, caminando, corriendo o al aterrizar) suelta un chorro que lanza a Viridy hacia arriba
#             y le devuelve el salto aéreo. Pasar saltando por encima no lo activa; el dash lo atraviesa
#             sin activarlo (ruta alternativa).
#   laser   · barrera eléctrica entre dos postes que se enciende y se apaga.
#   crusher · prensa que cae de golpe sobre su franja y vuelve a subir. Encima de la cabeza tiene una
#             plataforma atravesable para subirse y dejarse llevar.
#   saw     · sierra que recorre un riel de ida y vuelta. Se puede parrear (rugido) o golpear con el heavy
#             aéreo (Viridy rebota): la sierra se devuelve y sigue en esa dirección hasta el extremo del
#             riel, donde vuelve a girar como siempre.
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
# Prensa: cabeza en óxido rojizo y aviso rojo de la zona que aplasta.
const CRUSHER_BODY := Color(0.55, 0.24, 0.18)
const CRUSH_RED := Color(1.0, 0.22, 0.16)
const SAW_RADIUS := 34.0
const CRUSHER_HEAD := 50.0
const STEAM_BURST := 0.55
const STEAM_COOLDOWN := 0.3
const SAW_DEFLECT_BOOST := 1.45
# Vapor: alto del sensor sobre la rejilla y margen de los pies (origen de Viridy en los pies).
const STEAM_PAD_HEIGHT := 18.0
const STEAM_FEET_MARGIN := 12.0

var clock := 0.0
var shape: CollisionShape2D
var rect: RectangleShape2D
var hit_cooldown := 0.0
# Vapor: tiempo que queda del chorro tras tocarlo.
var burst_left := 0.0
# Sierra: posición en el riel, sentido y si viene devuelta (más rápida hasta el extremo).
var saw_x := 0.0
var saw_dir := 1.0
var saw_deflected := false
var parry_lock := 0.0
# Vapor: cuerpos que entraron en dash y siguen encima; no se lanzan hasta salir de la boca del respiradero.
var dash_passers: Array[Node2D] = []
# Prensa: plataforma de la cabeza.
var top_platform: AnimatableBody2D
var broken_emitters := 0

class FenceEmitter extends Area2D:
	var destroyed := false

	func deflect_by_attack(_attacker: Node, aerial_heavy: bool) -> bool:
		if not aerial_heavy or destroyed:
			return false
		destroyed = true
		set_deferred("monitorable", false)
		get_parent()._break_emitter(position)
		return true

func _break_emitter(at: Vector2) -> void:
	broken_emitters |= 1 if at.x < 0.0 else 2
	Fx.impact(get_parent(), to_global(at), Fx.SILVER, 1.3)
	Fx.zap(get_parent(), to_global(at), ARC, 0.65)
	Sfx.play("guard_break", -2.0, 1.25)
	if broken_emitters == 3:
		shape.set_deferred("disabled", true)
	queue_redraw()

func _build_emitters() -> void:
	for side in [-1.0, 1.0]:
		var lamp := FenceEmitter.new()
		lamp.name = "EmitterLeft" if side < 0.0 else "EmitterRight"
		lamp.position = Vector2(side * size.x * 0.5, -size.y - 12.0)
		lamp.collision_layer = 8
		lamp.collision_mask = 0
		lamp.monitoring = false
		var collision := CollisionShape2D.new()
		var target := CircleShape2D.new()
		target.radius = 20.0
		collision.shape = target
		lamp.add_child(collision)
		add_child(lamp)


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
	if kind == "saw":
		# Capa de los enemigos: los ataques de Viridy la encuentran (deflect_by_attack).
		collision_layer = 8
		monitorable = true
		saw_x = sin(phase * TAU / maxf(period, 0.1)) * travel * 0.5
		saw_dir = 1.0 if cos(phase * TAU / maxf(period, 0.1)) >= 0.0 else -1.0
	elif kind == "crusher":
		_build_top_platform()
	elif kind == "laser":
		_build_emitters()
	_update_shape()

func _build_top_platform() -> void:
	top_platform = AnimatableBody2D.new()
	top_platform.name = "TopPlatform"
	top_platform.collision_layer = 2
	top_platform.collision_mask = 0
	top_platform.sync_to_physics = true
	top_platform.add_to_group(&"one_way_platforms")
	top_platform.add_to_group(&"stomp_platform")
	var solid := CollisionShape2D.new()
	var solid_rect := RectangleShape2D.new()
	solid_rect.size = Vector2(size.x, 14)
	solid.shape = solid_rect
	solid.one_way_collision = true
	solid.position = Vector2(0, 7)
	top_platform.add_child(solid)
	add_child(top_platform)
	top_platform.position = Vector2(0, crusher_head_top())

func cycle() -> float:
	return fposmod(clock, period)

func is_warning() -> bool:
	if kind == "laser" and broken_emitters == 3:
		return false
	if kind == "steam":
		return false
	var t := cycle()
	return t < warn_time

func is_active() -> bool:
	if kind == "laser" and broken_emitters == 3:
		return false
	if kind == "saw":
		return true
	if kind == "steam":
		return burst_left > 0.0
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

func crusher_head_top() -> float:
	return -size.y + (size.y - CRUSHER_HEAD) * crusher_drop()

func saw_offset() -> float:
	return saw_x

func saw_speed() -> float:
	return 2.0 * travel / maxf(period, 0.1) * (SAW_DEFLECT_BOOST if saw_deflected else 1.0)

func saw_center() -> Vector2:
	return global_position + Vector2(saw_x, -SAW_RADIUS)

func _update_shape() -> void:
	match kind:
		"saw":
			rect.size = Vector2(SAW_RADIUS * 1.6, SAW_RADIUS * 1.6)
			shape.position = Vector2(saw_offset(), -SAW_RADIUS)
			shape.disabled = false
		"crusher":
			# Solo el canto inferior aplasta: encima de la cabeza se puede ir de pasajero.
			var head_top := crusher_head_top()
			rect.size = Vector2(size.x - 10.0, 30.0)
			shape.position = Vector2(0, head_top + CRUSHER_HEAD - 15.0)
			shape.disabled = crusher_drop() < 0.6
		"steam":
			# Zona que se pisa: solo la rejilla, a ras de suelo (jump pad).
			rect.size = Vector2(size.x * 0.8, STEAM_PAD_HEIGHT)
			shape.position = Vector2(0, -STEAM_PAD_HEIGHT * 0.5)
			shape.disabled = false
		_:
			rect.size = Vector2(size.x, size.y)
			shape.position = Vector2(0, -size.y * 0.5)
			shape.disabled = not is_active()

func _physics_process(delta: float) -> void:
	clock += delta
	hit_cooldown = maxf(hit_cooldown - delta, 0.0)
	burst_left = maxf(burst_left - delta, 0.0)
	parry_lock = maxf(parry_lock - delta, 0.0)
	if kind == "saw":
		_move_saw(delta)
		_check_saw_parry()
	elif kind == "crusher" and is_instance_valid(top_platform):
		top_platform.position = Vector2(0, crusher_head_top())
	_update_shape()
	if kind == "steam":
		_update_dash_passers()
	if shape.disabled or hit_cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		if not body.is_in_group(&"player") or body.get("dead"):
			continue
		if kind == "steam":
			if dash_passers.has(body):
				continue
			if not _feet_on_pad(body):
				continue
			if body.get("dash_timer") != null and body.dash_timer > 0.0:
				# Entró en dash: lo atraviesa entero aunque el dash termine encima.
				dash_passers.append(body)
				continue
			if _launch(body):
				return
			continue
		if not body.has_method("take_damage"):
			continue
		hit_cooldown = 0.5
		var from := Vector2(global_position.x + shape.position.x, global_position.y + shape.position.y + 40.0)
		if kind == "crusher":
			from = Vector2(body.global_position.x, body.global_position.y - 80.0)
		body.take_damage(damage, from)

# Los pies tienen que estar sobre la rejilla y no subiendo: saltar por encima no lo activa.
func _feet_on_pad(body: Node2D) -> bool:
	if body.global_position.y < global_position.y - STEAM_FEET_MARGIN:
		return false
	var v = body.get("velocity")
	return v == null or v.y >= -20.0

func _update_dash_passers() -> void:
	if dash_passers.is_empty():
		return
	var inside := get_overlapping_bodies()
	dash_passers = dash_passers.filter(func(b): return is_instance_valid(b) and inside.has(b))

func _launch(body: Node2D) -> bool:
	# Viridy decide si el chorro la lanza (el dash lo atraviesa); el resto de cuerpos solo sube.
	if body.has_method("vent_launch"):
		if not body.vent_launch(launch_speed):
			return false
	else:
		body.velocity.y = -launch_speed
	hit_cooldown = STEAM_COOLDOWN
	burst_left = STEAM_BURST
	Sfx.play("boss_dash", -6.0, 1.6)
	Fx.dust(get_parent(), global_position + Vector2(0, -20), Vector2.UP, 6, 1.2)
	return true

func _move_saw(delta: float) -> void:
	var half := travel * 0.5
	saw_x += saw_dir * saw_speed() * delta
	if saw_x >= half and saw_dir > 0.0:
		saw_x = half
		saw_dir = -1.0
		saw_deflected = false
	elif saw_x <= -half and saw_dir < 0.0:
		saw_x = -half
		saw_dir = 1.0
		saw_deflected = false

# Devuelve la sierra hacia el lado contrario a Viridy. true si cambió de sentido.
func deflect_from(point: Vector2) -> bool:
	var away := 1.0 if saw_center().x >= point.x else -1.0
	var half := travel * 0.5
	if (away > 0.0 and saw_x >= half - 1.0) or (away < 0.0 and saw_x <= -half + 1.0):
		away = -away
	saw_dir = away
	saw_deflected = true
	hit_cooldown = 0.45
	parry_lock = 0.3
	Fx.impact(get_parent(), saw_center(), Fx.GOLD, 1.6)
	Fx.zap(get_parent(), saw_center(), Color(1.0, 0.85, 0.4), 0.6)
	Sfx.play("block", 0.0, 1.3)
	return true

func _check_saw_parry() -> void:
	if parry_lock > 0.0:
		return
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null or not player.has_method("is_roar_aura_active") or not player.is_roar_aura_active():
		return
	if saw_center().distance_to(player.get_roar_center()) > player.roar_radius + SAW_RADIUS:
		return
	deflect_from(player.global_position)
	if player.has_method("on_projectile_reflected"):
		player.on_projectile_reflected(false)
	Fx.text(get_parent(), saw_center() + Vector2(0, -50), "¡DEVUELTA!", Color(1.0, 0.9, 0.5))

# Golpes de Viridy (movimiento.gd _hit_area): solo el heavy aéreo la devuelve (y ella rebota).
func deflect_by_attack(attacker: Node2D, aerial_heavy: bool) -> bool:
	if kind != "saw" or not aerial_heavy:
		return false
	return deflect_from(attacker.global_position)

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
	# Rejilla con flechas hacia arriba: se lee como impulsor, no como peligro.
	for index in range(3):
		var x := (index - 1) * half * 0.4
		draw_colored_polygon(PackedVector2Array([Vector2(x - 7, -26), Vector2(x, -36), Vector2(x + 7, -26)]), Color(ARC, 0.55 + 0.3 * sin(clock * 5.0 + index)))
	if burst_left > 0.0:
		var reach := size.y
		var strength := burst_left / STEAM_BURST
		for index in range(12):
			var t := fmod(clock * 3.0 + index * 0.083, 1.0)
			draw_circle(Vector2(sin(index * 1.7 + clock * 9.0) * half * 0.35, -22 - t * reach), 14 + 22 * t, Color(STEAM, 0.7 * strength * (1.0 - t)))
		draw_rect(Rect2(-half * 0.3, -reach, size.x * 0.3, reach - 22), Color(STEAM, 0.35 * strength))
	else:
		# En reposo: un hilo de vapor.
		for index in range(3):
			var t := fmod(clock * 0.8 + index / 3.0, 1.0)
			draw_circle(Vector2(sin(clock * 2.0 + index) * 6.0, -30 - t * 60.0), 5 + 8 * t, Color(STEAM, 0.3 * (1.0 - t)))

func _draw_laser() -> void:
	var half := size.x * 0.5
	for x in [-half, half]:
		draw_rect(Rect2(x - 8, -size.y - 12, 16, size.y + 12), STEEL_DARK)
		var broken := (broken_emitters & (1 if x < 0.0 else 2)) != 0
		draw_circle(Vector2(x, -size.y - 12), 9, STEEL_DARK if broken else ARC)
		if not broken:
			draw_arc(Vector2(x, -size.y - 12), 13, 0.0, TAU, 16, Color(ARC, 0.52), 2.0, true)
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
	var top := -size.y
	var head_top := crusher_head_top()
	var head_bottom := head_top + CRUSHER_HEAD
	# Zona de aplastamiento (debajo de la cabeza hasta el suelo): siempre se ve tenue y, al avisar, late en
	# rojo con flechas hacia abajo, como el aviso de las vallas eléctricas.
	var zone_height := -head_bottom
	if zone_height > 2.0:
		var pulse := 0.5 + 0.5 * sin(clock * 22.0)
		var fill := 0.07 + (0.2 * pulse if is_warning() else 0.0)
		draw_rect(Rect2(-half, head_bottom, size.x, zone_height), Color(CRUSH_RED, fill))
		var edge := Color(CRUSH_RED, 0.35 + (0.5 * pulse if is_warning() else 0.0))
		draw_dashed_line(Vector2(-half, head_bottom), Vector2(-half, 0), edge, 2.0, 10.0)
		draw_dashed_line(Vector2(half, head_bottom), Vector2(half, 0), edge, 2.0, 10.0)
		if is_warning():
			for i in range(3):
				var ay := head_bottom + zone_height * (0.25 + 0.25 * i) + fposmod(clock * 160.0, zone_height * 0.25)
				if ay < -8.0:
					draw_colored_polygon(PackedVector2Array([Vector2(-12, ay - 10), Vector2(12, ay - 10), Vector2(0, ay + 4)]), Color(CRUSH_RED, 0.8))
	# Franja rayada en el suelo: el borde exacto de lo que aplasta.
	var stripe_x := -half
	var stripe := 0
	while stripe_x < half:
		draw_rect(Rect2(stripe_x, -6, minf(14.0, half - stripe_x), 6), (CRUSH_RED if is_warning() and int(clock * 14.0) % 2 == 0 else HAZARD_YELLOW) if stripe % 2 == 0 else STEEL_DARK)
		stripe_x += 14.0
		stripe += 1
	# Riel y vástago.
	draw_rect(Rect2(-12, top - 30, 24, head_top - top + 30), STEEL_DARK)
	# Cabeza en óxido rojizo: se distingue del metal del escenario.
	draw_rect(Rect2(-half, head_top, size.x, CRUSHER_HEAD), CRUSHER_BODY)
	# Plataforma de la cabeza (se puede pisar).
	draw_rect(Rect2(-half, head_top, size.x, 6), Color(0.55, 0.58, 0.63))
	draw_rect(Rect2(-half, head_top + 6, size.x, 3), STEEL_DARK)
	var x := -half
	var index := 0
	while x < half:
		draw_rect(Rect2(x, head_top + CRUSHER_HEAD - 10, minf(12.0, half - x), 10), HAZARD_YELLOW if index % 2 == 0 else STEEL_DARK)
		x += 12.0
		index += 1
	if is_warning():
		draw_rect(Rect2(-half, head_bottom - 4, size.x, 4), Color(CRUSH_RED, 0.9))

func _draw_saw() -> void:
	var half := travel * 0.5
	draw_rect(Rect2(-half - SAW_RADIUS, -10, travel + SAW_RADIUS * 2.0, 10), STEEL_DARK)
	# Topes del riel: ahí la sierra da la vuelta.
	for end in [-half - SAW_RADIUS, half + SAW_RADIUS]:
		draw_rect(Rect2(end - 5, -22, 10, 22), HAZARD_YELLOW)
	var center := Vector2(saw_offset(), -SAW_RADIUS)
	var teeth := PackedVector2Array()
	var spin := clock * 14.0 * saw_dir
	for index in range(24):
		var radius := SAW_RADIUS if index % 2 == 0 else SAW_RADIUS * 0.78
		teeth.append(center + Vector2.from_angle(spin + TAU * index / 24.0) * radius)
	draw_colored_polygon(teeth, Color(1.0, 0.86, 0.5) if saw_deflected else Color(0.78, 0.8, 0.84))
	draw_circle(center, SAW_RADIUS * 0.45, STEEL)
	draw_circle(center, 6, HAZARD_YELLOW)
	if saw_deflected:
		draw_line(center - Vector2(saw_dir * (SAW_RADIUS + 6), 0), center - Vector2(saw_dir * (SAW_RADIUS + 40), 0), Color(1.0, 0.86, 0.5, 0.6), 4.0)
