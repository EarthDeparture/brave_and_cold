"""W18/O5: soldier + medic wardrobes for the infected v3 bodies, as texture variants of the 4 existing UV layouts
(no new meshes: the outfit is a material swap at spawn). The two dominant cloth hue clusters of each base texture
are recoloured keeping their luminance (stripes, folds, grime, blood survive):
  soldier: olive-drab jacket with a soft disruptive (camo) pattern, darker olive trousers
  medic:   grey-white smock, olive trousers
Skin (low saturation) and blood (red, small) are left alone.  Run: python3 tools/outpost/gen_infected_uniforms.py"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
R = Path(__file__).resolve().parents[2]; D = R / 'brave-and-cold/assets/infected/v3'
def rgb2hsv(a):
    mx = a.max(-1); mn = a.min(-1); d = mx - mn + 1e-6
    h = np.where(mx == a[..., 0], (a[..., 1] - a[..., 2]) / d % 6, np.where(mx == a[..., 1], (a[..., 2] - a[..., 0]) / d + 2, (a[..., 0] - a[..., 1]) / d + 4)) * 60
    return h % 360, (mx - mn) / (mx + 1e-6), mx
rng = np.random.default_rng(5)
def blobs(n, scale, seed):
    r = np.random.default_rng(seed); g = r.normal(0, 1, (n // scale + 2, n // scale + 2)).astype(np.float32)
    im = Image.fromarray(((g - g.min()) / np.ptp(g) * 255).astype(np.uint8)).resize((n + 2 * scale, n + 2 * scale), Image.BICUBIC)
    return np.asarray(im, np.float32)[scale:scale + n, scale:scale + n] / 255
for i in range(4):
    src = np.asarray(Image.open(D / f'infected_v3_{i}_wolf_diffuse.png').convert('RGBA'), np.float32) / 255
    a = src[..., :3]; alpha = src[..., 3]
    h, s, v = rgb2hsv(a)
    cloth = (s > 0.18) & (v > 0.12) & (alpha > 0.5)
    blood = (((h < 15) | (h > 345)) & (s > 0.55))
    cloth &= ~blood
    hist, edges = np.histogram(h[cloth], bins=36, range=(0, 360))
    order = np.argsort(hist)[::-1]
    c1 = edges[order[0]] + 5
    c2 = next((edges[k] + 5 for k in order[1:] if min(abs(edges[k] + 5 - c1), 360 - abs(edges[k] + 5 - c1)) > 40 and hist[k] > hist[order[0]] * 0.15), None)
    def near(c): return cloth & (np.minimum(np.abs(h - c), 360 - np.abs(h - c)) < 28) if c is not None else np.zeros_like(cloth)
    m1 = near(c1).astype(np.float32); m2 = near(c2).astype(np.float32)
    # soften the masks at cluster edges
    m1 = np.asarray(Image.fromarray((m1 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    m2 = np.asarray(Image.fromarray((m2 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    lum = (0.3 * a[..., 0] + 0.59 * a[..., 1] + 0.11 * a[..., 2])[..., None]
    rel = lum / (np.median(lum[m1 > 0.5]) + 1e-4) if (m1 > 0.5).any() else lum * 2
    n = a.shape[0]
    camo = blobs(n, 40, 11 + i); camo2 = blobs(n, 18, 21 + i)
    pal = np.array([[0.36, 0.37, 0.27], [0.26, 0.27, 0.19], [0.44, 0.41, 0.30], [0.19, 0.20, 0.15]])   # faded olive / brown / khaki
    idx = np.clip((camo * 2.2 + camo2 * 0.9 - 0.9).astype(int), 0, 3)
    jacket = pal[idx] * np.clip(rel, 0.45, 1.15)
    trousers2 = np.array([0.27, 0.29, 0.21])[None, None, :] * np.clip(lum / (np.median(lum[m2 > 0.5]) + 1e-4) if (m2 > 0.5).any() else rel, 0.4, 1.6)
    for name, top in (('soldier', jacket), ('medic', np.array([0.52, 0.52, 0.49])[None, None, :] * np.clip(rel, 0.5, 1.12) * (0.85 + 0.3 * blobs(a.shape[0], 30, 77))[..., None])):
        out = a * (1 - m1[..., None]) + top * m1[..., None]
        out = out * (1 - m2[..., None]) + trousers2 * m2[..., None]
        img = np.dstack([np.clip(out, 0, 1), alpha])
        Image.fromarray((img * 255).astype(np.uint8), 'RGBA').save(D / f'infected_v3_{i}_{name}.png')
    print(i, 'clusters', round(c1), c2 and round(c2), 'cloth px', int(m1.sum()), int(m2.sum()))
