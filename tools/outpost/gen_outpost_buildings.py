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
    def __init__(self, name): self.name = name; self.geo = {}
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
                if mat == 'Trim': self.wall(f, row, y1, y1 - y0, hint=hn)
                else: self.face(mat, f, hint=hn)
        if top:
            q = [V(x0, y1, z1), V(x1, y1, z1), V(x1, y1, z0), V(x0, y1, z0)]
            self.flat(q, top_row or row) if mat == 'Trim' else self.face(mat, q, hint=[0, 1, 0])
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
    def drift(self, hx, hz, h=0.55, out=1.4, seed=1.0, step=1.6):
        """Wind-packed snow banked against the walls (TLD: no building meets the snow with a clean line). A strip from
        the wall (varying 0.2-0.75 m up) out to below the ground, walked round the footprint; ~4 tris per 1.6 m."""
        per = [V(-hx, 0, hz), V(hx, 0, hz), V(hx, 0, -hz), V(-hx, 0, -hz)]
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
        def hh(i): t = i * 0.83 + seed; return h * (0.55 + 0.30 * math.sin(t) + 0.20 * math.sin(t * 2.7 + 1.3))
        def oo(i): t = i * 0.61 + seed * 2; return out * (0.8 + 0.25 * math.sin(t * 1.9))
        for i in range(N):
            j = (i + 1) % N; p0, p1 = pts[i], pts[j]; o0, o1 = outward(p0), outward(p1)
            w0 = add(add(p0, mul(o0, 0.02)), [0, hh(i), 0]); w1 = add(add(p1, mul(o1, 0.02)), [0, hh(j), 0])
            m0 = add(add(p0, mul(o0, oo(i) * 0.45)), [0, hh(i) * 0.55, 0]); m1 = add(add(p1, mul(o1, oo(j) * 0.45)), [0, hh(j) * 0.55, 0])
            g0 = add(add(p0, mul(o0, oo(i))), [0, -0.12, 0]); g1 = add(add(p1, mul(o1, oo(j))), [0, -0.12, 0])
            self.face('Snow', [w0, m0, m1, w1], None, [0, 1, 0]); self.face('Snow', [m0, g0, g1, m1], None, [0, 1, 0])
    def sill(self, c, n, w):
        t = norm([n[2], 0.0, -n[0]]); p = add(c, mul(n, 0.07))
        self.box(add(p, [0, 0, 0]), [abs(t[0]) * w + abs(n[0]) * 0.14 + 0.001, 0.07, abs(t[2]) * w + abs(n[2]) * 0.14 + 0.001], 'conc', sides=(True, True, True, True))
    # --- assemblies
    def gable(self, L, D, eave, rise, row, roof_row='galv', over=0.45, snow=True, foundation=0.45):
        """Rectangular L (x) x D (z) building, walls to `eave`, gable roof ridge along x."""
        hx, hz = L / 2, D / 2
        self.box([0, eave / 2, 0], [L, eave, D], row, top=False)
        if foundation: self.box([0, -foundation / 2 + 0.05, 0], [L + 0.12, foundation + 0.1, D + 0.12], 'conc', top=False)
        self.drift(hx + 0.06, hz + 0.06, seed=L * 0.37 + D)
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
        for sx in (-1, 1):   # gable fascia (verge boards)
            x = sx * rx; p = [V(x, ye, -rz), V(x, ye, rz), V(x, ridge, 0)]
            self.wall(p, 'olive', hint=[sx, 0, 0])
    def arch(self, span, rise, length, row, segs=16, ribs=0, snow_frac=0.55, ends=True, end_row=None, axis='z'):
        """Segmental arch (Quonset / Weatherhaven), axis along z (or x), sheets' ribs follow the arc."""
        r = (span * span / 4 + rise * rise) / (2 * rise); cy = rise - r; th0 = math.asin((span / 2) / r)
        angs = [-th0 + 2 * th0 * i / segs for i in range(segs + 1)]
        prof = [(r * math.sin(a), cy + r * math.cos(a)) for a in angs]
        arcl = [abs(a) * r for a in angs]; half = th0 * r
        y0, y1, rh = ROW[row]
        def P(x, y, z): return V(x, y, z) if axis == 'z' else V(z, y, -x)
        hl = length / 2
        for i in range(segs):
            (xa, ya), (xb, yb) = prof[i], prof[i + 1]
            q = [P(xa, ya, hl), P(xb, yb, hl), P(xb, yb, -hl), P(xa, ya, -hl)]
            va = y0 + arcl[i] / half * (y1 - y0); vb = y0 + arcl[i + 1] / half * (y1 - y0)
            mx, my = (xa + xb) / 2, (ya + yb) / 2
            self.face('Trim', q, [uvpx(hl * 128, va), uvpx(hl * 128, vb), uvpx(-hl * 128, vb), uvpx(-hl * 128, va)], P(mx, my - cy, 0) if axis == 'z' else V(0, my - cy, -mx))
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
        for x in xs: self.decal(V(x, y, z), n, w, h, 'window'); self.sill(V(x, y - h / 2 - 0.04, z), n, w + 0.15)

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
            col = {'Trim': (.6, .6, .55), 'Snow': (.9, .93, .97), 'Glass': (.1, .13, .15), 'Radome': (.85, .86, .84), 'Dark': (.03, .03, .03)}[mat]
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
    receipt[b.name] = {'triangles': tri, 'budget': budget, 'materials': sorted(b.geo.keys()), 'bytes': out.stat().st_size, 'sha256': hashlib.sha256(out.read_bytes()).hexdigest()}
    print('EXPORT', b.name, tri)

