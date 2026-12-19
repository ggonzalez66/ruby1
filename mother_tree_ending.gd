extends Node

# Cinemática final: tras la vuelta del León Rojo, Viridy aparece junto al Árbol Madre y el Ruby1 sube
# desde su pecho hasta el corazón del árbol. Al encajar, destello jade y resumen de la run.
# La crea sanctuary.gd (hub) cuando RunState.ending trae el resultado de una run completada.

const TREE_HEART := Vector2(3050, -290)
const RUBY_RED := Color(1.0, 0.2, 0.28)
const JADE := Color(0.45, 1.0, 0.7)

var summary: Dictionary = {}
var player: CharacterBody2D
var ruby: Node2D
var flash: ColorRect
var banner: Label
var panel: Control
var finished := false
var revealed := false

func _ready() -> void:
	add_to_group(&"ending_cinematic")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_play.call_deferred()

func _play() -> void:
	player = get_tree().get_first_node_in_group(&"player")
	var origin := TREE_HEART + Vector2(-110, 220)
	if player != null:
		player.global_position = Vector2(2940, -70)
		player.facing = 1
		player.begin_merge()
		origin = player.global_position + Vector2(0, -70)
	ruby = _RubyGem.new()
	ruby.name = "ReturnedRuby"
	get_parent().add_child(ruby)
	ruby.global_position = origin
	_show_banner("EL RUBY1 VUELVE A CASA")
	var tween := create_tween()
	tween.tween_interval(1.0)
	tween.tween_property(ruby, "global_position", TREE_HEART, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(ruby, "scale", Vector2.ONE * 1.6, 2.4)
	tween.tween_callback(_on_ruby_set)
	tween.tween_property(ruby, "scale", Vector2.ONE * 0.2, 0.35)
	tween.parallel().tween_property(flash, "color:a", 0.85, 0.35)
	tween.tween_callback(func(): ruby.visible = false)
	tween.tween_property(flash, "color:a", 0.0, 1.4)
	tween.tween_interval(0.6)
	tween.tween_callback(_reveal_summary)

func _on_ruby_set() -> void:
	Fx.jade_burst(get_parent(), TREE_HEART, 2.0)
	Fx.shine(get_parent(), TREE_HEART, JADE, 120.0)
	Fx.impact(get_parent(), TREE_HEART, Fx.ROAR, 2.0)
	_show_banner("EL ÁRBOL MADRE RECUPERÓ SU CORAZÓN")

func _reveal_summary() -> void:
	revealed = true
	banner.visible = false
	var lines: Array[String] = ["Enfrentamientos superados: %d" % int(summary.get("fights", 0))]
	var race: Dictionary = summary.get("sun_race", {})
	if not race.is_empty():
		lines.append("Carrera al Ruby: %.1f s · %s" % [float(race.get("time", 0.0)),
			"le ganaste al León Blanco" if race.get("won", false) else "el León Blanco llegó primero (%.1f s)" % float(race.get("lion_time", 0.0))])
	if summary.has("duel_attempts"):
		lines.append("Duelo con el León Blanco: %d intento(s)" % int(summary["duel_attempts"]))
	if summary.has("return_time"):
		lines.append("Vuelta del León Rojo: %.2f s%s" % [float(summary["return_time"]), " · atajo de mantenimiento" if summary.get("shortcut", false) else ""])
	panel.get_node("Box/Body").text = "\n".join(lines)
	panel.visible = true
	# Un segundo antes de aceptar, para no saltarse el resumen con un botón que ya venía apretado.
	var button: Button = panel.get_node("Box/Continue")
	button.disabled = true
	get_tree().create_timer(1.0, true).timeout.connect(func():
		button.disabled = false
		button.grab_focus())

# Devuelve el control a Viridy en el Árbol Madre (también lo usan las pruebas).
func finish() -> void:
	if finished:
		return
	finished = true
	if is_instance_valid(ruby):
		ruby.queue_free()
	if is_instance_valid(player):
		player.set_physics_process(true)
		player.invulnerability_timer = 0.0
		player.shadow.visible = true
		player.velocity = Vector2.ZERO
	RunState.ending = {}
	queue_free()

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	flash = ColorRect.new()
	flash.color = Color(0.85, 1.0, 0.9, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)
	banner = Label.new()
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-500, 110)
	banner.size = Vector2(1000, 60)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 34)
	banner.add_theme_constant_override("outline_size", 12)
	banner.add_theme_color_override("font_outline_color", Color(0.05, 0.12, 0.08))
	banner.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	banner.visible = false
	layer.add_child(banner)
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-330, -150)
	panel.custom_minimum_size = Vector2(660, 300)
	panel.visible = false
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	panel.add_child(box)
	var title := Label.new()
	title.text = "FIN · RUBY1 DEVUELTO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", JADE)
	box.add_child(title)
	var body := Label.new()
	body.name = "Body"
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 22)
	box.add_child(body)
	var button := Button.new()
	button.name = "Continue"
	button.text = "Continuar en el Árbol Madre"
	button.pressed.connect(finish)
	box.add_child(button)

func _show_banner(text: String) -> void:
	banner.text = text
	banner.visible = true

class _RubyGem extends Node2D:
	var clock := 0.0
	func _process(delta: float) -> void:
		clock += delta
		queue_redraw()
	func _draw() -> void:
		var glow := 0.5 + 0.5 * sin(clock * 6.0)
		draw_circle(Vector2.ZERO, 46.0 + glow * 10.0, Color(1.0, 0.25, 0.3, 0.18))
		draw_circle(Vector2.ZERO, 30.0, Color(1.0, 0.3, 0.35, 0.3))
		var gem := PackedVector2Array([Vector2(0, -26), Vector2(18, -6), Vector2(0, 26), Vector2(-18, -6)])
		draw_colored_polygon(gem, Color(1.0, 0.2, 0.28))
		draw_colored_polygon(PackedVector2Array([Vector2(0, -26), Vector2(18, -6), Vector2(0, -2)]), Color(1.0, 0.6, 0.62))
		draw_polyline(gem + PackedVector2Array([gem[0]]), Color(1.0, 0.85, 0.85), 2.0)
