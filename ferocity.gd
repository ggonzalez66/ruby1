extends Node

# Autoload "Ferocity": medidor de estilo al estilo ULTRAKILL.
# - Se gana estilo con trucos de movimiento y con combate (repetir el mismo truco rinde menos).
# - Subir de rango: las acrobacias solo suben hasta S; desde ahí hace falta daño, un parry o un shine.
#   Correr y las acciones de daño "débiles" (ataques ligeros salvo el remate, la estocada del dash
#   attack) llenan la barra pero nunca suben de rango.
# - El estilo baja solo (más rápido cuanto más alto) y cae fuerte al recibir golpes. Desde A cada ganancia
#   rinde menos y da menos margen antes de bajar; desde S moverse ya no lo detiene y por encima de S no suma.
# - Desde el rango A Rengar es IMPARABLE: los golpes le quitan vida pero no lo frenan, a cambio de
#   bajar dos rangos (en A y S aguanta un golpe; en SS y SSS, dos).
# - Cuanto más estilo, más daño e impacto (hitstop) tienen sus golpes.
# - La curación de combate procede de ejecutar Rubies. SSS permite cargar Wrath of Nature.
#   Los ataques fuertes SSS conservan su destrucción de proyectiles e i-frames habituales.

signal rank_changed(rank: int, previous: int)
# chain: acciones encadenadas que el HUD agrupa en una línea ("+REBOTE x3"); count es el número exacto
# de la cadena (0 = agrupar por tiempo). stale: repetido demasiado seguido, rinde menos.
signal logged(text: String, color: Color, stale: bool, chain: String, count: int)
# Estilo quitado por un golpe (no el desgaste normal): el HUD lo marca en rojo.
signal penalized(before: float, after: float)
signal unstoppable_changed(active: bool)
# Una ganancia se quedó en el tope de la barra porque esa acción no puede subir de rango.
signal promotion_blocked

const RANK_POINTS := 100.0
const RANKS := [
	# "rest" sigue a la letra en el HUD: [D]esatado, [SS]anguinario...
	{"letter": "D", "name": "DESATADO", "rest": "esatado", "color": Color(0.45, 0.75, 1.0)},
	{"letter": "C", "name": "CRUEL", "rest": "ruel", "color": Color(0.45, 1.0, 0.55)},
	{"letter": "B", "name": "BRUTAL", "rest": "rutal", "color": Color(1.0, 0.9, 0.3)},
	{"letter": "A", "name": "ATROZ", "rest": "troz", "color": Color(1.0, 0.6, 0.2)},
	{"letter": "S", "name": "SALVAJE", "rest": "alvaje", "color": Color(1.0, 0.86, 0.4)},
	{"letter": "SS", "name": "SANGUINARIO", "rest": "anguinario", "color": Color(1.0, 0.32, 0.22)},
	{"letter": "SSS", "name": "SUPREMACÍA", "rest": "upremacía", "color": Color(1.0, 0.18, 0.4)},
]
const UNSTOPPABLE_RANK := 3
# Destello de imparable: alterna el color del rango de estilo y una versión más clara de ese color.
const UNSTOPPABLE_FLASH_MS := 50
const MAX_POINTS := RANK_POINTS * 7.0 - 0.01
# Puntos por segundo al correr a toda velocidad: llenan la barra, pero no suben de rango.
const RUNNING_GAIN := 15.0
# Pose orgullosa (quieto unos segundos): sube sola, pero como correr, sin pasar de rango.
const PRIDE_GAIN := 10.0
# Acrobacias: suben de rango como mucho hasta este (S); más arriba solo llenan la barra.
const ACROBATIC_RANK_LIMIT := 4
const ACROBATIC_KEYS := ["frontflips", "backflips", "bunnyhops", "running_walljumps", "wallride", "mantles", "wall_embeds", "bounce", "running_bounce"]
# Acciones de daño débiles: llenan la barra pero nunca suben de rango.
const WEAK_KEYS := ["light_hit", "dash_attack", "air_hit_weak", "pistol_hit", "grenade_hit"]
const DRAIN_BASE := 2.0
const DRAIN_PER_POINT := 0.045
const DRAIN_GRACE := 0.8
# Por rango: margen sin bajar tras ganar estilo y lo que rinde cada ganancia.
const RANK_GRACE := [0.8, 0.8, 0.8, 0.7, 0.55, 0.4, 0.3]
const RANK_GAIN := [1.0, 1.0, 1.0, 0.9, 0.8, 0.65, 0.5]
# Daño y "peso" del golpe (hitstop) por rango.
const DAMAGE_MULTIPLIER := [1.0, 1.0, 1.1, 1.2, 1.35, 1.5, 1.75]
const IMPACT_MULTIPLIER := [1.0, 1.05, 1.15, 1.3, 1.45, 1.6, 1.8]

