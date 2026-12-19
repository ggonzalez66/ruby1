"""Required extractor rooms must not be embedded in solid geometry."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def vec(props, key):
    x, y = re.search(rf"^{key} = Vector2\(([^,]+), ([^)]+)\)$", props, re.M).groups()
    return float(x), float(y)


def overlaps(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def main():
    failures = []
    count = 0
    rooms = sorted(ROOT.glob('factory_outdoor*.tscn')) + sorted(ROOT.glob('factory_indoor*.tscn'))
    for room in rooms:
        solids, posts = {}, {}
        for name, kind, props in re.findall(r'^\[node name="([^"]+)" type="([^"]+)"[^\n]*\]\n([^\[]*)', room.read_text(), re.M):
            if name.endswith('Extractor') and kind == 'Area2D':
                posts[name] = vec(props, 'position')
            elif kind == 'StaticBody2D' and 'collision_layer = 2\n' in props and '\nsize = Vector2(' in props and 'one_way = true' not in props:
                x, y = vec(props, 'position')
                w, h = vec(props, 'size')
                solids[name] = (x - w / 2, y - h / 2, x + w / 2, y + h / 2)
        assert posts, f'{room.name}: no se encontraron extractores'
        for name, (x, floor) in posts.items():
            count += 1
            # Desde fuera de ambas compuertas hasta la máquina, con la altura completa de Viridy de pie (110 px).
            access = (x - 250, floor - 110, x + 250, floor - 2)
            for solid, bounds in solids.items():
                if overlaps(access, bounds):
                    failures.append(f'{room.name}: {name} bloqueado por {solid}')
    for failure in failures:
        print(f'FAIL {failure}')
    print(f'RESULTADO: {count} puestos revisados, {len(failures)} bloqueos')
    return bool(failures)


if __name__ == '__main__':
    raise SystemExit(main())
