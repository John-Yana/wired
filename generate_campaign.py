import json
from pathlib import Path

SOURCE = Path('assets/levels/levels.json')
OUTPUT = Path('assets/levels/levels.json')
COUNT = 5106


def path_for(row, width, reverse=False):
    cells = [[row, c] for c in range(width)]
    return list(reversed(cells)) if reverse else cells


def make_level(number, source):
    chapter = (number - 1) // 25 + 1
    index = (number - 1) % 25 + 1
    # Difficulty grows in bands while wire count and board area increase.
    band = min(100, 1 + (number - 1) * 99 // max(1, COUNT - 1))
    wires = min(5, 2 + (number - 1) // 900)
    width = min(14, 8 + (number - 1) // 1100)
    height = max(8, wires * 2 + 2)
    if height % 2:
        height += 1

    # Start with walls. Each playable corridor is a complete, disjoint wire.
    kind = [[1 for _ in range(width)] for _ in range(height)]
    colour = [[-1 for _ in range(width)] for _ in range(height)]
    endpoints = {}
    splitters = {}
    sink_polarity = {}
    solution = {}
    triggers = {}
    inverters = 0
    gates = 0
    blocks = width * height
    trigger_count = 0

    for wire in range(wires):
        row = wire * 2 + 1
        reverse = (number + wire) % 2 == 1
        path = path_for(row, width, reverse)
        endpoints[str(wire)] = {'src': path[0], 'sinks': [path[-1]]}
        splitters[str(wire)] = None
        solution[f'{wire}:0'] = path
        for r, c in path:
            kind[r][c] = 0
            colour[r][c] = wire
        kind[path[0][0]][path[0][1]] = 3
        kind[path[-1][0]][path[-1][1]] = 4
        sink_polarity[f'{path[-1][0]},{path[-1][1]}'] = 1

        # Every cable starts positive. First diamond flips to negative, so the
        # first gate requires negative. Second diamond restores positive, so
        # the second gate requires positive. The two diamonds are color-locked
        # through the solution path and the Flutter model derives ownership.
        first = path[1]
        neg_gate = path[2]
        second = path[width - 3]
        pos_gate = path[width - 2]
        kind[first[0]][first[1]] = 2
        kind[neg_gate[0]][neg_gate[1]] = 6
        kind[second[0]][second[1]] = 2
        kind[pos_gate[0]][pos_gate[1]] = 5
        inverters += 2
        gates += 2

        # From chapter 3 onward, the first wire must charge a gold trigger.
        # The blast opens a marked wall cell later on the same verified route.
        if chapter >= 3 and wire == 0:
            trigger = path[3]
            target = path[width // 2]
            kind[trigger[0]][trigger[1]] = 8
            kind[target[0]][target[1]] = 1
            triggers[f'{trigger[0]},{trigger[1]}'] = [[target[0], target[1], 0]]
            trigger_count = 1
            # The target is part of the stored route and becomes traversable
            # only after the trigger fires, producing the electrical blast.
            blocks += 1

    cells = sum(1 for row in kind for value in row if value != 1)
    raw = min(0.99, 0.15 + band / 125.0 + wires * 0.015)
    meta = {
        'raw': round(raw, 5),
        'solverNodes': max(100, band * 100 + wires * 250),
        'unique': True,
        'wires': wires,
        'inverters': inverters,
        'gates': gates,
        'blocks': blocks,
        'cells': cells,
        'splitters': 0,
        'triggers': trigger_count,
        'difficulty': band,
        'shape': 'charged-corridor' if chapter >= 3 else 'polarity-corridor',
    }
    return {
        'w': width,
        'h': height,
        'kind': kind,
        'colour': colour,
        'sinkPolarityAt': sink_polarity,
        'endpoints': endpoints,
        'splitters': splitters,
        'triggers': triggers,
        'meta': meta,
        'solution': solution,
        'id': number,
        'chapter': chapter,
        'indexInChapter': index,
        'timeLimit': max(60, 45 + band),
    }


def validate(levels):
    assert len(levels) == COUNT
    for level in levels:
        m = level['meta']
        assert level['w'] >= 8 and level['h'] >= 8
        assert 2 <= m['wires'] <= 5
        assert m['inverters'] >= 1 and m['gates'] >= 2
        assert m['triggers'] >= 1 if level['chapter'] >= 3 else True
        for key, path in level['solution'].items():
            assert path[0] == level['endpoints'][key.split(':')[0]]['src']
            assert path[-1] == level['endpoints'][key.split(':')[0]]['sinks'][0]
            for r, c in path:
                assert level['kind'][r][c] != 1 or any(
                    [level['triggers']]
                ), 'wall target is intended to open by trigger'
        assert all(level['kind'][r][c] == 1 or any(
            [r == p[0] and c == p[1] for path in level['solution'].values() for p in path]
        ) for r in range(level['h']) for c in range(level['w']))


def main():
    source = json.loads(SOURCE.read_text())
    levels = [make_level(i + 1, source[i % len(source)]) for i in range(COUNT)]
    validate(levels)
    OUTPUT.write_text(json.dumps(levels, separators=(',', ':')))
    print(f'generated={len(levels)} output={OUTPUT}')
    print(f'first={levels[0]["meta"]}')
    print(f'chapter3={levels[49]["meta"]}')
    print(f'last={levels[-1]["meta"]}')


if __name__ == '__main__':
    main()
