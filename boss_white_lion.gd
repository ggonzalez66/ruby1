extends "res://boss_base.gd"

# El León Blanco: el doble de Viridy al final del mundo del sol (lion_duel.tscn). Usa versiones anunciadas
# de tus movimientos, no tus inputs:
#   DASH     · embestida a ras de suelo que te atraviesa (franja horizontal).
#   UPPERCUT · corre bajo tus pies y sube cortando (columna vertical donde estabas).
#   HEAVY    · salta y cae donde estabas; al aterrizar suelta ondas a ambos lados.
# El repertorio se pondera con lo que más usaste en la carrera (RunState.sun_race["moves"]).
# Si perdiste la carrera empieza con VENTAJA (aura dorada): anuncia más rápido y pega más fuerte, hasta que
# le parreas un ataque. Si ganaste, empieza sin ella. Nunca tiene más vida.

enum Move { DASH, UPPERCUT, HEAVY }
enum State { IDLE, WARNING, STRIKE, RECOVERY }
const TELEGRAPH := [0.55, 0.6, 0.7]
const RECOVERY := [0.8, 0.85, 1.0]
const DAMAGE := [16, 15, 20]
const BUFF_TELEGRAPH := 0.7
const BUFF_DAMAGE := 1.25
const LION_SHADER := """
shader_type canvas_item;
uniform float gold = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 white = vec3(0.84 + l * 0.3, 0.88 + l * 0.26, 0.97 + l * 0.08);
	COLOR = vec4(mix(white, vec3(1.0, 0.86, 0.45) * (0.8 + l * 0.5), gold), c.a);
}
"""

var move := Move.DASH
var state := State.IDLE
var clock := 0.9
var aim := Vector2.ZERO
var attack_dir := 1
var did_hit := false
var buffed := false
var weights := [1.0, 1.0, 1.0]
var leap_from := 0.0
var sprite: AnimatedSprite2D
var lion_material: ShaderMaterial
var aura: Polygon2D

func _configure() -> void:
	boss_name = "EL LEÓN BLANCO"
	body_size = Vector2(70, 120)
	impact_offset = Vector2(0, -60)
	var state_node := get_node_or_null("/root/RunState")
	var race: Dictionary = state_node.sun_race if state_node != null and "sun_race" in state_node else {}
	buffed = not race.is_empty() and not race.get("won", false)
	var moves: Dictionary = race.get("moves", {})
	weights = [1.0 + float(moves.get("dash", 0)), 1.0 + float(moves.get("uppercut", 0)), 1.0 + float(moves.get("heavy", 0))]

func _build_body() -> void:
	aura = Polygon2D.new()
	var points := PackedVector2Array()
	for i in range(16):
		var a := TAU * i / 16.0
		points.append(Vector2(cos(a) * 62.0, -60.0 + sin(a) * 78.0))
	aura.polygon = points
	aura.color = Color(1.0, 0.85, 0.35, 0.22)
	visual.add_child(aura)
	sprite = AnimatedSprite2D.new()
	lion_material = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = LION_SHADER
	lion_material.shader = shader
	sprite.material = lion_material
	visual.add_child(sprite)
	_set_buff(buffed)

func _set_buff(value: bool) -> void:
	buffed = value
	if is_instance_valid(aura):
		aura.visible = value
	if lion_material != null:
		lion_material.set_shader_parameter("gold", 0.45 if value else 0.0)

func _ensure_frames(player: Node2D) -> void:
	if sprite.sprite_frames != null or player == null or not ("animated_sprite" in player):
		return
	var source: AnimatedSprite2D = player.animated_sprite
	sprite.sprite_frames = source.sprite_frames
	sprite.scale = source.scale
	sprite.offset = source.offset
	sprite.position = source.position
	sprite.centered = source.centered
	_play(&"idle")

func _play(animation: StringName) -> void:
	if sprite.sprite_frames == null:
		return
	if not sprite.sprite_frames.has_animation(animation):
		animation = &"idle" if sprite.sprite_frames.has_animation(&"idle") else sprite.sprite_frames.get_animation_names()[0]
	if sprite.animation != animation or not sprite.is_playing():
		sprite.play(animation)

func is_warning() -> bool:
	return state == State.WARNING

func telegraph_time(which: int) -> float:
	return TELEGRAPH[which] * (BUFF_TELEGRAPH if buffed else 1.0)

func damage_of(which: int) -> int:
	return int(round(DAMAGE[which] * (BUFF_DAMAGE if buffed else 1.0)))

func pick_move() -> int:
	var total: float = weights[0] + weights[1] + weights[2]
	var roll := randf() * total
	for i in range(3):
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return Move.HEAVY

