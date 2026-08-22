import copy
import json
from pathlib import Path

SOURCE = Path('assets/levels/levels.json')
OUTPUT = Path('assets/levels/levels.transformed.json')

EMPTY, BLOCK, INVERTER, SOURCE_K, SINK, GATE_POS, GATE_NEG, SPLITTER, TRIGGER = range(9)


def shift_path(path, dr, dc):
    return [[r + dr, c + dc] for r, c in path]


def cell_key(p):
    return f'{p[0]},{p[1]}'


def turns(path):
    n = 0
    for a, b, c in zip(path, path[1:], path[2:]):
        n += (b[0] - a[0], b[1] - a[1]) != (c[0] - b[0], c[1] - b[1])
    return n


def lane_path(row, width, lane):
    left, right = 1, width - 2
    if lane % 2 == 0:
        return ([[row, c] for c in range(left, right + 1)]
                + [[row + 1, right]]
                + [[row + 1, c] for c in range(right - 1, left, -1)])
    return ([[row, c] for c in range(right, left - 1, -1)]
            + [[row + 1, left]]
            + [[row + 1, c] for c in range(left + 1, right)])


def usable_interior(path, kind):
    return [p for p in path[1:-1] if kind[p[0]][p[1]] in (EMPTY, INVERTER, GATE_POS, GATE_NEG)]


def add_polarity_nodes(path, wire, kind, colour):
    interior = usable_interior(path, kind)
    if len(interior) < 4:
        return 0, 0
    first, neg, second, pos = interior[0], interior[1], interior[-2], interior[-1]
    for p in (first, second):
        kind[p[0]][p[1]] = INVERTER
        colour[p[0]][p[1]] = wire
    kind[neg[0]][neg[1]] = GATE_NEG
    kind[pos[0]][pos[1]] = GATE_POS
    return 2, 2


def add_gold_trigger(path, kind, triggers):
    # Choose a trigger before a later route cell, avoiding the polarity nodes.
    candidates = [p for p in path[1:-1] if kind[p[0]][p[1]] not in (INVERTER, GATE_POS, GATE_NEG)]
    if len(candidates) >= 2:
        trigger, target = candidates[0], candidates[-1]
    else:
        # Short original legs still get a real sequential dependency: choose
        # two adjacent interior cells, keeping source and sink untouched.
        pairs = [(path[i], path[i + 1]) for i in range(1, len(path) - 2)]
        if not pairs:
            return 0
        trigger, target = pairs[0]
    if trigger == target:
        return 0
    kind[trigger[0]][trigger[1]] = TRIGGER
    kind[target[0]][target[1]] = BLOCK
    triggers[cell_key(trigger)] = [[target[0], target[1], EMPTY]]
    return 1


def ensure_gate_count(solution, kind, minimum=2):
    gates = sum(v in (GATE_POS, GATE_NEG) for row in kind for v in row)
    if gates >= minimum:
        return
    for path in sorted(solution.values(), key=len, reverse=True):
        polarity = 1
        for i, p in enumerate(path[1:-1], start=1):
            r, c = p
            if kind[r][c] == INVERTER:
                polarity *= -1
                continue
            if kind[r][c] in (TRIGGER, BLOCK, SOURCE_K, SINK):
                continue
            if kind[r][c] not in (GATE_POS, GATE_NEG):
                kind[r][c] = GATE_POS if polarity > 0 else GATE_NEG
                gates += 1
                if gates >= minimum:
                    return


def add_turn_detour(path, kind, colour, wire, occupied):
    for i, (a, b) in enumerate(zip(path, path[1:])):
        dr, dc = b[0] - a[0], b[1] - a[1]
        options = []
        if dr == 0:
            for side in (-1, 1):
                options.append(([a[0] + side, a[1]], [b[0] + side, b[1]]))
        else:
            for side in (-1, 1):
                options.append(([a[0], a[1] + side], [b[0], b[1] + side]))
        for p, q in options:
            if any(x[0] < 0 or x[1] < 0 or x[0] >= len(kind) or x[1] >= len(kind[0]) for x in (p, q)):
                continue
            if tuple(p) in occupied or tuple(q) in occupied:
                continue
            if kind[p[0]][p[1]] not in (BLOCK, EMPTY) or kind[q[0]][q[1]] not in (BLOCK, EMPTY):
                continue
            kind[p[0]][p[1]] = EMPTY
            kind[q[0]][q[1]] = EMPTY
            colour[p[0]][p[1]] = wire
            colour[q[0]][q[1]] = wire
            return path[:i + 1] + [p, q] + path[i + 1:]
    return path


