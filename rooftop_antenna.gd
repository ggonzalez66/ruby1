extends "res://extractor.gd"

# Antena concentradora de la azotea de la arena del guardián: recoge la energía de los rubíes de toda la
# fábrica en una bola de cristal rojo y la dispara hacia la Ciudad Negra. Es el último objetivo de cada
# enfrentamiento: se desbloquea al vencer al guardián (run_encounter.gd abre la escotilla) y al ejecutarla
# termina la etapa. Igual que un extractor: el rubí de la bola es su vida y con la bola apagada se ejecuta.
# Dibuja también el cielo nocturno de la azotea (por encima del techo de la arena no hay decorado).

const MAST := Vector2(150, 330)
const CRYSTAL := Color(1.0, 0.1, 0.2)

var sky: Node2D

func _ready() -> void:
	max_health = 24
	ruby_reward = 6
	impact_offset = Vector2(0, -170)
	super()
	add_to_group(&"rooftop_antennas")
	sky = Node2D.new()
	sky.name = "RooftopSky"
	sky.z_index = -60
	sky.z_as_relative = false
	sky.draw.connect(_draw_sky)
	add_child(sky)

func _body_size() -> Vector2:
	return MAST

func _destroyed_text() -> String:
	return "¡ANTENA DESTRUIDA!  LA CIUDAD SE QUEDA SIN RUBÍES  +%d" % ruby_reward

func _process(delta: float) -> void:
	super(delta)
	if is_instance_valid(sky):
		sky.queue_redraw()

func _draw() -> void:
	var shake := Vector2(randf_range(-3, 3), 0) if shake_left > 0.0 else Vector2.ZERO
	var tint := Color(1.6, 1.3, 1.3) if flash_left > 0.0 else Color.WHITE
	# Base de hormigón con franjas.
	draw_rect(Rect2(-110, -24, 220, 24), STEEL_DARK)
	var x := -110.0
	while x < 110.0:
		draw_rect(Rect2(x, -24, 12, 6), HAZARD_YELLOW if int((x + 110.0) / 12.0) % 2 == 0 else STEEL_DARK)
		x += 12.0
	if broken:
		# Mástil partido y la bola hecha añicos.
		draw_colored_polygon(PackedVector2Array([Vector2(-50, -24), Vector2(-30, -150), Vector2(-4, -110), Vector2(18, -190), Vector2(50, -24)]), STEEL_DARK)
		for index in range(4):
			var t := fmod(clock * 0.5 + index * 0.25, 1.0)
			draw_circle(Vector2(-24 + index * 18, -150 - t * 140), 12 + 20 * t, Color(0.2, 0.2, 0.22, 0.5 * (1.0 - t)))
		return
	if not active:
		tint = Color(0.6, 0.6, 0.65)
	var base := shake
	# Mástil de celosía.
	for side in [-1.0, 1.0]:
		draw_line(base + Vector2(side * 60, -24), base + Vector2(side * 18, -280), STEEL_LIGHT * tint, 6.0)
	var y := -40.0
	var flip := 1.0
	while y > -270.0:
		var w0 := lerpf(60.0, 18.0, (-y - 24.0) / 256.0)
		var w1 := lerpf(60.0, 18.0, (-y + 6.0) / 256.0)
		draw_line(base + Vector2(-w0 * flip, y), base + Vector2(w1 * flip, y - 30.0), STEEL * tint, 3.0)
		y -= 30.0
		flip = -flip
	# Platos receptores que apuntan a los lados.
	for side in [-1.0, 1.0]:
		var dish := base + Vector2(side * 44, -150)
		draw_line(dish - Vector2(side * 14, 0), dish, STEEL_DARK, 5.0)
		draw_arc(dish + Vector2(side * 10, 0), 26.0, PI * 0.5 + (0.0 if side > 0 else PI), PI * 1.5 + (0.0 if side > 0 else PI), 12, STEEL_LIGHT * tint, 5.0)
	# Bola de cristal: su rubí es la vida de la antena.
	var orb := base + Vector2(0, -305)
	var pulse := 0.55 + 0.45 * sin(clock * 6.0)
	draw_rect(Rect2(orb + Vector2(-26, 22), Vector2(52, 12)), STEEL_DARK)
	draw_circle(orb, 34.0, Color(0.12, 0.03, 0.05))
	var energy := liquid if active else 0.15
	draw_circle(orb, 30.0 * (0.25 + 0.75 * energy), CRYSTAL.lerp(Color(1, 0.6, 0.65), 0.35 * pulse))
	draw_circle(orb, 52.0 + 8.0 * pulse, Color(CRYSTAL, 0.14 * energy))
	draw_circle(orb + Vector2(-10, -12), 7.0, Color(1, 1, 1, 0.35))
	draw_arc(orb, 34.0, 0.0, TAU, 32, Color(1, 0.8, 0.85, 0.5), 2.0)
	if exposed:
		var core_pulse := 0.5 + 0.5 * sin(clock * 12.0)
		draw_circle(base + impact_offset, 34.0 + 6.0 * core_pulse, Color(CRYSTAL, 0.18 + 0.2 * core_pulse))
		draw_circle(base + impact_offset, 14.0, CRYSTAL.lightened(0.3 * core_pulse))
	elif not active:
		# Mientras el guardián vive: candado sobre la base.
		draw_rect(Rect2(base + Vector2(-16, -70), Vector2(32, 26)), Color(0.85, 0.7, 0.2))
		draw_arc(base + Vector2(0, -70), 11.0, PI, TAU, 10, Color(0.85, 0.7, 0.2), 4.0)

