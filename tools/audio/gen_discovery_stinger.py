"""
W25 S11: the "new place" stinger (Troy: something like a Skyrim skill-up). Original synthesis, no samples:
a deep low drum boom, then a slow-swelling horn-and-strings chord in D (open fifths, a modal minor third ->
major lift), a soft bell shimmer on top, all in a long cold hall. ~4.2 s, peaks at -3 dBFS, stereo 44.1 kHz.
Run: python3 tools/audio/gen_discovery_stinger.py <out.wav>
"""
import sys, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
SR = 44100
DUR = 4.6
t = np.arange(int(SR * DUR)) / SR
rng = np.random.default_rng(1993)

def env(a, d, s_t=0.0):
    e = np.clip((t - s_t) / a, 0, 1) ** 1.5
    return e * np.exp(-np.clip(t - s_t - a, 0, None) / d) * (t >= s_t)

def lp(x, f, o=2):
    return sosfilt(butter(o, f / (SR / 2), "low", output="sos"), x)

def hp(x, f, o=2):
    return sosfilt(butter(o, f / (SR / 2), "high", output="sos"), x)

# 1. the drum: a pitched-down sine boom + a felt-mallet thump
f_drum = 46 + 38 * np.exp(-t / 0.09)
drum = np.sin(2 * np.pi * np.cumsum(f_drum) / SR) * np.exp(-t / 0.9)
thump = lp(rng.standard_normal(len(t)), 220) * np.exp(-t / 0.05) * 1.4
drum = drum * 0.9 + thump

# 2. the chord: brass-ish (bright, swelling filter) + string pad (detuned saws, soft) in D; the F (minor third) of the
#    first half lifts to F# (major) as it blooms - the "you got better" turn
def saw(f, det=0.0):
    ph = 2 * np.pi * np.cumsum(np.full(len(t), f * (1 + det))) / SR
    out = np.zeros(len(t))
    for k in range(1, 14):
        out += np.sin(k * ph) / k * (0.85 ** k)
    return out
lift = np.clip((t - 1.0) / 0.5, 0, 1)
notes = [(73.42, 0.55), (110.0, 0.45), (146.83, 0.40), (220.0, 0.30), (293.66, 0.22)]   # D2 A2 D3 A3 D4
pad = np.zeros(len(t))
for f, a in notes:
    for det in (-0.004, 0.0, 0.004):
        pad += a * saw(f, det)
third = (1 - lift) * saw(174.61) + lift * saw(185.0)    # F3 -> F#3
pad += 0.32 * third
pad_env = env(0.55, 1.9, 0.12)
# the swell opens up: a dark and a bright filtering of the same chord, crossfaded (a block filter clicked)
open_k = np.clip((t - 0.12) / 0.9, 0, 1) * np.exp(-np.clip(t - 1.3, 0, None) / 1.6)
out_pad = (lp(pad, 480, 2) * (1 - open_k) + lp(pad, 2600, 2) * open_k) * pad_env

# 3. bell shimmer: inharmonic partials, a little after the swell peaks
bell = np.zeros(len(t))
for f, a, d in [(1174.7, 0.25, 0.9), (1760.0, 0.16, 0.7), (2349.3, 0.09, 0.5), (2793.8, 0.05, 0.35)]:
    bell += a * np.sin(2 * np.pi * f * t) * env(0.02, d, 0.55) * (1 + 0.15 * np.sin(2 * np.pi * 5.5 * t))

dry = 0.85 * drum + 0.42 * out_pad / np.max(np.abs(out_pad)) + 0.22 * bell

# 4. a cold hall: stereo decorrelated exponential noise tails (2.8 s), dark
def ir(seed):
    r = np.random.default_rng(seed)
    n = int(SR * 2.8); tt = np.arange(n) / SR
    x = r.standard_normal(n) * np.exp(-tt / 0.75)
    x = lp(x, 4200, 2); x[: int(0.012 * SR)] *= np.linspace(0, 1, int(0.012 * SR))
    return x / np.sqrt(np.sum(x ** 2))
L = dry + 0.55 * fftconvolve(dry, ir(7))[: len(t)]
R = dry + 0.55 * fftconvolve(dry, ir(8))[: len(t)]
st = np.stack([hp(L, 30), hp(R, 30)], axis=1)
fade = np.clip((DUR - t) / 0.6, 0, 1)[:, None]
st *= fade
st *= 10 ** (-3 / 20) / np.max(np.abs(st))
wavfile.write(sys.argv[1] if len(sys.argv) > 1 else "discovery_stinger.wav", SR, (st * 32767).astype(np.int16))
print("STINGER", st.shape, "peak", np.max(np.abs(st)))
