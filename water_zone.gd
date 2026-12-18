@tool
extends Node2D

# Agua (estilo Metroid): dentro, Viridy se mueve lenta y pesada (movimiento.gd la consulta con
# WaterZone.at), pero sus ataques no cambian. Se dibuja delante de los personajes, translúcida, con la
# superficie ondulando; "size" mide desde la superficie (y = 0) hacia abajo.

@export var size := Vector2(400, 120):
	set(value):
		size = value
		queue_redraw()
@export var tint := Color(0.16, 0.5, 0.62, 0.46)
@export var draw_body := true
# Cada orilla puede estrecharse hacia el fondo. Cero conserva las piscinas rectangulares.
@export var bank_inset := 0.0:
	set(value):
		bank_inset = maxf(value, 0.0)
		queue_redraw()

var clock := 0.0

func _ready() -> void:
	add_to_group(&"water_zones")
	z_index = 7

func contains(point: Vector2) -> bool:
	var local := to_local(point)
	return local.y >= 0.0 and local.y <= size.y and absf(local.x) <= _half_width(local.y)

func _half_width(depth: float) -> float:
	return maxf(0.0, size.x * 0.5 - bank_inset * depth / maxf(size.y, 0.001))

func _band(top: float, color: Color) -> void:
	var a := _half_width(top)
	var b := _half_width(size.y)
	draw_colored_polygon(PackedVector2Array([Vector2(-a, top), Vector2(a, top),
		Vector2(b, size.y), Vector2(-b, size.y)]), color)

func surface_y() -> float:
	return global_position.y

# La zona de agua que contiene ese punto (o null).
static func at(tree: SceneTree, point: Vector2) -> Node2D:
	for zone in tree.get_nodes_in_group(&"water_zones"):
		if zone.contains(point):
			return zone
	return null

func _process(delta: float) -> void:
	if not draw_body:
		return
	clock += delta
	queue_redraw()

func _draw() -> void:
	if not draw_body:
		return
	var half := size.x * 0.5
	_band(0.0, tint)
	# Más oscura al fondo.
	_band(size.y * 0.55, Color(0.02, 0.12, 0.2, 0.25))
	# Superficie que ondula, con brillos.
	var points := PackedVector2Array()
	var x := -half
	while x <= half:
		points.append(Vector2(x, 2.0 * sin(x * 0.045 + clock * 2.4) + 1.0))
		x += 8.0
	points.append(Vector2(half, 2.0 * sin(half * 0.045 + clock * 2.4) + 1.0))
	draw_polyline(points, Color(0.7, 0.95, 1.0, 0.85), 2.0)
	var glint := -half + fposmod(clock * 40.0, size.x)
	draw_line(Vector2(glint, 4), Vector2(minf(glint + 24.0, half), 4), Color(1, 1, 1, 0.35), 1.0)
