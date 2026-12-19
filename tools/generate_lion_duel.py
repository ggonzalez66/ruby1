#!/usr/bin/env python3
"""Genera lion_duel.tscn: el duelo contra el León Blanco tras la carrera del sol.

Uso: python3 tools/generate_lion_duel.py   (desde la raíz del proyecto)

Una arena de piedra solar con dos cornisas para esquivar las ondas del pesado. El León (boss_white_lion.gd)
lee el resultado de la carrera; lion_duel.gd hace aparecer el Ruby1 al vencerlo.
"""

from level_kit import *  # noqa: F401,F403 (escena S, recursos y helpers comunes)

W = 2600
TOP = -1400
SUN_BACKGROUND = S.ext_res("Script", "res://sun_background.gd", "23_sunbg")
LION = S.ext_res("Script", "res://boss_white_lion.gd", "24_lion")
DUEL = S.ext_res("Script", "res://lion_duel.gd", "25_duel")

S.node("SunBackground", "ParallaxBackground", {"script": f'ExtResource("{SUN_BACKGROUND}")', "world_height": f"{-TOP:g}"})
block("BoundaryLeft", -60, 0, TOP, 400, SUN_STYLE)
block("BoundaryRight", W, W + 60, TOP, 400, SUN_STYLE)
block("BoundaryTop", -60, W + 60, TOP - 60, TOP, SUN_STYLE)
block("Ground", 0, W, 0, 400, SUN_STYLE)
# Cornisas laterales (atravesables) para esquivar las ondas del pesado.
catwalk("LedgeWest", 420, 820, -230, style=SUN_STYLE)
catwalk("LedgeEast", W - 820, W - 420, -230, style=SUN_STYLE)
floor_title("TitleDuel", 160, -560, "EL CORAZÓN DEL SOL · EL LEÓN BLANCO")
S.node("WhiteLion", "Area2D", {
    "position": vec(W - 600, 0), "script": f'ExtResource("{LION}")',
    "max_health": 160, "min_x": "120", "max_x": f"{W - 120}", "engage_distance": "1400",
})
S.node("LionDuel", "Node", {"script": f'ExtResource("{DUEL}")', "ruby_position": vec(W / 2, -2)})

player_and_ui(500, -2, {
    "title_text": '"RUBY1"',
    "message_text": '"Venciste al León Blanco y te fundiste con el Ruby1."',
    "final_screen": "true",
})

S.write(PROJECT / "lion_duel.tscn")
print("lion_duel.tscn generado con", len(S.nodes), "nodos")
