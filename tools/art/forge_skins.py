#!/usr/bin/env python3
"""Normaliza los cuerpos de enemy_art.py a píxel duro. Misma caja y ancla inferior.
Desde raíz: python3 tools/art/forge_skins.py; importar y ejecutar capture_forge.gd.
"""
from pathlib import Path
from PIL import Image, ImageColor, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[2] / 'assets/sprites/enemies'
OUT = ROOT / 'forge_v3'
# Rampas de metal: sombra de junta, planos en sombra, planos de luz y reflejo.
METALS = {
    'chaser':        '19172a 263541 405851 768c55 b3c765 e1ee91 fffdd5',
    'shield_bearer': '211b39 353158 555380 8884ad b3c4db e1f6ff ffffff',
    'hawk':          '142039 184459 197580 28b29a 70edbe bbffcb fffde3',
    'sentinel':      '211934 433048 805040 c58443 f0b957 ffde91 fffacf',
    'rifleman':      '191a34 273351 435f7b 6296ae 94cadd d1f4fa ffffff',
    'stinger':       '211637 473064 7952a4 c17ddd f3b4ef ffe4fa ffffff',
    'restorer':      '1d2042 294464 408293 73c6cb b4f4df fffad4 ffffff',
    'hound':         '241b36 41364c 6f6274 aa9396 dabfb3 ffe3bc ffffea',
}
HOT = '751639 d92539 ff4833 ff762d ffb946 fff49e ffffff'
COLD = '0a526a 0087a2 00c7d2 26fff0 b9ffff ffffff ffffff'
INK = (10, 10, 26, 255)


def palette(colors):
    return [ImageColor.getrgb('#' + rgb) + (255,) for rgb in colors.split()]


def normalize(src, name):
    metal, hot, cold = map(palette, (METALS[name], HOT, COLD))
    # El lienzo no cambia. Muestrear antes de indexar evita ruido en la reducción.
    small = src.resize(tuple(round(n / 2) for n in src.size), Image.Resampling.LANCZOS)
    mask = small.getchannel('A').point(lambda v: 255 if v >= 104 else 0)
    outline = mask.filter(ImageFilter.MaxFilter(3))
    light = ImageOps.autocontrast(ImageOps.grayscale(small), cutoff=(1, 2), mask=mask)
    dst = Image.new('RGBA', small.size)
    dst.paste(INK, mask=outline)
    for y in range(small.height):
        for x in range(small.width):
            if not mask.getpixel((x, y)):
                continue
            r, g, b, _ = small.getpixel((x, y))
            level = light.getpixel((x, y)) // 40
            if name == 'restorer' and r > 110 and r > g * 1.3:
                color = hot[min(6, g // 32)]
            elif name == 'restorer' and g > r * 1.22 and b > r * 1.22:
                color = cold[min(6, g // 48)]
            elif r > 90 and r > 1.6 * g and g < 115 and name != 'restorer':
                color = hot[min(6, (r - 90) // 44 + g // 65)]
            else:
                # Bisel iluminado arriba a la izquierda; mantener oscuras las juntas.
                if not y or not mask.getpixel((x, y - 1)):
                    level = max(level, 4)
                elif not x or not mask.getpixel((x - 1, y)):
                    level = max(level, 2)
                color = metal[level]
            dst.putpixel((x, y), color)
    return dst.resize(src.size, Image.Resampling.NEAREST)


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    for name in METALS:
        src = Image.open(ROOT / (name + '.png')).convert('RGBA')
        print(name, src.size)
        normalize(src, name).save(OUT / (name + '.png'))
