extends Node2D

const RED := Color("ff6158")
const AMBER := Color("ffb873")
var elapsed := 0.0
var finished := false
var used_shortcut := false
var status: Label
@onready var player: CharacterBody2D = $Playerr

func _ready() -> void:
	Ferocity.set_ruby_return(true)
	player.charge_glow_material.set_shader_parameter("ruby_amount", 1.0)
	player.facing = -1
	player._update_facing_visual()
	player.respawned.connect(_face_exit)
	player.died.connect(_on_player_died)
	var camera: Camera2D = player.get_node("Camera2D")
	camera.limit_left = 0
	camera.limit_right = 3460
	$Exit.body_entered.connect(_on_exit)
	$MaintenanceGate.broken_open.connect(func(): used_shortcut = true)
	var layer := CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	status = Label.new()
	layer.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status.position.y = 34.0
	status.add_theme_font_size_override("font_size", 20)
	status.add_theme_color_override("font_color", AMBER)
	status.add_theme_constant_override("outline_size", 7)
	_update_status()

func _face_exit() -> void:
	player.facing = -1
	player._update_facing_visual()

func _exit_tree() -> void:
	if not RunState.returning:
		Ferocity.set_ruby_return(false)

func _physics_process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	_update_status()

func _update_status() -> void:
	status.text = "LEÓN ROJO   ·   ← ÁRBOL MADRE   ·   %.2f s" % (RunState.return_elapsed if RunState.returning else elapsed)

func _on_player_died() -> void:
	if not RunState.active or not RunState.returning or finished:
		return
	finished = true
	await get_tree().create_timer(1.3, true, false, true).timeout
	if RunState.active and RunState.returning:
		RunState.show_defeat($DemoComplete)

func _on_exit(body: Node2D) -> void:
	if body != player or player.dead or finished:
		return
	finished = true
	player.begin_merge()
	status.hide()
	var screen: Node = $DemoComplete
	if RunState.active:
		RunState.finish_return_prologue.call_deferred(used_shortcut)
		return
	screen.title_text = "¡VUELTA COMPLETADA!"
	screen.title_label.text = screen.title_text
	screen.show_custom_buttons([["Volver al Árbol Madre", RunState.return_to_hub], ["Menú principal", RunState.go_to_main_menu]])
	screen.message_text += "\nRegreso al Árbol Madre: %.2f s%s" % [elapsed, " · Atajo de mantenimiento" if used_shortcut else ""]
	screen.show_results()

func _draw() -> void:
	draw_rect(Rect2(0, -1800, 3460, 1860), Color("251b29"))
	for x in range(0, 3460, 155):
		draw_rect(Rect2(x, -1800, 16, 1800), Color("3c2732"))
		if x % 2 == 0:
			draw_rect(Rect2(x + 36, -570, 85, 8), Color(RED, 0.32))
	for x in range(1260, 2730, 120):
		draw_colored_polygon(PackedVector2Array([Vector2(x, -319), Vector2(x + 23, -333), Vector2(x + 23, -305)]), AMBER)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(2770, -125), "← ATAJO POR VAPOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, AMBER)
	draw_string(font, Vector2(2780, -45), "← PASO INFERIOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("dea3a0"))
	draw_circle(Vector2(105, -62), 51.0, Color(RED, 0.19))
	draw_arc(Vector2(105, -62), 44.0, 0.0, TAU, 48, RED, 4.0, true)
	draw_string(font, Vector2(30, -125), "ÁRBOL MADRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, AMBER)
