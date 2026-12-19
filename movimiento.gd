extends CharacterBody2D

@export var execution_duration := 0.38
@export var execution_heal := 12
@export var critical_heal := 8
@export var boss_execution_heal := 25
@export var execution_apex_flip_duration := 0.22
@export var execution_air_exit_boost := 180.0
@export var uppercut_flip_lead_time := 0.18
@export var uppercut_flip_duration := 0.24

# Machacado del crítico: cada pulsación válida daña al instante (ruby_core.rush_strike); sin golpe acumulado al final.
# Critical rush: ventana del machacado (sobra tiempo para llegar al tope de pulsaciones).
const RUSH_DURATION := 1.8
const WRATH_RUSH_DURATION := 2.25
var execution_from_wrath := false
var wall_recharge_used := false
const RUSH_INTERVAL := 0.07
const RUSH_LIMIT := 8
const MASH_PROMPT := preload("res://mash_prompt.gd")
var rush_hits := -1 # -1: remate convencional; 0..RUSH_LIMIT: pulsaciones del machacado.
var rush_next := 0.0
var rush_armed := false
var rush_lethal := false
var rush_hint: Node2D
# Ataque fuerte según la velocidad: la velocidad horizontal justo antes de iniciarlo multiplica su daño.
const HEAVY_SPEED_FLOOR := 560.0
const HEAVY_SPEED_SPAN := 720.0
const HEAVY_SPEED_MAX_BONUS := 5.0
var heavy_entry_speed := 0.0
var execution_core: Node2D
var execution_started := false
var execution_previous_z := 0
var execution_elapsed := 0.0
var execution_direction := 1
var execution_keep_sprint := false
var execution_bonus := 0.0
var execution_trajectory := 0
var execution_air_boost_active := false
# Cadena de ejecuciones: el log de estilo las agrupa ("+RUBY ABSORBIDO x3") mientras la siguiente llegue
# antes de que se cierre la ventana (el DYING que el estallido da a los vecinos).
const EXECUTION_CHAIN_WINDOW := 4.0
var execution_chain := 0
var execution_chain_timer := 0.0
# Mejoras del Gauntlet.
const PISTOL_SHOT_SCRIPT := preload("res://pistol_shot.gd")
const PISTOL_COOLDOWN := 0.12
# Cargador de la pistola: al vaciarse recarga (como el enfriamiento de la railgun).
const PISTOL_MAGAZINE := 12
const PISTOL_RELOAD := 1.3
const ICE_GRENADE_SCRIPT := preload("res://ice_grenade.gd")
const RAIL_BEAM_SCRIPT := preload("res://rail_beam.gd")
const PISTOL_DAMAGE := 1
const PISTOL_ELEMENT_EVERY := 3
const GRENADE_COOLDOWN := 4.0
const RAIL_DAMAGE := 12
const RAIL_COOLDOWN := 1.8
const RAIL_HITSTOP := 0.16
const RAIL_RECOIL := 340.0
const PISTOL_POSE_TIME := 0.12
const STAMPEDE_RADIUS := 56.0
const STAMPEDE_DAMAGE := 2
const STAMPEDE_INTERVAL_MSEC := 500
var stampede_hits := {}
var heavy_morph_recovery_timer := 0.0
enum ExecutionAirExit { NONE, LAUNCH, APEX_FLIP, UPPERCUT_RISE, UPPERCUT_FLIP, BOUNCE_FLIP }
var execution_air_exit := ExecutionAirExit.NONE

signal health_changed(current: int, maximum: int)
signal knife_changed(in_hand: bool)
# Se intentó un ataque que necesita el cuchillo sin tenerlo (para el aviso del HUD).
signal knife_missing
# Durabilidad del shine (para la barra vertical del HUD).
signal shine_changed(durability: float, maximum: float, broken: bool)
signal died
signal respawned

const DASH_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_dash.png")
const LIGHT_HITS_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_light_hits.png")
const JAVELIN_THROW_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_javelin_throw_v1.png")
const JAVELIN_THROW_DURATION := 0.15
const AIMED_STRAIGHT_TIME := 0.45
# Bestia de la hoja del usuario (tools/art/assemble_beast_user.py). Cabeza: 5 frames con la llama creciendo hacia
# atrás y las fauces fijas en el mismo sitio. Bestia completa de Wrath: 0-6 arremetiendo, 7-10 agachada al frenar.
# La cabeza anterior (viridy_beast_head.png, de tools/art/beast_head_art.py) se conserva.
const LIQUID_BEAST_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_beast_head_v2.png")
const WRATH_BEAST_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_wrath_beast_v2.png")
const LIQUID_SPIN_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_liquid_ouroboros.png")
const CLAW_SLASH_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_claw_slashes_v2.png")
const HURT_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_hurt_arcade.png")
const LIGHT_ONE_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_light1_arcade.png")
const LIGHT_TWO_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_light2_arcade.png")
const LIGHT_THREE_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_light3_arcade.png")
# Patadas del combo ligero, de la hoja del usuario (tools/art/assemble_kicks_user.py): 6 frames de 768 × 512
# (guardia, dos de recogida, golpe, recuperación, guardia). La v1 de SD (tools/art/kick_art.py) se conserva.
const KICK_ONE_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_kick1_v2_arcade.png")
const KICK_TWO_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_kick2_v2_arcade.png")
const KNIFE_SCRIPT := preload("res://knife.gd")
const WRATH_SCRIPT := preload("res://wrath_of_nature.gd")
var wrath: Node2D
const METATRON_SCRIPT := preload("res://metatron_cube.gd")
const KNIFE_MISSING_CUE_SCRIPT := preload("res://knife_missing_cue.gd")
const ELECTRIC_FX_SCRIPT := preload("res://electric_fx.gd")
const MANE_EMITTER_SCRIPT := preload("res://mane_emitter.gd")
const KNIFE_SCRAPE_SCRIPT := preload("res://knife_scrape_fx.gd")
const DEATH_CINEMATIC_SCRIPT := preload("res://death_cinematic.gd")
const WATER_ZONE_SCRIPT := preload("res://water_zone.gd")
# Bajo el agua (water_zone.gd), estilo Metroid: lenta y pesada al moverse; los ataques no cambian.
const WATER_SCALES := {"max_speed": 0.55, "air_max_speed": 0.55, "sprint_speed": 0.55, "ground_acceleration": 0.5, "air_acceleration": 0.5,
	"jump_velocity": 0.72, "wall_jump_vertical_speed": 0.72, "wall_jump_horizontal_speed": 0.6, "max_fall_speed": 0.42, "gravity": 0.8}
const WATER_BUBBLE_EVERY := 0.12
# Tiempo que la pasarela atravesada hacia abajo deja de chocar con Viridy.
const DROP_THROUGH_TIME := 0.3
const CHARGE_GLOW_SHADER: Shader = preload("res://shaders/charge_glow.gdshader")
# Sprites nuevos (hojas en cuadrícula: celdas de ancho fijo con el borde de abajo recortado a los pies).
const STANDING_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_idle.png")
const PROUD_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_proud.png")
const WALKING_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_walk_arcade.png")
const SPRINTING_ALTERNATE_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_sprint_alternate.png")
const SPRINTING_NEW_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_sprint_wolverine_v2.png")
const MANTLING_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_mantle.png")
const DASH_ATTACK_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_dash_reach_v2.png")
const CLING_WALL_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_wall_cling.png")
const WALLRUN_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_wallrun.png")
const AERIAL_STALL_NEW: Texture2D = preload("res://assets/sprites/player/viridy/viridy_aerial_stall.png")
const BACKFLIP_NEW: Texture2D = preload("res://assets/sprites/player/viridy/viridy_backflip.png")
const JUMP_OFF_WALL_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_wall_jump.png")
const JUMP_SQUAT_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_jump_squat.png")
const JUMP_AIR_SHEET: Texture2D = preload("res://assets/sprites/player/viridy/viridy_jump.png")
# Poses sueltas recortadas al cuerpo (pies en el borde de abajo).
const ROAR_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_roar.png")
const ROAR_HOLD_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_roar_hold.png")
const BRAKE_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_brake.png")
const BRAKE_RECOVER_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_brake_recover.png")
const FRONTFLIP_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_frontflip.png")
const UPPERCUT_TEXTURE: Texture2D = preload("res://assets/sprites/player/viridy/viridy_uppercut.png")
const UPPERCUT_REGION := Rect2(17, 52, 1055, 1366)
# Hojas que el shader pasa a la paleta jade vieja. Vacía desde el refresco al turnaround v2
# (tools/viridy_refresh.py): todas las hojas del cuerpo ya comparten la paleta nueva.
const JADE_SHEETS := []
# Recortes de los sprites de una sola pose (recuadro del cuerpo, pies en el borde de abajo) y de los
# frames del aire (misma altura, centrados en cada cuerpo).
const AERIAL_STALL_REGION := Rect2(136, 43, 1373, 939)
const BACKFLIP_REGION := Rect2(122, 62, 1069, 1077)
const JUMP_OFF_WALL_REGION := Rect2(1160, 64, 846, 542)
const JUMP_SQUAT_REGION := Rect2(898, 271, 851, 545)
const JUMP_AIR_REGIONS := [Rect2(122, 115, 560, 545), Rect2(822, 80, 560, 545), Rect2(1536, 48, 560, 545)]
# Wallrun: frames 2 a 6 de la hoja (el 1º es la postura agachada de arranque). Cada uno recortado
# alrededor de su cuerpo con la misma altura y los pies abajo, porque en la hoja van subiendo.
const WALLRUN_REGIONS := [Rect2(324, 241, 360, 454), Rect2(688, 164, 360, 454), Rect2(1050, 144, 360, 454), Rect2(1405, 74, 360, 454), Rect2(1795, 0, 360, 454)]

const CHARACTER_VISUAL_SCALE := 0.18
const CLAW_ARC_SEGMENTS := 14
const EFFECT_STROKE_COUNT := 3
const EFFECT_ARC_SEGMENTS := 16
# Capas de cada trazo de efecto: contorno, cuerpo y núcleo brillante.
const EFFECT_PALETTE_SILVER: Array[Color] = [Color(0.2, 0.22, 0.3), Color(0.74, 0.79, 0.88), Color(1.0, 1.0, 1.0)]
const EFFECT_PALETTE_GOLD: Array[Color] = [Color(0.32, 0.16, 0.03), Color(1.0, 0.7, 0.14), Color(1.0, 0.97, 0.72)]
# El fuego del giro (screw attack) toma el color del rango de estilo: borde oscuro, llama y núcleo claro
# (ver _style_fire_palette).
# Vueltas por segundo del sprite durante el giro.
const SCREW_SPIN_TURNS_PER_SECOND := 6.0
const ANIMATION_IDLE := &"idle"
const ANIMATION_WALK := &"walk"
const ANIMATION_JUMP := &"jump"
const ANIMATION_SPIN := &"spin"
const ANIMATION_RUBY_SPIN := &"ruby_spin"
const ANIMATION_HURT := &"hurt"
const ANIMATION_UPPERCUT := &"uppercut"
const ANIMATION_WALL_SLIDE := &"wall_slide"
const ANIMATION_WALL_JUMP := &"wall_jump"
const ANIMATION_CHARGE := &"charge"
const ANIMATION_HEAVY_AERIAL := &"heavy_aerial"
const ANIMATION_FALL := &"fall"
const ANIMATION_DASH := &"dash"
const ANIMATION_LIGHT_HIT := &"light_hit"
const ANIMATION_GROUND_HEAVY := &"ground_heavy"
const ANIMATION_SPRINT := &"sprint"
const ANIMATION_LONG_JUMP := &"long_jump"
const ANIMATION_BACKFLIP := &"backflip"
const ANIMATION_FRONTFLIP := &"frontflip"
const ANIMATION_SPRINT_BRAKE := &"sprint_brake"
const ANIMATION_LIGHT_HIT_2 := &"light_hit_2"
const ANIMATION_LIGHT_FINISHER := &"light_finisher"
# Patadas 4 y 5 del combo ligero.
const ANIMATION_KICK_ONE := &"kick_one"
const ANIMATION_KICK_TWO := &"kick_two"
# Tercer golpe del combo ligero: rodillazo (poses de rodilla de viridy_kick1_v2_arcade.png).
const ANIMATION_KNEE := &"knee"
# Frames de las patadas por fase del combo (Phase.STARTUP, ACTIVE, RECOVERY).
const KICK_FRAMES := {1: [0, 1, 2], 2: [3], 3: [4, 5]}
const LIGHT_COMBO_ANIMATIONS := [ANIMATION_LIGHT_HIT, ANIMATION_LIGHT_HIT_2, ANIMATION_KNEE, ANIMATION_KICK_TWO]
const ANIMATION_ROAR := &"roar"
# Rugido mantenido (tras los frames explosivos del parry).
const ANIMATION_ROAR_HOLD := &"roar_hold"
# Tras el giro del frontflip, hasta aterrizar.
const ANIMATION_AERIAL_STALL := &"aerial_stall"
# Intermedio al terminar de frenar, antes de quedarse quieto.
const ANIMATION_BRAKE_RECOVER := &"brake_recover"
# Rugido con onda al entrar en la pose orgullosa; luego un ciclo de la pose y, en bucle, sus 2 últimos frames.
const ANIMATION_PROUD_ROAR := &"proud_roar"
const ANIMATION_PROUD_LOOP := &"proud_loop"
# Aterrizaje del heavy aéreo: la bestia cierra las fauces, solo visual.
const ANIMATION_HEAVY_LANDING := &"heavy_landing"
const ANIMATION_RUBY_CHEW := &"ruby_chew"
const ANIMATION_LIQUID_LAUNCH := &"liquid_launch"
const LIQUID_BEAST_CANVAS_SIZE := 125.0
const LIQUID_SPIN_CANVAS_SIZE := 100.0
const LIQUID_BEAST_MOUTH := Vector2(0.36, 0.0)
# Cuánto dura esa pose (menos que la onda de impacto, que sigue igual).
const HEAVY_LANDING_POSE_TIME := 0.1
# Las fauces rozan el suelo al terminar el heavy, conservando el surco del deslizamiento.
const HEAVY_LANDING_CONTACT := Vector2(42.0, -2.0)
const ANIMATION_MANTLE := &"mantle"
const ANIMATION_WALLRIDE := &"wallride"
const ANIMATION_KNIFE_THROW := &"knife_throw"
const ANIMATION_CROUCH := &"crouch"
const ANIMATION_WRATH_RUSH := &"wrath_rush"
const ANIMATION_WRATH_GALLOP := &"wrath_gallop"
const ANIMATION_WRATH_CHEW := &"wrath_chew"
# Pose orgullosa: tras unos segundos quieto (respira y sube el medidor de estilo).
const ANIMATION_PROUD := &"proud"
# Agachado justo al despegar de un salto desde el suelo.
const ANIMATION_JUMP_SQUAT := &"jump_squat"
const LIGHT_FINISHER_CENTER_OFFSET := Vector2(12.0, 0.0)
const ARCADE_ANIMATIONS := [ANIMATION_KNIFE_THROW, ANIMATION_WALK, ANIMATION_SPRINT, ANIMATION_CHARGE, ANIMATION_HURT, ANIMATION_LIGHT_HIT, ANIMATION_LIGHT_HIT_2, ANIMATION_LIGHT_FINISHER, ANIMATION_KICK_ONE, ANIMATION_KICK_TWO, ANIMATION_KNEE, ANIMATION_GROUND_HEAVY, ANIMATION_HEAVY_AERIAL, ANIMATION_RUBY_CHEW, ANIMATION_LIQUID_LAUNCH, ANIMATION_RUBY_SPIN]
# Hojas arcade dibujadas más pequeñas que la pose de pie: se agrandan para que Viridy no encoja al atacar.
const ARCADE_SIZE_FIX := {ANIMATION_LIGHT_HIT: 1.12, ANIMATION_KICK_ONE: 1.36, ANIMATION_KICK_TWO: 1.36, ANIMATION_KNEE: 1.36}

# Los sprites están dibujados a tamaños distintos; este factor los iguala al de idle/walk.
const ANIMATION_VISUAL_SCALES := {
	ANIMATION_IDLE: 0.854,
	ANIMATION_PROUD: 0.987,
	ANIMATION_PROUD_ROAR: 0.987,
	ANIMATION_PROUD_LOOP: 0.987,
	ANIMATION_WALK: 1.0,
	ANIMATION_JUMP: 0.65,
	ANIMATION_JUMP_SQUAT: 0.556,
	ANIMATION_CROUCH: 0.556,
	ANIMATION_SPIN: 0.3,
	ANIMATION_UPPERCUT: 0.39,
	ANIMATION_WALL_SLIDE: 0.38,
	ANIMATION_WALL_JUMP: 0.687,
	ANIMATION_LONG_JUMP: 0.687,
	ANIMATION_CHARGE: 1.0,
	ANIMATION_HEAVY_AERIAL: 0.39,
	ANIMATION_FALL: 0.65,
	ANIMATION_DASH: 0.64,
	ANIMATION_LIGHT_HIT: 1.0,
	ANIMATION_LIGHT_HIT_2: 1.0,
	ANIMATION_LIGHT_FINISHER: 1.0,
	ANIMATION_KICK_ONE: 1.0,
	ANIMATION_KICK_TWO: 1.0,
	ANIMATION_ROAR: 0.384,
	ANIMATION_ROAR_HOLD: 0.384,
	ANIMATION_AERIAL_STALL: 0.42,
	ANIMATION_MANTLE: 0.74,
	ANIMATION_WALLRIDE: 0.95,
	ANIMATION_KNIFE_THROW: 1.0,
	ANIMATION_GROUND_HEAVY: 0.65,
	ANIMATION_HEAVY_LANDING: 0.556,
	ANIMATION_SPRINT: 1.0,
	ANIMATION_BACKFLIP: 0.38,
	ANIMATION_FRONTFLIP: 0.3,
	ANIMATION_SPRINT_BRAKE: 0.514,
	ANIMATION_BRAKE_RECOVER: 0.514,
}

# Flips: el frontflip da la vuelta en todo el vuelo; el backflip, un poco más rápido (y luego aerial
# stall). Desde el 2º flip seguido, cada giro va más rápido. Al acabar la vuelta, aerial stall.
const FRONTFLIP_SPIN_FRACTION := 1.0
const BACKFLIP_SPIN_FRACTION := 0.85
const CHAINED_FLIP_SPIN := 0.65
# Rugido: el grito se ve al menos este tiempo antes de pasar a la guardia.
const ROAR_SHOUT_TIME := 0.3
# Intermedio al terminar de frenar y rugido al entrar en la pose orgullosa.
const BRAKE_RECOVER_TIME := 0.2
const PROUD_ROAR_TIME := 0.7
const PROUD_FPS := 4.0
const PROUD_WAVE_COLOR := Color(0.62, 0.95, 0.6)
# Verde de las brasas y la onda del aterrizaje del picado.
const LANDING_JADE := Color(0.3, 0.95, 0.55)

# Uppercut: cuánto por delante de Viridy y como mínimo cuánto más arriba deja al enemigo, cuánto tarda
# en subir y cuánto flota.
const UPPERCUT_LAUNCH_AHEAD := 46.0
const UPPERCUT_LAUNCH_HEIGHT := 200.0
const UPPERCUT_LAUNCH_RISE := 0.42
const UPPERCUT_LAUNCH_HANG := 0.4

# Buffer de combate: un ataque pulsado cuando aún no puede salir se guarda este tiempo y sale en
# cuanto pueda (p. ej. el pesado durante el giro sale al abrirse su ventana de cancelación).
const COMBO_BUFFER_TIME := 0.3
# Tras el uppercut, en el aire, el pesado o el ataque lo cancelan sin esperar al enfriamiento.
const UPPERCUT_CHAIN_WINDOW := 0.45

const ATTACK_NONE := 0
const ATTACK_SLASH := 1
const ATTACK_GROUND_CHARGED := 2
const ATTACK_HEAVY := 3
const ATTACK_SPIN := 4
const ATTACK_LIGHT_CHARGED_AIR := 5
const ATTACK_HEAVY_GROUND := 6
const ATTACK_UPPERCUT := 7

const HEAVY_ARC := 0
const HEAVY_DIAGONAL := 1
const HEAVY_DIVE := 2

const DAMAGE_SLASH := 1
const DAMAGE_SLASH_FINISHER := 2
const DAMAGE_GROUND_CHARGED := 3
const DAMAGE_HEAVY := 2
const DAMAGE_SPIN := 2
const DAMAGE_LIGHT_CHARGED_AIR := 3
const DAMAGE_HEAVY_GROUND := 3
const DAMAGE_UPPERCUT := 3

@export var max_speed := 400.0
# Velocidad horizontal que se puede ganar en el aire con el stick (la de antes de subir la de caminar).
@export var air_max_speed := 320.0
@export var ground_acceleration := 2200.0
@export var air_acceleration := 1400.0
@export var ground_friction := 2600.0
@export var air_friction := 900.0
@export var jump_velocity := -560.0
@export var full_hop_scale := 1.25
@export var jump_cut_velocity := -220.0
@export var max_air_jumps := 1
@export var gravity := 1500.0
@export var fall_gravity_multiplier := 1.45
@export var max_fall_speed := 980.0
@export var wall_slide_speed := 120.0
@export var wall_jump_horizontal_speed := 440.0
@export var wall_jump_vertical_speed := -560.0
@export var wall_jump_control_lock_time := 0.07
@export var wall_jump_animation_duration := 0.18
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.14
@export var attack_duration := 0.16
@export var attack_cooldown := 0.22
@export var attack_move_multiplier := 0.7
@export var claw_arc_center := Vector2(4.0, 0.0)
@export var claw_inner_radius := 24.0
@export var claw_outer_radius := 60.0
@export var claw_start_angle_degrees := -80.0
@export var claw_end_angle_degrees := 65.0
@export var charged_attack_cooldown := 0.5
@export var dash_attack_cooldown := 0.38
# El ataque en carrera (dash attack) no se puede repetir hasta pasado este tiempo desde que empezó.
@export var running_attack_cooldown := 0.95
@export var charged_ground_duration := 0.22
@export var charged_ground_lunge_speed := 980.0
@export var charged_ground_end_speed := 260.0
@export var charged_ground_jump_cancel_velocity := -540.0
@export var charged_air_forward_speed := 260.0
@export var charged_air_forward_drift := 220.0
@export var charged_air_drag := 1400.0
@export var heavy_attack_rise_gravity_multiplier := 2.1
@export var heavy_attack_fall_gravity_multiplier := 3.2
@export var heavy_attack_max_fall_speed := 1720.0
@export var heavy_attack_start_upward_speed := -330.0
@export var heavy_attack_arc_radius_x := 28.0
@export var heavy_attack_arc_radius_y := 42.0
# Trayectoria del heavy aéreo según la dirección al empezarlo (después ya no se cambia):
# sin input, el arco de siempre; abajo + adelante, diagonal hacia adelante y abajo; solo abajo, en picado.
# Diagonal a 45°: velocidad por eje al empezar, aceleración y tope (cae más rápido que el arco).
@export var heavy_diagonal_start_speed := 900.0
@export var heavy_diagonal_acceleration := 4000.0
@export var heavy_diagonal_max_speed := 1500.0
@export var heavy_dive_speed := 2000.0
# Lo rápido que la velocidad se ajusta a la trayectoria elegida (px/s²).
@export var heavy_steer_acceleration := 9000.0
@export var charged_air_bounce_back_speed := 220.0
@export var heavy_bounce_vertical_ratio := 0.8
# El rebote del heavy en picado sube más.
@export var heavy_dive_bounce_ratio := 1.35
# Al conectar un ligero en el aire: casi suspendida a la altura del golpe (solo un leve ascenso).
@export var light_hit_air_boost := -40.0
@export var light_combo_window := 0.3
@export var light_finisher_duration := 0.22
@export var light_finisher_cooldown := 0.38
@export var light_finisher_scale := 1.55
@export var light_hit_scale := 1.3
@export var spin_attack_duration := 0.34
@export var spin_launch_speed := 1240.0
@export var spin_launch_boost := 220.0
@export var spin_heavy_cancel_window := 0.12
@export var light_uppercut_duration := 0.24
@export var light_uppercut_velocity := -980.0
@export var light_uppercut_forward_speed := 260.0
@export var ground_heavy_duration := 0.14
@export var ground_heavy_speed := 1240.0
@export var ground_heavy_end_speed := 320.0
@export var ground_heavy_reuse_cooldown := 1.0
@export var heavy_ground_impact_slide_speed := 210.0
@export var heavy_ground_impact_wave_duration := 0.2
@export var dash_speed := 760.0
@export var dash_duration := 0.14
@export var dash_cooldown := 0.42
@export var dash_end_speed := 230.0
@export var sprint_speed := 560.0
@export var sprint_turn_duration := 0.28
@export var sprint_brake_deceleration := 2600.0
@export var long_jump_squat_duration := 0.0
@export var long_jump_horizontal_speed := 680.0
# Cada aterrizaje encadenado suma velocidad hasta romper la cadena.
@export var bunnyhop_speed_gain := 60.0
@export var long_jump_vertical_speed := -500.0
@export var long_jump_chain_window := 0.12
@export var max_health := 100
@export var hitstop_light := 0.05
@export var hitstop_heavy := 0.09
@export var hitstop_deflect := 0.16
# La lanza del riposte sale a esta velocidad multiplicada.
@export var knife_running_multiplier := 2.0
@export var mantle_max_height := 44.0
@export var mantle_forward := 14.0
@export var mantle_duration := 0.14
@export var roar_explosive_duration := 0.16
# Riposte: tras un parry o devolver un proyectil, el siguiente heavy o cuchillo lanzado sale potenciado
# (doble daño y cura). Lo que se use primero consume la bonificación.
@export var riposte_duration := 1.5
# El riposte conserva su daño extra; la absorción de Ruby sustituye sus curaciones.
@export var roar_stall_duration := 1.0
@export var roar_lock_duration := 0.25
@export var roar_radius := 46.0
# Parry cuerpo a cuerpo con el radio del aura del rugido (igual que los proyectiles). En false, el parry
# solo ocurre si el golpe llega al cuerpo de Rengar (como era antes).
@export var parry_uses_aura_radius := true
# Quieto este tiempo, Rengar pasa a la pose orgullosa (y el medidor de estilo sube solo).
@export var proud_delay := 4.0
# Con false (Gauntlet) la pausa no ofrece reiniciar desde checkpoint.
@export var respawn_enabled := true
# Bloqueo: un golpe recibido en las frames latentes del shine (sin parry) se bloquea: no quita vida,
# gasta durabilidad y empuja a Rengar (el mismo knockback para todos los ataques, por ahora), sin
# apagar el shine. Durante el empuje solo se puede hacer dash (y correr) o shine; solo un parry lo
# cancela.
# El golpe del shine (frames explosivas) no interrumpe a los enemigos: los empuja y los electrocuta.
@export var shine_push_strength := 600.0
@export var block_knockback := Vector2(640.0, -280.0)
@export var block_stun_time := 0.32
@export var block_stun_friction := 1100.0
# Durabilidad del shine: bloquear y devolver proyectiles la gastan; parrear la recupera. Se recarga
# sola al no usar el shine; si se rompe, no hay shine hasta recargar el mínimo.
@export var shine_max_durability := 100.0
@export var shine_block_cost := 25.0
@export var shine_reflect_cost := 12.0
@export var shine_parry_restore := 20.0
@export var shine_regen_rate := 14.0
@export var shine_regen_delay := 0.9
@export var shine_min_to_use := 35.0
# Perfect devolución (en las frames del parry): no gasta durabilidad y sale con más fuerza.
@export var perfect_reflect_speed := 1.5
const SS_RANK := 5
const SSS_RANK := 6
@export var roar_momentum_keep := 0.15
# En el aire: si el rugido se suelta (o se cancela saltando) dentro de esta ventana desde que empezó
# y se mantiene correr, se recupera la velocidad de carrera que se llevaba. Parrys sin frenar.
@export var roar_air_momentum_grace := 0.4
# El rugido golpea (impacto, destello, hitstop) pero no quita vida.
@export var roar_damage := 0
@export var hurt_invulnerability_time := 1.0
@export var hurt_control_lock_time := 0.25
@export var hurt_knockback := Vector2(380.0, -320.0)
@export var wallride_speed := 430.0
# El wallride sube siempre la misma distancia desde donde tocas la pared, aunque mantengas o sueltes el dash.
@export var wallride_distance := 120.0
@export var wall_dash_distance := 80.0
# Al final del wallride (y en el enganche) el agarre llega más alto: ayuda para no quedarse a un pelo del borde.
@export var wallride_mantle_reach := 64.0
@export var running_wall_cling_time := 0.35
@export var running_wall_cling_slide_speed := 40.0
@export var running_wall_jump_vertical_speed := -620.0
@export var afterimage_interval := 0.06
@export var afterimage_lifetime := 0.42
@export var afterimage_color := Color(0.56, 0.24, 1.0, 1.0)
@export var afterimage_tint := 0.85
@export var afterimage_alpha := 0.7
@export var backflip_horizontal_speed := 520.0
@export var backflip_vertical_speed := -720.0
@export var backflip_chain_window := 0.16

@onready var pivot: Node2D = $Pivot
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var shadow: Sprite2D = $Shadow
@onready var hitbox: Area2D = $Pivot/Hitbox
@onready var hitbox_shape: CollisionShape2D = $Pivot/Hitbox/CollisionShape2D
@onready var claw_hitbox_shape: CollisionPolygon2D = $Pivot/Hitbox/ClawShape
@onready var slash_visual: Polygon2D = $Pivot/SlashVisual
@onready var slash_area_visual: Polygon2D = $Pivot/SlashAreaVisual
@onready var slash_outline: Line2D = $Pivot/SlashOutline
@onready var dash_visual: Polygon2D = $DashVisual
@onready var impact_wave_left: Polygon2D = $ImpactWaveLeft
@onready var impact_wave_right: Polygon2D = $ImpactWaveRight
@onready var impact_wave_left_outline: Line2D = $ImpactWaveLeftOutline
@onready var impact_wave_right_outline: Line2D = $ImpactWaveRightOutline

var facing := 1
var air_jumps_remaining := 0
var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var attack_timer := 0.0
var attack_cooldown_timer := 0.0
var ground_heavy_cooldown_timer := 0.0
var dash_timer := 0.0
# Respiradero de vapor: ventana breve tras el chorro en la que los movimientos pegados al suelo no anulan la subida.
var vent_lift_timer := 0.0
# Jump pad de vapor: sale disparada más rápido y con algo más de gravedad mientras sube, así el lanzamiento
# es seco y alto (≈1.5× la altura del impulso base, en menos tiempo) en vez de una subida lenta y flotante.
const VENT_LAUNCH_SCALE := 1.6
const VENT_RISE_GRAVITY := 1.7
var vent_rising := false
var vent_rise_last_vy := 0.0
var dash_cooldown_timer := 0.0
var dash_direction := 1
var is_sprinting := false
var sprint_direction := 1
var sprint_turn_timer := 0.0
var sprint_turn_direction := 0
var long_jump_squat_timer := 0.0
var long_jump_active := false:
	set(value):
		long_jump_active = value
		if not value:
			screw_flight = false
