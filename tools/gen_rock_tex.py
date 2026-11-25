"""W25 S3c: tileable painted-rock texture for the understory rocks (TLD rock = broken planar facets with dark crack
lines, faint strata, chipped light edges - not noise blotches). Tileable Voronoi (wrapped) fracture cells, each cell a
tilted plane (height) with its own value; cracks along cell borders; fine grit. Outputs rock_facets_alb.png (grey,
centred ~0.5 so the shader multiplies it into the navy ramp) and rock_facets_nrm.png (OpenGL tangent normal)."""
import numpy as np, sys
from PIL import Image
N = 1024
rng = np.random.default_rng(2511)
def cells(n_pts, seed):
    r = np.random.default_rng(seed)
    pts = r.random((n_pts, 2)) * N
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    d1 = np.full((N, N), 1e9, np.float32); d2 = np.full((N, N), 1e9, np.float32); idx = np.zeros((N, N), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px); dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - py); dy = np.minimum(dy, N - dy)
        # stretch: fractures run longer along one axis (strata-ish bedding)
        d = np.sqrt((dx * 0.75) ** 2 + (dy * 1.25) ** 2)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d))
        idx = np.where(closer, i, idx)
        d1 = np.where(closer, d, d1)
    return d1, d2, idx, pts
def fbm(seed, oct=5, base=4):
    r = np.random.default_rng(seed); out = np.zeros((N, N), np.float32); amp = 1.0; tot = 0
    for o in range(oct):
        g = base * 2 ** o
        grid = r.random((g, g)).astype(np.float32)
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)
        # wrap: tile 3x3 resize then crop centre for seamless edges
        t = np.tile(grid, (3, 3)); img = Image.fromarray((t * 255).astype(np.uint8)).resize((N * 3, N * 3), Image.BICUBIC)
        out += np.asarray(img, np.float32)[N:2 * N, N:2 * N] / 255.0 * amp; tot += amp; amp *= 0.5
    return out / tot
big_d1, big_d2, big_i, big_p = cells(26, 1)
sm_d1, sm_d2, sm_i, sm_p = cells(140, 2)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
# per-cell tilted planes -> height (facets)
def planes(idx, pts, seed, amp):
    r = np.random.default_rng(seed); n = len(pts)
    gx = r.normal(0, 1, n).astype(np.float32); gy = r.normal(0, 1, n).astype(np.float32); off = r.random(n).astype(np.float32)
    px = pts[idx, 0]; py = pts[idx, 1]
    dx = xx - px; dx = (dx + N / 2) % N - N / 2
    dy = yy - py; dy = (dy + N / 2) % N - N / 2
    return (gx[idx] * dx + gy[idx] * dy) * amp + off[idx] * 6.0, off[idx]
hb, vb = planes(big_i, big_p, 3, 0.05)
hs, vs = planes(sm_i, sm_p, 4, 0.025)
crack_big = np.clip((big_d2 - big_d1) / 3.0, 0, 1)      # 0 on the border
crack_sm = np.clip((sm_d2 - sm_d1) / 1.6, 0, 1)
grit = fbm(7, 6, 8)
strata = 0.5 + 0.5 * np.sin(yy / N * np.pi * 2 * 18 + fbm(9, 3, 4) * 6.0)
height = hb + hs * 0.6 - (1 - crack_big) * 4.0 - (1 - crack_sm) * 1.5 + grit * 2.0 + strata * 0.25
# albedo: per-cell value (painted planes), dark cracks, light chipped edge just inside big cracks, grit
val = 0.50 + (vb - 0.5) * 0.22 + (vs - 0.5) * 0.10 + (grit - 0.5) * 0.22 + (strata - 0.5) * 0.025
edge_light = np.clip(1 - np.abs(big_d2 - big_d1 - 5.0) / 3.0, 0, 1) * 0.10
val = val * (0.45 + 0.55 * crack_big) * (0.70 + 0.30 * crack_sm) + edge_light
val = np.clip(val, 0, 1)
Image.fromarray((val * 255).astype(np.uint8)).convert("RGB").save("rock_facets_alb.png")
# normal from height (wrapped gradient)
s = 0.9
gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * s
gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * s
nz = np.ones_like(gx); l = np.sqrt(gx * gx + gy * gy + 1)
nrm = np.stack([-gx / l, gy / l, nz / l], -1)   # OpenGL convention (+y up)
Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save("rock_facets_nrm.png")
print("ok", val.mean(), val.std())
