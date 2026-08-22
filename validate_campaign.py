import json
from pathlib import Path

levels = json.loads(Path('assets/levels/levels.json').read_text())
errors = []
for level in levels:
    w, h = level['w'], level['h']
    kind = level['kind']
    colour = level['colour']
    solution = level['solution']
    owners = {}
    for key, path in solution.items():
        wire = int(key.split(':')[0])
        for p in path:
            owners[tuple(p)] = wire
    for key, path in solution.items():
        wire = int(key.split(':')[0])
        if len(path) < 2:
            errors.append((level['id'], key, 'short path'))
            continue
        for a, b in zip(path, path[1:]):
            if abs(a[0] - b[0]) + abs(a[1] - b[1]) != 1:
                errors.append((level['id'], key, 'non-adjacent'))
        polarity = 1
        trigger_seen = False
        for r, c in path[1:]:
            cell = kind[r][c]
            if cell == 1:
                if level['chapter'] < 3 or not trigger_seen:
                    errors.append((level['id'], key, 'wall before explosion'))
            if cell == 2 and owners.get((r, c)) != wire:
                errors.append((level['id'], key, 'wrong diamond owner'))
                polarity *= -1
            elif cell == 2:
                polarity *= -1
            elif cell == 6 and polarity != -1:
                errors.append((level['id'], key, 'negative gate mismatch'))
            elif cell == 5 and polarity != 1:
                errors.append((level['id'], key, 'positive gate mismatch'))
            elif cell == 8:
                trigger_seen = True
    if level['chapter'] >= 3 and not level['triggers']:
        errors.append((level['id'], 'level', 'missing trigger'))

print('levels=', len(levels))
print('errors=', len(errors))
print('first_errors=', errors[:20])
if errors:
    raise SystemExit(1)
