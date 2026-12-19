#!/usr/bin/env python3
"""Genera las escenas de combate de la run del mapa (RunState):

  factory_outdoor[_b.._f].tscn  Fase 1 · afueras (9200 px): ruta alta rápida con peligros, ruta baja segura,
                                recintos de extracción con compuertas rompibles; la puerta se abre al romper
                                los extractores activos.
  factory_indoor[_b.._f].tscn   Fase 2 · dentro (6800 px, cuatro pisos): escaleras, pozos de walljump,
                                prensas, sierras, láseres y recintos; la puerta del guardián arriba.
  factory_boss.tscn     Fase 3 · la sala del guardián: uno que aún no se venció en la run; mejora gratis.
  tower_finale.tscn     La Torre: los tres guardianes juntos y, al vencerlos, el sol.

Uso: python3 tools/generate_run_stages.py   (desde la raíz del proyecto)

Los enemigos son Marker2D bajo "Spawns" con metadata kind / min_depth: el director (run_encounter.gd)
saca los que tocan según la profundidad de la run (min_depth <= enfrentamiento actual).
"""

import importlib

import level_kit

FLOOR = 440
# Las paredes trepables que cuelgan (pozos, pilares) terminan a esta altura sobre el piso de abajo: los
# bunnyhops, el full hop y el salto largo + frontflip pasan por debajo sin tocarlas; para trepar hay que
# subir con doble salto y engancharse.
SHAFT_CLEARANCE = 180
# Largo de las paredes de enredaderas que cuelgan en la arena del guardián: solo lo justo para un wallrun
# y subir (referencia del usuario).
ARENA_VINE_WALL = 140


AIR_KINDS = ("flyer", "stinger", "restorer", "bush", "hawk")


def snap_spawn(spawn, surfaces, solids):
    kind, x, y = spawn[:3]
    if kind in AIR_KINDS:
        return spawn

    def standable(px, py):
        on_top = any(a + 30 <= px <= b - 30 and top == py for a, b, top in surfaces)
        buried = any(a - 20 <= px <= b + 20 and top < py - 10 and bottom > py - 60 for a, b, top, bottom in solids)
        return on_top and not buried

    levels = [y] + sorted({top for _, _, top in surfaces if top != y}, key=lambda top: abs(top - y))
    for level in levels:
        for step in range(0, 41):
            for dx in ((0,) if step == 0 else (step * 60, -step * 60)):
                if standable(x + dx, level):
                    return (kind, x + dx, level) + tuple(spawn[3:])
    return spawn


# Vuelta del León Rojo: las escenas *_rev.tscn usan la misma geometría, pero Viridy arranca donde la ida
# terminaba (antena / puerta de salida) y hay un ReturnExit en la entrada original. REVERSE se activa mientras
# se genera una de ellas; LAST_EXIT guarda dónde quedó la salida de la ida para poner ahí al jugador.
REVERSE = False
LAST_EXIT = (0, 0)


def return_exit(K, x, y, width=160, height=300):
    script = K.S.ext_res("Script", "res://return_exit.gd", "29_return_exit")
    K.S.node("ReturnExit", "Area2D", {"position": K.vec(x, y), "script": f'ExtResource("{script}")',
                                      "size": K.vec(width, height)})


def scene(K, director_props, spawns, build, player_x, player_y=-2, background=None):
    """Monta una escena: decorado y bloques (build), Spawns, director y el jugador con la interfaz.
    Los puestos de tierra se ajustan a la superficie real más cercana (las salas tienen canales, fosos y
    huecos generados): nunca aparecen flotando ni dentro de un bloque."""
    if background is not None:
        K.background(altitude_offset=background)
    surfaces, solids = [], []
    original_block, original_catwalk = K.block, K.catwalk

    def block(name, x0, x1, y_top, y_bottom, style=K.GROUND, top_only=False, solid=True):
        # Las estructuras de fondo solo aportan su borde superior; los adornos sin colisión, nada.
        if solid:
            surfaces.append((x0, x1, y_top))
            if not top_only:
                solids.append((x0, x1, y_top, y_bottom))
        original_block(name, x0, x1, y_top, y_bottom, style, top_only, solid)

    def catwalk(name, x0, x1, y_top, thickness=20, style=K.METAL):
        surfaces.append((x0, x1, y_top))
        original_catwalk(name, x0, x1, y_top, thickness, style)

    K.block, K.catwalk = block, catwalk
    build(K)
    K.block, K.catwalk = original_block, original_catwalk
    spawns = [snap_spawn(spawn, surfaces, solids) for spawn in spawns]
    K.S.node("Spawns", "Node2D")
    for index, spawn in enumerate(spawns):
        kind, x, y = spawn[:3]
        min_depth = spawn[3] if len(spawn) > 3 else 1
        K.S.node(f"Spawn{index + 1}", "Marker2D", {
            "position": K.vec(x, y),
            "metadata/kind": f'"{kind}"',
            "metadata/min_depth": min_depth,
        }, parent="Spawns")
    director = K.S.ext_res("Script", "res://run_encounter.gd", "20_run_director")
    props = {"script": f'ExtResource("{director}")', "spawns_path": 'NodePath("../Spawns")'}
    props.update(director_props)
    K.S.node("RunDirector", "Node2D", props)
    if callable(player_x):
        player_x, player_y = player_x()
    K.player_and_ui(player_x, player_y, {"title_text": '"RUN"', "final_screen": "true"})


def decor(K, mode, area, **extra):
    script = K.S.ext_res("Script", "res://factory_decor.gd", "21_decor")
    props = {"script": f'ExtResource("{script}")', "mode": f'"{mode}"',
             "area": f"Rect2({area[0]:g}, {area[1]:g}, {area[2]:g}, {area[3]:g})"}
    props.update(extra)
    K.S.node("FactoryDecor", "Node2D", props)


def camera(K, name, x, y, aim, sweep=35, period=4.0, turret=False):
    """Cámara de seguridad (security_camera.gd): aim en grados (0 derecha, 90 abajo).
    turret=True: la variante torreta, que dispara balas de pistola en vez de dar la alarma."""
    script = K.S.ext_res("Script", "res://security_camera.gd", "23_camera")
    props = {"position": K.vec(x, y), "script": f'ExtResource("{script}")',
             "aim_angle": f"{aim:g}", "sweep": f"{sweep:g}", "period": f"{period:g}"}
    if turret:
        props["turret"] = "true"
    K.S.node(name, "Area2D", props)


def water(K, name, x0, x1, y_surface, depth):
    """Agua (water_zone.gd): dentro Viridy se mueve lenta y pesada."""
    script = K.S.ext_res("Script", "res://water_zone.gd", "24_water")
    K.S.node(name, "Node2D", {"position": K.vec((x0 + x1) / 2, y_surface), "script": f'ExtResource("{script}")',
                              "size": K.vec(x1 - x0, depth)})