var long_jump_chain_timer := 0.0
var bunnyhop_bonus := 0.0
var bunnyhop_chain := 0
var backflip_run_direction := 0
var backflip_active := false
var backflip_direction := 0
var backflip_elapsed := 0.0
var backflip_rotation_duration := 0.0
var backflip_chain_timer := 0.0
var frontflip_active := false
var screw_flight := false
var current_health := 0
var light_combo_step := 0
var light_combo_window_timer := 0.0
var light_combo_queued := false
var jump_cut_available := false
var ground_hop_rising := false
var has_knife := true
var pistol_shots := 0
var pistol_ammo := PISTOL_MAGAZINE
# Elementos enemigos sobre Viridy (solo en el Gauntlet, ver player_ailments.gd).
var ailments: Node2D
var combo: Node2D
var thrown_knife: Node2D
var knife_missing_cue: Node2D
var knife_throw_pose_timer := 0.0
var jade_fire_cooldown_timer := 0.0
@export var jade_fire_cooldown := 1.0
var mantle_active := false
var mantle_jump_queued := false
var mantle_entry_speed := 0.0
var mantle_jump_carry := 0.0
var mantle_elapsed := 0.0
var mantle_from := Vector2.ZERO
var mantle_height := 0.0
var mantle_dir := 1
var mantle_keep_sprint := false
var roar_active := false
var roar_focus_paid := false
var roar_elapsed := 0.0
var roar_saved_speed := 0.0
var roar_saved_direction := 0
var roar_saved_long_jump := false
var roar_explosive_timer := 0.0
var roar_stall_timer := 0.0
# El rugido solo hace flotar en el aire una vez: se recupera al tocar el suelo o una pared, o al rebotar
# en un enemigo con el heavy aéreo (sin esto se podía encadenar rugidos para volar sin fin).
var roar_air_stall_available := true
var roar_lock_timer := 0.0
var roar_aura_on := false
var step_fx_timer := 0.0
var wall_slide_fx_timer := 0.0
var wall_slide_fx_counter := 0
var still_time := 0.0
var jump_squat_timer := 0.0
var uppercut_pose_timer := 0.0
var proud_active := false
var proud_roar_timer := 0.0
var proud_cycle_timer := 0.0
var brake_recover_timer := 0.0
# Viene frenando la carrera sin pulsar dirección: mantiene la pose hasta pararse y luego el intermedio.
var brake_pending := false
# Flips seguidos (sin volver a quedarse en el suelo): a partir del 2º giran más rápido.
var flip_streak := 0
var roar_hit_targets: Array = []
var roar_aura: Node2D
var roar_aura_spin := 0.0
var hitstop_end_msec := 0
var riposte_timer := 0.0
var block_stun_timer := 0.0
var shine_durability := 100.0
var shine_broken := false
var shine_idle_time := 0.0
var shine_tint_ratio := -1.0
# Rebotes del heavy aéreo encadenados sin tocar el suelo ("REBOTE x3").
var bounce_chain := 0
var screw_reflecting := false
var dead := false
# Inmovilizada en el suelo por un sabueso: no se mueve ni ataca y los demás pueden pegarle. Machacar el
# ligero la suelta (y por seguridad se suelta sola a los PIN_MAX_TIME s).
const PIN_MAX_TIME := 3.5
var pinned_by: Node2D = null
var pin_mash_left := 0
var pin_time := 0.0
var pin_label: Label
var mane_emitter: CPUParticles2D
var beast_trail: Node2D
var screw_embers: CPUParticles2D
var knife_scrape: Node2D
var death_cinematic: Node
var drop_through_platform: Node = null
var in_water := false
# Velocidad horizontal con la que pisaba el suelo (el impulso que conserva al saltar caminando).
var ground_momentum := 0.0
var water_base := {}
var water_bubble_timer := 0.0
var drop_through_timer := 0.0
var death_spin := 0.0
var death_rest_angle := 0.0
var riposte_attack := false
var hitstop_token := 0
var invulnerability_timer := 0.0
var hurt_lock_timer := 0.0
var wall_cling_timer := 0.0
var wall_embedded := false
const HEAVY_SCRAPE_FX_INTERVAL := 0.04
# Heavy aéreo contra una pared: ya no se clava, raspa la pared hasta el suelo soltando chispas.
var heavy_wall_scraping := false
var heavy_scrape_fx_timer := 0.0
var heavy_scrape_last := Vector2.ZERO
var wallride_active := false
var wallride_risen := 0.0
var wallride_target := 0.0
# Altura desde la que empezó el último salto (suelo o frontflip).
var jump_origin_y := 0.0
# Un wallride por salto desde el suelo: entre pared y pared se usa el enganche normal.
var wallride_available := true
# Una trepada manual por salto. Perder el contacto un frame no devuelve la carga.
var wall_dash_ready := true
var dash_jump_buffered := false
var wall_embed_normal := 0
var wall_cling_direction := 0
var frontflip_elapsed := 0.0
var frontflip_rotation_duration := 0.0
var afterimage_timer := 0.0
var afterimage_container: Node2D
var afterimage_material: ShaderMaterial
var afterimage_unstoppable_material: ShaderMaterial
# Estado imparable de Ferocity y haciendo algo con afterimage: brilla como el speed booster.
var unstoppable_glow := false
var wall_jump_lock_timer := 0.0
var wall_jump_animation_timer := 0.0
var wall_contact_direction := 0
var wall_visual_direction := 0
var attack_mode := ATTACK_NONE
# Ataque pulsado durante el dash: sale al terminarlo.
var attack_buffered := false
var combo_buffer: StringName = &""
var combo_buffer_timer := 0.0
var uppercut_chain_timer := 0.0
var charged_light_cancel_timer := 0.0
# Tras el uppercut (y su pose de subida) o al acabar el giro en el aire queda en aerial stall hasta
# aterrizar o hacer otra cosa.
var aerial_stall_pose := false
var running_attack_cooldown_timer := 0.0
var air_uppercut_available := true
var heavy_air_speed := 0.0
var heavy_diagonal_speed := 0.0
var heavy_trajectory := HEAVY_ARC
var heavy_attack_visual_progress := 0.0
var heavy_ground_impact_wave_timer := 0.0
var heavy_landing_pose_timer := 0.0
var attack_targets_hit: Array[Area2D] = []
# H alterna entre los efectos de ataque (por defecto) y las hitboxes de depuración.
var show_hitbox_debug := false
var attack_effects: Node2D
var effect_strokes: Array = []
var claw_slash_sprite: Sprite2D

var slash_base_color := Color(1.0, 1.0, 1.0, 0.0)
var slash_area_base_color := Color(1.0, 1.0, 1.0, 0.0)
var slash_outline_base_color := Color(1.0, 1.0, 1.0, 0.0)
var charge_glow_material: ShaderMaterial
var dash_visual_base_color := Color(1.0, 1.0, 1.0, 0.0)
var impact_wave_base_color := Color(1.0, 1.0, 1.0, 0.0)
var impact_wave_outline_base_color := Color(1.0, 1.0, 1.0, 0.0)

var hitbox_base_position := Vector2.ZERO
var slash_visual_base_position := Vector2.ZERO
var slash_area_base_position := Vector2.ZERO
var slash_outline_base_position := Vector2.ZERO
var impact_wave_left_base_position := Vector2.ZERO
var impact_wave_right_base_position := Vector2.ZERO
var impact_wave_left_outline_base_position := Vector2.ZERO
var impact_wave_right_outline_base_position := Vector2.ZERO
var spawn_position := Vector2.ZERO
var slash_visual_base_polygon := PackedVector2Array()
var slash_area_base_polygon := PackedVector2Array()
var slash_outline_base_points := PackedVector2Array()
var claw_hitbox_polygon := PackedVector2Array()
var claw_finisher_polygon := PackedVector2Array()

func _ready() -> void:
	add_to_group(&"player")
	current_health = max_health
	floor_snap_length = 10.0
	_configure_character_animations()
	charge_glow_material = ShaderMaterial.new()
	charge_glow_material.shader = CHARGE_GLOW_SHADER
	animated_sprite.material = charge_glow_material
	_create_afterimage_container()
	_create_roar_aura()
	# Melena evanescente: detrás del sprite (se dibuja antes que él).
	mane_emitter = MANE_EMITTER_SCRIPT.new()
	add_child(mane_emitter)
	move_child(mane_emitter, animated_sprite.get_index())
	beast_trail = preload("res://beast_trail.gd").new()
	add_child(beast_trail)
	_create_screw_embers()
	wrath = WRATH_SCRIPT.new()
	wrath.name = "WrathOfNature"
	add_child(wrath)
	combo = preload("res://light_combo.gd").new()
	combo.name = "LightCombo"
	add_child(combo)
	knife_scrape = KNIFE_SCRAPE_SCRIPT.new()
	add_child(knife_scrape)
	air_jumps_remaining = _air_jump_capacity()
	slash_base_color = slash_visual.color
	slash_area_base_color = slash_area_visual.color
	slash_outline_base_color = slash_outline.default_color
	dash_visual_base_color = dash_visual.color
	impact_wave_base_color = impact_wave_left.color
	impact_wave_outline_base_color = impact_wave_left_outline.default_color
	hitbox_base_position = hitbox_shape.position
	slash_visual_base_position = slash_visual.position
	slash_area_base_position = slash_area_visual.position
	slash_outline_base_position = slash_outline.position
	slash_visual_base_polygon = slash_visual.polygon
	slash_area_base_polygon = slash_area_visual.polygon
	slash_outline_base_points = slash_outline.points
	claw_hitbox_polygon = _build_claw_arc_polygon(claw_start_angle_degrees, claw_end_angle_degrees, 0.35, light_hit_scale)
	claw_finisher_polygon = _build_claw_arc_polygon(claw_start_angle_degrees - 15.0, claw_end_angle_degrees + 15.0, 0.35, light_finisher_scale, LIGHT_FINISHER_CENTER_OFFSET)
	claw_hitbox_shape.polygon = claw_hitbox_polygon
	_create_attack_effects()
	impact_wave_left_base_position = impact_wave_left.position
	impact_wave_right_base_position = impact_wave_right.position
	impact_wave_left_outline_base_position = impact_wave_left_outline.position
	impact_wave_right_outline_base_position = impact_wave_right_outline.position
	spawn_position = global_position
	hitbox.area_entered.connect(_on_hitbox_area_entered)
	_update_facing_visual()
	_set_attack_active(false)
	charge_glow_material.set_shader_parameter("glow_amount", 0.0)
	_set_dash_visual_active(false)
	_set_impact_wave_active(false)
	_update_character_animation()
	shine_durability = shine_max_durability
	_emit_shine_changed.call_deferred()
	RunSession.attach_player.call_deferred(self)
	RunState.attach_player.call_deferred(self)

func _physics_process(delta: float) -> void:
	var wrath_owned_movement: bool = wrath.controls_movement()
	wrath.tick(delta)
	if wrath_owned_movement or wrath.controls_movement():
		return
	if execution_core != null:
		_update_execution(delta)
		return
	if dead:
		_update_death(delta)
		return
	if pinned_by != null:
		_update_pin(delta)
		return
	var was_on_floor: bool = is_on_floor()
	_update_water(delta)
	_update_wall_state()
	_update_timers(delta)
	combo.tick(delta)
	var move_input: float = wrath.movement_axis(Input.get_axis("move_left", "move_right"))
	_interrupt_execution_air_exit()

	if was_on_floor:
		execution_air_boost_active = false
		coyote_timer = coyote_time
		air_jumps_remaining = _air_jump_capacity()
		air_uppercut_available = true
	var air_jumps_before: int = air_jumps_remaining

	if Input.is_action_just_pressed("toggle_hitbox_visuals"):
		toggle_hitbox_debug()

	if Input.is_action_just_pressed("heavy_attack") and wrath.begin_aim():
		return

	if Input.is_action_just_pressed("roar"):
		_start_roar()

	var stunned: bool = block_stun_timer > 0.0
	_update_drop_through(delta)
	if Input.is_action_just_pressed("jump") and not stunned:
		if mantle_active:
			mantle_jump_queued = true
		elif Input.is_action_pressed("move_down") and _try_drop_through():
			pass
		elif roar_active:
			# El rugido solo se cancela saltando.
			_try_roar_jump_cancel()
		elif attack_mode == ATTACK_GROUND_CHARGED or attack_mode == ATTACK_LIGHT_CHARGED_AIR:
			_start_spin_attack()
		elif attack_mode == ATTACK_SPIN or screw_flight:
			# Solo una pulsación nueva en el aire; nunca dejarla pendiente para el aterrizaje.
			if not is_on_floor() and air_jumps_remaining > 0:
				if attack_mode == ATTACK_SPIN:
					_cancel_attack_for_chain()
					_continue_screw_flight()
				_perform_frontflip()
		elif attack_mode == ATTACK_UPPERCUT:
			# El salto bloqueado no debe dispararse al terminar el golpe.
			pass
		elif _try_start_running_wall_jump():
			pass
		elif _try_start_backflip_chain(move_input):
			pass
		elif _try_start_backflip_air_jump(move_input):
			pass
		elif _try_start_long_jump_chain(move_input):
			pass
		elif _try_start_frontflip(move_input):
			pass
		elif _try_start_sprint_jump(move_input):
			pass
		else:
			jump_buffer_timer = jump_buffer_time
			if dash_timer > 0.0:
				# Durante el dash el salto se guarda y sale al terminar (salto largo si sigue corriendo).
				dash_jump_buffered = true

	# Todas las armas disparan al soltar LT (light_combo.gd); la lanza se recupera pulsándolo otra vez.

	if Input.is_action_just_pressed("attack") and not _blocks_actions():
		if combo.aim:
			pass
		elif _in_uppercut_chain():
			_request_combat_action(&"attack")
		else:
			_on_attack_input()

	if Input.is_action_just_pressed("heavy_attack") and not combo.aim:
		# Tras un parry, el pesado cancela el rugido para contraatacar al instante.
		if roar_active and riposte_timer > 0.0:
			_end_roar()
		if not _blocks_actions():
			_request_combat_action(&"uppercut" if Input.is_action_pressed("move_up") else &"heavy")

	if combo_buffer != &"" and not _blocks_actions() and _try_combat_action(combo_buffer):
		combo_buffer = &""

	if Input.is_action_just_pressed("dash") and not combo.blocks_dash():
		if roar_active and dash_cooldown_timer <= 0.0:
			# El bloqueo del rugido se cancela con salto o con dash.
			_end_roar()
		# El dash también saca del empuje de un bloqueo.
		if not roar_active and not mantle_active:
			_start_dash()

	if Input.is_action_just_released("dash") and dash_timer <= 0.0:
		_stop_sprint()

	if move_input != 0.0 and not _locks_facing() and not stunned:
		facing = 1 if move_input > 0.0 else -1
		_update_facing_visual()

	_try_backflip_instant_run(move_input)

	if roar_active:
		if roar_explosive_timer > 0.0:
			_roar_explosive_hits()
		else:
			# Al soltar A el aura se apaga; tras un bloqueo breve Rengar queda libre
			# (saltar o hacer dash lo cancela antes).
			roar_aura_on = roar_aura_on and Input.is_action_pressed("roar")
			if not roar_aura_on and roar_lock_timer <= 0.0:
				_end_roar()
				_resume_roar_momentum()
	_update_roar_aura()

	# Solo el movimiento normal conserva el arco del salto de suelo.
	var was_ground_hop_rising := ground_hop_rising
	ground_hop_rising = false
	if combo.active:
		combo.apply_movement(delta, move_input)
	elif mantle_active:
		_apply_mantle(delta)
	elif block_stun_timer > 0.0 and dash_timer <= 0.0:
		_apply_block_stun_movement(delta)
	elif roar_active:
		_apply_roar_movement(delta)
	elif dash_timer > 0.0:
		_apply_dash_movement()
	elif attack_mode == ATTACK_GROUND_CHARGED:
		_apply_ground_charged_movement()
	elif attack_mode == ATTACK_HEAVY:
		_apply_heavy_attack_movement(delta)
	elif attack_mode == ATTACK_HEAVY_GROUND:
		_apply_ground_heavy_movement()
	elif attack_mode == ATTACK_LIGHT_CHARGED_AIR:
		_apply_light_charged_air_movement()
	elif attack_mode == ATTACK_SPIN:
		_apply_spin_attack_movement(delta)
	elif attack_mode == ATTACK_UPPERCUT:
		_apply_uppercut_movement(delta)
	elif wall_embedded:
		_apply_wall_embedded_movement(move_input)
	elif wallride_active:
		_apply_wallride(delta)
	elif wall_cling_timer > 0.0:
		_apply_running_wall_cling_movement(delta)
	elif _uses_sprint_movement():
		_apply_sprint_movement(move_input, delta)
	else:
		ground_hop_rising = was_ground_hop_rising and not in_water
		_apply_gravity(delta)
		_consume_jump_buffer()
		_apply_horizontal_movement(move_input, delta)

	_update_execution_air_exit()
	_update_attack_animation()
	_destroy_projectiles_with_attack()
	_update_stampede()
	_update_riposte_visual()
	_update_dash_visual()
	_update_impact_wave_visual()
	var fall_speed: float = velocity.y
	var feet_before := global_position
	var approach_speed := velocity.x
	var ailment_slow: float = ailments.movement_scale() if ailments != null else 1.0
	velocity.x *= ailment_slow
	move_and_slide()
	velocity.x /= ailment_slow
	if not was_on_floor and fall_speed > 90.0 and Upgrades.has("stomp_step") and not _is_attack_active() and dash_timer <= 0.0:
		if _try_stomp_step(feet_before):
			return
	_update_wall_state()
	_refresh_attack_hits()
	if execution_core != null:
		return

	if attack_mode == ATTACK_HEAVY and is_on_floor():
		_land_heavy_attack_on_floor()
	elif attack_mode == ATTACK_HEAVY and is_on_wall():
		_scrape_heavy_attack_on_wall(delta)

	_try_start_mantle(move_input, approach_speed)

	# El ataque en carrera aéreo (y su giro) contra una pared, manteniendo correr, entra en el wallride
	# sin perder el flow.
	var attack_into_wall: bool = is_on_wall() and not is_on_floor() and _sprint_held() and (attack_mode == ATTACK_LIGHT_CHARGED_AIR or attack_mode == ATTACK_SPIN or attack_mode == ATTACK_UPPERCUT) and int(sign(get_wall_normal().x)) == -facing
	if attack_into_wall:
		_cancel_attack_for_chain()
	if is_on_wall() and not is_on_floor() and (_uses_sprint_movement() or attack_into_wall):
		long_jump_active = false
		frontflip_active = false
		backflip_active = false
		_stop_sprint()
		if _sprint_held() and not _is_attack_active():
			if wallride_available:
				_start_wallride()
			else:
				_start_running_wall_cling()
	elif wall_cling_timer > 0.0 and (is_on_floor() or not is_on_wall() or not _sprint_held()):
		wall_cling_timer = 0.0
	elif wallride_active and (is_on_floor() or not is_on_wall()):
		wallride_active = false

	if is_on_floor():
		wall_recharge_used = false
		frontflip_active = false
		jump_cut_available = false
		ground_hop_rising = false
		wallride_available = true
		wall_dash_ready = true
		bounce_chain = 0
		if long_jump_active:
			_land_long_jump(move_input)
		if backflip_active:
			_land_backflip(move_input)
		if _sprint_held() and dash_timer <= 0.0 and not _is_attack_active() and backflip_chain_timer <= 0.0 and not roar_active and not mantle_active and not combo.blocks_dash():
			if not is_sprinting:
				_start_sprint(_get_sprint_start_direction(move_input))
		elif not _sprint_held():
			_stop_sprint()
		air_jumps_remaining = _air_jump_capacity()
		air_uppercut_available = true
		if jump_buffer_timer > 0.0:
			_consume_jump_buffer()
		if not backflip_active and backflip_chain_timer <= 0.0 and long_jump_chain_timer <= 0.0:
			flip_streak = 0

	if is_on_floor() and not long_jump_active and long_jump_chain_timer <= 0.0:
		bunnyhop_bonus = 0.0
		bunnyhop_chain = 0
	Ferocity.update_airtime(delta, is_on_floor(), is_on_wall() or wallride_active or wall_cling_timer > 0.0 or mantle_active or wall_embedded)
	_update_movement_fx(delta, was_on_floor, air_jumps_before, fall_speed)
	_update_proud(delta, move_input)
	_update_character_animation()
	_update_afterimages(delta)
	_update_hurt_visual()

func _update_proud(delta: float, move_input: float) -> void:
	# Quieto en el suelo un rato (sin moverse, atacar, rugir ni pulsar nada): pose orgullosa, y mientras
	# dura el medidor de estilo sube solo.
	var available: bool = is_on_floor() and velocity.length() < 5.0 and move_input == 0.0 and not _is_attack_active() \
		and not roar_active and not mantle_active and dash_timer <= 0.0 and block_stun_timer <= 0.0 \
		and hurt_lock_timer <= 0.0
	var still := available and (not Input.is_anything_pressed() or Input.is_action_pressed("taunt"))
	still_time = still_time + delta if still else 0.0
	if available and Input.is_action_just_pressed("taunt"):
		still_time = proud_delay
	var was_proud: bool = proud_active
	proud_active = still_time >= proud_delay
	if proud_active and not was_proud:
		_start_proud_roar()
	if proud_active:
		Ferocity.add_pride(delta)

func _start_proud_roar() -> void:
	proud_roar_timer = PROUD_ROAR_TIME
	proud_cycle_timer = PROUD_ROAR_TIME + 3.0 / PROUD_FPS
	Fx.roar_wave(get_parent(), global_position + Vector2(facing * 6.0, -40.0), global_position, PROUD_WAVE_COLOR)

func _update_movement_fx(delta: float, was_on_floor: bool, air_jumps_before: int, fall_speed: float) -> void:
	var level := get_parent()
	var feet := global_position
	# Despegue desde el suelo.
	if was_on_floor and not is_on_floor() and velocity.y < -150.0:
		Fx.dust(level, feet, Vector2.UP, 7, 1.4, 1.4)
		Sfx.play("jump")
	# Salto aéreo (doble salto, frontflip, doble backflip...): anillo de aire.
	if not was_on_floor and air_jumps_remaining < air_jumps_before:
		Fx.air_ring(level, feet)
		Sfx.play("air_jump")
	# Aterrizaje desde cierta altura.
	if not was_on_floor and is_on_floor() and fall_speed > 380.0:
		Fx.dust(level, feet, Vector2.LEFT, 4, 1.4, 0.5)
		Fx.dust(level, feet, Vector2.RIGHT, 4, 1.4, 0.5)
		Sfx.play("land", clamp((fall_speed - 380.0) / 150.0, 0.0, 4.0))
	# Deslizándose por la pared (no en el wallrun): polvo y chispitas donde las garras rozan la pared.
	wall_slide_fx_timer = maxf(wall_slide_fx_timer - delta, 0.0)
	if _is_wall_sliding() and not wall_embedded and not wallride_active and velocity.y > 40.0 and wall_slide_fx_timer <= 0.0:
		var side: int = -wall_contact_direction
		var contact := feet + Vector2(side * 13.0, -20.0)
		PixelFx.play(level, "dust", contact, 0.42, [Fx.DUST.darkened(0.35), Fx.DUST, Color(1.0, 0.98, 0.92)], {"rotation": -side * PI * 0.5, "speed": 1.8, "z": 3, "modulate": Color(1, 1, 1, 0.8)})
		wall_slide_fx_counter += 1
		if wall_slide_fx_counter % 3 == 0:
			PixelFx.play(level, "hit_spark", contact + Vector2(0, 6), 0.45, Fx.SILVER, {"rotation": -PI * 0.5, "speed": 1.8, "z": 4})
		wall_slide_fx_timer = 0.08
	# Pasos y derrape al frenar.
	step_fx_timer = max(step_fx_timer - delta, 0.0)
	if not is_on_floor() or abs(velocity.x) <= 60.0 or step_fx_timer > 0.0:
		return
	var moving_dir: float = sign(velocity.x)
	if is_sprinting and sprint_turn_timer > 0.0:
		Fx.dust(level, feet + Vector2(moving_dir * 8.0, 0.0), Vector2(moving_dir, -0.4), 3, 1.3, 0.4)
		step_fx_timer = 0.04
	elif not _is_attack_active():
		Fx.dust(level, feet - Vector2(moving_dir * 6.0, 0.0), Vector2(-moving_dir, -0.5), 3, 1.0, 0.5)
		step_fx_timer = 0.12 if is_sprinting else 0.26
		Sfx.play("step", 0.0, 1.15 if is_sprinting else 1.0)

func _spawn_walljump_fx(away_direction: int) -> void:
	wall_dash_ready = true
	var point := global_position + Vector2(-away_direction * 10.0, -12.0)
	Fx.dust(get_parent(), point, Vector2(away_direction, -0.3), 8, 1.3, 0.8)
	Sfx.play("wall_jump")

func _configure_character_animations() -> void:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	# De pie: 4 frames respirando (ida y vuelta). Orgulloso: 8 frames en 2 filas, también respirando.
	_add_grid_animation(frames, ANIMATION_IDLE, STANDING_SHEET, Vector2(543, 724), 616, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(2, 0), Vector2i(1, 0)], 5.0, true)
	# Orgulloso (hoja normalizada de 768 px): el 1er frame es el rugido de entrada; los otros 3, respirando.
	_add_grid_animation(frames, ANIMATION_PROUD_ROAR, PROUD_SHEET, Vector2(768, 768), 704, [Vector2i(0, 0)], 1.0, false)
	_add_grid_animation(frames, ANIMATION_PROUD, PROUD_SHEET, Vector2(768, 768), 704, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)], PROUD_FPS, false)
	_add_grid_animation(frames, ANIMATION_PROUD_LOOP, PROUD_SHEET, Vector2(768, 768), 704, [Vector2i(2, 0), Vector2i(3, 0)], PROUD_FPS, true)
	_add_arcade_animation(frames, ANIMATION_WALK, WALKING_SHEET, 8, 15.0, true)
	# Salto: el agachado al despegar (pose aparte, está dibujado a otra escala) y los 3 frames del aire.
	_add_region_animation(frames, ANIMATION_JUMP_SQUAT, JUMP_SQUAT_SHEET, [JUMP_SQUAT_REGION], 1.0, false)
	_add_region_animation(frames, ANIMATION_JUMP, JUMP_AIR_SHEET, JUMP_AIR_REGIONS, 10.0, false)
	# El ouroboros se conserva para la ejecución; el screw gira con la pose de frontflip.
	var spin_cell := LIQUID_SPIN_SHEET.get_size() * 0.5
	_add_grid_animation(frames, ANIMATION_RUBY_SPIN, LIQUID_SPIN_SHEET, spin_cell, spin_cell.y, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], 16.0, true)
	_add_single_frame_animation(frames, ANIMATION_SPIN, FRONTFLIP_TEXTURE)
	_add_arcade_animation(frames, ANIMATION_HURT, HURT_SHEET, 3, 12.0, false)
	# Enganchado a la pared (mira hacia una pared a la derecha; ver _update_character_orientation).
	_add_single_frame_animation(frames, ANIMATION_WALL_SLIDE, CLING_WALL_TEXTURE)
	# Salto de pared y salto largo/bunnyhop: el 2º frame de despegar de la pared.
	_add_region_animation(frames, ANIMATION_WALL_JUMP, JUMP_OFF_WALL_SHEET, [JUMP_OFF_WALL_REGION], 1.0, false)
	_add_arcade_animation(frames, ANIMATION_LIGHT_HIT, LIGHT_ONE_SHEET, 4, 25.0, false)
	_add_arcade_animation(frames, ANIMATION_LIGHT_HIT_2, LIGHT_TWO_SHEET, 4, 25.0, false)
	_add_arcade_animation(frames, ANIMATION_LIGHT_FINISHER, LIGHT_THREE_SHEET, 3, 14.0, false)
	_add_arcade_animation(frames, ANIMATION_KICK_ONE, KICK_ONE_SHEET, 6, 14.0, false, Vector2(768, 512))
	_add_arcade_animation(frames, ANIMATION_KICK_TWO, KICK_TWO_SHEET, 6, 14.0, false, Vector2(768, 512))
	# Guardia → rodilla recogida → rodillazo arriba (se sostiene) → baja la pierna.
	_add_arcade_animation(frames, ANIMATION_KNEE, KICK_ONE_SHEET, 5, 14.0, false, Vector2(768, 512), 480.0, [0, 2, 1, 1, 4])
	_add_arcade_animation(frames, ANIMATION_KNIFE_THROW, JAVELIN_THROW_SHEET, 4, 4.0 / JAVELIN_THROW_DURATION, false, Vector2(768, 640), 608.0)
	# Wrath of Nature: la bestia completa, con la cabeza de león abierta al embestir y mordiendo al masticar.
	# Wrath: por el suelo galopa (frames con patas); en el aire o en diagonal, las llamaradas estiradas.
	_add_arcade_animation(frames, ANIMATION_WRATH_GALLOP, WRATH_BEAST_SHEET, 0, 14.0, true, Vector2(768, 512), 512.0, [0, 1, 2, 3])
	_add_arcade_animation(frames, ANIMATION_WRATH_RUSH, WRATH_BEAST_SHEET, 0, 16.0, true, Vector2(768, 512), 512.0, [4, 5, 6])
	_add_arcade_animation(frames, ANIMATION_WRATH_CHEW, WRATH_BEAST_SHEET, 0, 12.0, false, Vector2(768, 512), 512.0, [7, 8, 9, 10])
	# Rugido (shine): el grito durante los frames explosivos y la guardia mientras se mantiene.
	_add_single_frame_animation(frames, ANIMATION_ROAR, ROAR_TEXTURE)
	_add_single_frame_animation(frames, ANIMATION_ROAR_HOLD, ROAR_HOLD_TEXTURE)
	# Aerial stall: la pose tras el giro del frontflip.
	_add_region_animation(frames, ANIMATION_AERIAL_STALL, AERIAL_STALL_NEW, [AERIAL_STALL_REGION], 1.0, false)
	# Mantle: solo el tercer frame de la hoja de trepar, recortado 4 px por lado (centrado igual) para que
	# no se cuele el borde del cuarto frame.
	_add_region_animation(frames, ANIMATION_MANTLE, MANTLING_SHEET, [Rect2(1090, 0, 535, 600)], 1.0, false)
	# Wallride: Rengar corriendo pared arriba (dibujado de pie, mirando a la pared).
	_add_region_animation(frames, ANIMATION_WALLRIDE, WALLRUN_SHEET, WALLRUN_REGIONS, 14.0, true)
	# Embestida a ras de suelo: la llama de la cabeza crece hacia atrás con las fauces fijas.
	_add_arcade_animation(frames, ANIMATION_GROUND_HEAVY, LIQUID_BEAST_SHEET, 5, 28.0, false, Vector2(768, 512), 512.0)
	# Viridy al aterrizar del dive: agachada, con el cuchillo raspando el suelo (provisional).
	_add_region_animation(frames, ANIMATION_HEAVY_LANDING, JUMP_SQUAT_SHEET, [JUMP_SQUAT_REGION], 1.0, false)
	_add_arcade_animation(frames, ANIMATION_RUBY_CHEW, LIQUID_BEAST_SHEET, 0, 12.0, true, Vector2(768, 512), 512.0, [0, 1])
	_add_region_animation(frames, ANIMATION_UPPERCUT, UPPERCUT_TEXTURE, [UPPERCUT_REGION], 1.0, false)
	_add_arcade_animation(frames, ANIMATION_LIQUID_LAUNCH, LIQUID_BEAST_SHEET, 0, 14.0, false, Vector2(768, 512), 512.0, [3, 4])
	# Ocho claves, con apoyos sostenidos; el período visual sigue siendo 1/3 s.
	_add_arcade_animation(frames, ANIMATION_SPRINT, SPRINTING_NEW_SHEET, 8, 24.0, true)
	for index in [0, 4]:
		frames.set_frame(ANIMATION_SPRINT, index, frames.get_frame_texture(ANIMATION_SPRINT, index), 1.7)
	for index in [1, 2, 5, 6]:
		frames.set_frame(ANIMATION_SPRINT, index, frames.get_frame_texture(ANIMATION_SPRINT, index), 0.65)
	_add_region_animation(frames, ANIMATION_LONG_JUMP, JUMP_OFF_WALL_SHEET, [JUMP_OFF_WALL_REGION], 1.0, false)
	_add_arcade_animation(frames, ANIMATION_CHARGE, DASH_ATTACK_TEXTURE, 4, 18.0, false, Vector2(768, 512))
	_add_arcade_animation(frames, ANIMATION_HEAVY_AERIAL, LIQUID_BEAST_SHEET, 0, 14.0, false, Vector2(768, 512), 512.0, [3, 4])
	# Caída: el último frame del aire.
	_add_region_animation(frames, ANIMATION_FALL, JUMP_AIR_SHEET, [JUMP_AIR_REGIONS[2]], 1.0, false)
	# Dash: una sola pose (viridy_dash.png), con sus colores originales.
	_add_single_frame_animation(frames, ANIMATION_DASH, DASH_TEXTURE)
	_add_region_animation(frames, ANIMATION_BACKFLIP, BACKFLIP_NEW, [BACKFLIP_REGION], 1.0, false)
	# Frontflip: la pose encogida, que gira entera (ver _update_character_orientation).
	_add_single_frame_animation(frames, ANIMATION_FRONTFLIP, FRONTFLIP_TEXTURE)
	# Frenando la carrera, y el intermedio al acabar de frenar.
	_add_single_frame_animation(frames, ANIMATION_SPRINT_BRAKE, BRAKE_TEXTURE)
	_add_single_frame_animation(frames, ANIMATION_BRAKE_RECOVER, BRAKE_RECOVER_TEXTURE)
	animated_sprite.sprite_frames = frames
	frames.add_animation(ANIMATION_CROUCH)
	frames.add_frame(ANIMATION_CROUCH, frames.get_frame_texture(ANIMATION_JUMP_SQUAT, 0))
	frames.set_animation_speed(ANIMATION_CROUCH, 1.0)
	frames.set_animation_loop(ANIMATION_CROUCH, false)
	animated_sprite.frame_changed.connect(_on_character_frame_changed)
	animated_sprite.scale = Vector2.ONE * CHARACTER_VISUAL_SCALE

