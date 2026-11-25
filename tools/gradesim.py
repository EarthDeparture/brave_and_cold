"""Offline twin of world/color_grade.gd grade(): tune against pre-grade (nograde) captures and the TLD refs."""
import sys, colorsys, json
import numpy as np
from PIL import Image

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

P = dict(SAT=0.80, LIFT=0.025, SHADOW_TINT=(0.008, -0.002, 0.026), HIGHLIGHT_TINT=(0.040, 0.020, -0.030),
         WARM=(1.035, 1.0, 0.955), CONTRAST=0.18, SHOULDER=0.70, COOL_SHADE=(0.012, -0.004, 0.030),
         SNOW_CYAN=(0.0, 0.0, 0.0), WARM_ONLY_WARM=0.0)

def grade(c, p):
    c = np.asarray(c, float)
    l = c @ np.array([0.2126, 0.7152, 0.0722])
    mx = c.max(-1); mn = c.min(-1)
    sat0 = (mx - mn) / np.maximum(mx, 1e-3)
    g = l[..., None] + (c - l[..., None]) * (p['SAT'] * (1 - 0.22 * ss(0.35, 0.7, sat0)))[..., None]
    ws = ss(0.0, 0.12, l) * (1 - ss(0.12, 0.5, l)); wh = ss(0.5, 1.0, l)
    g = g + np.array(p['SHADOW_TINT']) * ws[..., None] + np.array(p['HIGHLIGHT_TINT']) * wh[..., None]
    chroma = mx - mn
    warmk = ss(0.25, 0.8, l) * ss(0.03, 0.14, chroma)
    if p['WARM_ONLY_WARM']:
        warmk = warmk * ss(-0.01, 0.04, c[..., 0] - c[..., 2])     # only already-warm pixels (wood, fire, skin)
    g = g + (g * np.array(p['WARM']) - g) * warmk[..., None]
    cool = np.clip((c[..., 2] - c[..., 0]) * 4, 0, 1)
    wm = ss(0.35, 0.55, l) * (1 - ss(0.72, 0.88, l))
    csat = chroma / np.maximum(mx, 1e-3)
    g = g + np.array(p['COOL_SHADE']) * (wm * cool * (1 - ss(0.25, 0.45, csat)))[..., None]
    # snow: near-neutral mid-to-bright pixels lean cyan (TLD refs 03/04/06: h188-211)
    neutral = 1 - ss(0.04, 0.16, csat)
    g = g + np.array(p['SNOW_CYAN']) * (ss(0.35, 0.65, l) * neutral)[..., None]
    g = g + (g * g * (3 - 2 * g) - g) * p['CONTRAST']
    g = g * (1 - p['LIFT']) + np.array([0.90, 0.95, 1.0]) * p['LIFT']
    k1 = g > 0.90; k2 = (g > p['SHOULDER']) & ~k1
    g = np.where(k1, 0.84 + (g - 0.90) * 0.90, np.where(k2, p['SHOULDER'] + (g - p['SHOULDER']) * 0.70, g))
    return np.clip(g, 0, 1)

def stats(a, y0=.55, y1=.97):
    h = a.shape[0]; g = a[int(h * y0):int(h * y1)].reshape(-1, 3)
    mx = g.max(1); mn = g.min(1); s = (mx - mn) / np.maximum(mx, 1e-3)
    g = g[(mx > 0.45) & (s < 0.5)]; v = g.max(1); out = []
    for lo, hi, n in [(0.45, 0.75, 'shade'), (0.75, 0.88, 'mid'), (0.88, 1.01, 'lit')]:
        m = (v >= lo) & (v < hi)
        if m.sum() < 50: out.append(f'{n}:-'); continue
        c = g[m].mean(0); hh, sv, vv = colorsys.rgb_to_hsv(*c)
        out.append(f'{n}:{int(m.mean()*100)}% h{hh*360:.0f} s{sv:.2f} v{vv:.2f}')
    return ' | '.join(out)

if __name__ == '__main__':
    p = dict(P); p.update(json.loads(sys.argv[1]))
    for f in sys.argv[2:]:
        a = np.asarray(Image.open(f).convert('RGB')).astype(float) / 255
        print(f.split('/')[-1][:24].ljust(24), 'now', stats(grade(a, P)))
        print(''.ljust(24), 'new', stats(grade(a, p)))
