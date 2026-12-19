#!/usr/bin/env python3
"""Genera sun_world.tscn: el mundo espiritual dentro del sol (final de la run, tras la Araña Colosal).

Uso: python3 tools/generate_sun_world.py   (desde la raíz del proyecto)

La carrera al Ruby contra el León Blanco: un circuito horizontal (como Escalera al cielo) de cuatro tramos
sobre un mar de lava, con los peligros de la fábrica. Todo quita vida; los checkpoints guardan la posición
(no curan) y morir te devuelve a la salida del sol con el reloj corriendo (sun_race.gd).
- Tramo 1 · La recta de las sierras: suelo con fosos de lava y sierras en el riel. Para ganar velocidad.
- Tramo 2 · La subida del vapor: respiraderos que lanzan a cornisas, chimenea de walljumps y rebotes.
- Tramo 3 · El descenso de las prensas: escalones que bajan bajo prensas y plataformas que caen.
- Tramo 4 · La prueba final: todo mezclado sobre la lava (caídas, espíritus, géiseres y una sierra).
- Meta: el Ruby1 sobre su pedestal.

El León Blanco corre la primera vez una ruta de referencia (fantasma artificial de dificultad moderada)
que se genera aquí a partir del trazado; después corre tu mejor tiempo si es más rápido (sun_race.gd).
CIRCUIT_VERSION: súbelo al mover checkpoints, prensas o tramos (los récords viejos dejan de competir).
"""

import math

from level_kit import *  # noqa: F401,F403 (escena S, recursos y helpers comunes)

CIRCUIT_VERSION = 1
W = 16000
TOP = -2600
LAVA_Y = 60
LAVA = S.ext_res("Script", "res://lava.gd", "20_lava")
FALLING = S.ext_res("Script", "res://falling_platform.gd", "21_falling")
GEYSER = S.ext_res("Script", "res://lava_geyser.gd", "22_geyser")
SUN_BACKGROUND = S.ext_res("Script", "res://sun_background.gd", "23_sunbg")
RUBY = S.ext_res("Script", "res://ruby_crystal.gd", "15_ruby")
FACTORY_HAZARD = S.ext_res("Script", "res://factory_hazard.gd", "24_hazard")
RACE = S.ext_res("Script", "res://sun_race.gd", "25_race")
# Pálidos y fríos: se leen bien contra el naranja del sol.
SPIRIT = color(0.7, 0.92, 1.25)
LAVA_DAMAGE = 12
# Fantasma de referencia: velocidad en el suelo y en el aire (moderada: correr sin parar la gana).
LION_RUN = 410.0
LION_AIR = 460.0

S.node("SunBackground", "ParallaxBackground", {"script": f'ExtResource("{SUN_BACKGROUND}")', "world_height": f"{-TOP:g}"})
block("BoundaryLeft", -60, 0, TOP, 400, SUN_STYLE)
block("BoundaryRight", W, W + 60, TOP, 400, SUN_STYLE)
block("BoundaryTop", -60, W + 60, TOP - 60, TOP, SUN_STYLE)
block("LavaBed", 0, W, LAVA_Y + 60, 400, SUN_STYLE)


def ground(a, b, y=0):
    """Tierra firme desde la superficie y hasta el lecho de lava."""
    block(unique("Ground"), a, b, y, 400 if y >= -40 else y + 60, SUN_STYLE)


def ledge(a, b, y, thickness=40):
    block(unique("Ledge"), a, b, y, y + thickness, SUN_STYLE)


LAVA_CHUNK = 640


def lava(a, b):
    """Lava en tramos de hasta LAVA_CHUNK px: cada tramo solo se anima cuando está en pantalla."""
    count = max(1, math.ceil((b - a) / LAVA_CHUNK))
    step = (b - a) / count
    for i in range(count):
        x0, x1 = a + step * i, a + step * (i + 1)
        S.node(unique("Lava"), "Area2D", {
            "position": vec((x0 + x1) / 2, LAVA_Y), "script": f'ExtResource("{LAVA}")',
            "size": vec(x1 - x0, 40), "damage": LAVA_DAMAGE,
        })


def falling(x, y, width=140):
    S.node(unique("Falling"), "StaticBody2D", {
        "position": vec(x, y + 12), "script": f'ExtResource("{FALLING}")', "size": vec(width, 24),
    })


def geyser(x, phase=0.0, period=3.2):
    S.node(unique("Geyser"), "Area2D", {
        "position": vec(x, LAVA_Y), "script": f'ExtResource("{GEYSER}")',
        "phase": f"{phase:g}", "period": f"{period:g}", "height": "420",
    })


