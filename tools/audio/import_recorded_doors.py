"""Edit recorded Sonniss steel-door mechanisms; no oscillator or synthetic hinge tone."""
from pathlib import Path
import sys,zipfile,hashlib,json
import numpy as np
from scipy.signal import butter,sosfilt
sys.path.insert(0,str(Path(__file__).parent))
import sonniss_import as source
ROOT=Path(__file__).resolve().parents[2];OUT=ROOT/'brave-and-cold/assets/audio/sfx';RATE=44100
def recording(part,key):
 path=next((Path.home()/'Downloads').glob(f'*GDC2026*{part}of5*.zip'))
 with zipfile.ZipFile(path) as z:
  member=next(n for n in z.namelist() if key in n and n.endswith('.wav'))
  tag,ch,rate,bw,raw=source.read_slice(z,member,0,10)
  v=np.asarray(source.resample(source.decode(tag,ch,bw,raw),rate,RATE),dtype=np.float64)
  return v,{'bundle':path.name,'member':member,'source_pcm_sha256':hashlib.sha256(raw).hexdigest(),'license':'Sonniss GDC 2026 Game Audio Bundle; existing project library, License - GDC Game Audio.pdf in bundle'}
door,door_origin=recording(3,'StairWellDoor01');latch,latch_origin=recording(2,'Click Deep Mechanism Latch')
def cut(v,start,end):return v[round(start*RATE):round(end*RATE)].copy()
def join(a,b,seconds=.025):
 n=min(round(seconds*RATE),len(a),len(b));t=np.linspace(0,1,n);return np.concatenate([a[:-n],a[-n:]*(1-t)+b[:n]*t,b[n:]])
specs={
 'door_open':(join(cut(door,.105,.45),cut(door,.78,1.11)),door_origin,[[.105,.45],[.78,1.11]]),
 'door_swing':(cut(door,4.13,4.66),door_origin,[[4.13,4.66]]),
 'door_shut':(cut(door,5.12,5.70),door_origin,[[5.12,5.70]]),
 'gate_hinge':(join(cut(door,.105,.45),cut(door,.78,1.11)),door_origin,[[.105,.45],[.78,1.11]]),
 'gate_latch':(cut(latch,.025,.32),latch_origin,[[.025,.32]]),
 'gate_stop':(cut(door,5.12,5.59),door_origin,[[5.12,5.59]])}
clips={}
for name,(v,origin,slices) in specs.items():
 v-=v.mean();v=sosfilt(butter(2,[65,10500],btype='bandpass',fs=RATE,output='sos'),v)
 v[:132]*=np.linspace(0,1,132);v[-1323:]*=np.linspace(1,0,1323)
 peak=np.max(np.abs(v));v*=10**(-6/20)/max(peak,1e-8)
 path=OUT/(name+'.wav');source.write16(str(path),v.tolist())
 clips[name]={'source':origin,'source_slices_s':slices,'duration_s':len(v)/RATE,'peak_dbfs':float(20*np.log10(np.max(abs(v)))),'rms_dbfs':float(20*np.log10(np.sqrt(np.mean(v*v)))),'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'processing':'Mono, 44.1kHz PCM16, DC removal, restrained 65Hz-10.5kHz filtering, short edge fades, -6dBFS peak; original pitch retained'}
(OUT/'recorded_doors.json').write_text(json.dumps({'generator':'tools/audio/import_recorded_doors.py','clips':clips},indent=2)+'\n')
(OUT/'route_foley.json').write_text(json.dumps({'source':'Edited recorded Sonniss GDC 2026 mechanical door/latch sources; replaces the former oscillator-based gate foley','generator':'tools/audio/import_recorded_doors.py','clips':{k:clips[k] for k in ['gate_hinge','gate_latch','gate_stop']}},indent=2)+'\n')
print('RECORDED_DOORS',[(n,round(s['duration_s'],3)) for n,s in clips.items()])
