extends Node

# Carrera al Ruby dentro del sol contra el León Blanco (sun_world.tscn, generado por generate_sun_world.py).
# - El reloj arranca al entrar y no se detiene: morir te devuelve a la salida del sol con la vida llena,
#   pero el reloj y el León siguen corriendo.
# - Los checkpoints guardan la posición, no la vida (no curan; reaparecer desde la pausa conserva la vida).
# - El León Blanco es un fantasma sin colisiones: la primera vez corre la ruta de referencia (reference_route,
#   moderada); después, tu mejor carrera si fue más rápida. Al llegar se queda esperando junto al Ruby.
# - Al tocar el Ruby se guarda el récord (por versión del circuito) y el resultado queda en RunState.sun_race
#   (tiempo, tiempo del León, si ganaste y la vida con la que llegaste) para el duelo final.

# Carpeta de récords (los tests la cambian para no tocar los récords reales del jugador).
static var storage_dir := "user://records_v1"
const SAMPLE_INTERVAL := 1.0 / 30.0
const RESTART_DELAY := 1.4
const GOAL_DELAY := 2.6
const DUEL_SCENE := "res://lion_duel.tscn"
const LION_SHADER := """
shader_type canvas_item;
uniform float alpha = 0.88;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(vec3(0.82 + l * 0.3, 0.86 + l * 0.28, 0.95 + l * 0.1), c.a * alpha);
}
"""
# Animaciones del León para la ruta de referencia (códigos del generador).
const REFERENCE_ANIMATIONS := [&"sprint", &"jump", &"wall_slide", &"idle", &"fall"]

@export var circuit_version := 1
@export var start_position := Vector2(200, -2)
@export var reference_route := PackedFloat32Array()

var player: CharacterBody2D
var ruby: Node2D
var elapsed := 0.0
var running := false
var finished := false
var deaths := 0
var restarting := false
var health_snapshot := -1
var samples: Array = []
var sample_wait := 0.0
var record: Dictionary = {}
# Fantasma activo: "reference" (ruta del generador) o "replay" (tu mejor carrera grabada).
var lion_mode := "reference"
var lion_frames: Array = []
var lion_time := 0.0
var lion_index := 0
var lion_arrived := false
var lion: AnimatedSprite2D
var hud: CanvasLayer
var clock_label: Label
var banner: Label
var banner_left := 0.0
var result: Dictionary = {}

func _ready() -> void:
	add_to_group(&"sun_race")
	player = get_parent().get_node_or_null("Playerr")
	ruby = get_parent().get_node_or_null("Ruby1")
	record = load_record()
	_choose_lion()
	_build_hud()
	_start.call_deferred()

func _start() -> void:
	if player == null:
		return
	player.died.connect(_on_player_died)
	player.respawned.connect(_on_player_respawned)
	player.spawn_position = start_position
	health_snapshot = player.current_health
	_build_lion()
	running = true
	_show_banner("¡CARRERA AL RUBY!  GÁNALE AL LEÓN BLANCO", Color(1.0, 0.95, 0.8), 2.4)

# ---------- Récords

func record_path() -> String:
	return storage_dir + "/sun_race_v%d.json" % circuit_version

static func history_path() -> String:
	return storage_dir + "/sun_race_history.json"

func load_record() -> Dictionary:
	if not FileAccess.file_exists(record_path()):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(record_path()))
	return data if data is Dictionary else {}

func reference_time() -> float:
	return float(reference_route[reference_route.size() - 4]) if reference_route.size() >= 4 else 0.0

func _choose_lion() -> void:
	var best := float(record.get("best", 0.0))
	var frames: Array = record.get("frames", [])
	# Un récord absurdamente corto (teletransporte en pruebas) no compite.
	if best > reference_time() * 0.4 and not frames.is_empty() and best < reference_time():
		lion_mode = "replay"
		lion_frames = frames
		lion_time = best
	else:
		lion_mode = "reference"
		lion_time = reference_time()

func _save_record() -> void:
	DirAccess.make_dir_recursive_absolute(storage_dir)
	var best := float(record.get("best", 0.0))
	if best <= 0.0 or elapsed < best:
		record = {"best": elapsed, "frames": samples, "deaths": deaths, "version": circuit_version}
		var file := FileAccess.open(record_path(), FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(record))
	# Historial de todas las versiones: la marca se conserva aunque el circuito cambie.
	var history: Array = []
	if FileAccess.file_exists(history_path()):
		var data = JSON.parse_string(FileAccess.get_file_as_string(history_path()))
		if data is Array:
			history = data
	history.append({"version": circuit_version, "time": snappedf(elapsed, 0.01), "won": result.get("won", false),
		"deaths": deaths, "date": Time.get_datetime_string_from_system()})
	var out := FileAccess.open(history_path(), FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify(history.slice(maxi(history.size() - 50, 0))))

