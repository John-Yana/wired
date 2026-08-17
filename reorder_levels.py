import json

src = r'C:\Users\jack\Desktop\Rewire-Flutter-App-3.41-Compatible\Rewire-Flutter-App\HTML-JS VERSION\rewire\levels\levels.json'
dst = r'C:\Users\jack\Desktop\Rewire-Flutter-App-3.41-Compatible\Rewire-Flutter-App\assets\levels\levels.json'

data = json.load(open(src))
print(f'Loaded {len(data)} levels')

# Separate single-wire and multi-wire
singles = [d for d in data if d['meta']['wires'] < 2]
multis = [d for d in data if d['meta']['wires'] >= 2]

print(f'Single-wire: {len(singles)}, Multi-wire: {len(multis)}')

# Sort each by difficulty
singles.sort(key=lambda m: (m['meta']['difficulty'], m['meta'].get('raw', 0)))
multis.sort(key=lambda m: (m['meta']['difficulty'], m['meta'].get('raw', 0)))

# Very small tutorial: just the first 5 single-wire levels
tutorial = singles[:5]
harder_singles = singles[5:]

print(f'Tutorial singles: {len(tutorial)}')
print(f'Harder singles: {len(harder_singles)}')
print(f'Tutorial difficulties: {[t["meta"]["difficulty"] for t in tutorial]}')

# Build campaign: first 5 single-wires (tutorial), then ALL multi-wire, then harder singles
out = tutorial + multis + harder_singles

print(f'Final campaign: {len(out)} levels')
print(f'\nFirst 15 wire counts:')
for i in range(min(15, len(out))):
    print(f'  Level {i+1}: {out[i]["meta"]["wires"]} wires, difficulty {out[i]["meta"]["difficulty"]}')

print(f'...')
print(f'Level 3890-3897 (start of harder singles):')
for i in range(3889, min(3897, len(out))):
    print(f'  Level {i+1}: {out[i]["meta"]["wires"]} wires, difficulty {out[i]["meta"]["difficulty"]}')

# Update IDs
for i, m in enumerate(out):
    m['id'] = i + 1
    m['chapter'] = i // 25 + 1
    m['indexInChapter'] = i % 25 + 1

json.dump(out, open(dst, 'w'), separators=(',', ':'))
print(f'\nSaved {len(out)} levels to levels.json')

# Verify tool levels
tool_meta = ['mustPush', 'mustClear', 'mustSwitch']
tool_counts = {m: 0 for m in tool_meta}
for level in out:
    meta = level.get('meta', {})
    for t in tool_meta:
        if meta.get(t) is not None:
            tool_counts[t] += 1
total_tools = sum(tool_counts.values())
print(f'Tool levels: {total_tools}')
