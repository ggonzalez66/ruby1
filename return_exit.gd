extends Area2D

# Salida de la vuelta del León Rojo (escenas factory_*_rev.tscn): está en la entrada original de la sala y
# no pide ninguna condición de combate. Emite `reached` (y body_entered) cuando la toca Viridy; quien arma el
# flujo de la vuelta conecta esa señal para pasar a la sala siguiente.

signal reached

@export var size := Vector2(160, 300)

const GLOW := Color(1.0, 0.3, 0.22)
var fired := false
var time := 0.0

func _ready() -> void:
	add_to_group(&"return_exit")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = Vector2(0, -size.y * 0.5)
	add_child(shape)
	var label := Label.new()
	label.text = "← ENTRADA"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(260, 30)
	label.position = Vector2(-130, -size.y - 50)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", GLOW.lightened(0.3))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	label.add_theme_constant_override("outline_size", 7)
	add_child(label)
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if fired or not body.is_in_group(&"player"):
		return
	fired = true
	reached.emit()

func _process(delta: float) -> void:
	time += delta
	queue_redraw()

func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(time * 4.0)
	var rect := Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	draw_rect(rect, Color(GLOW, 0.08 + 0.08 * pulse))
	draw_rect(rect, Color(GLOW, 0.5 + 0.3 * pulse), false, 3.0)