# ---------- Carrera

func _physics_process(delta: float) -> void:
	if not running or player == null:
		return
	if not finished:
		elapsed += delta
		sample_wait -= delta
		if sample_wait <= 0.0:
			sample_wait = SAMPLE_INTERVAL
			_record_frame()
		if not player.dead and not restarting:
			health_snapshot = player.current_health
	_update_lion()
	_update_hud(delta)

func _record_frame() -> void:
	var sprite: AnimatedSprite2D = player.animated_sprite
	samples.append([snappedf(elapsed, 0.001), roundf(player.global_position.x), roundf(player.global_position.y),
		String(sprite.animation), sprite.frame, sprite.scale.x, sprite.scale.y, sprite.position.x, sprite.position.y,
		snappedf(sprite.rotation, 0.01), sprite.flip_h])

func _on_player_died() -> void:
	if finished:
		return
	deaths += 1
	restarting = true
	get_tree().create_timer(RESTART_DELAY, false).timeout.connect(_restart_from_start)

func _restart_from_start() -> void:
	if finished or not is_instance_valid(player):
		return
	for checkpoint in get_tree().get_nodes_in_group(&"checkpoints"):
		checkpoint.set_active(false)
	player.spawn_position = start_position
	player._respawn_player()
	restarting = false
	health_snapshot = player.current_health
	_show_banner("¡DE VUELTA A LA SALIDA DEL SOL!  EL RELOJ SIGUE", Color(1.0, 0.55, 0.35), 2.2)

func _on_player_respawned() -> void:
	# Reaparecer desde la pausa en el checkpoint no cura: el checkpoint guarda la posición, no la vida.
	if restarting or finished or health_snapshot <= 0:
		return
	player.current_health = mini(health_snapshot, player.max_health)
	player.health_changed.emit(player.current_health, player.max_health)

# Llamado por el Ruby (ruby_crystal.gd) al tocarlo: cierra la carrera y, tras el cartel, va al duelo.
func reach_goal() -> void:
	if finished:
		return
	_finish()
	player.velocity = Vector2.ZERO
	get_tree().create_timer(GOAL_DELAY, false).timeout.connect(_go_to_duel)

func _go_to_duel() -> void:
	var state := get_node_or_null("/root/RunState")
	if state != null and state.active:
		state.go_to_lion_duel()
	else:
		get_tree().change_scene_to_file(DUEL_SCENE)

# Cuántas veces usó cada movimiento (para el repertorio del León en el duelo): cuenta los arranques de cada
# animación en la grabación.
func count_moves() -> Dictionary:
	var groups := {"dash": ["dash", "charge", "dash_attack"], "uppercut": ["uppercut"],
		"heavy": ["heavy_aerial", "ground_heavy"], "walljump": ["wall_jump"]}
	var counts := {"dash": 0, "uppercut": 0, "heavy": 0, "walljump": 0}
	var previous := ""
	for frame in samples:
		var animation := String(frame[3])
		if animation != previous:
			for key in groups:
				if animation in groups[key]:
					counts[key] += 1
		previous = animation
	return counts

func _finish() -> void:
	finished = true
	var won := elapsed < lion_time
	result = {"time": elapsed, "lion_time": lion_time, "won": won, "health": player.current_health,
		"max_health": player.max_health, "deaths": deaths, "lion": lion_mode, "version": circuit_version,
		"moves": count_moves()}
	var state := get_node_or_null("/root/RunState")
	if state != null and "sun_race" in state:
		state.sun_race = result
	_save_record()
	if won:
		_show_banner("¡LE GANASTE AL LEÓN BLANCO!  %s" % format_time(elapsed), Color(0.6, 1.0, 0.6), 4.0)
	else:
		_show_banner("EL LEÓN BLANCO LLEGÓ PRIMERO  (+%.1f s)" % (elapsed - lion_time), Color(1.0, 0.6, 0.5), 4.0)

# ---------- El León Blanco

func _build_lion() -> void:
	var source: AnimatedSprite2D = player.animated_sprite
	lion = AnimatedSprite2D.new()
	lion.name = "WhiteLion"
	lion.sprite_frames = source.sprite_frames
	lion.scale = source.scale
	lion.offset = source.offset
	lion.centered = source.centered
	lion.z_index = 1
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = LION_SHADER
	material.shader = shader
	lion.material = material
	get_parent().add_child(lion)
	_update_lion()

func lion_position() -> Vector2:
	return lion.global_position if is_instance_valid(lion) else Vector2.ZERO

func lion_feet() -> Vector2:
	if lion_mode == "replay":
		if lion_frames.is_empty():
			return start_position
		var frame: Array = lion_frames[mini(lion_index, lion_frames.size() - 1)]
		return Vector2(float(frame[1]), float(frame[2]))
	if reference_route.size() < 4:
		return start_position
	var i := mini(lion_index, reference_route.size() / 4 - 1) * 4
	return Vector2(reference_route[i + 1], reference_route[i + 2])

