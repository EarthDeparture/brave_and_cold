"""W18/O2: outpost trim sheet (2048^2 albedo + normal). One atlas for every outpost building = one material,
one texture in VRAM. Rows tile in U (walls UV at world scale along their length); the bottom row is a decal sheet.
TLD look: broad painterly value shifts, rib crests lifted, grime/rust run-off from the tops, little fine noise.
Layout (px, y from top) -- keep in sync with gen_outpost_buildings.py ROWS / CELLS:
  0-512     olive corrugated (rib pitch 32 px; 128 px/m vertically -> 4 m)
  512-1024  galvanised corrugated (hangar, roofs)
  1024-1408 painted plywood siding (sheet joints every 156 px = 1.22 m; 3 m tall)
  1408-1536 cast concrete (1 m)
  1536-1664 canvas (arched shelters, 1 m, ribs along the arc)
  1664-2048 decals: door | double door | roll-up | window/vent | hangar door | sign plates
Run: python3 tools/outpost/gen_outpost_textures.py"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = Path(__file__).resolve().parents[2]
OUT = R / 'brave-and-cold/assets/outpost'; OUT.mkdir(parents=True, exist_ok=True)
W = H = 2048
rng = np.random.default_rng(1811)
alb = np.zeros((H, W, 3), np.float32); hgt = np.zeros((H, W), np.float32)
def smooth_noise(h, w, scale, seed):
    r = np.random.default_rng(seed); g = r.normal(0, 1, (max(2, h // scale + 2), max(2, w // scale + 2))).astype(np.float32)
    im = Image.fromarray(((g - g.min()) / (np.ptp(g) + 1e-6) * 255).astype(np.uint8)).resize((w + scale * 2, h + scale * 2), Image.BICUBIC)
    a = np.asarray(im, np.float32)[scale:scale + h, scale:scale + w] / 255.0
    return a - 0.5
def tile_u(a):   # make a strip seamless in U by cross-fading its ends
    n = 96; w = a.shape[1]; t = np.linspace(0, 1, n)[None, :] if a.ndim == 2 else np.linspace(0, 1, n)[None, :, None]
    b = a.copy(); b[:, :n] = a[:, :n] * t + a[:, w - n:] * (1 - t); return b[:, :w - n] if False else b
def runoff(h, w, seed, strength, rust=False):
    """Vertical grime streaks hanging from the top edge (TLD's weathered sheds)."""
    r = np.random.default_rng(seed); m = np.zeros((h, w), np.float32)
    for _ in range(int(w / 22)):
        x = r.integers(0, w); ww = r.integers(3, 18); L = r.uniform(0.15, 0.9) * h; a = r.uniform(0.3, 1.0)
        ys = np.arange(h); prof = np.clip(1 - ys / L, 0, 1) ** 1.6 * a
        xs = np.arange(x - ww, x + ww) % w; m[:, xs] = np.maximum(m[:, xs], prof[:, None] * np.cos(np.linspace(-1.4, 1.4, len(xs)))[None, :])
    m = np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), np.float32) / 255
    return m * strength
def corrugated(y0, y1, base, crest, seed, rust_amt):
    h = y1 - y0; x = np.arange(W)
    rib = 0.5 + 0.5 * np.cos(x / 32.0 * 2 * np.pi)   # 1 at crest
    prof = rib ** 0.8
    hgt[y0:y1] = prof[None, :] * 0.9
    col = np.array(base, np.float32)[None, None, :] / 255
    big = smooth_noise(h, W, 160, seed)[..., None] * 0.10 + smooth_noise(h, W, 40, seed + 1)[..., None] * 0.035
    shade = (0.82 + 0.26 * prof)[None, :, None]   # baked form: valleys darker, crests lifted
    a = col * shade * (1 + big)
    a += (np.array(crest, np.float32) / 255 - col) * (prof[None, :, None] > 0.93) * 0.35
    g = runoff(h, W, seed + 2, 0.22)[..., None]
    a = a * (1 - g) + a * 0.55 * g
    if rust_amt:
        rr = runoff(h, W, seed + 3, rust_amt)[..., None] * (smooth_noise(h, W, 64, seed + 4)[..., None] > 0.05)
        a = a * (1 - rr) + np.array([0.36, 0.20, 0.10])[None, None, :] * rr
    alb[y0:y1] = a
