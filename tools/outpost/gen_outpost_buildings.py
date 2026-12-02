"""W18/O2: outpost buildings (exteriors), Blender 5.2 headless. Metre scale, authored in Godot axes
(x right, y up, +z = the building's front), origin = footprint centre on the pad (floor) level.
Industry-style low-poly kit:
  * ONE trim-sheet material ('Trim', assets/outpost/outpost_trim_*.png) for every wall, roof, door, sign; walls UV at
    world scale along their length (128 px/m), decals (doors, windows, vents, signs) are proud quads into its decal row.
  * 'Snow' (triplanar powder in Godot), 'Glass', 'Radome' - Godot swaps all four by name for shared materials, so the
    whole outpost is one albedo + one normal in VRAM and ~3 draw calls per building.
  * Form detail in geometry only where it reads in silhouette (overhangs, arch ribs, cab mullions, stacks, rails);
    corrugation, panel joints, grime in the texture / normal map. Godot generates the distance LODs on import.
Every mesh is built straight from vertex lists (no booleans / bevel stacks). Exports assets/outpost/<id>.glb + manifest.
Run: blender -b -P tools/outpost/gen_outpost_buildings.py"""
import bpy, math, json, hashlib
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent))
from hangar_course import add_boarding_course
R = Path(__file__).resolve().parents[2]
RT = R / 'brave-and-cold/assets/outpost'; SRC = R / 'tools/blender/generated/outpost'
RT.mkdir(parents=True, exist_ok=True); SRC.mkdir(parents=True, exist_ok=True)
AT = 2048.0
ROW = {'olive': (0, 512, 4.0), 'galv': (512, 1024, 4.0), 'ply': (1024, 1408, 3.0), 'conc': (1408, 1536, 1.0), 'canvas': (1536, 1664, 1.0)}
CELL = {'door': (0, 1664, 192, 2048), 'dbl': (192, 1664, 576, 2048), 'rollup': (576, 1664, 960, 2048), 'window': (960, 1664, 1152, 1856),
        'vent': (960, 1856, 1152, 2048), 'hdoor': (1152, 1664, 1536, 2048), 'stripe': (1152, 2000, 1536, 2048),
        'sign_ops': (1536, 1664, 2048, 1760), 'sign_motor': (1536, 1760, 2048, 1856), 'sign_med': (1536, 1856, 2048, 1952), 'sign_bar': (1536, 1952, 2048, 2048)}
def uvpx(px, py): return (px / AT, 1.0 - py / AT)
def V(*a): return [float(x) for x in a]
def add(a, b): return [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
def sub(a, b): return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
def mul(a, k): return [a[0] * k, a[1] * k, a[2] * k]
def cross(a, b): return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
def norm(a):
    l = math.sqrt(sum(x * x for x in a)) or 1.0; return [x / l for x in a]
def dot(a, b): return sum(x * y for x, y in zip(a, b))

class Bld:
    def __init__(self, name, board=True): self.name = name; self.geo = {}; self.board = board; self.ice = True; self.props = []; self.solids = []; self.meta = {}; self.furniture = []
    def face(self, mat, pts, uvs=None, hint=None):
        """Winding is made to agree with `hint` (the intended outward normal); without one the face points away from
        the building's core (0, 1.5, 0) - right for walls, roofs and snow, so soffits / undersides pass hints."""
        uvs = uvs or [(0.0, 0.0)] * len(pts)
        n = [0.0, 0.0, 0.0]
        for i in range(len(pts)):   # Newell normal (robust for any planar polygon)
            a, b2 = pts[i], pts[(i + 1) % len(pts)]
            n[0] += (a[1] - b2[1]) * (a[2] + b2[2]); n[1] += (a[2] - b2[2]) * (a[0] + b2[0]); n[2] += (a[0] - b2[0]) * (a[1] + b2[1])
        if hint is None:
            c = mul([sum(q[k] for q in pts) for k in range(3)], 1.0 / len(pts)); hint = sub(c, [0, 1.5, 0])
        if dot(n, hint) < 0: pts = pts[::-1]; uvs = uvs[::-1]
        g = self.geo.setdefault(mat, [[], [], []]); i0 = len(g[0]); g[0].extend(pts)
        g[1].append(list(range(i0, i0 + len(pts)))); g[2].append(uvs)
    # --- UV rules
    def wall_uvs(self, pts, n, row, ytop, h):
        y0, y1, rh = ROW[row]; t = [n[2], 0.0, -n[0]]; tl = math.hypot(t[0], t[2]) or 1.0; t = [t[0] / tl, 0, t[2] / tl]
        span = max(h, rh)
        return [uvpx(dot(p, t) * 128.0, y0 + min(1.0, max(0.0, (ytop - p[1]) / span)) * (y1 - y0) * (rh / rh)) for p in pts] if h >= rh else \
               [uvpx(dot(p, t) * 128.0, y0 + min(1.0, max(0.0, (ytop - p[1]) / rh)) * (y1 - y0)) for p in pts]
    def wall(self, pts, row, ytop=None, h=None, mat='Trim', hint=None):
        n = norm(cross(sub(pts[1], pts[0]), sub(pts[-1], pts[0])))
        if hint is not None and dot(n, hint) < 0: n = mul(n, -1)
        ys = [p[1] for p in pts]; ytop = max(ys) if ytop is None else ytop; h = (max(ys) - min(ys)) if h is None else h
        self.face(mat, pts, self.wall_uvs(pts, n, row, ytop, h), hint or n)
    def flat(self, pts, row, mat='Trim', hint=(0, 1, 0)):   # horizontal faces: planar x, v pinned to the row's middle band
        y0, y1, rh = ROW[row]
        self.face(mat, pts, [uvpx(p[0] * 128.0, y0 + (y1 - y0) * 0.5) for p in pts], list(hint))
    def box(self, c, s, row, top_row=None, bottom=False, top=True, mat='Trim', sides=(True, True, True, True)):
        x0, x1 = c[0] - s[0] / 2, c[0] + s[0] / 2; y0, y1 = c[1] - s[1] / 2, c[1] + s[1] / 2; z0, z1 = c[2] - s[2] / 2, c[2] + s[2] / 2
        F = [[V(x0, y0, z1), V(x1, y0, z1), V(x1, y1, z1), V(x0, y1, z1)],   # +z
             [V(x1, y0, z0), V(x0, y0, z0), V(x0, y1, z0), V(x1, y1, z0)],   # -z
             [V(x1, y0, z1), V(x1, y0, z0), V(x1, y1, z0), V(x1, y1, z1)],   # +x
             [V(x0, y0, z0), V(x0, y0, z1), V(x0, y1, z1), V(x0, y1, z0)]]   # -x
        for f, on, hn in zip(F, sides, ([0, 0, 1], [0, 0, -1], [1, 0, 0], [-1, 0, 0])):
            if on:
                if mat in ('Trim', 'TrimIn', 'CanvasIn'): self.wall(f, row, y1, y1 - y0, mat=mat, hint=hn)
                else: self.face(mat, f, hint=hn)
        if top:
            q = [V(x0, y1, z1), V(x1, y1, z1), V(x1, y1, z0), V(x0, y1, z0)]
            self.flat(q, top_row or row, mat=mat) if mat in ('Trim', 'TrimIn', 'CanvasIn') else self.face(mat, q, hint=[0, 1, 0])
        if bottom:
            q = [V(x0, y0, z0), V(x1, y0, z0), V(x1, y0, z1), V(x0, y0, z1)]
            self.flat(q, top_row or row, hint=(0, -1, 0)) if mat == 'Trim' else self.face(mat, q, hint=[0, -1, 0])
    def decal(self, c, n, w, h, cell, proud=0.03, rot=False):
        """Quad on a wall facing n (unit, horizontal), centre c, w x h metres, UV = a decal cell."""
        t = norm([n[2], 0.0, -n[0]]); up = [0, 1, 0]; c = add(c, mul(n, proud))
        p = [add(add(c, mul(t, -w / 2)), mul(up, -h / 2)), add(add(c, mul(t, w / 2)), mul(up, -h / 2)),
             add(add(c, mul(t, w / 2)), mul(up, h / 2)), add(add(c, mul(t, -w / 2)), mul(up, h / 2))]
        x0, y0, x1, y1 = CELL[cell]
        self.face('Trim', p, [uvpx(x0, y1), uvpx(x1, y1), uvpx(x1, y0), uvpx(x0, y0)], n)
        if cell == 'window': self.window_dressing(sub(c, mul(n, proud)), n, w, h)
    def tq(self, c, n, t, a0, a1, b0, b1, mat, uvs, hint):
        """Quad in a wall's tangent frame: t across, y up, offsets (a: along t, b: up)."""
        up = [0, 1, 0]; pts = [add(add(c, mul(t, a)), mul(up, bb)) for a, bb in ((a0, b0), (a1, b0), (a1, b1), (a0, b1))]
        self.face(mat, pts, uvs, hint)
    def window_dressing(self, c, n, w, h):
        """Recessed look without a hole: a raised frame ring (front + reveal faces), a sill, and on about a third of
        the windows a nailed-on plywood sheet, a little skew (abandoned: TLD boards its windows)."""
        t = norm([n[2], 0.0, -n[0]]); fw, fd = 0.09, 0.06; hw, hh = w / 2 + fw, h / 2 + fw
        fuv = [uvpx(970, 1670), uvpx(990, 1670), uvpx(990, 1690), uvpx(970, 1690)]
        f = add(c, mul(n, fd))
        for a0, a1, b0, b1 in ((-hw, hw, h / 2, hh), (-hw, hw, -hh, -h / 2), (-hw, -w / 2, -h / 2, h / 2), (w / 2, hw, -h / 2, h / 2)):
            self.tq(f, n, t, a0, a1, b0, b1, 'Trim', fuv, n)
        for a0, a1, b0, b1, hn in ((-w / 2, w / 2, h / 2, h / 2, [0, -1, 0]), (-w / 2, w / 2, -h / 2, -h / 2, [0, 1, 0])):
            up = [0, 1, 0]; pts = [add(add(c, mul(t, a0)), mul(up, b0)), add(add(c, mul(t, a1)), mul(up, b0)), add(add(f, mul(t, a1)), mul(up, b0)), add(add(f, mul(t, a0)), mul(up, b0))]
            self.face('Trim', pts, fuv, hn)
        for a, hn in ((-w / 2, t), (w / 2, mul(t, -1))):
            up = [0, 1, 0]; pts = [add(add(c, mul(t, a)), mul(up, -h / 2)), add(add(f, mul(t, a)), mul(up, -h / 2)), add(add(f, mul(t, a)), mul(up, h / 2)), add(add(c, mul(t, a)), mul(up, h / 2))]
            self.face('Trim', pts, fuv, hn)
        self.sill(add(c, [0, -h / 2 - fw - 0.03, 0]), n, w + 0.3)
        k = int(abs(c[0] * 7.31 + c[2] * 3.17 + c[1] * 1.73) * 10) % 3
        if k == 0 and self.board:
            ang = math.radians(((int(abs(c[0] * 13.1 + c[2] * 5.3)) % 7) - 3) * 1.2)
            bw, bh = w / 2 + 0.16, h / 2 + 0.16; bc = add(c, mul(n, fd + 0.03)); up = [0, 1, 0]
            cs, sn = math.cos(ang), math.sin(ang)
            pts = [add(add(bc, mul(t, a * cs - bb * sn)), mul(up, a * sn + bb * cs)) for a, bb in ((-bw, -bh), (bw, -bh), (bw, bh), (-bw, bh))]
            u0 = 20 + (abs(c[0] * 97.0) % 150); y0, y1 = 1540, 1660   # raw weathered sheet (canvas-tan band), not painted siding
            self.face('Trim', pts, [uvpx(u0, y1), uvpx(u0 + bw * 2 * 40, y1), uvpx(u0 + bw * 2 * 40, y0), uvpx(u0, y0)], n)
    def snow_slab(self, a, b, c, d, th=0.22, over=0.18):
        """Soft snow load on a roof plane a-b-c-d (a,b eave, c,d ridge side): raised top, rounded drooping eave lip."""
        n = norm(cross(sub(b, a), sub(d, a))); down = norm(sub(a, d)); along = norm(sub(b, a))
        a2 = add(add(a, mul(down, over)), mul(along, -0.05)); b2 = add(add(b, mul(down, over)), mul(along, 0.05))
        top = lambda p, k=1.0: add(p, mul(n, th * k))
        A, B, C, D = top(a2), top(b2), top(c), top(d)
        self.face('Snow', [A, B, C, D])
        lipA = add(add(a2, mul(n, th * 0.35)), mul(down, 0.10)); lipB = add(add(b2, mul(n, th * 0.35)), mul(down, 0.10))
        self.face('Snow', [lipA, lipB, B, A])
        lA2 = add(add(a2, mul(n, -0.02)), mul([0, -1, 0], 0.08)); lB2 = add(add(b2, mul(n, -0.02)), mul([0, -1, 0], 0.08))
        self.face('Snow', [lA2, lB2, lipB, lipA])
        for e0, e1, t0, t1 in [(a2, d, A, D), (b2, c, B, C)]:
            self.face('Snow', [e1, e0, t0, t1] if e0 is a2 else [e0, e1, t1, t0])
    def drift(self, hx, hz, h=0.55, out=1.4, seed=1.0, step=1.6, c=(0.0, 0.0), clear=()):
        """Wind-packed snow banked against the walls (TLD: no building meets the snow with a clean line). A strip from
        the wall (varying 0.2-0.75 m up) out to below the ground, walked round the footprint; ~4 tris per 1.6 m."""
        per = [V(-hx, 0, hz), V(hx, 0, hz), V(hx, 0, -hz), V(-hx, 0, -hz)]
        cx, cz = c
        pts = []
        for i in range(4):
            a0, a1 = per[i], per[(i + 1) % 4]; L = math.dist(a0, a1); n = max(2, int(L / step))
            for k in range(n): pts.append(add(a0, mul(sub(a1, a0), k / n)))
        N = len(pts)
        def outward(p):
            o = [0.0, 0.0, 0.0]
            if abs(abs(p[0]) - hx) < 1e-4: o[0] = math.copysign(1, p[0])
            if abs(abs(p[2]) - hz) < 1e-4: o[2] = math.copysign(1, p[2])
            return norm(o)
        def hh(i):
            t = i * 0.83 + seed; k = 1.0
            for (qx, qz, qr) in clear:   # dug out in front of working doors
                dd = math.hypot(pts[i][0] - qx, pts[i][2] - qz); k = min(k, max(0.08, min(1.0, (dd - qr * 0.5) / qr)))
            return h * k * (0.55 + 0.30 * math.sin(t) + 0.20 * math.sin(t * 2.7 + 1.3))
        def oo(i): t = i * 0.61 + seed * 2; return out * (0.8 + 0.25 * math.sin(t * 1.9))
        for i in range(N):
            j = (i + 1) % N; p0, p1 = pts[i], pts[j]; o0, o1 = outward(p0), outward(p1)
            w0 = add(add(p0, mul(o0, 0.02)), [0, hh(i), 0]); w1 = add(add(p1, mul(o1, 0.02)), [0, hh(j), 0])
            m0 = add(add(p0, mul(o0, oo(i) * 0.45)), [0, hh(i) * 0.55, 0]); m1 = add(add(p1, mul(o1, oo(j) * 0.45)), [0, hh(j) * 0.55, 0])
            g0 = add(add(p0, mul(o0, oo(i))), [0, -0.12, 0]); g1 = add(add(p1, mul(o1, oo(j))), [0, -0.12, 0])
            sh = [cx, 0, cz]; w0, w1, m0, m1, g0, g1 = (add(q, sh) for q in (w0, w1, m0, m1, g0, g1))
            self.face('Snow', [w0, m0, m1, w1], None, [0, 1, 0]); self.face('Snow', [m0, g0, g1, m1], None, [0, 1, 0])
    def sill(self, c, n, w):
        t = norm([n[2], 0.0, -n[0]]); p = add(c, mul(n, 0.07))
        self.box(add(p, [0, 0, 0]), [abs(t[0]) * w + abs(n[0]) * 0.14 + 0.001, 0.07, abs(t[2]) * w + abs(n[2]) * 0.14 + 0.001], 'conc', sides=(True, True, True, True))
    # --- assemblies
    def gable(self, L, D, eave, rise, row, roof_row='galv', over=0.45, snow=True, foundation=0.45, walls=True, clear=()):
        """Rectangular L (x) x D (z) building, walls to `eave`, gable roof ridge along x."""
        hx, hz = L / 2, D / 2
        if walls: self.box([0, eave / 2, 0], [L, eave, D], row, top=False)
        if foundation: self.box([0, -foundation / 2 + 0.05, 0], [L + 0.12, foundation + 0.1, D + 0.12], 'conc', top=False)
        self.drift(hx + 0.06, hz + 0.06, seed=L * 0.37 + D, clear=clear)
        ridge = eave + rise
        for sx in (-1, 1):   # gable ends
            x = sx * hx; pts = [V(x, eave, -hz), V(x, eave, hz), V(x, ridge, 0)]
            self.wall(pts, row, ridge, ridge, hint=[sx, 0, 0])
        rx, rz = hx + over, hz + over; ye = eave - over * rise / hz
        for sz in (-1, 1):
            a, b = V(-rx, ye, sz * rz), V(rx, ye, sz * rz); c, d = V(rx, ridge, 0), V(-rx, ridge, 0)
            q = [a, b, c, d] if sz > 0 else [b, a, d, c]
            y0, y1, rh = ROW[roof_row]; sl = math.dist(a, d)
            self.face('Trim', q, [uvpx(p[0] * 128, y0 + min(1.0, abs(p[2]) / rz) * (y1 - y0) * min(1.0, sl / rh)) for p in q], [0, 1, sz * rise / hz])
            # fascia + underside
            th = 0.14; a2, b2 = add(a, [0, -th, 0]), add(b, [0, -th, 0])
            self.wall([a2, b2, b, a], 'olive', hint=[0, 0, sz])
            self.face('Trim', [V(-hx, eave, sz * hz), V(hx, eave, sz * hz), b2, a2], [uvpx(0, 300)] * 4, [0, -1, 0])   # soffit
            if snow: self.snow_slab(*(q))
            if snow and self.ice: self.icicles(-rx + 0.3, rx - 0.3, ye - 0.14, sz * (rz + 0.02), sz, L * 0.3 + sz)
        for sx in (-1, 1):   # gable fascia (verge boards)
            x = sx * rx; p = [V(x, ye, -rz), V(x, ye, rz), V(x, ridge, 0)]
            self.wall(p, 'olive', hint=[sx, 0, 0])
    def arch(self, span, rise, length, row, segs=16, ribs=0, snow_frac=0.55, ends=True, end_row=None, axis='z', sag=None, inner=False, inner_mat='TrimIn'):
        """Segmental arch (Quonset / Weatherhaven), axis along z (or x), sheets' ribs follow the arc."""
        r = (span * span / 4 + rise * rise) / (2 * rise); cy = rise - r; th0 = math.asin((span / 2) / r)
        angs = [-th0 + 2 * th0 * i / segs for i in range(segs + 1)]
        prof = [(r * math.sin(a), cy + r * math.cos(a)) for a in angs]
        arcl = [abs(a) * r for a in angs]; half = th0 * r
        y0, y1, rh = ROW[row]
        def P(x, y, z):
            if sag: y = max(0.0, y) * sag(z) if y > 0 else y
            return V(x, y, z) if axis == 'z' else V(z, y, -x)
        hl = length / 2
        for i in range(segs):
            (xa, ya), (xb, yb) = prof[i], prof[i + 1]
            q = [P(xa, ya, hl), P(xb, yb, hl), P(xb, yb, -hl), P(xa, ya, -hl)]
            va = y0 + arcl[i] / half * (y1 - y0); vb = y0 + arcl[i + 1] / half * (y1 - y0)
            mx, my = (xa + xb) / 2, (ya + yb) / 2
            self.face('Trim', q, [uvpx(hl * 128, va), uvpx(hl * 128, vb), uvpx(-hl * 128, vb), uvpx(-hl * 128, va)], P(mx, my - cy, 0) if axis == 'z' else V(0, my - cy, -mx))
            if inner:   # the sheets seen from inside: same profile 6 cm in, facing the axis
                ki = 1 - 0.06 / r
                qi = [P(xa * ki, cy + (ya - cy) * ki, hl), P(xb * ki, cy + (yb - cy) * ki, hl), P(xb * ki, cy + (yb - cy) * ki, -hl), P(xa * ki, cy + (ya - cy) * ki, -hl)]
                # 'TrimIn': same sheet, dusty matte interior response (low-contrast corrugation, no glossy streaks)
                self.face(inner_mat, qi, [uvpx(hl * 128, va), uvpx(hl * 128, vb), uvpx(-hl * 128, vb), uvpx(-hl * 128, va)], mul(P(mx, my - cy, 0), -1) if axis == 'z' else V(0, -(my - cy), mx))
        for k in range(ribs):   # raised arch ribs: thin bands, silhouette at the ends
            z = -hl + length * (k + 0.5) / ribs
            for i in range(segs):
                (xa, ya), (xb, yb) = prof[i], prof[i + 1]; ka = 1 + 0.07 / r; 
                pa, pb = (xa * ka, cy + (ya - cy) * ka), (xb * ka, cy + (yb - cy) * ka)
                self.face('Trim', [P(pa[0], pa[1], z + 0.12), P(pb[0], pb[1], z + 0.12), P(pb[0], pb[1], z - 0.12), P(pa[0], pa[1], z - 0.12)], [uvpx(10, 560), uvpx(10, 580), uvpx(20, 580), uvpx(20, 560)], [xa, ya - cy, 0] if axis == 'z' else [0, ya - cy, -xa])
                for zz in (0.12, -0.12):
                    self.face('Trim', [P(xa, ya, z + zz), P(xb, yb, z + zz), P(pb[0], pb[1], z + zz), P(pa[0], pa[1], z + zz)], [uvpx(10, 560)] * 4, ([0, 0, zz] if axis == 'z' else [zz, 0, 0]))
        if ends:
            er = end_row or row
            for sz in (1, -1):
                z = sz * hl; pts = [P(x, y, z) for x, y in prof]; pts = [P(0, 0, z)] + pts if False else pts
                # fan from the floor centre (one polygon: convex)
                poly = [P(prof[-1][0], 0, z), P(prof[0][0], 0, z)] + [P(x, y, z) for x, y in prof] if sz > 0 else None
                poly = [P(x, y, z) for x, y in prof] if True else poly
                poly = poly if sz < 0 else poly[::-1]
                n = [0, 0, sz] if axis == 'z' else [sz, 0, 0]
                self.face('Trim', poly, self.wall_uvs(poly, n, er, rise, rise), n)
        if snow_frac > 0:   # snow cap over the crown: a thicker shell over the middle arc, tapering at its edges
            m = int(segs * snow_frac / 2)
            mid = segs // 2
            idx = list(range(mid - m, mid + m + 1))
            for j in range(len(idx) - 1):
                i0, i1 = idx[j], idx[j + 1]
                t0 = 0.24 * (1 - abs(i0 - mid) / (m + 0.5)) + 0.03; t1 = 0.24 * (1 - abs(i1 - mid) / (m + 0.5)) + 0.03
                ka, kb = 1 + t0 / r, 1 + t1 / r
                (xa, ya), (xb, yb) = prof[i0], prof[i1]
                pa, pb = (xa * ka, cy + (ya - cy) * ka), (xb * kb, cy + (yb - cy) * kb)
                self.face('Snow', [P(pa[0], pa[1], hl + 0.1), P(pb[0], pb[1], hl + 0.1), P(pb[0], pb[1], -hl - 0.1), P(pa[0], pa[1], -hl - 0.1)], None, [0, 1, 0])
        return prof
    def cyl(self, a, b, r, segs, row, mat='Trim', caps=True):
        ax = norm(sub(b, a)); ref = [0, 1, 0] if abs(ax[1]) < 0.9 else [1, 0, 0]
        u = norm(cross(ax, ref)); v = cross(ax, u); L = math.dist(a, b); y0, y1, rh = ROW[row]
        ring = lambda c, i: add(c, add(mul(u, r * math.cos(2 * math.pi * i / segs)), mul(v, r * math.sin(2 * math.pi * i / segs))))
        circ = 2 * math.pi * r
        for i in range(segs):
            q = [ring(a, i), ring(a, i + 1), ring(b, i + 1), ring(b, i)]
            ua, ub = i / segs * circ * 128, (i + 1) / segs * circ * 128
            cm = mul(add(add(q[0], q[1]), add(q[2], q[3])), 0.25); rad = sub(cm, mul(add(a, b), 0.5)); rad = sub(rad, mul(ax, dot(rad, ax)))
            self.face(mat, q, [uvpx(ua, y0), uvpx(ub, y0), uvpx(ub, y0 + min(1, L / rh) * (y1 - y0)), uvpx(ua, y0 + min(1, L / rh) * (y1 - y0))], rad)
        if caps:
            self.face(mat, [ring(a, i) for i in range(segs)], [uvpx(1440, 1470)] * segs, mul(ax, -1))
            self.face(mat, [ring(b, i) for i in range(segs)], [uvpx(1440, 1470)] * segs, ax)
    def windows(self, y, xs, z, n, w=1.0, h=1.0):
        for x in xs: self.decal(V(x, y, z), n, w, h, 'window')
    def icicles(self, x0, x1, y, z, sz, seed):
        """Clustered icicles under an eave line (3-sided spikes): where melt runs off, not an even fringe."""
        x = x0
        i = 0
        while x < x1:
            i += 1; ph = math.sin(i * 1.7 + seed) + math.sin(i * 0.43 + seed * 2.1)
            if ph > 0.4:
                L = 0.10 + 0.40 * (ph - 0.4) * (0.6 + 0.4 * math.sin(i * 5.3)); r = 0.012 + 0.012 * math.sin(i * 3.1) ** 2
                tip = V(x, y - L, z)
                ring = [V(x + r * math.cos(a), y, z + r * math.sin(a)) for a in (0.3, 2.4, 4.5)]
                for k in range(3):
                    a, b2 = ring[k], ring[(k + 1) % 3]; m = mul(add(a, b2), 0.5)
                    self.face('Ice', [a, b2, tip], None, [m[0] - x, -0.3, m[2] - z])
            x += 0.22 + 0.12 * (math.sin(i * 2.3) + 1)
    def thick_wall(self, axis, c, out, u0, u1, y0, y1, holes, row, t=0.2, in_y=(0.35, 3.1)):
        """Exterior wall with real openings. axis 'x': runs along x at z=c, outward normal (0,0,out); axis 'z': runs
        along z at x=c, outward (out,0,0). holes: (ua, ub, ya, yb). Outer face = trim row, inner face + reveals =
        Interior. Returns the wall's collider rects (local x/z)."""
        def P(u, y, w):   # w = depth inward from the outer face
            return V(u, y, c - out * w) if axis == 'x' else V(c - out * w, y, u)
        nout = [0, 0, out] if axis == 'x' else [out, 0, 0]; nin = mul(nout, -1)
        cuts = sorted({u0, u1, *[h[0] for h in holes], *[h[1] for h in holes]})
        rects = []
        for a, bb in zip(cuts[:-1], cuts[1:]):
            mid = (a + bb) / 2; hs = [h for h in holes if h[0] <= mid <= h[1]]
            spans = [(y0, y1)] if not hs else [(y0, hs[0][2]), (hs[0][3], y1)]
            for ya, yb in spans:
                if yb - ya < 1e-3: continue
                self.wall([P(a, ya, 0), P(bb, ya, 0), P(bb, yb, 0), P(a, yb, 0)], row, y1, y1 - y0, hint=nout)
                iya, iyb = max(ya, in_y[0]), min(yb, in_y[1])
                if iyb > iya: self.face('Interior', [P(a, iya, t), P(bb, iya, t), P(bb, iyb, t), P(a, iyb, t)], None, nin)
            if hs:
                ha = hs[0]
                for yy, hn in ((ha[2], [0, 1, 0]), (ha[3], [0, -1, 0])):   # sill / head reveals
                    self.face('Interior', [P(a, yy, 0), P(bb, yy, 0), P(bb, yy, t), P(a, yy, t)], None, hn)
        for ha in holes:
            for uu, sgn in ((ha[0], 1), (ha[1], -1)):   # jamb reveals
                hn = [sgn, 0, 0] if axis == 'x' else [0, 0, sgn]
                self.face('Interior', [P(uu, ha[2], 0), P(uu, ha[3], 0), P(uu, ha[3], t), P(uu, ha[2], t)], None, hn)
        # collider rects: the wall minus door gaps (windows stay solid to walkers)
        doors = sorted([h for h in holes if h[2] <= 0.5])
        u = u0
        for h in doors + [(u1, u1, 0, 0)]:
            if h[0] - u > 0.01:
                if axis == 'x': rects.append([u, min(c, c - out * t), h[0] - u, t])
                else: rects.append([min(c, c - out * t), u, t, h[0] - u])
            u = h[1]
        return rects
    def partition(self, axis, c, u0, u1, door, y0=0.35, y1=3.1, t=0.12):
        """Interior stud wall, both faces Interior, one doorway (ua, ub) 2.2 m high."""
        def P(u, y, w): return V(u, y, c + w) if axis == 'x' else V(c + w, y, u)
        n = [0, 0, 1] if axis == 'x' else [1, 0, 0]
        segs = [(u0, door[0], y0, y1), (door[1], u1, y0, y1), (door[0], door[1], y0 + 2.2, y1)]
        for a, bb, ya, yb in segs:
            for w, hn in ((t / 2, n), (-t / 2, mul(n, -1))):
                self.face('Interior', [P(a, ya, w), P(bb, ya, w), P(bb, yb, w), P(a, yb, w)], None, hn)
        for uu, sgn in ((door[0], 1), (door[1], -1)):
            hn = [sgn, 0, 0] if axis == 'x' else [0, 0, sgn]
            self.face('Interior', [P(uu, y0, -t / 2), P(uu, y0 + 2.2, -t / 2), P(uu, y0 + 2.2, t / 2), P(uu, y0, t / 2)], None, hn)
        self.face('Interior', [P(door[0], y0 + 2.2, -t / 2), P(door[1], y0 + 2.2, -t / 2), P(door[1], y0 + 2.2, t / 2), P(door[0], y0 + 2.2, t / 2)], None, [0, -1, 0])
        if axis == 'x': return [[u0, c - t / 2, door[0] - u0, t], [door[1], c - t / 2, u1 - door[1], t]]
        return [[c - t / 2, u0, t, door[0] - u0], [c - t / 2, door[1], t, u1 - door[1]]]
    def desk(self, c, s, mat='Olive', top='Floor', panel=True):
        """Table / desk: top slab, four legs, an optional modesty panel and a drawer pedestal."""
        x, y, z = c; w, h, d = s
        self.box([x, y + h - 0.025, z], [w, 0.05, d], 'conc', mat=top)
        for sx in (-1, 1):
            for sz in (-1, 1): self.box([x + sx * (w / 2 - 0.05), y + (h - 0.05) / 2, z + sz * (d / 2 - 0.05)], [0.05, h - 0.05, 0.05], 'conc', mat=mat, top=False)
        if panel:
            self.box([x, y + h * 0.55, z - d / 2 + 0.04], [w - 0.1, h * 0.6, 0.02], 'conc', mat=mat, top=False)
            self.box([x + w / 2 - 0.25, y + (h - 0.05) / 2, z], [0.42, h - 0.05, d - 0.08], 'conc', mat=mat)
        self.solids.append([round(x - w / 2, 3), round(z - d / 2, 3), round(w, 3), round(d, 3)])
    def utility_table(self, c, size, variant):
        """Reusable room prop: keep its walking footprint, render it separately at runtime."""
        x, y, z = c
        width, height, depth = size
        rect = [round(x - width / 2, 3), round(z - depth / 2, 3), width, depth]
        self.solids.append(rect)
        self.furniture.append({'asset': 'utility_table', 'variant': variant, 'pos': c, 'yaw': 0.0, 'walking_rect': rect})
    def chair(self, c, yaw=0.0, fallen=False):
        x, y, z = c; cs, sn = math.cos(yaw), math.sin(yaw)
        def R(dx, dy, dz): return V(x + dx * cs + dz * sn, y + dy, z - dx * sn + dz * cs)
        if fallen:   # on its back
            self.box([x, y + 0.03, z], [0.45, 0.05, 0.45], 'conc', mat='Olive'); self.box([x, y + 0.25, z + 0.25], [0.45, 0.45, 0.04], 'conc', mat='Olive'); return
        self.box([x, y + 0.45, z], [0.44, 0.04, 0.44], 'conc', mat='Olive'); self.box([x, y + 0.72, z - 0.2], [0.44, 0.5, 0.03], 'conc', mat='Olive')
        for sx in (-1, 1):
            for sz in (-1, 1): self.box([x + sx * 0.19, y + 0.22, z + sz * 0.19], [0.03, 0.44, 0.03], 'conc', mat='Olive', top=False)
    def furn(self, c, s, mat='Olive', solid=True, top=None):
        """Furniture block (local centre on the floor), returns its collider rect when solid."""
        self.box(add(c, [0, s[1] / 2, 0]), s, 'conc', mat=mat)
        if top: self.box(add(c, [0, s[1] + 0.02, 0]), [s[0] + 0.06, 0.04, s[2] + 0.06], 'conc', mat=top)
        if solid: self.solids.append([round(c[0] - s[0] / 2, 3), round(c[2] - s[2] / 2, 3), round(s[0], 3), round(s[2], 3)])
    # --- W19g dressing kit: turned boxes, clutter, exposed joists, accents (TLD rooms read through 30-60 props)
    def rbox(self, c, s, mat, yaw=0.0, pitch=0.0, roll=0.0, top=True, off=(0.0, 0.0, 0.0)):
        """Box turned about its centre (roll z, pitch x, then yaw y); `off` is a local offset turned the same way."""
        cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
        def R(p):
            x, y, z = p; x, y = x * cr - y * sr, x * sr + y * cr; y, z = y * cp - z * sp, y * sp + z * cp
            return [x * cy + z * sy, y, -x * sy + z * cy]
        c = add(c, R(list(off))); h = [s[0] / 2, s[1] / 2, s[2] / 2]
        for k in range(3):
            for sg in (-1, 1):
                if k == 1 and sg > 0 and not top: continue
                a, bb = (k + 1) % 3, (k + 2) % 3; pts = []
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = [0.0, 0.0, 0.0]; p[k] = sg * h[k]; p[a] = u * h[a]; p[bb] = v * h[bb]; pts.append(add(c, R(p)))
                n = [0.0, 0.0, 0.0]; n[k] = float(sg)
                self.face(mat, pts, None, R(n))
    def item(self, rng, x, y, z, kind):
        """One small readable prop standing on height y."""
        yaw = rng.uniform(0, math.pi)
        if kind == 'tin':
            r = rng.uniform(0.035, 0.05); h = rng.uniform(0.08, 0.12)
            self.cyl(V(x, y, z), V(x, y + h, z), r, 7, 'conc', mat=rng.choice(('Red', 'Yellow', 'White', 'Blue', 'Red', 'Steel')))
        elif kind == 'tin_down':
            r = 0.045; d = [math.cos(yaw) * 0.055, 0, math.sin(yaw) * 0.055]
            self.cyl(add(V(x, y + r, z), mul(d, -1)), add(V(x, y + r, z), d), r, 7, 'conc', mat=rng.choice(('Red', 'Yellow', 'Blue')))
        elif kind == 'bottle':
            self.cyl(V(x, y, z), V(x, y + 0.2, z), 0.035, 6, 'conc', mat='BottleG'); self.cyl(V(x, y + 0.2, z), V(x, y + 0.27, z), 0.013, 5, 'conc', mat='BottleG')
        elif kind == 'mug':
            self.cyl(V(x, y, z), V(x, y + 0.09, z), 0.042, 7, 'conc', mat=rng.choice(('White', 'White', 'Red', 'Blue')))
        elif kind in ('book', 'books'):
            yy = y
            for j in range(1 if kind == 'book' else rng.randint(2, 4)):
                t = rng.uniform(0.025, 0.045)
                self.rbox(V(x, yy + t / 2, z), [0.17, t, 0.24], rng.choice(('Red', 'Blue', 'Olive', 'PaperB', 'Wood', 'Yellow')), yaw + rng.uniform(-0.3, 0.3)); yy += t
        elif kind == 'box':
            sz = [rng.uniform(0.25, 0.45), rng.uniform(0.15, 0.3), rng.uniform(0.2, 0.35)]
            self.rbox(V(x, y + sz[1] / 2, z), sz, 'PaperB', yaw)
        elif kind == 'paper':
            self.rbox(V(x, y + 0.002, z), [0.21, 0.003, 0.3], rng.choice(('Paper', 'PaperB')), yaw)
        elif kind == 'rag':
            self.rbox(V(x, y + 0.012, z), [0.32, 0.024, 0.26], rng.choice(('Red', 'Blue', 'Olive')), yaw)
        elif kind == 'lamp':   # kerosene lantern
            self.cyl(V(x, y, z), V(x, y + 0.06, z), 0.07, 8, 'conc', mat='Red'); self.cyl(V(x, y + 0.06, z), V(x, y + 0.2, z), 0.05, 8, 'conc', mat='Glass')
            self.cyl(V(x, y + 0.2, z), V(x, y + 0.25, z), 0.055, 8, 'conc', mat='Red')
    def scatter(self, rng, rect, y, n, kinds):
        x0, z0, x1, z1 = rect
        for k in range(n): self.item(rng, rng.uniform(x0, x1), y, rng.uniform(z0, z1), rng.choice(kinds))
    def joists(self, x0, x1, z0, z1, y, spacing=2.0, w=0.11, d=0.15, mat='Beam'):
        """Exposed joists spanning z, spaced along x, with a plate along both long walls (rooms had flat lids)."""
        x = x0 + spacing / 2
        while x < x1 - 0.1:
            self.box([x, y - d / 2, (z0 + z1) / 2], [w, d, z1 - z0], 'conc', mat=mat, top=False, bottom=True); x += spacing
        for z in (z0 + 0.05, z1 - 0.05): self.box([(x0 + x1) / 2, y - 0.05, z], [x1 - x0, 0.1, 0.1], 'conc', mat=mat, top=False, bottom=True)
    def extinguisher(self, x, y, z, n):
        """Red extinguisher on a wall bracket; n = the wall's normal into the room."""
        c = add(V(x, y, z), mul(n, 0.09))
        self.cyl(c, add(c, [0, 0.45, 0]), 0.075, 8, 'conc', mat='Red'); self.cyl(add(c, [0, 0.45, 0]), add(c, [0, 0.53, 0]), 0.025, 6, 'conc', mat='Dark')
        self.box(add(add(c, mul(n, -0.07)), [0, 0.3, 0]), [0.12 if n[0] == 0 else 0.02, 0.05, 0.02 if n[0] == 0 else 0.12], 'conc', mat='Dark')
    def troffer(self, x, y, z):
        self.box([x, y, z], [1.24, 0.07, 0.32], 'conc', mat='CabSill'); self.box([x, y - 0.038, z], [1.16, 0.006, 0.24], 'conc', mat='Paper')
    # --- props (baked into the building that owns them: no extra draw calls)
    def barrel(self, p, tipped=False, ang=0.0):
        self.props.append([round(p[0], 2), round(p[2], 2), 0.5 if tipped else 0.32, 0.5 if tipped else 0.32, 0.9])
        if tipped:
            d = [math.cos(ang) * 0.45, 0, math.sin(ang) * 0.45]
            self.cyl(add(p, add(mul(d, -1), [0, 0.3, 0])), add(p, add(d, [0, 0.3, 0])), 0.3, 8, 'olive')
        else:
            self.cyl(p, add(p, [0, 0.9, 0]), 0.3, 8, 'olive')
            self.face('Snow', [add(p, [0.27 * math.cos(a), 0.95, 0.27 * math.sin(a)]) for a in [k * math.pi / 4 for k in range(8)]], None, [0, 1, 0])
    def crate(self, p, s, snow=True):
        if p[1] < 0.2: self.props.append([round(p[0], 2), round(p[2], 2), round(s[0] / 2, 2), round(s[2] / 2, 2), round(s[1], 2)])
        self.box(add(p, [0, s[1] / 2, 0]), s, 'ply', top_row='ply')
        if snow: self.box(add(p, [0, s[1] + 0.06, 0]), [s[0] * 0.92, 0.12, s[2] * 0.92], 'ply', mat='Snow')
    def pallet(self, p, rot=False):
        sx, sz = (1.2, 1.0) if not rot else (1.0, 1.2)
        self.box(add(p, [0, 0.07, 0]), [sx, 0.14, sz], 'ply', top_row='ply')

def build_mesh(b: Bld):
    objs = []
    for mat, (verts, faces, uvs) in b.geo.items():
        me = bpy.data.meshes.new(b.name + '_' + mat)
        me.from_pydata([(p[0], -p[2], p[1]) for p in verts], [], faces); me.update()
        uvl = me.uv_layers.new(name='UVMap')
        for poly, fu in zip(me.polygons, uvs):
            for li, uv in zip(poly.loop_indices, fu): uvl.data[li].uv = (float(uv[0]), float(uv[1]))
        if mat not in bpy.data.materials:
            m = bpy.data.materials.new(mat); m.use_nodes = True
            col = {'Trim': (.6, .6, .55), 'TrimIn': (.45, .45, .42), 'CanvasIn': (.5, .48, .4), 'Blood': (.2, .03, .02), 'CabGlass': (.3, .35, .4), 'Wood': (.45, .3, .17), 'Beam': (.45, .3, .17), 'ConcFloor': (.4, .4, .38), 'Oil': (.05, .05, .05), 'Felt': (.12, .25, .15), 'Blue': (.17, .26, .42), 'BottleG': (.1, .18, .12), 'Rug': (.45, .12, .08), 'Lino': (.66, .62, .54), 'CabCeil': (.14, .145, .15), 'CabSill': (.36, .37, .36), 'Steel': (.5, .52, .52), 'Paper': (.5, .49, .45), 'PaperB': (.47, .43, .33), 'Snow': (.9, .93, .97), 'Glass': (.1, .13, .15), 'Radome': (.85, .86, .84), 'Dark': (.03, .03, .03), 'Ice': (.8, .9, .95),
                   'Beacon': (1, .1, .05), 'Interior': (.62, .64, .58), 'Floor': (.35, .27, .18), 'Map': (.8, .78, .7), 'Olive': (.25, .27, .2), 'Yellow': (.6, .45, .12), 'White': (.8, .8, .76), 'Red': (.5, .08, .06), 'Rubber': (.04, .04, .04), 'AtcPrint': (.55, .54, .47), 'HangarPrint': (.64, .59, .46), 'HangarDeck': (.29, .31, .30)}[mat]
            m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (*col, 1)
        me.materials.append(bpy.data.materials[mat])
        for p in me.polygons: p.use_smooth = mat in ('Snow', 'Radome')
        o = bpy.data.objects.new('Surface_' + mat, me); bpy.context.collection.objects.link(o); objs.append(o)
    return objs

receipt = {}
def export(b: Bld, budget):
    for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o, do_unlink=True)
    objs = build_mesh(b)
    tri = sum(sum(len(f.vertices) - 2 for f in o.data.polygons) for o in objs)
    assert tri <= budget, (b.name, tri, budget)
    out = RT / (b.name + '.glb')
    bpy.ops.export_scene.gltf(filepath=str(out), export_format='GLB', export_yup=True, export_materials='EXPORT', export_normals=True, export_texcoords=True)
    receipt[b.name] = {'props': b.props, 'solids': b.solids, **({'furniture': b.furniture} if b.furniture else {}), **b.meta, 'triangles': tri, 'budget': budget, 'materials': sorted(b.geo.keys()), 'bytes': out.stat().st_size, 'sha256': hashlib.sha256(out.read_bytes()).hexdigest()}
    print('EXPORT', b.name, tri)