# Eventos registrados en Stats que dan estilo: [puntos, texto del log ("" = sin log)].
# Los saltos (flips, bunnyhop, running walljump) dan la mitad: encadenados llenaban el medidor solos.
const STAT_EVENTS := {
	"parries": [45.0, "PARRY"],
	"projectiles_reflected": [35.0, "DEVUELTO"],
	"frontflips": [9.0, "FRONTFLIP"],
	"backflips": [10.0, "BACKFLIP"],
	"bunnyhops": [8.0, "BUNNYHOP"],
	"running_walljumps": [9.0, "RUNNING WALLJUMP"],
	"wall_embeds": [25.0, "CHISPAZO"],
	"mantles": [6.0, ""],
	"dummies_killed": [20.0, "CAZADO"],
}
const GOOD_COLOR := Color(1.0, 0.95, 0.85)
const BONUS_COLOR := Color(1.0, 0.82, 0.35)
const PENALTY_COLOR := Color(1.0, 0.3, 0.25)

const AIRTIME_GAIN := 10.0
var airtime := 0.0
var airtime_active := false
var airtime_paused := false

var ruby_return := false
var return_wrath_used := false
var points := 0.0
var rank := 0
var grace := 0.0
var freshness := {}
var unstoppable := false
var style_locked := false
var drain_locked := false
var special_name := ""
var special_progress := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Stats.counter_added.connect(_on_stat)

func _physics_process(delta: float) -> void:
	if style_locked or drain_locked:
		return
	for key in freshness.keys():
		freshness[key] = min(freshness[key] + 0.2 * delta, 1.0)
	if grace > 0.0:
		grace -= delta
	elif points > 0.0:
		_set_points(points - (DRAIN_BASE + points * DRAIN_PER_POINT) * delta)

# ---------- Entradas

func add(key: String, amount: float, label: String = "", color: Color = GOOD_COLOR, chain: String = "", count: int = 0) -> void:
	if style_locked:
		return
	# Cada repetición del mismo evento rinde un 20 % menos; se recupera con el tiempo.
	var fresh: float = freshness.get(key, 1.0)
	freshness[key] = max(fresh - 0.2, 0.3)
	var gained: float = amount * fresh * RANK_GAIN[rank]
	grace = RANK_GRACE[rank]
	_add_capped(gained, _promotion_cap(key))
	if label != "":
		var stale: bool = fresh <= 0.55
		logged.emit("+" + label, color.darkened(0.35) if stale else color, stale, chain, count)

func add_running(delta: float) -> void:
	# Correr llena la barra del rango actual pero nunca sube de rango: el tope es el final de la barra.
	if _past_movement_limit():
		return
	var cap := _rank_top(rank)
	if points < cap:
		_set_points(min(points + RUNNING_GAIN * delta, cap))

# Bonus continuo: empieza al superar la carrera y crece hasta +24 puntos/s.
# Comparte el techo acrobático S; no sustituye el combate para alcanzar SS/SSS.
func speed_bonus_rate(speed: float, sprint: float) -> float:
	return 24.0 * clampf((absf(speed) / maxf(sprint, 1.0) - 1.0) / 1.5, 0.0, 1.0)

func add_speed(delta: float, speed: float, sprint: float) -> void:
	var bonus := speed_bonus_rate(speed, sprint)
	if bonus <= 0.0 or _past_movement_limit():
		return
	_hold_drain()
	_add_capped(bonus * delta, _rank_top(maxi(rank, ACROBATIC_RANK_LIMIT)))

func add_pride(delta: float) -> void:
	var cap := _rank_top(rank)
	if points < cap:
		_hold_drain()
		_set_points(min(points + PRIDE_GAIN * delta, cap))

func player_hit() -> bool:
	# Golpe recibido. Devuelve true si Rengar lo aguanta sin frenarse (estado imparable).
	var before := points
	if unstoppable:
		logged.emit("-IMPARABLE", PENALTY_COLOR, false, "", 0)
		_set_points(_rank_floor(rank - 2) + RANK_POINTS * 0.5)
		grace = 0.0
		penalized.emit(before, points)
		return true
	logged.emit("-GOLPEADO", PENALTY_COLOR, false, "", 0)
	_set_points(_rank_floor(rank - 1) + RANK_POINTS * 0.3 if rank > 0 else points * 0.3)
	grace = 0.0
	if points < before:
		penalized.emit(before, points)
	return false

func update_airtime(delta: float, grounded: bool, wall_contact: bool) -> void:
	if grounded:
		airtime_active = false
		airtime_paused = false
		return
	if not airtime_active:
		airtime = 0.0
	airtime_active = true
	airtime_paused = wall_contact
	if wall_contact:
		return
	airtime += delta
	if _past_movement_limit():
		return
	_hold_drain()
	_add_capped(AIRTIME_GAIN * delta, _rank_top(max(rank, ACROBATIC_RANK_LIMIT)))