corrugated(0, 512, (98, 102, 80), (146, 150, 124), 11, 0.35)       # olive drab
corrugated(512, 1024, (138, 142, 140), (182, 186, 184), 21, 0.25)  # galvanised
# dents and bowed sheets: soft elliptical pushes in the height field, a touch darker where they face away
yy, xx = np.mgrid[0:1024, 0:W].astype(np.float32)
dent = np.zeros((1024, W), np.float32)
for _ in range(70):
    cx, cy = rng.uniform(0, W), rng.uniform(20, 1004); rx, ry = rng.uniform(18, 70), rng.uniform(25, 110); a = rng.uniform(0.3, 1.0)
    dx = np.minimum(np.abs(xx - cx), W - np.abs(xx - cx)) / rx; dy = (yy - cy) / ry
    dent += a * np.exp(-(dx * dx + dy * dy) * 2.0)
hgt[0:1024] -= dent * 0.55
alb[0:1024] *= (1 - 0.07 * np.clip(dent, 0, 1))[..., None]
# plywood siding: painted pale field green, sheet joints + battens, scuffed bottom
y0, y1 = 1024, 1408; h = y1 - y0
col = np.array([122, 128, 106], np.float32) / 255
a = col[None, None, :] * (1 + smooth_noise(h, W, 128, 31)[..., None] * 0.12 + smooth_noise(h, W, 24, 32)[..., None] * 0.04)
for xj in range(0, W, 156):
    a[:, max(0, xj - 3):xj + 3] *= 0.72; hgt[y0:y1, max(0, xj - 3):xj + 3] = -0.5
    a[:, xj + 3:xj + 6] *= 1.08
hgt[y0:y1] += smooth_noise(h, W, 6, 33) * 0.05
g = runoff(h, W, 34, 0.18)[..., None]; a = a * (1 - g) + a * 0.6 * g
bot = np.clip((np.arange(h)[:, None, None] - h * 0.82) / (h * 0.18), 0, 1); a *= 1 - 0.25 * bot   # splash grime
alb[y0:y1] = a
# concrete (1 m band: foundations, curbs, berm walls)
y0, y1 = 1408, 1536; h = y1 - y0
a = np.array([128, 126, 118], np.float32)[None, None, :] / 255 * (1 + smooth_noise(h, W, 90, 41)[..., None] * 0.14 + smooth_noise(h, W, 10, 42)[..., None] * 0.05)
for xj in range(0, W, 512): a[:, xj:xj + 3] *= 0.75; hgt[y0:y1, xj:xj + 3] = -0.6
a *= (1 - 0.22 * np.clip((np.arange(h)[:, None, None] - h * 0.6) / (h * 0.4), 0, 1))   # damp, dirty foot
hgt[y0:y1] += smooth_noise(h, W, 4, 43) * 0.08
alb[y0:y1] = a
# canvas (arched shelters): olive-tan duck, seams every 1.5 m, sagging folds
y0, y1 = 1536, 1664; h = y1 - y0
a = np.array([122, 118, 88], np.float32)[None, None, :] / 255 * (1 + smooth_noise(h, W, 70, 51)[..., None] * 0.10 + smooth_noise(h, W, 8, 52)[..., None] * 0.03)
fold = 0.5 + 0.5 * np.cos(np.arange(W) / 96.0 * 2 * np.pi); a *= (0.92 + 0.10 * fold)[None, :, None]; hgt[y0:y1] = fold[None, :] * 0.3
for xj in range(0, W, 192): a[:, xj:xj + 4] *= 0.78; hgt[y0:y1, xj:xj + 4] = 0.6
alb[y0:y1] = a
# decal row base: dark steel
y0 = 1664
alb[y0:] = np.array([70, 76, 70], np.float32) / 255
img = Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(img)
hd = Image.fromarray(((np.clip(hgt, -1, 1) + 1) * 127.5).astype(np.uint8)); dh = ImageDraw.Draw(hd)
def panel(x0, y0_, x1, y1_, fill, edge=(40, 44, 40), inset=True):
    d.rectangle((x0, y0_, x1, y1_), fill=fill); d.rectangle((x0, y0_, x1, y1_), outline=edge, width=5)
    dh.rectangle((x0, y0_, x1, y1_), fill=110 if inset else 150); dh.rectangle((x0, y0_, x1, y1_), outline=60, width=5)
# 1) personnel door 0-192: olive steel, kick plate, handle, small wired window
panel(8, y0 + 8, 184, 2040, (84, 92, 66)); d.rectangle((14, 1960, 178, 2034), fill=(64, 68, 60)); d.rectangle((40, 1700, 150, 1790), fill=(38, 46, 52))
d.line((40, 1745, 150, 1745), fill=(90, 96, 90), width=2); d.rectangle((150, 1860, 168, 1880), fill=(160, 150, 110)); dh.rectangle((150, 1860, 168, 1880), fill=200)
# 2) double door 192-576
for xa in (200, 388):
    panel(xa, y0 + 8, xa + 180, 2040, (84, 92, 66)); d.rectangle((xa + 30, 1700, xa + 150, 1780), fill=(38, 46, 52))