func _boss_process(delta: float, player: Node2D) -> void:
	_ensure_frames(player)
	if is_instance_valid(aura) and aura.visible:
		aura.color.a = 0.16 + 0.1 * sin(Time.get_ticks_msec() / 140.0)
	queue_redraw()
	if not combat_started or player == null:
		return
	clock -= delta
	match state:
		State.IDLE:
			_face(player)
			if _distance_to(player) > 520.0:
				position.x = clampf(position.x + facing * 300.0 * delta, min_x, max_x)
				_play(&"sprint")
				return
			_play(&"idle")
			if clock <= 0.0:
				_start_warning(player, pick_move())
		State.WARNING:
			if move == Move.UPPERCUT:
				# Corre a donde estabas mientras anuncia el corte.
				position.x = move_toward(position.x, aim.x, 900.0 * delta)
			if clock <= 0.0:
				warning_label.hide()
				state = State.STRIKE
				clock = [0.42, 0.28, 0.5][move]
				leap_from = position.x
				_play([&"dash", &"uppercut", &"heavy_aerial"][move])
		State.STRIKE:
			_strike(delta, player)
		State.RECOVERY:
			visual.position.y = move_toward(visual.position.y, 0.0, 900.0 * delta)
			if clock <= 0.0:
				state = State.IDLE
				clock = 0.4

func _strike(delta: float, player: Node2D) -> void:
	match move:
		Move.DASH:
			var old_x := position.x
			position.x = move_toward(old_x, aim.x, 1200.0 * delta)
			_try_hit(player, Vector2(old_x, global_position.y - 40), Vector2(global_position.x + attack_dir * 60, global_position.y - 40), 30, damage_of(Move.DASH))
			if is_equal_approx(position.x, aim.x):
				clock = 0.0
		Move.UPPERCUT:
			var t := 1.0 - clampf(clock / 0.28, 0.0, 1.0)
			visual.position.y = -260.0 * sin(t * PI * 0.5)
			_try_hit(player, Vector2(aim.x, global_position.y - 8), Vector2(aim.x, global_position.y - 280), 32, damage_of(Move.UPPERCUT))
		Move.HEAVY:
			var t := 1.0 - clampf(clock / 0.5, 0.0, 1.0)
			position.x = lerpf(leap_from, aim.x, t)
			visual.position.y = -320.0 * 4.0 * t * (1.0 - t)
			if clock <= 0.0:
				# Aterrizaje: ondas a ambos lados.
				visual.position.y = 0.0
				Fx.impact(get_parent(), global_position, Fx.ROAR, 1.2)
				_try_hit(player, Vector2(aim.x - 230, global_position.y - 10), Vector2(aim.x + 230, global_position.y - 10), 26, damage_of(Move.HEAVY))
	if clock <= 0.0:
		_recover()

func _start_warning(player: Node2D, which: int) -> void:
	parry_serial += 1
	move = which
	attack_dir = facing
	did_hit = false
	match move:
		Move.DASH:
			aim = Vector2(clampf(player.global_position.x + attack_dir * 260.0, min_x, max_x), global_position.y)
		Move.UPPERCUT, Move.HEAVY:
			aim = Vector2(clampf(player.global_position.x, min_x, max_x), global_position.y)
	state = State.WARNING
	clock = telegraph_time(move)
	warning_label.show()

func _try_hit(player: Node2D, start: Vector2, end: Vector2, radius: float, damage: int) -> void:
	if not did_hit and _segment_hits_player(player, start, end, radius):
		did_hit = true
		_hit_player(player, damage)

func _recover() -> void:
	state = State.RECOVERY
	clock = RECOVERY[move]
	warning_label.hide()
	queue_redraw()

func on_deflected(by: Node) -> void:
	super.on_deflected(by)
	if buffed:
		_set_buff(false)
		Fx.text(get_parent(), global_position + Vector2(0, -body_size.y - 70.0), "¡VENTAJA ROTA!", Color(1.0, 0.9, 0.5))
	_recover()

func _on_posture_broken() -> void:
	_recover()

func _on_defeat() -> void:
	_recover()
	_set_buff(false)

func _on_reset() -> void:
	state = State.IDLE
	clock = 0.9
	visual.position = Vector2.ZERO
	_configure()
	_set_buff(buffed)
	queue_redraw()

# El duelo decide qué pasa al vencerlo (lion_duel.gd), no la pantalla de demo.
func _show_demo_complete() -> void:
	pass

func _draw() -> void:
	if state != State.WARNING and state != State.STRIKE:
		return
	var hot := state == State.STRIKE
	var tint := Color(1.0, 0.86, 0.45) if buffed else Color(0.85, 0.92, 1.0)
	match move:
		Move.DASH:
			_lane(Vector2(0, -40), to_local(Vector2(aim.x + attack_dir * 60, global_position.y - 40)), 30, tint, hot)
		Move.UPPERCUT:
			_lane(to_local(Vector2(aim.x, global_position.y - 8)), to_local(Vector2(aim.x, global_position.y - 280)), 32, tint, hot)
		Move.HEAVY:
			_lane(to_local(Vector2(aim.x - 230, global_position.y - 10)), to_local(Vector2(aim.x + 230, global_position.y - 10)), 26, tint, hot)

func _lane(start: Vector2, end: Vector2, radius: float, tint: Color, hot: bool) -> void:
	draw_line(start, end, Color(tint, 0.47 if hot else 0.19), radius * 2.0, true)
	draw_line(start, end, Color(tint.lerp(Color.WHITE, 0.6 if hot else 0.0), 0.93), 4.0 if hot else 2.0, true)