F = [0, 0, 1]; BK = [0, 0, -1]; RX = [1, 0, 0]; LX = [-1, 0, 0]
# ------------------------------------------------------------------ buildings
def hangar():
    """Arched hangar, enterable through the 2 m gap the open door leaf leaves (x 0..2 on the front).
    End walls are built in strips under the arch so they can carry real holes (door gap, torn sheet)."""
    b = Bld('hangar'); W, Hh, L = 28.0, 9.0, 30.0; FY = 0.1; hz = L / 2
    prof = b.arch(W, Hh, L, 'galv', segs=18, ribs=7, snow_frac=0.6, ends=False, inner=True)
    b.drift(W / 2 + 0.2, L / 2 + 0.2, h=0.8, out=2.0, seed=3.0, clear=((1.0, hz, 1.8),))
    b.box([0, 0.2, 0], [W + 0.3, 0.5, L + 0.3], 'conc', top=False)   # curb
    r = (W * W / 4 + Hh * Hh) / (2 * Hh); cy = Hh - r
    def top(x): return cy + math.sqrt(max(0.0, r * r - x * x))
    def end_wall(z, out, holes):
        """Strips between x cuts; each strip runs 0 -> arch, minus any hole (xa, xb, ya, yb) inside it."""
        xs = sorted({-W / 2, W / 2, *[h[0] for h in holes], *[h[1] for h in holes]} | {round(-W / 2 + k * W / 12, 3) for k in range(1, 12)})
        for xa, xb in zip(xs[:-1], xs[1:]):
            hs = [h for h in holes if h[0] <= (xa + xb) / 2 <= h[1]]
            spans = [(0.0, None)] if not hs else [(0.0, hs[0][2]), (hs[0][3], None)]
            for ya, yb in spans:
                if yb is not None and yb - ya < 1e-3: continue
                pts = [V(xa, ya, z), V(xb, ya, z), V(xb, yb if yb is not None else top(xb), z), V(xa, yb if yb is not None else top(xa), z)]
                if pts[2][1] <= ya + 1e-3 and pts[3][1] <= ya + 1e-3: continue
                for hn in ([0, 0, out], [0, 0, -out]):
                    zz = z if hn[2] == out else z - out * 0.06
                    q = [V(p_[0], p_[1], zz) for p_ in pts]
                    b.face('Trim' if hn[2] == out else 'TrimIn', q, b.wall_uvs(q, hn, 'galv', Hh, Hh), hn)
    end_wall(hz, 1, [(0.0, 2.0, 0.0, 7.2), (-7.2, 0.0, 0.0, 7.2), (2.0, 9.2, 0.0, 7.2)])   # door leaves fill the last two
    end_wall(-hz, -1, [(-7.5, -6.3, 2.4, 5.2)])   # torn sheet: a real hole, light comes through
    # door leaves: the left one shut, the right one slid back over the wall: a 2 m gap between
    for x0, x1, zz in ((-7.2, 0.0, hz + 0.05), (2.0, 9.2, hz + 0.15)):
        b.box([(x0 + x1) / 2, 3.6, zz], [x1 - x0, 7.2, 0.08], 'galv')
        b.decal(V((x0 + x1) / 2, 3.6, zz + 0.04), F, x1 - x0, 7.2, 'hdoor', 0.01)
    b.box([1.0, 7.45, hz + 0.25], [16.4, 0.5, 0.5], 'olive')     # door header beam
    b.decal(V(-11.0, 1.0, hz), F, 1.0, 2.0, 'door'); b.decal(V(-11.0, 3.0, hz), F, 2.0, 0.38, 'sign_ops')
    b.box([1.0, 8.0, hz + 0.6], [0.5, 0.3, 0.4], 'olive')        # flood lamp
    b.decal(V(0, 1.0, -hz), BK, 1.0, 2.0, 'door')
    for x in (-12.6, 12.6): b.decal(V(x * 0.8, 5.0, -hz), BK, 1.1, 0.9, 'vent')
    b.face('Trim', [V(-8.4, 0.15, -hz - 1.0), V(-7.2, 0.25, -hz - 1.4), V(-6.6, 0.75, -hz - 3.9), V(-7.8, 0.6, -hz - 3.6)], [uvpx(300, 520), uvpx(450, 520), uvpx(450, 860), uvpx(300, 860)], [0, 1, 0])
    for p_, s_ in [((-8.5, 0, hz + 1.6), (1.2, 0.9, 1.0)), ((-8.4, 0.9, hz + 1.6), (1.0, 0.7, 0.8)), ((-6.9, 0, hz + 1.9), (1.0, 0.8, 1.2))]: b.crate(V(*p_), s_)
    b.pallet(V(9.5, 0, hz + 2.0)); b.pallet(V(9.5, 0.14, hz + 2.0), True)
    b.barrel(V(11.5, 0, hz + 1.2)); b.barrel(V(12.3, 0, hz + 1.5)); b.barrel(V(11.9, 0, hz + 2.6), True, 0.7)
    # ---- interior
    b.flat([V(-13.0, FY, hz - 0.1), V(13.0, FY, hz - 0.1), V(13.0, FY, -hz + 0.1), V(-13.0, FY, -hz + 0.1)], 'conc', mat='TrimIn')   # slab (interior response: grime, no sun leak)
    for x in (-13.5, 13.5):   # oil-stained slab margins up to the sheets
        b.flat([V(min(x, x * 0.96), FY - 0.001, hz - 0.1), V(max(x, x * 0.96), FY - 0.001, hz - 0.1), V(max(x, x * 0.96), FY - 0.001, -hz + 0.1), V(min(x, x * 0.96), FY - 0.001, -hz + 0.1)], 'conc')
    # the covered truck: a tarp over a cab and bed, wheels showing under it
    for x0, sz in ((-4.0, (5.2, 2.6, 2.5)), (-0.6, (1.8, 2.1, 2.4))):
        b.box([x0, FY + sz[1] / 2 + 0.35, -3.0], list(sz), 'canvas', top_row='canvas')
    b.box([-4.0, FY + 3.0, -3.0], [5.3, 0.06, 2.6], 'canvas', mat='Snow') if False else None
    for x in (-5.6, -2.6, 0.2):
        for z in (-4.25, -1.75): wheel(b, V(x, FY + 0.5, z), 0.5, 0.32)
    b.solids.append([-6.7, -4.45, 7.0, 2.9])
    # workbench, vice, tool board, engine on a stand, hoist
    b.desk(V(-11.6, FY, 6.0), [3.2, 0.92, 0.9], 'Olive', top='Floor', panel=True)
    b.box([-12.6, FY + 1.02, 5.9], [0.25, 0.18, 0.2], 'conc', mat='Dark')
    b.box([-12.2, FY + 1.9, 6.7], [2.6, 1.2, 0.05], 'conc', mat='Floor')
    for k, x in enumerate((-13.2, -12.7, -12.1, -11.5, -10.9)):
        b.box([x, FY + 1.85 - 0.12 * (k % 2), 6.66], [0.05, 0.6 - 0.15 * (k % 3), 0.04], 'conc', mat='Rubber')
    b.box([-9.0, FY + 0.7, 2.8], [1.0, 0.8, 0.7], 'conc', mat='Olive'); b.box([-9.0, FY + 0.15, 2.8], [1.3, 0.3, 0.9], 'conc', mat='Rubber')
    b.solids.append([-9.6, 2.35, 1.3, 0.9])
    for xx in (-7.6, -5.2):   # A-frame hoist
        b.box([xx, FY + 1.8, 2.0], [0.12, 3.6, 0.12], 'conc', mat='Yellow')
    b.box([-6.4, FY + 3.6, 2.0], [2.6, 0.14, 0.14], 'conc', mat='Yellow')
    # drums, crates, pallets
    for k, (x, z, t) in enumerate(((9.5, -9.0, False), (10.2, -9.2, False), (9.8, -8.4, False), (10.6, -8.6, False), (11.2, -9.0, False), (8.6, -7.0, True))):
        b.barrel(V(x, FY, z), t, 0.9 + k)
    for p_, s_ in (((8.5, FY, 6.5), (1.2, 0.8, 1.0)), ((8.6, FY + 0.8, 6.5), (1.0, 0.7, 0.8)), ((10.2, FY, 6.8), (1.1, 1.0, 1.0))):
        b.crate(V(*p_), s_, snow=False)
    b.solids += [[7.9, 6.0, 1.2, 1.0], [9.65, 6.3, 1.1, 1.0], [8.2, -9.6, 3.4, 1.6]]
    b.pallet(V(9.8, FY, 9.5)); b.pallet(V(11.1, FY, 9.5))
    # lamps on the arch (dead), snow blown in at the gap and under the torn sheet
    for z in (-9.0, 0.0, 9.0):
        for x in (-5.0, 5.0): b.box([x, top(x) - 0.4, z], [0.5, 0.25, 0.5], 'conc', mat='Radome', bottom=True)
    for (cx, cz, rr, hh) in ((1.0, hz - 0.2, 2.2, 0.22), (-6.9, -hz + 0.3, 1.4, 0.16)):
        pts_ = [V(cx + rr * math.cos(a_), FY + 0.005, cz - abs(rr * math.sin(a_)) * (1 if cz > 0 else -1)) for a_ in [k * math.pi / 6 for k in range(7)]]
        for k in range(6): b.face('Snow', [pts_[k], pts_[k + 1], V(cx, FY + hh, cz - 0.6 * (1 if cz > 0 else -1))], None, [0, 1, 0])
    b.props = [p_ for p_ in b.props if abs(p_[0]) > W / 2 or abs(p_[1]) > hz]
    walls = [[-14.2, -hz - 0.15, 28.4, 0.3], [-14.2, hz - 0.15, 14.2, 0.3], [2.0, hz - 0.15, 12.2, 0.3], [-14.2, -hz, 1.2, L], [13.0, -hz, 1.2, L]]
    b.meta = {'floor_y': FY, 'ceiling_y': 8.5, 'half': [13.0, hz - 0.2], 'walls': walls, 'windows': [],
              'doors': {'gap': [1.0, hz, 2.0, 0, 'the gap in the hangar doors', True]},
              'rooms': {'hall': [-13.0, -hz, 26.0, L]}, 'doorways': {}, 'light_radius': 10.0,
              # daylight through the door gap and the torn sheet: [from xyz, aim xyz, cone deg, range] (shadowed: the
              # leaves and the sheet cut the beam to the opening's shape)
              'sun_gaps': [[1.0, 5.0, hz + 1.8, 1.0, 0.0, hz - 8.0, 30.0, 22.0], [-6.9, 4.4, -hz - 1.6, -6.4, 0.0, -hz + 5.5, 26.0, 13.0]],
              'loot': [{'id': 'workbench', 'name': 'Search the workbench', 'pos': [-11.6, FY + 1.05, 5.8]},
                       {'id': 'truck', 'name': 'Search under the tarp', 'pos': [-0.6, FY + 1.3, -1.6]},
                       {'id': 'drums', 'name': 'Check the drums', 'pos': [10.0, FY + 1.0, -8.2]},
                       {'id': 'crates', 'name': 'Search the crates', 'pos': [9.0, FY + 1.2, 6.0]}],
              'reads': [{'id': 'work_order', 'name': 'Read the work order', 'pos': [-10.6, FY + 1.0, 5.7]}]}
    add_boarding_course(b, FY)
    return b
