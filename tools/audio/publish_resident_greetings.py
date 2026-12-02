"""Trim/level original local speech; preserve raw WAVs and exact provenance."""
import hashlib
import json
import wave
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / 'tools/audio/generated/resident_greetings'
OUT = ROOT / 'brave-and-cold/assets/audio/resident_greetings'

def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    sources = json.loads((RAW / 'speech_manifest.json').read_text(encoding='utf-8-sig'))
    script = json.loads((ROOT / 'brave-and-cold/data/resident_greetings.json').read_text())
    expected = {line['id']: line['text'] for resident in script.values() for pool in resident['lines'].values() for line in pool}
    assert sources.keys() == expected.keys(), 'Missing or stale generated lines'
    clips = {}
    for ident, source in sources.items():
        assert source['text'] == expected[ident], ('Stale speech text', ident)
        path = RAW / (ident + '.wav')
        with wave.open(str(path)) as wav:
            assert wav.getnchannels() == 1 and wav.getsampwidth() == 2
            rate = wav.getframerate()
            values = np.frombuffer(wav.readframes(wav.getnframes()), dtype='<i2').astype(float) / 32768
        active = np.flatnonzero(np.abs(values) > .006)
        assert active.size, ident
        values = values[max(0, active[0] - int(rate * .06)):min(len(values), active[-1] + int(rate * .12))]
        values *= min(4, .72 / max(np.max(np.abs(values)), .001))
        fade = min(int(rate * .008), len(values) // 2)
        values[:fade] *= np.linspace(0, 1, fade)
        values[-fade:] *= np.linspace(1, 0, fade)
        target = OUT / path.name
        pcm = np.rint(values * 32767).astype('<i2')
        seconds = len(pcm) / rate
        assert .5 < seconds < 6 and np.max(np.abs(values)) < .99
        assert np.sqrt(np.mean(values ** 2)) > .015
        with wave.open(str(target), 'wb') as wav:
            wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(rate); wav.writeframes(pcm.tobytes())
        clips[ident] = dict(source, raw_sha256=sha(path), sha256=sha(target), seconds=seconds, sample_rate=rate)
    manifest = {'status': 'Development synthesized voices; directed performances remain future work.',
                'source': 'Original project writing: data/resident_greetings.json',
                'processing': 'Mono PCM16, silence trim with 60/120 ms handles, bounded peak normalization, 8 ms edge fades. No radio filter or pitch shifting.',
                'clips': clips}
    (OUT / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
    print(f'Published and validated {len(clips)} greeting clips')

if __name__ == '__main__': main()
