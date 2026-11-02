"""F2: scaly spruce bark (the conifer half of winter_bark.png). The old half was a flat dark grey with faint
vertical lines - in game every trunk read as a black octagon. TLD spruce: grey-brown scaly plates, darker crevices,
the odd reddish flake where a scale has come off; light enough to read in shade. Keeps the birch half.

Run: python gen_spruce_bark_v2.py <out_dir>   (writes winter_bark.png + winter_bark_normal.png there)
"""
import sys
from pathlib import Path
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from PIL import Image

R = Path(__file__).resolve().parents[2]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else R / "tools/blender/generated/forest_quality"
OUT.mkdir(parents=True, exist_ok=True)
SRC = R / "brave-and-cold/assets/environment_detail/forest_quality"
rng = np.random.default_rng(91807)
h, w = 1024, 512
# plate centres on a jittered grid. The trunk UVs stretch U ~5x more than V (U wraps the circumference over 236 px,
# V repeats every ~1.2 m over 1024 px), so cells must be thin and tall in texture space (~8 x 34 px) to land as
# 3-5 cm roughly round scales on the bark; tiled 3x3 for a seamless wrap
gx, gy = 60, 30
pts = []
for j in range(gy):
    for i in range(gx):
        pts.append(((i + rng.uniform(0.15, 0.85)) * w / gx, (j + rng.uniform(0.15, 0.85)) * h / gy))
pts = np.array(pts)
tiled = np.concatenate([pts + np.array([dx * w, dy * h]) for dx in (-1, 0, 1) for dy in (-1, 0, 1)])
SY = 0.25  # squash y so cells are taller than wide
tree = cKDTree(tiled * np.array([1.0, SY]))
y, x = np.mgrid[:h, :w]
q = np.stack([x.ravel() + 0.5, (y.ravel() + 0.5)], axis=1)
# warp the lookup so plate edges are ragged
warp = gaussian_filter(rng.normal(size=(h, w)), (8, 2), mode="wrap") * 9
q[:, 0] += warp.ravel()
d, idx = tree.query(q * np.array([1.0, SY]), k=2)
edge = (d[:, 1] - d[:, 0]).reshape(h, w)          # distance to the plate border
cell = (idx[:, 0] % len(pts)).reshape(h, w)
plate_tone = rng.uniform(0.82, 1.12, len(pts))[cell]
flaked = (rng.random(len(pts)) < 0.06)[cell]
height = np.clip(edge / 2.5, 0.0, 1.0) ** 0.6       # 0 in the crevice -> 1 plate face
height += gaussian_filter(rng.normal(size=(h, w)), (3, 1.5), mode="wrap") * 0.08
height = np.clip(height, 0, 1)
base = np.array([112, 100, 86], float)              # grey-brown plate face (sRGB)
crevice = np.array([42, 37, 33], float)
flake = np.array([118, 90, 72], float)              # reddish inner bark where a scale fell off
face = np.where(flaked[:, :, None], flake, base) * plate_tone[:, :, None]
fine = 1.0 + gaussian_filter(rng.normal(size=(h, w)), (1.2, 0.6), mode="wrap")[:, :, None] * 0.10
# shingled scales: each one lifts at its lower lip (lit) and tucks under the one above (shaded), so the bark reads
# as overlapping flakes, not cobblestones
cy = tiled[idx[:, 0], 1].reshape(h, w)
lip = np.clip(((y + 0.5) - cy) / 17.0, -1.0, 1.0)
face = face * (1.0 + 0.16 * lip)[:, :, None]
# crevices broken up: some plate borders are hairlines, some deep
crev_k = 0.45 + 0.55 * np.clip(gaussian_filter(rng.normal(size=(h, w)), (14, 4), mode="wrap") * 3.0 + 0.5, 0, 1)
hh = 1.0 - (1.0 - height) * crev_k
col = crevice + (face * fine - crevice) * (hh[:, :, None] ** 0.8)
col = np.clip(col, 0, 255).astype("uint8")
atlas = Image.open(SRC / "winter_bark.png").convert("RGB").resize((1024, 1024))
atlas.paste(Image.fromarray(col), (0, 0))
atlas.save(OUT / "winter_bark.png")
dy, dx = np.gradient(gaussian_filter(height, 0.8, mode="wrap"))
n = np.dstack([-dx * 4.0, -dy * 4.0, np.ones((h, w))])
n /= np.linalg.norm(n, axis=2)[:, :, None]
nm = Image.open(SRC / "winter_bark_normal.png").convert("RGB").resize((1024, 1024))
nm.paste(Image.fromarray(((n * 0.5 + 0.5) * 255).astype("uint8")), (0, 0))
nm.save(OUT / "winter_bark_normal.png")
print("SPRUCE_BARK_V2", OUT, col.reshape(-1, 3).mean(axis=0))
