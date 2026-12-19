extends Node

# Duelo contra el León Blanco (lion_duel.tscn): llegas con la vida con la que terminaste la carrera del sol.
# Al vencerlo aparece el Ruby1 en el centro; al fundirte con él empieza la vuelta del León Rojo
# (ruby_crystal.gd llama a RunState.go_to_red_return()). Quien ganó la carrera tiene un REVIVE: si fuiste tú,
# la primera vez que caes te levantas ahí mismo con media vida y el León sigue como estaba; si fue el León, se
# levanta él (boss_white_lion.gd). Sin revive, caer reinicia el duelo con la vida con la que llegaste.

const RUBY_SCRIPT := preload("res://ruby_crystal.gd")
const RESPAWN_DELAY := 1.6
const REVIVE_DELAY := 1.0
const REVIVE_HEALTH := 0.5

@export var ruby_position := Vector2(1300, -2)

var player: CharacterBody2D
var lion: Node2D
var ruby: Area2D
var attempts := 1
var banner: Label
var banner_left := 0.0
# Vida con la que se llegó desde la carrera: con ella se reinicia el duelo.
var arrival_health := -1
var revive_start := 0
var revive_left := 0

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
		arrival_health = player.current_health
	RunState.duel_attempts = attempts
	var race: Dictionary = RunState.sun_race
	revive_start = 1 if race.get("won", false) else 0
	revive_left = revive_start
	if race.is_empty():
		_show_banner("EL LEÓN BLANCO", Color(0.9, 0.95, 1.0))
	elif race.get("won", false):
		_show_banner("LE GANASTE LA CARRERA: TIENES UN REVIVE", Color(0.6, 1.0, 0.6))
	else:
		_show_banner("LLEGÓ PRIMERO: EL LEÓN TIENE UN REVIVE", Color(1.0, 0.85, 0.45))

func _on_player_died() -> void:
	if ruby != null:
		return
	if revive_left > 0:
		revive_left -= 1
		var at := player.global_position
		get_tree().create_timer(REVIVE_DELAY, false).timeout.connect(_revive_in_place.bind(at))
		return
	get_tree().create_timer(RESPAWN_DELAY, false).timeout.connect(_restart_duel)

# Revive de Viridy: se levanta donde cayó, con media vida; el León no se reinicia.
func _revive_in_place(at: Vector2) -> void:
	if not is_instance_valid(player) or not player.dead:
		return
	var lion_in_group := is_instance_valid(lion) and lion.is_in_group(&"training_dummies")
	if lion_in_group:
		lion.remove_from_group(&"training_dummies")
	player._respawn_player()
	if lion_in_group:
		lion.add_to_group(&"training_dummies")
	player.global_position = Vector2(at.x, minf(at.y, -2.0))
	_set_player_health(maxi(1, int(round(player.max_health * REVIVE_HEALTH))))
	player.invulnerability_timer = 1.5
	Fx.impact(get_parent(), player.global_position + Vector2(0, -40), Fx.ROAR, 1.4)
	_show_banner("¡REVIVE!  TE LEVANTAS CON MEDIA VIDA", Color(0.6, 1.0, 0.6))

func _restart_duel() -> void:
	if not is_instance_valid(player) or not player.dead:
		return
	attempts += 1
	RunState.duel_attempts = attempts
	# _respawn_player reinicia también a los guardianes (grupo training_dummies), con su revive.
	player._respawn_player()
	if arrival_health > 0:
		_set_player_health(arrival_health)
	revive_left = revive_start
	_show_banner("OTRA VEZ  ·  INTENTO %d" % attempts, Color(1.0, 0.7, 0.5))

func _set_player_health(value: int) -> void:
	player.current_health = clampi(value, 1, player.max_health)
	player.health_changed.emit(player.current_health, player.max_health)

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
