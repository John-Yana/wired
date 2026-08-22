import json
from pathlib import Path

levels=json.loads(Path('assets/levels/levels.transformed.json').read_text())
errors=[]
for l in levels:
    m=l['meta']
    if not (l['w']>=8 and l['h']>=8 and 3<=m['wires']<=5 and m['inverters']>=2 and m['gates']>=2):
        errors.append((l['id'],'metadata'))
    total_turns=0
    for key,path in l['solution'].items():
        if len(path)<2: errors.append((l['id'],key,'short'))
        for a,b in zip(path,path[1:]):
            if abs(a[0]-b[0])+abs(a[1]-b[1])!=1:
                errors.append((l['id'],key,'nonadjacent'))
        total_turns += sum((b[0]-a[0],b[1]-a[1]) != (c[0]-b[0],c[1]-b[1]) for a,b,c in zip(path,path[1:],path[2:]))
    if total_turns<3: errors.append((l['id'],'turns',total_turns))
    all_solution_cells = {tuple(p) for path in l['solution'].values() for p in path}
    reachable_triggers = 0
    for t,effects in l['triggers'].items():
        tr=tuple(map(int,t.split(',')))
        if tr in all_solution_cells:
            reachable_triggers += 1
    if l['chapter']>=3 and reachable_triggers < 1:
        errors.append((l['id'],'trigger_route'))
print('levels=',len(levels))
print('errors=',len(errors))
print('first_errors=',errors[:20])
if errors: raise SystemExit(1)