func _add_arcade_animation(frames: SpriteFrames, animation_name: StringName, texture: Texture2D, count: int, fps: float, loops: bool, cell := Vector2(512, 512), crop_height := 480.0, order: Array[int] = []) -> void:
	var cells: Array = []
	if order.is_empty():
		for index in range(count):
			cells.append(Vector2i(index, 0))
	else:
		for index in order:
			cells.append(Vector2i(index, 0))
	_add_grid_animation(frames, animation_name, texture, cell, crop_height, cells, fps, loops)

func _add_single_frame_animation(frames: SpriteFrames, animation_name: StringName, texture: Texture2D) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, 1.0)
	frames.set_animation_loop(animation_name, false)
	frames.add_frame(animation_name, texture)

func _add_sheet_animation(
	frames: SpriteFrames,
	animation_name: StringName,
	texture: Texture2D,
	columns: int,
	fps: float,
	loops: bool,
	frame_order: Array[int] = []
) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, loops)
	var frame_width: float = texture.get_width() / float(columns)
	var indexes: Array[int] = frame_order
	if indexes.is_empty():
		for index in range(columns):
			indexes.append(index)
	for index in indexes:
		var atlas_frame := AtlasTexture.new()
		atlas_frame.atlas = texture
		atlas_frame.region = Rect2(frame_width * index, 0.0, frame_width, texture.get_height())
		atlas_frame.filter_clip = true
		frames.add_frame(animation_name, atlas_frame)

func _add_grid_animation(frames: SpriteFrames, animation_name: StringName, texture: Texture2D, cell: Vector2, crop_height: float, cells: Array, fps: float, loops: bool) -> void:
	# Hoja en cuadrícula: cada frame es una celda (columna, fila) recortada abajo a la altura de los pies,
	# para que al alinear por la base del frame los pies queden en el suelo.
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, loops)
	for coords in cells:
		var atlas_frame := AtlasTexture.new()
		atlas_frame.atlas = texture
		atlas_frame.region = Rect2(cell.x * coords.x, cell.y * coords.y, cell.x, crop_height)
		atlas_frame.filter_clip = true
		frames.add_frame(animation_name, atlas_frame)

func _add_region_animation(frames: SpriteFrames, animation_name: StringName, texture: Texture2D, regions: Array, fps: float, loops: bool) -> void:
	# Frames con regiones a medida (todas de la misma altura, con los pies en el borde de abajo).
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, loops)
	for region in regions:
		var atlas_frame := AtlasTexture.new()
		atlas_frame.atlas = texture
		atlas_frame.region = region
		atlas_frame.filter_clip = true
		frames.add_frame(animation_name, atlas_frame)

func _add_padded_animation(frames: SpriteFrames, animation_name: StringName, texture: Texture2D, canvas: Vector2, regions: Array, fps: float, loops: bool, append: bool = false) -> void:
	# Atlas con márgenes: celdas exportadas irregulares comparten escala y apoyo sin modificar el PNG.
	if not append:
		frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, loops)
	for region in regions:
		var frame := AtlasTexture.new()
		frame.atlas = texture
		frame.region = region
		frame.margin = Rect2(Vector2((canvas.x - region.size.x) * 0.5, canvas.y - region.size.y), canvas - region.size)
		frame.filter_clip = true
		frames.add_frame(animation_name, frame)

func _update_character_animation() -> void:
	if wrath != null and wrath.uses_beast():
		wrath._pose()
		return
	var next_animation: StringName
	if not is_on_floor():
		brake_pending = false
	# El aerial stall del uppercut se corta al aterrizar o al pasar a cualquier otra cosa.
	if aerial_stall_pose and (is_on_floor() or roar_active or mantle_active or wallride_active or wall_cling_timer > 0.0 \
			or wall_embedded or dash_timer > 0.0 or frontflip_active or backflip_active or long_jump_active \
			or (attack_mode != ATTACK_NONE and attack_mode != ATTACK_UPPERCUT)):
		aerial_stall_pose = false
	if hurt_lock_timer > 0.0:
		next_animation = ANIMATION_HURT
	elif roar_active:
		# El grito durante los frames explosivos (y un mínimo para que se vea); luego la guardia.
		var shouting: bool = roar_explosive_timer > 0.0 or roar_elapsed < ROAR_SHOUT_TIME
		next_animation = ANIMATION_ROAR if shouting else ANIMATION_ROAR_HOLD
	elif mantle_active:
		next_animation = ANIMATION_MANTLE
	elif wallride_active:
		next_animation = ANIMATION_WALLRIDE
	elif attack_mode == ATTACK_SPIN:
		next_animation = ANIMATION_SPIN
	elif attack_mode == ATTACK_UPPERCUT:
		next_animation = ANIMATION_UPPERCUT
	elif attack_mode == ATTACK_HEAVY:
		next_animation = ANIMATION_HEAVY_AERIAL
	elif attack_mode == ATTACK_HEAVY_GROUND:
		next_animation = ANIMATION_GROUND_HEAVY
	elif attack_mode == ATTACK_SLASH:
		next_animation = _get_light_hit_animation()
	elif dash_timer > 0.0:
		next_animation = ANIMATION_DASH
	elif knife_throw_pose_timer > 0.0:
		next_animation = ANIMATION_KNIFE_THROW
	elif _is_attack_active():
		next_animation = ANIMATION_CHARGE
	elif heavy_morph_recovery_timer > 0.0 and is_on_floor():
		next_animation = ANIMATION_RUBY_CHEW
	elif backflip_active:
		next_animation = ANIMATION_BACKFLIP if backflip_elapsed < backflip_rotation_duration else ANIMATION_AERIAL_STALL
	elif frontflip_active:
		# Tras la vuelta, el aerial stall hasta aterrizar.
		if execution_air_exit == ExecutionAirExit.UPPERCUT_RISE:
			next_animation = ANIMATION_UPPERCUT
		elif execution_air_exit == ExecutionAirExit.LAUNCH:
			next_animation = ANIMATION_LIQUID_LAUNCH
		elif frontflip_elapsed < frontflip_rotation_duration:
			next_animation = ANIMATION_FRONTFLIP
		else:
			next_animation = ANIMATION_AERIAL_STALL
	elif screw_flight:
		next_animation = ANIMATION_AERIAL_STALL
	elif wall_embedded:
		next_animation = ANIMATION_WALL_SLIDE
	elif wall_jump_animation_timer > 0.0 and not is_on_floor():
		next_animation = ANIMATION_WALL_JUMP
	elif _is_wall_sliding():
		next_animation = ANIMATION_WALL_SLIDE
	elif long_jump_squat_timer > 0.0 or long_jump_active:
		next_animation = ANIMATION_LONG_JUMP
	elif jump_squat_timer > 0.0:
		next_animation = ANIMATION_JUMP_SQUAT
	elif uppercut_pose_timer > 0.0 and not is_on_floor() and velocity.y < 0.0:
		# Tras el golpe del uppercut se mantiene la pose mientras sube.
		next_animation = ANIMATION_UPPERCUT
	elif aerial_stall_pose and attack_mode == ATTACK_NONE and not is_on_floor():
		next_animation = ANIMATION_AERIAL_STALL
	elif not is_on_floor():
		# Bajando de un salto normal (sin carrera) usa la pose del aerial stall; con la carrera, la de caída.
		var running_jump: bool = is_sprinting or absf(velocity.x) > max_speed + 20.0
		if velocity.y > 0.0:
			next_animation = ANIMATION_FALL if running_jump else ANIMATION_AERIAL_STALL
		else:
			next_animation = ANIMATION_JUMP
	elif heavy_landing_pose_timer > 0.0:
		# Al aterrizar el heavy aéreo, la bestia cierra la mordida un instante.
		next_animation = ANIMATION_HEAVY_LANDING
	elif is_crouching():
		next_animation = ANIMATION_CROUCH
	elif backflip_run_direction != 0:
		next_animation = ANIMATION_SPRINT_BRAKE
	elif is_sprinting and sprint_turn_timer > 0.0:
		next_animation = ANIMATION_SPRINT_BRAKE
	elif is_sprinting:
		next_animation = ANIMATION_SPRINT
	elif _is_braking():
		brake_pending = true
		next_animation = ANIMATION_SPRINT_BRAKE
	elif abs(velocity.x) > 10.0:
		if brake_pending and Input.get_axis("move_left", "move_right") == 0.0:
			next_animation = ANIMATION_SPRINT_BRAKE
		else:
			brake_pending = false
			next_animation = ANIMATION_WALK
	else:
		# Al acabar de frenar, un intermedio antes de quedarse quieto.
		if brake_pending:
			brake_pending = false
			brake_recover_timer = BRAKE_RECOVER_TIME
		if brake_recover_timer > 0.0:
			next_animation = ANIMATION_BRAKE_RECOVER
		elif proud_active:
			if proud_roar_timer > 0.0:
				next_animation = ANIMATION_PROUD_ROAR
			elif proud_cycle_timer > 0.0:
				next_animation = ANIMATION_PROUD
			else:
				next_animation = ANIMATION_PROUD_LOOP
		else:
			next_animation = ANIMATION_IDLE

	if combo.active:
		next_animation = LIGHT_COMBO_ANIMATIONS[combo.step]
	if animated_sprite.animation != next_animation:
		_play_animation_sfx(next_animation)
		animated_sprite.play(next_animation)
	_sync_action_sprite(next_animation)
	_align_character_animation(next_animation)
	_update_character_orientation(next_animation)
	var style_color: Color = Ferocity.style_color()
	mane_emitter.follow(animated_sprite, facing, not dead, style_color)
	screw_embers.emitting = attack_mode == ATTACK_SPIN and not dead
	if screw_embers.emitting:
		_set_screw_embers_color(style_color)
	screw_embers.position = animated_sprite.position
	# La mordida arrastra energía por el suelo durante el deslizamiento.
	var contact: Vector2 = global_position + Vector2(facing * HEAVY_LANDING_CONTACT.x, HEAVY_LANDING_CONTACT.y)
	if next_animation == ANIMATION_HEAVY_LANDING and not dead:
		if knife_scrape.active:
			knife_scrape.follow(contact)
		else:
			knife_scrape.begin(contact, facing, style_color)
	elif knife_scrape.active:
		knife_scrape.end()
	shadow.visible = is_on_floor()

func _sync_action_sprite(animation_name: StringName) -> void:
	# El reloj de combate manda: más dibujos no añaden startup, recovery ni bloqueos de input.
	var duration := 0.0
	var remaining := attack_timer
	match animation_name:
		ANIMATION_LIGHT_HIT, ANIMATION_LIGHT_HIT_2, ANIMATION_LIGHT_FINISHER, ANIMATION_KICK_ONE, ANIMATION_KICK_TWO, ANIMATION_KNEE:
			duration = _get_light_attack_duration()
		ANIMATION_CHARGE:
			duration = charged_ground_duration
		ANIMATION_GROUND_HEAVY:
			duration = ground_heavy_duration
		ANIMATION_SPIN:
			duration = spin_attack_duration
		ANIMATION_KNIFE_THROW:
			duration = JAVELIN_THROW_DURATION
			remaining = knife_throw_pose_timer
		ANIMATION_HURT:
			duration = hurt_control_lock_time
			remaining = hurt_lock_timer
		_:
			return
	var progress := clampf(1.0 - remaining / maxf(duration, 0.001), 0.0, 1.0)
	var count := animated_sprite.sprite_frames.get_frame_count(animation_name)
	var index := mini(int(progress * count), count - 1)
	if count == 6 and combo != null and combo.active:
		# Patadas: cada fase recorre sus propios dibujos (guardia y recogidas, golpe, recuperación y guardia).
		var poses: Array = KICK_FRAMES[combo.phase]
		var phase_progress: float = combo.phase_progress()
		index = poses[mini(int(phase_progress * poses.size()), poses.size() - 1)]
	elif count >= 3 and combo != null and combo.active:
		# El combo ligero marca la pose por fase: anticipación, golpe y recuperación.
		match combo.phase:
			combo.Phase.STARTUP:
				index = 0
			combo.Phase.ACTIVE:
				index = 1 + mini(int(combo.active_progress() * (count - 2)), count - 3)
			combo.Phase.RECOVERY:
				index = count - 1
	elif count == 4:
		# La anticipación cabe en el primer tick; el golpe ya es activo desde ese mismo tick.
		index = 0 if progress < 0.12 else (1 if progress < 0.42 else (2 if progress < 0.72 else 3))
	animated_sprite.pause()
	animated_sprite.set_frame_and_progress(index, 0.0)

func uses_jade_palette(texture: Texture2D) -> bool:
	return texture is AtlasTexture and texture.atlas in JADE_SHEETS

func _create_screw_embers() -> void:
	# Brasas del giro: chispas de fuego verde que saltan del cuerpo y se quedan atrás (en el mundo).
	screw_embers = CPUParticles2D.new()
	screw_embers.emitting = false
	screw_embers.amount = 48
	screw_embers.lifetime = 0.35
	screw_embers.local_coords = false
	screw_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	screw_embers.emission_sphere_radius = 26.0
	screw_embers.direction = Vector2(0, -1)
	screw_embers.spread = 180.0
	screw_embers.gravity = Vector2(0, -90)
	screw_embers.initial_velocity_min = 20.0
	screw_embers.initial_velocity_max = 70.0
	screw_embers.scale_amount_min = 2.0
	screw_embers.scale_amount_max = 4.0
	screw_embers.z_index = 1
	_set_screw_embers_color(Ferocity.style_color())
	add_child(screw_embers)

func _style_fire_palette(color: Color) -> Array[Color]:
	return [color.darkened(0.78), color, color.lerp(Color.WHITE, 0.7)]

func _set_screw_embers_color(color: Color) -> void:
	if screw_embers.color_ramp and screw_embers.color_ramp.get_color(1).is_equal_approx(color):
		return
	var palette: Array[Color] = _style_fire_palette(color)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([palette[2], palette[1], Color(palette[0], 0.0)])
	screw_embers.color_ramp = ramp

func _play_animation_sfx(next_animation: StringName) -> void:
	# Sonidos que empiezan con una animación (en vez de repartirlos por cada mecánica).
	match next_animation:
		ANIMATION_SPRINT_BRAKE:
			Sfx.play("skid")
		ANIMATION_WALLRIDE:
			Sfx.play("wallride")
		ANIMATION_MANTLE, ANIMATION_WALL_SLIDE:
			Sfx.play("grab")
		ANIMATION_DASH:
			Sfx.play("dash")
		ANIMATION_HEAVY_LANDING:
			Sfx.play("heavy_land")
		ANIMATION_PROUD_ROAR:
			Sfx.play("growl")

func _is_braking() -> bool:
	# Frenando la carrera en el suelo: ya no corre pero aún va más rápido que andando.
	return is_on_floor() and not is_sprinting and abs(velocity.x) > max_speed + 15.0

func _update_character_orientation(animation_name: StringName) -> void:
	match animation_name:
		ANIMATION_LIQUID_LAUNCH:
			animated_sprite.rotation = facing * atan2(velocity.y, maxf(absf(velocity.x), 1.0))
		ANIMATION_HEAVY_AERIAL:
			var angle := atan2(maxf(velocity.y, 60.0), maxf(absf(velocity.x), 1.0))
			animated_sprite.rotation = facing * clampf(angle, 0.15, PI * 0.5)
		ANIMATION_BACKFLIP:
			animated_sprite.rotation = _get_flip_rotation(backflip_elapsed, backflip_rotation_duration, -facing)
		ANIMATION_FRONTFLIP:
			animated_sprite.rotation = _get_flip_rotation(frontflip_elapsed, frontflip_rotation_duration, facing)
		ANIMATION_SPIN:
			var spin_elapsed: float = spin_attack_duration - attack_timer if attack_mode == ATTACK_SPIN else 0.0
			animated_sprite.rotation = facing * spin_elapsed * TAU * SCREW_SPIN_TURNS_PER_SECOND
		_:
			animated_sprite.rotation = 0.0
	if animation_name == ANIMATION_WALL_SLIDE:
		# El sprite de enganche mira hacia una pared a la derecha (normal hacia la izquierda).
		animated_sprite.flip_h = wall_visual_direction > 0
		return
	if animation_name == ANIMATION_WALL_JUMP:
		# El frame del salto de pared sale desde una pared a la izquierda, en dirección contraria.
		animated_sprite.flip_h = wall_visual_direction < 0
		return
	animated_sprite.flip_h = facing < 0

func _on_character_frame_changed() -> void:
	# Las dos hojas de carrera tienen resoluciones diferentes: se normaliza al cambiar la pose.
	if animated_sprite.animation == ANIMATION_SPRINT:
		_align_character_animation(ANIMATION_SPRINT)

func _align_character_animation(animation_name: StringName) -> void:
	# La base del frame (sus pies) va en el origen de Rengar: se usa el alto del frame actual.
	var frame: int = animated_sprite.frame if animation_name == ANIMATION_SPRINT and animated_sprite.animation == animation_name else 0
	var texture := animated_sprite.sprite_frames.get_frame_texture(animation_name, frame)
	charge_glow_material.set_shader_parameter("jade_amount", 1.0 if uses_jade_palette(texture) else 0.0)
	var texture_height: float = texture.get_height() if texture else 0.0
	var visual_scale: float = CHARACTER_VISUAL_SCALE * ANIMATION_VISUAL_SCALES.get(animation_name, 1.0)
	animated_sprite.scale = Vector2.ONE * visual_scale
	animated_sprite.position = Vector2(0.0, -texture_height * visual_scale * 0.5)
	if animation_name in ARCADE_ANIMATIONS:
		var layout := arcade_frame_layout(animation_name, texture)
		animated_sprite.scale = layout.get_scale()
		animated_sprite.position = layout.origin
	elif animation_name in [ANIMATION_WRATH_RUSH, ANIMATION_WRATH_GALLOP, ANIMATION_WRATH_CHEW]:
		# La posición la pone wrath_of_nature.gd (patas en el suelo, fauces por delante).
		animated_sprite.scale = Vector2.ONE * wrath.BEAST_WIDTH / texture.get_width()

func arcade_frame_layout(animation_name: StringName, texture: Texture2D) -> Transform2D:
	# También lo usan los fantasmas: los replays guardados pueden tener tamaños de hojas anteriores.
	var factor := CHARACTER_VISUAL_SCALE
	if animation_name == ANIMATION_RUBY_SPIN:
		factor = LIQUID_SPIN_CANVAS_SIZE / texture.get_width()
	elif animation_name in [ANIMATION_HEAVY_AERIAL, ANIMATION_RUBY_CHEW, ANIMATION_LIQUID_LAUNCH, ANIMATION_GROUND_HEAVY]:
		factor = LIQUID_BEAST_CANVAS_SIZE / texture.get_width()
	factor *= ARCADE_SIZE_FIX.get(animation_name, 1.0)
	var offset := Vector2(0, -33.0) if animation_name == ANIMATION_RUBY_SPIN else Vector2(0, -texture.get_height() * factor * 0.5)
	return Transform2D(0.0, Vector2.ONE * factor, 0.0, offset)

func _update_timers(delta: float) -> void:
	jade_fire_cooldown_timer = maxf(jade_fire_cooldown_timer - delta, 0.0)
	heavy_morph_recovery_timer = maxf(heavy_morph_recovery_timer - delta, 0.0)
	if not frontflip_active:
		execution_air_exit = ExecutionAirExit.NONE
	coyote_timer = max(coyote_timer - delta, 0.0)
	jump_buffer_timer = max(jump_buffer_timer - delta, 0.0)
	attack_cooldown_timer = max(attack_cooldown_timer - delta, 0.0)
	running_attack_cooldown_timer = max(running_attack_cooldown_timer - delta, 0.0)
	ground_heavy_cooldown_timer = max(ground_heavy_cooldown_timer - delta, 0.0)
	dash_cooldown_timer = max(dash_cooldown_timer - delta, 0.0)
	wall_jump_lock_timer = max(wall_jump_lock_timer - delta, 0.0)
	wall_jump_animation_timer = max(wall_jump_animation_timer - delta, 0.0)
	wall_cling_timer = max(wall_cling_timer - delta, 0.0)
	invulnerability_timer = max(invulnerability_timer - delta, 0.0)
	knife_throw_pose_timer = max(knife_throw_pose_timer - delta, 0.0)
	roar_explosive_timer = max(roar_explosive_timer - delta, 0.0)
	proud_roar_timer = max(proud_roar_timer - delta, 0.0)
	uppercut_chain_timer = max(uppercut_chain_timer - delta, 0.0)
	execution_chain_timer = max(execution_chain_timer - delta, 0.0)
	if execution_chain_timer <= 0.0:
		execution_chain = 0
	charged_light_cancel_timer = max(charged_light_cancel_timer - delta, 0.0)
	combo_buffer_timer = max(combo_buffer_timer - delta, 0.0)
	if combo_buffer_timer <= 0.0:
		combo_buffer = &""
	proud_cycle_timer = max(proud_cycle_timer - delta, 0.0)
	brake_recover_timer = max(brake_recover_timer - delta, 0.0)
	roar_stall_timer = max(roar_stall_timer - delta, 0.0)
	roar_lock_timer = max(roar_lock_timer - delta, 0.0)
	riposte_timer = max(riposte_timer - delta, 0.0)
	block_stun_timer = max(block_stun_timer - delta, 0.0)
	jump_squat_timer = max(jump_squat_timer - delta, 0.0)
	uppercut_pose_timer = max(uppercut_pose_timer - delta, 0.0)
	_update_shine_durability(delta)
	if light_combo_window_timer > 0.0:
		light_combo_window_timer = max(light_combo_window_timer - delta, 0.0)
		if light_combo_window_timer == 0.0 and attack_mode != ATTACK_SLASH:
			light_combo_step = 0
	hurt_lock_timer = max(hurt_lock_timer - delta, 0.0)
	heavy_ground_impact_wave_timer = max(heavy_ground_impact_wave_timer - delta, 0.0)
	heavy_landing_pose_timer = max(heavy_landing_pose_timer - delta, 0.0)
	backflip_chain_timer = max(backflip_chain_timer - delta, 0.0)
	long_jump_chain_timer = max(long_jump_chain_timer - delta, 0.0)
	if backflip_active:
		backflip_elapsed += delta
	if frontflip_active:
		frontflip_elapsed += delta

	if attack_timer > 0.0:
		attack_timer = max(attack_timer - delta, 0.0)
		if attack_timer == 0.0:
			_end_attack()

	vent_lift_timer = max(vent_lift_timer - delta, 0.0)
	if dash_timer > 0.0:
		dash_timer = max(dash_timer - delta, 0.0)
		if dash_timer == 0.0:
			_end_dash()

	if long_jump_squat_timer > 0.0:
		long_jump_squat_timer = max(long_jump_squat_timer - delta, 0.0)
		if long_jump_squat_timer == 0.0:
			_launch_long_jump()

func _apply_gravity(delta: float) -> void:
	if is_on_floor() and velocity.y >= 0.0:
		velocity.y = 0.0
		return

	var gravity_scale: float = fall_gravity_multiplier if velocity.y > 0.0 else 1.0
	if vent_rising:
		# Termina al empezar a caer o si otro impulso (salto, walljump, ataque) cambió la subida.
		if velocity.y >= 0.0 or velocity.y < vent_rise_last_vy - 5.0 or (is_on_floor() and vent_lift_timer <= 0.0):
			vent_rising = false
	if attack_mode == ATTACK_HEAVY:
		gravity_scale = heavy_attack_fall_gravity_multiplier if velocity.y > 0.0 else heavy_attack_rise_gravity_multiplier
	elif vent_rising:
		gravity_scale = VENT_RISE_GRAVITY
	elif ground_hop_rising:
		if velocity.y >= 0.0:
			ground_hop_rising = false
		elif not Input.is_action_pressed("jump"):
			# Limita el ápice del toque al salto anterior, descontando lo ya subido.
			# El medio paso corrige la integración discreta de la física de Godot.
			var half_step := gravity * delta * 0.5
			var launch_speed := -jump_velocity
			var short_height := launch_speed * (launch_speed + 2.0 * half_step) / (2.0 * gravity)
			var remaining_height := maxf(0.0, short_height - (jump_origin_y - global_position.y))
			var cut_speed := sqrt(2.0 * gravity * remaining_height + half_step * half_step) - half_step
			velocity.y = maxf(move_toward(velocity.y, 0.0, gravity * delta), -cut_speed)
			ground_hop_rising = false
			jump_cut_available = false
			return
		else:
			gravity_scale = full_hop_scale

	var target_fall_speed: float = max_fall_speed
	if _is_wall_sliding():
		target_fall_speed = wall_slide_speed
	elif attack_mode == ATTACK_HEAVY:
		target_fall_speed = heavy_attack_max_fall_speed

	velocity.y = min(velocity.y + gravity * gravity_scale * delta, target_fall_speed)
	if vent_rising:
		vent_rise_last_vy = velocity.y

	if velocity.y >= 0.0:
		jump_cut_available = false
		ground_hop_rising = false
	# Soltar salto solo recorta saltos normales; no frena uppercuts, rebotes ni saltos de carrera.
	if Input.is_action_just_released("jump") and jump_cut_available and velocity.y < jump_cut_velocity and attack_mode != ATTACK_HEAVY and not backflip_active and not long_jump_active:
		velocity.y = jump_cut_velocity
		jump_cut_available = false

func _consume_jump_buffer() -> void:
	if jump_buffer_timer <= 0.0:
		return

	if dash_timer > 0.0 or _uses_sprint_movement() or attack_mode == ATTACK_GROUND_CHARGED or attack_mode == ATTACK_HEAVY or attack_mode == ATTACK_SPIN or attack_mode == ATTACK_LIGHT_CHARGED_AIR or attack_mode == ATTACK_HEAVY_GROUND or attack_mode == ATTACK_UPPERCUT:
		return

	var can_ground_jump: bool = is_on_floor() or coyote_timer > 0.0
	if can_ground_jump:
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		wall_contact_direction = 0
		ground_hop_rising = not in_water
		velocity.y = jump_velocity * full_hop_scale if ground_hop_rising and Input.is_action_pressed("jump") else jump_velocity
		jump_squat_timer = 0.07
		jump_cut_available = true
		jump_origin_y = global_position.y
		return

	if _can_wall_jump():
		ground_hop_rising = false
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		air_jumps_remaining = _air_jump_capacity()
		air_uppercut_available = true
		velocity.x = wall_contact_direction * wall_jump_horizontal_speed
		ground_momentum = 0.0
		velocity.y = wall_jump_vertical_speed
		jump_cut_available = true
		facing = wall_contact_direction
		wall_visual_direction = wall_contact_direction
		wall_jump_lock_timer = wall_jump_control_lock_time
		wall_jump_animation_timer = wall_jump_animation_duration
		_update_facing_visual()
		_try_wall_recharge()
		_spawn_walljump_fx(wall_contact_direction)
		return

	if air_jumps_remaining <= 0:
		return

	jump_buffer_timer = 0.0
	air_jumps_remaining -= 1
	aerial_stall_pose = false
	if velocity.y < jump_velocity and not ground_hop_rising:
		# Ya sube más rápido que un salto (p. ej. tras un uppercut): el doble salto suma un
		# empujón en vez de frenar la subida.
		velocity.y = max(velocity.y + jump_velocity * 0.35, jump_velocity * 1.9)
		jump_cut_available = false
	else:
		# Misma altura que el full hop desde el suelo (impulso ×scale con gravedad ×scale ⇒ altura ×scale).
		velocity.y = jump_velocity * sqrt(full_hop_scale)
		jump_cut_available = true
	ground_hop_rising = false
	animated_sprite.play(ANIMATION_JUMP)

