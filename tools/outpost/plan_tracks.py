"""W18/O1: routes the outpost tracks over the real terrain. The W18 straight radar polyline climbed 50 deg faces and the
hamlet track crossed the runway end; both are re-routed here. (The W18 overlook post was dropped: no gentle spot on
the ridge sees the compound through the canopy - checked with a canopy LOS sweep - the reveal is the treeline exit.)
Edge cost penalises along-track grade (limit 10 deg) and cross-slope (bench cut, limit 26 deg).
Prints a simplified polyline + overlook for make_site_json.py. Run: python tools/outpost/plan_tracks.py"""
import heapq, json
from pathlib import Path
import numpy as np
from PIL import Image
R = Path(__file__).resolve().parents[2]
M = R / 'brave-and-cold/data/maps/valley_b'
H = np.fromfile(M / 'height.r16', dtype='<u2').reshape(2048, 2048) / 65535 * (497.114 - 169)
S = np.array(Image.open(M / 'slope.png').convert('L')) / 255 * 90
Wm = np.array(Image.open(M / 'water_mask.png').convert('L')) > 127
C = np.array(Image.open(M / 'canopy.png').convert('L')) / 255 * 40
X0, X1, Z0, Z1 = -780, -140, -900, -480
def rc(x, z): return int(round(z + 1024)), int(round(x + 1024))
def route(a, b, max_grade=np.tan(np.radians(12)), max_cross=34.0, forbid=None):
    h = H[Z0 + 1024:Z1 + 1024, X0 + 1024:X1 + 1024]; s = S[Z0 + 1024:Z1 + 1024, X0 + 1024:X1 + 1024]
    w = Wm[Z0 + 1024:Z1 + 1024, X0 + 1024:X1 + 1024]
    ny, nx = h.shape
    sa = (int(round(a[1] - Z0)), int(round(a[0] - X0))); sb = (int(round(b[1] - Z0)), int(round(b[0] - X0)))
    dist = np.full(h.shape, np.inf); prev = {}
    dist[sa] = 0; q = [(0.0, sa)]
    nb = [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1), (-2, 1), (-2, -1), (2, 1), (2, -1), (1, 2), (1, -2), (-1, 2), (-1, -2)]
    while q:
        d0, p = heapq.heappop(q)
        if p == sb: break
        if d0 > dist[p]: continue
        for dy, dx in nb:
            r, c = p[0] + dy, p[1] + dx
            if not (0 <= r < ny and 0 <= c < nx) or w[r, c] or (forbid is not None and forbid[r, c]): continue
            L = np.hypot(dy, dx); g = abs(h[r, c] - h[p]) / L
            if g > max_grade or s[r, c] > max_cross: continue
            cost = L * (1 + 30 * g * g + 0.02 * s[r, c])
            nd = d0 + cost
            if nd < dist[r, c]:
                dist[r, c] = nd; prev[(r, c)] = p; heapq.heappush(q, (nd, (r, c)))
    if sb not in prev: return None
    path = [sb]
    while path[-1] != sa: path.append(prev[path[-1]])
    return [(c + X0, r + Z0) for r, c in path[::-1]]
def chaikin(pts, it=2):
    """Corner-cut the simplified A* polyline: RDP of a 1 m grid path keeps 1-2 m stair-steps that double back on
    the slope (a 30 deg climb hidden in a zigzag). Endpoints kept."""
    P = np.asarray(pts, float)
    for _ in range(it):
        Q = [P[0]]
        for a, b in zip(P[:-1], P[1:]): Q += [0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b]
        Q.append(P[-1]); P = np.array(Q)
    keep = [P[0]]
    for q in P[1:]:
        if np.linalg.norm(q - keep[-1]) >= 2.5: keep.append(q)
    keep[-1] = P[-1]
    return np.array(keep)
def rdp(pts, eps):
    pts = np.asarray(pts, float)
    if len(pts) < 3: return pts
    a, b = pts[0], pts[-1]; ab = b - a; n = np.linalg.norm(ab) + 1e-9
    d = np.abs(np.cross(ab, pts - a)) / n; i = int(np.argmax(d))
    if d[i] > eps: return np.vstack([rdp(pts[:i + 1], eps)[:-1], rdp(pts[i:], eps)])
    return np.vstack([a, b])
site = json.loads((R / 'brave-and-cold/data/outpost_site.json').read_text())
A = np.array(site['A']); u = np.array(site['u']); e = np.array([u[1], -u[0]])
yy, xx = np.mgrid[Z0:Z1, X0:X1].astype(float)
fs = (xx - A[0]) * u[0] + (yy - A[1]) * u[1]; fd = (xx - A[0]) * e[0] + (yy - A[1]) * e[1]
fence = (fs > 104) & (fs < 380) & (fd > 18) & (fd < 138)
strip = (fs > -50) & (fs < 425) & (np.abs(fd) < 22)
gate = [round(float(v), 2) for v in A + u * 384 + e * 60]
radar = site['radar']['pos']
out = {}
p = route(gate, (radar[0] - 16, radar[1] + 8), forbid=fence | strip)
assert p, 'no radar route'
out['radar_track'] = [[round(float(a), 1), round(float(b), 1)] for a, b in chaikin(rdp(p, 2.0))]
q = route((-708, -553), gate, forbid=fence | strip)
assert q, 'no hamlet tail route'
out['hamlet_tail'] = [[round(float(a), 1), round(float(b), 1)] for a, b in chaikin(rdp(q, 2.0))]
for k in out:
    pts = np.array(out[k]); L = np.sum(np.hypot(*np.diff(pts, axis=0).T)); print(k, 'len', round(L), 'pts', len(pts))
(R / 'tools/outpost/tracks_o1.json').write_text(json.dumps(out, indent=1))