def transform(original):
    old_w, old_h = original['w'], original['h']
    old_endpoints = original.get('endpoints', {})
    old_wires = len(old_endpoints)
    target_wires = min(5, max(3, old_wires + 1))
    extra = max(0, target_wires - old_wires)

    # Add genuine margins around the original board. The original geometry is
    # copied intact into the center, not replaced by a template.
    width = max(8, old_w + 4)
    top_margin = 2 + extra * 2
    height = max(8, old_h + top_margin + 2)
    dr, dc = top_margin, 2
    kind = [[BLOCK for _ in range(width)] for _ in range(height)]
    colour = [[-1 for _ in range(width)] for _ in range(height)]

    for r in range(old_h):
        for c in range(old_w):
            kind[r + dr][c + dc] = original['kind'][r][c]
            colour[r + dr][c + dc] = original['colour'][r][c]

    endpoints = {}
    splitters = {}
    solution = {}
    sink_polarity = {}
    triggers = {}

    # Preserve all original routes and metadata positions.
    for key, ep in original.get('endpoints', {}).items():
        wire = int(key)
        if wire >= target_wires:
            continue
        src = [ep['src'][0] + dr, ep['src'][1] + dc]
        sinks = [[p[0] + dr, p[1] + dc] for p in ep['sinks']]
        endpoints[key] = {'src': src, 'sinks': sinks}
        splitters[key] = None if original.get('splitters', {}).get(key) is None else [
            original['splitters'][key][0] + dr, original['splitters'][key][1] + dc]
    for key, path in original.get('solution', {}).items():
        wire = int(key.split(':')[0])
        if wire >= target_wires:
            continue
        solution[key] = shift_path(path, dr, dc)
    for key, value in original.get('sinkPolarityAt', {}).items():
        r, c = map(int, key.split(','))
        sink_polarity[cell_key([r + dr, c + dc])] = value
    for key, effects in original.get('triggers', {}).items():
        r, c = map(int, key.split(','))
        triggers[cell_key([r + dr, c + dc])] = [[er + dr, ec + dc, nk] for er, ec, nk in effects]

    # Remove only the least structurally complex original wire when a legacy
    # level has six wires. Preserve the routes with the most turns and cells.
    if old_wires > target_wires:
        grouped = {
            wire: [p for key, p in solution.items() if int(key.split(':')[0]) == wire]
            for wire in range(old_wires)
        }
        removed_wire = min(grouped, key=lambda wire: (
            sum(turns(p) for p in grouped[wire]),
            sum(len(p) for p in grouped[wire])))
        removed = str(removed_wire)
        for p in [p for paths in grouped[removed_wire] for p in paths]:
            if kind[p[0]][p[1]] not in (BLOCK,):
                kind[p[0]][p[1]] = EMPTY
                colour[p[0]][p[1]] = -1
        for key in list(solution):
            if key.split(':')[0] == removed:
                solution.pop(key)
        endpoints.pop(removed, None)
        splitters.pop(removed, None)

    # Add supplemental wires only in the new margin, with corners and turns.
    for add in range(extra):
        wire = old_wires + add
        row = add * 2
        path = lane_path(row, width, add)
        endpoints[str(wire)] = {'src': path[0], 'sinks': [path[-1]]}
        splitters[str(wire)] = None
        solution[f'{wire}:0'] = path
        for r, c in path:
            kind[r][c] = EMPTY
            colour[r][c] = wire
        kind[path[0][0]][path[0][1]] = SOURCE_K
        kind[path[-1][0]][path[-1][1]] = SINK
        sink_polarity[cell_key(path[-1])] = 1

    # Add polarity dependencies to every wire's actual route.
    inverters = 0
    gates = 0
    for key, path in solution.items():
        wire = int(key.split(':')[0])
        i, g = add_polarity_nodes(path, wire, kind, colour)
        inverters += i
        gates += g

    # Existing gold triggers are preserved; later boards gain a real
    # trigger->wall dependency on an actual route rather than a decorative tile.
    if original.get('chapter', 1) >= 3 and solution:
        trigger_path = max(solution.values(), key=len)
        added = add_gold_trigger(trigger_path, kind, triggers)
    else:
        added = 0

    ensure_gate_count(solution, kind, minimum=2)
    total_turns = sum(turns(path) for path in solution.values())
    if total_turns < 3 and solution:
        occupied = {tuple(p) for path in solution.values() for p in path}
        key, longest = max(solution.items(), key=lambda item: len(item[1]))
        wire = int(key.split(':')[0])
        solution[key] = add_turn_detour(longest, kind, colour, wire, occupied)
    cells = sum(v != BLOCK for row in kind for v in row)
    meta = copy.deepcopy(original.get('meta', {}))
    meta.update({
        'wires': len(endpoints),
        'inverters': sum(v == INVERTER for row in kind for v in row),
        'gates': sum(v in (GATE_POS, GATE_NEG) for row in kind for v in row),
        'triggers': len(triggers),
        'blocks': sum(v == BLOCK for row in kind for v in row),
        'cells': cells,
        'shape': f"{meta.get('shape', 'mixed')}-expanded",
    })
    out = copy.deepcopy(original)
    out.update({
        'w': width, 'h': height, 'kind': kind, 'colour': colour,
        'endpoints': endpoints, 'splitters': splitters,
        'sinkPolarityAt': sink_polarity, 'triggers': triggers,
        'solution': solution, 'meta': meta,
    })
    return out


def validate(levels):
    assert len(levels) == 5106
    for l in levels:
        m = l['meta']
        assert l['w'] >= 8 and l['h'] >= 8
        assert 2 <= m['wires'] <= 5
        assert m['inverters'] >= 2 and m['gates'] >= 2
        assert sum(turns(path) for path in l['solution'].values()) >= 3
        for key, path in l['solution'].items():
            assert len(path) >= 2
            for a, b in zip(path, path[1:]):
                assert abs(a[0] - b[0]) + abs(a[1] - b[1]) == 1
        if l.get('chapter', 1) >= 3:
            assert m['triggers'] >= 1


def main():
    source = json.loads(SOURCE.read_text())
    transformed = [transform(level) for level in source]
    validate(transformed)
    OUTPUT.write_text(json.dumps(transformed, separators=(',', ':')))
    print('generated=', len(transformed), 'output=', OUTPUT)
    print('level1=', transformed[0]['w'], transformed[0]['h'], transformed[0]['meta'])
    print('level7=', transformed[6]['w'], transformed[6]['h'], transformed[6]['meta'])
    print('level100=', transformed[99]['w'], transformed[99]['h'], transformed[99]['meta'])
    print('level5106=', transformed[-1]['w'], transformed[-1]['h'], transformed[-1]['meta'])


if __name__ == '__main__':
    main()