def atc_housing(b, center, size, material, bevel, pitch=0.0):
    """A chamfered equipment shell with an inset upper edge and softer corners."""
    x, y, z = center
    w, h, d = (v / 2 for v in size)
    e = bevel
    sine, cosine = math.sin(pitch), math.cos(pitch)
    def ring(level, inset):
        a, c = w - inset, d - inset
        return [V(x + dx, y + level * cosine - dz * sine, z + level * sine + dz * cosine) for dx, dz in
                ((-a + e, -c), (a - e, -c), (a, -c + e), (a, c - e),
                 (a - e, c), (-a + e, c), (-a, c - e), (-a, -c + e))]
    rings = (ring(-h, 0), ring(h - e, 0), ring(h, e * 0.65))
    for lower, upper in zip(rings, rings[1:]):
        for j in range(8):
            k = (j + 1) % 8
            b.face(material, [lower[j], lower[k], upper[k], upper[j]], None,
                   sub(mul(add(upper[j], upper[k]), 0.5), center))
    b.face(material, rings[-1], None, [0, cosine, sine])
    b.face(material, rings[0], None, [0, -cosine, -sine])


def atc_phone(b, origin, *, wall=False):
    """Direct-line set with a handset in its cradle, hookswitch and wound cord."""
    phone = Bld('phone')
    body = 'Olive' if wall else 'PaperB'
    handset = 'CabSill' if wall else 'Dark'
    atc_housing(phone, V(0, 0.038, 0), (0.164, 0.076, 0.257), body, 0.012)
    atc_housing(phone, V(-0.038, 0.087, 0), (0.041, 0.039, 0.208), handset, 0.009)
    for z in (-0.09, 0.09):
        atc_housing(phone, V(-0.038, 0.064, z), (0.074, 0.035, 0.064), 'Dark', 0.007)
        atc_housing(phone, V(-0.038, 0.099, z), (0.068, 0.053, 0.067), handset, 0.012)
    phone.box([0.038, 0.077, 0.012], [0.067, 0.006, 0.147], 'conc', mat='Dark')
    for row in range(4):
        for column in range(3):
            phone.box([0.02 + column * 0.018, 0.083, -0.036 + row * 0.027],
                      [0.013, 0.009, 0.015], 'conc', mat='Paper')
    # Continuous low-sided tube. The coil follows a U so both plugs return to the set.
    turns, steps = 12, 96
    coil = []
    for i in range(steps + 1):
        t = i / steps
        a = 2 * math.pi * turns * t
        coil.append(V(-0.038 + 0.092 * t, 0.035 + 0.012 * math.sin(a),
                      0.119 + (0.19 if wall else 0.105) * math.sin(math.pi * t) + 0.01 * math.cos(a)))
    rings = []
    for i, pos in enumerate(coil):
        tangent = norm(sub(coil[min(i + 1, steps)], coil[max(i - 1, 0)]))
        right = norm(cross(tangent, [1, 0, 0]))
        up = cross(right, tangent)
        rings.append([add(pos, add(mul(right, 0.0028 * math.cos(j * math.tau / 4)),
                                  mul(up, 0.0028 * math.sin(j * math.tau / 4)))) for j in range(4)])
    for i in range(steps):
        for j in range(4):
            k = (j + 1) % 4
            quad = [rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]]
            phone.face('Rubber', quad, None, sub(mul(add(quad[0], quad[1]), 0.5), coil[i]))
    for material, (verts, faces, uvs) in phone.geo.items():
        points = [add(origin, V(-x, -z, -y) if wall else V(x, y, z)) for x, y, z in verts]
        for face, uv in zip(faces, uvs):
            p = [points[index] for index in face]
            b.face(material, p, uv, cross(sub(p[1], p[0]), sub(p[-1], p[0])))