func is_crouching() -> bool:
	return Input.is_action_pressed("move_down") and is_on_floor() and not dead \
		and not _uses_sprint_movement() and not _sprint_held() and not _is_braking() \
		and backflip_run_direction == 0 and dash_timer <= 0.0 and not _is_attack_active() \
		and not _blocks_actions() and hurt_lock_timer <= 0.0 and execution_core == null \
		and heavy_landing_pose_timer <= 0.0 and jump_squat_timer <= 0.0 \
		and velocity.y >= 0.0 and not wrath.controls_movement()

func _apply_horizontal_movement(move_input: float, delta: float) -> void:
	if mantle_jump_carry > 0.0:
		mantle_jump_carry = maxf(mantle_jump_carry - delta, 0.0)
		if not is_on_floor() and hurt_lock_timer <= 0.0 and velocity.x * mantle_dir > 0.0 and move_input * mantle_dir >= 0.0:
			return
		mantle_jump_carry = 0.0
	if backflip_run_direction != 0:
		velocity.x = move_toward(velocity.x, 0.0, sprint_brake_deceleration * delta)
		return
	if wall_jump_lock_timer > 0.0 and not is_on_floor():
		return
	if hurt_lock_timer > 0.0:
		# Tras recibir daño el retroceso manda y solo se frena con la fricción del aire.
		velocity.x = move_toward(velocity.x, 0.0, air_friction * delta)
		return
	if _carrying_uppercut_speed() and velocity.x * move_input >= 0.0 and absf(velocity.x) >= air_max_speed:
		return
	if is_crouching():
		velocity.x = 0.0
		return

	var control_multiplier: float = 1.0
	if attack_mode == ATTACK_SLASH:
		control_multiplier = attack_move_multiplier

	var target_speed: float = move_input * max_speed * control_multiplier
	if is_on_floor():
		ground_momentum = absf(velocity.x)
	else:
		# En el aire manda el control aéreo de siempre (los niveles se diseñaron con él); el impulso de
		# caminar más rápido con el que despegó se conserva mientras siga en esa dirección.
		var air_cap: float = air_max_speed
		if signf(velocity.x) == signf(move_input):
			air_cap = clampf(ground_momentum, air_max_speed, max_speed)
		target_speed = move_input * air_cap * control_multiplier

	if move_input == 0.0:
		var friction: float = ground_friction if is_on_floor() else air_friction
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		return

	var acceleration: float = ground_acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, target_speed, acceleration * delta)

func _try_start_sprint_jump(move_input: float) -> bool:
	if not is_sprinting or (not is_on_floor() and coyote_timer <= 0.0) or _is_attack_active() or dash_timer > 0.0:
		return false

	var input_direction := int(sign(move_input))
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	if input_direction == -sprint_direction:
		# Frenando con el input mantenido hacia atrás: backflip sin girarse.
		facing = sprint_direction
		_update_facing_visual()
		_start_backflip()
	else:
		_start_long_jump_squat()
	return true

func _start_long_jump_squat() -> void:
	bunnyhop_bonus = 0.0
	bunnyhop_chain = 0
	long_jump_squat_timer = long_jump_squat_duration
	long_jump_active = false
	backflip_active = false
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	velocity.y = 0.0
	if long_jump_squat_duration <= 0.0:
		long_jump_squat_timer = 0.0
		_launch_long_jump()

func _launch_long_jump() -> void:
	jump_origin_y = global_position.y
	long_jump_active = true
	long_jump_chain_timer = 0.0
	frontflip_active = false
	backflip_active = false
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	velocity.x = sprint_direction * (long_jump_horizontal_speed + bunnyhop_bonus)
	velocity.y = long_jump_vertical_speed
	facing = sprint_direction
	_update_facing_visual()

func _land_long_jump(move_input: float) -> void:
	long_jump_active = false
	frontflip_active = false
	long_jump_chain_timer = long_jump_chain_window + (0.055 if Upgrades.has("hop_flow") else 0.0)
	if jump_buffer_timer > 0.0:
		_try_start_long_jump_chain(move_input)

func _try_start_long_jump_chain(move_input: float) -> bool:
	# Bunnyhop: saltar justo al aterrizar de un salto largo encadena otro al instante.
	if long_jump_chain_timer <= 0.0 or not is_on_floor() or _is_attack_active() or dash_timer > 0.0:
		return false
	if int(sign(move_input)) == -sprint_direction:
		return false
	long_jump_squat_timer = 0.0
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	bunnyhop_chain += 1
	bunnyhop_bonus += bunnyhop_speed_gain
	_launch_long_jump()
	Stats.add("bunnyhops")
	return true

func _start_backflip() -> void:
	backflip_run_direction = 0
	bunnyhop_bonus = 0.0
	bunnyhop_chain = 0
	Stats.add("backflips")
	# El backflip viaja en contra del facing; el personaje sigue mirando hacia delante.
	backflip_direction = -facing
	sprint_direction = facing
	long_jump_squat_timer = 0.0
	long_jump_active = false
	backflip_active = true
	backflip_elapsed = 0.0
	flip_streak += 1
	backflip_rotation_duration = _get_backflip_airtime() * BACKFLIP_SPIN_FRACTION * _flip_chain_factor()
	backflip_chain_timer = 0.0
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	velocity.x = backflip_direction * backflip_horizontal_speed
	velocity.y = backflip_vertical_speed

func _flip_chain_factor() -> float:
	return CHAINED_FLIP_SPIN if flip_streak >= 2 else 1.0

func _get_backflip_airtime() -> float:
	return _get_flip_airtime(backflip_vertical_speed)

func _get_flip_airtime(vertical_speed: float) -> float:
	# Tiempo en el aire hasta volver a la misma altura, para que la vuelta cuadre con el salto.
	var rise_time: float = -vertical_speed / gravity
	var apex_height: float = vertical_speed * vertical_speed / (2.0 * gravity)
	var fall_time: float = sqrt(2.0 * apex_height / (gravity * fall_gravity_multiplier))
	return max(rise_time + fall_time, 0.01)

func _get_flip_rotation(elapsed: float, duration: float, spin_direction: int) -> float:
	# spin_direction positivo gira en sentido horario (frontflip mirando a la derecha).
	var progress: float = clamp(elapsed / max(duration, 0.01), 0.0, 1.0)
	return spin_direction * TAU * smoothstep(0.0, 1.0, progress)

func _try_start_frontflip(move_input: float) -> bool:
	# Doble salto durante el salto largo (o tras un running walljump): frontflip sin perder la velocidad
	# horizontal; manteniendo la dirección contraria sale un backflip hacia atrás.
	if not long_jump_active or frontflip_active or is_on_floor() or air_jumps_remaining <= 0 or _is_attack_active() or dash_timer > 0.0:
		return false
	# Si va a aterrizar enseguida, se deja el salto en el buffer para encadenar el bunnyhop.
	if velocity.y > 0.0 and test_move(global_transform, velocity * jump_buffer_time):
		return false

	if int(sign(move_input)) == -sprint_direction:
		air_jumps_remaining -= 1
		facing = sprint_direction
		_update_facing_visual()
		_start_backflip()
		return true
	_perform_frontflip()
	return true

func _perform_frontflip() -> void:
	# Salto aéreo en carrera: el mismo frontflip tanto en el salto largo como tras un rebote.
	execution_air_exit = ExecutionAirExit.NONE
	air_jumps_remaining -= 1
	jump_origin_y = global_position.y
	frontflip_active = true
	Stats.add("frontflips")
	frontflip_elapsed = 0.0
	flip_streak += 1
	frontflip_rotation_duration = _get_flip_airtime(jump_velocity) * FRONTFLIP_SPIN_FRACTION * _flip_chain_factor()
	jump_buffer_timer = 0.0
	velocity.y = jump_velocity

func _start_running_wall_cling() -> void:
	# Llegar a una pared con impulso de carrera y correr mantenido engancha sin pulsar hacia ella.
	wall_cling_direction = int(sign(get_wall_normal().x))
	if wall_cling_direction == 0:
		return
	wall_cling_timer = running_wall_cling_time
	wall_contact_direction = wall_cling_direction
	wall_visual_direction = wall_cling_direction
	velocity = Vector2(-wall_cling_direction * 60.0, 0.0)
	if jump_buffer_timer > 0.0:
		_try_start_running_wall_jump()

func _try_wall_dash() -> bool:
	if not _can_wall_jump() or not is_on_wall():
		return false
	# Apuntar hacia fuera siempre permite separarse con un dash normal.
	if signf(Input.get_axis("move_left", "move_right")) == wall_contact_direction:
		return false
	if wallride_active or not wall_dash_ready:
		return true
	if not (_is_wall_sliding() or wall_cling_timer > 0.0 or wall_embedded):
		return false
	if hurt_lock_timer > 0.0 or block_stun_timer > 0.0 or Input.is_action_just_pressed("jump"):
		return true
	wall_dash_ready = false
	wall_embedded = false
	wall_cling_timer = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	jump_cut_available = false
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	_start_wallride(true)
	return true

func _start_wallride(manual := false) -> void:
	# Saltar corriendo contra una pared: sube por ella una distancia fija.
	wall_cling_direction = int(sign(get_wall_normal().x))
	if wall_cling_direction == 0:
		return
	wallride_available = false
	wallride_active = true
	wallride_risen = 0.0
	Ferocity.add("wallride", 9.0, "WALLRIDE")
	wallride_target = wall_dash_distance if manual else wallride_distance
	wall_contact_direction = wall_cling_direction
	wall_visual_direction = wall_cling_direction
	facing = -wall_cling_direction
	_update_facing_visual()
	velocity = Vector2(-wall_cling_direction * 60.0, -wallride_speed)
	if jump_buffer_timer > 0.0:
		_try_start_running_wall_jump()

func _apply_wallride(delta: float) -> void:
	# Frena al acercarse al tope; al llegar queda enganchado como en el running cling.
	var remaining: float = wallride_target - wallride_risen
	var speed: float = wallride_speed * clamp(remaining / 40.0, 0.35, 1.0)
	velocity = Vector2(-wall_cling_direction * 60.0, -speed)
	wallride_risen += speed * delta
	if wallride_risen >= wallride_target:
		wallride_active = false
		wall_cling_timer = running_wall_cling_time
		velocity.y = 0.0

func _apply_running_wall_cling_movement(delta: float) -> void:
	# Empuja contra la pared para seguir en contacto y se desliza muy despacio.
	velocity.x = -wall_cling_direction * 60.0
	velocity.y = move_toward(velocity.y, running_wall_cling_slide_speed, gravity * delta)

func _try_start_running_wall_jump() -> bool:
	if (wall_cling_timer <= 0.0 and not wallride_active) or is_on_floor() or _is_attack_active() or dash_timer > 0.0:
		return false

	wallride_active = false
	# Sale como un salto largo desde la pared: más lejos que el walljump normal y encadenable.
	var direction := wall_cling_direction
	wall_cling_timer = 0.0
	wall_contact_direction = 0
	is_sprinting = true
	sprint_direction = direction
	wall_visual_direction = direction
	wall_jump_animation_timer = wall_jump_animation_duration
	air_jumps_remaining = _air_jump_capacity()
	air_uppercut_available = true
	_launch_long_jump()
	Stats.add("running_walljumps")
	velocity.y = running_wall_jump_vertical_speed
	_try_wall_recharge()
	_spawn_walljump_fx(direction)
	return true

func take_damage(amount: int, source_position: Vector2, attacker: Node = null, element := "") -> void:
	if wrath != null and wrath.invulnerable():
		return
	if execution_core != null:
		return
	if dead:
		return
	if _is_roar_invincible():
		# Frames explosivos del rugido: invencible, y un ataque cuerpo a cuerpo se desvía.
		if attacker and attacker.has_method("on_deflected"):
			attacker.on_deflected(self)
			Stats.add("parries")
			_on_perfect_guard()
			_apply_hitstop(hitstop_deflect)
			# Riposte: durante un instante el siguiente ataque fuerte hace el doble de daño.
			riposte_timer = riposte_duration
			# El parry no gasta durabilidad: la recupera, y saca del empuje de un bloqueo.
			block_stun_timer = 0.0
			_change_shine_durability(shine_parry_restore)
		return
	if _has_sss_iframes():
		return
	if _has_flip_iframes():
		Fx.text(get_parent(), global_position + Vector2(0, -60), "¡ESQUIVA!", Color(0.7, 0.85, 1.0))
		return
	if invulnerability_timer > 0.0 or current_health <= 0:
		return
	if roar_active and attacker != null:
		_block_hit(source_position)
		return
	_end_roar()
	mantle_active = false

	current_health = max(current_health - amount, 0)
	Stats.add("damage_taken", amount)
	if current_health > 0:
		Sfx.play("hurt")
	if attacker and attacker.is_in_group(&"sun"):
		Stats.add("sun_hits_taken")
	health_changed.emit(current_health, max_health)
	if current_health == 0:
		Stats.add("deaths")
		_start_death(source_position, amount)
		return

	if ailments != null:
		ailments.apply(element if element != "" or attacker == null else String(attacker.get_meta(&"element", "")))
	invulnerability_timer = hurt_invulnerability_time
	_camera_kick(0.6)
	if (wrath != null and wrath.is_ready()) or Ferocity.player_hit():
		# Imparable: pierde vida y estilo, pero sigue con lo que estaba haciendo.
		Fx.impact(get_parent(), global_position + Vector2(0, -14), Fx.ROAR, 1.2)
		Fx.text(get_parent(), global_position + Vector2(0, -60), "¡IMPARABLE!", Ferocity.rank_info()["color"])
		return
	# Un aturdimiento elemental de este mismo golpe puede durar más.
	hurt_lock_timer = maxf(hurt_lock_timer, hurt_control_lock_time)
	execution_air_boost_active = false
	execution_air_exit = ExecutionAirExit.NONE
	# Interrumpe cualquier estado de movimiento o ataque y empuja lejos del origen del daño.
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	wall_cling_timer = 0.0
	wall_embedded = false
	wallride_active = false
	if dash_timer > 0.0:
		dash_timer = 0.0
		_set_dash_visual_active(false)
	if _is_attack_active():
		_cancel_attack_for_chain()
	var push_direction: float = sign(global_position.x - source_position.x)
	if push_direction == 0.0:
		push_direction = -facing
	velocity = Vector2(push_direction * hurt_knockback.x, hurt_knockback.y)

func take_element_burn(amount: int) -> void:
	# Quemadura de un enemigo de fuego: no pasa por los i-frames ni puede matar.
	if dead or current_health <= 1:
		return
	current_health = maxi(current_health - amount, 1)
	Stats.add("damage_taken", amount)
	health_changed.emit(current_health, max_health)

func apply_element_stun(seconds: float) -> void:
	# Aturdimiento de los elementos enemigos: bloquea el control como un golpe, sin empujar.
	hurt_lock_timer = maxf(hurt_lock_timer, seconds)
	_stop_sprint()
	velocity.x = 0.0
	if _is_attack_active():
		_cancel_attack_for_chain()

func return_to_checkpoint(amount: int) -> void:
	if wrath != null and wrath.invulnerable():
		return
	if execution_core != null:
		return
	# Espinas del plataformeo final: daño y de vuelta al último checkpoint (sin reiniciar el nivel).
	if dead:
		return
	var from := global_position
	# La lava del sol (amount 0) solo devuelve al checkpoint.
	if amount > 0:
		take_damage(amount, global_position + Vector2(0.0, 40.0))
	if dead:
		return
	_cancel_all_states()
	hurt_lock_timer = 0.0
	global_position = spawn_position
	velocity = Vector2.ZERO
	Fx.puff(get_parent(), from + Vector2(0, -14), Color(0.55, 0.25, 0.55, 0.9))
	Fx.impact(get_parent(), global_position + Vector2(0, -14), Fx.ROAR, 1.0)

func begin_merge() -> void:
	# Final: Rengar deja de responder y queda flotando mientras se funde con el Ruby1.
	_cancel_all_states()
	velocity = Vector2.ZERO
	invulnerability_timer = 999.0
	set_physics_process(false)
	shadow.visible = false
	animated_sprite.rotation = 0.0
	animated_sprite.play(ANIMATION_FALL)
	_align_character_animation(ANIMATION_FALL)
	charge_glow_material.set_shader_parameter("glow_color", Color(1.0, 0.25, 0.3))

# ---------- Muerte

func _start_death(source_position: Vector2, amount: int) -> void:
	release_pin(false)
	combo.cancel()
	wrath.cancel()
	# Sale despedido por el golpe que lo mató: más lejos cuanto más fuerte fue.
	dead = true
	mane_emitter.emitting = false
	Ferocity.reset()
	_cancel_all_states()
	var push_direction: float = sign(global_position.x - source_position.x)
	if push_direction == 0.0:
		push_direction = -facing
	var strength: float = clamp(float(amount), 8.0, 40.0)
	velocity = Vector2(push_direction * (220.0 + strength * 12.0), -(260.0 + strength * 9.0))
	death_spin = push_direction * (10.0 + strength * 0.4)
	death_rest_angle = PI * 0.5 * push_direction
	animated_sprite.modulate = Color(1.0, 0.75, 0.75)
	shadow.visible = false
	# Cinemática: congelado con zoom y negativo, vuelo girando y estallido de fuego verde (death_cinematic.gd).
	if is_instance_valid(death_cinematic):
		death_cinematic.cancel()
	death_cinematic = DEATH_CINEMATIC_SCRIPT.new()
	add_child(death_cinematic)
	died.emit()

func _update_death(delta: float) -> void:
	# Rebota en paredes, techo y suelo; al final queda tirado de lado.
	if not is_on_floor():
		velocity.y = min(velocity.y + gravity * fall_gravity_multiplier * delta, max_fall_speed)
	var before := velocity
	move_and_slide()
	if is_on_wall():
		velocity.x = -before.x * 0.6
		death_spin = -death_spin * 0.8
	if is_on_ceiling():
		velocity.y = abs(before.y) * 0.3
	if is_on_floor():
		if before.y > 160.0:
			velocity.y = -before.y * 0.35
			death_spin *= 0.7
		else:
			velocity.y = 0.0
			velocity.x = move_toward(velocity.x, 0.0, 1700.0 * delta)
			death_spin = move_toward(death_spin, 0.0, 30.0 * delta)
	if abs(velocity.x) < 6.0 and is_on_floor() and abs(death_spin) < 0.5:
		animated_sprite.rotation = lerp_angle(animated_sprite.rotation, death_rest_angle, 10.0 * delta)
	else:
		animated_sprite.rotation += death_spin * delta

# ---------- Agua

func _update_water(delta: float) -> void:
	var zone: Node2D = WATER_ZONE_SCRIPT.at(get_tree(), global_position + Vector2(0, -24))
	var now: bool = zone != null and not dead
	if now != in_water:
		in_water = now
		_apply_water(now)
		# Chapoteo en la superficie al entrar o salir.
		var surface := Vector2(global_position.x, zone.surface_y() if zone != null else global_position.y - 24.0)
		PixelFx.play(get_parent(), "ripples", surface, 0.9, [], {"speed": 1.8, "z": 8})
		Fx.dust(get_parent(), surface, Vector2.UP, 5, 1.0, 1.2)
		Sfx.play("bush_rustle", 0.0, 0.6)
	if not in_water:
		return
	# Estela de burbujas mientras se mueve bajo el agua.
	water_bubble_timer -= delta
	if water_bubble_timer <= 0.0 and (velocity.length() > 40.0 or _is_attack_active()):
		water_bubble_timer = WATER_BUBBLE_EVERY
		Fx.bubbles(get_parent(), global_position + Vector2(-facing * 8.0, -34.0))

func _apply_water(on: bool) -> void:
	for property in WATER_SCALES:
		if on:
			water_base[property] = get(property)
			set(property, get(property) * WATER_SCALES[property])
		elif water_base.has(property):
			set(property, water_base[property])
	if not on:
		water_base.clear()

# ---------- Plataformas atravesables (platform.gd one_way)

func _floor_one_way_platform() -> Node:
	if not is_on_floor():
		return null
	var query := PhysicsPointQueryParameters2D.new()
	query.position = global_position + Vector2(0, 4)
	query.collision_mask = 2
	for hit in get_world_2d().direct_space_state.intersect_point(query, 8):
		if hit.collider is Node and hit.collider.is_in_group(&"one_way_platforms"):
			return hit.collider
	return null

# Abajo + salto sobre una pasarela: la atraviesa hacia abajo en vez de saltar.
func _try_drop_through() -> bool:
	var platform := _floor_one_way_platform()
	if platform == null or not (platform is PhysicsBody2D):
		return false
	_release_drop_through()
	drop_through_platform = platform
	drop_through_timer = DROP_THROUGH_TIME
	add_collision_exception_with(platform)
	global_position.y += 2.0
	velocity.y = maxf(velocity.y, 120.0)
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	Fx.dust(get_parent(), global_position, Vector2.DOWN, 3, 0.8)
	return true

func _update_drop_through(delta: float) -> void:
	if drop_through_platform == null:
		return
	drop_through_timer -= delta
	if drop_through_timer <= 0.0:
		_release_drop_through()

func _release_drop_through() -> void:
	if drop_through_platform != null and is_instance_valid(drop_through_platform):
		remove_collision_exception_with(drop_through_platform)
	drop_through_platform = null

func _cancel_all_states() -> void:
	mantle_jump_carry = 0.0
	mantle_jump_queued = false
	ground_hop_rising = false
	if combo != null:
		combo.cancel()
	heavy_morph_recovery_timer = 0.0
	execution_air_boost_active = false
	execution_air_exit = ExecutionAirExit.NONE
	_end_roar()
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	wall_cling_timer = 0.0
	wallride_active = false
	wall_embedded = false
	mantle_active = false
	if dash_timer > 0.0:
		dash_timer = 0.0
		_set_dash_visual_active(false)
	if _is_attack_active():
		_cancel_attack_for_chain()
	combo_buffer = &""
	uppercut_chain_timer = 0.0

func _update_hurt_visual() -> void:
	if invulnerability_timer <= 0.0:
		animated_sprite.modulate = Color.WHITE
		return
	var elapsed: float = hurt_invulnerability_time - invulnerability_timer
	if elapsed < 0.12:
		animated_sprite.modulate = Color(1.0, 0.35, 0.35)
	else:
		# Parpadeo mientras dura la invulnerabilidad.
		var visible_phase: bool = int(invulnerability_timer * 16.0) % 2 == 0
		animated_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0 if visible_phase else 0.35)

func _blocks_actions() -> bool:
	return roar_active or mantle_active or block_stun_timer > 0.0

# ---------- Hitstop e impactos

func _apply_hitstop(duration: float) -> void:
	# Congela el juego un instante al conectar; si ya hay uno activo, se queda el más largo.
	var end_msec: int = Time.get_ticks_msec() + int(duration * 1000.0)
	if end_msec <= hitstop_end_msec:
		return
	hitstop_end_msec = end_msec
	hitstop_token += 1
	Engine.time_scale = 0.05 * TimeControl.base_scale()
	# El temporizador ignora la escala de tiempo; solo el último hitstop restaura la velocidad (la base:
	# con la cámara lenta activada, vuelve a cámara lenta).
	get_tree().create_timer(duration, true, false, true).timeout.connect(_end_hitstop.bind(hitstop_token))

func _end_hitstop(token: int) -> void:
	if token == hitstop_token:
		Engine.time_scale = TimeControl.base_scale()
		hitstop_end_msec = 0

func _on_attack_blocked(area: Node2D) -> void:
	# El guardián paró el golpe: chispa, retroceso y sin daño.
	Stats.add("blocked")
	var point: Vector2 = _get_target_center(area).lerp(global_position + Vector2(0.0, -14.0), 0.5)
	Fx.impact(get_parent(), point, Fx.SILVER, 1.4)
	Fx.text(get_parent(), point + Vector2(0, -30), "¡BLOQUEO!", Color(0.85, 0.9, 1.0))
	velocity.x = -facing * 260.0
	_apply_hitstop(hitstop_light + 0.03)

func _consume_riposte() -> void:
	riposte_attack = riposte_timer > 0.0
	riposte_timer = 0.0

func heal(amount: int) -> int:
	# Devuelve cuánto se curó de verdad (sin pasar del máximo) y lo muestra sobre Rengar.
	if dead or amount <= 0:
		return 0
	var healed: int = min(amount, max_health - current_health)
	if healed <= 0:
		return 0
	current_health += healed
	Stats.add("health_healed", healed)
	health_changed.emit(current_health, max_health)
	Fx.text(get_parent(), global_position + Vector2(0, -52), "+%d" % healed, Color(0.45, 1.0, 0.5))
	Fx.heal(self)
	return healed

func _update_riposte_visual() -> void:
	# Brillo rojo-dorado pulsante mientras el riposte está disponible.
	if riposte_timer > 0.0:
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 45.0)
		charge_glow_material.set_shader_parameter("glow_color", Color(1.0, 0.35, 0.12))
		charge_glow_material.set_shader_parameter("glow_amount", lerp(0.35, 0.8, pulse))
	elif unstoppable_glow:
		# Parpadeo rápido entre oro solar y menta, como el speed booster de Samus; las estelas llevan el color del rango.
		var flash: Dictionary = Ferocity.unstoppable_flash()
		charge_glow_material.set_shader_parameter("glow_color", flash["color"])
		charge_glow_material.set_shader_parameter("glow_amount", flash["amount"])
		afterimage_unstoppable_material.set_shader_parameter("glow_color", Ferocity.rank_info()["color"])
	else:
		charge_glow_material.set_shader_parameter("glow_amount", 0.0)

func _spawn_hit_feedback(area: Node2D) -> void:
	var heavy: bool = attack_mode == ATTACK_HEAVY or attack_mode == ATTACK_HEAVY_GROUND
	var finisher: bool = attack_mode == ATTACK_SLASH and light_combo_step == 3
	var point: Vector2 = _get_target_center(area).lerp(global_position + Vector2(0.0, -14.0), 0.35)
	# El riposte vale con el heavy y con el dash attack (estocada y giro).
	if riposte_attack and attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_GROUND_CHARGED, ATTACK_LIGHT_CHARGED_AIR, ATTACK_SPIN]:
		Fx.impact(get_parent(), point, Fx.GOLD, 2.2)
		Fx.impact(get_parent(), point, Fx.ROAR, 1.4)
		Fx.text(get_parent(), point + Vector2(0, -36), "¡RIPOSTE!", Color(1.0, 0.55, 0.25))
		_apply_hitstop(hitstop_deflect * Ferocity.impact_multiplier())
		_camera_kick(0.55, 0.06)
		return
	Fx.impact(get_parent(), point, Fx.GOLD if heavy else Fx.SILVER, 1.35 if heavy or finisher else 1.0)
	var impact: float = Ferocity.impact_multiplier()
	if heavy:
		_apply_hitstop(hitstop_heavy * impact)
		_camera_kick(0.32, 0.035)
	elif finisher:
		_apply_hitstop((hitstop_light + 0.03) * impact)
		_camera_kick(0.22, 0.02)
	else:
		_apply_hitstop(hitstop_light * impact)
		_camera_kick(0.1)

func _add_hit_style() -> void:
	# Estilo por golpe: más por los golpes fuertes y por pegar en el aire.
	match attack_mode:
		ATTACK_HEAVY, ATTACK_HEAVY_GROUND:
			if riposte_attack:
				Ferocity.add("riposte", 50.0, "RIPOSTE", Ferocity.BONUS_COLOR)
			else:
				Ferocity.add("heavy_hit", 18.0, "GOLPE PESADO")
		ATTACK_UPPERCUT:
			Ferocity.add("uppercut", 18.0, "UPPERCUT")
		ATTACK_GROUND_CHARGED, ATTACK_LIGHT_CHARGED_AIR:
			if riposte_attack:
				Ferocity.add("riposte", 50.0, "RIPOSTE", Ferocity.BONUS_COLOR)
			else:
				Ferocity.add("dash_attack", 12.0, "DASH ATTACK")
		ATTACK_SPIN:
			if riposte_attack:
				Ferocity.add("riposte", 50.0, "RIPOSTE", Ferocity.BONUS_COLOR)
			else:
				Ferocity.add("spin", 10.0, "GIRO")
		_:
			if light_combo_step == 3:
				Ferocity.add("finisher", 18.0, "REMATE")
			else:
				Ferocity.add("light_hit", 8.0)
	if not is_on_floor() and attack_mode != ATTACK_HEAVY:
		# El extra por pegar en el aire cuenta como débil si el golpe lo es (no sube de rango).
		var weak: bool = attack_mode == ATTACK_GROUND_CHARGED or attack_mode == ATTACK_LIGHT_CHARGED_AIR or (attack_mode == ATTACK_SLASH and light_combo_step != 3)
		Ferocity.add("air_hit_weak" if weak else "air_hit", 6.0, "AÉREO")

func _camera_kick(trauma: float, punch: float = 0.0) -> void:
	var camera := get_viewport().get_camera_2d()
	if camera and camera.has_method("add_trauma"):
		camera.add_trauma(trauma)
		if punch > 0.0:
			camera.punch(punch)

func _get_target_center(target: Node2D) -> Vector2:
	var offset = target.get("impact_offset")
	return target.global_position + (offset if offset is Vector2 else Vector2.ZERO)

# ---------- Inmovilización (sabueso)

func can_be_pinned() -> bool:
	if dead or pinned_by != null or execution_core != null or current_health <= 0:
		return false
	if wrath.invulnerable() or _is_roar_invincible() or _has_sss_iframes() or _has_flip_iframes() or invulnerability_timer > 0.0:
		return false
	return true

func pin(by: Node2D, mash_count: int) -> bool:
	# La llama el sabueso al alcanzarla con su salto. No quita vida: solo la deja en el suelo.
	if not can_be_pinned():
		return false
	_cancel_all_states()
	_cancel_attack_for_chain()
	combo.cancel()
	_end_roar()
	_stop_sprint()
	if dash_timer > 0.0:
		dash_timer = 0.0
		_set_dash_visual_active(false)
	pinned_by = by
	pin_mash_left = maxi(mash_count, 1)
	pin_time = 0.0
	velocity = Vector2.ZERO
	Sfx.play("hound_catch")
	_camera_kick(0.4)
	if pin_label == null:
		pin_label = Label.new()
		pin_label.add_theme_font_size_override("font_size", 16)
		pin_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
		pin_label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
		pin_label.add_theme_constant_override("outline_size", 5)
		pin_label.position = Vector2(-60, -104)
		pin_label.size = Vector2(120, 22)
		pin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pin_label.z_index = 20
		add_child(pin_label)
	_update_pin_label()
	pin_label.show()
	return true

func is_pinned() -> bool:
	return pinned_by != null