F = [0, 0, 1]; BK = [0, 0, -1]; RX = [1, 0, 0]; LX = [-1, 0, 0]
# ------------------------------------------------------------------ buildings
def hangar():
    b = Bld('hangar'); W, Hh, L = 28.0, 9.0, 30.0
    prof = b.arch(W, Hh, L, 'galv', segs=18, ribs=7, snow_frac=0.6, end_row='galv')
    b.drift(W / 2 + 0.2, L / 2 + 0.2, h=0.8, out=2.0, seed=3.0)
    b.box([0, 0.2, 0], [W + 0.3, 0.5, L + 0.3], 'conc', top=False)   # curb
    # front: big sliding doors (two leaves, one drawn 2 m open on a black interior), personnel door, lamp boxes
    hz = L / 2
    b.decal(V(-3.6, 3.6, hz), F, 7.2, 7.2, 'hdoor', 0.06); b.decal(V(5.6, 3.6, hz), F, 7.2, 7.2, 'hdoor', 0.10)
    b.face('Dark', [V(0.0, 0, hz + 0.02), V(2.0, 0, hz + 0.02), V(2.0, 7.2, hz + 0.02), V(0.0, 7.2, hz + 0.02)], None, [0, 0, 1])
    b.box([1.0, 7.45, hz + 0.25], [16.4, 0.5, 0.5], 'olive')     # door header beam
    b.decal(V(-11.0, 1.0, hz), F, 1.0, 2.0, 'door'); b.decal(V(-11.0, 3.0, hz), F, 2.0, 0.38, 'sign_ops')
    b.box([1.0, 8.0, hz + 0.6], [0.5, 0.3, 0.4], 'olive')        # flood lamp
    b.decal(V(0, 1.0, -hz), BK, 1.0, 2.0, 'door')
    for x in (-12.6, 12.6): b.decal(V(x * 0.8, 5.0, -hz), BK, 1.1, 0.9, 'vent')
    return b