def atc_print(b, points, tile, normal):
    """Map a panel or document into one quadrant of the printed atlas."""
    u, v = (tile % 2) * 0.5, (1 - tile // 2) * 0.5
    lo, hi = 0.004, 0.496
    b.face('AtcPrint', points, [(u + lo, v + lo), (u + hi, v + lo),
                               (u + hi, v + hi), (u + lo, v + hi)], normal)


def atc_cab_furniture(b, y, blockers):
    # Window-facing duty positions share a return desk for plotting and paperwork.
    for x in (-2.41, -0.55, 1.57):
        b.box([x, y + 0.38, -2.63], [0.13, 0.76, 0.76], 'conc', mat='CabSill')
        b.box([x, y + 0.035, -2.62], [0.18, 0.07, 0.79], 'conc', mat='Dark')
    b.box([-0.42, y + 0.76, -2.62], [4.13, 0.09, 0.91], 'conc', mat='CabSill')
    b.box([-0.42, y + 0.77, -2.16], [4.13, 0.055, 0.035], 'conc', mat='Rubber')
    b.box([-0.42, y + 0.57, -2.99], [3.98, 0.24, 0.15], 'conc', mat='Dark')
    for tile, x in enumerate((-1.66, 0.53)):
        # Keybanks incline toward the operator and sit below the main sightline.
        center = V(x, y + 0.91, -2.81)
        pitch = 0.52
        atc_housing(b, center, [1.37, 0.20, 0.41], 'CabSill', 0.025, pitch)
        def panel(dx, dz, height=0.102):
            return add(center, V(dx, height * math.cos(pitch) - dz * math.sin(pitch),
                                 height * math.sin(pitch) + dz * math.cos(pitch)))
        atc_print(b, [panel(-0.58, 0.16), panel(0.25, 0.16), panel(0.25, -0.16),
                      panel(-0.58, -0.16)], tile, [0, 1, 0.5])
        for j, dx in enumerate((0.35, 0.47, 0.59)):
            p = panel(dx, -0.035)
            b.cyl(p, panel(dx, -0.035, 0.132), 0.031, 8, 'conc', mat='Dark')
            b.cyl(panel(dx, -0.125), panel(dx, -0.125, 0.113), 0.009, 6,
                  'conc', mat='Red' if j == 0 else 'Steel')
        mic_base = V(x + 0.59, y + 0.806, -2.40)
        mic_bend = V(x + 0.57, y + 1.04, -2.45)
        mic_tip = V(x + 0.50, y + 1.15, -2.35)
        b.cyl(mic_base, add(mic_base, V(0, 0.018, 0)), 0.047, 8, 'conc', mat='Dark')
        b.cyl(mic_base, mic_bend, 0.012, 6, 'conc', mat='Rubber')
        b.cyl(mic_bend, mic_tip, 0.012, 6, 'conc', mat='Rubber')
        b.cyl(mic_tip, add(mic_tip, V(-0.034, 0.015, 0.049)), 0.029, 10, 'conc', mat='Dark')
        seat_x = x + 0.06
        atc_housing(b, V(seat_x, y + 0.48, -1.47), (0.48, 0.075, 0.44), 'Rubber', 0.025)
        b.rbox([seat_x, y + 0.745, -1.23], [0.42, 0.45, 0.065], 'Rubber', pitch=-0.1)
        b.cyl(V(seat_x, y + 0.42, -1.48), V(seat_x, y + 0.77, -1.215), 0.019, 8, 'conc', mat='Steel')
        b.cyl(V(seat_x, y + 0.10, -1.47), V(seat_x, y + 0.445, -1.47), 0.034, 10, 'conc', mat='Steel')
        for j in range(5):
            a = j * math.tau / 5
            foot = V(seat_x + 0.23 * math.cos(a), y + 0.06, -1.47 + 0.23 * math.sin(a))
            b.cyl(V(seat_x, y + 0.12, -1.47), foot, 0.017, 6, 'conc', mat='Steel')
            b.box([foot[0], y + 0.036, foot[2]], [0.043, 0.066, 0.035], 'conc', mat='Rubber')
    atc_phone(b, V(-0.57, y + 0.806, -2.65))
    b.box([-2.925, y + 0.77, -0.01], [0.43, 0.085, 3.22], 'conc', mat='CabSill')
    for z in (-1.50, 1.49):
        b.box([-2.925, y + 0.37, z], [0.39, 0.74, 0.095], 'conc', mat='CabSill')
    b.box([-2.706, y + 0.77, -0.01], [0.025, 0.07, 3.22], 'conc', mat='Rubber')
    b.box([-2.97, y + 0.82, 1.12], [0.32, 0.025, 0.37], 'conc', mat='PaperB')
    atc_print(b, [V(-2.825, y + 0.836, 1.29), V(-2.825, y + 0.836, 0.95),
                  V(-3.11, y + 0.836, 0.95), V(-3.11, y + 0.836, 1.29)], 2, [0, 1, 0])
    atc_print(b, [V(-2.82, y + 0.815, -0.47), V(-2.82, y + 0.815, -1.12),
                  V(-3.11, y + 0.815, -1.12), V(-3.11, y + 0.815, -0.47)], 3, [0, 1, 0])
    # Emergency hotline on the solid wall below the glazing by the entrance.
    b.box([2.75, y + 0.635, 3.105], [0.26, 0.34, 0.053], 'conc', mat='Wood')
    atc_phone(b, V(2.75, y + 0.65, 3.079), wall=True)
    for x in (1.37, 1.49):
        b.cyl(V(x, y + 0.859, -2.73), V(x, y + 0.859, -2.56), 0.037, 10, 'conc', mat='Rubber')
        b.cyl(V(x, y + 0.859, -2.77), V(x, y + 0.859, -2.715), 0.045, 10, 'conc', mat='Dark')
        b.cyl(V(x, y + 0.859, -2.771), V(x, y + 0.859, -2.765), 0.03, 10, 'conc', mat='Glass')
    b.box([1.43, y + 0.856, -2.62], [0.09, 0.038, 0.075], 'conc', mat='Dark')
    # Supplemental equipment sits on the wall or on a bracket, below eye level.
    b.cyl(V(-1.6, y + 0.55, 3.138), V(-1.6, y + 0.55, 3.078), 0.155, 16, 'conc', mat='Steel')
    b.cyl(V(-1.6, y + 0.55, 3.078), V(-1.6, y + 0.55, 3.072), 0.129, 16, 'conc', mat='Paper')
    b.rbox([-1.58, y + 0.573, 3.065], [0.012, 0.084, 0.007], 'Dark', roll=-0.57)
    b.box([-0.96, y + 0.56, 3.08], [0.23, 0.07, 0.14], 'conc', mat='Steel')
    b.cyl(V(-0.96, y + 0.77, 2.91), V(-0.96, y + 0.77, 3.06), 0.086, 12, 'conc', mat='Dark')
    b.cyl(V(-0.96, y + 0.77, 2.89), V(-0.96, y + 0.77, 2.913), 0.102, 12, 'conc', mat='Steel')
    b.cyl(V(-0.96, y + 0.77, 2.889), V(-0.96, y + 0.77, 2.895), 0.077, 12, 'conc', mat='Glass')
    b.rbox([-0.96, y + 0.665, 3.02], [0.052, 0.19, 0.06], 'Rubber', pitch=-0.26)
    # Pre-existing locker retains its interaction and stock ID.
    b.furn(V(2.4, y, -2.72), [0.6, 1.5, 0.52], 'Olive', solid=False)
    for dx in (-0.145, 0.145):
        b.box([2.4 + dx, y + 0.78, -2.451], [0.275, 1.42, 0.023], 'conc', mat='CabSill')
        b.box([2.4 + dx + 0.065, y + 0.92, -2.43], [0.021, 0.105, 0.021], 'conc', mat='Steel')
        for n in range(4):
            b.box([2.4 + dx, y + 1.31 + n * 0.025, -2.437], [0.135, 0.008, 0.005], 'conc', mat='Dark')
    for rect, h in (([-2.485, -3.075, 4.13, 0.93], 1.12),
                    ([-3.14, -1.62, 0.42, 3.22], 0.82), ([2.1, -2.98, 0.6, 0.56], 1.5)):
        blockers.append({'rect': rect, 'y0': y, 'y1': y + h})


def atc():
    """W19d: enterable control tower. A steel switchback stair on the +x face (4 flights, 30 deg) climbs to the
    catwalk at 9.2 m; the cab door is on the +x face beside the stair head. The cab is glazed all round (CabGlass:
    clear, casts no shadow, so the sun comes in), with a console along two walls, radios, binoculars, a wind dial,
    the traffic log. The plinth storey stays sealed. Walking surfaces, rails and the cab walls are data
    ('surfaces' / 'blockers' in the manifest) for OutpostTower in Godot."""
    b = Bld('atc'); S, Hb, Hc = 6.0, 8.9, 2.5
    CW = 4.3; C = 6.4; cg = C / 2; y0 = Hb + 0.2; FT = y0        # catwalk half-width, cab width, floor top
    b.box([0, Hb / 2, 0], [S, Hb, S], 'olive', top=False)
    b.box([0, 1.2, 0], [S + 0.12, 2.4, S + 0.12], 'conc', top=False)   # cast plinth storey
    b.box([0, 2.45, 0], [S + 0.2, 0.12, S + 0.2], 'conc')
    b.box([0, -0.2, 0], [S + 0.2, 0.6, S + 0.2], 'conc', top=False)
    b.drift(S / 2 + 0.1, S / 2 + 0.1, h=0.6, out=1.5, seed=7.0, clear=((S / 2 + 1.5, 0.0, 2.2),))
    b.box([0, Hb + 0.1, 0], [2 * CW, 0.2, 2 * CW], 'conc', bottom=True)    # cab floor slab + catwalk
    # Keep the exterior sill clear of the same doorway as the inner face and glass.
    b.box([0, y0 + 0.45, 0], [C, 0.9, C], 'olive', top=False, sides=(True, True, False, True))
    for za, zb in ((-cg, 1.5), (2.5, cg)):
        b.box([cg - 0.03, y0 + 0.45, (za + zb) / 2], [0.06, 0.9, zb - za], 'olive', top=False, sides=(False, False, True, False))
    # sill seen from inside, with the door cut on +x (z 1.5..2.5)
    for n, a0, a1 in ((BK, V(-cg + 0.06, 0, -cg + 0.06), V(cg - 0.06, 0, -cg + 0.06)), (F, V(cg - 0.06, 0, cg - 0.06), V(-cg + 0.06, 0, cg - 0.06)),
                      (LX, V(-cg + 0.06, 0, cg - 0.06), V(-cg + 0.06, 0, -cg + 0.06))):
        inn = mul(n, -1)
        b.face('CabSill', [add(a0, [0, FT, 0]), add(a1, [0, FT, 0]), add(a1, [0, FT + 0.9, 0]), add(a0, [0, FT + 0.9, 0])], None, inn)
    for za, zb in ((-cg + 0.06, 1.5), (2.5, cg - 0.06)):
        b.face('CabSill', [V(cg - 0.06, FT, za), V(cg - 0.06, FT, zb), V(cg - 0.06, FT + 0.9, zb), V(cg - 0.06, FT + 0.9, za)], None, LX)
    for za, zb in ((-cg, 1.5), (2.5, cg)):
        b.box([cg - 0.03, y0 + 0.92, (za + zb) / 2], [0.12, 0.04, zb - za], 'conc', mat='Floor')
    for n, p in [(F, lambda t: V(t, 0, cg)), (BK, lambda t: V(-t, 0, -cg)), (RX, lambda t: V(cg, 0, -t)), (LX, lambda t: V(-cg, 0, t))]:
        a0 = p(-cg); a1 = p(cg)
        if n == RX:   # leave the door bay open (z 1.5..2.5 on +x)
            for (ta, tb) in ((-cg, -2.5), (-1.5, cg)):
                q0 = p(ta); q1 = p(tb)
                b.face('CabGlass', [add(q0, [0, y0 + 0.9, 0]), add(q1, [0, y0 + 0.9, 0]), add(q1, [0, y0 + Hc, 0]), add(q0, [0, y0 + Hc, 0])], None, n)
        else:
            b.face('CabGlass', [add(a0, [0, y0 + 0.9, 0]), add(a1, [0, y0 + 0.9, 0]), add(a1, [0, y0 + Hc, 0]), add(a0, [0, y0 + Hc, 0])], None, n)
        for k in range(5):   # mullions
            t = -cg + C * k / 4; m = p(t); b.box(add(m, [0, y0 + 0.9 + (Hc - 0.9) / 2, 0]), [0.12, Hc - 0.9, 0.12], 'olive', top=False)
    b.box([cg, y0 + 1.05, 2.0], [0.1, 2.1, 1.0], 'olive', top=False) if False else None
    for zz in (1.45, 2.55): b.box([cg, y0 + 1.1, zz], [0.12, 2.2, 0.1], 'olive', top=False)     # door jambs
    b.box([cg, y0 + 2.2, 2.0], [0.14, 0.1, 1.2], 'olive')  # door head
    b.box([cg, y0 + 0.015, 2.0], [0.2, 0.03, 1.0], 'galv')  # low metal threshold
    b.box([0, y0 + Hc + 0.15, 0], [C + 0.9, 0.3, C + 0.9], 'olive', bottom=True)               # roof slab with overhang (underside seen from the cab)
    b.face('CabCeil', [V(-cg, y0 + Hc - 0.001, cg), V(cg, y0 + Hc - 0.001, cg), V(cg, y0 + Hc - 0.001, -cg), V(-cg, y0 + Hc - 0.001, -cg)], None, [0, -1, 0])
    # a real cab ceiling is dark (no reflections in the glass): charcoal acoustic tiles on a T-bar grid, two dead fluorescents
    for k in range(-2, 3):
        b.box([k * 1.28, y0 + Hc - 0.02, 0], [0.04, 0.03, C - 0.1], 'conc', mat='CabSill')
        b.box([0, y0 + Hc - 0.02, k * 1.28], [C - 0.1, 0.03, 0.04], 'conc', mat='CabSill')
    for zz in (-1.28, 1.28):
        b.box([0, y0 + Hc - 0.06, zz], [1.24, 0.07, 0.3], 'conc', mat='CabSill')
        b.box([0, y0 + Hc - 0.098, zz], [1.18, 0.006, 0.24], 'conc', mat='Paper')   # dead diffuser
    b.box([0, y0 + Hc + 0.42, 0], [C + 1.0, 0.24, C + 1.0], 'conc', mat='Snow')
    b.face('Lino', [V(-cg + 0.06, FT + 0.004, cg - 0.06), V(cg - 0.06, FT + 0.004, cg - 0.06), V(cg - 0.06, FT + 0.004, -cg + 0.06), V(-cg + 0.06, FT + 0.004, -cg + 0.06)], None, [0, 1, 0])
    # catwalk rails, open where the stair arrives (+x edge, z 2..3)
    rr = CW - 0.05; RH = FT + 1.05
    for s_ in (-1, 1):
        b.box([0, RH, s_ * rr], [2 * CW, 0.06, 0.06], 'olive', top=False)
    b.box([-rr, RH, 0], [0.06, 0.06, 2 * CW], 'olive', top=False)
    b.box([rr, RH, -1.15], [0.06, 0.06, 6.2], 'olive', top=False)
    b.box([rr, RH, 3.65], [0.06, 0.06, 1.3], 'olive', top=False)
    # Intermediate rails and regularly spaced uprights make the guard continuous.
    for s_ in (-1, 1):
        b.box([0, FT + 0.53, s_ * rr], [2 * CW, 0.045, 0.045], 'olive')
    b.box([-rr, FT + 0.53, 0], [0.045, 0.045, 2 * CW], 'olive')
    for zc, length in ((-1.15, 6.2), (3.65, 1.3)):
        b.box([rr, FT + 0.53, zc], [0.045, 0.045, length], 'olive')
    for t in (-rr, -2.84, -1.42, 0, 1.42, 2.84, rr):
        for s_ in (-1, 1):
            b.box([t, FT + 0.52, s_ * rr], [0.06, 1.05, 0.06], 'olive')
            if s_ < 0 or t <= 1.42 or t >= 3.0:
                b.box([s_ * rr, FT + 0.52, t], [0.06, 1.05, 0.06], 'olive')
    b.box([1.5, y0 + Hc + 2.3, 1.5], [0.12, 4.0, 0.12], 'galv', top=False)   # antenna mast
    b.box([-2.0, y0 + Hc + 0.9, -1.5], [0.08, 1.2, 0.08], 'galv', top=False)
    # ---- steel switchback stair on the +x face: lanes x 4.5..5.5 (A) and 5.6..6.6 (B), flights z -2..2
    LA, LB, Z0, Z1 = (4.5, 5.5), (5.6, 6.6), -2.0, 2.0; NF = 4; rise = FT / NF; NS = 13
    surfaces = []; blockers = []
    for f in range(NF):
        lane = LA if f % 2 == 0 else LB; down = (f % 2 == 0)   # A flights climb toward -z, B toward +z
        ya = f * rise; yb = (f + 1) * rise
        for k in range(NS):
            tt = (k + 0.5) / NS; zc = (Z1 - (Z1 - Z0) * tt) if down else (Z0 + (Z1 - Z0) * tt)
            h = ya + rise * (k + 1) / NS
            b.box([(lane[0] + lane[1]) / 2, h - 0.03, zc], [lane[1] - lane[0], 0.05, (Z1 - Z0) / NS + 0.02], 'galv', top_row='galv')   # grating tread
            edge_z = zc + (Z1 - Z0) / NS * (0.43 if down else -0.43)
            b.box([(lane[0] + lane[1]) / 2, h + 0.003, edge_z], [lane[1] - lane[0] - 0.05, 0.012, 0.035], 'conc', mat='Steel')
        for xs_ in lane:   # stringers
            za, zb = (Z1, Z0) if down else (Z0, Z1)
            b.cyl(V(xs_, ya - 0.05, za), V(xs_, yb - 0.05, zb), 0.05, 4, 'olive')
        xo = lane[1] if lane == LB else lane[0]
        za, zb = (Z1, Z0) if down else (Z0, Z1)
        for rail_h in (0.52, 1.05):
            b.cyl(V(xo, ya + rail_h, za), V(xo, yb + rail_h, zb), 0.026, 8, 'galv')
        for k in range(5):
            t = k / 4
            z = za + (zb - za) * t
            y = ya + (yb - ya) * t
            b.cyl(V(xo, y - 0.06, z), V(xo, y + 1.05, z), 0.027, 8, 'galv')
        surfaces.append({'rect': [lane[0], Z0, lane[1] - lane[0], Z1 - Z0], 'y0': round(ya, 3), 'y1': round(yb, 3), 'axis': 'z', 'dir': -1 if down else 1, 'steps': NS})
        blockers.append({'rect': [xo - 0.05, Z0, 0.1, Z1 - Z0], 'y0': round(ya, 3), 'y1': round(yb + 1.0, 3)})
    blockers.append({'rect': [5.5, Z0, 0.1, Z1 - Z0], 'y0': 0.0, 'y1': round(FT + 1.0, 3)})   # between the lanes
    for L_ in range(1, NF + 1):
        zl = (-3.0, -2.0) if L_ % 2 == 1 else (2.0, 3.0); yl = L_ * rise
        x0_ = 4.3 if L_ == NF else LA[0]
        b.box([(x0_ + LB[1]) / 2, yl - 0.04, (zl[0] + zl[1]) / 2], [LB[1] - x0_, 0.08, 1.0], 'galv', top_row='galv')
        surfaces.append({'rect': [x0_, zl[0], LB[1] - x0_, 1.0], 'y0': round(yl, 3), 'y1': round(yl, 3), 'axis': '', 'dir': 0})
        ze = zl[0] if L_ % 2 == 1 else zl[1]
        b.box([(x0_ + LB[1]) / 2, yl + 0.95, ze], [LB[1] - x0_, 0.05, 0.05], 'olive', top=False)
        b.box([LB[1], yl + 0.95, (zl[0] + zl[1]) / 2], [0.05, 0.05, 1.0], 'olive', top=False)
        b.box([(x0_ + LB[1]) / 2, yl + 0.49, ze], [LB[1] - x0_, 0.045, 0.045], 'galv')
        b.box([LB[1], yl + 0.49, (zl[0] + zl[1]) / 2], [0.045, 0.045, 1.0], 'galv')
        for xx in (x0_, (x0_ + LB[1]) / 2, LB[1]):
            b.cyl(V(xx, yl, ze), V(xx, yl + 0.95, ze), 0.027, 8, 'galv')
        b.box([(x0_ + LB[1]) / 2, yl - 0.12, ze], [LB[1] - x0_, 0.16, 0.12], 'olive')
        b.box([LB[1], yl - 0.12, (zl[0] + zl[1]) / 2], [0.12, 0.16, 1.0], 'olive')
        blockers.append({'rect': [x0_, ze - 0.05, LB[1] - x0_, 0.1], 'y0': round(yl - 0.3, 3), 'y1': round(yl + 1.0, 3)})
        blockers.append({'rect': [LB[1] - 0.05, zl[0], 0.1, 1.0], 'y0': round(yl - 0.3, 3), 'y1': round(yl + 1.0, 3)})
        if L_ < NF: blockers.append({'rect': [LA[0] - 0.05, zl[0], 0.1, 1.0], 'y0': round(yl - 0.3, 3), 'y1': round(yl + 1.0, 3)})
        for xx in (x0_, LB[1]):
            b.box([xx, yl / 2, ze], [0.1, yl, 0.1], 'olive', top=False)   # posts to the ground
    blockers.append({'rect': [LA[0] - 0.05, Z0, 0.1, Z1 - Z0], 'y0': 0.0, 'y1': round(FT + 1.0, 3)})   # inner side of lane A (air over the plinth)
    # catwalk + cab
    surfaces.append({'rect': [-CW, -CW, 2 * CW, 2 * CW], 'y0': round(FT, 3), 'y1': round(FT, 3), 'axis': '', 'dir': 0})
    blockers += [{'rect': [-CW, -CW - 0.05, 2 * CW, 0.1], 'y0': FT - 0.3, 'y1': FT + 1.1}, {'rect': [-CW, CW - 0.05, 2 * CW, 0.1], 'y0': FT - 0.3, 'y1': FT + 1.1},
                 {'rect': [-CW - 0.05, -CW, 0.1, 2 * CW], 'y0': FT - 0.3, 'y1': FT + 1.1}, {'rect': [CW - 0.05, -CW, 0.1, CW + 2.0], 'y0': FT - 0.3, 'y1': FT + 1.1},
                 {'rect': [CW - 0.05, 3.0, 0.1, CW - 3.0], 'y0': FT - 0.3, 'y1': FT + 1.1},
                 # cab walls (door bay open on +x, z 1.5..2.5)
                 {'rect': [-cg - 0.06, -cg - 0.06, C + 0.12, 0.12], 'y0': FT - 0.3, 'y1': FT + Hc}, {'rect': [-cg - 0.06, cg - 0.06, C + 0.12, 0.12], 'y0': FT - 0.3, 'y1': FT + Hc},
                 {'rect': [-cg - 0.06, -cg, 0.12, C], 'y0': FT - 0.3, 'y1': FT + Hc},
                 {'rect': [cg - 0.06, -cg, 0.12, 1.5 + cg], 'y0': FT - 0.3, 'y1': FT + Hc}, {'rect': [cg - 0.06, 2.5, 0.12, cg - 2.5], 'y0': FT - 0.3, 'y1': FT + Hc}]
    atc_cab_furniture(b, FT, blockers)
    import random as _r
    rr_ = _r.Random(23)
    for k in range(7):
        x = rr_.uniform(-2.6, 2.4); z = rr_.uniform(-1.8, 2.6); a = rr_.uniform(0, math.pi)
        dx, dz = math.cos(a) * 0.13, math.sin(a) * 0.13; ex, ez = -math.sin(a) * 0.09, math.cos(a) * 0.09
        b.face('Paper' if k % 2 else 'PaperB', [V(x - dx - ex, FT + 0.008, z - dz - ez), V(x + dx - ex, FT + 0.008, z + dz - ez), V(x + dx + ex, FT + 0.008, z + dz + ez), V(x - dx + ex, FT + 0.008, z - dz + ez)], None, [0, 1, 0])
    sp = [V(cg - 0.05, FT + 0.006, 1.5), V(cg - 0.5, FT + 0.04, 1.7), V(cg - 0.7, FT + 0.02, 2.1), V(cg - 0.45, FT + 0.05, 2.4), V(cg - 0.05, FT + 0.006, 2.5)]
    for k in range(len(sp) - 1): b.face('Snow', [sp[k], sp[k + 1], V(cg - 0.3, FT + 0.06, 2.0)], None, [0, 1, 0])
    b.decal(V(0, 1.0, S / 2), F, 1.0, 2.0, 'door'); b.decal(V(0, 2.5, S / 2), F, 2.4, 0.45, 'sign_ops')
    for y in (4.2, 6.8):
        for n, c in [(F, V(0, y, S / 2)), (LX, V(-S / 2, y, 0)), (BK, V(0, y, -S / 2))]: b.decal(c, n, 1.0, 1.0, 'window')
    b.meta = {'tower': True, 'floor_top': round(FT, 3), 'cab': [-cg, -cg, C, C], 'cab_ceiling': round(FT + Hc, 3), 'base': [-S / 2 - 0.1, -S / 2 - 0.1, S + 0.2, S + 0.2],
              'surfaces': surfaces, 'blockers': blockers,
              'loot': [{'id': 'atc_console', 'name': 'Search the console', 'pos': [-1.66, FT + 0.9, -2.20]},
                       {'id': 'atc_locker', 'name': 'Open the locker', 'pos': [2.4, FT + 1.0, -2.40]}],
              'reads': [{'id': 'traffic_log', 'name': 'Read the traffic log', 'pos': [-2.84, FT + 0.86, 1.12]}]}
    return b
def hq():
    """Enterable HQ / ops building. Floor 0.35 m up on its foundation, ceiling 3.1 m.
    Rooms: CO office (x < -7) | operations room (|x| < 7, front double doors) | stores (x > 7, rear door).
    Unboarded windows are real holes (Godot puts breakable, boardable Openings in them); boarded ones stay solid."""
    b = Bld('hq'); L, D, E, Rr = 28.0, 14.0, 3.4, 1.6; hx, hz = L / 2, D / 2; FY = 0.35
    doors = {'front': (-1.0, 1.0), 'rear': (7.5, 8.5), 'side': (-0.5, 0.5)}
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.5, walls=False, clear=((0, 0, hz + 0.1, 0) if False else (0.0, hz, 2.2), (8.0, -hz, 1.5), (-hx, 0.0, 1.5)))
    xs = [-12, -9, -6, -3.2, 3.2, 6, 9, 12]
    def boarded(c): return int(abs(c[0] * 7.31 + c[2] * 3.17 + c[1] * 1.73) * 10) % 3 == 0
    wins = []; walls = []
    def side(axis, c, out, u0, u1, wlist, door=None):
        holes = []
        for u, n in wlist:
            cc = V(u, 1.75, c) if axis == 'x' else V(c, 1.75, u)
            if boarded(cc): b.decal(cc, n, 1.0, 1.0, 'window')
            else:
                holes.append((u - 0.5, u + 0.5, 1.25, 2.25)); bo = b.board; b.board = False; b.window_dressing(cc, n, 1.0, 1.0); b.board = bo
                yaw = {(0, 0, 1): 0, (0, 0, -1): 180, (1, 0, 0): 90, (-1, 0, 0): -90}[tuple(int(v) for v in n)]
                wins.append([round(cc[0], 3), round(cc[1] - FY + 0.0, 3), round(cc[2] - mul(n, 0.1)[2] if axis == 'x' else cc[2], 3) if False else round(cc[2], 3), yaw])
        if door: holes.append((door[0], door[1], 0.0, FY + 2.2))
        walls.extend(b.thick_wall(axis, c, 1 if c > 0 else -1, u0, u1, 0.0, E, holes, 'ply'))
    side('x', hz, 1, -hx, hx, [(x, F) for x in xs], doors['front'])
    side('x', -hz, -1, -hx, hx, [(-x, BK) for x in xs], doors['rear'])
    side('z', hx, 1, -hz, hz, [(-3.5, RX), (3.5, RX)])
    side('z', -hx, -1, -hz, hz, [(-3.5, LX), (3.5, LX)], doors['side'])
    # thresholds / trims at the doors (exterior)
    b.decal(V(0, 2.75, hz), F, 3.2, 0.6, 'sign_ops')
    b.box([0, 3.05, hz + 0.9], [3.6, 0.16, 1.8], 'olive'); b.box([0, 3.22, hz + 0.9], [3.7, 0.16, 1.9], 'conc', mat='Snow')
    b.box([0, 0.17, hz + 0.9], [3.4, 0.34, 1.8], 'conc')   # step up to the floor
    b.box([8, 0.17, -hz - 0.6], [1.6, 0.34, 1.0], 'conc'); b.box([-hx - 0.6, 0.17, 0], [1.0, 0.34, 1.6], 'conc')
    # floor / ceiling
    b.face('Lino', [V(-hx + 0.2, FY, hz - 0.2), V(hx - 0.2, FY, hz - 0.2), V(hx - 0.2, FY, -hz + 0.2), V(-hx + 0.2, FY, -hz + 0.2)], None, [0, 1, 0])
    for (xa, xb) in ((-1.0, 1.0), (7.5, 8.5)):
        pass
    b.face('Lino', [V(-1.0, FY, hz), V(1.0, FY, hz), V(1.0, FY, hz - 0.2), V(-1.0, FY, hz - 0.2)], None, [0, 1, 0])
    b.face('Lino', [V(7.5, FY, -hz + 0.2), V(8.5, FY, -hz + 0.2), V(8.5, FY, -hz), V(7.5, FY, -hz)], None, [0, 1, 0])
    b.face('Lino', [V(-hx, FY, 0.5), V(-hx + 0.2, FY, 0.5), V(-hx + 0.2, FY, -0.5), V(-hx, FY, -0.5)], None, [0, 1, 0])
    b.face('Interior', [V(-hx, 3.1, hz), V(hx, 3.1, hz), V(hx, 3.1, -hz), V(-hx, 3.1, -hz)], None, [0, -1, 0])
    # partitions (doorways near the back so the front reads as one ops room)
    walls.extend(b.partition('z', -7.0, -hz + 0.2, hz - 0.2, (-4.2, -3.0)))
    walls.extend(b.partition('z', 7.0, -hz + 0.2, hz - 0.2, (-4.2, -3.0)))
    # --- operations room
    b.desk(V(0, FY, -0.6), [3.2, 0.86, 1.6], 'Olive', top='Interior', panel=False)          # map table
    b.face('Map', [V(-1.4, FY + 0.87, 0.1), V(1.4, FY + 0.87, 0.1), V(1.4, FY + 0.87, -1.3), V(-1.4, FY + 0.87, -1.3)], [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 0])
    b.desk(V(-2.2, FY, -6.4), [3.6, 0.78, 0.8], 'Olive', top='Wood')                       # radio desk
    for x, sz in ((-3.3, (0.8, 0.45, 0.5)), (-2.2, (0.9, 0.55, 0.5)), (-1.1, (0.6, 0.35, 0.45))):
        b.box([x, FY + 0.8 + sz[1] / 2, -6.45], list(sz), 'conc', mat='Olive')
        b.face('Dark', [V(x - sz[0] * 0.4, FY + 0.86, -6.19), V(x + sz[0] * 0.4, FY + 0.86, -6.19), V(x + sz[0] * 0.4, FY + 0.78 + sz[1] * 0.9, -6.19), V(x - sz[0] * 0.4, FY + 0.78 + sz[1] * 0.9, -6.19)], None, [0, 0, 1])
    b.face('Map', [V(2.0, FY + 1.0, -hz + 0.21), V(5.2, FY + 1.0, -hz + 0.21), V(5.2, FY + 2.6, -hz + 0.21), V(2.0, FY + 2.6, -hz + 0.21)], [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 0, 1])   # wall map
    b.chair(V(-2.6, FY, -5.5), 0.2); b.chair(V(-1.2, FY, -5.4), -0.3); b.chair(V(1.6, FY, 0.9), 2.6, fallen=True); b.chair(V(-1.6, FY, 0.7), 3.0)
    for z in (-6.2, -5.4): b.furn(V(6.35, FY, z), [0.5, 1.3, 0.7], 'Olive')                # filing cabinets
    b.desk(V(5.6, FY, 5.9), [1.8, 0.9, 0.7], 'Olive', top='Wood')                            # duty desk by the door
    b.chair(V(5.6, FY, 5.2), 3.14)
    # --- CO office
    b.desk(V(-10.5, FY, 3.0), [1.8, 0.78, 0.9], 'Olive', top='Wood')
    b.chair(V(-10.5, FY, 3.8), 3.14)
    b.furn(V(-13.3, FY, 5.6), [0.6, 1.3, 0.8], 'Olive')
    b.furn(V(-12.0, FY, -5.6), [2.0, 0.45, 0.85], 'Olive', top='Interior')                  # cot
    b.furn(V(-8.0, FY, -6.3), [0.8, 0.7, 0.6], 'Dark')                                      # strongbox
    # --- stores
    for x0 in (8.2, 10.4, 12.6):
        for k in range(4):
            b.box([x0, FY + 0.15 + k * 0.5, 5.9], [1.8, 0.04, 0.55], 'conc', mat='Olive')
        for xx in (x0 - 0.88, x0 + 0.88): b.box([xx, FY + 0.95, 5.9], [0.05, 1.9, 0.55], 'conc', mat='Olive')
        b.solids.append([round(x0 - 0.9, 3), 5.62, 1.8, 0.56])
    for x0 in (11.0, 13.2):
        for k in range(4): b.box([13.35, FY + 0.15 + k * 0.5, x0 - 12.0 + 0.0 if False else (-1.0 if x0 == 11.0 else 1.4)], [0.55, 0.04, 1.8], 'conc', mat='Olive')
    b.solids.append([13.07, -1.9, 0.56, 1.8]); b.solids.append([13.07, 0.5, 0.56, 1.8])
    b.crate(V(9.5, FY, -1.0), (1.1, 0.7, 0.9), snow=False); b.crate(V(9.6, FY + 0.7, -1.0), (0.8, 0.5, 0.6), snow=False); b.crate(V(10.8, FY, -5.0), (1.2, 0.8, 1.0), snow=False)
    b.solids.append([8.95, -1.45, 1.1, 0.9]); b.solids.append([10.2, -5.5, 1.2, 1.0])
    b.props = [p_ for p_ in b.props if abs(p_[0]) > hx or abs(p_[1]) > hz]   # inside items use 'solids'
    # institutional dressing: skirting + dado rail on every inner wall run, ceiling light boxes, notice boards,
    # paper litter, snow blown in under the office's side door
    def runs():
        yield ('x', hz - 0.2, -1, -hx + 0.2, -7.06, ()); yield ('x', hz - 0.2, -1, -6.94, 6.94, ((-1.0, 1.0),)); yield ('x', hz - 0.2, -1, 7.06, hx - 0.2, ())
        yield ('x', -hz + 0.2, 1, -hx + 0.2, -7.06, ()); yield ('x', -hz + 0.2, 1, -6.94, 6.94, ()); yield ('x', -hz + 0.2, 1, 7.06, hx - 0.2, ((7.5, 8.5),))
        yield ('z', hx - 0.2, -1, -hz + 0.2, hz - 0.2, ()); yield ('z', -hx + 0.2, 1, -hz + 0.2, hz - 0.2, ((-0.5, 0.5),))
        for xp in (-7.0, 7.0):
            for sg in (-1, 1): yield ('z', xp + sg * 0.06, sg, -hz + 0.2, hz - 0.2, ((-4.2, -3.0),))
    for axis, c, inw, u0, u1, gaps in runs():
        cuts = [u0] + [g for gg in gaps for g in gg] + [u1]
        for k in range(0, len(cuts), 2):
            a_, b_ = cuts[k], cuts[k + 1]
            if b_ - a_ < 0.05: continue
            for yy, hh_, th in ((FY + 0.06, 0.12, 0.025), (FY + 1.2, 0.05, 0.02)):
                cc = V((a_ + b_) / 2, yy, c + inw * th / 2) if axis == 'x' else V(c + inw * th / 2, yy, (a_ + b_) / 2)
                sz = [b_ - a_, hh_, th] if axis == 'x' else [th, hh_, b_ - a_]
                b.box(cc, sz, 'conc', mat='Olive', top=True)
    b.joists(-hx + 0.2, hx - 0.2, -hz + 0.2, hz - 0.2, 3.1)   # W19g: exposed joists
    for x in (-10.5, -3.5, 3.5, 10.5):
        for z in (-3.0, 3.0): b.troffer(x + 0.7, 3.1 - 0.2, z)
    b.box([-4.5, FY + 1.6, -hz + 0.22], [1.6, 1.0, 0.03], 'conc', mat='Wood')             # cork notice board
    for k, (dx, dy) in enumerate(((-0.5, 0.2), (0.1, 0.25), (0.45, -0.15), (-0.2, -0.25))):
        b.face('White', [V(-4.5 + dx - 0.15, FY + 1.6 + dy - 0.2, -hz + 0.24), V(-4.5 + dx + 0.15, FY + 1.6 + dy - 0.2, -hz + 0.24), V(-4.5 + dx + 0.15, FY + 1.6 + dy + 0.2, -hz + 0.24), V(-4.5 + dx - 0.15, FY + 1.6 + dy + 0.2, -hz + 0.24)], None, [0, 0, 1])
    import random as _r
    rr = _r.Random(77)
    for k in range(26):   # dropped paperwork (dim aged paper: bright white sheets read as UI blobs on a dark floor)
        x = rr.uniform(-6.0, 6.0) if k < 18 else rr.uniform(-13.5, -7.5); z = rr.uniform(-6.5, 6.0); a = rr.uniform(0, math.pi)
        sc = rr.uniform(0.7, 1.05)
        if k % 3 == 2: continue   # fewer: 26 sheets carpeted the ops room
        dx, dz = math.cos(a) * 0.15 * sc, math.sin(a) * 0.15 * sc; ex, ez = -math.sin(a) * 0.105 * sc, math.cos(a) * 0.105 * sc
        b.face('Paper' if k % 2 else 'PaperB', [V(x - dx - ex, FY + 0.005, z - dz - ez), V(x + dx - ex, FY + 0.005, z + dz - ez), V(x + dx + ex, FY + 0.005, z + dz + ez), V(x - dx + ex, FY + 0.005, z - dz + ez)], None, [0, 1, 0])
    # W19g clutter + accents: desks worked at until the end, the CO's rug, the stores half-emptied
    b.scatter(rr, (-3.8, -6.6, -0.6, -6.2), FY + 0.78, 4, ('mug', 'paper', 'paper', 'book'))
    b.scatter(rr, (-1.3, -1.3, 1.3, 0.0), FY + 0.87, 4, ('mug', 'paper', 'tin', 'books'))
    b.scatter(rr, (4.9, 5.7, 6.3, 6.1), FY + 0.9, 4, ('books', 'mug', 'lamp', 'paper'))
    b.scatter(rr, (-11.2, 2.7, -9.8, 3.3), FY + 0.78, 4, ('bottle', 'mug', 'books', 'paper'))
    b.face('Rug', [V(-11.9, FY + 0.004, 2.0), V(-9.1, FY + 0.004, 2.0), V(-9.1, FY + 0.004, 4.4), V(-11.9, FY + 0.004, 4.4)], [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 0])
    for x0 in (8.2, 10.4, 12.6):
        for k in range(4):
            if rr.random() < 0.8: b.scatter(rr, (x0 - 0.75, 5.75, x0 + 0.75, 6.05), FY + 0.17 + k * 0.5, rr.randint(1, 3), ('box', 'tin', 'box', 'tin', 'rag'))
    b.scatter(rr, (8.0, -6.5, 13.0, 4.8), FY, 6, ('tin_down', 'box', 'rag', 'paper'))
    b.extinguisher(1.7, FY + 0.35, hz - 0.2, BK); b.extinguisher(-7.15, FY + 0.35, 2.0, LX)
    # spindrift under the office's side door: a low tongue, not a sheet
    sp = [V(-hx + 0.2, FY + 0.005, -0.55), V(-hx + 0.75, FY + 0.06, -0.35), V(-hx + 1.15, FY + 0.03, 0.05), V(-hx + 0.7, FY + 0.07, 0.4), V(-hx + 0.2, FY + 0.005, 0.55)]
    cc_ = V(-hx + 0.55, FY + 0.09, 0.0)
    for k in range(len(sp) - 1): b.face('Snow', [sp[k], sp[k + 1], cc_], None, [0, 1, 0])
    # exterior dressing kept from the shell version
    b.cyl(V(-8, 4.0, -2.5), V(-8, 6.4, -2.5), 0.18, 8, 'galv'); b.box([-8, 6.5, -2.5], [0.6, 0.06, 0.6], 'galv')
    b.box([6, 4.6, -1.5], [1.2, 0.6, 1.2], 'galv')
    for x in (-13.2, 13.2): b.box([x, 0.6, hz + 0.5], [1.0, 1.2, 0.6], 'olive')
    b.crate(V(-4.2, 0, hz + 1.0), (1.2, 0.8, 0.9)); b.crate(V(-4.0, 0.8, hz + 1.0), (0.9, 0.6, 0.7)); b.pallet(V(4.5, 0, hz + 1.4))
    b.meta = {'floor_y': FY, 'ceiling_y': 3.1, 'half': [hx, hz], 'walls': [[round(v, 3) for v in r] for r in walls], 'windows': wins,
              'doors': {'front': [0.0, hz, 2.0, 0], 'rear': [8.0, -hz, 1.0, 180], 'side': [-hx, 0.0, 1.0, -90]},
              'rooms': {'office': [-hx, -hz, 7.0, D], 'ops': [-7.0, -hz, 14.0, D], 'stores': [7.0, -hz, 7.0, D]},
              'doorways': {'office': [-7.0, -3.6, 'ops'], 'stores': [7.0, -3.6, 'ops']}, 'light_radius': 6.0,
              'loot': [{'id': 'radio_desk', 'name': 'Search radio desk', 'pos': [-2.2, FY + 0.9, -6.0]},
                       {'id': 'duty_desk', 'name': 'Search duty desk', 'pos': [5.6, FY + 0.95, 5.5]},
                       {'id': 'co_desk', 'name': "Search the CO's desk", 'pos': [-10.5, FY + 0.85, 2.5]},
                       {'id': 'strongbox', 'name': 'Open strongbox', 'pos': [-8.0, FY + 0.75, -5.9]},
                       {'id': 'stores_a', 'name': 'Search stores shelving', 'pos': [10.4, FY + 1.2, 5.6]},
                       {'id': 'stores_b', 'name': 'Search crates', 'pos': [9.6, FY + 1.3, -1.0]}],
              'reads': [{'id': 'ops_log', 'name': 'Read the ops log', 'pos': [-1.1, FY + 1.0, -6.1]}, {'id': 'wall_map', 'name': 'Study the wall map', 'pos': [3.6, FY + 1.8, -6.6]}]}
    return b
