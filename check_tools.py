import json

dst = r'C:\Users\jack\Desktop\Rewire-Flutter-App-3.41-Compatible\Rewire-Flutter-App\assets\levels\levels.json'

data = json.load(open(dst))

# Count tool levels
tool_levels = [m for m in data if m.get('required') is not None]
print(f'Levels with required tool: {len(tool_levels)}')

# Check the 'required' field in first samples
for i in range(min(200, len(data))):
    req = data[i].get('required')
    if req is not None:
        print(f'  Level {i+1}: requires {req}')

# Sample level structure
if len(data) > 0:
    print(f'\nSample level keys: {list(data[0].keys())}')
    print(f'Sample level meta: {data[0]["meta"]}')