def atc():
    b = Bld('atc'); S, Hb, Hc = 6.0, 8.9, 2.5
    b.box([0, Hb / 2, 0], [S, Hb, S], 'olive', top=False)
    b.box([0, -0.2, 0], [S + 0.2, 0.6, S + 0.2], 'conc', top=False)
    b.drift(S / 2 + 0.1, S / 2 + 0.1, h=0.6, out=1.5, seed=7.0)
    b.box([0, Hb + 0.1, 0], [S + 1.6, 0.2, S + 1.6], 'conc')     # cab floor slab + catwalk
    C = S + 1.0; y0 = Hb + 0.2
    b.box([0, y0 + 0.45, 0], [C, 0.9, C], 'olive', top=False)    # cab sill
    g = C / 2 - 0.02
    for n, p in [(F, lambda t: V(t, 0, g)), (BK, lambda t: V(-t, 0, -g)), (RX, lambda t: V(g, 0, -t)), (LX, lambda t: V(-g, 0, t))]:
        a0 = p(-C / 2); a1 = p(C / 2)
        b.face('Glass', [add(a0, [0, y0 + 0.9, 0]), add(a1, [0, y0 + 0.9, 0]), add(a1, [0, y0 + Hc, 0]), add(a0, [0, y0 + Hc, 0])])
        for k in range(5):   # mullions
            t = -C / 2 + C * k / 4; m = p(t); b.box(add(m, [0, y0 + 0.9 + (Hc - 0.9) / 2, 0]), [0.12, Hc - 0.9, 0.12], 'olive', top=False)
    b.box([0, y0 + Hc + 0.15, 0], [C + 0.9, 0.3, C + 0.9], 'olive')   # roof slab with overhang
    b.box([0, y0 + Hc + 0.42, 0], [C + 1.0, 0.24, C + 1.0], 'conc', mat='Snow')
    for s in (-1, 1):   # catwalk rails
        rr = (S + 1.6) / 2 - 0.05
        b.box([0, Hb + 1.2, s * rr], [S + 1.6, 0.06, 0.06], 'olive', top=False); b.box([s * rr, Hb + 1.2, 0], [0.06, 0.06, S + 1.6], 'olive', top=False)
        for t in (-1, 0, 1):
            b.box([t * rr, Hb + 0.7, s * rr], [0.06, 1.0, 0.06], 'olive', top=False); b.box([s * rr, Hb + 0.7, t * rr], [0.06, 1.0, 0.06], 'olive', top=False)
    b.box([1.5, y0 + Hc + 2.3, 1.5], [0.12, 4.0, 0.12], 'galv', top=False)   # antenna mast
    b.box([-2.0, y0 + Hc + 0.9, -1.5], [0.08, 1.2, 0.08], 'galv', top=False)
    # ladder up the +x face (rails + 4 broad rungs read at distance; climbing comes with interiors)
    for z in (-0.35, 0.35): b.box([S / 2 + 0.25, Hb / 2 + 0.2, z], [0.06, Hb + 0.4, 0.06], 'galv', top=False)
    for k in range(9): b.box([S / 2 + 0.25, 0.8 + k * 1.0, 0], [0.05, 0.05, 0.7], 'galv', top=False)
    b.decal(V(0, 1.0, S / 2), F, 1.0, 2.0, 'door'); b.decal(V(0, 2.5, S / 2), F, 2.4, 0.45, 'sign_ops')
    for y in (4.2, 6.8):
        for n, c in [(F, V(0, y, S / 2)), (LX, V(-S / 2, y, 0)), (BK, V(0, y, -S / 2))]: b.decal(c, n, 1.0, 1.0, 'window')
    return b
def hq():
    b = Bld('hq'); L, D, E, Rr = 28.0, 14.0, 3.4, 1.6
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.5)
    b.decal(V(0, 1.0, D / 2), F, 2.0, 2.0, 'dbl'); b.decal(V(0, 2.75, D / 2), F, 3.2, 0.6, 'sign_ops')
    b.box([0, 3.05, D / 2 + 0.9], [3.6, 0.16, 1.8], 'olive'); b.box([0, 3.22, D / 2 + 0.9], [3.7, 0.16, 1.9], 'conc', mat='Snow')   # door canopy
    b.box([0, 0.1, D / 2 + 0.9], [3.4, 0.3, 1.8], 'conc')   # step
    xs = [-12, -9, -6, -3.2, 3.2, 6, 9, 12]
    b.windows(1.75, xs, D / 2, F, 1.0, 1.0); b.windows(1.75, [-x for x in xs], -D / 2, BK, 1.0, 1.0)
    for z in (-3.5, 3.5): b.decal(V(L / 2, 1.75, z), RX, 1.0, 1.0, 'window'); b.decal(V(-L / 2, 1.75, -z), LX, 1.0, 1.0, 'window')
    b.decal(V(-L / 2, 1.0, 0), LX, 1.0, 2.0, 'door'); b.decal(V(8, 1.0, -D / 2), BK, 1.0, 2.0, 'door')
    b.cyl(V(-8, 4.0, -2.5), V(-8, 6.4, -2.5), 0.18, 8, 'galv'); b.box([-8, 6.5, -2.5], [0.6, 0.06, 0.6], 'galv')   # stove flue
    b.box([6, 4.6, -1.5], [1.2, 0.6, 1.2], 'galv')   # roof vent box
    for x in (-13.2, 13.2): b.box([x, 0.6, D / 2 + 0.5], [1.0, 1.2, 0.6], 'olive')   # electrical cabinets
    return b