def garage():
    """W19j: enterable motor pool (18 x 14, 5 m eaves). Bay 1 holds the camp's olive pickup (vehicle kit, placed by
    Outpost); bay 2 an engine on a stand under the chain hoist. Workbench and shadow board along the back wall,
    parts shelving, drums, tyres, compressor. The east roll-up door jammed half open (a walk-in gap), a man door."""
    b = Bld('garage'); L, D, E, Rr = 18.0, 14.0, 5.0, 1.3; hx, hz = L / 2, D / 2; FY = 0.12
    b.gable(L, D, E, Rr, 'olive', 'galv', over=0.4, walls=False, clear=((4.3, hz, 4.0), (8.2, hz, 1.4)))
    wins = []; walls = []
    def side(axis, c, out, u0, u1, wl, holes):
        hs = list(holes)
        for u, n in wl:
            cc = V(u, 3.2, c) if axis == 'x' else V(c, 3.2, u)
            hs.append((u - 0.5, u + 0.5, 2.7, 3.7)); bo = b.board; b.board = False; b.window_dressing(cc, n, 1.0, 1.0); b.board = bo
            yaw = {(0, 0, 1): 0, (0, 0, -1): 180, (1, 0, 0): 90, (-1, 0, 0): -90}[tuple(int(v) for v in n)]
            wins.append([round(cc[0], 3), round(3.2 - FY, 3), round(cc[2], 3), yaw])
        walls.extend(b.thick_wall(axis, c, out, u0, u1, 0.0, E, hs, 'olive', t=0.18, in_y=(FY, E - 0.05)))
    side('x', hz, 1, -hx, hx, [], [(2.4, 6.2, 0.0, 2.15), (7.7, 8.7, 0.0, 2.1)])
    side('x', -hz, -1, -hx, hx, [], [])
    side('z', hx, 1, -hz, hz, [(z, RX) for z in (-4.0, 0.0, 4.0)], [])
    side('z', -hx, -1, -hz, hz, [], [])
    # outside: the shut west roll-up door, the jammed east one (curtain hanging to 2.15 m), signs, apron, barrels
    b.decal(V(-4.3, 2.0, hz), F, 3.8, 4.0, 'rollup', 0.04)
    b.decal(V(4.3, 3.15, hz), F, 3.8, 1.9, 'rollup', 0.04)
    b.box([4.3, 2.12, hz + 0.05], [3.9, 0.08, 0.12], 'olive')                 # bottom bar of the jammed curtain
    for x in (-4.3, 4.3): b.box([x, 4.15, hz + 0.12], [4.2, 0.3, 0.25], 'olive')
    b.decal(V(0, 4.5, hz), F, 3.0, 0.55, 'sign_motor')
    for x, z, t in ((-8.0, hz + 1.0, False), (-7.3, hz + 1.1, False), (-7.7, hz + 1.8, False), (5.5, hz + 3.6, True)): b.barrel(V(x, 0, z), t, 1.1)
    b.crate(V(-1.0, 0.12, hz + 4.2), (1.1, 0.6, 0.8))
    b.box([0, 0.06, hz + 2.5], [16, 0.12, 5.0], 'conc')
    for x in (-8.5, 8.5): b.box([x, 0.5, hz + 0.3], [0.25, 1.0, 0.25], 'olive')
    for z in (-4, 0, 4): b.decal(V(-hx, 3.2, -z), LX, 1.0, 1.0, 'vent')
    # floor: oil-stained concrete, painted bay lines, a drain
    b.face('ConcFloor', [V(-hx + 0.18, FY, hz - 0.18), V(hx - 0.18, FY, hz - 0.18), V(hx - 0.18, FY, -hz + 0.18), V(-hx + 0.18, FY, -hz + 0.18)], None, [0, 1, 0])
    for (a_, b_) in ((2.4, 6.2), (7.7, 8.7)): b.face('ConcFloor', [V(a_, FY, hz), V(b_, FY, hz), V(b_, FY, hz - 0.18), V(a_, FY, hz - 0.18)], None, [0, 1, 0])
    for x in (-8.2, -0.4, 0.4, 8.2):
        if abs(x) < 1: b.box([x, FY + 0.003, 0.5], [0.1, 0.006, 11.5], 'conc', mat='Yellow')
    import random as _r
    rr = _r.Random(53)
    for (x, z, r_) in ((-4.3, 1.2, 1.1), (-3.6, -1.5, 0.7), (4.6, 0.4, 1.3), (5.4, -2.6, 0.6), (-6.8, -5.4, 0.8)):   # oil stains
        pts = [V(x + math.cos(a) * r_ * rr.uniform(0.6, 1.0), FY + 0.004, z + math.sin(a) * r_ * rr.uniform(0.6, 1.0) * 0.8) for a in [k * math.pi / 5 for k in range(10)]]
        b.face('Oil', pts, None, [0, 1, 0])
    b.box([0.0, FY + 0.004, -1.0], [0.6, 0.008, 0.6], 'conc', mat='Dark')   # drain grate
    # the roof's underside and the gable ends seen from inside (the shell is single-sided), worn grey paint
    for sz in (-1, 1):
        q = [V(-hx, E, sz * hz), V(hx, E, sz * hz), V(hx, E + Rr, 0), V(-hx, E + Rr, 0)]
        b.face('CabSill', [add(p_, [0, -0.02, 0]) for p_ in q], None, [0, -1, -sz * Rr / hz])
    for sx in (-1, 1):
        b.face('CabSill', [V(sx * (hx - 0.18), E - 0.05, -hz), V(sx * (hx - 0.18), E - 0.05, hz), V(sx * (hx - 0.18), E + Rr - 0.03, 0)], None, [-sx, 0, 0])
    b.solids.append([-5.35, -2.2, 2.1, 5.6])   # the pickup in bay 1 (Outpost places the kit model)
    # roof: steel trusses every 3 m, chain hoist over bay 2, hanging shop lamps
    for x in (-6.0, -3.0, 0.0, 3.0, 6.0):
        b.box([x, E - 0.12, 0], [0.12, 0.2, D - 0.4], 'conc', mat='Steel', top=False, bottom=True)
        for s in (-1, 1): b.rbox(V(x, E + Rr * 0.5 - 0.1, s * hz * 0.5), [0.1, 0.12, hz * 1.02], 'Steel', 0.0, s * math.atan(Rr / hz))
        b.box([x, E + Rr * 0.5 - 0.15, 0], [0.08, Rr - 0.1, 0.08], 'conc', mat='Steel')
    b.box([4.3, E - 0.35, 0], [0.2, 0.25, D - 0.6], 'conc', mat='Yellow', top=False, bottom=True)   # hoist beam
    b.box([4.3, E - 0.6, 0.4], [0.3, 0.3, 0.25], 'conc', mat='Yellow')
    for k in range(8): b.box([4.3, E - 0.8 - k * 0.22, 0.4], [0.04, 0.2, 0.06 if k % 2 else 0.02], 'conc', mat='Dark')
    b.box([4.3, E - 2.65, 0.4], [0.06, 0.18, 0.06], 'conc', mat='Dark')
    for x in (-4.3, 4.3, 0.0):
        for z in (-3.0, 3.0):
            b.box([x, E - 1.4, z], [0.02, 2.6, 0.02], 'conc', mat='Dark', top=False)
            b.box([x, E - 2.78, z], [0.36, 0.14, 0.36], 'conc', mat='Olive', bottom=False)   # enamel shade (dark: the grey cylinders read as boxes)
            b.box([x, E - 2.86, z], [0.12, 0.03, 0.12], 'conc', mat='Paper')
    # bay 2: engine on a stand under the hoist, tyres stacked, a creeper, a trolley jack
    b.furn(V(4.3, FY, 0.4), [0.9, 0.5, 0.6], 'Dark', solid=True)
    b.box([4.3, FY + 0.9, 0.4], [1.0, 0.75, 0.75], 'conc', mat='Olive')            # block
    for x in (3.95, 4.3, 4.65): b.box([x, FY + 1.35, 0.4], [0.18, 0.18, 0.7], 'conc', mat='Steel')   # rocker covers
    for k in range(5): b.cyl(V(7.6, FY + k * 0.26, -3.6), V(7.6, FY + k * 0.26 + 0.25, -3.6), 0.48, 14, 'conc', mat='Rubber')
    b.solids.append([7.1, -4.1, 1.0, 1.0])
    b.rbox(V(5.6, FY + 0.08, 2.4), [0.45, 0.06, 1.0], 'Red', 0.3)
    b.rbox(V(2.8, FY + 0.15, 1.6), [0.35, 0.2, 0.9], 'Red', -0.4)
    # back wall: workbench, vise, shadow board with tool outlines, parts shelving, compressor, drums
    b.desk(V(-1.5, FY, -hz + 0.6), [6.0, 0.9, 0.85], 'Olive', top='Wood', panel=False)
    b.box([-3.8, FY + 1.0, -hz + 0.45], [0.25, 0.18, 0.18], 'conc', mat='Steel')
    b.box([-1.5, FY + 1.75, -hz + 0.2], [5.0, 1.2, 0.03], 'conc', mat='Wood')            # shadow board
    for k in range(14):
        x = -3.8 + k * 0.34; ln = rr.uniform(0.18, 0.42)
        if rr.random() < 0.55:
            b.face('Dark', [V(x - 0.04, FY + 1.6 - ln / 2, -hz + 0.218), V(x + 0.04, FY + 1.6 - ln / 2, -hz + 0.218), V(x + 0.04, FY + 1.6 + ln / 2, -hz + 0.218), V(x - 0.04, FY + 1.6 + ln / 2, -hz + 0.218)], None, F)   # outline, tool gone
        else:
            b.box([x, FY + 1.6, -hz + 0.25], [0.05, ln, 0.04], 'conc', mat=rr.choice(('Red', 'Steel', 'Yellow')))
    b.scatter(rr, (-4.2, -hz + 0.35, 1.2, -hz + 0.9), FY + 0.9, 9, ('tin', 'rag', 'box', 'bottle', 'tin', 'paper'))
    for x0 in (-8.2, -6.4):
        for k in range(4): b.box([x0, FY + 0.3 + k * 0.55, -hz + 0.55], [1.6, 0.04, 0.6], 'conc', mat='Steel')
        for xx in (x0 - 0.78, x0 + 0.78): b.box([xx, FY + 1.1, -hz + 0.55], [0.05, 2.2, 0.6], 'conc', mat='Steel', top=False)
        for k in range(4): b.scatter(rr, (x0 - 0.7, -hz + 0.35, x0 + 0.7, -hz + 0.75), FY + 0.32 + k * 0.55, rr.randint(1, 3), ('box', 'tin', 'box'))
        b.solids.append([round(x0 - 0.82, 3), round(-hz + 0.22, 3), 1.64, 0.68])
    b.furn(V(3.4, FY, -hz + 0.6), [1.2, 0.8, 0.6], 'Red', solid=True)                  # compressor
    b.cyl(V(3.4, FY + 0.95, -hz + 0.6), V(3.4, FY + 0.8, -hz + 0.6), 0.2, 10, 'conc', mat='Dark')
    for (x, z, t) in ((7.6, -5.8, False), (8.3, -5.6, False), (7.9, -4.9, False), (6.6, -1.4, True)):
        if t: b.cyl(V(x - 0.45, FY + 0.3, z), V(x + 0.45, FY + 0.3, z), 0.3, 10, 'conc', mat='Olive')
        else: b.cyl(V(x, FY, z), V(x, FY + 0.9, z), 0.3, 10, 'conc', mat='Olive')
    for x in (-8.4, -8.0): b.box([x, FY + 0.24, 3.2], [0.32, 0.48, 0.16], 'conc', mat='Olive')     # jerry cans
    b.extinguisher(7.3, FY + 0.35, hz - 0.18, BK); b.extinguisher(-hx + 0.18, FY + 0.35, -2.0, RX)
    b.scatter(rr, (-8.0, -3.0, 8.0, 5.5), FY, 10, ('rag', 'tin_down', 'paper', 'bottle'))
    b.props = [p_ for p_ in b.props if abs(p_[0]) > hx or abs(p_[1]) > hz]
    b.meta = {'floor_y': FY, 'ceiling_y': E, 'half': [hx, hz], 'walls': [[round(v, 3) for v in r] for r in walls], 'windows': wins,
              'doors': {'bay': [4.3, hz, 3.8, 0, 'the jammed roll-up door', True], 'front': [8.2, hz, 1.0, 0, 'the side door']},
              'rooms': {'shop': [-hx, -hz, L, D]}, 'doorways': {}, 'light_radius': 7.0, 'probe_top': E + Rr + 0.1,
              'vehicle': {'kind': 'pickup_shop', 'pos': [-4.3, FY, 0.6], 'yaw': -90.0},
              'loot': [{'id': 'garage_bench', 'name': 'Search the workbench', 'pos': [-1.5, FY + 1.0, -hz + 0.7]},
                       {'id': 'garage_shelves', 'name': 'Search the parts shelves', 'pos': [-7.3, FY + 1.1, -hz + 0.8]},
                       {'id': 'garage_truck', 'name': 'Search the pickup', 'pos': [-4.3, FY + 1.1, 1.8]}],
              'reads': [{'id': 'garage_board', 'name': 'Read the job board', 'pos': [0.6, FY + 1.75, -hz + 0.3]}]}
    return b
def gen():
    b = Bld('gen'); L, D, E, Rr = 8.0, 8.0, 2.9, 0.7
    b.gable(L, D, E, Rr, 'olive', 'galv', over=0.3)
    b.decal(V(0, 1.0, D / 2), F, 2.0, 2.0, 'dbl')
    for x in (-2.6, 2.6): b.decal(V(x, 1.6, D / 2), F, 1.1, 0.9, 'vent')
    for z in (-2, 2): b.decal(V(L / 2, 1.6, z), RX, 1.1, 0.9, 'vent'); b.decal(V(-L / 2, 1.6, z), LX, 1.1, 0.9, 'vent')
    b.cyl(V(2.0, 2.6, -1.0), V(2.0, 5.2, -1.0), 0.16, 8, 'galv'); b.cyl(V(2.0, 5.2, -1.0), V(2.0, 5.3, -1.0), 0.24, 8, 'galv')   # exhaust
    b.cyl(V(-L / 2 - 1.6, 0.9, -1.5), V(-L / 2 - 1.6, 0.9, 1.5), 0.85, 10, 'olive')   # day tank on legs
    b.box([-L / 2 - 1.6, 0.25, 0], [1.4, 0.5, 2.6], 'conc')
    return b
def barracks(name):
    b = Bld(name); L, D, E, Rr = 20.0, 8.0, 2.9, 1.3
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.45)
    b.decal(V(0, 1.0, D / 2), F, 1.0, 2.0, 'door'); b.decal(V(0, 2.45, D / 2), F, 2.2, 0.42, 'sign_bar')
    b.box([0, 2.62, D / 2 + 0.55], [1.8, 0.12, 1.1], 'olive'); b.box([0, 0.1, D / 2 + 0.55], [1.6, 0.3, 1.1], 'conc')
    xs = [-8, -5.5, -3, 3, 5.5, 8]
    b.windows(1.6, xs, D / 2, F, 0.9, 0.9); b.windows(1.6, [-8, -5.5, -3, 0, 3, 5.5, 8], -D / 2, BK, 0.9, 0.9)
    b.decal(V(L / 2, 1.0, 0), RX, 1.0, 2.0, 'door'); b.decal(V(-L / 2, 1.0, 0), LX, 1.0, 2.0, 'door')
    b.cyl(V(5, 3.6, -1.2), V(5, 5.4, -1.2), 0.14, 8, 'galv')
    return b
def barracks_room(name):
    """Enterable barracks (bar1): one bunk room. 8 two-tier bunks along the back wall, footlockers, a pot-belly
    stove (lit by the player: Stove/FireSource in Godot) under the roof flue, lockers between the front windows,
    a table, a drying line. Front door + east end door are real; the west end door stays a painted decal."""
    b = Bld(name); L, D, E, Rr = 20.0, 8.0, 2.9, 1.3; hx, hz = L / 2, D / 2; FY = 0.3; CEIL = 2.6
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.45, walls=False, clear=((0.0, hz, 1.5), (hx, 0.0, 1.5)))
    def boarded(c): return int(abs(c[0] * 7.31 + c[2] * 3.17 + c[1] * 1.73) * 10) % 3 == 0
    wins = []; walls = []
    def side(axis, c, out, u0, u1, wlist, door=None):
        holes = []
        for u, n in wlist:
            cc = V(u, 1.6, c) if axis == 'x' else V(c, 1.6, u)
            if boarded(cc): b.decal(cc, n, 0.9, 0.9, 'window')
            else:
                holes.append((u - 0.45, u + 0.45, 1.15, 2.05)); bo = b.board; b.board = False; b.window_dressing(cc, n, 0.9, 0.9); b.board = bo
                yaw = {(0, 0, 1): 0, (0, 0, -1): 180, (1, 0, 0): 90, (-1, 0, 0): -90}[tuple(int(v) for v in n)]
                wins.append([round(cc[0], 3), round(1.6 - FY, 3), round(cc[2], 3), yaw])
        if door: holes.append((door[0], door[1], 0.0, FY + 2.1))
        walls.extend(b.thick_wall(axis, c, out, u0, u1, 0.0, E, holes, 'ply', t=0.18, in_y=(FY, CEIL)))
    xs = [-8, -5.5, -3, 3, 5.5, 8]
    side('x', hz, 1, -hx, hx, [(x, F) for x in xs], (-0.5, 0.5))
    side('x', -hz, -1, -hx, hx, [(x, BK) for x in [-8, -5.5, -3, 0, 3, 5.5, 8]])
    side('z', hx, 1, -hz, hz, [], (-0.5, 0.5))
    side('z', -hx, -1, -hz, hz, [])
    b.decal(V(-hx, 1.0, 0), LX, 1.0, 2.0, 'door'); b.decal(V(0, 2.45, hz), F, 2.2, 0.42, 'sign_bar')
    b.box([0, 2.62, hz + 0.55], [1.8, 0.12, 1.1], 'olive'); b.box([0, 0.15, hz + 0.55], [1.6, 0.3, 1.1], 'conc'); b.box([hx + 0.55, 0.15, 0], [1.1, 0.3, 1.6], 'conc')
    b.face('Floor', [V(-hx + 0.18, FY, hz - 0.18), V(hx - 0.18, FY, hz - 0.18), V(hx - 0.18, FY, -hz + 0.18), V(-hx + 0.18, FY, -hz + 0.18)], None, [0, 1, 0])
    b.face('Floor', [V(-0.5, FY, hz), V(0.5, FY, hz), V(0.5, FY, hz - 0.18), V(-0.5, FY, hz - 0.18)], None, [0, 1, 0])
    b.face('Floor', [V(hx - 0.18, FY, 0.5), V(hx, FY, 0.5), V(hx, FY, -0.5), V(hx - 0.18, FY, -0.5)], None, [0, 1, 0])
    b.face('Interior', [V(-hx, CEIL, hz), V(hx, CEIL, hz), V(hx, CEIL, -hz), V(-hx, CEIL, -hz)], None, [0, -1, 0])
    # bunks: two-tier steel frames, mattresses, a few blankets thrown back; footlockers at their feet
    rr = __import__('random').Random(19)
    for x in (-8.6, -6.7, -4.8, -2.9, 2.9, 4.8, 6.7, 8.6):
        z0, z1 = -hz + 0.25, -hz + 2.25
        for sx in (-0.42, 0.42):
            for zz in (z0 + 0.03, z1 - 0.03): b.box([x + sx, FY + 0.85, zz], [0.05, 1.7, 0.05], 'conc', mat='Olive', top=False)
        for hh in (0.38, 1.38):
            b.box([x, FY + hh, (z0 + z1) / 2], [0.9, 0.05, 2.0], 'conc', mat='Olive')
            b.box([x, FY + hh + 0.09, (z0 + z1) / 2], [0.82, 0.12, 1.9], 'canvas', top_row='canvas')
            if rr.random() < 0.65: b.rbox(V(x + rr.uniform(-0.1, 0.1), FY + hh + 0.17, z1 - 0.6 - rr.uniform(0, 0.3)), [0.86, 0.05, 0.7], rr.choice(('Red', 'Olive', 'Olive', 'Blue')), rr.uniform(-0.2, 0.2))   # blanket
        b.box([x, FY + 0.22, z1 + 0.3], [0.7, 0.44, 0.4], 'conc', mat='Wood')   # footlocker (pine, W19g)
        b.solids.append([round(x - 0.47, 3), round(z0, 3), 0.94, round(z1 - z0 + 0.52, 3)])
    # stove plinth (the stove itself is the shared Stove model in Godot) and a drying line over it
    b.box([0, FY + 0.03, -2.6], [1.3, 0.06, 1.3], 'conc')
    for x in (-1.6, 1.6): b.box([x, FY + 1.1, -2.6], [0.04, 2.2, 0.04], 'conc', mat='Olive', top=False)
    b.box([0, FY + 2.2, -2.6], [3.2, 0.02, 0.02], 'conc', mat='Olive', top=False)
    for k, x in enumerate((-1.2, -0.6, 0.3, 0.9)):
        b.face('White' if k % 2 else 'Olive', [V(x - 0.22, FY + 1.65, -2.6), V(x + 0.22, FY + 1.65, -2.6), V(x + 0.22, FY + 2.19, -2.6), V(x - 0.22, FY + 2.19, -2.6)], None, [0, 0, 1])
        b.face('White' if k % 2 else 'Olive', [V(x - 0.22, FY + 1.65, -2.6), V(x + 0.22, FY + 1.65, -2.6), V(x + 0.22, FY + 2.19, -2.6), V(x - 0.22, FY + 2.19, -2.6)], None, [0, 0, -1])
    # lockers in pairs between the front windows; a table with chairs
    for x in (-4.25, 4.25, -9.3, 9.3):
        for dx in (-0.27, 0.27):
            b.box([x + dx, FY + 0.9, hz - 0.45], [0.5, 1.8, 0.5], 'conc', mat='Olive')
            b.box([x + dx, FY + 1.5, hz - 0.69], [0.3, 0.12, 0.02], 'conc', mat='Dark')   # vents
        b.solids.append([round(x - 0.55, 3), round(hz - 0.72, 3), 1.1, 0.55])
    b.utility_table(V(-6.5, FY, 0.6), [1.8, 0.76, 0.9], 'barracks')
    b.chair(V(-6.5, FY, 1.3), 3.14); b.chair(V(-7.7, FY, 0.6), 1.57, fallen=True)
    for k in range(12):   # dropped kit: papers, a playing-card spill
        x = rr.uniform(-9.0, 9.0); z = rr.uniform(-1.2, 3.0); a = rr.uniform(0, math.pi)
        dx, dz = math.cos(a) * 0.12, math.sin(a) * 0.12; ex, ez = -math.sin(a) * 0.08, math.cos(a) * 0.08
        b.face('Paper' if k % 2 else 'PaperB', [V(x - dx - ex, FY + 0.005, z - dz - ez), V(x + dx - ex, FY + 0.005, z + dz - ez), V(x + dx + ex, FY + 0.005, z + dz + ez), V(x - dx + ex, FY + 0.005, z - dz + ez)], None, [0, 1, 0])
    b.joists(-hx + 0.18, hx - 0.18, -hz + 0.18, hz - 0.18, CEIL)   # W19g
    for x in (-5.0, 5.0): b.troffer(x, CEIL - 0.2, 0.5)
    # skirting / dado
    for axis, c, inw, u0, u1, gaps in (('x', hz - 0.18, -1, -hx + 0.18, hx - 0.18, ((-0.5, 0.5),)), ('x', -hz + 0.18, 1, -hx + 0.18, hx - 0.18, ()),
                                       ('z', hx - 0.18, -1, -hz + 0.18, hz - 0.18, ((-0.5, 0.5),)), ('z', -hx + 0.18, 1, -hz + 0.18, hz - 0.18, ())):
        cuts = [u0] + [g for gg in gaps for g in gg] + [u1]
        for k in range(0, len(cuts), 2):
            a_, b_ = cuts[k], cuts[k + 1]
            for yy, hh_, th in ((FY + 0.06, 0.12, 0.025), (FY + 1.1, 0.05, 0.02)):
                cc = V((a_ + b_) / 2, yy, c + inw * th / 2) if axis == 'x' else V(c + inw * th / 2, yy, (a_ + b_) / 2)
                b.box(cc, [b_ - a_, hh_, th] if axis == 'x' else [th, hh_, b_ - a_], 'conc', mat='Olive')
    # W19g clutter + accents: a card game left on the table, kit by the bunks, an extinguisher by the door
    b.scatter(rr, (-7.2, 0.3, -5.8, 0.9), FY + 0.76, 5, ('paper', 'mug', 'tin', 'mug', 'bottle'))
    b.item(rr, -6.0, FY + 0.76, 0.85, 'lamp')
    for x in (-8.6, -4.8, 2.9, 6.7):
        b.scatter(rr, (x - 0.35, -hz + 2.6, x + 0.35, -hz + 2.9), FY + 0.44, 2, ('book', 'mug', 'rag', 'tin'))
    b.scatter(rr, (-9.0, -1.0, 9.0, 2.8), FY, 8, ('tin_down', 'rag', 'book', 'paper', 'mug'))
    b.extinguisher(1.0, FY + 0.35, hz - 0.18, BK)
    b.props = [p_ for p_ in b.props if abs(p_[0]) > hx or abs(p_[1]) > hz]
    b.meta = {'floor_y': FY, 'ceiling_y': CEIL, 'half': [hx, hz], 'walls': [[round(v, 3) for v in r] for r in walls], 'windows': wins,
              'doors': {'front': [0.0, hz, 1.0, 0, 'the barracks door'], 'east': [hx, 0.0, 1.0, 90, 'the end door']},
              'rooms': {'bunks': [-hx, -hz, L, D]}, 'doorways': {}, 'light_radius': 5.0,
              'stove': {'kind': 'pot_belly', 'pos': [0.0, FY + 0.06, -2.6], 'chimney': [0.0, E + Rr + 0.9, -2.6], 'yaw': 0.0},
              'loot': [{'id': 'locker_a', 'name': 'Search locker', 'pos': [-4.25, FY + 1.2, hz - 0.7]},
                       {'id': 'locker_b', 'name': 'Search locker', 'pos': [4.25, FY + 1.2, hz - 0.7]},
                       {'id': 'locker_c', 'name': 'Search locker', 'pos': [-9.3, FY + 1.2, hz - 0.7]},
                       {'id': 'footlockers', 'name': 'Search footlockers', 'pos': [-2.9, FY + 0.5, -hz + 2.55]}],
              'reads': [{'id': 'bunk_letter', 'name': 'Read the letter on the bunk', 'pos': [6.7, FY + 1.6, -hz + 1.3]}]}
    return b
