"""Re-export only the three rooms adopting the approved reusable table kit.
blender --background --factory-startup --python tools/outpost/update_utility_tables.py
"""
import sys, json, hashlib
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_outpost_buildings as source
manifest_path = source.RT / 'manifest.json'
manifest = json.loads(manifest_path.read_text())
for name, fn in [('bar1', lambda: source.barracks_room('bar1')), ('bar2', lambda: source.barracks_nco('bar2')), ('mess', source.mess)]:
    source.export(fn(), 6000)
    entry = source.receipt[name]
    assert entry['solids'] == manifest[name]['solids'], f'{name}: walking footprints changed'
    for key in ('walls', 'windows', 'doors', 'loot', 'reads', 'stove', 'props'):
        assert entry.get(key) == manifest[name].get(key), f'{name}: unrelated {key} changed'
    entry['generator_sha256'] = hashlib.sha256(Path(source.__file__).read_bytes()).hexdigest()
    manifest[name] = entry
update = {'generator': 'tools/outpost/update_utility_tables.py', 'assets': ['bar1','bar2','mess'], 'source_sha256': hashlib.sha256(Path(source.__file__).read_bytes()).hexdigest()}
updates = manifest['_provenance'].setdefault('updates', [])
updates[:] = [item for item in updates if item.get('generator') != update['generator']]
updates.append(update)
manifest_path.write_text(json.dumps(manifest, indent=1) + '\n')
print('UTILITY_TABLE_ROOMS updated only bar1/bar2/mess; walking, walls, doors, stock and story preserved')