def garage():
    b = Bld('garage'); L, D, E, Rr = 18.0, 14.0, 5.0, 1.3
    b.gable(L, D, E, Rr, 'olive', 'galv', over=0.4)
    for x in (-4.3, 4.3): b.decal(V(x, 2.0, D / 2), F, 3.8, 4.0, 'rollup', 0.04)
    for x in (-4.3, 4.3): b.box([x, 4.15, D / 2 + 0.12], [4.2, 0.3, 0.25], 'olive')   # door headers
    b.decal(V(0, 4.5, D / 2), F, 3.0, 0.55, 'sign_motor')
    b.decal(V(8.2, 1.0, D / 2), F, 1.0, 2.0, 'door')
    for z in (-4, 0, 4): b.decal(V(L / 2, 3.2, z), RX, 1.0, 1.0, 'window'); b.decal(V(-L / 2, 3.2, -z), LX, 1.0, 1.0, 'vent')
    b.box([0, 0.06, D / 2 + 2.5], [16, 0.12, 5.0], 'conc')   # apron slab
    for x in (-8.5, 8.5): b.box([x, 0.5, D / 2 + 0.3], [0.25, 1.0, 0.25], 'olive')   # bollards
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
def mess():
    b = Bld('mess'); L, D, E, Rr = 16.0, 14.0, 3.1, 1.6
    b.gable(L, D, E, Rr, 'ply', 'galv', over=0.45)
    b.decal(V(-3, 1.0, D / 2), F, 2.0, 2.0, 'dbl')
    b.windows(1.7, [-6.5, 1, 4, 6.5], D / 2, F, 1.0, 1.0); b.windows(1.7, [-6, -3, 3, 6], -D / 2, BK, 1.0, 1.0)
    b.decal(V(2, 1.0, -D / 2), BK, 1.0, 2.0, 'door')
    for z in (-4, 4): b.decal(V(L / 2, 2.2, z), RX, 1.1, 0.9, 'vent')
    b.cyl(V(-4, 4.0, -2), V(-4, 6.6, -2), 0.2, 8, 'galv'); b.cyl(V(3, 4.0, -2), V(3, 5.6, -2), 0.14, 8, 'galv')
    b.box([L / 2 + 0.8, 0.9, -4], [1.2, 1.8, 2.4], 'olive')   # dumpster / refuse box
    return b
def shelter(name, span, length, rise, axis, sign=True):
    b = Bld(name)
    b.arch(span, rise, length, 'canvas', segs=12, ribs=0, snow_frac=0.5, end_row='canvas', axis=axis)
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
        b.cyl(V(x, 2.0, -7.0), V(x, 2.0, 7.0), 1.6, 14, 'olive')
        for z in (-5.0, 0.0, 5.0): b.box([x, 0.25, z], [3.0, 0.5, 0.5], 'conc')
        b.cyl(V(x, 3.6, 3.5), V(x, 3.95, 3.5), 0.35, 8, 'galv')   # manway
        b.box([x, 1.0, 7.3], [0.9, 1.2, 0.3], 'galv')   # end valve box
    b.box([0, 3.75, -4.0], [13.0, 0.08, 0.9], 'galv'); b.box([0, 4.25, -4.42], [13.0, 0.05, 0.05], 'galv')   # catwalk
    for x in (-6.6, 0, 6.6): b.box([x, 2.0, -4.0], [0.08, 4.0, 0.08], 'galv', top=False)
    for (cx, cz, sx, sz) in [(0, -11.5, 22.0, 0.8), (0, 11.5, 22.0, 0.8), (-10.6, 0, 0.8, 22.2), (10.6, 0, 0.8, 22.2)]:
        if cz == 11.5: b.box([-6.0, 0.45, cz], [10.0, 0.9, sz], 'conc'); b.box([7.0, 0.45, cz], [8.0, 0.9, sz], 'conc')   # berm wall with a hose gap
        else: b.box([cx, 0.45, cz], [sx, 0.9, sz], 'conc')
    b.box([4.0, 1.1, 10.6], [1.4, 2.2, 1.0], 'olive')   # dispenser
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
    for k in range(3): b.box([9, 10 + 12 * k, 4], [1.6, 0.06, 0.06], 'galv', top=False)
    return b

if __name__ == '__main__':
    for fn, budget in [(hangar, 2500), (atc, 2200), (hq, 1800), (garage, 1400), (gen, 900), (lambda: barracks('bar1'), 1400), (lambda: barracks('bar2'), 1400),
                       (mess, 1400), (lambda: shelter('med1', 12.0, 14.0, 3.6, 'z'), 900), (lambda: shelter('med2', 12.0, 14.0, 3.6, 'z', sign=False), 900),
                       (lambda: shelter('med3', 8.0, 28.0, 3.2, 'x'), 900), (booth, 800), (fuel, 2400), (radar, 3200)]:
        export(fn(), budget)
    receipt['_provenance'] = {'generator': 'tools/outpost/gen_outpost_buildings.py', 'blender': bpy.app.version_string, 'license': 'original project-authored',
                              'generator_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
    (RT / 'manifest.json').write_text(json.dumps(receipt, indent=1) + '\n')
    print('MANIFEST', {k: v['triangles'] for k, v in receipt.items() if not k.startswith('_')})