def barracks_nco(name):
    """W19h: enterable barracks B (bar2). NCO room (west, behind a stud wall), bunk bay (middle, pot-belly stove),
    rec room (east: ping-pong table, couch, TV, card table, dartboard). The rec room's end door was barricaded with
    mattresses - dragged half aside. Front door + east end door are real."""
    b = Bld(name); L, D, E, Rr = 20.0, 8.0, 2.9, 1.3; hx, hz = L / 2, D / 2; FY = 0.3; CEIL = 2.6
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.45, walls=False, clear=((0.0, hz, 1.5), (hx, 0.0, 1.5)))
    def boarded(c): return int(abs(c[0] * 5.13 + c[2] * 2.71 + c[1] * 1.37) * 10) % 3 == 0
    wins = []; walls = []
    def side(axis, c, out, u0, u1, wlist, door=None):
        holes = []
        for u, n in wlist:
            cc = V(u, 1.6, c) if axis == 'x' else V(c, 1.6, u)
            if boarded(cc): b.decal(cc, n, 0.9, 0.9, 'window')
            else:
                holes.append((u - 0.45, u + 0.45, 1.15, 2.05)); bo = b.board; b.board = False; b.window_dressing(cc, n, 0.9, 0.9); b.board = bo
                yaw = {(0, 0, 1): 0, (0, 0, -1): 180, (1, 0, 0): 90, (-1, 0, 0): -90}[tuple(int(v) for v in n)]
                wins.append([round(cc[0], 3), round(1.6 - FY, 3), round(cc[2], 3), yaw])
        if door: holes.append((door[0], door[1], 0.0, FY + 2.1))
        walls.extend(b.thick_wall(axis, c, out, u0, u1, 0.0, E, holes, 'ply', t=0.18, in_y=(FY, CEIL)))
    side('x', hz, 1, -hx, hx, [(x, F) for x in (-8.0, -6.5, -3.0, 3.0, 6.5, 8.5)], (-0.5, 0.5))
    side('x', -hz, -1, -hx, hx, [(x, BK) for x in (-8.0, -6.5, -3.5, 3.5, 6.5, 8.0)])
    side('z', hx, 1, -hz, hz, [], (-0.5, 0.5))
    side('z', -hx, -1, -hz, hz, [(1.0, LX)])
    b.decal(V(0, 2.45, hz), F, 2.2, 0.42, 'sign_bar')
    b.box([0, 2.62, hz + 0.55], [1.8, 0.12, 1.1], 'olive'); b.box([0, 0.15, hz + 0.55], [1.6, 0.3, 1.1], 'conc'); b.box([hx + 0.55, 0.15, 0], [1.1, 0.3, 1.6], 'conc')
    b.face('Floor', [V(-hx + 0.18, FY, hz - 0.18), V(hx - 0.18, FY, hz - 0.18), V(hx - 0.18, FY, -hz + 0.18), V(-hx + 0.18, FY, -hz + 0.18)], None, [0, 1, 0])
    b.face('Floor', [V(-0.5, FY, hz), V(0.5, FY, hz), V(0.5, FY, hz - 0.18), V(-0.5, FY, hz - 0.18)], None, [0, 1, 0])
    b.face('Floor', [V(hx - 0.18, FY, 0.5), V(hx, FY, 0.5), V(hx, FY, -0.5), V(hx - 0.18, FY, -0.5)], None, [0, 1, 0])
    b.face('Interior', [V(-hx, CEIL, hz), V(hx, CEIL, hz), V(hx, CEIL, -hz), V(-hx, CEIL, -hz)], None, [0, -1, 0])
    b.joists(-hx + 0.18, hx - 0.18, -hz + 0.18, hz - 0.18, CEIL)
    for x in (-7.5, 0.0, 7.5): b.troffer(x, CEIL - 0.2, 0.3)
    walls.extend(b.partition('z', -5.0, -hz + 0.18, hz - 0.18, (1.2, 2.2), y0=FY, y1=CEIL))
    walls.extend(b.partition('z', 5.0, -hz + 0.18, hz - 0.18, (1.2, 2.2), y0=FY, y1=CEIL))
    rr = __import__('random').Random(29)
    # ---- bunk bay: four two-tier bunks either side of the stove, footlockers, a drying line
    for x in (-3.9, -2.0, 2.0, 3.9):
        z0, z1 = -hz + 0.25, -hz + 2.25
        for sx in (-0.42, 0.42):
            for zz in (z0 + 0.03, z1 - 0.03): b.box([x + sx, FY + 0.85, zz], [0.05, 1.7, 0.05], 'conc', mat='Olive', top=False)
        for hh in (0.38, 1.38):
            b.box([x, FY + hh, (z0 + z1) / 2], [0.9, 0.05, 2.0], 'conc', mat='Olive')
            b.box([x, FY + hh + 0.09, (z0 + z1) / 2], [0.82, 0.12, 1.9], 'canvas', top_row='canvas')
            if rr.random() < 0.7: b.rbox(V(x + rr.uniform(-0.1, 0.1), FY + hh + 0.17, z1 - 0.6 - rr.uniform(0, 0.3)), [0.86, 0.05, 0.7], rr.choice(('Red', 'Olive', 'Blue')), rr.uniform(-0.25, 0.25))
        b.box([x, FY + 0.22, z1 + 0.3], [0.7, 0.44, 0.4], 'conc', mat='Wood')
        b.solids.append([round(x - 0.47, 3), round(z0, 3), 0.94, round(z1 - z0 + 0.52, 3)])
    b.box([0, FY + 0.03, -2.6], [1.3, 0.06, 1.3], 'conc')
    for x in (-1.5, 1.5): b.box([x, FY + 1.1, -1.2], [0.04, 2.2, 0.04], 'conc', mat='Olive', top=False)
    b.box([0, FY + 2.2, -1.2], [3.0, 0.02, 0.02], 'conc', mat='Olive', top=False)
    for k, x in enumerate((-1.0, -0.3, 0.6)):
        for nz in ((0, 0, 1), (0, 0, -1)):
            b.face(('Red', 'White', 'Olive')[k], [V(x - 0.2, FY + 1.7, -1.2), V(x + 0.2, FY + 1.7, -1.2), V(x + 0.2, FY + 2.19, -1.2), V(x - 0.2, FY + 2.19, -1.2)], None, list(nz))
    for x in (-4.0, 4.0):   # lockers on the front wall
        for dx in (-0.27, 0.27):
            b.box([x + dx, FY + 0.9, hz - 0.45], [0.5, 1.8, 0.5], 'conc', mat='Olive')
            b.box([x + dx, FY + 1.5, hz - 0.69], [0.3, 0.12, 0.02], 'conc', mat='Dark')
        b.solids.append([round(x - 0.55, 3), round(hz - 0.72, 3), 1.1, 0.55])
    b.extinguisher(1.2, FY + 0.35, hz - 0.18, BK)
    # ---- NCO room (x < -5): a single cot, desk, locker, rug, photos; the sergeant kept it neat until the end
    b.furn(V(-8.6, FY, -2.6), [0.85, 0.42, 2.0], 'Olive')
    b.box([-8.6, FY + 0.5, -2.6], [0.8, 0.12, 1.9], 'canvas', top_row='canvas')
    b.rbox(V(-8.6, FY + 0.58, -2.3), [0.84, 0.05, 1.2], 'Red', 0.05)
    b.desk(V(-6.2, FY, -3.25), [1.4, 0.76, 0.7], 'Olive', top='Wood')
    b.chair(V(-6.2, FY, -2.6), 3.14)
    b.scatter(rr, (-6.8, -3.5, -5.6, -3.0), FY + 0.76, 4, ('paper', 'mug', 'books', 'paper'))
    b.item(rr, -5.7, FY + 0.76, -3.4, 'lamp')
    b.furn(V(-9.5, FY, 2.9), [0.55, 1.8, 0.5], 'Olive')   # locker
    b.box([-7.6, FY + 0.22, 3.4], [0.7, 0.44, 0.4], 'conc', mat='Wood')   # footlocker
    b.face('Rug', [V(-9.0, FY + 0.004, -1.2), V(-6.4, FY + 0.004, -1.2), V(-6.4, FY + 0.004, 0.9), V(-9.0, FY + 0.004, 0.9)], [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 0])
    for k, (x, y) in enumerate(((-7.0, 1.7), (-6.6, 1.75), (-6.25, 1.65))):   # photos pinned above the desk
        b.face('Paper' if k % 2 else 'PaperB', [V(x - 0.1, FY + y - 0.13, -hz + 0.185), V(x + 0.1, FY + y - 0.13, -hz + 0.185), V(x + 0.1, FY + y + 0.13, -hz + 0.185), V(x - 0.1, FY + y + 0.13, -hz + 0.185)], None, F)
    b.box([-8.0, FY + 1.5, -hz + 0.2], [0.5, 0.65, 0.02], 'conc', mat='Wood'); b.face('White', [V(-8.2, FY + 1.22, -hz + 0.215), V(-7.8, FY + 1.22, -hz + 0.215), V(-7.8, FY + 1.75, -hz + 0.215), V(-8.2, FY + 1.75, -hz + 0.215)], None, F)   # calendar
    # ---- rec room (x > 5): ping-pong table, couch, TV on a crate, card table, dartboard, beer cases, a barricade
    b.desk(V(7.4, FY, -1.6), [2.7, 0.76, 1.5], 'Olive', top='Felt', panel=False)
    b.box([7.4, FY + 0.86, -1.6], [0.02, 0.15, 1.5], 'conc', mat='White', top=False)   # the net
    b.box([7.4, FY + 0.785, -1.6], [2.7, 0.006, 0.02], 'conc', mat='White')            # centre line
    for (x, z) in ((6.6, -1.0), (8.2, -2.1)): b.rbox(V(x, FY + 0.77, z), [0.15, 0.015, 0.25], 'Red', rr.uniform(0, 3))   # bats
    b.furn(V(9.3, FY, 2.6), [0.9, 0.42, 2.2], 'Blue')                     # couch seat
    b.box([9.7, FY + 0.65, 2.6], [0.2, 0.5, 2.2], 'conc', mat='Blue')      # back
    for z in (1.45, 3.75): b.box([9.3, FY + 0.55, z], [0.9, 0.28, 0.16], 'conc', mat='Blue')
    b.box([6.0, FY + 0.25, 2.9], [0.7, 0.5, 0.5], 'ply', top_row='ply')    # crate
    b.box([6.0, FY + 0.72, 2.9], [0.55, 0.44, 0.45], 'conc', mat='Dark')   # TV
    b.face('Glass', [V(6.27, FY + 0.56, 2.7), V(6.27, FY + 0.56, 3.1), V(6.27, FY + 0.88, 3.1), V(6.27, FY + 0.88, 2.7)], None, RX)
    b.solids.append([5.65, 2.65, 0.7, 0.5])
    b.utility_table(V(7.6, FY, 2.3), [1.0, 0.72, 1.0], 'compact')   # card table
    b.chair(V(7.6, FY, 1.6), 0.0); b.chair(V(8.3, FY, 2.3), -1.57); b.chair(V(6.9, FY, 2.4), 1.2, fallen=True)
    for k in range(6):   # the hand that was being played
        b.item(rr, 7.6 + rr.uniform(-0.35, 0.35), FY + 0.72, 2.3 + rr.uniform(-0.35, 0.35), 'paper' if k < 4 else 'mug')
    b.cyl(V(5.065, FY + 1.55, -2.9), V(5.09, FY + 1.55, -2.9), 0.22, 12, 'conc', mat='Red')   # dartboard on the stud wall
    b.cyl(V(5.09, FY + 1.55, -2.9), V(5.095, FY + 1.55, -2.9), 0.12, 10, 'conc', mat='White')
    for x in (5.6, 5.9): b.box([x, FY + 0.15, -3.3], [0.28, 0.3, 0.4], 'conc', mat='PaperB')   # beer cases
    b.scatter(rr, (5.4, -3.6, 9.6, -0.4), FY, 5, ('bottle', 'tin_down', 'paper', 'bottle'))
    b.rbox(V(hx - 0.45, FY + 0.9, -1.1), [0.12, 1.8, 0.85], 'canvas' if False else 'Olive', 0.0, 0.0, -0.18)   # mattress against the wall
    b.rbox(V(hx - 0.9, FY + 0.06, 1.3), [0.85, 0.12, 1.9], 'Olive', 0.5)                                       # one dragged off the door
    b.face('Blood', [V(hx - 1.6, FY + 0.004, 0.2), V(hx - 0.3, FY + 0.004, -0.2), V(hx - 0.3, FY + 0.004, 0.25), V(hx - 1.6, FY + 0.004, 0.55)], None, [0, 1, 0])
    b.extinguisher(5.15, FY + 0.35, -2.5, RX)
    b.scatter(rr, (-4.5, -1.0, 4.5, 3.0), FY, 7, ('tin_down', 'rag', 'book', 'paper', 'mug'))
    b.props = [p_ for p_ in b.props if abs(p_[0]) > hx or abs(p_[1]) > hz]
    b.meta = {'floor_y': FY, 'ceiling_y': CEIL, 'half': [hx, hz], 'walls': [[round(v, 3) for v in r] for r in walls], 'windows': wins,
              'doors': {'front': [0.0, hz, 1.0, 0, 'the barracks door'], 'east': [hx, 0.0, 1.0, 90, 'the rec room door']},
              'rooms': {'nco': [-hx, -hz, hx - 5.0, D], 'bunks': [-5.0, -hz, 10.0, D], 'rec': [5.0, -hz, hx - 5.0, D]},
              'doorways': {'nco': [-5.0, 1.7, 'bunks'], 'rec': [5.0, 1.7, 'bunks']}, 'light_radius': 5.0,
              'stove': {'kind': 'pot_belly', 'pos': [0.0, FY + 0.06, -2.6], 'chimney': [0.0, E + Rr + 0.9, -2.6], 'yaw': 0.0},
              'loot': [{'id': 'bar2_nco_desk', 'name': 'Search the sergeant\'s desk', 'pos': [-6.2, FY + 0.9, -3.2]},
                       {'id': 'bar2_nco_locker', 'name': 'Search locker', 'pos': [-9.5, FY + 1.2, 2.6]},
                       {'id': 'bar2_lockers', 'name': 'Search lockers', 'pos': [-4.0, FY + 1.2, hz - 0.7]},
                       {'id': 'bar2_footlockers', 'name': 'Search footlockers', 'pos': [2.0, FY + 0.5, -hz + 2.55]},
                       {'id': 'bar2_rec', 'name': 'Search the rec room', 'pos': [6.0, FY + 0.6, 2.4]}],
              'reads': [{'id': 'bar2_log', 'name': 'Read the sergeant\'s notebook', 'pos': [-6.4, FY + 0.85, -3.3]}]}
    return b