func release_pin(escaped: bool) -> void:
	if pinned_by == null:
		return
	var by := pinned_by
	pinned_by = null
	if pin_label != null:
		pin_label.hide()
	animated_sprite.rotation = 0.0
	if dead:
		return
	# Un instante de gracia para que no la vuelvan a atrapar en el mismo sitio.
	invulnerability_timer = maxf(invulnerability_timer, 0.45)
	if escaped:
		velocity = Vector2(0, -260)
		Fx.dust(get_parent(), global_position, Vector2.UP, 8, 1.4, 1.6)
		Fx.text(get_parent(), global_position + Vector2(0, -70), "¡LIBRE!", Color(0.7, 1.0, 0.6))
		Sfx.play("roar_parry", -4.0, 1.15)
	if is_instance_valid(by) and by.has_method("on_pin_released"):
		by.on_pin_released(escaped)

func _update_pin(delta: float) -> void:
	pin_time += delta
	_update_timers(delta)
	velocity.x = 0.0
	_apply_gravity(delta)
	move_and_slide()
	if Input.is_action_just_pressed("attack"):
		pin_mash_left -= 1
		# Cada machaque suena (más agudo según se acerca a soltarse) y sacude un poco.
		Sfx.play("hound_mash", 0.0, 0.9 + 0.08 * maxi(6 - pin_mash_left, 0) + randf() * 0.06)
		Fx.dust(get_parent(), global_position, Vector2(randf_range(-1.0, 1.0), -1.0), 3, 0.8)
		_camera_kick(0.06)
		_update_pin_label()
	var holder_free: bool = not is_instance_valid(pinned_by) or not pinned_by.visible or (pinned_by.has_method("holds_pin") and not pinned_by.holds_pin())
	if pin_mash_left <= 0 or pin_time >= PIN_MAX_TIME or holder_free:
		release_pin(pin_mash_left <= 0)
		return
	animated_sprite.play(ANIMATION_HURT)
	_align_character_animation(ANIMATION_HURT)
	animated_sprite.pause()
	animated_sprite.frame = animated_sprite.sprite_frames.get_frame_count(ANIMATION_HURT) - 1
	animated_sprite.rotation = -facing * 0.35 + sin(pin_time * 40.0) * 0.04
	_update_hurt_visual()

func _update_pin_label() -> void:
	if pin_label != null:
		pin_label.text = "¡MACHACA %s! ×%d" % [InputHints.binding("attack").get_slice(" / ", 0), maxi(pin_mash_left, 0)]

# ---------- Lanza espiritual (nombres de input/señales conservados por compatibilidad)

func recall_spear() -> void:
	# Un toque de LT con la lanza clavada (en un enemigo o en el terreno) la llama de vuelta.
	if has_knife or not is_instance_valid(thrown_knife) or dead:
		return
	if thrown_knife.state in [thrown_knife.State.MARKED, thrown_knife.State.STUCK_WORLD]:
		thrown_knife.recall()

func _throw_spear() -> void:
	if not has_knife or jade_fire_cooldown_timer > 0.0:
		return
	if Upgrades.ranged_weapon() != Upgrades.DEFAULT_WEAPON:
		_fire_ranged_weapon()
		return
	# Con el riposte disponible, lanzar la lanza cancela el rugido (igual que el heavy).
	if roar_active and riposte_timer > 0.0:
		_end_roar()
	if _blocks_actions() or wall_embedded or _is_attack_active() or dash_timer > 0.0 or hurt_lock_timer > 0.0:
		return
	var knife := KNIFE_SCRIPT.new()
	# Riposte: la lanza consume la bonificación y sale potenciada y más rápida.
	knife.empowered = riposte_timer > 0.0
	riposte_timer = 0.0
	get_parent().add_child(knife)
	var throw_velocity: Vector2 = combo.throw_velocity() * (knife_running_multiplier if knife.empowered else 1.0)
	var side: float = sign(throw_velocity.x) if throw_velocity.x != 0.0 else float(facing)
	knife.launch(self, global_position + Vector2(side * 12.0, -22.0), throw_velocity)
	# Apuntada vuela recta un tramo antes de que la gravedad la curve.
	knife.straight_timer = AIMED_STRAIGHT_TIME
	thrown_knife = knife
	jade_fire_cooldown_timer = jade_fire_cooldown
	Stats.add("knife_throws")
	Sfx.play("knife_throw")
	has_knife = false
	knife_throw_pose_timer = JAVELIN_THROW_DURATION
	knife_changed.emit(false)

func try_soul_execution(target: Node2D) -> bool:
	if dead or execution_core != null or wrath.controls_movement():
		return false
	var core: Node2D = target.get_node_or_null("RubyCore")
	if core == null or not core.is_executable():
		return false
	# El salto espacial no atraviesa físicamente el recorrido, pero el destino debe caber en el mundo.
	var destination := Vector2.ZERO
	var found := false
	var shape: CollisionShape2D = get_node("CollisionShape2D")
	for offset in [Vector2(0, 20), Vector2(-24, 20), Vector2(24, 20), Vector2(0, -12)]:
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = shape.shape
		query.collision_mask = 2
		query.transform = Transform2D(0.0, core.global_position + offset + shape.position)
		if get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			destination = core.global_position + offset
			found = true
			break
	if not found or not core.claim(self):
		return false
	var from := global_position
	facing = 1 if core.global_position.x >= from.x else -1
	_cancel_all_states()
	attack_mode = ATTACK_HEAVY
	heavy_trajectory = HEAVY_ARC
	global_position = destination
	Fx.jade_splash(get_parent(), from + Vector2(0, -14), Vector2.UP, 0.35)
	# Recall contra un núcleo OPEN (antes un crítico): el mismo critical rush que el pesado.
	_queue_execution(core)
	Stats.add("soul_executions")
	return true

func sync_ranged_weapon() -> void:
	# Al cambiar de arma, la lanza que siguiera lanzada vuelve a la mano.
	if Upgrades.ranged_weapon() != Upgrades.DEFAULT_WEAPON and is_instance_valid(thrown_knife):
		thrown_knife._release()

func _fire_ranged_weapon() -> void:
	# Mejoras que reemplazan la lanza. El riposte dobla el daño del disparo.
	if roar_active and riposte_timer > 0.0:
		_end_roar()
	if _blocks_actions() or wall_embedded or _is_attack_active() or dash_timer > 0.0 or hurt_lock_timer > 0.0:
		return
	var bonus: int = Upgrades.level("spear_pierce")
	var power: int = 2 if riposte_timer > 0.0 else 1
	riposte_timer = 0.0
	var aim: Vector2 = combo.aim_direction
	var muzzle: Vector2 = global_position + Vector2(0, -26) + aim * 40.0
	match Upgrades.ranged_weapon():
		"pistol":
			var shot: Node2D = PISTOL_SHOT_SCRIPT.new()
			get_parent().add_child(shot)
			pistol_shots += 1
			shot.fire(muzzle, aim, (PISTOL_DAMAGE + bonus) * power, bonus, pistol_shots % PISTOL_ELEMENT_EVERY == 0)
			pistol_ammo -= 1
			if pistol_ammo <= 0:
				# Sin balas: recarga entera antes del siguiente disparo.
				pistol_ammo = PISTOL_MAGAZINE
				jade_fire_cooldown_timer = PISTOL_RELOAD
				Fx.text(get_parent(), global_position + Vector2(0, -78), "RECARGANDO", Color(1.0, 0.85, 0.45))
				Sfx.play("knife_catch", -2.0, 0.7)
			else:
				jade_fire_cooldown_timer = PISTOL_COOLDOWN
			Sfx.play("pistol_shot")
			Fx.muzzle(get_parent(), muzzle, aim.angle(), Color(1.0, 0.85, 0.45), 0.8)
			_camera_kick(0.05)
		"grenade":
			var grenade: Node2D = ICE_GRENADE_SCRIPT.new()
			get_parent().add_child(grenade)
			grenade.launch(muzzle, aim, power)
			jade_fire_cooldown_timer = GRENADE_COOLDOWN
			Sfx.play("knife_throw", 0.0, 0.8)
		"railgun":
			var beam: Node2D = RAIL_BEAM_SCRIPT.new()
			get_parent().add_child(beam)
			beam.fire(self, muzzle, aim, (RAIL_DAMAGE + bonus) * power)
			jade_fire_cooldown_timer = RAIL_COOLDOWN
			Sfx.play("rail_shot")
			Fx.muzzle(get_parent(), muzzle, aim.angle(), Color(0.55, 0.9, 1.0), 1.25)
			_camera_kick(0.3)
	knife_throw_pose_timer = PISTOL_POSE_TIME

func on_rail_hit(direction: Vector2) -> void:
	# La railgun al conectar: mucho hitstop y un empujón hacia atrás.
	_apply_hitstop(RAIL_HITSTOP)
	velocity -= direction * RAIL_RECOIL
	_camera_kick(0.6)

func on_knife_hit(point: Vector2) -> void:
	Fx.impact(get_parent(), point, [Color(0.03, 0.16, 0.1), Color(0.22, 0.65, 0.43), Color(0.8, 1.0, 0.7)], 0.7)
	Sfx.play("knife_hit")

func on_knife_caught(knife: Node = null) -> void:
	if knife != null and is_instance_valid(thrown_knife) and knife != thrown_knife:
		return
	Sfx.play("knife_catch")
	has_knife = true
	thrown_knife = null
	knife_changed.emit(true)

func _show_knife_missing() -> void:
	# Aviso sobre Rengar (cuchillo tachado + flecha hacia él + tecla de recall), el cuchillo resaltado
	# donde quedó y el icono del HUD.
	if is_instance_valid(knife_missing_cue):
		knife_missing_cue.restart()
	else:
		knife_missing_cue = KNIFE_MISSING_CUE_SCRIPT.new()
		knife_missing_cue.player = self
		add_child(knife_missing_cue)
	if is_instance_valid(thrown_knife):
		thrown_knife.highlight()
	knife_missing.emit()

func on_riposte_knife_pulled() -> void:
	# Cuchillo del riposte: conserva el feedback; la curación viene ahora de ejecutar un Ruby.
	Fx.impact(get_parent(), global_position + Vector2(0, -16), Fx.ROAR, 1.2)

func on_knife_shined(knife: Node) -> void:
	# Shine knife: el cuchillo que volvía sale disparado otra vez contra el enemigo.
	_apply_hitstop(0.05)
	Stats.add("knife_shines")
	Ferocity.add("shine_knife", 22.0, "SHINE JADE", Ferocity.BONUS_COLOR, "shine_knife", knife.player_shines)

# ---------- Mantle automático

func _try_start_mantle(move_input: float, approach_speed: float) -> void:
	# Al chocar contra un borde cuya parte de arriba queda a la altura del cuerpo, se sube solo.
	if is_on_floor() or not is_on_wall() or mantle_active or roar_active or wall_embedded:
		return
	if _is_attack_active() or hurt_lock_timer > 0.0 or dash_timer > 0.0:
		return
	var normal := int(sign(get_wall_normal().x))
	if normal == 0:
		return
	var direction := -normal
	# El wallride y el enganche de carrera empujan contra la pared aunque no se pulse la dirección.
	var pushing: bool = int(sign(move_input)) == direction or _uses_sprint_movement() or velocity.x * direction > 40.0 or wallride_active or wall_cling_timer > 0.0
	if not pushing:
		return
	var reach: float = wallride_mantle_reach if wallride_active or wall_cling_timer > 0.0 else mantle_max_height
	var height := _find_mantle_height(direction, reach)
	if height < 0.0:
		return
	mantle_jump_queued = false
	mantle_entry_speed = maxf(approach_speed * direction, 0.0)
	if wallride_active or wall_cling_timer > 0.0:
		mantle_entry_speed = maxf(mantle_entry_speed, sprint_speed)
	mantle_keep_sprint = (is_sprinting or long_jump_active or wallride_active or wall_cling_timer > 0.0) and _sprint_held()
	wallride_active = false
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	wall_cling_timer = 0.0
	mantle_active = true
	Stats.add("mantles")
	mantle_elapsed = 0.0
	mantle_from = global_position
	mantle_height = height
	mantle_dir = direction
	Fx.dust(get_parent(), global_position + Vector2(direction * 12.0, -height), Vector2(-direction, -0.6), 6, 1.2)
	facing = direction
	_update_facing_visual()
	velocity = Vector2.ZERO

func _find_mantle_height(direction: int, reach: float) -> float:
	var height := 4.0
	while height <= reach:
		if test_move(global_transform, Vector2(0.0, -height)):
			return -1.0
		var raised := global_transform.translated(Vector2(0.0, -height))
		if not test_move(raised, Vector2(direction * mantle_forward, 0.0)):
			# Hay hueco a esa altura; tiene que haber suelo debajo para apoyarse.
			var ahead := raised.translated(Vector2(direction * mantle_forward, 0.0))
			return height if test_move(ahead, Vector2(0.0, height + 6.0)) else -1.0
		height += 4.0
	return -1.0

func _apply_mantle(delta: float) -> void:
	# Primero sube pegado a la pared y después avanza sobre el borde.
	mantle_elapsed += delta
	var t: float = clamp(mantle_elapsed / mantle_duration, 0.0, 1.0)
	var rise: float = clamp(t / 0.6, 0.0, 1.0)
	var advance: float = clamp((t - 0.6) / 0.4, 0.0, 1.0)
	global_position = mantle_from + Vector2(mantle_dir * mantle_forward * advance, -(mantle_height + 1.0) * rise)
	velocity = Vector2.ZERO
	if mantle_jump_queued and rise >= 1.0:
		mantle_active = false
		mantle_jump_queued = false
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		wall_contact_direction = 0
		jump_cut_available = false
		mantle_jump_carry = 0.20
		velocity = Vector2(mantle_dir * maxf(mantle_entry_speed, max_speed), -460.0)
		Fx.dust(get_parent(), global_position, Vector2(-mantle_dir, 0.6), 6, 0.9)
		return
	if t >= 1.0:
		mantle_active = false
		velocity = Vector2(mantle_dir * max_speed * 0.6, 40.0)
		if mantle_keep_sprint and _sprint_held():
			_start_sprint(mantle_dir)
			velocity.x = mantle_dir * sprint_speed

# ---------- Rugido (shine / deflect)

func _start_roar() -> void:
	if roar_active or mantle_active or hurt_lock_timer > 0.0 or current_health <= 0 or shine_broken:
		return
	var stunned: bool = block_stun_timer > 0.0
	# En el aire se recuerda la velocidad de carrera para poder recuperarla al soltar a tiempo.
	roar_elapsed = 0.0
	roar_saved_direction = 0
	if not is_on_floor() and abs(velocity.x) >= sprint_speed - 1.0:
		roar_saved_speed = abs(velocity.x)
		roar_saved_direction = 1 if velocity.x > 0.0 else -1
		roar_saved_long_jump = long_jump_active
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	wall_cling_timer = 0.0
	wall_embedded = false
	wallride_active = false
	if dash_timer > 0.0:
		dash_timer = 0.0
		_set_dash_visual_active(false)
	if _is_attack_active():
		_cancel_attack_for_chain()
	jump_cut_available = false
	# Frena casi todo el impulso de golpe (no en seco); en el empuje de un bloqueo no lo toca.
	if not stunned:
		velocity *= roar_momentum_keep
	roar_active = true
	Sfx.play("shine_pulse")
	Sfx.play("roar_parry")
	Sfx.start_loop("shine_hold")
	Stats.add("roars")
	roar_focus_paid = false
	roar_explosive_timer = roar_explosive_duration
	roar_lock_timer = roar_lock_duration
	roar_aura_on = true
	var air_stall: bool = not is_on_floor() and not stunned and roar_air_stall_available
	roar_stall_timer = roar_stall_duration if air_stall else 0.0
	if air_stall:
		roar_air_stall_available = false
	shine_idle_time = 0.0
	roar_hit_targets.clear()
	Fx.parry_wave(get_parent(), get_roar_center(), roar_radius, roar_explosive_duration)
	_roar_explosive_hits()

func _end_roar() -> void:
	Sfx.stop_loop("shine_hold")
	roar_active = false
	roar_aura_on = false
	roar_explosive_timer = 0.0
	roar_stall_timer = 0.0
	roar_lock_timer = 0.0

func _try_roar_jump_cancel() -> void:
	var grounded: bool = is_on_floor() or coyote_timer > 0.0
	if not grounded and air_jumps_remaining <= 0:
		return
	_end_roar()
	ground_hop_rising = false
	jump_buffer_timer = 0.0
	if grounded:
		coyote_timer = 0.0
		jump_squat_timer = 0.07
	else:
		air_jumps_remaining -= 1
	velocity.y = jump_velocity
	jump_cut_available = true
	animated_sprite.play(ANIMATION_JUMP)
	_resume_roar_momentum()

func _resume_roar_momentum() -> void:
	# Soltar el rugido a tiempo en el aire manteniendo correr: vuelve a la carrera que se llevaba.
	if roar_saved_direction == 0 or roar_elapsed > roar_air_momentum_grace or is_on_floor():
		return
	if not _sprint_held():
		return
	_start_sprint(roar_saved_direction)
	velocity.x = roar_saved_direction * max(roar_saved_speed, sprint_speed)
	# Si iba en salto largo, lo retoma (misma velocidad y se puede encadenar el bunnyhop al caer).
	long_jump_active = roar_saved_long_jump
	roar_saved_direction = 0

func _apply_roar_movement(delta: float) -> void:
	roar_elapsed += delta
	velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
	if roar_stall_timer > 0.0 and not is_on_floor():
		# Stall en el aire durante el primer segundo del rugido.
		velocity.y = move_toward(velocity.y, 0.0, 2600.0 * delta)
	else:
		_apply_gravity(delta)

func _roar_explosive_hits() -> void:
	var circle := CircleShape2D.new()
	circle.radius = roar_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, get_roar_center())
	query.collision_mask = hitbox.collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit_any := false
	for result in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var target: Object = result.collider
		if target in roar_hit_targets or not target.has_method("take_hit") or not target.visible:
			continue
		roar_hit_targets.append(target)
		var direction: int = 1 if target.global_position.x >= global_position.x else -1
		# No interrumpe lo que esté haciendo el enemigo: lo empuja y lo electrocuta.
		if target.has_method("on_shine_hit"):
			target.on_shine_hit(direction, shine_push_strength)
		else:
			target.take_hit(get_roar_center(), direction, roar_damage)
		Fx.impact(get_parent(), _get_target_center(target), Fx.ROAR, 1.0)
		_electrocute(target)
		hit_any = true
	if hit_any:
		_apply_hitstop(hitstop_light)

func _electrocute(target: Node2D) -> void:
	Sfx.play("zap")
	var zap: Node2D = ELECTRIC_FX_SCRIPT.new()
	zap.target = target
	var offset = target.get("impact_offset")
	zap.center_offset = offset if offset is Vector2 else Vector2.ZERO
	var size = target.get("body_size")
	zap.radius = clamp((size.y * 0.35) if size is Vector2 else 34.0, 30.0, 70.0)
	get_parent().add_child(zap)

func on_enemy_shine(point: Vector2) -> void:
	# Un enemigo devolvió algo con un shine: un stop largo y golpe de cámara, para que se note bien.
	_apply_hitstop(hitstop_deflect * 1.2)
	_camera_kick(0.4, 0.035)
	Fx.impact(get_parent(), point, [Color(0.35, 0.02, 0.12), Color(1.0, 0.3, 0.55), Color(1.0, 0.92, 0.96)], 1.6)

func is_perfect_shine() -> bool:
	# Las frames del parry: devolver aquí es una perfect devolución.
	return _is_roar_invincible()

func _on_perfect_guard() -> void:
	Sfx.play("parry")
	Sfx.play("shine")
	# Un pago por rugido aunque coincidan varios proyectiles y un golpe.
	if roar_focus_paid or not Upgrades.active:
		return
	roar_focus_paid = true
	var before := Upgrades.focus
	Upgrades.add_focus(Upgrades.FOCUS_PER_PARRY)
	if Upgrades.focus > before:
		Fx.text(get_parent(), global_position + Vector2(0, -104), "+%d ENFOQUE" % roundi(Upgrades.focus - before), Color("82eaff"))

func on_projectile_reflected(perfect: bool = false) -> void:
	_apply_hitstop(0.07 if perfect else 0.04)
	# Devolver un proyectil abre el riposte, igual que un parry (no saca del empuje de un bloqueo).
	riposte_timer = riposte_duration
	if perfect:
		_on_perfect_guard()
		Fx.text(get_parent(), global_position + Vector2(0, -62), "¡PERFECTO!", Color(1.0, 0.95, 0.6))
		_camera_kick(0.25, 0.02)
	else:
		Sfx.play("block")
		if not screw_reflecting:
			_change_shine_durability(-shine_reflect_cost)

# ---------- Bloqueo y durabilidad del shine

func _block_hit(source_position: Vector2) -> void:
	# Golpe en las frames latentes del shine: no quita vida, gasta durabilidad y empuja.
	var push: float = sign(global_position.x - source_position.x)
	if push == 0.0:
		push = -facing
	# El shine sigue activo: se puede seguir bloqueando o parrear durante el empuje.
	_stop_sprint()
	long_jump_active = false
	frontflip_active = false
	backflip_active = false
	wall_cling_timer = 0.0
	wallride_active = false
	if _is_attack_active():
		_cancel_attack_for_chain()
	velocity = Vector2(push * block_knockback.x, 0.0 if is_on_floor() else block_knockback.y)
	block_stun_timer = block_stun_time
	Stats.add("blocks")
	Sfx.play("block")
	Fx.impact(get_parent(), get_roar_center() + Vector2(-push * 20.0, 0), Fx.ROAR, 1.3)
	Fx.text(get_parent(), global_position + Vector2(0, -62), "¡BLOQUEO!", Color(1.0, 0.85, 0.45))
	_apply_hitstop(hitstop_light + 0.03)
	_camera_kick(0.3, 0.02)
	_change_shine_durability(-shine_block_cost)

func _apply_block_stun_movement(delta: float) -> void:
	# Empujado: frena poco a poco (frame de frenado), sin control horizontal.
	velocity.x = move_toward(velocity.x, 0.0, block_stun_friction * delta)
	_apply_gravity(delta)

func _change_shine_durability(amount: float) -> void:
	shine_durability = clamp(shine_durability + amount, 0.0, shine_max_durability)
	if amount < 0.0:
		shine_idle_time = 0.0
	if shine_durability <= 0.0 and not shine_broken:
		_break_shine()
	_emit_shine_changed()

func _break_shine() -> void:
	# Se rompe: el Metatrón estalla y no hay shine hasta recargar el mínimo.
	shine_broken = true
	Sfx.play("shine_break")
	Fx.shatter(get_parent(), get_roar_center(), Color(1.0, 0.2, 0.15), roar_radius)
	Fx.text(get_parent(), global_position + Vector2(0, -70), "¡SHINE ROTO!", Color(1.0, 0.3, 0.25))
	_end_roar()
	_camera_kick(0.5, 0.04)
	_apply_hitstop(hitstop_heavy)

func _update_shine_durability(delta: float) -> void:
	# Se recarga sola un rato después de dejar de usar el shine.
	if roar_active:
		shine_idle_time = 0.0
		return
	shine_idle_time += delta
	if shine_idle_time < shine_regen_delay or (shine_durability >= shine_max_durability and not shine_broken):
		return
	shine_durability = min(shine_durability + shine_regen_rate * delta, shine_max_durability)
	if shine_broken and shine_durability >= shine_min_to_use:
		shine_broken = false
	_emit_shine_changed()

func _emit_shine_changed() -> void:
	shine_changed.emit(shine_durability, shine_max_durability, shine_broken)
	# El Metatrón se va enrojeciendo con menos durabilidad.
	var ratio: float = shine_durability / max(shine_max_durability, 1.0)
	if abs(ratio - shine_tint_ratio) >= 0.02:
		shine_tint_ratio = ratio
		# El sprite dorado se tiñe de rojo con el desgaste.
		roar_aura.set_wear(1.0 - ratio)

func _has_sss_iframes() -> bool:
	# SSS: el heavy aéreo y el giro del dash attack son invulnerables hasta que terminan.
	return Ferocity.rank >= SSS_RANK and (attack_mode == ATTACK_HEAVY or attack_mode == ATTACK_SPIN)

func _has_flip_iframes() -> bool:
	# Mejoras: invulnerable mientras gira el flip (no todo el salto).
	if backflip_active and backflip_elapsed < backflip_rotation_duration and Upgrades.has("backflip_iframes"):
		return true
	return frontflip_active and frontflip_elapsed < frontflip_rotation_duration and Upgrades.has("frontflip_iframes")

func _reflect_projectiles_with_screw() -> bool:
	# Mejora: el screw attack devuelve lo que toca, sin gastar durabilidad ni depender del rango.
	if attack_mode != ATTACK_SPIN or not Upgrades.has("screw_reflect"):
		return false
	var center: Vector2 = hitbox_shape.global_position
	for projectile in get_tree().get_nodes_in_group(&"projectiles"):
		if projectile.get("reflected") == true or not projectile.has_method("_reflect"):
			continue
		if projectile.global_position.distance_to(center) <= 64.0:
			screw_reflecting = true
			projectile._reflect(self)
			screw_reflecting = false
	return true

func _update_stampede() -> void:
	# Mejora: correr en SSS a través de los enemigos los daña, cada uno cada medio segundo.
	if not is_sprinting or Ferocity.rank < SSS_RANK or not Upgrades.has("sss_run"):
		return
	var now := Time.get_ticks_msec()
	for enemy in get_tree().get_nodes_in_group(&"ruby_enemies"):
		if not enemy.visible or now < int(stampede_hits.get(enemy.get_instance_id(), 0)):
			continue
		if _get_target_center(enemy).distance_to(global_position + Vector2(0, -26)) > STAMPEDE_RADIUS:
			continue
		stampede_hits[enemy.get_instance_id()] = now + STAMPEDE_INTERVAL_MSEC
		enemy.take_hit(global_position, facing, int(round(STAMPEDE_DAMAGE * Ferocity.damage_multiplier())))
		Fx.impact(get_parent(), _get_target_center(enemy), Fx.GOLD, 0.8)
		Sfx.play("hit_light")

func _destroy_projectiles_with_attack() -> void:
	if _reflect_projectiles_with_screw():
		return
	# SSS: los ataques fuertes (heavy terrestre y aéreo, giro) destruyen proyectiles que tocan.
	if Ferocity.rank < SSS_RANK or not attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_SPIN]:
		return
	var center: Vector2 = hitbox_shape.global_position
	for projectile in get_tree().get_nodes_in_group(&"projectiles"):
		if projectile.get("reflected") == true:
			continue
		if projectile.global_position.distance_to(center) <= 64.0 and projectile.has_method("_destroy"):
			Fx.impact(get_parent(), projectile.global_position, Fx.GOLD, 1.1)
			projectile._destroy()

func parry_reaches(from: Vector2, to: Vector2) -> bool:
	# Los enemigos cuerpo a cuerpo preguntan si su arma (segmento en coordenadas globales) toca el aura
	# durante los frames explosivos del rugido: si es así, su golpe se trata como si llegara (y se desvía).
	if not parry_uses_aura_radius or not _is_roar_invincible():
		return false
	var center := get_roar_center()
	return Geometry2D.get_closest_point_to_segment(center, from, to).distance_to(center) <= roar_radius

func is_roar_aura_active() -> bool:
	return roar_active and (roar_explosive_timer > 0.0 or roar_aura_on)

func get_roar_center() -> Vector2:
	return global_position + Vector2(0.0, -14.0)

func is_wrath_aura_active() -> bool:
	return wrath != null and (wrath.is_ready() or wrath.invulnerable())

func wrath_aura_reaches(from: Vector2, to: Vector2) -> bool:
	return is_wrath_aura_active() and Geometry2D.get_closest_point_to_segment(get_roar_center(), from, to).distance_to(get_roar_center()) <= 76.0

func _is_roar_invincible() -> bool:
	return roar_active and roar_explosive_timer > 0.0

func _create_roar_aura() -> void:
	# El aura del rugido es un Cubo de Metatrón dorado.
	roar_aura = METATRON_SCRIPT.new()
	roar_aura.texture = preload("res://assets/sprites/player/metatronNEW.png")
	roar_aura.outer_radius = roar_radius
	roar_aura.position = Vector2(0.0, -14.0)
	roar_aura.z_index = 1
	roar_aura.visible = false
	add_child(roar_aura)

func _update_roar_aura() -> void:
	roar_aura.visible = is_roar_aura_active()
	if not roar_aura.visible:
		roar_aura_spin = 0.0
		return
	var delta: float = get_physics_process_delta_time()
	# Los hexágonos cubren toda la ventana de parry; después se funden con el sello.
	var formation := smoothstep(roar_explosive_duration, roar_explosive_duration + 0.12, roar_elapsed)
	roar_aura.set_formation(formation)
	var pulse: float = sin(Time.get_ticks_msec() / 110.0)
	roar_aura.scale = Vector2.ONE * (1.0 + 0.035 * pulse * formation)
	roar_aura.modulate = Color(1.0, 1.0, 1.0, lerpf(1.0, 0.43 + 0.05 * pulse, formation))
	roar_aura_spin += 0.9 * delta * formation
	roar_aura.rotation = roar_aura_spin

func _get_sprint_start_direction(move_input: float) -> int:
	if move_input != 0.0:
		return 1 if move_input > 0.0 else -1
	return facing

func _create_afterimage_container() -> void:
	afterimage_container = Node2D.new()
	afterimage_container.name = "PlayerAfterimages"
	_attach_afterimage_container.call_deferred()
	afterimage_material = ShaderMaterial.new()
	afterimage_material.shader = CHARGE_GLOW_SHADER
	afterimage_material.set_shader_parameter("glow_color", afterimage_color)
	afterimage_material.set_shader_parameter("glow_amount", afterimage_tint)
	afterimage_unstoppable_material = ShaderMaterial.new()
	afterimage_unstoppable_material.shader = CHARGE_GLOW_SHADER
	afterimage_unstoppable_material.set_shader_parameter("glow_amount", 0.85)

func _attach_afterimage_container() -> void:
	# Vive en el nivel, justo antes del jugador: las sombras se quedan donde se crearon
	# y se dibujan detrás de Rengar pero delante del escenario.
	var level := get_parent()
	level.add_child(afterimage_container)
	level.move_child(afterimage_container, get_index())

func _exit_tree() -> void:
	if is_instance_valid(wrath):
		wrath.cancel()
	_cancel_execution()
	Engine.time_scale = TimeControl.base_scale()
	Sfx.stop_loop("shine_hold")
	Sfx.stop_loop("fire_breath")
	if is_instance_valid(afterimage_container):
		afterimage_container.queue_free()