func _update_lion() -> void:
	if not is_instance_valid(lion):
		return
	var t := minf(elapsed, lion_time)
	if not lion_arrived and elapsed >= lion_time and lion_time > 0.0:
		lion_arrived = true
		if not finished:
			_show_banner("EL LEÓN BLANCO YA LLEGÓ AL RUBY", Color(1.0, 0.85, 0.7), 2.4)
	if lion_mode == "replay":
		_update_lion_replay(t)
	else:
		_update_lion_reference(t)

func _update_lion_reference(t: float) -> void:
	var count := reference_route.size() / 4
	if count == 0:
		return
	while lion_index + 1 < count and reference_route[(lion_index + 1) * 4] <= t:
		lion_index += 1
	var a := lion_index * 4
	var b := mini(lion_index + 1, count - 1) * 4
	var weight := clampf((t - reference_route[a]) / maxf(reference_route[b] - reference_route[a], 0.0001), 0.0, 1.0)
	var feet := Vector2(reference_route[a + 1], reference_route[a + 2]).lerp(Vector2(reference_route[b + 1], reference_route[b + 2]), weight)
	var moving := reference_route[b + 1] - reference_route[a + 1]
	if absf(moving) > 0.5:
		lion.flip_h = moving < 0.0
	var code := int(reference_route[a + 3])
	if lion_arrived:
		code = 3
	var animation: StringName = REFERENCE_ANIMATIONS[clampi(code, 0, REFERENCE_ANIMATIONS.size() - 1)]
	if not lion.sprite_frames.has_animation(animation):
		animation = &"jump" if lion.sprite_frames.has_animation(&"jump") else lion.sprite_frames.get_animation_names()[0]
	if lion.animation != animation:
		lion.play(animation)
	elif not lion.is_playing():
		lion.play()
	lion.position = feet + player.animated_sprite.position

func _update_lion_replay(t: float) -> void:
	while lion_index + 1 < lion_frames.size() and float(lion_frames[lion_index + 1][0]) <= t:
		lion_index += 1
	var a: Array = lion_frames[lion_index]
	var b: Array = lion_frames[mini(lion_index + 1, lion_frames.size() - 1)]
	var weight := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
	var feet := Vector2(float(a[1]), float(a[2])).lerp(Vector2(float(b[1]), float(b[2])), weight)
	var animation := StringName(a[3])
	if lion.sprite_frames.has_animation(animation):
		lion.animation = animation
		lion.stop()
		lion.frame = clampi(int(a[4]), 0, lion.sprite_frames.get_frame_count(animation) - 1)
	lion.scale = Vector2(float(a[5]), float(a[6]))
	lion.position = feet + Vector2(float(a[7]), float(a[8]))
	lion.rotation = float(a[9])
	lion.flip_h = bool(a[10])

# ---------- HUD

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	clock_label = Label.new()
	clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_label.position = Vector2(-300, 58)
	clock_label.size = Vector2(600, 40)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_label.add_theme_font_size_override("font_size", 24)
	clock_label.add_theme_constant_override("outline_size", 8)
	clock_label.add_theme_color_override("font_outline_color", Color(0.1, 0.04, 0.0))
	hud.add_child(clock_label)
	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-450, 150)
	banner.size = Vector2(900, 50)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 30)
	banner.add_theme_constant_override("outline_size", 10)
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.04, 0.0))
	banner.visible = false
	hud.add_child(banner)

func _show_banner(text: String, tint: Color, duration: float) -> void:
	if not is_instance_valid(banner):
		return
	banner.text = text
	banner.add_theme_color_override("font_color", tint)
	banner.visible = true
	banner_left = duration

func _update_hud(delta: float) -> void:
	if banner_left > 0.0:
		banner_left -= delta
		banner.visible = banner_left > 0.0
	# El reloj grande del HUD lleva el tiempo total de la run; este, solo el de la carrera.
	var text := "CARRERA  %s" % format_time(elapsed)
	if lion_arrived:
		text += "   ·   EL LEÓN BLANCO LLEGÓ EN %s" % format_time(lion_time)
	elif is_instance_valid(lion):
		var gap := int((lion_feet().x - player.global_position.x) / 64.0)
		text += "   ·   LEÓN BLANCO %d m %s" % [absi(gap), "ADELANTE" if gap > 0 else "ATRÁS"]
	if deaths > 0:
		text += "   ·   CAÍDAS %d" % deaths
	clock_label.text = text
	clock_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7) if not lion_arrived or finished else Color(1.0, 0.6, 0.5))

static func format_time(seconds: float) -> String:
	return "%d:%04.1f" % [int(seconds) / 60, fmod(seconds, 60.0)]