def mess():
    """W19e: enterable mess hall. Front: the dining hall (long tables + benches, the serving line along the kitchen
    wall, cots of the GREEN cold-injury overflow along the west end, a table barricade shoved off the doors, a
    pot-belly heater in the east corner). Back: the kitchen (range under a hood + flue, prep tables, pot rack, sinks,
    pantry shelving with tins and cases). The front double doors and the kitchen back door are real."""
    b = Bld('mess'); L, D, E, Rr = 16.0, 14.0, 3.1, 1.6; hx, hz = L / 2, D / 2; FY = 0.3; CEIL = 2.85; PZ = -2.4
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.45, walls=False, clear=((-3.0, hz, 2.6), (3.0, -hz, 1.5)))
    def boarded(c): return int(abs(c[0] * 7.31 + c[2] * 3.17 + c[1] * 1.73) * 10) % 3 == 0
    wins = []; walls = []
    def side(axis, c, out, u0, u1, wlist, door=None):
        holes = []
        for u, n in wlist:
            cc = V(u, 1.6, c) if axis == 'x' else V(c, 1.6, u)
            if boarded(cc): b.decal(cc, n, 0.9, 0.9, 'window')
            else:
                holes.append((u - 0.45, u + 0.45, 1.15, 2.05)); bo = b.board; b.board = False; b.window_dressing(cc, n, 0.9, 0.9); b.board = bo
                yaw = {(0, 0, 1): 0, (0, 0, -1): 180, (1, 0, 0): 90, (-1, 0, 0): -90}[tuple(int(v) for v in n)]
                wins.append([round(cc[0], 3), round(1.6 - FY, 3), round(cc[2], 3), yaw])
        if door: holes.append((door[0], door[1], 0.0, FY + 2.1))
        walls.extend(b.thick_wall(axis, c, out, u0, u1, 0.0, E, holes, 'ply', t=0.18, in_y=(FY, CEIL)))
    side('x', hz, 1, -hx, hx, [(x, F) for x in (-6.5, 1.0, 4.0, 6.5)], (-4.0, -2.0))
    side('x', -hz, -1, -hx, hx, [(x, BK) for x in (-6.0, -1.0, 6.0)], (2.5, 3.5))
    side('z', hx, 1, -hz, hz, [(2.0, RX)])
    side('z', -hx, -1, -hz, hz, [(0.6, LX), (4.2, LX)])
    b.decal(V(hx, 2.2, -4.6), RX, 1.1, 0.9, 'vent')
    b.box([-3.0, 2.62, hz + 0.55], [2.8, 0.12, 1.1], 'olive'); b.box([-3.0, 0.15, hz + 0.55], [2.6, 0.3, 1.1], 'conc'); b.box([3.0, 0.15, -hz - 0.55], [1.6, 0.3, 1.1], 'conc')
    b.box([hx + 0.8, 0.9, -4.6], [1.2, 1.8, 2.4], 'olive')   # refuse box by the kitchen end
    b.barrel(V(hx + 0.9, 0, -2.4)); b.barrel(V(hx + 1.6, 0, -2.0), True, 2.0)
    # floor, sills, ceiling
    b.face('Lino', [V(-hx + 0.18, FY, hz - 0.18), V(hx - 0.18, FY, hz - 0.18), V(hx - 0.18, FY, -hz + 0.18), V(-hx + 0.18, FY, -hz + 0.18)], None, [0, 1, 0])
    b.face('Lino', [V(-4.0, FY, hz), V(-2.0, FY, hz), V(-2.0, FY, hz - 0.18), V(-4.0, FY, hz - 0.18)], None, [0, 1, 0])
    b.face('Lino', [V(2.5, FY, -hz + 0.18), V(3.5, FY, -hz + 0.18), V(3.5, FY, -hz), V(2.5, FY, -hz)], None, [0, 1, 0])
    b.face('Interior', [V(-hx, CEIL, hz), V(hx, CEIL, hz), V(hx, CEIL, -hz), V(-hx, CEIL, -hz)], None, [0, -1, 0])
    b.joists(-hx + 0.18, hx - 0.18, -hz + 0.18, hz - 0.18, CEIL)   # W19g: exposed joists (flat lid before); 1.25 m / 20 cm read as heavy black bars
    for x in (-4.5, 0.5, 5.0):   # dead troffers hung below the joists
        for z in (-4.6, 2.4): b.troffer(x, CEIL - 0.2, z)
    # two-tone institutional paint: a darker band to 0.8 m with a rail on top (the rooms were one flat plaster tone)
    for axis, c, inw, gaps in (('x', hz - 0.18, -1, ((-4.0, -2.0),)), ('x', -hz + 0.18, 1, ((2.5, 3.5),)), ('z', hx - 0.18, -1, ()), ('z', -hx + 0.18, 1, ())):
        u0, u1 = (-hx + 0.18, hx - 0.18) if axis == 'x' else (-hz + 0.18, hz - 0.18)
        cuts = [u0] + [g_ for gg in gaps for g_ in gg] + [u1]
        for k in range(0, len(cuts), 2):
            a_, b_ = cuts[k], cuts[k + 1]
            for yy, hh_, th, mt in ((FY + 0.4, 0.8, 0.008, 'CabSill'), (FY + 0.81, 0.04, 0.025, 'Olive')):
                cc = V((a_ + b_) / 2, yy, c + inw * th / 2) if axis == 'x' else V(c + inw * th / 2, yy, (a_ + b_) / 2)
                b.box(cc, [b_ - a_, hh_, th] if axis == 'x' else [th, hh_, b_ - a_], 'conc', mat=mt, top=False)
    # posters / notices on the long walls (paper, a little skew is not possible on boxes: kept square)
    for (x, y, w_, h_, m_) in ((-5.0, 1.75, 0.5, 0.7, 'Paper'), (2.6, 1.7, 0.45, 0.6, 'PaperB'), (-0.6, 1.8, 0.7, 0.5, 'Paper')):
        b.face(m_, [V(x - w_ / 2, FY + y - h_ / 2, hz - 0.185), V(x + w_ / 2, FY + y - h_ / 2, hz - 0.185), V(x + w_ / 2, FY + y + h_ / 2, hz - 0.185), V(x - w_ / 2, FY + y + h_ / 2, hz - 0.185)][::-1], None, BK)
    b.face('Paper', [V(-hx + 0.185, FY + 1.3, 2.6), V(-hx + 0.185, FY + 1.3, 3.1), V(-hx + 0.185, FY + 1.95, 3.1), V(-hx + 0.185, FY + 1.95, 2.6)], None, RX)
    # kitchen wall with the doorway at the east end
    walls.extend(b.partition('x', PZ, -hx + 0.18, hx - 0.18, (4.6, 5.8), y0=FY, y1=CEIL))
    rr = __import__('random').Random(23)
    # ---- serving line: steel counter, four steam wells, tray rail, glass guard on posts, tray stacks
    b.furn(V(-1.2, FY, PZ + 0.5), [10.0, 0.9, 0.7], mat='Steel', top='Steel')
    for x in (-5.0, -3.5, -2.0, -0.5):
        b.face('Dark', [V(x - 0.55, FY + 0.945, PZ + 0.3), V(x - 0.55, FY + 0.945, PZ + 0.72), V(x + 0.55, FY + 0.945, PZ + 0.72), V(x + 0.55, FY + 0.945, PZ + 0.3)], None, [0, 1, 0])
    b.box([-1.2, FY + 0.82, PZ + 0.98], [10.0, 0.04, 0.26], 'conc', mat='Steel')
    for x in (-6.0, -3.6, -1.2, 1.2, 3.6):
        b.box([x, FY + 1.18, PZ + 0.62], [0.03, 0.5, 0.03], 'conc', mat='Steel', top=False)
    b.box([-1.2, FY + 1.43, PZ + 0.58], [9.6, 0.015, 0.4], 'conc', mat='CabGlass')
    for k, x in enumerate((2.4, 2.9, 3.4)):
        for j in range(2 + k % 2):
            b.box([x, FY + 0.97 + j * 0.035, PZ + 0.5], [0.42, 0.03, 0.32], 'conc', mat='Steel', top=j == 1 + k % 2)
    # ---- dining: three rows of tables with benches; one row shoved into a barricade, then dragged off the doors
    def bench(x, z, l=2.4, tipped=False):
        if tipped:   # on its side, knocked askew (W19g: was axis-aligned)
            yw = rr.uniform(-0.5, 0.5); cc = V(x, FY + 0.15, z)
            b.rbox(cc, [l, 0.05, 0.3], 'Wood', yw, math.pi / 2)
            for sx in (-1, 1): b.rbox(cc, [0.05, 0.42, 0.26], 'Olive', yw, math.pi / 2, off=(sx * (l / 2 - 0.2), -0.23, 0.0))
            return
        b.box([x, FY + 0.44, z], [l, 0.05, 0.3], 'conc', mat='Wood')
        for sx in (-1, 1): b.box([x + sx * (l / 2 - 0.2), FY + 0.21, z], [0.05, 0.42, 0.26], 'conc', mat='Olive', top=False)
    for x in (-2.6, 1.4, 5.2):
        for z in (0.7, 3.7):
            if (x, z) == (5.2, 3.7): continue   # its table is in the barricade
            b.utility_table(V(x, FY, z), [2.4, 0.76, 0.8], 'mess')
            bench(x, z - 0.7, tipped=(x, z) == (1.4, 0.7)); bench(x, z + 0.7)
            for k in range(rr.randint(1, 3)):   # left trays, cups
                tx = x + rr.uniform(-0.9, 0.9); tz = z + rr.choice((-0.2, 0.2))
                b.box([tx, FY + 0.775, tz], [0.42, 0.02, 0.3], 'conc', mat='Steel')
                if rr.random() < 0.5: b.cyl(V(tx + 0.12, FY + 0.785, tz), V(tx + 0.12, FY + 0.88, tz), 0.04, 6, 'conc', mat='White')
    # barricade: a table on its side and a bench across the doors, pulled 1.5 m clear (someone got out - or in)
    b.box([-6.1, FY + 0.4, 5.9], [2.4, 0.8, 0.05], 'conc', mat='Wood')
    for sx in (-1, 1):
        for yy in (0.08, 0.72): b.box([-6.1 + sx * 1.1, FY + yy, 5.55], [0.05, 0.05, 0.7], 'conc', mat='Olive')
    b.solids.append([-7.3, 5.15, 2.4, 0.8])
    bench(-5.6, 4.9, tipped=True)
    # cots: the GREEN overflow (cold injuries) along the west end
    for k, z in enumerate((-0.9, 0.6, 2.1, 3.6)):
        x = -6.95
        b.box([x, FY + 0.40, z], [1.9, 0.04, 0.72], 'conc', mat='Olive')
        b.box([x, FY + 0.45, z], [1.84, 0.06, 0.66], 'canvas', top_row='canvas')
        for sx in (-0.9, 0.9):
            for sz in (-0.33, 0.33): b.box([x + sx, FY + 0.2, z + sz], [0.04, 0.4, 0.04], 'conc', mat='Olive', top=False)
        if k != 2: b.rbox(V(x + rr.uniform(-0.3, 0.1), FY + 0.5, z), [1.1, 0.05, 0.74], 'Red' if k % 2 else 'Olive', rr.uniform(-0.15, 0.15))   # wool blanket
        b.solids.append([round(x - 0.95, 3), round(z - 0.36, 3), 1.9, 0.72])
    b.rbox(V(-5.6, FY + 0.03, 1.4), [0.9, 0.05, 0.6], 'Red', 0.6)   # a blanket kicked off onto the floor
    # stove plinth (the shared pot-belly Stove sits on it in Godot)
    b.box([6.5, FY + 0.03, 5.5], [1.3, 0.06, 1.3], 'conc')
    # ---- kitchen
    b.furn(V(-4.0, FY, -6.37), [2.4, 0.9, 0.85], mat='Steel', top='Dark')   # range + griddle
    for x in (-4.6, -3.4):
        b.face('Dark', [V(x - 0.5, FY + 0.15, -5.935), V(x + 0.5, FY + 0.15, -5.935), V(x + 0.5, FY + 0.7, -5.935), V(x - 0.5, FY + 0.7, -5.935)], None, F)
        b.box([x, FY + 0.76, -5.92], [0.8, 0.03, 0.03], 'conc', mat='Steel')   # oven handle
    b.box([-4.0, FY + 2.15, -6.3], [2.7, 0.45, 1.05], 'conc', mat='Steel', bottom=True)   # hood
    b.cyl(V(-4.0, FY + 2.36, -6.3), V(-4.0, 5.2, -6.3), 0.17, 8, 'galv')   # flue up through the roof
    b.cyl(V(-4.5, FY + 0.95, -6.35), V(-4.5, FY + 1.3, -6.35), 0.2, 10, 'conc', mat='Steel')   # stockpot
    b.desk(V(-0.3, FY, -4.4), [2.0, 0.9, 0.8], 'Steel', top='Steel', panel=False)
    b.desk(V(2.3, FY, -4.4), [2.0, 0.9, 0.8], 'Steel', top='Steel', panel=False)
    b.box([1.0, FY + 2.0, -4.4], [4.6, 0.04, 0.04], 'conc', mat='Steel', top=False)   # pot rack rail
    for k, x in enumerate((-0.6, 0.2, 1.3, 2.4)):
        r = 0.14 + 0.03 * (k % 2)
        b.box([x, FY + 1.9, -4.4], [0.01, 0.18, 0.01], 'conc', mat='Steel', top=False)
        b.cyl(V(x, FY + 1.58, -4.4), V(x, FY + 1.81, -4.4), r, 8, 'conc', mat='Steel')
    b.box([0.6, FY + 0.92, -4.3], [0.5, 0.03, 0.3], 'conc', mat='Wood')   # chopping board
    b.furn(V(0.2, FY, -6.48), [2.2, 0.9, 0.6], mat='Steel', top='Steel')   # double sink
    for x in (-0.3, 0.7):
        b.face('Dark', [V(x - 0.4, FY + 0.945, -6.7), V(x - 0.4, FY + 0.945, -6.28), V(x + 0.4, FY + 0.945, -6.28), V(x + 0.4, FY + 0.945, -6.7)], None, [0, 1, 0])
    b.cyl(V(0.2, FY + 0.92, -6.72), V(0.2, FY + 1.22, -6.72), 0.02, 6, 'conc', mat='Steel')
    b.cyl(V(6.8, FY, -3.2), V(6.8, FY + 0.4, -3.2), 0.18, 8, 'conc', mat='Yellow')   # mop bucket
    # pantry shelving along the west end: steel uprights, four shelves, tins and cardboard cases (half of it taken)
    x0 = -hx + 0.55
    for z in (-6.7, -4.7, -2.75):
        for dx in (-0.25, 0.25): b.box([x0 + dx, FY + 1.0, z], [0.03, 2.0, 0.03], 'conc', mat='Steel', top=False)
    for yy in (0.15, 0.65, 1.15, 1.65):
        b.box([x0, FY + yy, -4.72], [0.55, 0.025, 3.95], 'conc', mat='Steel')
        z = -6.5
        while z < -2.95:
            if rr.random() < 0.55:
                if rr.random() < 0.4: b.box([x0, FY + yy + 0.16, z + 0.2], [0.42, 0.3, 0.4], 'conc', mat='PaperB'); z += 0.45
                else:
                    for j in range(rr.randint(1, 3)): b.cyl(V(x0 - 0.12 + j * 0.12, FY + yy + 0.013, z), V(x0 - 0.12 + j * 0.12, FY + yy + 0.13, z), 0.045, 7, 'conc', mat=rr.choice(('Red', 'Yellow', 'White', 'Blue', 'Steel')))
                    z += 0.14
            z += 0.18
    b.solids.append([round(x0 - 0.3, 3), -6.75, 0.6, 4.0])
    for k in range(5):   # tins on the floor
        b.item(rr, rr.uniform(-6.6, -5.4), FY, rr.uniform(-6.0, -3.2), 'tin_down')
    # blood: a drag smear from the kitchen doorway out to the back door, prints on the partition
    for k in range(9):
        t = k / 8.0; cx = 5.2 + (3.0 - 5.2) * t; cz = PZ - 0.4 + (-hz + 0.5 - PZ + 0.4) * t
        w = 0.22 + 0.12 * math.sin(k * 1.7); l = 0.42
        b.face('Blood', [V(cx - w, FY + 0.004, cz + l / 2), V(cx + w, FY + 0.004, cz + l / 2), V(cx + w, FY + 0.004, cz - l / 2), V(cx - w, FY + 0.004, cz - l / 2)], None, [0, 1, 0])
    for x, y in ((4.3, 1.1), (4.45, 1.3)):
        b.face('Blood', [V(x - 0.07, FY + y - 0.09, PZ + 0.065), V(x + 0.07, FY + y - 0.09, PZ + 0.065), V(x + 0.07, FY + y + 0.09, PZ + 0.065), V(x - 0.07, FY + y + 0.09, PZ + 0.065)], None, F)
    # notice board on the dining face of the kitchen wall, by the doorway
    b.box([7.0, FY + 1.55, PZ + 0.075], [1.05, 0.75, 0.03], 'conc', mat='Olive')
    b.face('Paper', [V(6.6, FY + 1.3, PZ + 0.094), V(7.15, FY + 1.3, PZ + 0.094), V(7.15, FY + 1.85, PZ + 0.094), V(6.6, FY + 1.85, PZ + 0.094)], None, F)
    b.face('PaperB', [V(7.2, FY + 1.4, PZ + 0.093), V(7.45, FY + 1.4, PZ + 0.093), V(7.45, FY + 1.75, PZ + 0.093), V(7.2, FY + 1.75, PZ + 0.093)], None, F)
    for k in range(10):   # litter
        x = rr.uniform(-5.0, 7.0); z = rr.uniform(-1.4, 6.0); a = rr.uniform(0, math.pi)
        dx, dz = math.cos(a) * 0.12, math.sin(a) * 0.12; ex, ez = -math.sin(a) * 0.08, math.cos(a) * 0.08
        b.face('Paper' if k % 2 else 'PaperB', [V(x - dx - ex, FY + 0.005, z - dz - ez), V(x + dx - ex, FY + 0.005, z + dz - ez), V(x + dx + ex, FY + 0.005, z + dz + ez), V(x - dx + ex, FY + 0.005, z - dz + ez)], None, [0, 1, 0])
    # W19g clutter + accents: what was left on the tables, the prep line, the counter; extinguishers, fire buckets
    for x in (-2.6, 1.4, 5.2):
        for z in (0.7, 3.7):
            if (x, z) != (5.2, 3.7): b.scatter(rr, (x - 1.0, z - 0.3, x + 1.0, z + 0.3), FY + 0.76, rr.randint(2, 4), ('mug', 'tin', 'paper', 'book', 'tin', 'bottle'))
    b.scatter(rr, (-1.2, -4.7, 0.6, -4.1), FY + 0.9, 5, ('tin', 'bottle', 'box', 'tin'))
    b.scatter(rr, (1.4, -4.7, 3.2, -4.1), FY + 0.9, 4, ('tin', 'mug', 'box', 'rag'))
    b.scatter(rr, (-5.8, PZ + 0.3, 3.4, PZ + 0.7), FY + 0.94, 6, ('tin', 'mug', 'rag', 'bottle'))
    b.scatter(rr, (-5.0, -0.8, 6.0, 5.5), FY, 7, ('tin_down', 'paper', 'mug', 'rag', 'book'))
    b.scatter(rr, (-3.5, -6.6, 4.0, -3.0), FY, 5, ('tin_down', 'rag', 'paper', 'box'))
    b.item(rr, -6.4, FY + 0.47, 1.4, 'lamp'); b.item(rr, 5.0, FY + 0.76, 0.5, 'lamp')
    b.extinguisher(-1.3, FY + 0.35, hz - 0.18, BK); b.extinguisher(4.1, FY + 0.35, -hz + 0.18, F)
    b.box([hx - 0.2, FY + 1.35, -0.6], [0.03, 0.12, 1.4], 'conc', mat='Wood')   # fire-bucket rail
    for k, z in enumerate((-1.1, -0.6, -0.1)):
        if k == 1: b.cyl(V(-4.2, FY, 4.9), V(-4.2, FY + 0.25, 4.9), 0.14, 8, 'conc', mat='Red'); continue   # one kicked over by the doors
        b.cyl(V(hx - 0.36, FY + 1.05, z), V(hx - 0.36, FY + 1.3, z), 0.14, 8, 'conc', mat='Red')
    b.props = [p_ for p_ in b.props if abs(p_[0]) > hx or abs(p_[1]) > hz]
    b.meta = {'floor_y': FY, 'ceiling_y': CEIL, 'half': [hx, hz], 'walls': [[round(v, 3) for v in r] for r in walls], 'windows': wins,
              'doors': {'front': [-3.0, hz, 2.0, 0, 'the mess doors'], 'rear': [3.0, -hz, 1.0, 180, 'the kitchen door']},
              'rooms': {'dining': [-hx, PZ, L, hz - PZ], 'kitchen': [-hx, -hz, L, PZ + hz]}, 'doorways': {'kitchen': [5.2, PZ, 'dining']}, 'light_radius': 6.0,
              'stove': {'kind': 'pot_belly', 'pos': [6.5, FY + 0.06, 5.5], 'chimney': [6.5, E + Rr + 0.9, 5.5], 'yaw': math.pi},
              'loot': [{'id': 'mess_pantry', 'name': 'Search the pantry shelves', 'pos': [x0 + 0.2, FY + 1.2, -4.7]},
                       {'id': 'mess_prep', 'name': 'Search the prep table drawers', 'pos': [-0.3, FY + 0.8, -4.0]},
                       {'id': 'mess_range', 'name': 'Search the range', 'pos': [-4.0, FY + 1.0, -5.9]},
                       {'id': 'mess_line', 'name': 'Search the serving line', 'pos': [-1.2, FY + 0.95, PZ + 0.9]},
                       {'id': 'mess_cots', 'name': 'Search the cots', 'pos': [-6.4, FY + 0.6, 1.4]}],
              'reads': [{'id': 'mess_notice', 'name': 'Read the mess notice board', 'pos': [6.9, FY + 1.55, PZ + 0.3]}]}
    return b
def shelter(name, span, length, rise, axis, sign=True, sag=None):
    b = Bld(name)
    b.arch(span, rise, length, 'canvas', segs=12, ribs=0, snow_frac=0.5, end_row='canvas', axis=axis, sag=sag)
    if name == 'med1':
        for k in range(3): b.box([-span / 2 - 1.2, 0.35, -2.0 + k * 1.1], [0.6, 0.12, 1.9], 'canvas', top_row='canvas')   # stretchers left outside
    if sag: b.crate(V(-9.0, 0, span / 2 + 1.2), (0.9, 0.5, 0.7)); b.crate(V(-8.2, 0, span / 2 + 1.5), (0.7, 0.5, 0.6))
    b.drift((span if axis == 'z' else length) / 2 + 0.25, (length if axis == 'z' else span) / 2 + 0.25, h=0.5, out=1.3, seed=span + length)
    b.box([0, 0.1, 0], [span + 0.4, 0.2, length + 0.4] if axis == 'z' else [length + 0.4, 0.2, span + 0.4], 'conc', top=True)   # plywood floor deck
    if axis == 'z':
        b.decal(V(0, 1.0, length / 2), F, 2.0, 2.0, 'dbl', 0.04)
        if sign: b.decal(V(0, 2.7, length / 2), F, 2.4, 0.45, 'sign_med', 0.04)
        b.decal(V(0, 1.0, -length / 2), BK, 1.0, 2.0, 'door', 0.04)
        b.box([span / 2 + 0.9, 0.6, -length / 2 + 2], [1.0, 1.2, 1.8], 'olive')   # heater / ECU box
        b.cyl(V(span / 2 + 0.9, 1.2, -length / 2 + 2), V(span / 2 * 0.7, 2.2, -length / 2 + 2), 0.18, 8, 'canvas', caps=False)
    else:
        for sx in (1, -1): b.decal(V(sx * length / 2, 1.0, 0), [sx, 0, 0], 2.0, 2.0, 'dbl', 0.04)
        if sign: b.decal(V(length / 2, 2.4, 0), RX, 2.2, 0.42, 'sign_med', 0.05)
    return b
def tent_room(name, ward=True):
    """W19c: enterable field-hospital tent (Weatherhaven type, 12 x 14 m, 3.6 m crown). Entered through the tied-back
    front flap (a fixed 1.2 m gap). Canvas seen from inside is its own matte, daylight-translucent response
    ('CanvasIn': the sun comes through as a warm glow, not as shadows). Walkable to |x| < 4 (the eaves drop below
    head height past it). med1 = ward (cots, IV stands, supply crates, a desk); med2 = triage / surgery (table,
    lamp, trolleys, curtained bays). Abandoned mid-shift: stripped beds, overturned trolley, dried blood."""
    span, length, rise = 12.0, 14.0, 3.6; hz = length / 2; FY = 0.22; WX = 4.0
    b = Bld(name)
    r = (span * span / 4 + rise * rise) / (2 * rise); cy = rise - r
    def top(x): return cy + math.sqrt(max(0.0, r * r - x * x))
    b.arch(span, rise, length, 'canvas', segs=12, ribs=0, snow_frac=0.5, ends=False, axis='z', inner=True, inner_mat='CanvasIn')
    def end_wall(z, out, holes):
        xs = sorted({-span / 2, span / 2, *[h[0] for h in holes], *[h[1] for h in holes]} | {round(-span / 2 + k * span / 8, 3) for k in range(1, 8)})
        for xa, xb in zip(xs[:-1], xs[1:]):
            hs = [h for h in holes if h[0] <= (xa + xb) / 2 <= h[1]]
            spans = [(0.0, None)] if not hs else [(0.0, hs[0][2]), (hs[0][3], None)]
            for ya, yb in spans:
                if yb is not None and yb - ya < 1e-3: continue
                pts = [V(xa, ya, z), V(xb, ya, z), V(xb, yb if yb is not None else top(xb), z), V(xa, yb if yb is not None else top(xa), z)]
                if pts[2][1] <= ya + 1e-3 and pts[3][1] <= ya + 1e-3: continue
                for hn in ([0, 0, out], [0, 0, -out]):
                    zz = z if hn[2] == out else z - out * 0.05
                    q = [V(p_[0], p_[1], zz) for p_ in pts]
                    b.face('Trim' if hn[2] == out else 'CanvasIn', q, b.wall_uvs(q, hn, 'canvas', rise, rise), hn)
    end_wall(hz, 1, [(-0.9, 0.9, 0.0, 2.15)])
    end_wall(-hz, -1, [])
    # front flap: one half tied back against the wall (rolled), one half hanging: the gap is x -0.9 .. 0.3
    b.box([0.6, FY + 1.05, hz + 0.04], [0.62, 2.0, 0.03], 'canvas', top_row='canvas')
    b.cyl(V(-1.15, FY + 0.15, hz + 0.08), V(-1.15, FY + 2.1, hz + 0.08), 0.09, 6, 'canvas')
    b.box([0, FY + 2.22, hz + 0.05], [2.1, 0.1, 0.08], 'olive')        # door frame head
    b.decal(V(0, 1.0, -hz), BK, 1.0, 2.0, 'door', 0.04)
    if ward: b.decal(V(0, 2.7, hz), F, 2.4, 0.45, 'sign_med', 0.04)
    b.drift(span / 2 + 0.25, hz + 0.25, h=0.5, out=1.3, seed=span + length, clear=((0.0, hz, 1.6),))
    b.box([0, 0.1, 0], [span + 0.4, 0.2, length + 0.4], 'conc', top=False)   # plywood deck (sides)
    b.box([span / 2 + 0.9, 0.6, -hz + 2], [1.0, 1.2, 1.8], 'olive')          # heater / ECU box
    b.cyl(V(span / 2 + 0.9, 1.2, -hz + 2), V(span / 2 * 0.7, 2.2, -hz + 2), 0.18, 8, 'canvas', caps=False)
    if name == 'med1':
        for k in range(3): b.box([-span / 2 - 1.2, 0.35, -2.0 + k * 1.1], [0.6, 0.12, 1.9], 'canvas', top_row='canvas')   # stretchers left outside
    # ---- interior
    b.face('Floor', [V(-span / 2 + 0.6, FY, hz - 0.06), V(span / 2 - 0.6, FY, hz - 0.06), V(span / 2 - 0.6, FY, -hz + 0.06), V(-span / 2 + 0.6, FY, -hz + 0.06)], None, [0, 1, 0])
    for x in (-3.0, 3.0):   # frame: aluminium arch ribs inside the canvas, every 3.5 m
        pass
    for z in (-3.5, 0.0, 3.5):
        prev = None
        for k in range(9):
            xx = -span / 2 * 0.86 + span * 0.86 * k / 8; yy = top(xx) - 0.12
            if prev: b.cyl(V(prev[0], prev[1], z), V(xx, yy, z), 0.03, 4, 'galv', mat='TrimIn', caps=False)   # above the probe box: own ambient (Steel took the blue sky ambient there)
            prev = (xx, yy)
    for z in (-4.5, 0.0, 4.5):   # dead bulbs on a ridge wire
        b.box([0, top(0) - 0.55, z], [0.12, 0.16, 0.12], 'conc', mat='Radome', bottom=True)
        b.box([0, top(0) - 0.28, z], [0.01, 0.4, 0.01], 'conc', mat='Dark', top=False)
    b.box([0, top(0) - 0.12, 0], [0.012, 0.012, length - 0.4], 'conc', mat='Dark', top=False)
    import random as _r
    rr = _r.Random(410 + (0 if ward else 7))
    def cot(x, z, stripped=False, tipped=False):
        if tipped:   # on its side
            b.box([x, FY + 0.35, z], [0.05, 0.7, 1.9], 'canvas', top_row='canvas')
            for zz in (z - 0.9, z + 0.9): b.box([x + 0.12, FY + 0.35, zz], [0.25, 0.04, 0.04], 'conc', mat='Steel', top=False)
            b.solids.append([round(x - 0.2, 3), round(z - 1.0, 3), 0.45, 2.0]); return
        for sx in (-0.36, 0.36):
            b.box([x + sx, FY + 0.43, z], [0.035, 0.035, 1.95], 'conc', mat='Steel', top=False)
            for zz in (z - 0.85, z + 0.85): b.box([x + sx, FY + 0.21, zz], [0.03, 0.42, 0.03], 'conc', mat='Steel', top=False)
        b.box([x, FY + 0.45, z], [0.72, 0.03, 1.88], 'canvas', top_row='canvas')
        if not stripped:
            b.box([x, FY + 0.5, z - 0.1 + rr.uniform(-0.1, 0.1)], [0.74, 0.06, 1.2], 'conc', mat='Olive')   # blanket, pulled back
            b.box([x, FY + 0.53, z + 0.78], [0.5, 0.09, 0.3], 'conc', mat='White')                          # pillow
        b.solids.append([round(x - 0.4, 3), round(z - 1.0, 3), 0.8, 2.0])
    def iv(x, z):
        b.box([x, FY + 0.9, z], [0.025, 1.8, 0.025], 'conc', mat='Steel', top=False)
        for a_ in (0, 1.6, 3.2): b.box([x + 0.12 * math.cos(a_), FY + 0.03, z + 0.12 * math.sin(a_)], [0.24, 0.02, 0.02], 'conc', mat='Steel', top=False)
        b.box([x + 0.08, FY + 1.6, z], [0.1, 0.18, 0.04], 'conc', mat='White'); b.box([x + 0.08, FY + 1.1, z], [0.006, 0.8, 0.006], 'conc', mat='White', top=False)
    def med_crate(x, z, s=(0.9, 0.55, 0.6), y=FY):
        b.box([x, y + s[1] / 2, z], list(s), 'conc', mat='Olive')
        for cx, cw, ch in ((x, 0.24, 0.07), (x, 0.07, 0.24)):   # red cross on the lid
            b.face('Red', [V(cx - cw / 2, y + s[1] + 0.003, z - ch / 2), V(cx + cw / 2, y + s[1] + 0.003, z - ch / 2), V(cx + cw / 2, y + s[1] + 0.003, z + ch / 2), V(cx - cw / 2, y + s[1] + 0.003, z + ch / 2)], None, [0, 1, 0])
        if y <= FY + 0.01: b.solids.append([round(x - s[0] / 2, 3), round(z - s[2] / 2, 3), s[0], s[2]])
    def stain(x, z, rad, seed):
        rs = _r.Random(seed); n = 9
        pts = [V(x + rad * (0.55 + 0.45 * rs.random()) * math.cos(k * math.tau / n), FY + 0.004, z + rad * 0.8 * (0.55 + 0.45 * rs.random()) * math.sin(k * math.tau / n)) for k in range(n)]
        for k in range(n): b.face('Blood', [V(x, FY + 0.004, z), pts[k], pts[(k + 1) % n]], None, [0, 1, 0])
    def curtain(x0, x1, z, h=2.0):
        b.box([(x0 + x1) / 2, FY + 2.15, z], [x1 - x0, 0.03, 0.03], 'conc', mat='Steel', top=False)
        n = max(2, int((x1 - x0) / 0.5))
        for k in range(n):   # pleats: alternating offsets read as hanging cloth
            xa = x0 + (x1 - x0) * k / n; xb = x0 + (x1 - x0) * (k + 1) / n; dz = 0.05 if k % 2 else -0.05
            b.box([(xa + xb) / 2, FY + 2.12 - h / 2, z + dz], [xb - xa + 0.02, h - 0.2, 0.02], 'canvas', top_row='canvas', mat='CanvasIn')   # pale liner cloth, lit through like the walls
    loot = []; reads = []
    if ward:
        for k, z in enumerate((-5.4, -3.0, -0.6, 1.8)):
            cot(-3.2, z, stripped=(k == 2)); cot(3.2, z, tipped=(k == 1))
            if k in (0, 3): iv(-2.55, z + 0.6)
            if k == 0: iv(2.55, z + 0.6)
        stain(-2.6, -2.2, 0.55, 3); stain(2.2, 1.0, 0.35, 5); stain(-0.4, 3.9, 0.3, 8)
        b.desk(V(2.6, FY, 5.2), [1.4, 0.76, 0.7], 'Olive', top='Floor'); b.chair(V(2.6, FY, 4.6), 3.14)
        b.box([2.3, FY + 0.78, 5.25], [0.3, 0.02, 0.22], 'conc', mat='Paper')
        med_crate(-3.2, 5.6); med_crate(-3.25, 5.6, (0.7, 0.4, 0.5), FY + 0.55); med_crate(-2.1, 5.9, (0.6, 0.45, 0.5))
        b.box([0.0, FY + 0.45, -6.3], [0.6, 0.9, 0.5], 'conc', mat='Olive'); b.face('Dark', [V(-0.22, FY + 0.15, -6.04), V(0.22, FY + 0.15, -6.04), V(0.22, FY + 0.7, -6.04), V(-0.22, FY + 0.7, -6.04)], None, [0, 0, 1])   # space heater
        b.solids.append([-0.3, -6.55, 0.6, 0.5])
        loot = [{'id': 'ward_crates', 'name': 'Search the medical crates', 'pos': [-3.0, FY + 1.0, 5.4]},
                {'id': 'ward_desk', 'name': "Search the ward desk", 'pos': [2.6, FY + 0.85, 5.0]}]
        reads = [{'id': 'ward_chart', 'name': 'Read the ward chart', 'pos': [2.3, FY + 0.82, 5.15]}]
    else:
        # surgery: a table under the lamp, curtained triage bays to each side, trolleys
        b.box([0, FY + 0.82, -1.5], [0.7, 0.08, 2.0], 'conc', mat='Steel'); b.box([0, FY + 0.4, -1.5], [0.2, 0.8, 1.2], 'conc', mat='Steel')
        b.solids.append([-0.4, -2.55, 0.8, 2.1])
        b.box([0.9, FY + 1.0, -0.8], [0.04, 2.0, 0.04], 'conc', mat='Steel', top=False); b.box([0.5, FY + 2.0, -1.1], [0.9, 0.04, 0.04], 'conc', mat='Steel', top=False)
        b.cyl(V(0.1, FY + 1.95, -1.3), V(0.1, FY + 1.80, -1.3), 0.28, 10, 'conc', mat='Radome')   # lamp head
        b.box([1.3, FY + 0.45, -2.6], [0.6, 0.04, 0.45], 'conc', mat='Steel'); b.box([1.3, FY + 0.85, -2.6], [0.6, 0.04, 0.45], 'conc', mat='Steel')
        for sx in (-0.28, 0.28):
            for sz in (-0.2, 0.2): b.box([1.3 + sx, FY + 0.43, -2.6 + sz], [0.02, 0.86, 0.02], 'conc', mat='Steel', top=False)
        b.box([-1.4, FY + 0.12, 0.6], [0.6, 0.04, 0.45], 'conc', mat='Steel'); b.box([-1.3, FY + 0.35, 0.95], [0.6, 0.45, 0.04], 'conc', mat='Steel')   # trolley on its side
        for zc in (-4.6, 2.6):
            curtain(-WX + 0.2, -1.6, zc - 1.3); curtain(1.6, WX - 0.2, zc - 1.3)
            cot(-3.0, zc); cot(3.0, zc, stripped=True)
        b.box([-1.0, FY + 0.2, 4.6], [0.6, 0.06, 1.9], 'canvas', top_row='canvas')   # stretcher on the deck
        for sx in (-0.33, 0.33): b.box([-1.0 + sx, FY + 0.1, 4.6], [0.04, 0.04, 2.3], 'conc', mat='Steel', top=False)
        for x in (-3.5, 3.5): b.furn(V(x, FY, -6.3), [1.0, 1.6, 0.45], 'Olive')   # supply cabinets
        stain(0.2, -1.0, 0.75, 11); stain(0.9, -0.2, 0.35, 12); stain(-0.8, 4.8, 0.4, 13); stain(-2.6, -4.2, 0.3, 14)
        loot = [{'id': 'or_cabinet', 'name': 'Search the supply cabinet', 'pos': [-3.5, FY + 1.2, -6.0]},
                {'id': 'or_trolley', 'name': 'Search the instrument trolley', 'pos': [1.3, FY + 0.95, -2.4]}]
        reads = [{'id': 'triage_board', 'name': 'Read the triage board', 'pos': [3.5, FY + 1.3, -6.05]}]
        b.box([3.5, FY + 1.95, -6.04], [0.8, 0.5, 0.02], 'conc', mat='Paper')
    for k in range(9):   # dropped dressings and paperwork
        x = rr.uniform(-3.4, 3.4); z = rr.uniform(-6.0, 6.0); a = rr.uniform(0, math.pi); sc = rr.uniform(0.6, 1.0)
        dx, dz = math.cos(a) * 0.14 * sc, math.sin(a) * 0.14 * sc; ex, ez = -math.sin(a) * 0.1 * sc, math.cos(a) * 0.1 * sc
        b.face('Paper' if k % 3 else 'White', [V(x - dx - ex, FY + 0.005, z - dz - ez), V(x + dx - ex, FY + 0.005, z + dz - ez), V(x + dx + ex, FY + 0.005, z + dz + ez), V(x - dx + ex, FY + 0.005, z - dz + ez)], None, [0, 1, 0])
    sp = [V(-0.85, FY + 0.003, hz - 0.08), V(-0.6, FY + 0.03, hz - 0.45), V(-0.25, FY + 0.02, hz - 0.75), V(0.1, FY + 0.035, hz - 0.4), V(0.25, FY + 0.003, hz - 0.08)]
    for k in range(len(sp) - 1): b.face('Snow', [sp[k], sp[k + 1], V(-0.3, FY + 0.05, hz - 0.3)], None, [0, 1, 0])   # spindrift through the flap: a small tongue
    b.props = [p_ for p_ in b.props if abs(p_[0]) > span / 2 or abs(p_[1]) > hz]
    # the low eaves are solid from outside too
    walls = [[-span / 2, -hz, span / 2 - WX, length], [WX, -hz, span / 2 - WX, length], [-span / 2, -hz - 0.15, span, 0.3], [-span / 2, hz - 0.15, span / 2 - 0.9, 0.3], [0.3, hz - 0.15, span / 2 - 0.3, 0.3]]
    b.meta = {'floor_y': FY, 'ceiling_y': round(top(0) - 0.2, 3), 'probe_top': 1.45, 'half': [WX, hz - 0.15], 'walls': walls, 'windows': [],
              'doors': {'flap': [-0.3, hz, 1.2, 0, 'the tent flap', True]},
              'rooms': {'tent': [-WX, -hz, 2 * WX, length]}, 'doorways': {}, 'light_radius': 6.0, 'canvas': True,
              'sun_gaps': [[-0.3, 3.2, hz + 1.6, -0.3, 0.0, hz - 3.5, 34.0, 9.0]],
              'loot': loot, 'reads': reads}
    return b