func _update_afterimages(delta: float) -> void:
	afterimage_timer = max(afterimage_timer - delta, 0.0)
	# Sombras estilo Alucard a partir de la velocidad de carrera; el backflip es la excepción.
	var fast_enough: bool = abs(velocity.x) >= sprint_speed - 1.0 or backflip_active or wallride_active
	if fast_enough and not dead:
		Ferocity.add_running(delta)
		Ferocity.add_speed(delta, absf(velocity.x), sprint_speed)
	# El heavy aéreo también deja sombras, aunque baje en picado sin velocidad horizontal.
	fast_enough = fast_enough or (attack_mode == ATTACK_HEAVY and velocity.length() >= sprint_speed)
	unstoppable_glow = fast_enough and Ferocity.is_unstoppable() and not dead
	if not fast_enough or afterimage_timer > 0.0 or not afterimage_container.is_inside_tree():
		return
	afterimage_timer = afterimage_interval
	_spawn_afterimage()

func _spawn_afterimage() -> void:
	var ghost := Sprite2D.new()
	ghost.texture = animated_sprite.sprite_frames.get_frame_texture(animated_sprite.animation, animated_sprite.frame)
	ghost.flip_h = animated_sprite.flip_h
	ghost.material = afterimage_unstoppable_material if unstoppable_glow else afterimage_material
	ghost.modulate = Color(1.0, 1.0, 1.0, afterimage_alpha)
	afterimage_container.add_child(ghost)
	ghost.global_transform = animated_sprite.global_transform
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, afterimage_lifetime)
	tween.tween_callback(ghost.queue_free)

func _land_backflip(move_input: float) -> void:
	backflip_active = false
	backflip_direction = 0
	_stop_sprint()
	backflip_chain_timer = backflip_chain_window
	if _sprint_held() and int(sign(move_input)) == -facing:
		backflip_run_direction = -facing
	if jump_buffer_timer > 0.0 and _try_start_backflip_chain(move_input):
		return
	_try_backflip_instant_run(move_input)

func _try_start_backflip_chain(move_input: float) -> bool:
	if backflip_chain_timer <= 0.0 or not is_on_floor() or _is_attack_active() or dash_timer > 0.0:
		return false
	if int(sign(move_input)) != -facing:
		return false
	_start_backflip()
	return true

func _try_start_backflip_air_jump(move_input: float) -> bool:
	if not backflip_active or is_on_floor() or air_jumps_remaining <= 0 or _is_attack_active() or dash_timer > 0.0:
		return false

	air_jumps_remaining -= 1
	if int(sign(move_input)) == -facing:
		# Doble backflip: mantiene el facing y reinicia el giro.
		_start_backflip()
		return true

	if int(sign(move_input)) == facing:
		# Hacia delante: el frontflip de siempre, a velocidad de carrera hacia donde mira.
		backflip_active = false
		backflip_direction = 0
		air_jumps_remaining += 1
		if _sprint_held():
			_start_sprint(facing)
		velocity.x = facing * sprint_speed
		_perform_frontflip()
		return true

	# Doble salto normal: sale del backflip conservando el impulso hacia atrás.
	backflip_active = false
	backflip_direction = 0
	_stop_sprint()
	jump_buffer_timer = 0.0
	velocity.y = jump_velocity
	animated_sprite.play(ANIMATION_JUMP)
	return true

func _try_backflip_instant_run(move_input: float) -> void:
	if backflip_run_direction != 0:
		if not _sprint_held() or int(sign(move_input)) != backflip_run_direction or not is_on_floor() or _is_attack_active():
			backflip_run_direction = 0
		elif backflip_chain_timer <= 0.0:
			var direction := backflip_run_direction
			backflip_run_direction = 0
			brake_pending = false
			brake_recover_timer = 0.0
			_start_sprint(direction)
			velocity.x = direction * sprint_speed
			return
		else:
			return
	if backflip_chain_timer <= 0.0 or not is_on_floor() or _is_attack_active() or dash_timer > 0.0:
		return
	if int(sign(move_input)) != facing:
		return
	backflip_chain_timer = 0.0
	if _sprint_held():
		_start_sprint(facing)
		velocity.x = facing * sprint_speed
	else:
		velocity.x = facing * max_speed

func _uses_sprint_movement() -> bool:
	return (is_sprinting or long_jump_squat_timer > 0.0 or long_jump_active or backflip_active)

func _apply_sprint_movement(move_input: float, delta: float) -> void:
	if long_jump_squat_timer > 0.0:
		velocity.x = sprint_direction * sprint_speed
		velocity.y = 0.0
		return

	if long_jump_active:
		velocity.x = sprint_direction * (long_jump_horizontal_speed + bunnyhop_bonus)
		_apply_gravity(delta)
		return

	if backflip_active:
		velocity.x = backflip_direction * backflip_horizontal_speed
		_apply_gravity(delta)
		return

	if not is_on_floor() or is_vent_lifting():
		# En el aire corriendo (p. ej. tras rebotar con el heavy o lanzada por el vapor) se conserva el impulso
		# hacia delante y se puede usar el salto aéreo.
		if not _carrying_uppercut_speed() or velocity.x * sprint_direction < sprint_speed:
			velocity.x = sprint_direction * (sprint_speed + (execution_air_exit_boost if execution_air_boost_active else 0.0))
		_apply_gravity(delta)
		_consume_sprint_air_jump()
		return

	if sprint_turn_timer > 0.0:
		sprint_turn_timer = max(sprint_turn_timer - delta, 0.0)
		velocity.x = move_toward(velocity.x, 0.0, sprint_brake_deceleration * delta)
		velocity.y = 0.0
		if sprint_turn_timer == 0.0:
			_complete_sprint_turn()
		return

	var input_direction := int(sign(move_input))
	if input_direction != 0 and input_direction != sprint_direction:
		_start_sprint_turn(input_direction)
		velocity.x = move_toward(velocity.x, 0.0, sprint_brake_deceleration * delta)
		velocity.y = 0.0
		return

	velocity.x = sprint_direction * (long_jump_horizontal_speed + bunnyhop_bonus) if long_jump_chain_timer > 0.0 and bunnyhop_bonus > 0.0 else sprint_direction * sprint_speed
	velocity.y = 0.0

func _consume_sprint_air_jump() -> void:
	if jump_buffer_timer <= 0.0 or air_jumps_remaining <= 0 or _is_attack_active():
		return
	# Manteniendo la dirección contraria, el frontflip sale hacia ese lado: gira el facing y la carrera.
	var input_direction := int(sign(Input.get_axis("move_left", "move_right")))
	if input_direction != 0 and input_direction != sprint_direction:
		sprint_direction = input_direction
		facing = input_direction
		_update_facing_visual()
		velocity.x = sprint_direction * sprint_speed
	_perform_frontflip()

# Respiradero de vapor (factory_hazard.gd): lanza hacia arriba caminando, corriendo, en el aire o en
# mitad del combo ligero. El dash (y las embestidas de carga en el suelo) lo atraviesan sin activarlo:
# así se puede elegir pasar de largo y tomar otra ruta. Devuelve true si la lanzó.
func vent_launch(speed: float) -> bool:
	if dead or dash_timer > 0.0 or mantle_active or execution_core != null or pinned_by != null:
		return false
	if attack_mode == ATTACK_GROUND_CHARGED or attack_mode == ATTACK_HEAVY_GROUND or attack_mode == ATTACK_LIGHT_CHARGED_AIR:
		return false
	if wrath != null and wrath.controls_movement():
		return false
	# Lo que solo tiene sentido en el suelo se cancela: la sentadilla del salto largo y el giro en carrera.
	long_jump_squat_timer = 0.0
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	velocity.y = -speed * VENT_LAUNCH_SCALE
	vent_lift_timer = 0.15
	vent_rising = true
	vent_rise_last_vy = velocity.y
	ground_hop_rising = false
	jump_cut_available = false
	coyote_timer = 0.0
	air_jumps_remaining = _air_jump_capacity()
	air_uppercut_available = true
	return true

func is_vent_lifting() -> bool:
	return vent_lift_timer > 0.0 and velocity.y < 0.0

func _sprint_held() -> bool:
	return Input.is_action_pressed("dash") and (wrath == null or not wrath.held_sprint)

func _start_sprint(direction: int) -> void:
	if combo != null and combo.blocks_dash():
		return
	var target_direction := direction
	if target_direction == 0:
		target_direction = facing
	is_sprinting = true
	sprint_direction = 1 if target_direction > 0 else -1
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	facing = sprint_direction
	_update_facing_visual()

func _stop_sprint() -> void:
	backflip_run_direction = 0
	is_sprinting = false
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	long_jump_squat_timer = 0.0

func _start_sprint_turn(direction: int) -> void:
	sprint_turn_direction = 1 if direction > 0 else -1
	sprint_turn_timer = sprint_turn_duration

func _complete_sprint_turn() -> void:
	if sprint_turn_direction == 0:
		return
	sprint_direction = sprint_turn_direction
	sprint_turn_direction = 0
	facing = sprint_direction
	velocity.x = sprint_direction * sprint_speed
	_update_facing_visual()

func _apply_dash_movement() -> void:
	velocity.x = dash_direction * dash_speed
	velocity.y = 0.0

func _apply_ground_charged_movement() -> void:
	velocity.x = facing * charged_ground_lunge_speed
	velocity.y = 0.0

func _apply_heavy_attack_movement(delta: float) -> void:
	heavy_attack_visual_progress = min(heavy_attack_visual_progress + (delta / ground_heavy_duration), 1.0)
	# El arco se puede cerrar en plena caída con abajo (o abajo + adelante); soltando vuelve al arco normal.
	var steer: float = heavy_steer_acceleration * delta
	match heavy_trajectory:
		HEAVY_DIVE:
			# En picado: recto hacia abajo y muy rápido.
			velocity.x = move_toward(velocity.x, 0.0, steer)
			velocity.y = move_toward(velocity.y, heavy_dive_speed, steer)
		HEAVY_DIAGONAL:
			heavy_diagonal_speed = min(heavy_diagonal_speed + heavy_diagonal_acceleration * delta, heavy_diagonal_max_speed)
			velocity.x = move_toward(velocity.x, facing * heavy_diagonal_speed, steer)
			velocity.y = move_toward(velocity.y, heavy_diagonal_speed, steer)
		_:
			velocity.x = move_toward(velocity.x, facing * heavy_air_speed, steer)
			_apply_gravity(delta)

func _heavy_trajectory() -> int:
	# Solo abajo cuenta: adelante solo, atrás o nada dejan el arco de siempre (correr con la dirección
	# apretada no lo cambia). Se decide al empezar el heavy, cuando Rengar ya mira hacia el input.
	if not Input.is_action_pressed("move_down"):
		return HEAVY_ARC
	var forward: bool = int(sign(Input.get_axis("move_left", "move_right"))) == facing
	return HEAVY_DIAGONAL if forward else HEAVY_DIVE

func _apply_ground_heavy_movement() -> void:
	velocity.x = facing * max(abs(velocity.x), ground_heavy_speed)
	velocity.y = 0.0

func _apply_light_charged_air_movement() -> void:
	velocity.x = facing * charged_ground_lunge_speed
	velocity.y = 0.0

func _apply_spin_attack_movement(delta: float) -> void:
	_apply_gravity(delta)

func _carrying_uppercut_speed() -> bool:
	# No volver a la velocidad base al acabar el golpe. Usar la velocidad real, nunca
	# restaurar un impulso que una pared u otra acción ya interrumpió.
	return not is_on_floor() and (execution_air_exit in [ExecutionAirExit.UPPERCUT_RISE, ExecutionAirExit.UPPERCUT_FLIP] or aerial_stall_pose)

func _apply_uppercut_movement(delta: float) -> void:
	var forward_speed := facing * light_uppercut_forward_speed
	var is_moving_forward: bool = sign(velocity.x) == facing or is_zero_approx(velocity.x)
	if not is_moving_forward or abs(velocity.x) < abs(forward_speed):
		velocity.x = move_toward(velocity.x, forward_speed, air_acceleration * 3.2 * delta)
	_apply_gravity(delta)

# ---------- Buffer de combos

func _request_combat_action(kind: StringName) -> void:
	if not _try_combat_action(kind):
		combo_buffer = kind
		# Durante el uppercut el buffer cubre lo que falta para la ventana de combo, sin depender del flip.
		combo_buffer_timer = COMBO_BUFFER_TIME + (uppercut_pose_timer if _in_uppercut_chain() else 0.0)

func _try_combat_action(kind: StringName) -> bool:
	# Devuelve si la acción salió (o se descartó con aviso); si no, se queda en el buffer.
	match kind:
		&"uppercut":
			if attack_mode == ATTACK_SPIN and not is_on_floor() and attack_timer <= spin_heavy_cancel_window:
				# Giro -> uppercut.
				if not _can_start_air_uppercut():
					return false
				_cancel_attack_for_chain()
				_start_uppercut_attack(true)
				return true
			var was_uppercut: bool = attack_mode == ATTACK_UPPERCUT
			_cancel_light_recovery_for_heavy()
			_try_heavy_uppercut()
			return attack_mode == ATTACK_UPPERCUT and not was_uppercut
		&"heavy":
			if _in_uppercut_chain():
				# Uppercut -> heavy aéreo.
				if not _uppercut_can_be_cancelled():
					return false
				_cancel_attack_for_chain()
				attack_cooldown_timer = 0.0
			var mode_before: int = attack_mode
			_start_heavy_attack(false)
			# Un pesado pulsado durante un ligero espera en el combo a su recovery.
			return (combo.active and combo.queued == &"heavy") or (attack_mode != mode_before and (attack_mode == ATTACK_HEAVY or attack_mode == ATTACK_HEAVY_GROUND))
		&"attack":
			if _in_uppercut_chain():
				if not _uppercut_can_be_cancelled():
					return false
				_cancel_attack_for_chain()
				attack_cooldown_timer = 0.0
				if _sprint_held():
					# Uppercut -> dash attack aéreo solo manteniendo correr.
					_start_light_charged_air_attack()
					return true
				# Uppercut -> string de ligeros.
				_on_attack_input()
				return true
			_on_attack_input()
			return true
	return true

func _in_uppercut_chain() -> bool:
	return not is_on_floor() and uppercut_chain_timer > 0.0 and (attack_mode == ATTACK_UPPERCUT or not _is_attack_active())

func _uppercut_can_be_cancelled() -> bool:
	# Recuperación original: 0,35 s desde el inicio. El flip es visual y se puede interrumpir.
	return attack_mode != ATTACK_UPPERCUT and uppercut_pose_timer <= 0.0

func _on_attack_input() -> void:
	if combo.aim:
		return
	if combo.active or combo.window > 0.0:
		combo.request()
		return
	# Sin carga: corriendo sale el ataque en carrera (estocada que avanza); si no, el combo ligero.
	if dash_timer > 0.0:
		attack_buffered = true
		return
	if attack_mode == ATTACK_SLASH:
		# Pulsado durante un golpe del combo: el siguiente sale en cuanto termine este.
		if light_combo_step < 3:
			light_combo_queued = true
		return
	var combo_open: bool = light_combo_window_timer > 0.0 and light_combo_step < 3
	if _can_running_attack() and running_attack_cooldown_timer <= 0.0 and not combo_open:
		_start_running_attack()
		return
	if _is_attack_active() or (attack_cooldown_timer > 0.0 and not combo_open):
		return
	_start_attack()

func _can_running_attack() -> bool:
	# Corriendo (también frenando para girar), en salto largo, en backflip (también encadenados) o
	# corriendo por la pared.
	return is_sprinting or long_jump_active or backflip_active or wallride_active or wall_cling_timer > 0.0

func _start_running_attack() -> void:
	if _is_attack_active() or attack_cooldown_timer > 0.0 or running_attack_cooldown_timer > 0.0:
		return
	running_attack_cooldown_timer = running_attack_cooldown
	if wallride_active or wall_cling_timer > 0.0:
		# Desde la pared: el giro que despega de ella.
		wallride_active = false
		wall_cling_timer = 0.0
		_start_wall_spin_attack()
		return
	if sprint_turn_timer > 0.0 and sprint_turn_direction != 0:
		# Frenando para girar: la estocada sale ya hacia el nuevo lado y la carrera sigue por ahí.
		facing = sprint_turn_direction
		_update_facing_visual()
	if is_on_floor():
		_start_ground_charged_attack()
	else:
		_start_light_charged_air_attack()

func _start_attack() -> void:
	combo.request()

func _get_light_hit_animation() -> StringName:
	match light_combo_step:
		2:
			return ANIMATION_LIGHT_HIT_2
		3:
			return ANIMATION_LIGHT_FINISHER
		_:
			return ANIMATION_LIGHT_HIT

func _get_light_attack_duration() -> float:
	return light_finisher_duration if light_combo_step == 3 else attack_duration

func _get_claw_angles() -> Vector2:
	# Golpe 1 de arriba abajo, golpe 2 de abajo arriba, remate más amplio.
	match light_combo_step:
		2:
			return Vector2(claw_end_angle_degrees, claw_start_angle_degrees)
		3:
			return Vector2(claw_start_angle_degrees - 15.0, claw_end_angle_degrees + 15.0)
		_:
			return Vector2(claw_start_angle_degrees, claw_end_angle_degrees)

func _get_claw_center_offset() -> Vector2:
	return LIGHT_FINISHER_CENTER_OFFSET if light_combo_step == 3 else Vector2.ZERO

func _get_claw_scale() -> float:
	return light_finisher_scale if light_combo_step == 3 else light_hit_scale

func _cancel_light_recovery_for_heavy() -> void:
	# Los recovery de los ligeros (combo y ataques en carrera) se cancelan en un pesado.
	if combo.in_recovery():
		combo.interrupt()
	elif _in_charged_light_recovery():
		_cancel_attack_for_chain()
		attack_cooldown_timer = 0.0
		charged_light_cancel_timer = 0.0

func _in_charged_light_recovery() -> bool:
	if attack_mode in [ATTACK_GROUND_CHARGED, ATTACK_LIGHT_CHARGED_AIR]:
		return attack_timer <= charged_ground_duration * 0.5
	return attack_mode == ATTACK_NONE and charged_light_cancel_timer > 0.0

func _start_ground_charged_attack() -> void:
	_face_attack_input()
	attack_mode = ATTACK_GROUND_CHARGED
	Sfx.play("dash_attack")
	_consume_riposte()
	attack_timer = charged_ground_duration
	attack_cooldown_timer = maxf(dash_attack_cooldown, charged_ground_duration)
	attack_targets_hit.clear()
	velocity.x = facing * charged_ground_lunge_speed
	velocity.y = 0.0
	_set_attack_active(true)
	_update_attack_animation()
	_refresh_attack_hits()

func _start_heavy_attack(allow_uppercut: bool = true) -> void:
	heavy_entry_speed = absf(velocity.x)
	_cancel_light_recovery_for_heavy()
	if combo.active:
		# Pulsado en el startup o el golpe de un ligero: sale en cuanto empiece su recovery.
		combo.queue_heavy()
		return
	if allow_uppercut and Input.is_action_pressed("move_up"):
		_try_heavy_uppercut()
		return
	var canceling_from_spin: bool = attack_mode == ATTACK_SPIN and not is_on_floor() and attack_timer <= spin_heavy_cancel_window
	# La mordida es independiente del fuego jade lanzado.
	if dash_timer > 0.0:
		return
	if canceling_from_spin:
		_cancel_attack_for_chain()
	elif _is_attack_active() or attack_cooldown_timer > 0.0:
		return

	if is_on_floor():
		_start_ground_heavy_attack()
		return

	if _is_wall_sliding():
		facing = wall_contact_direction
		_update_facing_visual()
	else:
		_face_attack_input()

	attack_mode = ATTACK_HEAVY
	heavy_wall_scraping = false
	heavy_scrape_fx_timer = 0.0
	Sfx.play("swing_heavy", 0.0, 0.92)
	_consume_riposte()
	attack_timer = 0.0
	attack_cooldown_timer = charged_attack_cooldown
	attack_targets_hit.clear()
	heavy_attack_visual_progress = 0.0
	heavy_air_speed = max(abs(velocity.x + facing * charged_air_forward_speed), ground_heavy_speed)
	heavy_diagonal_speed = heavy_diagonal_start_speed
	heavy_trajectory = _heavy_trajectory()
	match heavy_trajectory:
		HEAVY_DIVE:
			velocity = Vector2(0.0, max(velocity.y, heavy_dive_speed * 0.6))
		HEAVY_DIAGONAL:
			velocity = Vector2(facing * heavy_diagonal_speed, max(velocity.y, heavy_diagonal_speed))
		_:
			velocity.x = facing * heavy_air_speed
			velocity.y = max(velocity.y, 60.0)
	_set_attack_active(true)
	_update_attack_animation()
	_refresh_attack_hits()

func _try_heavy_uppercut() -> void:
	# Pesado + arriba: uppercut sin cargar. Es la excepción que se puede hacer sin el cuchillo.
	if dash_timer > 0.0 or _is_attack_active() or attack_cooldown_timer > 0.0:
		return
	if not is_on_floor() and not _can_start_air_uppercut():
		return
	_start_uppercut_attack(not is_on_floor())

func _face_attack_input() -> void:
	# En backflip, running walljump o carrera el facing está bloqueado: mantener la dirección
	# contraria lanza el ataque hacia ese lado, y Rengar queda mirando y corriendo hacia allí.
	var input_direction := int(sign(Input.get_axis("move_left", "move_right")))
	if input_direction != 0 and input_direction != facing:
		facing = input_direction
		_update_facing_visual()
	backflip_active = false
	long_jump_active = false
	frontflip_active = false
	sprint_direction = facing
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0

func _start_ground_heavy_attack() -> void:
	if ground_heavy_cooldown_timer > 0.0:
		return

	# Hacia donde se aprieta (p. ej. el riposte justo tras un parry de espaldas).
	_face_attack_input()
	attack_mode = ATTACK_HEAVY_GROUND
	Sfx.play("swing_heavy")
	_consume_riposte()
	attack_timer = ground_heavy_duration
	attack_cooldown_timer = attack_cooldown
	ground_heavy_cooldown_timer = ground_heavy_reuse_cooldown
	attack_targets_hit.clear()
	velocity.x = facing * max(abs(velocity.x), ground_heavy_speed)
	velocity.y = 0.0
	_set_attack_active(true)
	_update_attack_animation()
	_refresh_attack_hits()

func _start_light_charged_air_attack() -> void:
	_face_attack_input()
	attack_mode = ATTACK_LIGHT_CHARGED_AIR
	Sfx.play("dash_attack")
	_consume_riposte()
	attack_timer = charged_ground_duration
	attack_cooldown_timer = maxf(dash_attack_cooldown, charged_ground_duration)
	attack_targets_hit.clear()
	velocity.x = facing * charged_ground_lunge_speed
	velocity.y = 0.0
	_set_attack_active(true)
	_update_attack_animation()
	_refresh_attack_hits()

func _start_uppercut_attack(from_air: bool) -> void:
	_face_attack_input()
	attack_mode = ATTACK_UPPERCUT
	Sfx.play("uppercut")
	attack_timer = light_uppercut_duration
	attack_cooldown_timer = charged_attack_cooldown
	attack_targets_hit.clear()
	if from_air:
		air_uppercut_available = false
	jump_cut_available = false
	# Sale del suelo por el uppercut: no hay coyote time que convierta el siguiente salto en uno de suelo.
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	uppercut_pose_timer = 0.35
	uppercut_chain_timer = light_uppercut_duration + UPPERCUT_CHAIN_WINDOW
	aerial_stall_pose = true
	jump_squat_timer = 0.0
	velocity.x = facing * max(abs(velocity.x), light_uppercut_forward_speed)
	velocity.y = light_uppercut_velocity
	var trail := UppercutTrail.new()
	trail.name = "UppercutTrail"
	add_child(trail)
	trail.begin(Ferocity.style_color())
	_set_attack_active(true)
	_update_attack_animation()
	_refresh_attack_hits()

func _start_spin_attack() -> void:
	if attack_mode != ATTACK_GROUND_CHARGED and attack_mode != ATTACK_LIGHT_CHARGED_AIR:
		return

	attack_mode = ATTACK_SPIN
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	jump_cut_available = false
	Sfx.play("spin")
	attack_timer = spin_attack_duration
	attack_targets_hit.clear()
	velocity.x = maxf(absf(velocity.x) + spin_launch_boost, spin_launch_speed) * facing
	velocity.y = charged_ground_jump_cancel_velocity
	_set_attack_active(true)
	animated_sprite.play(ANIMATION_SPIN)
	_align_character_animation(ANIMATION_SPIN)
	_update_attack_animation()
	_refresh_attack_hits()

func _start_wall_spin_attack() -> void:
	if wall_contact_direction == 0:
		_start_heavy_attack()
		return

	attack_mode = ATTACK_SPIN
	Sfx.play("spin")
	attack_timer = spin_attack_duration
	attack_cooldown_timer = charged_attack_cooldown
	attack_targets_hit.clear()
	air_jumps_remaining = _air_jump_capacity()
	air_uppercut_available = true
	facing = wall_contact_direction
	velocity.x = maxf(absf(velocity.x) + spin_launch_boost, spin_launch_speed) * facing
	velocity.y = charged_ground_jump_cancel_velocity
	wall_jump_lock_timer = wall_jump_control_lock_time
	_set_attack_active(true)
	_update_facing_visual()
	animated_sprite.play(ANIMATION_SPIN)
	_align_character_animation(ANIMATION_SPIN)
	_update_attack_animation()
	_refresh_attack_hits()

func _cancel_attack_for_chain() -> void:
	# El enlace es de un solo uso. Durante hitstop el reloj casi no avanza,
	# pero un rebote no debe volver a habilitar la cancelación gratuita.
	uppercut_chain_timer = 0.0
	if combo != null:
		combo.cancel()
	light_combo_step = 0
	light_combo_window_timer = 0.0
	light_combo_queued = false
	attack_mode = ATTACK_NONE
	attack_timer = 0.0
	heavy_attack_visual_progress = 0.0
	attack_targets_hit.clear()
	_set_attack_active(false)
	_reset_attack_pose()

func _end_attack() -> void:
	var ending_mode: int = attack_mode
	attack_mode = ATTACK_NONE
	attack_timer = 0.0
	heavy_attack_visual_progress = 0.0
	attack_targets_hit.clear()
	_set_attack_active(false)
	_reset_attack_pose()

	if ending_mode == ATTACK_SLASH:
		if light_combo_step < 3:
			light_combo_window_timer = light_combo_window
			if light_combo_queued:
				_start_attack()
		else:
			light_combo_step = 0
		light_combo_queued = false
	elif ending_mode == ATTACK_GROUND_CHARGED or ending_mode == ATTACK_LIGHT_CHARGED_AIR:
		velocity.x = facing * charged_ground_end_speed
		charged_light_cancel_timer = attack_cooldown_timer
	elif ending_mode == ATTACK_UPPERCUT and not is_on_floor():
		frontflip_active = true
		frontflip_elapsed = 0.0
		execution_air_exit = ExecutionAirExit.UPPERCUT_RISE
	elif ending_mode == ATTACK_SPIN and not is_on_floor():
		_continue_screw_flight()
	elif ending_mode == ATTACK_HEAVY_GROUND:
		velocity.x = facing * ground_heavy_end_speed
		heavy_morph_recovery_timer = 0.09

func _reset_attack_pose() -> void:
	claw_hitbox_shape.disabled = true
	slash_visual.polygon = slash_visual_base_polygon
	slash_area_visual.polygon = slash_area_base_polygon
	slash_outline.points = slash_outline_base_points
	hitbox.rotation = 0.0
	hitbox_shape.position = hitbox_base_position
	hitbox_shape.scale = Vector2.ONE
	slash_visual.position = slash_visual_base_position
	slash_area_visual.position = slash_area_base_position
	slash_outline.position = slash_outline_base_position
	slash_visual.rotation = 0.0
	slash_area_visual.rotation = 0.0
	slash_outline.rotation = 0.0
	slash_visual.scale = Vector2.ONE
	slash_area_visual.scale = Vector2.ONE
	slash_outline.scale = Vector2.ONE

func _set_impact_wave_active(active: bool) -> void:
	impact_wave_left.visible = active
	impact_wave_right.visible = active
	impact_wave_left_outline.visible = active
	impact_wave_right_outline.visible = active
	if not active:
		impact_wave_left.color = Color(impact_wave_base_color.r, impact_wave_base_color.g, impact_wave_base_color.b, 0.0)
		impact_wave_right.color = impact_wave_left.color
		impact_wave_left_outline.default_color = Color(impact_wave_outline_base_color.r, impact_wave_outline_base_color.g, impact_wave_outline_base_color.b, 0.0)
		impact_wave_right_outline.default_color = impact_wave_left_outline.default_color

func _update_impact_wave_visual() -> void:
	if heavy_ground_impact_wave_timer <= 0.0:
		if impact_wave_left.visible:
			_set_impact_wave_active(false)
		return

	var progress: float = 1.0 - (heavy_ground_impact_wave_timer / heavy_ground_impact_wave_duration)
	var width_scale: float = lerp(0.5, 1.7, progress)
	var height_scale: float = lerp(0.65, 1.15, progress)
	var alpha: float = lerp(0.65, 0.0, progress)
	var rise: float = lerp(0.0, -10.0, progress)

	impact_wave_left.position = impact_wave_left_base_position + Vector2(-16.0 * progress, rise)
	impact_wave_right.position = impact_wave_right_base_position + Vector2(16.0 * progress, rise)
	impact_wave_left_outline.position = impact_wave_left_outline_base_position + Vector2(-16.0 * progress, rise)
	impact_wave_right_outline.position = impact_wave_right_outline_base_position + Vector2(16.0 * progress, rise)
	impact_wave_left.scale = Vector2(width_scale, height_scale)
	impact_wave_right.scale = Vector2(width_scale, height_scale)
	impact_wave_left_outline.scale = Vector2(width_scale, height_scale)
	impact_wave_right_outline.scale = Vector2(width_scale, height_scale)
	impact_wave_left.color = Color(impact_wave_base_color.r, impact_wave_base_color.g, impact_wave_base_color.b, alpha)
	impact_wave_right.color = impact_wave_left.color
	impact_wave_left_outline.default_color = Color(impact_wave_outline_base_color.r, impact_wave_outline_base_color.g, impact_wave_outline_base_color.b, alpha * 1.1)
	impact_wave_right_outline.default_color = impact_wave_left_outline.default_color

func _set_attack_active(active: bool) -> void:
	hitbox.monitoring = active
	hitbox_shape.disabled = not active
	if active:
		execution_air_boost_active = false
		execution_air_exit = ExecutionAirExit.NONE
		frontflip_active = false
		wall_embedded = false
		wallride_active = false
	else:
		riposte_attack = false
	claw_hitbox_shape.disabled = true
	_update_hitbox_visual_visibility()
	slash_visual.color = slash_base_color if active else Color(slash_base_color.r, slash_base_color.g, slash_base_color.b, 0.0)
	slash_area_visual.color = slash_area_base_color if active else Color(slash_area_base_color.r, slash_area_base_color.g, slash_area_base_color.b, 0.0)
	slash_outline.default_color = slash_outline_base_color if active else Color(slash_outline_base_color.r, slash_outline_base_color.g, slash_outline_base_color.b, 0.0)

