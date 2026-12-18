extends CanvasLayer

# Indicador de objetivo: cuando la salida se abre (o la azotea, tras el guardián) marca hacia dónde ir.
# Fuera de pantalla es una flecha en el borde que apunta al objetivo, con la distancia; dentro de pantalla
# es una flecha que rebota encima. run_encounter.gd lo crea con point_at(target, texto).

const COLOR := Color(0.45, 1.0, 0.55)
const INK := Color(0.02, 0.05, 0.03)
const MARGIN := 46.0

var target: Node2D
var caption := "SALIDA"
var marker_shift := Vector2(0, -260)
var clock := 0.0
var canvas: Control

func _ready() -> void:
	layer = 6
	add_to_group(&"objective_pointer")
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.draw.connect(_draw_pointer)
	add_child(canvas)

func point_at(node: Node2D, text: String, marker_offset := Vector2(0, -260)) -> void:
	target = node
	caption = text
	marker_shift = marker_offset
	visible = true

func clear() -> void:
	target = null
	visible = false

func _process(delta: float) -> void:
	clock += delta
	if is_instance_valid(canvas):
		canvas.queue_redraw()

func target_screen_position() -> Vector2:
	return get_viewport().get_canvas_transform() * (target.global_position + marker_shift)

func is_target_on_screen() -> bool:
	var rect := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(-MARGIN)
	return rect.has_point(target_screen_position())

func _draw_pointer() -> void:
	if not is_instance_valid(target):
		return
	var screen_size := get_viewport().get_visible_rect().size
	var point := target_screen_position()
	var font := ThemeDB.fallback_font
	var pulse := 0.75 + 0.25 * sin(clock * 6.0)
	if is_target_on_screen():
		var bob := sin(clock * 5.0) * 8.0
		var tip := point + Vector2(0, bob)
		var arrow := PackedVector2Array([tip, tip + Vector2(-22, -30), tip + Vector2(-9, -30), tip + Vector2(-9, -56), tip + Vector2(9, -56), tip + Vector2(9, -30), tip + Vector2(22, -30)])
		canvas.draw_colored_polygon(arrow, Color(COLOR, pulse))
		canvas.draw_polyline(arrow + PackedVector2Array([arrow[0]]), INK, 3.0)
		return
	# Flecha en el borde de la pantalla apuntando al objetivo.
	var center := screen_size * 0.5
	var direction := (point - center).normalized()
	var half := center - Vector2(MARGIN, MARGIN)
	var scale_x := half.x / maxf(absf(direction.x), 0.0001)
	var scale_y := half.y / maxf(absf(direction.y), 0.0001)
	var edge := center + direction * minf(scale_x, scale_y)
	var side := direction.orthogonal()
	var tip := edge + direction * 18.0
	var arrow := PackedVector2Array([tip, edge - direction * 14.0 + side * 18.0, edge - direction * 6.0, edge - direction * 14.0 - side * 18.0])
	canvas.draw_colored_polygon(arrow, Color(COLOR, pulse))
	canvas.draw_polyline(arrow + PackedVector2Array([arrow[0]]), INK, 3.0)
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var text := caption
	if player != null:
		text += "  %d m" % int(player.global_position.distance_to(target.global_position) / 64.0)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var label_at := (edge - direction * 44.0 - Vector2(width * 0.5, -6.0)).clamp(Vector2(8, 22), screen_size - Vector2(width + 8.0, 8.0))
	canvas.draw_string_outline(font, label_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, INK)
	canvas.draw_string(font, label_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR.lightened(0.3))
