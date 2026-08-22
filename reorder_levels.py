import json

src = r'C:\Users\jack\Desktop\Rewire-Flutter-App-3.41-Compatible\Rewire-Flutter-App\HTML-JS VERSION\rewire\levels\levels.json'
dst = r'C:\Users\jack\Desktop\Rewire-Flutter-App-3.41-Compatible\Rewire-Flutter-App\assets\levels\levels.json'

MIN_WIDTH = 8
MIN_HEIGHT = 8
MIN_WIRES = 2
MAX_WIRES = 5
MIN_DIAMONDS = 1
MIN_GATES = 2


def diamonds_have_owners(level):
    owners = {}
    for key, path in level.get('solution', {}).items():
        colour = int(str(key).split(':')[0])
        for cell in path:
            owners[tuple(cell)] = colour

    for r, row in enumerate(level.get('kind', [])):
        for c, kind in enumerate(row):
            if kind == 2 and (r, c) not in owners:
                return False
    return True


def valid_campaign_level(level):
    meta = level.get('meta', {})
    wires = meta.get('wires', 0)
    return (
        level.get('w', 0) >= MIN_WIDTH
        and level.get('h', 0) >= MIN_HEIGHT
        and MIN_WIRES <= wires <= MAX_WIRES
        and meta.get('inverters', 0) >= MIN_DIAMONDS
        and meta.get('gates', 0) >= MIN_GATES
        and diamonds_have_owners(level)
    )


data = json.load(open(src))
print(f'Loaded {len(data)} levels')

invalid = [d for d in data if not valid_campaign_level(d)]
valid = [d for d in data if valid_campaign_level(d)]
print(f'Rejected by campaign constraints: {len(invalid)}')
print(f'Valid campaign levels: {len(valid)}')
print(
    'Rules: '
    f'{MIN_WIDTH}x{MIN_HEIGHT}+ boards, '
    f'{MIN_WIRES}-{MAX_WIRES} wires, '
    f'{MIN_DIAMONDS}+ color-locked diamonds, '
    f'{MIN_GATES}+ gates'
)

# Sort by measured difficulty so the campaign never appends the old easy
# single-wire tail after the complex boards. Raw solver effort breaks ties.
valid.sort(key=lambda level: (
    level['meta'].get('difficulty', 0),
    level['meta'].get('solverNodes', 0),
    level['meta'].get('raw', 0),
))

# Update IDs and campaign placement after filtering and sorting.
for i, level in enumerate(valid):
    level['id'] = i + 1
    level['chapter'] = i // 25 + 1
    level['indexInChapter'] = i % 25 + 1

json.dump(valid, open(dst, 'w'), separators=(',', ':'))
print(f'Saved {len(valid)} levels to levels.json')

# Verify tool levels remain represented in the retained campaign.
tool_meta = ['mustPush', 'mustClear', 'mustSwitch']
tool_counts = {name: 0 for name in tool_meta}
for level in valid:
    meta = level.get('meta', {})
    for name in tool_meta:
        if meta.get(name) is not None:
            tool_counts[name] += 1
print(f'Tool levels: {sum(tool_counts.values())}')
print(f'Wire counts: {sorted({level["meta"].get("wires", 0) for level in valid})}')
print(f'Difficulty range: {valid[0]["meta"]["difficulty"] if valid else "n/a"}..{valid[-1]["meta"]["difficulty"] if valid else "n/a"}')
