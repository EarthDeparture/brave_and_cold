"""Inspect shipped GLB bytes and recorded PCM; no renderer or source assets modified."""
from pathlib import Path
import json,struct,math,hashlib,wave,array
ROOT=Path(__file__).resolve().parents[1];ASSETS=ROOT/'brave-and-cold/assets';results=[]
def glb(path):
 raw=path.read_bytes();magic,version,total=struct.unpack_from('<III',raw)
 assert magic==0x46546c67 and version==2 and total==len(raw),path
 size,kind=struct.unpack_from('<II',raw,12);assert kind==0x4e4f534a
 return json.loads(raw[20:20+size])
for name,budget in [('bulkhead_strip',1600),('retro_pc',18000)]:
 folder=ASSETS/'furniture'/name;m=json.loads((folder/'manifest.json').read_text());spec=m if name=='bulkhead_strip' else m['variants']['desk_set'];path=folder/(name+'.glb');data=glb(path)
 assert hashlib.sha256(path.read_bytes()).hexdigest()==spec['sha256']
 triangles=0;surfaces=0
 for mesh in data['meshes']:
  for p in mesh['primitives']:
   assert p.get('mode',4)==4
   count=data['accessors'][p['indices']]['count'];assert count%3==0;triangles+=count//3;surfaces+=1
   position=data['accessors'][p['attributes']['POSITION']]
   assert all(math.isfinite(v) for v in position['min']+position['max'])
 assert triangles==spec['triangles'] and triangles<=budget
 assert all('uri' not in image or image['uri'].startswith('data:') for image in data.get('images',[])), 'external image dependency'
 results.append({'asset':name,'triangles':triangles,'surfaces':surfaces,'bytes':path.stat().st_size,'sha256':spec['sha256'],'portable_images':True})
water_folder=ASSETS/'furniture/bunker_water_system';water=json.loads((water_folder/'manifest.json').read_text())
assert water['budget_triangles_each']<=5000
for variant,spec in water['variants'].items():
 path=ROOT/'brave-and-cold'/spec['model'].replace('res://','');data=glb(path)
 assert hashlib.sha256(path.read_bytes()).hexdigest()==spec['sha256']
 triangles=0;surfaces=0
 for mesh in data['meshes']:
  for primitive in mesh['primitives']:
   assert primitive.get('mode',4)==4
   count=data['accessors'][primitive['indices']]['count'];assert count%3==0;triangles+=count//3;surfaces+=1
   position=data['accessors'][primitive['attributes']['POSITION']]
   assert all(math.isfinite(v) for v in position['min']+position['max'])
 assert triangles==spec['triangles'] and triangles<=water['budget_triangles_each']
 assert len(spec['shot_boxes'])>=3 and all(min(box['size'])>0 for box in spec['shot_boxes'])
 results.append({'asset':'bunker_water_system','variant':variant,'triangles':triangles,'surfaces':surfaces,'bytes':path.stat().st_size,'sha256':spec['sha256'],'portable_images':True})
recordings=json.loads((ASSETS/'audio/sfx/recorded_doors.json').read_text())
for name,spec in recordings['clips'].items():
 path=ASSETS/'audio/sfx'/(name+'.wav');assert hashlib.sha256(path.read_bytes()).hexdigest()==spec['sha256']
 with wave.open(str(path)) as w:
  assert w.getnchannels()==1 and w.getsampwidth()==2 and w.getframerate()==44100
  samples=array.array('h',w.readframes(w.getnframes()));duration=len(samples)/44100
 assert .2<duration<.8 and max(abs(v) for v in samples)<32700
 results.append({'audio':name,'duration_s':duration,'peak_dbfs':20*math.log10(max(abs(v) for v in samples)/32768),'no_clipping':True})
art=json.loads((ASSETS/'furniture/retro_pc/art_sources.json').read_text())
for poster in art['posters']:assert hashlib.sha256((ASSETS/'furniture/retro_pc'/poster['file']).read_bytes()).hexdigest()==poster['sha256']
music=json.loads((ASSETS/'audio/music/bunker_dnb_theme.json').read_text());track=ASSETS/'audio/music'/music['file']
assert hashlib.sha256(track.read_bytes()).hexdigest()==music['sha256']
with wave.open(str(track)) as w:
 assert w.getnchannels()==2 and w.getframerate()==48000 and w.getsampwidth()==2
 assert abs(w.getnframes()/w.getframerate()-music['duration_s'])<.001
results.append({'music':music['file'],'duration_s':music['duration_s'],'original_source_hash_valid':True})
report=ROOT/'brave-and-cold/shots/bunker-rooms/asset_validation.json';report.write_text(json.dumps({'valid':True,'checks':results,'poster_hashes_valid':True},indent=2)+'\n')
print('BUNKER_ASSET_VALIDATION',json.dumps(results))