def door(K, name, x, y, label):
    script = K.S.ext_res("Script", "res://factory_door.gd", "22_door")
    K.S.node(name, "Area2D", {"position": K.vec(x, y), "script": f'ExtResource("{script}")',
                              "label_text": f'"{label}"'})


# ---------------------------------------------------------------- Piezas del rework de speedrun
# Las fases 1 y 2 ya no se ganan limpiando enemigos: hay que encontrar y romper los extractores de rubí
# activos (extractor.gd) que el director elige con la semilla de la run entre los puestos de cada sala.
# Cada puesto está en un recinto que se atraviesa rompiendo compuertas de un golpe (breakable_gate.gd).
# Las salas son mucho más grandes, con una ruta alta rápida llena de peligros (factory_hazard.gd) y una ruta
# baja más segura pero lenta; desde arriba siempre se puede bajar y hay subidas repartidas para volver.

import random

JUMP_STEP = 170          # desnivel cómodo con doble salto
SAFE_GAP = (170, 220)    # hueco entre pasarelas que se salta sin carrera


def gate(K, name, x, floor_y, height=200, width=40, locked=False):
    script = K.S.ext_res("Script", "res://breakable_gate.gd", "25_gate")
    props = {"position": K.vec(x, floor_y), "script": f'ExtResource("{script}")', "size": K.vec(width, height)}
    if locked:
        props["locked"] = "true"
    K.S.node(name, "Area2D", props)


def extractor(K, name, x, floor_y, route):
    script = K.S.ext_res("Script", "res://extractor.gd", "26_extractor")
    K.S.node(name, "Area2D", {"position": K.vec(x, floor_y), "script": f'ExtResource("{script}")',
                              "metadata/route": f'"{route}"'})


def hazard(K, name, kind, x, floor_y, size, period=2.6, phase=0.0, active=0.9, warn=0.55, damage=14, travel=0, launch=None):
    script = K.S.ext_res("Script", "res://factory_hazard.gd", "27_hazard")
    props = {"position": K.vec(x, floor_y), "script": f'ExtResource("{script}")', "kind": f'"{kind}"',
             "size": K.vec(*size), "period": f"{period:g}", "phase": f"{phase:g}", "active_time": f"{active:g}",
             "warn_time": f"{warn:g}", "damage": str(damage)}
    if travel:
        props["travel"] = f"{travel:g}"
    if launch:
        props["launch_speed"] = f"{launch:g}"
    K.S.node(name, "Area2D", props)


def enclosure(K, name, x0, floor_y, route, width=440, height=250, slab=False):
    """Recinto de extracción que se atraviesa: techo, dinteles y una compuerta rompible a cada lado.
    slab=True lo monta sobre una losa propia (en la ruta alta)."""
    x1 = x0 + width
    if slab:
        K.block(f"{name}Floor", x0 - 30, x1 + 30, floor_y, floor_y + 40, K.METAL)
    # Techo y dinteles macizos (hay que romper una compuerta para entrar), pero a ras de las compuertas y sin
    # alero: compuerta, dintel y techo forman una sola pared, así el wallrun sigue de largo hasta arriba.
    K.block(f"{name}Roof", x0, x1, floor_y - height - 30, floor_y - height, K.METAL)
    K.block(f"{name}LintelL", x0, x0 + 40, floor_y - height, floor_y - 200, K.METAL)
    K.block(f"{name}LintelR", x1 - 40, x1, floor_y - height, floor_y - 200, K.METAL)
    gate(K, f"{name}GateL", x0 + 20, floor_y)
    gate(K, f"{name}GateR", x1 - 20, floor_y)
    extractor(K, f"{name}Extractor", (x0 + x1) / 2, floor_y, route)


def objective_sign(K, x, y, extra=""):
    K.sign("SignObjective", x, y, "Extractores de rubí",
           "La salida se abre al romper los extractores activos: no hace falta derrotar a nadie.\n"
           "Las columnas de humo rojo delatan los recintos con máquina. Sus compuertas revientan al tocarlas. "
           "Golpea el extractor hasta vaciar su tanque y ejecútalo con un ataque fuerte: te cura." + extra, 380)


# ---------------------------------------------------------------- Fase 1 · afueras (12400 px)
# Todo el trazado se diseñó sobre 9200 px y se estira en horizontal con OX (los huecos entre pasarelas no:
# siguen siendo saltables). Más espacio para correr y los extractores quedan lejos de la salida.
OUTDOOR_BASE = 9200
OUTDOOR_WIDTH = 12400
OX = OUTDOOR_WIDTH / OUTDOOR_BASE
# Ningún recinto antes de esta distancia del inicio: hay que explorar para encontrarlos.
MIN_POST_FRACTION = 0.3


def ox(x):
    return int(round(x * OX))

ENTRANCE_X = 900
# Explanada antes del muro del recinto (se empieza en x = -APPROACH + 200): para llegar corriendo a la
# compuerta de entrada e irrumpir en la base enemiga.
APPROACH = 2600

OUTDOOR_THEMES = {
    "a": dict(title="LA FÁBRICA · AFUERAS", seed=11, high=-510, containers=3, canals=[], pits=[], silos=[], hawks=False),
    "b": dict(title="LA FÁBRICA · EL CANAL", seed=23, high=-510, containers=1, canals=[(2050, 2750), (5350, 6150)], pits=[], silos=[], hawks=False),
    "c": dict(title="LA FÁBRICA · PATIO DE CARGA", seed=37, high=-510, containers=6, canals=[], pits=[], silos=[], hawks=False),
    "d": dict(title="VIADUCTO", seed=41, high=-680, containers=2, canals=[], pits=[], silos=[], hawks=True),
    "e": dict(title="SILOS GEMELOS", seed=53, high=-510, containers=1, canals=[], pits=[], silos=[3150, 6650], hawks=False),
    "f": dict(title="EL DESGUACE", seed=67, high=-510, containers=2, canals=[], pits=[(2350, 2590), (4550, 4790), (7250, 7490)], silos=[], hawks=False),
}