func toggle_hitbox_debug() -> void:
	# H: las hitboxes de los ataques de Rengar y, además, las formas de colisión de todo (hurtboxes de
	# enemigos, escenario...). Funciona también con la pausa de frame (P).
	show_hitbox_debug = not show_hitbox_debug
	_update_hitbox_visual_visibility()
	get_tree().debug_collisions_hint = show_hitbox_debug
	for node in get_tree().root.find_children("*", "CollisionShape2D", true, false):
		node.queue_redraw()
	for node in get_tree().root.find_children("*", "CollisionPolygon2D", true, false):
		node.queue_redraw()

func _update_hitbox_visual_visibility() -> void:
	# El combo ligero dibuja sus propias consultas solo durante la fase activa.
	var attacking: bool = _is_attack_active() and not (combo != null and combo.active)
	var show_hitboxes := show_hitbox_debug and attacking
	slash_visual.visible = show_hitboxes
	slash_area_visual.visible = show_hitboxes
	slash_outline.visible = show_hitboxes
	if attack_effects:
		attack_effects.visible = attacking and not show_hitbox_debug

func _update_attack_animation() -> void:
	if combo.active:
		claw_slash_sprite.hide()
		attack_effects.visible = false
		if combo.phase == combo.Phase.ACTIVE or (combo.phase == combo.Phase.RECOVERY and combo.phase_progress() < 0.38):
			attack_effects.visible = not show_hitbox_debug
			_effect_combo_slash()
		return
	if not _is_attack_active():
		return

	match attack_mode:
		ATTACK_SLASH:
			_animate_normal_slash()
		ATTACK_GROUND_CHARGED:
			_animate_ground_charged_attack()
		ATTACK_HEAVY:
			_animate_heavy_attack()
		ATTACK_HEAVY_GROUND:
			_animate_ground_heavy_attack()
		ATTACK_SPIN:
			_animate_spin_attack()
		ATTACK_LIGHT_CHARGED_AIR:
			_animate_light_charged_air_attack()
		ATTACK_UPPERCUT:
			_animate_uppercut_attack()
	_update_attack_effects()

func _create_attack_effects() -> void:
	attack_effects = Node2D.new()
	attack_effects.name = "AttackEffects"
	attack_effects.visible = false
	pivot.add_child(attack_effects)
	# El combo dibuja los cortes delante; el dash conserva su estela detrás de la mano.
	claw_slash_sprite = Sprite2D.new()
	claw_slash_sprite.name = "ArcadeClawSlash"
	claw_slash_sprite.texture = CLAW_SLASH_SHEET
	claw_slash_sprite.hframes = 8
	claw_slash_sprite.visible = false
	claw_slash_sprite.z_index = -1
	attack_effects.add_child(claw_slash_sprite)

	# Media luna afilada: nace de la nada, engorda y termina en punta.
	var width_curve := Curve.new()
	width_curve.add_point(Vector2(0.0, 0.0))
	width_curve.add_point(Vector2(0.55, 1.0))
	width_curve.add_point(Vector2(0.85, 0.75))
	width_curve.add_point(Vector2(1.0, 0.12))

	for index in range(EFFECT_STROKE_COUNT):
		effect_strokes.append([])
	# Todos los contornos primero, luego cuerpos y núcleos, para que no se tapen entre trazos.
	for layer in range(3):
		for index in range(EFFECT_STROKE_COUNT):
			var line := Line2D.new()
			line.width_curve = width_curve
			line.joint_mode = Line2D.LINE_JOINT_ROUND
			line.gradient = Gradient.new()
			line.visible = false
			attack_effects.add_child(line)
			effect_strokes[index].append(line)

func _set_effect_stroke(index: int, points: PackedVector2Array, width: float, palette: Array[Color], alpha: float) -> void:
	var layers: Array = effect_strokes[index]
	if points.size() < 2 or alpha <= 0.0:
		for line in layers:
			line.visible = false
		return

	var widths: Array[float] = [width + 2.0, width, max(width * 0.35, 1.0)]
	for layer in range(3):
		var line: Line2D = layers[layer]
		var color: Color = palette[layer]
		line.visible = true
		line.points = points
		line.width = widths[layer]
		# La cola se desvanece hacia la parte más antigua del trazo.
		line.gradient.set_color(0, Color(color.r, color.g, color.b, 0.0))
		line.gradient.set_color(1, Color(color.r, color.g, color.b, alpha))

func _hide_effect_strokes(from_index: int) -> void:
	for index in range(from_index, EFFECT_STROKE_COUNT):
		_set_effect_stroke(index, PackedVector2Array(), 0.0, EFFECT_PALETTE_SILVER, 0.0)

func _effect_arc_points(center: Vector2, radius: Vector2, from_angle: float, to_angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(EFFECT_ARC_SEGMENTS + 1):
		var angle: float = lerp(from_angle, to_angle, float(index) / float(EFFECT_ARC_SEGMENTS))
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
	return points

func _effect_fade(progress: float, fade_start: float) -> float:
	if progress <= fade_start:
		return 1.0
	return clamp(1.0 - (progress - fade_start) / (1.0 - fade_start), 0.0, 1.0)

func _update_attack_effects() -> void:
	claw_slash_sprite.visible = false
	match attack_mode:
		ATTACK_SLASH:
			_effect_claw_slash()
		ATTACK_GROUND_CHARGED, ATTACK_LIGHT_CHARGED_AIR:
			_effect_charged_lunge()
		ATTACK_SPIN:
			_effect_spin()
		ATTACK_UPPERCUT:
			_hide_effect_strokes(0)
		ATTACK_HEAVY, ATTACK_HEAVY_GROUND:
			_effect_liquid_bite()

# Trayectorias en coordenadas de los pies: todos los trazos se reflejan con la pose.
func _effect_combo_slash() -> void:
	var step: int = combo.step
	var curves := [
		[Vector2(2, -87), Vector2(77, -80), Vector2(46, -40), Vector2(30, -26)],
		[Vector2(7, -18), Vector2(72, -38), Vector2(49, -86), Vector2(25, -98)],
		[Vector2(16, -30), Vector2(31, -22), Vector2(58, -48), Vector2(41, -62)],
		[Vector2(2, -60), Vector2(45, -75), Vector2(111, -47), Vector2(91, -29)],
	]
	var control: Array = curves[step]
	var recovery_progress: float = combo.phase_progress() if combo.phase == combo.Phase.RECOVERY else 0.0
	var end_t: float = 1.0 if recovery_progress > 0.0 else lerpf(0.52, 1.0, combo.active_progress())
	var alpha := 1.0 - recovery_progress / 0.38
	var palette: Array[Color] = [Color("315952"), Color("85d9c5"), Color("eefff2")]
	_hide_effect_strokes(0)
	for index in range(3 if step < 2 else 1):
		var points := PackedVector2Array()
		for sample in range(17):
			var t := lerpf(0.16 + recovery_progress * 0.7, end_t, sample / 16.0)
			var p: Vector2 = control[0].bezier_interpolate(control[1], control[2], control[3], t)
			p += Vector2(index * -4.0, index * 5.0)
			p.x *= facing
			points.append(attack_effects.to_local(to_global(p)))
		_set_effect_stroke(index, points, (7.0 - index * 1.3 if step < 2 else 9.0), palette, alpha * (1.0 - index * 0.17))

func _effect_claw_slash() -> void:
	var progress: float = combo.active_progress() if combo.active else clampf(1.0 - attack_timer / _get_light_attack_duration(), 0.0, 1.0)
	var finisher := light_combo_step == 3
	_hide_effect_strokes(0)
	claw_slash_sprite.visible = true
	claw_slash_sprite.z_index = 2
	claw_slash_sprite.flip_h = finisher
	# Golpe 1 de arriba abajo: las marcas bajan (volteadas en vertical); golpe 2 de abajo arriba, a la
	# altura del brazo que sube.
	claw_slash_sprite.flip_v = light_combo_step == 1
	claw_slash_sprite.frame = (4 if finisher else 0) + mini(int(progress * 4.0), 3)
	if finisher:
		claw_slash_sprite.position = claw_arc_center + _get_claw_center_offset() + Vector2(26, -4)
		claw_slash_sprite.rotation = deg_to_rad(-10.0)
	else:
		# Puntas de las garras en las dos poses activas de cada atlas de 512 px.
		# El Pivot de la hitbox está desplazado incluso al mirar a la izquierda.
		var descending := light_combo_step == 1
		var hand := Vector2(218, 196) if progress < 0.5 else Vector2(160, 160)
		if not descending:
			hand = Vector2(156, 400) if progress < 0.5 else Vector2(168, 450)
		var scale_factor: float = CHARACTER_VISUAL_SCALE * ARCADE_SIZE_FIX.get(_get_light_hit_animation(), 1.0)
		claw_slash_sprite.global_position = to_global(hand * Vector2(facing, -1) * scale_factor)
		claw_slash_sprite.rotation = deg_to_rad(-8.0 if descending else -12.0)
	claw_slash_sprite.scale = Vector2.ONE * (142.0 if finisher else 86.0) / 512.0
	claw_slash_sprite.modulate.a = _effect_fade(progress, 0.6)

func _effect_claw_slash_legacy() -> void:
	# Tres zarpazos plateados paralelos siguiendo el arco de la hitbox; el remate es más grande.
	var progress: float = 1.0 - (attack_timer / _get_light_attack_duration())
	var sweep: float = 1.0 - pow(1.0 - progress, 2.4)
	var alpha: float = _effect_fade(progress, 0.55)
	var angles: Vector2 = _get_claw_angles()
	var start_angle: float = deg_to_rad(angles.x)
	var end_angle: float = deg_to_rad(angles.y)
	var claw_scale: float = _get_claw_scale()
	var mid_radius: float = (claw_inner_radius + claw_outer_radius) * 0.5 * claw_scale
	var spacing: float = (claw_outer_radius - claw_inner_radius) * 0.3 * claw_scale
	for index in range(3):
		var lead: float = (index - 1) * 0.06
		var head: float = lerp(start_angle, end_angle, clamp(sweep + lead, 0.08, 1.0))
		var tail: float = lerp(start_angle, head, clamp(progress * 1.3 - 0.35, 0.0, 0.8))
		var radius: float = mid_radius + (index - 1) * spacing
		var width: float = (5.5 if index == 1 else 4.5) * claw_scale
		_set_effect_stroke(index, _effect_arc_points(claw_arc_center + _get_claw_center_offset(), Vector2(radius, radius), tail, head), width, EFFECT_PALETTE_SILVER, alpha)

func _effect_charged_lunge() -> void:
	var progress := clampf(1.0 - attack_timer / charged_ground_duration, 0.0, 1.0)
	_hide_effect_strokes(0)
	claw_slash_sprite.visible = true
	claw_slash_sprite.z_index = -1
	claw_slash_sprite.flip_h = false
	claw_slash_sprite.flip_v = false
	claw_slash_sprite.frame = mini(int(progress * 4.0), 3)
	claw_slash_sprite.position = Vector2(43.0, -14.0)
	claw_slash_sprite.scale = Vector2(0.25, 0.15)
	claw_slash_sprite.rotation = deg_to_rad(30.0)
	claw_slash_sprite.modulate.a = _effect_fade(progress, 0.6) * 0.8

func _effect_charged_lunge_legacy() -> void:
	# Estocada: tres garras horizontales que convergen hacia la punta.
	var progress: float = 1.0 - (attack_timer / charged_ground_duration)
	var reveal: float = 1.0 - pow(1.0 - progress, 3.0)
	var alpha: float = _effect_fade(progress, 0.6)
	var head_x: float = lerp(14.0, 84.0, reveal)
	var tail_x: float = lerp(-14.0, head_x - 24.0, clamp(progress * 1.5 - 0.5, 0.0, 1.0))
	for index in range(3):
		var base_y: float = (index - 1) * 10.0
		var points := PackedVector2Array()
		for step in range(9):
			var t: float = step / 8.0
			var x: float = lerp(tail_x, head_x, t)
			var y: float = base_y * lerp(1.0, 0.45, t) - sin(t * PI) * 3.0
			points.append(Vector2(x, y))
		var width: float = 6.0 if index == 1 else 4.5
		_set_effect_stroke(index, points, width, EFFECT_PALETTE_SILVER, alpha)

class UppercutTrail extends Line2D:
	const LINGER_TIME := 0.95
	const FADE_TIME := 0.85
	var core := Line2D.new()
	var launch_anchor := Vector2.ZERO
	var direction := 1
	var fading := false
	var remaining_linger := LINGER_TIME

	func begin(color: Color) -> void:
		top_level = true
		global_transform = Transform2D.IDENTITY
		z_index = 4
		var attacker: CharacterBody2D = get_parent()
		launch_anchor = attacker.global_position
		direction = attacker.facing
		width = 19.0
		antialiased = true
		core.antialiased = true
		gradient = Gradient.new()
		gradient.colors = PackedColorArray([Color(color.lerp(Color("8ae4c7"), 0.65), 0.28), Color("c4ffe8")])
		width_curve = Curve.new()
		width_curve.add_point(Vector2.ZERO)
		width_curve.add_point(Vector2(0.57, 1.0))
		width_curve.add_point(Vector2(1.0, 0.12))
		core.width_curve = width_curve
		core.width = 5.0
		core.gradient = Gradient.new()
		core.gradient.colors = PackedColorArray([Color(1, 0.75, 0.2, 0), Color(1, 1, 0.86)])
		add_child(core)

	# Como hijo se actualiza después de mover y alinear al jugador. Los puntos no heredan su avance.
	func _physics_process(delta: float) -> void:
		var player: CharacterBody2D = get_parent()
		var sprite: AnimatedSprite2D = player.animated_sprite
		if fading or player.attack_mode != ATTACK_UPPERCUT or sprite.animation != ANIMATION_UPPERCUT or player.dead:
			fading = true
			var fade_delta := maxf(delta - remaining_linger, 0.0)
			remaining_linger = maxf(remaining_linger - delta, 0.0)
			modulate.a = move_toward(modulate.a, 0.0, fade_delta / FADE_TIME)
			if modulate.a <= 0.0:
				queue_free()
			return
		visible = not player.show_hitbox_debug
		# Nudillos en viridy_uppercut.png, con un pequeño adelanto hacia arriba y hacia fuera.
		var knuckle := Vector2(920, 72) - UPPERCUT_REGION.get_center()
		knuckle.x *= player.facing
		var tip := sprite.to_global(knuckle) + Vector2(player.facing * 4, -3)
		# La hoja curva nace abajo desde el hombro y termina en los nudillos.
		# Al acabar se congela toda la silueta en coordenadas del mundo.
		var start := launch_anchor + Vector2(-18 * direction, -26)
		var bend := start.lerp(tip, 0.45) + Vector2(58 * direction, 29)
		var sweep := PackedVector2Array()
		for sample in range(21):
			var t := sample / 20.0
			sweep.append(start.lerp(bend, t).lerp(bend.lerp(tip, t), t))
		points = sweep
		core.points = sweep

func _effect_spin() -> void:
	# Tres brazos de espiral: el radio crece a medida que el viento envuelve el ouroboros.
	var fire: Array[Color] = _style_fire_palette(Ferocity.style_color())
	var progress: float = 1.0 - (attack_timer / spin_attack_duration)
	var elapsed: float = spin_attack_duration - attack_timer
	var head: float = elapsed * TAU * SCREW_SPIN_TURNS_PER_SECOND * 1.35
	var alpha: float = _effect_fade(progress, 0.8)
	for index in range(3):
		var points := PackedVector2Array()
		for step in range(33):
			var t := step / 32.0
			var angle := head + index * TAU / 3.0 + t * TAU * 1.1
			var radius := 9.0 + t * 45.0
			points.append(Vector2(cos(angle) * radius, sin(angle) * radius * 0.82 + 2.0))
		_set_effect_stroke(index, points, 7.0 - index, fire, alpha)

# Tajo del heavy de suelo: el cuchillo baja desde encima y detrás de la cabeza hasta el suelo delante.
const GROUND_CHOP_CENTER := Vector2(6.0, -22.0)
const GROUND_CHOP_START := -1.95
const GROUND_CHOP_END := 1.0

func _ground_chop_sweep(progress: float) -> float:
	return 1.0 - pow(1.0 - clamp(progress, 0.0, 1.0), 2.2)

func _effect_liquid_bite() -> void:
	# Estelas líquidas detrás de la melena; las fauces del sprite dibujan el ataque.
	var direction := Vector2.RIGHT
	if attack_mode == ATTACK_HEAVY:
		direction = Vector2(absf(velocity.x), maxf(velocity.y, 60.0)).normalized()
	var side := direction.orthogonal()
	var palette: Array[Color] = [Color(0.015, 0.12, 0.08), Color(0.20, 0.65, 0.35), Color(0.78, 0.95, 0.45)]
	for index in range(3):
		var points := PackedVector2Array()
		for step in range(7):
			var t := step / 6.0
			var ripple := sin(t * PI * 2.0 + Time.get_ticks_msec() * 0.025 + index) * 2.0
			points.append(Vector2(0, -12) - direction * (62.0 - t * 38.0) + side * ((index - 1) * 9.0 + ripple))
		_set_effect_stroke(index, points, 4.0, palette, 0.65)

func _animate_normal_slash() -> void:
	var progress: float = 1.0 - (attack_timer / _get_light_attack_duration())
	# El zarpazo barre rápido al principio y se desvanece al final.
	var sweep: float = 1.0 - pow(1.0 - progress, 2.4)
	var angles: Vector2 = _get_claw_angles()
	var sweep_end: float = lerp(angles.x, angles.y, max(sweep, 0.12))
	var sweep_start: float = lerp(angles.x, sweep_end, clamp(progress * 1.4 - 0.4, 0.0, 0.85))
	var alpha: float = lerp(0.95, 0.15, progress)

	# La hitbox cubre todo el arco desde el primer frame para que el golpe no falle.
	hitbox_shape.disabled = true
	claw_hitbox_shape.disabled = false
	hitbox.rotation = 0.0
	for visual in [slash_visual, slash_area_visual, slash_outline]:
		visual.position = Vector2.ZERO
		visual.rotation = 0.0
		visual.scale = Vector2.ONE

	var hitbox_polygon: PackedVector2Array = claw_finisher_polygon if light_combo_step == 3 else claw_hitbox_polygon
	slash_visual.polygon = _build_claw_arc_polygon(sweep_start, sweep_end, 0.85, _get_claw_scale(), _get_claw_center_offset())
	slash_area_visual.polygon = hitbox_polygon
	var outline_points := hitbox_polygon.duplicate()
	outline_points.append(hitbox_polygon[0])
	slash_outline.points = outline_points
	slash_visual.color = Color(1.0, 0.95, 0.72, alpha)
	slash_area_visual.color = Color(1.0, 0.82, 0.32, lerp(0.42, 0.16, progress))
	slash_outline.default_color = Color(1.0, 0.94, 0.62, lerp(0.95, 0.35, progress))

func _build_claw_arc_polygon(from_degrees: float, to_degrees: float, taper: float, radius_scale: float = 1.0, center_offset: Vector2 = Vector2.ZERO) -> PackedVector2Array:
	# Media luna: borde exterior de ida y borde interior de vuelta, más fina en las puntas.
	var outer_points := PackedVector2Array()
	var inner_points := PackedVector2Array()
	var mid_radius: float = (claw_inner_radius + claw_outer_radius) * 0.5 * radius_scale
	var half_thickness: float = (claw_outer_radius - claw_inner_radius) * 0.5 * radius_scale
	for index in range(CLAW_ARC_SEGMENTS + 1):
		var t: float = float(index) / float(CLAW_ARC_SEGMENTS)
		var angle: float = deg_to_rad(lerp(from_degrees, to_degrees, t))
		var thickness: float = half_thickness * lerp(1.0, max(sin(t * PI), 0.06), taper)
		var direction := Vector2(cos(angle), sin(angle))
		outer_points.append(claw_arc_center + center_offset + direction * (mid_radius + thickness))
		inner_points.append(claw_arc_center + center_offset + direction * (mid_radius - thickness))
	inner_points.reverse()
	outer_points.append_array(inner_points)
	return outer_points

func _animate_ground_charged_attack() -> void:
	var progress: float = 1.0 - (attack_timer / charged_ground_duration)
	var swing: float = lerp(-0.08, 0.12, progress)
	var burst_scale: float = lerp(1.55, 1.18, progress)
	var flash_alpha: float = lerp(1.0, 0.35, progress)

	hitbox_shape.position = Vector2(hitbox_base_position.x + 18.0, hitbox_base_position.y)
	hitbox_shape.scale = Vector2(2.45, 1.45)
	slash_visual.position = slash_visual_base_position + Vector2(20.0, 0.0)
	slash_area_visual.position = slash_area_base_position + Vector2(22.0, 0.0)
	slash_outline.position = slash_outline_base_position + Vector2(22.0, 0.0)
	hitbox.rotation = swing
	slash_visual.rotation = swing
	slash_area_visual.rotation = swing
	slash_outline.rotation = swing
	slash_visual.scale = Vector2(burst_scale * 1.25, burst_scale * 1.0)
	slash_area_visual.scale = Vector2(2.2, 1.4)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(1.0, 0.93, 0.72, flash_alpha)
	slash_area_visual.color = Color(1.0, 0.72, 0.28, lerp(0.52, 0.24, progress))
	slash_outline.default_color = Color(1.0, 0.93, 0.65, lerp(1.0, 0.45, progress))

func _animate_heavy_attack() -> void:
	if heavy_trajectory == HEAVY_DIVE:
		_animate_heavy_dive()
		return
	var progress: float = heavy_attack_visual_progress
	var arc_angle: float = lerp(-1.42, 0.22, progress)
	var arc_offset := Vector2(cos(arc_angle) * 22.0, sin(arc_angle) * 30.0 - 6.0)
	var blade_rotation: float = arc_angle + 1.02
	var pulse: float = 1.0 + 0.05 * sin(Time.get_ticks_msec() / 55.0)

	hitbox_shape.position = Vector2(8.0, -2.0) + arc_offset
	hitbox_shape.scale = Vector2(1.28, 2.2)
	slash_visual.position = Vector2(10.0, 0.0) + arc_offset
	slash_area_visual.position = Vector2(12.0, 2.0) + arc_offset
	slash_outline.position = Vector2(12.0, 2.0) + arc_offset
	hitbox.rotation = blade_rotation
	slash_visual.rotation = blade_rotation
	slash_area_visual.rotation = blade_rotation
	slash_outline.rotation = blade_rotation
	slash_visual.scale = Vector2(1.18 * pulse, 2.0 * pulse)
	slash_area_visual.scale = Vector2(1.34, 2.32)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(0.88, 0.96, 1.0, 0.96)
	slash_area_visual.color = Color(0.35, 0.86, 1.0, 0.38)
	slash_outline.default_color = Color(0.7, 0.97, 1.0, 0.9)

func _animate_heavy_dive() -> void:
	# En picado se cae desde arriba: la hitbox cubre los pies por delante y por detrás, y baja un poco
	# más que ellos para golpear antes de que el cuerpo de Rengar toque al enemigo.
	hitbox_shape.position = Vector2(0.0, 2.0)
	hitbox_shape.scale = Vector2(3.6, 3.0)
	hitbox.rotation = 0.0
	for visual in [slash_visual, slash_area_visual, slash_outline]:
		visual.position = Vector2(0.0, 2.0)
		visual.rotation = 0.0
	slash_visual.scale = Vector2(3.4, 2.8)
	slash_area_visual.scale = Vector2(3.6, 3.0)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(0.88, 0.96, 1.0, 0.96)
	slash_area_visual.color = Color(0.35, 0.86, 1.0, 0.38)
	slash_outline.default_color = Color(0.7, 0.97, 1.0, 0.9)

func _animate_ground_heavy_attack() -> void:
	# La hitbox va siempre delante del cuerpo (el heavy avanza muy rápido y no debe atravesar a nadie) y
	# baja del pecho a los pies siguiendo el tajo.
	var progress: float = 1.0 - (attack_timer / ground_heavy_duration)
	var sweep: float = _ground_chop_sweep(progress)
	var arc_offset := Vector2(22.0, lerp(-40.0, -4.0, sweep))
	var blade_rotation: float = 0.0
	var stretch: float = lerp(1.2, 1.0, progress)

	hitbox_shape.position = arc_offset
	hitbox_shape.scale = Vector2(2.0, 3.0)
	slash_visual.position = Vector2(10.0, 0.0) + arc_offset
	slash_area_visual.position = Vector2(12.0, 2.0) + arc_offset
	slash_outline.position = Vector2(12.0, 2.0) + arc_offset
	hitbox.rotation = blade_rotation
	slash_visual.rotation = blade_rotation
	slash_area_visual.rotation = blade_rotation
	slash_outline.rotation = blade_rotation
	slash_visual.scale = Vector2(1.18 * stretch, 2.0 * stretch)
	slash_area_visual.scale = Vector2(1.34, 2.32)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(0.88, 0.96, 1.0, 0.98)
	slash_area_visual.color = Color(0.3, 0.84, 1.0, 0.42)
	slash_outline.default_color = Color(0.74, 0.98, 1.0, 0.95)

func _animate_light_charged_air_attack() -> void:
	_animate_ground_charged_attack()

func _animate_spin_attack() -> void:
	var progress: float = 1.0 - (attack_timer / spin_attack_duration)
	var spin_angle: float = progress * TAU * 1.6
	var pulse: float = 1.0 + 0.12 * sin(progress * PI * 4.0)

	hitbox_shape.position = Vector2(-10.0, 4.0)
	hitbox_shape.scale = Vector2(2.9, 2.1)
	slash_visual.position = Vector2(0.0, 4.0)
	slash_area_visual.position = Vector2(0.0, 4.0)
	slash_outline.position = Vector2(0.0, 4.0)
	hitbox.rotation = spin_angle
	slash_visual.rotation = spin_angle
	slash_area_visual.rotation = spin_angle
	slash_outline.rotation = spin_angle
	slash_visual.scale = Vector2(2.2 * pulse, 1.55 * pulse)
	slash_area_visual.scale = Vector2(2.75, 1.95)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(0.98, 0.95, 1.0, 0.82)
	slash_area_visual.color = Color(1.0, 0.84, 0.36, 0.3)
	slash_outline.default_color = Color(1.0, 0.97, 0.78, 0.92)

func _animate_uppercut_attack() -> void:
	var progress: float = 1.0 - (attack_timer / light_uppercut_duration)
	var arc_angle: float = lerp(-0.22, -1.72, progress)
	# Barre desde los pies hasta por encima de la cabeza, algo por delante: fácil de conectar.
	var vertical_offset: float = lerp(12.0, -48.0, progress)
	var pulse: float = 1.0 + 0.1 * sin(progress * PI * 3.6)

	hitbox_shape.position = Vector2(18.0, vertical_offset)
	hitbox_shape.scale = Vector2(2.2, 3.4)
	slash_visual.position = Vector2(18.0, vertical_offset - 2.0)
	slash_area_visual.position = Vector2(20.0, vertical_offset - 2.0)
	slash_outline.position = Vector2(20.0, vertical_offset - 2.0)
	hitbox.rotation = arc_angle
	slash_visual.rotation = arc_angle
	slash_area_visual.rotation = arc_angle
	slash_outline.rotation = arc_angle
	slash_visual.scale = Vector2(1.8 * pulse, 2.9 * pulse)
	slash_area_visual.scale = Vector2(2.2, 3.35)
	slash_outline.scale = slash_area_visual.scale
	slash_visual.color = Color(1.0, 0.94, 0.72, 0.96)
	slash_area_visual.color = Color(1.0, 0.8, 0.24, 0.36)
	slash_outline.default_color = Color(1.0, 0.96, 0.72, 0.95)

func _refresh_attack_hits() -> void:
	if not _is_attack_active() or not hitbox.monitoring:
		return

	for area in hitbox.get_overlapping_areas():
		_hit_area(area)

func _hit_area(area: Area2D) -> void:
	if execution_core != null or not _is_attack_active() or combo.active:
		return

	if area in attack_targets_hit:
		return

	attack_targets_hit.append(area)
	# Compuertas rompibles: cualquier golpe las revienta sin rebote ni frenazo.
	if area.is_in_group(&"breakable_gates"):
		area.take_hit(global_position, facing, 1)
		return
	# Sierras de la fábrica: el heavy aéreo rebota en ellas y las devuelve.
	if area.has_method("deflect_by_attack"):
		if area.deflect_by_attack(self, attack_mode == ATTACK_HEAVY) and attack_mode == ATTACK_HEAVY:
			_bounce_after_hit.call_deferred()
		return
	if attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_UPPERCUT]:
		var core: Node2D = area.get_node_or_null("RubyCore")
		if core != null and core.claim(self):
			_queue_execution(core)
			return

	if attack_mode == ATTACK_SLASH and area.has_method("try_block") and area.try_block(global_position):
		Sfx.play("block")
		_on_attack_blocked(area)
		return

	if area.has_method("take_hit"):
		var speed_multiplier := heavy_speed_multiplier() if attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_UPPERCUT] else 1.0
		var damage: int = int(round(_get_attack_damage() * Ferocity.damage_multiplier() * speed_multiplier))
		if speed_multiplier >= 1.5:
			_speed_strike_feedback(area, speed_multiplier, damage)
		area.take_hit(global_position, facing, Upgrades.strike(area, _element_slot(), damage, attack_mode == ATTACK_HEAVY))
		# Ejecución certera (kit base): si el ataque fuerte lo deja sin vida, lo ejecuta en el acto.
		if attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_UPPERCUT]:
			var dying_core: Node2D = area.get_node_or_null("RubyCore")
			if dying_core != null and area.get("current_health") != null and area.current_health <= 0 and dying_core.claim(self):
				Fx.text(get_parent(), _get_target_center(area) + Vector2(0, -40), "¡EJECUCIÓN CERTERA!", Color(1.0, 0.82, 0.35))
				_queue_execution(dying_core)
				return
		var heavy_hit: bool = attack_mode in [ATTACK_HEAVY, ATTACK_HEAVY_GROUND, ATTACK_SPIN, ATTACK_UPPERCUT]
		Sfx.play("hit_heavy" if heavy_hit else "hit_light")
		# Más estilo, más impacto: los perseguidores salen despedidos más lejos.
		if area.get("knock_velocity") != null:
			area.knock_velocity *= Ferocity.impact_multiplier()
		if attack_mode == ATTACK_UPPERCUT and area.has_method("launch_to"):
			# El uppercut lo levanta: queda en el aire delante de donde estará Viridy al subir, listo para
			# seguir el combo (al menos UPPERCUT_LAUNCH_HEIGHT por encima de donde le pegó).
			var t: float = UPPERCUT_LAUNCH_RISE
			var ahead: Vector2 = global_position + Vector2(velocity.x * t, velocity.y * t + 0.5 * gravity * t * t)
			var target := Vector2(ahead.x + facing * UPPERCUT_LAUNCH_AHEAD, min(ahead.y, global_position.y - UPPERCUT_LAUNCH_HEIGHT))
			area.launch_to(target, UPPERCUT_LAUNCH_RISE, UPPERCUT_LAUNCH_HANG)
		_spawn_hit_feedback(area)
		_add_hit_style()

	if attack_mode == ATTACK_HEAVY:
		# Diferido: puede venir de la señal de colisión, donde no se puede desactivar la hitbox.
		_bounce_after_hit.call_deferred()
	elif attack_mode == ATTACK_SLASH and not is_on_floor():
		_apply_light_hit_air_boost()

