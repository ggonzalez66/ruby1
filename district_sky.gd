class_name DistrictSky
extends Node2D

# Siluetas en una capa entre la selva (-100) y las plataformas. No altera colisiones.
const SKY := [Color.TRANSPARENT, Color("25482a"), Color("08335b"), Color("522635"), Color("231830"), Color("190f29")]
const HORIZON := [Color.TRANSPARENT, Color("a5d982"), Color("53bbc1"), Color("ed934f"), Color("c65a48"), Color("d53658")]
var row: int
var accent: Color

static func install(scene: Node) -> void:
	if not RunState.active or RunState.zone(RunState.current.y) not in range(1, 6) or scene.has_node("DistrictSky"):
		return
	var layer := CanvasLayer.new()
	layer.layer = -50
	layer.name = "DistrictSky"
	scene.add_child(layer)
	layer.add_child(new())

func _ready() -> void:
	row = RunState.zone(RunState.current.y)
	accent = RunState.DISTRICT_COLORS[row]
	get_viewport().size_changed.connect(queue_redraw)
	var dust := CPUParticles2D.new()
	dust.amount = 54
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(1100, 680)
	dust.position = Vector2(660, 350)
	dust.direction = Vector2(0.6, 1 if row in [1, 3] else -1)
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 12
	dust.initial_velocity_max = 46
	dust.scale_amount_min = 1.5
	dust.scale_amount_max = 4
	dust.color = Color(accent, 0.65)
	add_child(dust)

func _draw() -> void:
	var size := get_viewport_rect().size
	var opacity := [0.0, 0.12, 0.53, 0.72, 1.0, 1.0]
	var top := Color(SKY[row], opacity[row])
	var low := Color(HORIZON[row], opacity[row])
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([top, top, low, low]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 371 * row + RunState.current.x
	if row == 1:
		return
	if row == 2:
		for i in range(12):
			var y := size.y * (0.48 + i * 0.045)
			draw_rect(Rect2(0, y, size.x, 10), Color(accent, 0.07))
		for i in range(90):
			var p := Vector2(rng.randf() * size.x, size.y * rng.randf_range(0.48, 0.98))
			draw_line(p, p + Vector2(rng.randf_range(12, 100), 0), Color(accent, 0.24), 2)
		return
	var sun := size * Vector2(0.72, 0.28)
	for i in range(5, 0, -1):
		draw_circle(sun, 46 + i * 13, Color(accent, 0.05))
	draw_circle(sun, 46, Color("ffbd84", 0.72))
	if row == 3:
		for i in range(20):
			var p := Vector2(rng.randf() * size.x, size.y * rng.randf_range(0.28, 0.72))
			var ink := Color("251c29", 0.65)
			draw_rect(Rect2(p, Vector2(14, size.y)), ink)
			draw_line(p + Vector2(7, 96), p + Vector2(rng.randf_range(-64, 64), 35), ink, 8)
		return
	# La Corona encierra el sol; la Torre se ve entre las fundiciones.
	draw_arc(sun, 60, 0, TAU, 64, Color("251529"), 7, true)
	for side in [-1, 1]:
		var x: float = sun.x + side * 54
		draw_rect(Rect2(x - 7, sun.y - 45, 14, size.y), Color("241428"))
		draw_line(Vector2(x, sun.y), sun + Vector2(0, 140), Color("241428"), 13)
	for tier in range(2):
		var x := -20.0
		while x < size.x:
			var w := rng.randf_range(42, 98)
			var y := size.y * rng.randf_range(0.34, 0.64) + tier * 112
			var ink := Color("482539") if tier == 0 else Color("20172a")
			draw_rect(Rect2(x, y, w, size.y), ink)
			draw_rect(Rect2(x + 7, y - 18, w * 0.4, 18), ink)
			draw_rect(Rect2(x + 12, y - 42, 3, 24), ink)
			draw_circle(Vector2(x + 13, y - 42), 2, accent)
			for floor_index in range(8):
				if rng.randf() < 0.6:
					draw_rect(Rect2(x + 6, y + 9 + floor_index * 16, w * 0.48, 3), Color(accent, 0.48))
			x += w + 4
