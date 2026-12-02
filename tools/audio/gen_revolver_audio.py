"""Render original .357 gameplay reports and separate cylinder foley."""
from pathlib import Path
import wave
import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parents[2] / "brave-and-cold/assets/audio/weapons"


def duration(seconds):
    return np.arange(int(SR * seconds)) / SR


def noise(rng, t, low, high):
    raw = rng.standard_normal(len(t))
    spectral = np.fft.rfft(raw)
    hz = np.fft.rfftfreq(len(t), 1 / SR)
    shape = hz / (hz + low) / (1 + (hz / high) ** 4)
    return np.fft.irfft(spectral * shape, n=len(t))


def write(name, data, db=-2.0):
    peak = np.max(np.abs(data))
    scale = 32760 * 10 ** (db / 20) / peak
    data[:48] *= np.linspace(0, 1, 48)
    data[-400:] *= np.linspace(1, 0, 400)
    with wave.open(str(OUT / (name + ".wav")), "wb") as dest:
        dest.setparams((1, 2, SR, 0, "NONE", "not compressed"))
        dest.writeframes((data * scale).astype("<i2").tobytes())


for variant in range(3):
    rng = np.random.default_rng(810 + variant)
    t = duration(.34)
    crack = noise(rng, t, 360, 5600) * np.exp(-t / .014)
    pressure = (1 - t / .0014) * np.exp(-t / .0014)
    chest = np.sin(2 * np.pi * (91 * t + .9 * (1 - np.exp(-t / .006)))) * np.exp(-t / .053)
    body = noise(rng, t, 90, 1120) * np.exp(-t / .077)
    write("blast_revolver_357_%d" % variant, .69 * pressure + .65 * crack + .37 * chest + .28 * body)

for i, (name, hits) in enumerate({
    "cylinder_open": [(0, 1450, .48), (.067, 1100, 1)],
    "cylinder_extract": [(0, 2150, .9), (.018, 3210, .52), (.034, 2820, .38), (.051, 2230, .36)],
    "cylinder_seat": [(0, 2220, .44), (.021, 1420, 1)],
    "cylinder_close": [(0, 1010, 1), (.019, 1780, .45)]
}.items()):
    rng = np.random.default_rng(353 + i)
    t = duration(.16)
    data = np.zeros_like(t)
    for delay, frequency, gain in hits:
        shifted = np.maximum(0, t - delay)
        ring = (np.sin(2 * np.pi * frequency * shifted) +
                .25 * np.sin(2 * np.pi * 1.51 * frequency * shifted)) * np.exp(-shifted / .008)
        scrape = noise(rng, t, 550, 4500) * np.exp(-shifted / .007)
        data += gain * (ring + scrape * .6) * (t >= delay)
    write(name, data, -8.0)