def booth():
    b = Bld('gate'); S, E, Rr = 3.0, 2.5, 0.5
    b.gable(S, S, E, Rr, 'ply', 'galv', over=0.35, foundation=0.3)
    for n, c in [(F, V(0, 1.6, S / 2)), (RX, V(S / 2, 1.6, 0)), (LX, V(-S / 2, 1.6, 0))]: b.decal(c, n, 1.2, 1.0, 'window')
    b.decal(V(0, 1.0, -S / 2), BK, 1.0, 2.0, 'door')
    # barrier arm across the gate lane (+z of the booth), striped, on a post
    b.box([S / 2 + 0.6, 0.5, S / 2 + 0.8], [0.4, 1.0, 0.4], 'olive')
    bx0, bx1 = S / 2 + 0.6, S / 2 + 0.6 + 7.0
    for z in (S / 2 + 0.75, S / 2 + 0.85):
        pass
    st = [uvpx(1152, 2048), uvpx(1536, 2048), uvpx(1536, 2000), uvpx(1152, 2000)]
    b.face('Trim', [V(bx0, 0.95, S / 2 + 0.86), V(bx1, 0.95, S / 2 + 0.86), V(bx1, 1.10, S / 2 + 0.86), V(bx0, 1.10, S / 2 + 0.86)], st, [0, 0, 1])
    b.face('Trim', [V(bx0, 0.95, S / 2 + 0.74), V(bx1, 0.95, S / 2 + 0.74), V(bx1, 1.10, S / 2 + 0.74), V(bx0, 1.10, S / 2 + 0.74)], st, [0, 0, -1])
    b.face('Trim', [V(bx0, 1.10, S / 2 + 0.86), V(bx1, 1.10, S / 2 + 0.86), V(bx1, 1.10, S / 2 + 0.74), V(bx0, 1.10, S / 2 + 0.74)], [uvpx(1200, 2010)] * 4, [0, 1, 0])
    return b
def fuel():
    b = Bld('fuel')   # local frame: x along s (22 m), z along d (24 m) about the fuel pad centre
    for i in range(3):
        x = -6.0 + 6.0 * i
        # Painted cylindrical shell, end rims, weld bands and bolted inspection hatch.
        b.cyl(V(x, 2.0, -6.85), V(x, 2.0, 6.85), 1.6, 32, 'olive', mat='Olive')
        for xa, ya, xb, yb in ((-0.45, 3.54, 0.0, 3.61), (0.0, 3.61, 0.45, 3.54)):
            b.face('Snow', [V(x + xa, ya, -6.5), V(x + xb, yb, -6.5), V(x + xb, yb, 6.5), V(x + xa, ya, 6.5)], None, [0, 1, 0])
        for z in (-6.88, 6.88):
            b.cyl(V(x, 2.0, z - 0.045), V(x, 2.0, z + 0.045), 1.61, 32, 'galv', mat='Steel')
        for z in (-3.5, 0.0, 3.5):
            b.cyl(V(x, 2.0, z - 0.025), V(x, 2.0, z + 0.025), 1.605, 32, 'olive', mat='Olive')
        for z in (-5.0, 5.0):
            b.box([x, 0.19, z], [3.25, 0.38, 0.85], 'conc')
            b.box([x, 0.43, z], [2.55, 0.15, 0.55], 'galv', mat='Steel')
        b.cyl(V(x, 3.55, 3.5), V(x, 3.88, 3.5), 0.31, 16, 'galv', mat='Steel')
        b.cyl(V(x, 3.88, 3.5), V(x, 3.94, 3.5), 0.4, 16, 'galv', mat='Steel')
        b.cyl(V(x, 2.0, 6.92), V(x, 2.0, 7.12), 0.28, 12, 'galv', mat='Steel')
        b.cyl(V(x, 2.0, 7.12), V(x, 1.10, 7.12), 0.10, 10, 'galv', mat='Steel')
        b.cyl(V(x - 0.2, 1.32, 7.12), V(x + 0.2, 1.32, 7.12), 0.035, 8, 'conc', mat='Red')
    # A guarded service bridge linking the top hatches.
    b.box([0, 3.75, -4.0], [13.0, 0.12, 0.9], 'galv')
    for z in (-4.42, -3.58):
        for h in (4.25, 4.8): b.box([0, h, z], [13.0, 0.05, 0.05], 'galv')
        for x in (-6.45, -4.3, -2.15, 0, 2.15, 4.3, 6.45):
            b.box([x, 4.27, z], [0.05, 1.05, 0.05], 'galv')
    for x in (-6.45, 0, 6.45): b.box([x, 1.85, -4.0], [0.12, 3.7, 0.12], 'galv')
    b.box([7.15, 3.75, -4.0], [1.3, 0.12, 0.9], 'galv')
    for z in (-4.4, -3.6):
        b.cyl(V(7.8, 0.1, z), V(7.8, 4.75, z), 0.035, 8, 'galv', mat='Steel')
    for k in range(12):
        y = 0.30 + k * 0.30
        b.cyl(V(7.8, y, -4.4), V(7.8, y, -3.6), 0.022, 8, 'galv', mat='Steel')
    # Individual concrete containment blocks, with an access opening at the front.
    for z in (-11.5, 11.5):
        for x in range(-10, 11, 2):
            if z > 0 and x == 0: continue
            b.box([x, 0.45, z], [1.97, 0.9, 0.8], 'conc')
    for x in (-10.6, 10.6):
        for z in range(-10, 11, 2):
            b.box([x, 0.45, z], [0.8, 0.9, 1.97], 'conc')
    # Pump cabinet, recessed face and protective bollards.
    b.box([4.0, 1.1, 10.6], [1.2, 2.2, 0.8], 'conc', mat='Olive')
    b.box([4.0, 1.52, 11.015], [0.78, 0.65, 0.025], 'conc', mat='Dark')
    b.box([4.0, 0.76, 11.03], [0.72, 0.45, 0.03], 'galv', mat='Steel')
    for x in (3.0, 5.0):
        b.cyl(V(x, 0, 11.0), V(x, 1.05, 11.0), 0.10, 10, 'conc', mat='Yellow')
    b.props.extend([
        [-5.5, -11.5, 5.5, 0.4, 0.9], [5.5, -11.5, 5.5, 0.4, 0.9],
        [-6.0, 11.5, 5.0, 0.4, 0.9], [6.0, 11.5, 5.0, 0.4, 0.9],
        [-10.6, -5.5, 0.4, 5.5, 0.9], [-10.6, 5.5, 0.4, 5.5, 0.9],
        [10.6, -5.5, 0.4, 5.5, 0.9], [10.6, 5.5, 0.4, 5.5, 0.9],
        [4.0, 10.6, 0.6, 0.4, 2.2],
    ])
    return b
def radar():
    b = Bld('radar'); T, top = 14.0, 4.4
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.box([sx * 2.2, T / 2, sz * 2.2], [0.22, T, 0.22], 'galv', top=False)
    for k in range(5):   # girts + X bracing
        y = 1.0 + k * 3.1
        for sx in (-1, 1):
            b.box([0, y, sx * 2.2], [4.4, 0.12, 0.12], 'galv', top=False); b.box([sx * 2.2, y, 0], [0.12, 0.12, 4.4], 'galv', top=False)
        if k < 4:
            for sx in (-1, 1):
                for d in (-1, 1):
                    a, c = V(-2.2 * d, y, sx * 2.2), V(2.2 * d, y + 3.1, sx * 2.2); m = mul(add(a, c), 0.5); L = math.dist(a, c)
                    ang = math.atan2(3.1, 4.4 * d)
                    pts = [add(m, [math.cos(ang) * -L / 2 - math.sin(ang) * 0.05, math.sin(ang) * -L / 2 + math.cos(ang) * 0.05, 0]), add(m, [math.cos(ang) * L / 2 - math.sin(ang) * 0.05, math.sin(ang) * L / 2 + math.cos(ang) * 0.05, 0]),
                           add(m, [math.cos(ang) * L / 2 + math.sin(ang) * 0.05, math.sin(ang) * L / 2 - math.cos(ang) * 0.05, 0]), add(m, [math.cos(ang) * -L / 2 + math.sin(ang) * 0.05, math.sin(ang) * -L / 2 - math.cos(ang) * 0.05, 0])]
                    bu = [uvpx(100, 600), uvpx(900, 600), uvpx(900, 610), uvpx(100, 610)]
                    b.face('Trim', [add(q, [0, 0, 0.03]) for q in pts], bu, [0, 0, 1]); b.face('Trim', [add(q, [0, 0, -0.03]) for q in pts], bu, [0, 0, -1])
    b.box([0, T + 0.15, 0], [6.4, 0.3, 6.4], 'conc')   # platform
    b.box([0, T + 0.42, 0], [6.5, 0.2, 6.5], 'conc', mat='Snow')
    for s in (-1, 1):
        b.box([0, T + 1.3, s * 3.15], [6.4, 0.06, 0.06], 'galv', top=False); b.box([s * 3.15, T + 1.3, 0], [0.06, 0.06, 6.4], 'galv', top=False)
    # radome: geodesic-ish sphere, flattened base ring
    rr, cy, la, lo = 5.6, T + 0.3 + 3.6, 9, 18
    rings = []
    for i in range(la + 1):
        phi = -0.70 + (math.pi / 2 + 0.70) * i / la; rings.append([(rr * math.cos(phi) * math.cos(2 * math.pi * j / lo), cy + rr * math.sin(phi), rr * math.cos(phi) * math.sin(2 * math.pi * j / lo)) for j in range(lo)])
    for i in range(la):
        for j in range(lo):
            a, c, d, e = rings[i][j], rings[i][(j + 1) % lo], rings[i + 1][(j + 1) % lo], rings[i + 1][j]
            pts = [V(*a), V(*e), V(*d), V(*c)] if i < la - 1 else [V(*a), V(*e), V(*c)]
            cm = mul([sum(q[k] for q in pts) for k in range(3)], 1 / len(pts)); b.face('Radome', pts, None, sub(cm, [0, cy, 0]))
    b.face('Radome', [V(*p) for p in rings[0]], None, [0, -1, 0])
    # snow cap on the dome crown
    capr = [(x * 1.03, cy + (y - cy) * 1.03, z * 1.03) for (x, y, z) in rings[la - 2]]
    b.face('Snow', [V(*p) for p in capr], None, [0, 1, 0])
    # hut + mast (mast offset like the graybox, local frame)
    b.cyl(V(9, 0, 4), V(9, 40, 4), 0.32, 6, 'galv'); b.box([9, 40.3, 4], [0.5, 0.5, 0.5], 'olive')
    b.box([9, 40.75, 4], [0.36, 0.36, 0.36], 'olive', mat='Beacon')   # obstruction light: still blinking (on what power?)
    for k in range(3): b.box([9, 10 + 12 * k, 4], [1.6, 0.06, 0.06], 'galv', top=False)
    return b

# ------------------------------------------------------------------ vehicles (plain paint slots; still low-poly)
def wheel(b, c, r=0.55, w=0.38, axis='z'):
    d = [0, 0, w / 2] if axis == 'z' else [w / 2, 0, 0]
    b.cyl(sub(c, d), add(c, d), r, 10, 'conc', mat='Rubber')
    b.cyl(add(sub(c, d), mul(d, -0.05)), add(add(c, d), mul(d, 0.05)), r * 0.45, 6, 'conc', mat='Olive', caps=True)
def truck(b, ox, paint='Olive', ambulance=False, tilt=0.0):
    """2.5 t cargo truck / box ambulance along +x (cab at +x)."""
    o = V(ox, 0, 0); W = 2.3
    def bx(c, sz, m): b.box(add(o, c), sz, 'conc', mat=m)
    bx([2.9, 1.35, 0], [1.5, 1.0, W - 0.2], paint)            # bonnet
    bx([1.4, 1.7, 0], [1.6, 1.7, W], paint)                    # cab
    b.face('Glass', [add(o, V(2.21, 1.9, -1.0)), add(o, V(2.21, 1.9, 1.0)), add(o, V(2.21, 2.45, 1.0)), add(o, V(2.21, 2.45, -1.0))], None, [1, 0, 0])
    for z in (-W / 2 - 0.01, W / 2 + 0.01): b.face('Glass', [add(o, V(0.9, 1.95, z)), add(o, V(1.9, 1.95, z)), add(o, V(1.9, 2.4, z)), add(o, V(0.9, 2.4, z))], None, [0, 0, z])
    bx([1.4, 2.62, 0], [1.4, 0.14, W - 0.1], 'Snow'); bx([2.9, 1.9, 0], [1.3, 0.1, W - 0.4], 'Snow')
    bx([0.0, 0.85, 0], [8.0, 0.25, 1.0], 'Rubber')            # chassis rail
    if ambulance:
        bx([-1.6, 1.9, 0], [3.6, 2.3, W + 0.1], 'White')
        for z in (W / 2 + 0.07, -W / 2 - 0.07):
            b.face('Red', [add(o, V(-2.0, 1.7, z)), add(o, V(-1.2, 1.7, z)), add(o, V(-1.2, 2.5, z)), add(o, V(-2.0, 2.5, z))], None, [0, 0, z])
            b.face('Red', [add(o, V(-2.4, 1.95, z)), add(o, V(-0.8, 1.95, z)), add(o, V(-0.8, 2.25, z)), add(o, V(-2.4, 2.25, z))], None, [0, 0, z])
        bx([-1.6, 3.1, 0], [3.4, 0.16, W - 0.1], 'Snow')
        b.face('Dark', [add(o, V(-3.42, 0.9, -0.9)), add(o, V(-3.42, 0.9, 0.0)), add(o, V(-3.42, 2.8, 0.0)), add(o, V(-3.42, 2.8, -0.9))], None, [-1, 0, 0])   # rear door ajar
        b.face('White', [add(o, V(-3.42, 0.9, 0.0)), add(o, V(-4.2, 0.9, 0.75)), add(o, V(-4.2, 2.8, 0.75)), add(o, V(-3.42, 2.8, 0.0))], None, [-0.7, 0, -1])
    else:
        bx([-1.7, 1.25, 0], [4.2, 0.7, W], paint)             # cargo bed
        b.arch(W, 1.1, 4.2, 'canvas', segs=6, ends=True, snow_frac=0.5, axis='x') if False else None
        r = (W * W / 4 + 1.0) / 2.0; cy = 1.0 - r; th = math.asin(W / 2 / r); prof = [(r * math.sin(-th + 2 * th * i / 6), cy + r * math.cos(-th + 2 * th * i / 6)) for i in range(7)]
        y0, y1, rh = ROW['canvas']
        for i in range(6):
            (za, ya), (zb, yb) = prof[i], prof[i + 1]
            q = [add(o, V(-3.8, 1.6 + ya, za)), add(o, V(0.4, 1.6 + ya, za)), add(o, V(0.4, 1.6 + yb, zb)), add(o, V(-3.8, 1.6 + yb, zb))]
            b.face('Trim', q, [uvpx(0, y0 + i / 6 * 128), uvpx(540, y0 + i / 6 * 128), uvpx(540, y0 + (i + 1) / 6 * 128), uvpx(0, y0 + (i + 1) / 6 * 128)], [0, (ya + yb) / 2 - cy, (za + zb) / 2])
            if 1 <= i <= 4: b.face('Snow', [add(q[0], [0, 0.1, 0]), add(q[1], [0, 0.1, 0]), add(q[2], [0, 0.1, 0]), add(q[3], [0, 0.1, 0])], None, [0, 1, 0])
        for x in (-3.8, 0.4):
            pts = [add(o, V(x, 1.6 + y, z)) for z, y in prof]
            b.face('Trim', pts, [uvpx(100 + z * 60, 1540 + (1.1 - y) * 100) for z, y in prof], [1 if x > 0 else -1, 0, 0])
    for x in (2.9, -1.2, -2.6):
        for z in (-W / 2 + 0.05, W / 2 - 0.05):
            wheel(b, add(o, V(x, 0.55 - (0.25 if (x < 0 and z > 0 and tilt) else 0), z)))
    bx([3.75, 0.75, 0], [0.18, 0.28, W + 0.1], 'Rubber')   # bumper
    for z in (-0.8, 0.8): b.face('Glass', [add(o, V(3.66, 1.35, z - 0.14)), add(o, V(3.66, 1.35, z + 0.14)), add(o, V(3.66, 1.6, z + 0.14)), add(o, V(3.66, 1.6, z - 0.14))], None, [1, 0, 0])
    b.drift(3.9, W / 2 + 0.05, h=0.45, out=1.1, seed=ox, step=1.2, c=(ox, 0.0))   # snow banked up the wheels
def convoy():
    """W19i: the trucks themselves are the vehicle kit's (tools/blender/gen_vehicles.py, placed by Outpost); this
    keeps what lies round them - jerry cans, a dropped stretcher, crates."""
    b = Bld('convoy', board=False); b.ice = False
    for x, z in ((-1.2, 1.9), (-0.8, 2.1)): b.box([x, 0.24, z], [0.32, 0.48, 0.16], 'conc', mat='Olive')
    b.box([2.0, 0.08, 2.2], [1.9, 0.12, 0.55], 'canvas', top_row='canvas')
    b.crate(V(-9.6, 0, -1.6), (0.9, 0.6, 0.7)); b.crate(V(-9.3, 0.6, -1.5), (0.6, 0.4, 0.5))
    return b
def grader():
    """W19j: the grader itself is the vehicle kit's (Outpost places it, in its own drift); this keeps a few cones."""
    b = Bld('grader', board=False); b.ice = False
    for x, z in ((6.5, 2.4), (7.4, 2.6)): b.cyl(V(x, 0, z), V(x, 0.7, z), 0.16, 8, 'conc', mat='Red')
    return b
def wreck():
    """W19j: the bush plane is the vehicle kit's C-GNWD (Outpost places it); this keeps the debris trail it
    ploughed: torn panels, a seat, a suitcase, the cargo it carried."""
    b = Bld('wreck', board=False); b.ice = False
    import random as _r
    rr = _r.Random(31)
    for k in range(7):   # torn skin panels
        x = rr.uniform(-9.0, -3.0); z = rr.uniform(-3.0, 3.0)
        b.box([x, 0.04, z], [rr.uniform(0.4, 1.1), 0.03, rr.uniform(0.3, 0.7)], 'conc', mat='White' if k % 3 else 'Red')
    b.box([-6.4, 0.3, 1.6], [0.55, 0.6, 0.5], 'conc', mat='Olive')     # a seat thrown out
    b.box([-4.8, 0.18, -2.4], [0.7, 0.36, 0.45], 'conc', mat='Wood')   # suitcase
    b.crate(V(-7.6, 0, -1.2), (0.8, 0.5, 0.6)); b.crate(V(-8.4, 0, 0.6), (0.6, 0.45, 0.5))
    return b

if __name__ == '__main__':
    for fn, budget in [(hangar, 7800), (atc, 8200), (hq, 6000), (garage, 6000), (gen, 900), (lambda: barracks_room('bar1'), 6000), (lambda: barracks_nco('bar2'), 6000),
                       (mess, 6000), (lambda: tent_room('med1', True), 5200), (lambda: tent_room('med2', False), 5200),
                       (lambda: shelter('med3', 8.0, 28.0, 3.2, 'x', sag=lambda z: 1.0 - 0.62 * math.exp(-((z + 6.0) / 4.5) ** 2)), 1100), (booth, 800), (fuel, 6000), (radar, 3200), (convoy, 2400), (grader, 1200), (wreck, 1200)]:
        export(fn(), budget)
    receipt['_provenance'] = {'generator': 'tools/outpost/gen_outpost_buildings.py', 'blender': bpy.app.version_string, 'license': 'original project-authored',
                              'generator_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
    (RT / 'manifest.json').write_text(json.dumps(receipt, indent=1) + '\n')
    print('MANIFEST', {k: v['triangles'] for k, v in receipt.items() if not k.startswith('_')})