func fill_for_testing() -> void:
	if style_locked:
		return
	grace = DRAIN_GRACE
	_set_points(MAX_POINTS)

func set_ruby_return(enabled: bool) -> void:
	if ruby_return == enabled:
		return
	ruby_return = enabled
	return_wrath_used = false
	reset()

func can_arm_wrath() -> bool:
	return rank == RANKS.size() - 1 and (not ruby_return or not return_wrath_used)

func spend_wrath() -> void:
	if ruby_return:
		return_wrath_used = true
	reset()

func reset() -> void:
	style_locked = false
	drain_locked = false
	special_name = ""
	special_progress = 0.0
	airtime = 0.0
	airtime_active = false
	airtime_paused = false
	freshness.clear()
	grace = 0.0
	_set_points(0.0)

# ---------- Consultas

func damage_multiplier() -> float:
	return DAMAGE_MULTIPLIER[rank]

func impact_multiplier() -> float:
	return IMPACT_MULTIPLIER[rank]

func is_unstoppable() -> bool:
	return unstoppable

func style_color() -> Color:
	# Color del rango de estilo actual (tiñe el fuego del giro, la melena y el destello de imparable).
	return rank_info()["color"]

func style_light(color: Color) -> Color:
	return color.lerp(Color.WHITE, 0.6)

func unstoppable_flash(color: Variant = null) -> Dictionary:
	# Color y fuerza del brillo de imparable en este instante (cambia cada UNSTOPPABLE_FLASH_MS):
	# el color del rango (o el que se pase) y su versión clara.
	var base: Color = style_color() if color == null else color
	var light: bool = int(Time.get_ticks_msec() / UNSTOPPABLE_FLASH_MS) % 2 == 0
	return {"color": style_light(base) if light else base, "amount": 0.75 if light else 0.6}

func rank_info(index: int = -1) -> Dictionary:
	return RANKS[rank if index < 0 else index]

func rank_progress() -> float:
	# Progreso dentro del rango actual (0..1) para la barra del HUD.
	return clamp((points - rank * RANK_POINTS) / RANK_POINTS, 0.0, 1.0)

# ---------- Interno

func _past_movement_limit() -> bool:
	# Por encima de S moverse ya no suma: SS y SSS solo se sostienen peleando.
	return rank > ACROBATIC_RANK_LIMIT

func _hold_drain() -> void:
	# Moverse sostiene el estilo solo por debajo del tope de las acrobacias.
	if rank < ACROBATIC_RANK_LIMIT:
		grace = DRAIN_GRACE

func _on_stat(key: String, _amount: int) -> void:
	if STAT_EVENTS.has(key):
		var data: Array = STAT_EVENTS[key]
		add(key, data[0], data[1])

func _promotion_cap(key: String) -> float:
	if key in WEAK_KEYS:
		return _rank_top(rank)
	if key in ACROBATIC_KEYS:
		return _rank_top(max(rank, ACROBATIC_RANK_LIMIT))
	return MAX_POINTS

func _add_capped(gained: float, cap: float) -> void:
	# Nunca resta: si ya se está por encima del tope (o en él), la acción no suma más.
	var target: float = points + gained
	if target > cap:
		if cap < MAX_POINTS:
			promotion_blocked.emit()
		target = max(cap, points)
	_set_points(target)

func _rank_top(index: int) -> float:
	# Último punto de la barra de ese rango (sin pasar al siguiente).
	return min((index + 1) * RANK_POINTS - 0.01, MAX_POINTS)

func _rank_floor(index: int) -> float:
	return max(index, 0) * RANK_POINTS

func _set_points(value: float) -> void:
	if ruby_return:
		value = MAX_POINTS
	if style_locked and value > points:
		return
	points = clamp(value, 0.0, MAX_POINTS)
	var new_rank: int = clamp(int(points / RANK_POINTS), 0, RANKS.size() - 1)
	if new_rank != rank:
		var previous := rank
		rank = new_rank
		if rank > Stats.get_count("ferocity_peak"):
			Stats.add("ferocity_peak", rank - Stats.get_count("ferocity_peak"))
		if rank == RANKS.size() - 1 and Stats.get_count("ferocity_sss") == 0:
			Stats.add("ferocity_sss")
		if rank > previous:
			Sfx.play("rank_up", 0.0, 1.0 + 0.04 * rank)
		rank_changed.emit(rank, previous)
	var now_unstoppable: bool = rank >= UNSTOPPABLE_RANK
	if now_unstoppable != unstoppable:
		unstoppable = now_unstoppable
		unstoppable_changed.emit(unstoppable)