d.rectangle((374, 1870, 402, 1890), fill=(160, 150, 110))
# 3) roll-up door 576-960: horizontal slats
d.rectangle((576, y0, 960, 2048), fill=(150, 150, 140))
for yy in range(y0 + 8, 2048, 24):
    d.line((580, yy, 956, yy), fill=(98, 100, 94), width=3); dh.line((580, yy, 956, yy), fill=70, width=3)
d.rectangle((576, y0, 960, y0 + 10), fill=(60, 62, 58)); d.rectangle((740, 2010, 796, 2026), fill=(70, 70, 66))
# 4) window 960-1152 (top), louvre vent (bottom)
d.rectangle((960, y0, 1152, 1856), fill=(196, 196, 182)); d.rectangle((976, y0 + 16, 1136, 1840), fill=(46, 58, 66))
d.line((1056, y0 + 16, 1056, 1840), fill=(196, 196, 182), width=8); dh.rectangle((976, y0 + 16, 1136, 1840), fill=100)
d.rectangle((960, 1856, 1152, 2048), fill=(110, 114, 104))
for yy in range(1868, 2040, 16):
    d.line((968, yy, 1144, yy), fill=(50, 52, 48), width=6); dh.line((968, yy, 1144, yy), fill=40, width=6)
# 5) hangar door 1152-1536: tall ribbed panel, faded yellow/black stripe at the foot
d.rectangle((1152, y0, 1536, 2048), fill=(126, 130, 128))
for xx in range(1152, 1536, 32):
    d.line((xx, y0, xx, 2048), fill=(96, 100, 98), width=6); dh.line((xx, y0, xx, 2048), fill=170, width=10)
for i, xx in enumerate(range(1152, 1536, 48)):
    d.polygon([(xx, 2048), (xx + 24, 2048), (xx + 48, 2000), (xx + 24, 2000)], fill=(150, 126, 52) if i % 2 == 0 else (40, 40, 36))
# 6) sign plates 1536-2048, four 96 px rows: stencil text, faded
fnt = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf', 54)
for i, (txt, bg, fg) in enumerate([('OPERATIONS', (190, 186, 160), (44, 52, 40)), ('MOTOR POOL', (190, 186, 160), (44, 52, 40)),
                                   ('MEDICAL', (200, 198, 186), (140, 30, 24)), ('BARRACKS', (190, 186, 160), (44, 52, 40))]):
    yy = y0 + i * 96; d.rectangle((1540, yy + 6, 2044, yy + 90), fill=bg); d.rectangle((1540, yy + 6, 2044, yy + 90), outline=(70, 70, 60), width=4)
    x_text = 1792
    if txt == 'MEDICAL':
        d.rectangle((1570, yy + 22, 1622, yy + 74), fill=(255, 255, 255)); d.rectangle((1590, yy + 28, 1602, yy + 68), fill=fg); d.rectangle((1576, yy + 42, 1616, yy + 54), fill=fg); x_text = 1820
    d.text((x_text, yy + 48), txt, font=fnt, fill=fg, anchor='mm')
# fade/weather the decal row a touch (painterly, not crisp)
dec = img.crop((0, y0, W, H)).filter(ImageFilter.GaussianBlur(0.8))
na = np.asarray(dec, np.float32) / 255 * (1 + smooth_noise(H - y0, W, 60, 61)[..., None] * 0.12)
img.paste(Image.fromarray((np.clip(na, 0, 1) * 255).astype(np.uint8)), (0, y0))
img.save(OUT / 'outpost_trim_alb.png')
# normal map from height (OpenGL convention, +Y up: Godot default)
hh = np.asarray(hd.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
dx = (np.roll(hh, -1, 1) - np.roll(hh, 1, 1)) * 3.0; dy = (np.roll(hh, -1, 0) - np.roll(hh, 1, 0)) * 3.0
n = np.dstack([-dx, dy, np.ones_like(hh)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(OUT / 'outpost_trim_nrm.png')
Image.fromarray((np.clip(alb[::4, ::4], 0, 1) * 255).astype(np.uint8)).save(R / 'Claude outputs/w18_o2_trim_preview.png')
print('ok', OUT)