def spirit(x, y, **props):
    """Espíritu del sol (dummy volador invencible) para rebotar con el heavy."""
    dummy(unique("Spirit"), x, y, aerial=True, max_health=9999, modulate=SPIRIT, **props)


def hazard(kind, x, y, **props):
    values = {"position": vec(x, y), "script": f'ExtResource("{FACTORY_HAZARD}")', "kind": f'"{kind}"'}
    for key, value in props.items():
        values[key] = vec(*value) if isinstance(value, tuple) else (f"{value:g}" if isinstance(value, float) else str(value))
    S.node(unique(kind.capitalize()), "Area2D", values)


def saw(x, y, travel, period=2.4, phase=0.0):
    hazard("saw", x, y, travel=float(travel), period=period, phase=phase, damage=14)


def steam(x, y):
    hazard("steam", x, y, size=(90, 300), launch_speed=1000.0)


def crusher(x, y, width=170, height=300, period=2.4, phase=0.0):
    hazard("crusher", x, y, size=(width, height), period=period, phase=phase, damage=16)


def race_checkpoint(name, x, y):
    S.node(name, "Area2D", {"position": vec(x, y), "script": f'ExtResource("{CHECKPOINT}")', "heal_fraction": "0.0"})


def title(name, x, y, text):
    floor_title(name, x, y - 460, text)


# ---------------------------------------------------------------- Tramo 1 · la recta de las sierras
pits = [(1100, 1350), (2300, 2600), (3500, 3800)]
edges = [0] + [p for pit in pits for p in pit] + [5200]
for a, b in zip(edges[0::2], edges[1::2]):
    ground(a, b)
for a, b in pits:
    lava(a, b)
race_checkpoint("CheckpointStart", 150, 0)
title("TitleRace", 140, 0, "EL CORAZÓN DEL SOL · LA CARRERA")
title("TitleSaws", 1500, 0, "TRAMO 1 · LA RECTA DE LAS SIERRAS")
sign("SignRace", 420, 0, "El León Blanco",
     "Llega al Ruby antes que el León Blanco. Todo quema: los checkpoints guardan tu posición, no tu vida.\n"
     "Si caes, vuelves a la salida del sol y el reloj sigue corriendo.", 380)
saw(1800, 0, 420, 2.2)
saw(3050, 0, 520, 2.6, 0.7)
saw(4250, 0, 360, 2.0, 1.3)
spirit(2450, -170)
spirit(3650, -180, move_offset=(0, -50), move_period=2.4)
race_checkpoint("CheckpointSteam", 4500, 0)

# ---------------------------------------------------------------- Tramo 2 · la subida del vapor
lava(5200, W)
title("TitleSteam", 4700, -300, "TRAMO 2 · LA SUBIDA DEL VAPOR")
steam(5000, 0)
ledge(5150, 5700, -290)
steam(5580, -290)
ledge(5720, 6740, -580)
# Chimenea de walljumps: se entra por debajo de la pared izquierda y se sale por encima de la derecha.
block("ShaftWallLeft", 6440, 6480, -1320, -730, SUN_STYLE)
block("ShaftWallRight", 6740, 6780, -1150, -580, SUN_STYLE)
ledge(6780, 7600, -1150)
spirit(7720, -1250, move_offset=(0, -60), move_period=2.2)
ledge(7850, 8350, -1100)
race_checkpoint("CheckpointPress", 8150, -1100)

# ---------------------------------------------------------------- Tramo 3 · el descenso de las prensas
title("TitleCrushers", 8400, -1100, "TRAMO 3 · EL DESCENSO DE LAS PRENSAS")
steps = [(8500, 8900, -950, None), (9050, 9450, -800, 9250), (9600, 10000, -650, 9800)]
for a, b, y, press in steps:
    ledge(a, b, y)
for index, (a, b, y, press) in enumerate(steps):
    if press:
        crusher(press, y, phase=index * 0.8)
falling(10150, -560, 130)
falling(10370, -470, 130)
ledge(10560, 10960, -350)
crusher(10760, -350, phase=0.4)
ledge(11100, 11800, -200)
race_checkpoint("CheckpointFinal", 11600, -200)

# ---------------------------------------------------------------- Tramo 4 · la prueba final
title("TitleFinal", 11800, -200, "TRAMO 4 · LA PRUEBA FINAL")
falling(12000, -260, 130)
spirit(12250, -420, move_offset=(0, -70), move_period=2.2)
falling(12500, -300, 120)
ledge(12750, 12950, -250, 30)
ledge(13100, 13600, -220, 30)
saw(13350, -220, 360, 2.0)
geyser(13800, 0.5, 2.6)
falling(13950, -260, 120)
ledge(14200, 14380, -240, 30)
spirit(14500, -390, orbit_radius=50.0, move_period=2.6)

