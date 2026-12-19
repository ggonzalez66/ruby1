extends Node

# Duelo contra el León Blanco (lion_duel.tscn): llegas con la vida con la que terminaste la carrera del sol.
# Al vencerlo aparece el Ruby1 en el centro; al fundirte con él empieza la vuelta del León Rojo
# (ruby_crystal.gd llama a RunState.go_to_red_return()). Si caes, el duelo se reinicia (el León vuelve
# a empezar con su ventaja, si la tenía) con la vida llena.

const RUBY_SCRIPT := preload("res://ruby_crystal.gd")
const RESPAWN_DELAY := 1.6

@export var ruby_position := Vector2(1300, -2)

var player: CharacterBody2D
var lion: Node2D
var ruby: Area2D
var attempts := 1
var banner: Label
var banner_left := 0.0

func _ready() -> void:
	add_to_group(&"lion_duel")
	player = get_parent().get_node_or_null("Playerr")
	lion = get_parent().get_node_or_null("WhiteLion")
	_build_banner()
	_start.call_deferred()

func _start() -> void:
	if lion != null:
		lion.boss_defeated.connect(_on_lion_defeated)
	if player != null:
		player.died.connect(_on_player_died)
	RunState.duel_attempts = attempts
	var race: Dictionary = RunState.sun_race
	if race.is_empty():
		_show_banner("EL LEÓN BLANCO", Color(0.9, 0.95, 1.0))
	elif race.get("won", false):
		_show_banner("LE GANASTE LA CARRERA: PELEA SIN VENTAJA", Color(0.6, 1.0, 0.6))
	else:
		_show_banner("LLEGÓ PRIMERO: TIENE VENTAJA HASTA QUE LO PARREES", Color(1.0, 0.85, 0.45))

func _on_player_died() -> void:
	if ruby != null:
		return
	get_tree().create_timer(RESPAWN_DELAY, false).timeout.connect(func():
		if is_instance_valid(player) and player.dead:
			attempts += 1
			RunState.duel_attempts = attempts
			# _respawn_player reinicia también a los guardianes (grupo training_dummies).
			player._respawn_player()
			_show_banner("OTRA VEZ  ·  INTENTO %d" % attempts, Color(1.0, 0.7, 0.5)))

func _on_lion_defeated() -> void:
	_show_banner("¡VENCISTE AL LEÓN BLANCO!  EL RUBY1 TE ESPERA", Color(1.0, 0.92, 0.6))
	get_tree().create_timer(1.2, false).timeout.connect(_reveal_ruby)

func _reveal_ruby() -> void:
	if ruby != null:
		return
	ruby = RUBY_SCRIPT.new()
	ruby.name = "Ruby1"
	get_parent().add_child(ruby)
	ruby.global_position = ruby_position
	Fx.impact(get_parent(), ruby_position + Vector2(0, -40), Fx.ROAR, 1.6)

func _build_banner() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-450, 150)
	banner.size = Vector2(900, 50)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 30)
	banner.add_theme_constant_override("outline_size", 10)
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.04, 0.0))
	banner.visible = false
	layer.add_child(banner)

func _show_banner(text: String, tint: Color) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", tint)
	banner.visible = true
	banner_left = 3.0

func _process(delta: float) -> void:
	if banner_left > 0.0:
		banner_left -= delta
		banner.visible = banner_left > 0.0