def outdoor_stage(K, theme):
    cfg = OUTDOOR_THEMES[theme]
    rng = random.Random(cfg["seed"])
    W = OUTDOOR_WIDTH
    high = cfg["high"]
    decor(K, "outdoor", (W - 2300, -1100, 2100, 1100), fence_from=str(-APPROACH + 300), fence_to=str(W - 2500))
    K.block("BoundaryLeft", -APPROACH - 60, -APPROACH, -2000, 360, K.WALL)
    K.block("BoundaryRight", W, W + 60, -2000, 360, K.METAL)
    # Entrada al recinto de la fábrica (guiño a la intro de Symphony of the Night): se empieza fuera, ante
    # un muro alto, y se entra reventando la gran compuerta a la carrera.
    K.block("CompoundWall", ENTRANCE_X - 30, ENTRANCE_X + 30, -2000, -300, K.METAL)
    K.block("CompoundWallCap", ENTRANCE_X - 70, ENTRANCE_X + 70, -330, -300, K.METAL)
    gate(K, "EntranceGate", ENTRANCE_X, 0, height=300, width=60)
    # Suelo con canales (agua que frena) y fosos de espinas.
    cuts = sorted([(ox(a), ox(b), "canal") for a, b in cfg["canals"]] + [(ox(a), ox(b), "pit") for a, b in cfg["pits"]])
    x = -APPROACH  # el suelo empieza en la explanada, sin costura en x = 0
    for index, (a, b, kind) in enumerate(cuts + [(W, W, "end")]):
        if a > x:
            K.block("Ground" if x == -APPROACH else f"Ground{x}", x, a, 0, 300)
        if kind == "canal":
            K.block(f"CanalBed{a}", a, b, 140, 300, K.METAL)
            water(K, f"CanalWater{a}", a, b, 20, 120)
            K.block(f"CanalStepW{a}", a, a + 90, 60, 80, K.METAL)
            K.block(f"CanalStepE{a}", b - 90, b, 60, 80, K.METAL)
            K.catwalk(f"CanalBridge{a}", a + 120, b - 120, -170)
        elif kind == "pit":
            K.block(f"PitBed{a}", a, b, 110, 300, K.METAL)
            K.thorns(f"PitThorns{a}", a, b, 110, 12)
        x = b
    K.floor_title("TitleOutdoor", -APPROACH + 140, -460, cfg["title"])
    objective_sign(K, -APPROACH + 60, 0)
    # Bifurcación tras la recta inicial: subida a la ruta alta.
    climb = [(1700, 1940, -JUMP_STEP), (2000, 2240, -2 * JUMP_STEP)]
    level = -2 * JUMP_STEP
    while level > high:
        level -= JUMP_STEP
        a = climb[-1][1] + 60
        climb.append((a, a + 240, max(level, high)))
    for i, (a, b, y) in enumerate(climb):
        K.catwalk(f"Ascent{i}", a, b, y)
    # Ruta alta: pasarelas con huecos, recintos sobre losa y peligros.
    high_start = climb[-1][1] + rng.randint(*SAFE_GAP)
    high_end = W - 1500
    high_slots = [ox(3400) + rng.randint(-150, 150), ox(5600) + rng.randint(-150, 150), ox(7500) + rng.randint(-150, 150)]
    spans = []
    x = high_start
    hazard_index = 0
    while x < high_end:
        slot = next((s for s in high_slots if s < x + 900), None)
        if slot is not None and slot < x + 20:
            # La ruta llegó más allá del puesto previsto (subida larga): se monta justo aquí.
            high_slots[high_slots.index(slot)] = x + 20
            slot = x + 20
        if slot is not None and slot - x < 160:
            enclosure(K, f"HighPost{len(spans)}", slot, high, "risk", slab=True)
            spans.append(("enclosure", slot - 30, slot + 470))
            x = slot + 470 + rng.randint(140, 180)
            high_slots.remove(slot)
            continue
        length = rng.randint(420, 680)
        if slot is not None:
            length = max(220, slot - 160 - x)
        a, b = x, min(x + length, high_end)
        K.catwalk(f"HighWalk{a}", a, b, high)
        spans.append(("walk", a, b))
        # Peligros sobre la pasarela (no en todas: hay tramos para retomar velocidad).
        if b - a >= 380 and hazard_index % 3 != 2:
            mid = (a + b) / 2
            if hazard_index % 2 == 0:
                hazard(K, f"HighLaser{a}", "laser", mid, high, (60, 190), period=2.4, phase=rng.random() * 2.4, active=1.0)
            else:
                hazard(K, f"HighSaw{a}", "saw", mid, high, (0, 0), period=2.8, travel=b - a - 120, damage=12)
        hazard_index += 1
        x = b + (rng.randint(140, 170) if slot is not None else rng.randint(*SAFE_GAP))
    # Bajada al final de la ruta alta.
    level = high
    a = high_end + 60
    i = 0
    while level < -JUMP_STEP:
        level += JUMP_STEP
        K.catwalk(f"Descent{i}", a, a + 240, level)
        a += 300
        i += 1
    # Subidas de vuelta desde el suelo bajo pasarelas atravesables (siempre se puede retomar la ruta alta).
    walks = [s for s in spans if s[0] == "walk" and s[2] - s[1] >= 400]
    used_x = []
    for n, (_, a, b) in enumerate(walks[1::2][:4]):
        base = a + 40
        steps = int(-high // JUMP_STEP)
        for k in range(1, steps):
            K.catwalk(f"Return{n}_{k}", base + (k % 2) * 140, base + (k % 2) * 140 + 200, -k * JUMP_STEP)
        used_x.append((base - 100, base + 460))
    # Géiseres de vapor bajo algunos huecos: lanzan hasta la ruta alta (y queman un poco).
    gaps = [(spans[i][2], spans[i + 1][1]) for i in range(len(spans) - 1)]
    for n, (a, b) in enumerate(gaps[::3][:3]):
        mid = (a + b) / 2
        if all(not (u0 <= mid <= u1) for u0, u1 in used_x) and all(not (c0 - 60 <= mid <= c1 + 60) for c0, c1, _ in cuts):
            hazard(K, f"Geyser{n}", "steam", mid, 0, (90, -high + 60), period=3.0, phase=n * 0.8, active=0.8, damage=6, launch=1250)
            used_x.append((mid - 120, mid + 120))
    # Ruta baja: recintos de suelo, contenedores que frenan, silos con pozo de walljump.
    ground_slots = [ox(2900) + rng.randint(-100, 250), ox(4800) + rng.randint(-150, 150), ox(6600) + rng.randint(-150, 150)]
    blocked = list(used_x) + [(c0 - 80, c1 + 80) for c0, c1, _ in cuts]

    def free(a, b):
        return all(b < u0 or a > u1 for u0, u1 in blocked)

    for n, slot in enumerate(ground_slots):
        while not free(slot - 60, slot + 500):
            slot += 120
        enclosure(K, f"GroundPost{n}", slot, 0, "safe")
        blocked.append((slot - 60, slot + 500))
    # Los silos atraviesan ambos niveles. Reserva el recinto y sus entradas
    # incluso en la ruta alta antes de añadir cualquier torre maciza.
    silo_clearance = blocked + [(left - 30, right + 30) for kind, left, right in spans if kind == "enclosure"]
    for n, target in enumerate(ox(s) for s in cfg["silos"]):
        # Busca cerca de la posición original sin tapar ninguna de las dos compuertas.
        options = sorted(range(ENTRANCE_X + 750, W - 900, 20), key=lambda x: abs(x - target))
        sx = next((x for x in options if all(x + 460 < a or x - 420 > b for a, b in silo_clearance)), None)
        if sx is None:
            raise ValueError(f"{theme}: el silo {n} no cabe sin bloquear un acceso")
        # Silo: torre maciza; se sube por el pozo entre el silo y un pilar (walljumps) o se rodea por arriba.
        K.block(f"Silo{n}", sx, sx + 420, high - 120, 0, K.METAL, top_only=True)
        K.block(f"SiloPillar{n}", sx - 386, sx - 346, high + 60, -140, K.CLIMB_WALL)
        blocked.append((sx - 420, sx + 460))
        silo_clearance.append((sx - 420, sx + 460))
    placed = 0
    attempts = 0
    while placed < cfg["containers"] and attempts < 80:
        attempts += 1
        cx = rng.randint(1900, W - 1700)
        if not free(cx - 40, cx + 300):
            continue
        K.block(f"Container{cx}", cx, cx + 260, -150, 0, K.METAL, top_only=True)
        if placed % 2 == 0:
            K.block(f"ContainerTop{cx}", cx + 50, cx + 260, -300, -150, K.METAL, top_only=True)
        blocked.append((cx - 40, cx + 300))
        placed += 1
    # Prensas en la ruta baja: algo de riesgo también abajo, pero con ritmo predecible.
    crusher_count = 0
    for n in range(12):
        cx = rng.randint(2000, W - 1600)
        if crusher_count >= 2 or not free(cx - 120, cx + 120):
            continue
        hazard(K, f"Crusher{cx}", "crusher", cx, 0, (170, 330), period=2.2, phase=n * 0.4, active=0.5, warn=0.6, damage=18)
        blocked.append((cx - 120, cx + 120))
        crusher_count += 1
    door(K, "FactoryDoor", W - 450, 0, "ENTRAR")
    camera(K, "CameraGate", 2100, -460, 70, 30, 3.8)
    camera(K, "CameraMid", W // 2, high - 190, 95, 40, 4.4)
    camera(K, "CameraDoor", W - 450, -330, 125, 30, 4.2)
    # Torretas: una sobre la ruta alta y otra cubriendo la ruta baja.
    camera(K, "TurretHigh", ox(6300), high - 230, 110, 40, 4.6, turret=True)
    camera(K, "TurretLow", ox(4000), -420, 75, 35, 4.0, turret=True)
    return high


def outdoor_spawns(theme):
    cfg = OUTDOOR_THEMES[theme]
    high = cfg["high"]
    rng = random.Random(cfg["seed"] + 1000)
    W = OUTDOOR_WIDTH
    aerial = "hawk" if cfg["hawks"] else "flyer"
    posts = [("bush", 620, 0), ("bush", 3700, 0), ("bush", 6900, 0),
             ("melee", 2600, 0), ("shooter_high", 3600, high), ("rifleman", 4900, 0),
             ("melee", 6600, 0), ("shooter_high", 6100, high), ("shield", 7900, 0, 2),
             ("hound", 5600, 0, 2), (aerial, 4300, high - 220, 3), ("sentinel", 7600, high, 3),
             ("restorer", 5300, -260, 4), ("rifleman", 8300, 0, 5)]
    # El arbusto inicial queda fuera del recinto; el resto se estira con la sala.
    return [(p[0], p[1] if p[1] < ENTRANCE_X else ox(p[1])) + tuple(p[2:]) for p in posts]


# ---------------------------------------------------------------- Afueras trenzadas (piloto)
# La sala se arma con tramos: en cada uno el camino se abre en una ruta ALTA (pasarelas) y una BAJA (suelo)
# que vuelven a juntarse en una explanada al final del tramo, sin retroceder. Los elementos marcados con
# metadata braid_when solo existen si esa ruta es la que conviene en ese tramo; run_encounter.gd lo decide
# con la semilla de la run al cargar la sala:
#   when="high" → la alta conviene: géiser de vapor que lanza directo arriba; abajo, prensas.
#   when="low"  → la baja conviene: suelo despejado; arriba, láseres y sierras extra y sin géiser.
# Cada tramo tiene un recinto arriba y otro abajo; los extractores salen sobre todo en la ruta que conviene.
BRAID_SEGMENTS = 4
BRAID_SEGMENT = 2600
BRAID_START = 1500
BRAID_HIGH = -510
BRAID_WIDTH = BRAID_START + BRAID_SEGMENTS * BRAID_SEGMENT + 1300


def braid_tag(K, segment, when):
    """Marca el último nodo creado como propio de la variante 'when' del tramo."""
    K.S.nodes[-1] += f'\nmetadata/braid_segment = {segment}\nmetadata/braid_when = "{when}"'


def braid_enclosure(K, name, x0, floor_y, segment, route, slab=False):
    enclosure(K, name, x0, floor_y, "risk" if route == "high" else "safe", slab=slab)
    # El extractor es el último nodo del recinto: se anota a qué tramo y ruta pertenece.
    K.S.nodes[-1] += f'\nmetadata/braid_segment = {segment}\nmetadata/braid_route = "{route}"'


# Temas de las afueras trenzadas (reemplazan a las afueras fijas): cambian el largo de los tramos, la altura de
# la ruta alta y adornos neutrales que afectan a las dos rutas por igual (canales bajo la escalera, fosos y silos
# en la explanada de reunión, contenedores atravesables).
BRAID_THEMES = {
    "a": dict(title="LA FÁBRICA · AFUERAS", seed=11, segments=5, high=-510, canal=False, pits=False, silos=False, containers=False, hawks=False),
    "b": dict(title="LA FÁBRICA · EL CANAL", seed=23, segments=5, high=-510, canal=True, pits=False, silos=False, containers=False, hawks=False),
    "c": dict(title="LA FÁBRICA · PATIO DE CARGA", seed=37, segments=5, high=-510, canal=False, pits=False, silos=False, containers=True, hawks=False),
    "d": dict(title="VIADUCTO", seed=41, segments=5, high=-680, canal=False, pits=False, silos=False, containers=False, hawks=True),
    "e": dict(title="SILOS GEMELOS", seed=53, segments=5, high=-510, canal=False, pits=False, silos=True, containers=False, hawks=False),
    "f": dict(title="EL DESGUACE", seed=67, segments=5, high=-510, canal=False, pits=True, silos=False, containers=True, hawks=False),
    # Pilotos: 4 tramos fijos de 2600 px, con recintos desde el primero.
    "pilot": dict(title="AFUERAS TRENZADAS", seed=5, segments=4, high=-510, canal=False, pits=False, silos=False, containers=False, hawks=False, fixed=True),
}


def braid_base(cfg):
    """Largo mínimo de un tramo: escalera, pasarela, recinto alto, último tramo y explanada (2600 con tres
    peldaños; cada peldaño extra de la ruta alta suma 200)."""
    return 2000 + 200 * int(round(-cfg["high"] / JUMP_STEP))


def braid_layout(cfg):
    """Inicio y largo de cada tramo (los pilotos, fijos; el resto según la semilla del tema)."""
    rng = random.Random(cfg["seed"])
    x = BRAID_START
    segments = []
    base = braid_base(cfg)
    for _ in range(cfg["segments"]):
        length = base if cfg.get("fixed") else rng.randrange(base, base + 360, 40)
        segments.append((x, length))
        x += length
    return segments, x + 1300


def braid_stage(K, cfg_or_title, bias=""):
    cfg = dict(BRAID_THEMES["pilot"], title=cfg_or_title) if isinstance(cfg_or_title, str) else cfg_or_title
    rng = random.Random(cfg["seed"] + 500)
    segments, W = braid_layout(cfg)
    high = cfg["high"]
    steps = int(round(-high / JUMP_STEP))
    decor(K, "outdoor", (W - 2300, -1100, 2100, 1100), fence_from=str(-APPROACH + 300), fence_to=str(W - 2500))
    K.block("BoundaryLeft", -APPROACH - 60, -APPROACH, -2000, 360, K.WALL)
    K.block("BoundaryRight", W, W + 60, -2000, 360, K.METAL)
    K.block("CompoundWall", ENTRANCE_X - 30, ENTRANCE_X + 30, -2000, -300, K.METAL)
    K.block("CompoundWallCap", ENTRANCE_X - 70, ENTRANCE_X + 70, -330, -300, K.METAL)
    gate(K, "EntranceGate", ENTRANCE_X, 0, height=300, width=60)
    # Suelo con cortes (canales bajo la escalera, fosos en la explanada).
    cuts = []
    for seg, (x0, length) in enumerate(segments):
        if cfg["canal"] and seg % 2 == 0:
            cuts.append((x0 + 320, x0 + 700, "canal"))
        if cfg["pits"] and seg < len(segments) - 1:
            merge_x = x0 + length - 250
            cuts.append((merge_x + 60, merge_x + 220, "pit"))
    x = -APPROACH
    for a, b, kind in cuts + [(W, W, "end")]:
        if a > x:
            K.block("Ground" if x == -APPROACH else f"Ground{x}", x, a, 0, 300)
        if kind == "canal":
            K.block(f"CanalBed{a}", a, b, 140, 300, K.METAL)
            water(K, f"CanalWater{a}", a, b, 20, 120)
            K.block(f"CanalStepW{a}", a, a + 90, 60, 80, K.METAL)
            K.block(f"CanalStepE{a}", b - 90, b, 60, 80, K.METAL)
        elif kind == "pit":
            K.block(f"PitBed{a}", a, b, 110, 300, K.METAL)
            K.thorns(f"PitThorns{a}", a, b, 110, 12)
        x = b
    K.floor_title("TitleOutdoor", -APPROACH + 140, -460, cfg["title"])
    objective_sign(K, -APPROACH + 60, 0, " Cada tramo se abre en dos rutas: mira cuál conviene.")
    posts = 0
    for seg, (x0, length) in enumerate(segments):
        d = length - braid_base(cfg)      # largo extra del tramo, repartido entre la pasarela y el suelo
        split_x = x0 + 150
        merge_x = x0 + length - 250
        with_posts = cfg.get("fixed") or seg > 0
        # Ruta alta, entrada lenta (siempre): escalera de pasarelas.
        for k in range(1, steps + 1):
            K.catwalk(f"S{seg}Stair{k}", split_x + 120 + (k - 1) * 200, split_x + 320 + (k - 1) * 200, max(-k * JUMP_STEP, high))
        stair_end = split_x + 320 + (steps - 1) * 200
        # Entrada rápida (solo si conviene la alta): géiser bajo el último peldaño.
        hazard(K, f"S{seg}Geyser", "steam", stair_end - 110, 0, (90, -high + 60), period=3.0, phase=seg * 0.7,
               active=0.8, damage=4, launch=1250 if high > -600 else 1450)
        braid_tag(K, seg, "high")
        a0 = stair_end + 100
        a1 = a0 + 380 + d // 2
        K.catwalk(f"S{seg}HighA", a0, a1, high)
        if with_posts:
            braid_enclosure(K, f"HighPost{posts}", a1 + 170, high, seg, "high", slab=True)
            b0 = a1 + 170 + 440 + 170
        else:
            b0 = a1 + 180
            K.catwalk(f"S{seg}HighMid", b0, b0 + 430, high)
            b0 += 430 + 180
        K.catwalk(f"S{seg}HighB", b0, merge_x, high)
        # Arriba, solo si conviene la baja: láser o sierra (según el tramo) que obligan a esperar.
        if rng.random() < 0.5:
            hazard(K, f"S{seg}HighLaser", "laser", (a0 + a1) / 2, high, (60, 190), period=2.4, phase=seg * 0.5, active=1.0)
        else:
            hazard(K, f"S{seg}HighLaser", "laser", (a0 + a1) / 2, high, (60, 190), period=1.8, phase=seg * 0.5, active=1.2)
        braid_tag(K, seg, "low")
        hazard(K, f"S{seg}HighSaw", "saw", (b0 + merge_x) / 2, high, (0, 0), period=2.8, travel=max(merge_x - b0 - 120, 80), damage=12)
        braid_tag(K, seg, "low")
        # Ruta baja: recinto de suelo bajo la pasarela.
        low_post = max(x0 + 1150 + d // 2, stair_end + 480)
        if with_posts:
            braid_enclosure(K, f"GroundPost{posts}", low_post, 0, seg, "low")
            posts += 1
        # Abajo, solo si conviene la alta: dos prensas en el paso.
        for n, cx in enumerate((stair_end + 200, low_post + 700)):
            hazard(K, f"S{seg}Crusher{n}", "crusher", cx, 0, (170, 330), period=2.2, phase=n * 0.5 + seg * 0.3,
                   active=0.5, warn=0.6, damage=18)
            braid_tag(K, seg, "high")
        # Adornos neutrales: contenedores atravesables junto a la escalera, silo en la explanada.
        if cfg["containers"] and seg % 2 == 1:
            K.block(f"Container{seg}", x0 + 20, x0 + 140, -150, 0, K.METAL, top_only=True)
        if cfg["silos"] and seg % 2 == 1 and seg < len(segments) - 1:
            K.block(f"Silo{seg}", merge_x + 20, merge_x + 260, high - 120, 0, K.METAL, top_only=True)
    door(K, "FactoryDoor", W - 450, 0, "ENTRAR")
    camera(K, "CameraGate", 2100, -460, 70, 30, 3.8)
    camera(K, "CameraMid", W // 2, high - 190, 95, 40, 4.4)
    camera(K, "CameraDoor", W - 450, -330, 125, 30, 4.2)
    global LAST_EXIT
    LAST_EXIT = (W - 450, -2)
    if REVERSE:
        return_exit(K, -APPROACH + 260, 0)
    mid_seg = segments[len(segments) // 2]
    camera(K, "TurretMid", mid_seg[0] + 300, high - 230, 100, 40, 4.4, turret=True)
    return high


def braid_spawns(cfg=None):
    cfg = cfg or BRAID_THEMES["pilot"]
    segments, _ = braid_layout(cfg)
    high = cfg["high"]
    aerial = "hawk" if cfg["hawks"] else "flyer"
    # Cinco guardias en el primer enfrentamiento (uno por tramo, alternando suelo y ruta alta); el resto se
    # suma con la profundidad, como en las afueras de antes.
    first = [("melee", 600, 0), ("shooter_high", 1100, high), ("rifleman", 1700, 0), ("melee", 900, 0), ("shooter_high", 1300, high)]
    deeper = [("hound", 1, 2300, 0, 2), ("rifleman", 3, 1700, 0, 2), (aerial, 2, 1400, high - 220, 3),
              ("melee", 3, 600, 0, 3), (aerial, 0, 1400, high - 220, 4), ("hound", 4, 2300, 0, 5)]
    posts = [("bush", 620, 0)]
    for seg, (x0, length) in enumerate(segments):
        if seg < len(first):
            kind, dx, y = first[seg]
            posts.append((kind, x0 + dx, y))
    for kind, seg, dx, y, depth in deeper:
        seg = min(seg, len(segments) - 1)
        posts.append((kind, segments[seg][0] + dx, y, depth))
    return posts


# ---------------------------------------------------------------- Fase 2 · dentro (8800 px, 4 pisos)
INDOOR_BASE = 6800
INDOOR_WIDTH = 8800
INDOOR_FLOORS = 4
IX = INDOOR_WIDTH / INDOOR_BASE


def ix(x):
    return int(round(x * IX))

INDOOR_THEMES = {
    "a": dict(title="LA FÁBRICA · DENTRO", seed=101, exit_left=False, flood=None),
    "b": dict(title="LA FÁBRICA · SÓTANO INUNDADO", seed=113, exit_left=True, flood=(ix(1400), ix(3000))),
    "c": dict(title="LA FÁBRICA · LÍNEA DE MONTAJE", seed=127, exit_left=False, flood=None),
    "d": dict(title="DEPÓSITO", seed=131, exit_left=True, flood=None),
    "e": dict(title="POZO DE EXTRACCIÓN", seed=149, exit_left=False, flood=(ix(3600), ix(4600))),
    "f": dict(title="REFINERÍA", seed=157, exit_left=True, flood=None),
}


def indoor_stage(K, theme):
    cfg = INDOOR_THEMES[theme]
    rng = random.Random(cfg["seed"])
    W = INDOOR_WIDTH
    tower = K.Tower(W, FLOOR)
    top = tower.G(INDOOR_FLOORS + 1)
    decor(K, "indoor", (-200, top - 160, W + 400, -top + 560))
    K.block("BoundaryLeft", -60, 0, top - 80, 360, K.METAL)
    K.block("BoundaryRight", W, W + 60, top - 80, 360, K.METAL)
    K.block("Ceiling", -60, W + 60, top - 60, top, K.METAL)
    if cfg["flood"]:
        a, b = cfg["flood"]
        K.block("Ground", 0, a, 0, 300, K.METAL)
        K.block("FloodBed", a, b, 160, 300, K.METAL)
        K.block("GroundEast", b, W, 0, 300, K.METAL)
        water(K, "FloodWater", a, b, 30, 130)
        K.block("FloodStepWest", a, a + 100, 80, 100, K.METAL)
        K.block("FloodStepEast", b - 100, b, 80, 100, K.METAL)
        K.catwalk("FloodWalk", a + 250, b - 250, -150)
    else:
        K.block("Ground", 0, W, 0, 300, K.METAL)
    K.floor_title("TitleIndoor", 140, -330, cfg["title"])
    objective_sign(K, 60, 0)
    # Cobertura de la entrada (las pruebas de pasarelas y terreno usan estas dos piezas).
    entry_x = 700 if not cfg["flood"] or cfg["flood"][0] > 1800 else ix(3300)
    K.catwalk("F1CatwalkA", entry_x, entry_x + 380, -190)
    K.block("F1Crate", entry_x + 520, entry_x + 660, -110, 0, K.METAL)
    # Cada losa tiene dos huecos de escalera y un pozo de walljumps: siempre hay más de una subida.
    floor_gaps = {}
    for floor in range(2, INDOOR_FLOORS + 1):
        y = tower.G(floor)
        lanes = sorted([rng.randint(ix(500), ix(1500)), rng.randint(ix(2900), ix(3900)), rng.randint(ix(5100), ix(6000))])
        stair_a, shaft, stair_b = lanes[0], lanes[1], lanes[2]
        if floor % 2 == 1:
            stair_a, shaft = shaft, stair_a
            lanes = sorted([stair_a, shaft, stair_b])
        gaps = [(stair_a, stair_a + 360, "stairs"), (shaft, shaft + 346, "shaft"), (stair_b, stair_b + 360, "stairs")]
        gaps.sort()
        floor_gaps[floor] = gaps
        x = 0
        for a, b, kind in gaps + [(W, W, "end")]:
            if a > x:
                K.block(f"F{floor}Slab{x}", x, a, y, y + 60, K.METAL)
            x = b
        base = tower.G(floor - 1)
        for a, b, kind in gaps:
            if kind == "stairs":
                for step, y_top in enumerate((base - 170, max(base - 340, y + 130))):
                    on_left = step % 2 == 0
                    s0, s1 = (a, a + 160) if on_left else (b - 160, b)
                    # Escalones atravesables: se suben saltando a través (también con el uppercut).
                    K.catwalk(f"F{floor - 1}Step{a}_{step}", s0, s1, y_top)
            else:
                # Pozo de walljumps: paredes trepables a ambos lados, con entrada abajo.
                K.block(f"F{floor - 1}ShaftL{a}", a - 40, a, y + 60, base - SHAFT_CLEARANCE, K.CLIMB_WALL)
                K.block(f"F{floor - 1}ShaftR{a}", b, b + 40, y + 60, base - SHAFT_CLEARANCE, K.CLIMB_WALL)
                # Vapor en el fondo del pozo: atajo de subida para quien lo calcule.
                hazard(K, f"F{floor - 1}Geyser{a}", "steam", (a + b) / 2, base, (90, 400), period=3.2, phase=floor * 0.7, active=0.8, damage=6, launch=1150)
    # Recintos: dos en pisos bajos (más seguros) y tres arriba, entre prensas y sierras (arriesgados).
    posts = []
    deficit = 0
    for floor in range(1, INDOOR_FLOORS + 1):
        y = tower.G(floor)
        above = floor_gaps.get(floor + 1, [])
        below = floor_gaps.get(floor, [])
        blocked = [(a - 120, b + 120) for a, b, _ in above + below]
        if cfg["flood"] and floor == 1:
            blocked.append((cfg["flood"][0] - 100, cfg["flood"][1] + 100))
        blocked.append((-100, 600))
        blocked.append((W - 600, W + 100))
        if floor == 1:
            # Entrada tranquila: cobertura y un tramo sin recintos ni peligros para orientarse.
            blocked.append((entry_x - 80, entry_x + 740))
            blocked.append((ix(1500), ix(2700)))
        # Ningún recinto cerca del inicio, en ningún piso: hay que explorar.
        blocked.append((-100, int(W * MIN_POST_FRACTION)))

        def free(a, b):
            return all(b < u0 or a > u1 for u0, u1 in blocked)

        count = (1 if floor in (1, 2) else (2 if floor == 3 else 1)) + deficit
        placed = 0
        tries = 0
        while placed < count and tries < 120:
            tries += 1
            px = rng.randint(700, W - 1100)
            if not free(px - 40, px + 480):
                continue
            route = "safe" if floor <= 2 else "risk"
            enclosure(K, f"Post{floor}_{placed}", px, y, route, height=260)
            posts.append((floor, px))
            blocked.append((px - 80, px + 520))
            placed += 1
        # Si un piso no tenía sitio, el siguiente recibe el puesto que faltó.
        deficit = count - placed
        # Peligros del piso.
        for n in range(2 if floor >= 2 else 1):
            for _ in range(30):
                hx = rng.randint(700, W - 700)
                if free(hx - 140, hx + 140):
                    if (floor + n) % 2 == 0:
                        hazard(K, f"F{floor}Crusher{hx}", "crusher", hx, y, (170, 330), period=2.3, phase=rng.random() * 2, active=0.5, warn=0.6, damage=18)
                    else:
                        hazard(K, f"F{floor}Saw{hx}", "saw", hx, y, (0, 0), period=3.0, travel=520, damage=12)
                        blocked.append((hx - 330, hx + 330))
                    blocked.append((hx - 140, hx + 140))
                    break
        # Láser en un hueco de escalera de la losa superior: cruzarlo exige ritmo.
        if above:
            a, b, kind = [g for g in above if g[2] == "stairs"][0]
            hazard(K, f"F{floor}GapLaser{a}", "laser", (a + b) / 2, tower.G(floor + 1) + 60, (b - a, 50), period=2.6, phase=floor * 0.5, active=1.1)
        # Pasarela atravesable por piso: atajo y mirador.
        for _ in range(30):
            cx = rng.randint(700, W - 1100)
            if free(cx - 20, cx + 400):
                K.catwalk(f"F{floor}Overlook{cx}", cx, cx + 380, y - 190)
                blocked.append((cx - 20, cx + 400))
                break
    exit_x = 260 if cfg["exit_left"] else W - 260
    top_floor = tower.G(INDOOR_FLOORS)
    door(K, "BossDoor", exit_x, top_floor, "GUARDIÁN →")
    global LAST_EXIT
    LAST_EXIT = (exit_x, top_floor - 2)
    if REVERSE:
        return_exit(K, 160, 0)
    camera(K, "CameraEntrance", 420, -372, 60, 25, 3.8)
    # Cámara del piso 1 bajo el tramo de losa más largo del piso 2 (la losa tapa su visión hacia arriba).
    slab_spans, last = [], 0
    for a, b, _ in floor_gaps[2] + [(W, W, "end")]:
        slab_spans.append((a - last, (last + a) // 2))
        last = b
    camera(K, "CameraF1", max(slab_spans)[1], -372, 90, 45, 4.5)
    camera(K, "CameraF2", W // 2, tower.G(2) - 372, 90, 45, 4.0)
    camera(K, "CameraF3", W // 3, tower.G(3) - 372, 90, 45, 4.4)
    camera(K, "CameraTop", exit_x + (300 if cfg["exit_left"] else -300), top_floor - 372, 90, 40, 3.6)
    camera(K, "TurretF3", int(W * 0.7), tower.G(3) - 372, 100, 40, 4.2, turret=True)
    return posts


def indoor_spawns(theme):
    G = lambda floor: -(floor - 1) * FLOOR
    W = INDOOR_WIDTH
    posts = [("melee", 1900, 0), ("shooter", 4200, 0), ("rifleman", 5600, G(2)),
             ("melee", 2600, G(2)), ("shooter", 3500, G(3)), ("shield", 5200, G(3), 2),
             ("hound", 1500, G(3), 2), ("rifleman", 3000, G(4)), ("sentinel", 4800, G(4) - 170, 3),
             ("stinger", 2200, G(2) - 200, 3), ("restorer", 4000, G(3) - 220, 4), ("flyer", 6000, G(4) - 200, 5)]
    return [(p[0], ix(p[1])) + tuple(p[2:]) for p in posts]


# ---------------------------------------------------------------- Fase 3 · el guardián y la Torre
ARENA_WIDTH = 4400
ROOF_Y = -1660          # superficie de la azotea (encima del techo de la arena)


def perch(K, name, x, y, min_x, max_x):
    """Destino de teletransporte de los guardianes (boss_base.gd): un piso de la arena y su tramo caminable."""
    K.S.node(name, "Marker2D", {"position": K.vec(x, y), "metadata/boss_perch": "true",
                                "metadata/min_x": f"{min_x:g}", "metadata/max_x": f"{max_x:g}"})


def build_arena(K, tower_top):
    """Arena con verticalidad: suelo, dos cubiertas laterales a las que se sube por pozos de walljump y un
    puente alto central al que se llega trepando los pilares. Los guardianes se teletransportan entre pisos.
    En la fábrica (no en la Torre) hay además una azotea: sobre el puente, un pozo de walljumps sube hasta
    una escotilla cerrada que se abre al vencer al guardián; arriba espera la antena concentradora."""
    decor(K, "tower" if tower_top else "hall", (-200, -1700, ARENA_WIDTH + 400, 2100))
    style_ground = K.SLAB_STYLE if tower_top else K.METAL
    W = ARENA_WIDTH
    cx = W // 2
    roof = not tower_top
    side_top = -2700 if roof else -1600
    K.block("BoundaryLeft", -60, 0, side_top, 360, K.CLIMB_WALL)
    K.block("BoundaryRight", W, W + 60, side_top, 360, K.CLIMB_WALL)
    top_style = K.SLAB_STYLE if tower_top else K.METAL
    if roof:
        hatch_half = 173
        K.block("BoundaryTop", -60, cx - hatch_half, ROOF_Y, -1600, top_style)
        K.block("BoundaryTopEast", cx + hatch_half, W + 60, ROOF_Y, -1600, top_style)
        # En la vuelta la escotilla está abierta (rompible de un golpe) para bajar desde la antena.
        gate(K, "RoofHatch", cx, -1600, height=-ROOF_Y - 1600, width=hatch_half * 2, locked=not REVERSE)
        # Pozo de walljumps bajo la escotilla y escalones desde el puente.
        K.block("RoofShaftL", cx - hatch_half - 40, cx - hatch_half, -1600, -1250, K.CLIMB_WALL)
        K.block("RoofShaftR", cx + hatch_half, cx + hatch_half + 40, -1600, -1250, K.CLIMB_WALL)
        K.catwalk("RoofStep1", cx - 470, cx - 230, -1075)
        K.catwalk("RoofStep2", cx - 150, cx + 150, -1240)
        # La azotea: antena al fondo, con espacio para tomar carrera.
        script = K.S.ext_res("Script", "res://rooftop_antenna.gd", "28_antenna")
        K.S.node("RooftopAntenna", "Area2D", {"position": K.vec(W - 700, ROOF_Y), "script": f'ExtResource("{script}")',
                                              "active": "false"})
        K.block("RoofVentBox", cx + 700, cx + 900, ROOF_Y - 120, ROOF_Y, K.METAL)
        K.catwalk("RoofLedge", 500, 900, ROOF_Y - 190)
        global LAST_EXIT
        LAST_EXIT = (W - 900, ROOF_Y - 2)
        if REVERSE:
            return_exit(K, 200, 0)
    else:
        K.block("BoundaryTop", -60, W + 60, -1660, -1600, top_style)
    K.block("Ground", 0, W, 0, 300, style_ground)
    K.floor_title("TitleArena", 140, -460, "LA TORRE · LOS TRES GUARDIANES" if tower_top else "LA FÁBRICA · EL GUARDIÁN")
    deck_y, bridge_y = -460, -900
    # Cubiertas laterales: se sube por el pozo entre la pared exterior y un pilar trepable (walljumps).
    K.block("DeckLeft", 386, 1150, deck_y, deck_y + 40, K.METAL)
    K.block("DeckRight", W - 1150, W - 386, deck_y, deck_y + 40, K.METAL)
    K.block("ShaftPillarLeft", 346, 386, deck_y, deck_y + ARENA_VINE_WALL, K.CLIMB_WALL)
    K.block("ShaftPillarRight", W - 386, W - 346, deck_y, deck_y + ARENA_VINE_WALL, K.CLIMB_WALL)
    # Con las enredaderas cortas, un escalón atravesable en cada pozo deja la pared al alcance de un salto.
    K.catwalk("ShaftStepL", 90, 290, -230)
    K.catwalk("ShaftStepR", W - 290, W - 90, -230)
    # Plataformas bajas para no depender solo de los pozos.
    for name, a, b, y in (("PlatLowL", 1300, 1520, -200), ("PlatLowR", W - 1520, W - 1300, -200)):
        if tower_top:
            K.platform(name, a, b, y)
        else:
            K.catwalk(name, a, b, y)
    # Puente alto: pilares trepables que bajan de él y escalones atravesables desde las cubiertas.
    K.block("Bridge", 1500, W - 1500, bridge_y, bridge_y + 40, K.METAL)
    K.block("BridgePillarL", 1500, 1540, bridge_y + 40, bridge_y + 40 + ARENA_VINE_WALL, K.CLIMB_WALL)
    K.block("BridgePillarR", W - 1540, W - 1500, bridge_y + 40, bridge_y + 40 + ARENA_VINE_WALL, K.CLIMB_WALL)
    K.catwalk("BridgeStepL", 1190, 1410, deck_y - 220)
    K.catwalk("BridgeStepR", W - 1410, W - 1190, deck_y - 220)
    perch(K, "PerchGround", cx, 0, 300, W - 200)
    perch(K, "PerchDeckLeft", 760, deck_y, 440, 1100)
    perch(K, "PerchDeckRight", W - 760, deck_y, W - 1100, W - 440)
    perch(K, "PerchBridge", cx, bridge_y, 1600, W - 1600)


def spawner_props(K, forced, trio_chance):
    return {
        "script": f'ExtResource("{K.SPAWNER}")',
        "spawn_point": K.vec(int(ARENA_WIDTH * 0.66), 0),
        "arena_min_x": "300",
        "arena_max_x": f"{ARENA_WIDTH - 200}",
        "forced_boss": str(forced),
        **({"factory_roster": "true"} if forced == 4 else {}),
        "trio_chance": f"{trio_chance:g}",
        "auto_spawn": "false",
        "entry_from_left": "true",
    }


def build_boss(K):
    build_arena(K, False)
    K.S.node("BossSpawner", "Node2D", spawner_props(K, 4, 0.0))


def build_tower(K):
    build_arena(K, True)
    K.S.node("BossSpawner", "Node2D", spawner_props(K, 5, 0.0))


def main():
    jobs = []
    # Afueras: generación trenzada con temas (las afueras fijas de antes quedan en outdoor_stage, sin uso).
    for theme, suffix in zip("abcdef", ["", "_b", "_c", "_d", "_e", "_f"]):
        cfg = BRAID_THEMES[theme]
        jobs.append((f"factory_outdoor{suffix}.tscn", lambda K, c=cfg: braid_stage(K, c), braid_spawns(cfg),
                     {"stage": "0", "exit_path": 'NodePath("../FactoryDoor")'}, -APPROACH + 200, 0.0))
    # Pilotos de afueras trenzadas: dos semillas que favorecen caminos opuestos.
    for suffix, title, bias in (("a", "AFUERAS TRENZADAS · ALTA", "high"), ("b", "AFUERAS TRENZADAS · BAJA", "low")):
        jobs.append((f"factory_braid_{suffix}.tscn", lambda K, t=title: braid_stage(K, t), braid_spawns(),
                     {"stage": "0", "exit_path": 'NodePath("../FactoryDoor")', "braid_bias": f'"{bias}"'}, -APPROACH + 200, 0.0))
    for theme, suffix in zip("abcdef", ["", "_b", "_c", "_d", "_e", "_f"]):
        start = 160
        jobs.append((f"factory_indoor{suffix}.tscn", lambda K, t=theme: indoor_stage(K, t), indoor_spawns(theme),
                     {"stage": "1", "exit_path": 'NodePath("../BossDoor")'}, start, None))
    jobs += [
        ("factory_boss.tscn", build_boss, [], {"stage": "2", "spawner_path": 'NodePath("../BossSpawner")', "right_portal_x": f"{ARENA_WIDTH - 250}"}, 200, None),
        ("tower_finale.tscn", build_tower, [], {"stage": "3", "spawner_path": 'NodePath("../BossSpawner")', "sun_position": K_vec(ARENA_WIDTH - 450, 0)}, 200, None),
    ]
    # Vuelta del León Rojo: misma sala al revés para cada afuera, interior y la arena del guardián.
    reverse_jobs = []
    for filename, build, spawns, props, player_x, background in jobs:
        if filename.startswith(("factory_outdoor", "factory_indoor", "factory_boss")):
            rev_props = {"stage": props["stage"], "return_trip": "true"}
            reverse_jobs.append((filename.replace(".tscn", "_rev.tscn"), build, spawns, rev_props,
                                 lambda: LAST_EXIT, background))
    import sys
    global REVERSE
    for filename, build, spawns, props, player_x, background in jobs + reverse_jobs:
        if len(sys.argv) > 1 and not any(arg in filename for arg in sys.argv[1:]):
            continue
        REVERSE = filename.endswith("_rev.tscn")
        K = importlib.reload(level_kit)
        scene(K, props, spawns, build, player_x, background=background)
        K.S.write(K.PROJECT / filename)
        print(filename, "generado con", len(K.S.nodes), "nodos")
    REVERSE = False


def K_vec(x, y):
    return f"Vector2({x:g}, {y:g})"


if __name__ == "__main__":
    main()