func _element_slot() -> String:
	# Tipo de ataque a efectos de los elementos de las mejoras.
	match attack_mode:
		ATTACK_HEAVY, ATTACK_HEAVY_GROUND:
			return "heavy"
		ATTACK_UPPERCUT:
			return "uppercut"
		ATTACK_SLASH:
			return "light"
	return ""

func _bounce_after_hit() -> void:
	if execution_core == null:
		_bounce_out_of_heavy_attack(true)

func _on_hitbox_area_entered(area: Area2D) -> void:
	_hit_area(area)

func _start_dash() -> void:
	if dash_timer > 0.0 or _is_attack_active() or combo.blocks_dash():
		return
	if _try_wall_dash() or dash_cooldown_timer > 0.0:
		return
	execution_air_boost_active = false
	execution_air_exit = ExecutionAirExit.NONE
	block_stun_timer = 0.0

	_stop_sprint()
	long_jump_active = false
	long_jump_chain_timer = 0.0
	backflip_active = false
	backflip_chain_timer = 0.0
	wall_cling_timer = 0.0
	wall_embedded = false
	wallride_active = false
	dash_jump_buffered = false
	var move_input: float = Input.get_axis("move_left", "move_right")
	dash_direction = facing if move_input == 0.0 else (1 if move_input > 0.0 else -1)
	sprint_direction = dash_direction
	facing = dash_direction
	_update_facing_visual()
	dash_timer = dash_duration
	dash_cooldown_timer = dash_cooldown
	_set_dash_visual_active(true)
	_update_dash_visual()

func _end_dash() -> void:
	_set_dash_visual_active(false)
	var buffered_jump := dash_jump_buffered
	dash_jump_buffered = false
	if attack_buffered:
		attack_buffered = false
		_end_dash_into_attack.call_deferred()
	if _sprint_held() and is_on_floor():
		_start_sprint(dash_direction)
		velocity.x = sprint_direction * sprint_speed
		if buffered_jump:
			_try_start_sprint_jump(Input.get_axis("move_left", "move_right"))
		return
	if not is_on_floor():
		# En el aire el dash deja a velocidad de carrera; manteniendo correr se sigue corriendo
		# (y se aterriza corriendo).
		if _sprint_held():
			_start_sprint(dash_direction)
		velocity.x = dash_direction * sprint_speed
	else:
		velocity.x = dash_direction * dash_end_speed
	if buffered_jump:
		jump_buffer_timer = jump_buffer_time

func _end_dash_into_attack() -> void:
	# El ataque pulsado durante el dash sale ahora (en carrera si se sigue corriendo).
	if not _blocks_actions() and dash_timer <= 0.0 and not dead:
		_on_attack_input()

func _set_dash_visual_active(active: bool) -> void:
	dash_visual.visible = active
	dash_visual.color = dash_visual_base_color if active else Color(dash_visual_base_color.r, dash_visual_base_color.g, dash_visual_base_color.b, 0.0)

func _update_dash_visual() -> void:
	if dash_timer <= 0.0:
		return

	var progress: float = 1.0 - (dash_timer / dash_duration)
	var alpha: float = lerp(0.42, 0.0, progress)
	var width_scale: float = lerp(1.35, 0.75, progress)

	dash_visual.scale = Vector2(width_scale * facing, 1.0)
	dash_visual.color = Color(dash_visual_base_color.r, dash_visual_base_color.g, dash_visual_base_color.b, alpha)

func _locks_facing() -> bool:
	return backflip_run_direction != 0 or dash_timer > 0.0 or _uses_sprint_movement() or backflip_chain_timer > 0.0 or wall_cling_timer > 0.0 or wallride_active or wall_embedded or roar_active or mantle_active or attack_mode == ATTACK_GROUND_CHARGED or attack_mode == ATTACK_HEAVY or attack_mode == ATTACK_SPIN or attack_mode == ATTACK_LIGHT_CHARGED_AIR or attack_mode == ATTACK_HEAVY_GROUND or attack_mode == ATTACK_UPPERCUT

func _update_wall_state() -> void:
	if is_on_floor():
		wall_contact_direction = 0
		roar_air_stall_available = true
		return

	if is_on_wall():
		roar_air_stall_available = true
		wall_contact_direction = int(sign(get_wall_normal().x))
		wall_visual_direction = wall_contact_direction
	else:
		wall_contact_direction = 0

func _air_jump_capacity() -> int:
	return max_air_jumps + int(Upgrades.has("air_step"))

func _try_wall_recharge() -> void:
	if Upgrades.has("wall_recharge") and not wall_recharge_used and dash_cooldown_timer > 0.0:
		wall_recharge_used = true
		dash_cooldown_timer = 0.0

func _try_stomp_step(feet_before: Vector2) -> bool:
	var stomp := false
	if is_on_floor():
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			var platform := hit.get_collider() as Node
			if hit.get_normal().y < -0.7 and is_instance_valid(platform) and platform.is_in_group(&"stomp_platform"):
				stomp = true
				break
	elif global_position.y > feet_before.y:
		for x in [0.0, -8.0, 8.0]:
			var offset := Vector2(x, 0)
			var query := PhysicsRayQueryParameters2D.create(feet_before + offset, global_position + offset, 8)
			query.collide_with_areas = true
			query.collide_with_bodies = false
			var hit := get_world_2d().direct_space_state.intersect_ray(query)
			if hit.is_empty() or hit.normal.y > -0.55:
				continue
			var core := (hit.collider as Node).get_node_or_null("RubyCore")
			if is_instance_valid(core) and not core.boss and core.alive() and not core.dying and not core.locked:
				stomp = true
				break
	if not stomp:
		return false
	air_jumps_remaining = mini(air_jumps_remaining + 1, _air_jump_capacity())
	velocity.y = jump_velocity * 0.75
	ground_hop_rising = false
	jump_cut_available = false
	coyote_timer = 0.0
	Fx.dust(get_parent(), global_position, Vector2.UP, 5, 0.9)
	return true

func _can_wall_jump() -> bool:
	return wall_contact_direction != 0 and not is_on_floor()

func _is_wall_sliding() -> bool:
	return _can_wall_jump() and velocity.y > 0.0 and attack_mode != ATTACK_HEAVY and attack_mode != ATTACK_SPIN and attack_mode != ATTACK_LIGHT_CHARGED_AIR and attack_mode != ATTACK_UPPERCUT and dash_timer <= 0.0

func _is_attack_active() -> bool:
	return attack_mode != ATTACK_NONE

func _scrape_heavy_attack_on_wall(delta: float) -> void:
	# El heavy aéreo que choca con una pared no se clava: sigue cayendo pegado a ella (el arco empuja
	# contra la pared) hasta el suelo, donde aterriza con su onda de siempre. Metal contra metal: un
	# chispazo y un clang al tocarla y un reguero de chispas mientras raspa.
	var normal := int(sign(get_wall_normal().x))
	if normal == 0:
		normal = -facing
	var contact := global_position + Vector2(-normal * 11.0, -18.0)
	if not heavy_wall_scraping:
		heavy_wall_scraping = true
		Stats.add("wall_embeds")
		Sfx.play("block", 1.0, 0.72)
		Sfx.play("knife_hit", -2.0, 0.8)
		Fx.metal_scrape(get_parent(), contact, normal, 1.6)
		_camera_kick(0.1, 0.012)
		heavy_scrape_fx_timer = HEAVY_SCRAPE_FX_INTERVAL
		heavy_scrape_last = contact
		return
	# El surco sigue al filo frame a frame; las chispas salen a ráfagas.
	var wall_point := Vector2(contact.x - normal * 2.0, contact.y)
	Fx.scrape_streak(get_parent(), Vector2(wall_point.x, heavy_scrape_last.y), wall_point)
	heavy_scrape_last = contact
	heavy_scrape_fx_timer -= delta
	if heavy_scrape_fx_timer <= 0.0:
		heavy_scrape_fx_timer = HEAVY_SCRAPE_FX_INTERVAL
		Fx.metal_scrape(get_parent(), contact, normal, 1.0)

func is_heavy_scraping_wall() -> bool:
	return heavy_wall_scraping and attack_mode == ATTACK_HEAVY and is_on_wall()

func _apply_wall_embedded_movement(move_input: float) -> void:
	# Empuja levemente contra la pared para seguir en contacto; sin gravedad ni deslizamiento.
	velocity = Vector2(-wall_embed_normal * 20.0, 0.0)
	if jump_buffer_timer > 0.0:
		wall_embedded = false
		wall_contact_direction = wall_embed_normal
		_consume_jump_buffer()
		return
	if int(sign(move_input)) == wall_embed_normal:
		# Pulsar hacia fuera de la pared suelta el cuchillo.
		wall_embedded = false
		velocity = Vector2(wall_embed_normal * 60.0, 0.0)

func _bounce_out_of_heavy_attack(hit_enemy: bool = false) -> void:
	if attack_mode != ATTACK_HEAVY:
		return
	execution_air_exit = ExecutionAirExit.NONE
	execution_air_boost_active = false

	if hit_enemy:
		# Rebotar en un enemigo devuelve un salto aéreo (sin acumular más del máximo) y el uppercut del aire.
		air_jumps_remaining = mini(air_jumps_remaining + 1, _air_jump_capacity())
		air_uppercut_available = true
		roar_air_stall_available = true

	_cancel_attack_for_chain()
	long_jump_active = false
	# Sin ir corriendo, mantener correr al golpear convierte el rebote en uno de carrera: sale lanzado
	# hacia delante a velocidad de sprint y sigue corriendo (gana impulso en vez de quedarse en el sitio).
	if hit_enemy:
		# Cadena de rebotes: se cuenta hasta tocar el suelo.
		bounce_chain += 1
		Sfx.play("bounce", 0.0, 1.0 + 0.06 * min(bounce_chain - 1, 5))
	if hit_enemy and not is_sprinting and _sprint_held():
		_start_sprint(facing)
		Stats.add("running_bounces")
		Ferocity.add("running_bounce", 30.0, "REBOTE EN CARRERA", Ferocity.GOOD_COLOR, "bounce", bounce_chain)
	elif hit_enemy:
		Ferocity.add("bounce", 18.0, "REBOTE", Ferocity.GOOD_COLOR, "bounce", bounce_chain)
	velocity.x = -facing * charged_air_bounce_back_speed
	velocity.y = jump_velocity * (heavy_dive_bounce_ratio if heavy_trajectory == HEAVY_DIVE else heavy_bounce_vertical_ratio)
	jump_cut_available = false
	# El rebote siempre gira con el frontflip.
	frontflip_active = true
	frontflip_elapsed = 0.0
	frontflip_rotation_duration = _get_flip_airtime(velocity.y)

func _land_heavy_attack_on_floor() -> void:
	if attack_mode != ATTACK_HEAVY:
		return

	_cancel_attack_for_chain()
	velocity.x = facing * heavy_ground_impact_slide_speed
	velocity.y = 0.0
	heavy_ground_impact_wave_timer = heavy_ground_impact_wave_duration
	heavy_landing_pose_timer = HEAVY_LANDING_POSE_TIME
	# Onda expansiva (recrea las ondas de polígonos originales) y brasas verdes que se levantan del suelo y
	# quedan suspendidas un momento; las dos de PixelFX.
	Fx.shockwave(get_parent(), global_position, LANDING_JADE, 1.1)
	Fx.embers(get_parent(), global_position + Vector2(facing * 10.0, 0.0), LANDING_JADE, 1.7)

func _apply_light_hit_air_boost() -> void:
	# Cada golpe ligero que conecta en el aire la deja suspendida junto al enemigo: corta la caída y
	# también el impulso hacia arriba que trajera (salto), para seguir pegándole a la misma altura.
	velocity.y = clampf(velocity.y, light_hit_air_boost, 0.0)

# 1.0 a ritmo de carrera; sube con una curva generosa hasta 1 + HEAVY_SPEED_MAX_BONUS con el bunnyhop.
func heavy_speed_multiplier(speed: float = -1.0) -> float:
	var at := heavy_entry_speed if speed < 0.0 else speed
	var t := clampf((at - HEAVY_SPEED_FLOOR) / HEAVY_SPEED_SPAN, 0.0, 1.0)
	return 1.0 + HEAVY_SPEED_MAX_BONUS * pow(t, 1.15)

func _speed_strike_feedback(area: Area2D, multiplier: float, damage: int) -> void:
	var at := _get_target_center(area)
	Fx.impact(get_parent(), at, Fx.GOLD, 1.2 + 0.35 * multiplier)
	Fx.text(get_parent(), at + Vector2(0, -58), "¡IMPACTO VELOZ ×%.1f!  −%d" % [multiplier, damage], Color(1.0, 0.82, 0.3))
	_camera_kick(0.12 + 0.03 * multiplier, 0.016 + 0.004 * multiplier)

func _get_attack_damage() -> int:
	var multiplier := 2 if riposte_attack else 1
	match attack_mode:
		ATTACK_GROUND_CHARGED:
			return DAMAGE_GROUND_CHARGED * multiplier
		ATTACK_HEAVY:
			return DAMAGE_HEAVY * multiplier
		ATTACK_HEAVY_GROUND:
			return DAMAGE_HEAVY_GROUND * multiplier
		ATTACK_SPIN:
			return DAMAGE_SPIN * multiplier
		ATTACK_LIGHT_CHARGED_AIR:
			return DAMAGE_LIGHT_CHARGED_AIR * multiplier
		ATTACK_UPPERCUT:
			return DAMAGE_UPPERCUT
		_:
			return DAMAGE_SLASH_FINISHER if light_combo_step == 3 else DAMAGE_SLASH

func _update_facing_visual() -> void:
	pivot.scale.x = facing
	animated_sprite.flip_h = facing < 0
	dash_visual.position.x = -10.0 * facing
	dash_visual.scale.x = abs(dash_visual.scale.x) * facing

func _continue_screw_flight() -> void:
	# El lanzamiento sigue como salto largo, sin simular un frontflip ya gastado.
	screw_flight = true
	long_jump_active = true
	sprint_direction = facing
	bunnyhop_bonus = maxf(absf(velocity.x) - long_jump_horizontal_speed, 0.0)

func _wants_uppercut_attack() -> bool:
	return Input.is_action_pressed("move_up")

func _can_start_air_uppercut() -> bool:
	return air_uppercut_available

func _respawn_player() -> void:
	if is_instance_valid(death_cinematic):
		death_cinematic.cancel()
	death_cinematic = null
	animated_sprite.show()
	pistol_ammo = PISTOL_MAGAZINE
	if ailments != null:
		ailments.clear()
	release_pin(false)
	combo.cancel()
	combo.aim = false
	combo.aim_armed = false
	combo.dash_latch = false
	wrath.cancel()
	jade_fire_cooldown_timer = 0.0
	_cancel_execution()
	bunnyhop_bonus = 0.0
	bunnyhop_chain = 0
	backflip_run_direction = 0
	dead = false
	vent_rising = false
	Ferocity.reset()
	animated_sprite.rotation = 0.0
	get_tree().call_group(&"training_dummies", &"reset_dummy")
	global_position = spawn_position
	velocity = Vector2.ZERO
	facing = 1
	air_jumps_remaining = _air_jump_capacity()
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	attack_timer = 0.0
	attack_cooldown_timer = 0.0
	ground_heavy_cooldown_timer = 0.0
	dash_timer = 0.0
	dash_cooldown_timer = 0.0
	dash_direction = 1
	is_sprinting = false
	sprint_direction = 1
	sprint_turn_timer = 0.0
	sprint_turn_direction = 0
	long_jump_squat_timer = 0.0
	long_jump_active = false
	long_jump_chain_timer = 0.0
	backflip_active = false
	backflip_direction = 0
	backflip_elapsed = 0.0
	backflip_chain_timer = 0.0
	frontflip_active = false
	frontflip_elapsed = 0.0
	wall_cling_timer = 0.0
	wall_cling_direction = 0
	wall_embedded = false
	wallride_active = false
	wallride_available = true
	wall_dash_ready = true
	dash_jump_buffered = false
	mantle_active = false
	_end_roar()
	knife_throw_pose_timer = 0.0
	if is_instance_valid(thrown_knife):
		thrown_knife.queue_free()
	thrown_knife = null
	has_knife = true
	knife_changed.emit(true)
	for projectile in get_tree().get_nodes_in_group(&"projectiles"):
		projectile.queue_free()
	hitstop_end_msec = 0
	Engine.time_scale = TimeControl.base_scale()
	current_health = max_health
	light_combo_step = 0
	light_combo_window_timer = 0.0
	light_combo_queued = false
	jump_cut_available = false
	riposte_timer = 0.0
	running_attack_cooldown_timer = 0.0
	still_time = 0.0
	proud_active = false
	proud_roar_timer = 0.0
	proud_cycle_timer = 0.0
	brake_recover_timer = 0.0
	brake_pending = false
	aerial_stall_pose = false
	roar_air_stall_available = true
	flip_streak = 0
	jump_squat_timer = 0.0
	uppercut_pose_timer = 0.0
	block_stun_timer = 0.0
	shine_broken = false
	shine_durability = shine_max_durability
	shine_idle_time = 0.0
	_emit_shine_changed()
	bounce_chain = 0
	wall_recharge_used = false
	execution_chain = 0
	execution_chain_timer = 0.0
	attack_buffered = false
	combo_buffer = &""
	uppercut_chain_timer = 0.0
	riposte_attack = false
	invulnerability_timer = 0.0
	hurt_lock_timer = 0.0
	animated_sprite.modulate = Color.WHITE
	health_changed.emit(current_health, max_health)
	afterimage_timer = 0.0
	for ghost in afterimage_container.get_children():
		ghost.queue_free()
	wall_jump_lock_timer = 0.0
	wall_jump_animation_timer = 0.0
	wall_contact_direction = 0
	wall_visual_direction = 0
	attack_mode = ATTACK_NONE
	air_uppercut_available = true
	heavy_attack_visual_progress = 0.0
	attack_targets_hit.clear()
	_set_attack_active(false)
	charge_glow_material.set_shader_parameter("glow_amount", 0.0)
	_set_dash_visual_active(false)
	heavy_ground_impact_wave_timer = 0.0
	_set_impact_wave_active(false)
	impact_wave_left.position = impact_wave_left_base_position
	impact_wave_right.position = impact_wave_right_base_position
	impact_wave_left_outline.position = impact_wave_left_outline_base_position
	impact_wave_right_outline.position = impact_wave_right_outline_base_position
	_reset_attack_pose()
	_update_facing_visual()
	respawned.emit()


# ---------- Ejecución del Ruby: bloqueo local breve, sin pausar el resto del combate.

func _queue_execution(core: Node2D, rush := false, from_wrath := false) -> void:
	execution_from_wrath = from_wrath
	# Todo núcleo OPEN con vida (lo que antes era un crítico) se resuelve con el critical rush, venga del
	# heavy, del uppercut, del recall de la lanza o de cualquier otro camino. DYING y el remate final del
	# guardián siguen siendo ejecuciones directas; Wrath fuerza el Rush de jefe.
	rush = rush or _core_takes_rush(core)
	rush_hits = 0 if rush else -1
	rush_lethal = false
	rush_next = 0.0
	rush_armed = not Input.is_action_pressed("heavy_attack")
	execution_core = core
	execution_previous_z = z_index
	execution_started = false
	execution_elapsed = 0.0
	execution_direction = facing
	execution_keep_sprint = (is_sprinting or long_jump_active or _sprint_held())
	execution_bonus = bunnyhop_bonus
	execution_trajectory = HEAVY_ARC if attack_mode in [ATTACK_UPPERCUT, ATTACK_HEAVY_GROUND] else heavy_trajectory
	# La colisión puede estar emitiendo area_entered: modificar hitboxes se hace después.
	_begin_execution.call_deferred()

func _begin_execution() -> void:
	if not is_instance_valid(execution_core) or not execution_core.claimed_by(self) or dead:
		_cancel_execution()
		return
	_cancel_all_states()
	_cancel_attack_for_chain()
	z_index = 12
	# La captura consume su instante; los inputs anteriores o durante ella no se guardan.
	combo_buffer = &""
	combo_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	dash_jump_buffered = false
	attack_buffered = false
	velocity = Vector2.ZERO
	# Todas las capturas usan el ouroboros junto al núcleo, respetando el terreno.
	var target: Vector2 = execution_core.global_position + Vector2(0, 30)
	move_and_collide(target - global_position)
	animated_sprite.play(ANIMATION_RUBY_SPIN)
	_align_character_animation(animated_sprite.animation)
	animated_sprite.flip_h = execution_direction < 0
	animated_sprite.rotation = 0.0
	_align_execution_beast()
	Sfx.play("shine", -3.0, 1.25)
	execution_started = true
	if rush_hits >= 0:
		rush_hint = MASH_PROMPT.new()
		rush_hint.action = "heavy_attack"
		rush_hint.z_index = 15
		get_parent().add_child(rush_hint)
		_update_rush_hint()
		# El pesado que conecta ya es el primer golpe del machacado.
		_rush_strike(0)

func _core_takes_rush(core: Node2D) -> bool:
	if not core.has_method("rush_strike") or not core.has_method("enter_dying"):
		return false
	return core.open_time > 0.0 and not core.dying and not core.final_open

func _update_rush_hint() -> void:
	if not is_instance_valid(rush_hint) or not is_instance_valid(execution_core):
		return
	rush_hint.global_position = execution_core.global_position + Vector2(0, -96)
	rush_hint.hits = rush_hits
	rush_hint.limit = RUSH_LIMIT

func _rush_tap() -> void:
	if rush_hits >= RUSH_LIMIT or execution_elapsed < rush_next or rush_lethal:
		return
	rush_hits += 1
	rush_next = execution_elapsed + RUSH_INTERVAL
	_update_rush_hint()
	if is_instance_valid(rush_hint):
		rush_hint.pulse()
	_rush_strike(rush_hits)
	if rush_hits >= RUSH_LIMIT or rush_lethal:
		_finish_execution()

# Cada golpe del machacado baja la vida al instante con un destello dorado. Si el golpe sería letal para un
# enemigo normal, la secuencia se corta y ese golpe pasa a ser el remate.
func _rush_strike(index: int) -> void:
	if not is_instance_valid(execution_core):
		return
	var result: Dictionary = execution_core.rush_strike(self, index, RUSH_LIMIT)
	var side := 1 if index % 2 == 0 else -1
	var at: Vector2 = execution_core.global_position + Vector2(side * 14, randf_range(-10.0, 10.0))
	Fx.impact(get_parent(), at, Fx.GOLD, 1.25 + 0.06 * index)
	if int(result.get("damage", 0)) > 0:
		Fx.text(get_parent(), at + Vector2(side * 26, -40), "−%d" % int(result.damage), Color(1.0, 0.86, 0.35))
	Sfx.play("hit_heavy", -2.0, 1.0 + index * 0.05)
	_camera_kick(0.13, 0.014)
	if result.get("lethal", false):
		# Corta el machacado: el giro termina enseguida y complete() lo ejecuta.
		rush_lethal = true
		if is_instance_valid(rush_hint):
			rush_hint.dismiss()
		rush_hint = null

func _clear_rush() -> void:
	if is_instance_valid(rush_hint):
		rush_hint.dismiss()
	rush_hint = null
	rush_hits = -1
	rush_lethal = false

func _update_execution(delta: float) -> void:
	if not is_instance_valid(execution_core) or not execution_core.claimed_by(self):
		_cancel_execution()
		return
	if not execution_started:
		return
	execution_elapsed += delta
	velocity = Vector2.ZERO
	var duration := RUSH_DURATION if rush_hits >= 0 and not rush_lethal else execution_duration
	if execution_from_wrath:
		duration = WRATH_RUSH_DURATION
	var progress := clampf(execution_elapsed / maxf(duration, 0.01), 0.0, 1.0)
	if rush_hits >= 0 and not rush_lethal:
		if is_instance_valid(rush_hint):
			rush_hint.progress = progress
			rush_hint.seconds_left = maxf(duration - execution_elapsed, 0.0)
			_update_rush_hint()
		if not Input.is_action_pressed("heavy_attack"):
			rush_armed = true
		elif rush_armed and progress < 1.0 and Input.is_action_just_pressed("heavy_attack"):
			rush_armed = false
			_rush_tap()
			if execution_core == null:
				return
	animated_sprite.rotation = execution_direction * TAU * smoothstep(0.0, 1.0, progress) * (2 if rush_hits >= 0 else 1)
	_align_execution_beast()
	mane_emitter.follow(animated_sprite, execution_direction, not dead, Ferocity.style_color())
	Ferocity.update_airtime(delta, false, false)
	if progress >= 1.0:
		_finish_execution()

func _align_execution_beast() -> void:
	# El centro permanece en el núcleo, sin orbitar con la cabeza larga.
	animated_sprite.position = to_local(execution_core.global_position)

func register_execution(boss: bool) -> int:
	# Un eslabón más de la cadena; en el Gauntlet cada uno da un rubí más que el anterior.
	execution_chain += 1
	execution_chain_timer = EXECUTION_CHAIN_WINDOW
	if Upgrades.active:
		var gained: int = Upgrades.chain_rubies(execution_chain, boss)
		Upgrades.add_rubies(gained)
		Upgrades.add_focus(Upgrades.FOCUS_PER_EXECUTION)
		Fx.text(get_parent(), global_position + Vector2(0, -84), "+%d RUBÍ%s" % [gained, "" if gained == 1 else "ES"], Upgrades.RUBY_COLOR.lightened(0.25))
		Sfx.play("ruby_gain", 0.0, 1.0 + 0.05 * minf(execution_chain - 1, 6))
	return execution_chain

func _finish_execution() -> void:
	var core := execution_core
	var boss: bool = core.boss
	if execution_from_wrath:
		core._restore_stasis()
		core.complete(self, rush_hits, rush_lethal)
		_clear_rush()
		z_index = execution_previous_z
		execution_core = null
		execution_started = false
		execution_from_wrath = false
		animated_sprite.rotation = 0.0
		wrath.finish_boss_rush(true)
		return
	var final: bool = core.complete(self, rush_hits, rush_lethal)
	_clear_rush()
	z_index = execution_previous_z
	execution_core = null
	execution_started = false
	attack_cooldown_timer = 0.0
	ground_heavy_cooldown_timer = 0.0
	animated_sprite.rotation = 0.0
	heal((boss_execution_heal if boss else execution_heal) if final else critical_heal)
	if final:
		Ferocity.add("ruby_execution", 50.0, "RUBY ABSORBIDO", Color(1.0, 0.25, 0.3), "execution", register_execution(boss))
	else:
		Ferocity.add("ruby_critical", 35.0, "NÚCLEO DAÑADO", Color(1.0, 0.25, 0.3))
	_camera_kick(0.3, 0.025)
	facing = execution_direction
	bunnyhop_bonus = execution_bonus
	var keep_running := (execution_keep_sprint or _sprint_held())
	running_attack_cooldown_timer = 0.0
	dash_cooldown_timer = 0.0
	# Recompensa de movimiento: ejecutar devuelve el salto aéreo y el uppercut para encadenar en el aire.
	air_jumps_remaining = _air_jump_capacity()
	air_uppercut_available = true
	uppercut_pose_timer = 0.0
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	combo_buffer = &""
	combo_buffer_timer = 0.0
	attack_mode = ATTACK_HEAVY
	heavy_trajectory = execution_trajectory
	_bounce_out_of_heavy_attack(true)
	execution_air_exit = ExecutionAirExit.BOUNCE_FLIP
	if keep_running:
		_start_sprint(execution_direction)
		execution_air_boost_active = true
		velocity.x = execution_direction * (sprint_speed + execution_air_exit_boost)
		execution_air_exit = ExecutionAirExit.LAUNCH
	# Despegar aquí actualiza is_on_floor: la corrida no puede anular el rebote al tick siguiente.
	move_and_slide()
	_update_facing_visual()
	_update_character_animation()

func _interrupt_execution_air_exit() -> void:
	if execution_air_exit not in [ExecutionAirExit.BOUNCE_FLIP, ExecutionAirExit.LAUNCH, ExecutionAirExit.APEX_FLIP]:
		return
	var action_requested := jump_buffer_timer > 0.0 or combo_buffer != &""
	for action in [&"jump", &"attack", &"heavy_attack", &"dash", &"roar", &"throw_knife"]:
		action_requested = action_requested or Input.is_action_just_pressed(action)
	if action_requested:
		# Solo cancela la presentación. El salto o ataque conserva sus reglas y recursos normales.
		frontflip_active = false
		execution_air_exit = ExecutionAirExit.NONE

func _update_execution_air_exit() -> void:
	if not frontflip_active or _is_attack_active() or roar_active or dash_timer > 0.0:
		execution_air_exit = ExecutionAirExit.NONE
		return
	if execution_air_exit == ExecutionAirExit.UPPERCUT_RISE and velocity.y >= -gravity * uppercut_flip_lead_time:
		# Se transforma de vuelta antes del ápice: el flip cruza la subida y la caída con gravedad normal.
		execution_air_exit = ExecutionAirExit.UPPERCUT_FLIP
		frontflip_elapsed = 0.0
		frontflip_rotation_duration = maxf(uppercut_flip_duration, 0.01)
	if execution_air_exit == ExecutionAirExit.UPPERCUT_FLIP:
		if frontflip_elapsed >= frontflip_rotation_duration and velocity.y >= 0.0:
			frontflip_active = false
			aerial_stall_pose = true
			execution_air_exit = ExecutionAirExit.NONE
		return
	if execution_air_exit == ExecutionAirExit.LAUNCH and velocity.y >= 0.0:
		execution_air_exit = ExecutionAirExit.APEX_FLIP
		frontflip_elapsed = 0.0
		frontflip_rotation_duration = maxf(execution_apex_flip_duration, 0.01)
	if execution_air_exit == ExecutionAirExit.APEX_FLIP:
		if frontflip_elapsed < frontflip_rotation_duration:
			velocity.y = 0.0
		else:
			execution_air_exit = ExecutionAirExit.NONE

func _cancel_execution() -> void:
	_clear_rush()
	execution_air_exit = ExecutionAirExit.NONE
	if execution_started:
		z_index = execution_previous_z
	if is_instance_valid(execution_core):
		execution_core.release_claim(self)
	execution_core = null
	execution_started = false
	execution_elapsed = 0.0
	if execution_from_wrath:
		execution_from_wrath = false
		wrath.finish_boss_rush(false)
	if is_instance_valid(animated_sprite):
		animated_sprite.rotation = 0.0
