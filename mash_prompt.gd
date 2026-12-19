extends Node2D

# Aviso del machacado: el botón asignado (tecla o botón del mando, según el último dispositivo usado)
# hundiéndose una y otra vez sobre un "¡POW!" de cómic, con la barra de tiempo y las pulsaciones.
# movimiento.gd actualiza hits / limit / progress, llama pulse() en cada pulsación válida y dismiss() al cerrar.

const JOY_COLORS := {"A": Color(0.36, 0.78, 0.3), "B": Color(0.9, 0.26, 0.22), "X": Color(0.25, 0.5, 0.95), "Y": Color(0.98, 0.78, 0.18)}
const POW_OUTER := Color(1.0, 0.86, 0.18)
const POW_INNER := Color(1.0, 0.42, 0.12)
const INK := Color(0.08, 0.04, 0.06)

var action := "heavy_attack"
var hits := 0
var limit := 8
var progress := 0.0
var seconds_left := -1.0
var clock := 0.0
var pulse_left := 0.0
var leaving := false

func _ready() -> void:
	z_as_relative = false
	z_index = 40
	scale = Vector2.ONE * 0.2
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if InputHints.has_signal("device_changed"):
		InputHints.device_changed.connect(queue_redraw)

func pulse() -> void:
	pulse_left = 0.12
	queue_redraw()

func dismiss() -> void:
	if leaving:
		return
	leaving = true
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE * 1.35, 0.14)
	tween.tween_property(self, "modulate:a", 0.0, 0.14)
	tween.chain().tween_callback(queue_free)

func button_text() -> String:
	return InputHints.binding(action).get_slice(" / ", 0)

func is_joypad() -> bool:
	return InputHints.device == InputHints.Device.JOYPAD

func _process(delta: float) -> void:
	clock += delta
	pulse_left = maxf(pulse_left - delta, 0.0)
	queue_redraw()

func _starburst(radius: float, inner: float, points: int, spin: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for index in range(points * 2):
		var r := radius if index % 2 == 0 else inner
		# Picos algo irregulares, como un globo de cómic.
		r *= 1.0 + 0.08 * sin(index * 2.3)
		polygon.append(Vector2.from_angle(spin + TAU * index / (points * 2)) * r)
	return polygon

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var wobble := 1.0 + 0.06 * sin(clock * 22.0) + (0.12 if pulse_left > 0.0 else 0.0)
	var spin := 0.08 * sin(clock * 9.0)
	var outer := _starburst(62.0 * wobble, 40.0 * wobble, 11, spin)
	var outline := PackedVector2Array(outer)
	outline.append(outer[0])
	draw_colored_polygon(outer, POW_OUTER)
	draw_polyline(outline, INK, 4.0, true)
	draw_colored_polygon(_starburst(44.0 * wobble, 28.0 * wobble, 11, spin + 0.15), POW_INNER)
	# "¡POW!" asomando detrás del botón.
	draw_string_outline(font, Vector2(-58, -30), "¡POW!", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, INK)
	draw_string(font, Vector2(-58, -30), "¡POW!", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	# El botón se hunde a ritmo de machacado (y más fuerte con cada pulsación real).
	var press := 1.0 if fmod(clock, 0.16) < 0.07 else 0.0
	if pulse_left > 0.0:
		press = 1.0
	var sink := 6.0 * press
	var label := button_text()
	var size := 22 if label.length() <= 3 else 15
	var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if is_joypad():
		var fill: Color = JOY_COLORS.get(label, Color(0.72, 0.74, 0.8))
		draw_circle(Vector2(0, 8), 25.0, INK)
		draw_circle(Vector2(0, 2 + sink), 24.0, fill.darkened(0.35))
		draw_circle(Vector2(0, sink), 22.0, fill)
		draw_string_outline(font, Vector2(-text_width * 0.5, sink + size * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, INK)
		draw_string(font, Vector2(-text_width * 0.5, sink + size * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
	else:
		var width := maxf(46.0, text_width + 22.0)
		draw_rect(Rect2(-width * 0.5 - 3, -24, width + 6, 54), INK)
		draw_rect(Rect2(-width * 0.5, -18 + sink, width, 44 - sink), Color(0.62, 0.6, 0.66))
		draw_rect(Rect2(-width * 0.5 + 4, -18 + sink, width - 8, 34 - sink * 0.5), Color(0.94, 0.93, 0.96))
		draw_string(font, Vector2(-text_width * 0.5, sink + size * 0.2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
	# Líneas de impacto alrededor cuando se pulsa.
	if pulse_left > 0.0:
		for index in range(8):
			var direction := Vector2.from_angle(TAU * index / 8.0 + 0.2)
			draw_line(direction * 34.0, direction * 52.0, Color.WHITE, 3.0)
	var caption := "¡MÁXIMO!" if hits >= limit else "CRITICAL RUSH  ×%d" % hits
	var caption_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	draw_string_outline(font, Vector2(-caption_width * 0.5, 66), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, INK)
	draw_string(font, Vector2(-caption_width * 0.5, 66), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.85, 0.35))
	if leaving:
		return
	# Tiempo restante del machacado; no representa vida ni golpes.
	if seconds_left >= 0.0:
		var remaining := "%.1f s" % (ceilf(seconds_left * 10.0) / 10.0)
		var remaining_width := font.get_string_size(remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string_outline(font, Vector2(-remaining_width * 0.5, 100), remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, INK)
		draw_string(font, Vector2(-remaining_width * 0.5, 100), remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_rect(Rect2(-50, 74, 100, 7), INK)
	draw_rect(Rect2(-49, 75, 98.0 * clampf(1.0 - progress, 0.0, 1.0), 5), Color(1.0, 0.72, 0.28))