# Haz de energía: sale de la bola hacia la Ciudad Negra (arriba a la derecha), con pulsos que viajan.
func _draw_plume() -> void:
	if broken or not active or not is_instance_valid(plume):
		return
	var orb := Vector2(0, -305)
	var target := orb + Vector2(1400, -900)
	var width := 10.0 * (0.4 + 0.6 * liquid)
	plume.draw_line(orb, target, Color(CRYSTAL, 0.25), width * 2.4)
	plume.draw_line(orb, target, Color(1.0, 0.55, 0.6, 0.7), width)
	for index in range(5):
		var t := fmod(clock * 0.8 + index / 5.0, 1.0)
		plume.draw_circle(orb.lerp(target, t), width * 1.2, Color(1.0, 0.75, 0.8, 0.8 * (1.0 - t)))

func _draw_sky() -> void:
	# Cielo nocturno sobre el techo y la silueta de la ciudad al fondo.
	var area := Rect2(-2600, -1300, 5200, 1290)
	sky.draw_rect(area, Color(0.05, 0.04, 0.09))
	sky.draw_rect(Rect2(area.position.x, -420, area.size.x, 410), Color(0.14, 0.05, 0.08))
	for index in range(60):
		var px := area.position.x + fposmod(index * 389.0, area.size.x)
		var py := area.position.y + fposmod(index * 211.0, 900.0)
		var blink := 0.5 + 0.5 * sin(clock * 2.0 + index)
		sky.draw_circle(Vector2(px, py), 1.5, Color(1, 1, 1, 0.3 + 0.4 * blink))
	# Ciudad Negra: torres con ventanas rojas.
	var bx := area.position.x
	var n := 0
	while bx < area.end.x:
		var w := 80.0 + fposmod(n * 53.0, 90.0)
		var h := 120.0 + fposmod(n * 97.0, 260.0)
		sky.draw_rect(Rect2(bx, -10.0 - h, w, h), Color(0.07, 0.05, 0.08))
		for row in range(int(h / 40.0)):
			if (n + row) % 3 == 0:
				sky.draw_rect(Rect2(bx + 14, -10.0 - h + 16 + row * 40, 8, 10), Color(1.0, 0.2, 0.25, 0.5))
		bx += w + 20.0
		n += 1
