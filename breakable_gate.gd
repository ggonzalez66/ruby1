extends Area2D

# Compuerta rompible de un golpe: tapa la entrada de cada recinto donde puede haber un extractor (y la
# entrada a cada fábrica). Cualquier ataque la revienta, y también tocarla a cualquier velocidad: los
# paneles de chapa salen volando y Viridy sigue de largo sin perder impulso. Bloquea el paso con un
# StaticBody2D propio (capa 2); la zona de contacto es bastante más ancha que el cuerpo, así que Viridy la
# revienta antes de chocar.
# locked = true: la escotilla de la azotea de la arena (no cede hasta que el director la abre).

signal broken_open

@export var size := Vector2(40, 200)
# Sin uso: antes hacía falta embestirla rápido. Se conserva por compatibilidad con escenas antiguas.
@export var ram_speed := 0.0
@export var locked := false
const TOUCH_MARGIN := 70.0

const PLATE := Color(0.46, 0.48, 0.52)
const PLATE_DARK := Color(0.24, 0.25, 0.28)
const RIVET := Color(0.68, 0.7, 0.74)
const HAZARD_YELLOW := Color(0.95, 0.72, 0.12)
const HAZARD_DARK := Color(0.1, 0.09, 0.08)
const GRAVITY := 1500.0

var broken := false
var impact_offset := Vector2.ZERO
var blocker: StaticBody2D
var debris: Array = []
var clock := 0.0

func _ready() -> void:
	add_to_group(&"breakable_gates")
	collision_layer = 8
	collision_mask = 1
	monitoring = true
	monitorable = true
	z_index = 2
	impact_offset = Vector2(0, -size.y * 0.5)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(size.x + TOUCH_MARGIN * 2.0, size.y + TOUCH_MARGIN)
	shape.shape = rect
	shape.position = Vector2(0, -size.y * 0.5)
	add_child(shape)
	blocker = StaticBody2D.new()
	blocker.collision_layer = 2
	blocker.collision_mask = 0
	var solid := CollisionShape2D.new()
	var solid_rect := RectangleShape2D.new()
	solid_rect.size = size
	solid.shape = solid_rect
	solid.position = Vector2(0, -size.y * 0.5)
	blocker.add_child(solid)
	add_child(blocker)

func take_hit(source_position: Vector2, direction: int = 1, _damage: int = 1, _play_sound: bool = true) -> void:
	if broken:
		return
	if locked:
		Sfx.play("block", -4.0, 0.7)
		Fx.impact(get_parent(), global_position + impact_offset, Fx.SILVER, 0.8)
		return
	var side := direction if direction != 0 else (1 if global_position.x >= source_position.x else -1)
	smash(side)

var _player_speed := Vector2.ZERO

func _physics_process(_delta: float) -> void:
	if broken or locked:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player") and not body.get("dead"):
			var toward := signf(global_position.x - body.global_position.x)
			var side := int(signf(body.velocity.x)) if absf(body.velocity.x) > 1.0 else int(toward)
			smash(side if side != 0 else 1)
			# Sigue de largo: si el choque llegó a frenarlo este frame, recupera el impulso que traía.
			if absf(body.velocity.x) < absf(_player_speed.x):
				body.velocity.x = _player_speed.x
			return
	var player := get_tree().get_first_node_in_group(&"player")
	if player != null and player.get("velocity") != null:
		_player_speed = player.velocity

func unlock(open_now := true) -> void:
	locked = false
	if open_now:
		smash(1)

func smash(direction: int) -> void:
	if broken:
		return
	broken = true
	if is_instance_valid(blocker):
		blocker.process_mode = Node.PROCESS_MODE_DISABLED
		blocker.queue_free()
	blocker = null
	set_deferred("monitorable", false)
	set_deferred("monitoring", false)
	collision_layer = 0
	var parent := get_parent()
	var center := global_position + impact_offset
	Fx.impact(parent, center, Fx.GOLD, 2.4)
	Fx.explosion(parent, center, 0.9)
	Fx.dust(parent, global_position, Vector2(direction, -0.4), 8, 1.4)
	Sfx.play("guard_break", 2.0, 0.75)
	Sfx.play("hit_heavy", 0.0, 0.6)
	var player := get_tree().get_first_node_in_group(&"player")
	if player != null and player.has_method("_camera_kick"):
		player._camera_kick(0.32, 0.03)
	# Los paneles salen volando hacia donde iba el golpe, girando.
	var pieces := 7
	for index in range(pieces):
		var piece_height := size.y / pieces
		debris.append({
			"position": Vector2(randf_range(-size.x * 0.3, size.x * 0.3), -piece_height * (index + 0.5)),
			"velocity": Vector2(direction * randf_range(380, 820), randf_range(-620, -180)),
			"rotation": 0.0,
			"spin": randf_range(-14.0, 14.0),
			"size": Vector2(size.x * randf_range(0.7, 1.15), piece_height * randf_range(0.8, 1.1)),
			"stripe": index % 2 == 0,
		})
	broken_open.emit()

func _process(delta: float) -> void:
	clock += delta
	if broken:
		for piece in debris:
			piece.velocity.y += GRAVITY * delta
			piece.position += piece.velocity * delta
			piece.rotation += piece.spin * delta
		if clock > 30.0 or debris.all(func(piece): return piece.position.y > 900.0):
			debris.clear()
			set_process(false)
	queue_redraw()

func _draw() -> void:
	if broken:
		# Marco vacío y la chapa volando.
		draw_rect(Rect2(-size.x * 0.5 - 6, -size.y - 10, size.x + 12, 10), PLATE_DARK)
		for piece in debris:
			draw_set_transform(piece.position, piece.rotation)
			var half: Vector2 = piece.size * 0.5
			draw_rect(Rect2(-half, piece.size), PLATE if not piece.stripe else HAZARD_YELLOW)
			draw_rect(Rect2(-half, Vector2(piece.size.x, 3)), PLATE_DARK)
		draw_set_transform(Vector2.ZERO, 0.0)
		return
	var half := size.x * 0.5
	draw_rect(Rect2(-half - 6, -size.y - 10, size.x + 12, size.y + 10), PLATE_DARK)
	draw_rect(Rect2(-half, -size.y, size.x, size.y), PLATE)
	var y := -size.y + 18.0
	while y < -8.0:
		draw_line(Vector2(-half, y), Vector2(half, y), PLATE_DARK, 2.0)
		draw_circle(Vector2(-half + 6, y - 6), 2.0, RIVET)
		draw_circle(Vector2(half - 6, y - 6), 2.0, RIVET)
		y += 26.0
	# Franjas de peligro y una grieta que invita a romperla.
	var stripe_y := -size.y * 0.55
	var x := -half
	var index := 0
	while x < half:
		draw_rect(Rect2(x, stripe_y, minf(8.0, half - x), 16), HAZARD_YELLOW if index % 2 == 0 else HAZARD_DARK)
		x += 8.0
		index += 1
	var glow := 0.5 + 0.5 * sin(clock * 4.0)
	draw_polyline(PackedVector2Array([Vector2(-4, -size.y * 0.85), Vector2(5, -size.y * 0.7), Vector2(-3, -size.y * 0.55), Vector2(6, -size.y * 0.3)]), Color(1.0, 0.8, 0.4, 0.45 + 0.35 * glow), 2.0)