# ---------------------------------------------------------------- Meta · el Ruby
ground(14700, W, -200)
RUBY_X = 15350
block("RubyPedestalStep", RUBY_X - 310, RUBY_X + 310, -280, -200, SUN_STYLE)
block("RubyPedestal", RUBY_X - 140, RUBY_X + 140, -380, -280, SUN_STYLE)
S.node("Ruby1", "Area2D", {"position": vec(RUBY_X, -380), "script": f'ExtResource("{RUBY}")'})

# ---------------------------------------------------------------- Ruta del León Blanco (referencia)
# (tipo, x, y) desde el punto anterior: run = por el suelo, jump = salto en arco, up = lanzado hacia arriba,
# wall = rebote de pared a pared. Los pies del león quedan sobre esas posiciones.
ROUTE = [
    ("run", 200, 0), ("run", 1040, 0), ("jump", 1420, 0), ("jump", 1950, 0), ("run", 2240, 0),
    ("jump", 2680, 0), ("jump", 3250, 0), ("run", 3440, 0), ("jump", 3880, 0), ("jump", 4400, 0),
    ("run", 5000, 0), ("up", 5000, -380), ("jump", 5300, -290), ("run", 5580, -290), ("up", 5580, -690),
    ("jump", 5900, -580), ("run", 6600, -580), ("wall", 6500, -760), ("wall", 6720, -900),
    ("wall", 6500, -1040), ("wall", 6720, -1180), ("jump", 6900, -1150), ("run", 7520, -1150),
    ("jump", 7720, -1300), ("jump", 7950, -1100), ("run", 8800, -1100), ("jump", 8700, -950),
    ("run", 8880, -950), ("jump", 9150, -800), ("run", 9420, -800), ("jump", 9700, -650),
    ("run", 9980, -650), ("jump", 10150, -560), ("jump", 10370, -470), ("jump", 10650, -350),
    ("run", 10940, -350), ("jump", 11200, -200), ("run", 11780, -200), ("jump", 12000, -260),
    ("jump", 12250, -470), ("jump", 12500, -300), ("jump", 12820, -250), ("jump", 13150, -220),
    ("run", 13560, -220), ("jump", 13950, -260), ("jump", 14280, -240), ("jump", 14500, -440),
    ("jump", 14800, -200), ("run", RUBY_X - 200, -200), ("jump", RUBY_X - 20, -380),
]
# 0 correr · 1 subir · 2 pared · 3 quieto · 4 cayendo (sun_race.gd elige la animación).
ANIM = {"run": 0, "jump": 1, "up": 1, "wall": 2}
STEP = 1.0 / 15.0


def build_route():
    samples = []
    t = 0.0
    x0, y0 = ROUTE[0][1], ROUTE[0][2]
    samples += [t, x0, y0, 3]
    for kind, x1, y1 in ROUTE[1:]:
        distance = math.hypot(x1 - x0, y1 - y0)
        if kind == "run":
            duration = max(distance / LION_RUN, STEP)
        elif kind == "wall":
            duration = 0.34
        elif kind == "up":
            duration = max(abs(y1 - y0) / 900.0, 0.3)
        else:
            duration = max(abs(x1 - x0) / LION_AIR, 0.42)
        arc = 0.0 if kind in ("run", "up") else max(60.0, abs(x1 - x0) * 0.22)
        count = max(int(duration / STEP), 1)
        for i in range(1, count + 1):
            u = i / count
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * u - arc * 4.0 * u * (1.0 - u)
            anim = ANIM[kind]
            if kind == "jump" and u > 0.5:
                anim = 4
            samples += [t + duration * u, x, y, anim]
        t += duration
        x0, y0 = x1, y1
    return samples, t


route, lion_time = build_route()
S.node("SunRace", "Node", {
    "script": f'ExtResource("{RACE}")',
    "circuit_version": CIRCUIT_VERSION,
    "start_position": vec(200, -2),
    "reference_route": "PackedFloat32Array(" + ", ".join(f"{v:.2f}" for v in route) + ")",
})

# ---------------------------------------------------------------- Viridy, HUD y menús
player_and_ui(200, -2, {
    "title_text": '"RUBY1"',
    "message_text": '"Te fundiste con el Ruby1 en el corazón del sol."',
    "final_screen": "true",
})

S.write(PROJECT / "sun_world.tscn")
print("sun_world.tscn generado con", len(S.nodes), "nodos; León Blanco de referencia:", f"{lion_time:.1f} s")
