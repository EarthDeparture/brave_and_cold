"""W19f: CC0 (ambientCG) source maps -> painterly, tileable 512/1024 game textures in brave-and-cold/assets/cc0/.
TLD is hand-painted, not photo-real: photo micro-noise is median-filtered away and fine detail is compressed
(large wear / stains / chips kept). Sources: tools/textures_src/cc0/<AssetId>/ (1K-JPG, not committed).
Run: python3 tools/textures_src/make_cc0_textures.py"""
import numpy as np
from pathlib import Path
from PIL import Image
from scipy import ndimage as nd

R = Path(__file__).resolve().parents[2]
SRC = R / 'tools/textures_src/cc0'; OUT = R / 'brave-and-cold/assets/cc0'; OUT.mkdir(parents=True, exist_ok=True)

def load(aid, kind):
    f = next((SRC / aid).glob(f'*_{kind}.jpg'))
    return np.asarray(Image.open(f).convert('RGB'), dtype=np.float32) / 255.0

def rs(a, n):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((n, n), Image.LANCZOS), dtype=np.float32) / 255.0

def paint(a, n, med=5, keep=0.65, big=10):
    """Painterly: median (kills photo grain), then fine detail squeezed toward a broad blur (keeps big wear)."""
    a = rs(a, n)
    m = np.stack([nd.median_filter(a[..., c], size=med, mode='wrap') for c in range(3)], -1)
    b = np.stack([nd.gaussian_filter(m[..., c], big, mode='wrap') for c in range(3)], -1)
    return b + (m - b) * keep

def nrm(aid, n, soft=1.2, strength=0.7):
    a = rs(load(aid, 'NormalGL'), n) * 2 - 1
    a = np.stack([nd.gaussian_filter(a[..., c], soft, mode='wrap') for c in range(3)], -1)
    a[..., :2] *= strength
    a /= np.linalg.norm(a, axis=-1, keepdims=True) + 1e-6
    return a * 0.5 + 0.5

def lum(a): return a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11

def save(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / name, optimize=True)
    print('wrote', name, a.shape)

# plaster: neutral (tinted per slot in Godot), stains and patching kept
p = paint(load('PaintedPlaster017', 'Color'), 512)
q = lum(paint(load('PaintedPlaster006', 'Color'), 512, keep=0.5, big=16))   # patched / stained plaster: its broad blotches only
qb = nd.gaussian_filter(q, 6, mode='wrap'); qb = (qb - qb.mean()) / (qb.std() + 1e-6)
l = lum(p); l = 0.80 + (l - l.mean()) * 1.1 + 0.010 * qb   # ceilings showed the blotches as camo: subtle
save(np.repeat(l[..., None], 3, -1), 'plaster_alb.png'); save(nrm('PaintedPlaster017', 512, 1.0, 0.55), 'plaster_nrm.png')

# worn painted metal (lockers, bunks, doors, cabinets): green paint -> neutral paint value, rust patches keep colour
s = paint(load('PaintedMetal006', 'Color'), 512, keep=0.75)
rm = np.clip(((s[..., 0] - s[..., 1]) - 0.02) * 6.0, 0, 1)
dt = nd.distance_transform_edt(np.pad(rm > 0.5, 64, mode='wrap'))[64:-64, 64:-64]
core = nd.gaussian_filter(np.clip((dt - 7.0) / 3.0, 0, 1), 1.5, mode='wrap')   # round hearts of the rust patches only (was ~30 % cover)
edge = np.clip(rm - core, 0, 1)                            # the ring around them reads as chipped paint / grey primer
rust = nd.gaussian_filter(core, 1.0, mode='wrap')[..., None]
chip = nd.gaussian_filter(edge, 0.8, mode='wrap')[..., None]
pv = lum(s); pv = 0.86 + (pv - np.median(pv)) * 0.9
paint_c = np.repeat(pv[..., None], 3, -1)
rust_c = s * np.array([1.25, 1.05, 0.95]) * 1.2   # Godot tints the whole map; rust is pre-warmed to survive an olive tint
pc = paint_c * (1 - chip * 0.2) + chip * 0.2 * 1.05   # chips read as white camo blotches at 0.35
save(pc * (1 - rust * 0.85) + rust_c * rust * 0.85, 'paint_worn_alb.png'); save(nrm('PaintedMetal006', 512, 1.0, 0.6), 'paint_worn_nrm.png')

# floor planks: weathered (varnish dulled, desaturated, darker)
w = paint(load('WoodFloor043', 'Color'), 1024, med=5, keep=0.7, big=14)
g = lum(w)[..., None]; w = (w * 0.55 + g * 0.45) * 0.78
save(w, 'planks_alb.png'); save(nrm('WoodFloor043', 1024, 1.0, 0.8), 'planks_nrm.png')

# lino: 30 cm vinyl composition tiles, 4 x 4 per 1.2 m tile of texture, oatmeal + a darker accent tile,
# concrete mottle as the chip pattern, scuffs, slightly raised grout lines in the normal map
N = 1024; T = N // 8   # 8 x 8 tiles per 2.4 m: a 1.2 m repeat with dark accents read as a chessboard
mot = rs(load('Concrete048', 'Color'), N); mot = lum(mot); mot = (mot - mot.mean()) / (mot.std() + 1e-6)
rng = np.random.default_rng(1912)
base = np.zeros((N, N, 3), np.float32)
oat = np.array([0.74, 0.70, 0.60]); dark = np.array([0.42, 0.40, 0.34])
for ty in range(8):
    for tx in range(8):
        c = oat * rng.uniform(0.92, 1.04) * np.array([1.0, rng.uniform(0.98, 1.01), rng.uniform(0.96, 1.02)])   # dye lots, no pattern
        base[ty * T:(ty + 1) * T, tx * T:(tx + 1) * T] = c
fine = nd.gaussian_filter(mot, 1.2, mode='wrap'); broad = nd.gaussian_filter(mot, 40, mode='wrap')
alb = base * (1 + 0.07 * fine[..., None] + 0.10 * broad[..., None])
yy, xx = np.mgrid[0:N, 0:N]
seam = ((xx % T) < 2) | ((yy % T) < 2)
alb[seam] *= 0.72
scuff = np.clip(nd.gaussian_filter(rng.normal(size=(N, N)), 18, mode='wrap') * 9 - 0.6, 0, 1)
alb *= (1 - 0.18 * scuff[..., None])
save(alb, 'lino_alb.png')
h = seam.astype(np.float32) * -1.0; h = nd.gaussian_filter(h, 1.0, mode='wrap') + 0.02 * fine
gy, gx = np.gradient(h); n3 = np.stack([-gx * 3, -gy * 3, np.ones_like(h)], -1); n3 /= np.linalg.norm(n3, axis=-1, keepdims=True)
save(n3 * 0.5 + 0.5, 'lino_nrm.png')

(OUT / 'LICENSE_CC0.md').write_text("""# CC0 sources (ambientCG, https://ambientcg.com, CC0 1.0 Universal)
Processed (painterly filter, recolour, resize) by tools/textures_src/make_cc0_textures.py.
- plaster_* <- PaintedPlaster017
- paint_worn_* <- PaintedMetal006
- planks_* <- WoodFloor043
- lino_* <- procedural tiles, chip mottle from Concrete048
""")
