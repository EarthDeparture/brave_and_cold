"""NPC core: the universal base every town NPC is built on.

One rig, one body, one pipeline. A new NPC is a JSON definition (tools/blender/npc/defs/<id>.json) naming wardrobe
items (tools/blender/npc/wardrobe.py), skin / eyes / face sliders and budgets - no new pipeline code.

Base (kept for every NPC, from generated/resident_presence/resident_presence.blend):
  45-bone modular_human rig, Head (+ Blink morph), Eyes, Hands (finger bones), Boots (soles the gait reads), the eight
  zombie_* logical joint empties the runtime drives.
Built per NPC: one 'Outer' mesh = wardrobe volumes (metaball ellipsoids / tubes / rings, pushed fitted garments,
  shells grown off the head) -> voxel union PER PART (body / arm_l / arm_r / pants / head) -> fabric displacement ->
  decimate -> weights (transfer from the fitted body, re-cut per part, analytic hips) -> numpy texel painter.
Invariants (each one cost a failed gate - see claude/w25-r1-residents-winter doc):
  arms / pants / head-rigid pieces are separate closed meshes; parts are classified per mesh island; shoulder blends
  are re-cut after smoothing; the crotch / hips use the analytic L-R blend; analytic regions fade at both ends.
Blender coords: +Y forward, +Z up, character's right = +X (bones *_r at +X), feet at z = 0.
"""
from pathlib import Path
import bpy, bmesh, math, sys, json, hashlib, time
import numpy as np
from mathutils import Vector, Matrix, Euler, Quaternion, noise
from mathutils.bvhtree import BVHTree

R = Path(__file__).resolve().parents[3]
SRC = R / 'tools/blender/generated/resident_presence/resident_presence.blend'
OUT = R / 'tools/blender/generated/npc'
RT = R / 'brave-and-cold/assets/resident_presence'
OUT.mkdir(parents=True, exist_ok=True)
RENDER = None
VOXEL = 0.0065
T0 = time.time()
MAX_TRIS, MAX_SURFACES, MAX_STRETCH = 40000, 10, 2.5

def log(*a):
    print('RW %6.1fs' % (time.time() - T0), *a, flush=True)


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def activate(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def srgb2lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


bpy.ops.wm.open_mainfile(filepath=str(SRC))
bpy.context.preferences.filepaths.save_version = 0
rig = bpy.data.objects['HumanFoundationRig']
BONES = [b.name for b in rig.data.bones]
HEAD = bpy.data.objects['Head']
SKIN_MAT = bpy.data.materials['HumanSkin']
SKIN_TEX = next(n for n in SKIN_MAT.node_tree.nodes if n.type == 'TEX_IMAGE')
SKIN_BASE = SKIN_TEX.image


def dup(o, name, keep_keys=False):
    c = o.copy()
    c.data = o.data.copy()
    c.name = name
    c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    if c.data.shape_keys and not keep_keys:
        activate(c)
        bpy.ops.object.shape_key_remove(all=True)
    for m in list(c.modifiers):
        if m.type != 'ARMATURE':
            c.modifiers.remove(m)
    return c


def strip_mods(o):
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.parent = None


def push(o, d):
    """Offset every vertex along its normal (a fitted garment -> a thicker one over it)."""
    me = o.data
    me.update()
    for v in me.vertices:
        v.co += v.normal * d


# ------------------------------------------------------------------ weight source: the fitted body (45 groups)
def weight_source():
    parts = []
    for n in ['Jacket', 'Trousers', 'Boots', 'Hands', 'Head', 'AnatomicalTorso', 'AnatomicalArm_l', 'AnatomicalArm_r',
              'AnatomicalLeg_l', 'AnatomicalLeg_r']:
        c = dup(bpy.data.objects[n], 'WSRC_' + n)
        strip_mods(c)
        parts.append(c)
    activate(parts[0])
    for p in parts:
        p.select_set(True)
    bpy.ops.object.join()
    src = bpy.context.view_layer.objects.active
    src.name = 'WSRC'
    src.hide_render = True
    return src


WSRC = weight_source()
WBVH = None


# ------------------------------------------------------------------ primitive volumes
class Prim:
    def __init__(self, kind, tag, c=None, h=None, rot=(0, 0, 0), obj=None, off=0.0, bvh=None, part='body'):
        self.kind, self.tag, self.obj, self.off, self.bvh, self.part = kind, tag, obj, off, bvh, part
        self.c = Vector(c) if c else None
        self.h = Vector(h) if h else None
        self.q = Euler([math.radians(a) for a in rot]).to_quaternion()
        self.qi = self.q.inverted()

    def field(self, p):
        """< 1 inside; the nearest volume owns the surface point's fabric."""
        if self.kind == 'ell':
            d = self.qi @ (p - self.c)
            return math.sqrt((d.x / self.h.x) ** 2 + (d.y / self.h.y) ** 2 + (d.z / self.h.z) ** 2)
        loc, nrm, i, dist = self.bvh.find_nearest(p)
        if loc is None:
            return 99.0
        return 1.0 + (dist - abs(self.off)) / 0.02


class Spec:
    """One NPC being built: its volumes, fabrics (per tag: colour + pattern) and settings from the definition."""
    def __init__(self, name):
        self.name = name
        self.prims = []
        self.ells = []
        self.palette = {'default': (0.3, 0.3, 0.3)}
        self.fabric = {}
        self.girth = 1.0
        self.hem = 0.75
        self.frost = 0.10
        self.tris = 10500
        self.keep = ['Head', 'Eyes', 'Hands', 'Boots']
        self.gloves = None
        self.mitts = False
        self.skin = {'tone': (0.62, 0.46, 0.38), 'flush': 1.0, 'stubble': 0.0}
        self.eyes = {}
        self.face = {}
        self.export_dir = str(RT)

    def add_fabric(self, tag, colour, pattern='plain', **kw):
        """Patterns: plain, quilt(period), plaid(dark, period), knit(rib, stripe, band), fur, hair(grey), canvas,
        denim, corduroy. The painter and the fold displacement both read this."""
        self.palette[tag] = tuple(colour)
        self.fabric[tag] = dict(kw, pattern=pattern)

    def E(self, c, h, tag, rot=(0, 0, 0), mirror=False, part='body'):
        cs = [c] if not mirror else [c, (-c[0], c[1], c[2])]
        for i, cc in enumerate(cs):
            r = rot if i == 0 else (rot[0], -rot[1], -rot[2])
            pt = part if part != 'arm' else ('arm_r' if cc[0] > 0 else 'arm_l')
            if tag in RIGID:
                pt = 'head'
            elif tag in ('pants', 'felt'):
                pt = 'pants'
            hh = h
            if pt == 'body' and self.girth != 1.0 and cc[2] < 1.47:    # heavy-set .. lean: torso volumes only
                hh = (h[0] * self.girth, h[1] * self.girth, h[2])
            p = Prim('ell', tag, cc, hh, r, part=pt)
            self.prims.append(p)
            self.ells.append(p)

    def chain(self, pts, radii, tag, n=8, flat=1.0, mirror=False, part='body'):
        """A tube of ellipsoids through pts (piecewise linear), radius lerped along it."""
        for m in ([1, -1] if mirror else [1]):
            P = [Vector((x * m, y, z)) for x, y, z in pts]
            L = [0.0]
            for i in range(1, len(P)):
                L.append(L[-1] + (P[i] - P[i - 1]).length)
            for k in range(n + 1):
                s = L[-1] * k / n
                i = max(1, next((j for j in range(1, len(P)) if L[j] >= s - 1e-9), len(P) - 1))
                t = (s - L[i - 1]) / max(1e-9, L[i] - L[i - 1])
                c = P[i - 1].lerp(P[i], t)
                r = radii[0] + (radii[1] - radii[0]) * k / n
                d = (P[i] - P[i - 1]).normalized()
                q = Vector((0, 0, 1)).rotation_difference(d)
                pt = part if part != 'arm' else ('arm_r' if c.x > 0 else 'arm_l')
                p = Prim('ell', tag, tuple(c), (r, r * flat, max(r, L[-1] / n * 0.9)), part=pt)
                p.q = q
                p.qi = q.inverted()
                self.prims.append(p)
                self.ells.append(p)

    def ring(self, centre, rx, ry, r, tag, n=14, z_back=0.0, y_shift=0.0):
        """A torus of balls (scarf wrap, fur cuff): centre z rises by z_back at the back."""
        cx, cy, cz = centre
        for k in range(n):
            a = k * math.tau / n
            x, y = cx + rx * math.sin(a), cy + ry * math.cos(a) + y_shift
            z = cz + z_back * (1 - math.cos(a)) * 0.5
            self.E((x, y, z), (r, r, r * 0.9), tag)

    def shell(self, obj, off, tag):
        """A pushed copy of a fitted garment joins the union."""
        c = dup(obj, '%s_%s_shell' % (self.name, obj.name))
        strip_mods(c)
        push(c, off)
        c.data.update()
        bm = bmesh.new()
        bm.from_mesh(c.data)
        bvh = BVHTree.FromBMesh(bm)
        bm.free()
        self.prims.append(Prim('mesh', tag, obj=c, off=0.0, bvh=bvh, part='pants' if tag == 'pants' else 'body'))


# Rigid on the head bone and a separate closed mesh: fused to the collar / hood / scarf (spine), the head turning in a
# fall tore a 4-5x web (hair knot - hood, ear flap - scarf)
RIGID = ('hair', 'beard', 'brow', 'toque', 'toque_cuff', 'pom', 'hat', 'brim', 'flap')


def ell_extent_k():
    """Metaball ellipsoid of half size h: where its surface actually lands (calibration of the field)."""
    mb = bpy.data.metaballs.new('cal')
    mb.resolution = 0.005
    mb.threshold = 0.6
    mo = bpy.data.objects.new('cal', mb)
    bpy.context.scene.collection.objects.link(mo)
    e = mb.elements.new(type='ELLIPSOID')
    e.co = (0, 0, 5)
    e.radius = 1.55
    e.stiffness = 2.2
    e.size_x = e.size_y = e.size_z = 0.1
    bpy.context.view_layer.update()
    activate(mo)
    bpy.ops.object.convert(target='MESH')
    o = bpy.context.view_layer.objects.active
    k = max(abs(v.co.x) for v in o.data.vertices) / 0.1
    bpy.data.objects.remove(o)
    return k


KCAL = ell_extent_k()
log('metaball extent k', round(KCAL, 3))


def remesh_part(name, ells, shells):
    mb = bpy.data.metaballs.new(name + '_mb')
    mb.resolution = 0.008
    mb.render_resolution = 0.008
    mb.threshold = 0.6
    mo = bpy.data.objects.new(name + '_mb', mb)
    bpy.context.scene.collection.objects.link(mo)
    for p in ells:
        e = mb.elements.new(type='ELLIPSOID')
        e.co = p.c
        e.radius = 1.55
        e.stiffness = 2.2
        e.size_x, e.size_y, e.size_z = (p.h / KCAL)
        e.rotation = p.q
    if not ells:
        e = mb.elements.new(type='BALL')
        e.co = tuple(shells[0].data.vertices[0].co)
        e.radius = 0.004
    bpy.context.view_layer.update()
    activate(mo)
    bpy.ops.object.convert(target='MESH')
    body = bpy.context.view_layer.objects.active
    body.name = name
    if shells:
        activate(body)
        for sh in shells:
            t = dup(sh, sh.name + '_j')
            strip_mods(t)
            for g in list(t.vertex_groups):
                t.vertex_groups.remove(g)
            t.data.materials.clear()
            t.select_set(True)
        bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.data.materials.clear()
    rm = body.modifiers.new('rm', 'REMESH')
    rm.mode = 'VOXEL'
    rm.voxel_size = VOXEL
    rm.adaptivity = 0.0
    activate(body)
    bpy.ops.object.modifier_apply(modifier='rm')
    sm = body.modifiers.new('sm', 'SMOOTH')
    sm.factor = 0.5
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier='sm')
    return body


def build_union(spec):
    """Body and each arm are separate closed meshes (a union fused the sleeve / mitten to the coat hem: the reach
    pose dragged a 28x-stretched web). They interpenetrate at the shoulder like a set-in sleeve."""
    parts = sorted({p.part for p in spec.prims})
    objs = []
    spec.part_pts = []
    for pt in parts:
        ells = [p for p in spec.ells if p.part == pt]
        shells = [p.obj for p in spec.prims if p.kind == 'mesh' and p.part == pt]
        o = remesh_part(spec.name + '_' + pt, ells, shells)
        spec.part_pts += [(v.co.copy(), pt) for v in o.data.vertices]
        objs.append(o)
    activate(objs[0])
    for o in objs:
        o.select_set(True)
    bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    body.name = spec.name + '_Outer'
    spec.mesh_now = body.data
    log(spec.name, 'union verts', len(body.data.vertices), 'parts', parts)
    return body


def parts_of(spec, verts, mesh=None):
    """Part per vertex. With the mesh: by connected island, majority vote (a vertex on the inner sleeve sits nearer
    the torso than its own arm's dense points - the per-vertex lookup stripped its arm weights: armpit spikes)."""
    from mathutils.kdtree import KDTree
    kd = KDTree(len(spec.part_pts))
    for i, (co, pt) in enumerate(spec.part_pts):
        kd.insert(co, i)
    kd.balance()
    raw = [spec.part_pts[kd.find(v)[1]][1] for v in verts]
    if mesh is None:
        return raw
    nv = len(mesh.vertices)
    par = list(range(nv))
    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for e in mesh.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            par[a] = b
    votes = {}
    for i in range(nv):
        r = find(i)
        votes.setdefault(r, {}).setdefault(raw[i], 0)
        votes[r][raw[i]] += 1
    win = {r: max(v, key=v.get) for r, v in votes.items()}
    return [win[find(i)] for i in range(nv)]


def tags_of(spec, verts):
    """Owner volume per surface point (numpy over the ellipsoids, BVH for the pushed shells) - within the point's
    own part: the hip beside a hanging mitten is coat, not mitten."""
    if getattr(spec, 'part_pts', None):
        parts = parts_of(spec, verts, spec.mesh_now if len(verts) == len(spec.mesh_now.vertices) else None)
        out = [None] * len(verts)
        for pt in sorted(set(parts)):
            idx = [i for i, q in enumerate(parts) if q == pt]
            sub = tags_of_part(spec, [verts[i] for i in idx], pt)
            for i, t in zip(idx, sub):
                out[i] = t
        return out
    return tags_of_part(spec, verts, None)


def tags_of_part(spec, verts, part):
    P = np.array([tuple(v) for v in verts], dtype=np.float64)
    ells = [p for p in spec.ells if part is None or p.part == part]
    C = np.array([tuple(p.c) for p in ells])
    H = np.array([tuple(p.h) for p in ells])
    QI = np.array([np.array(p.qi.to_matrix()) for p in ells])
    PR = np.array([PRIORITY.get(p.tag, 1.0) for p in ells])
    best = np.full(len(P), 1e9)
    owner = np.full(len(P), -1)
    for a in (range(0, len(P), 8000) if ells else []):
        d = P[a:a + 8000, None, :] - C[None]
        loc = np.einsum('kij,nkj->nki', QI, d) / H[None]
        f = np.sqrt((loc ** 2).sum(-1)) * PR[None]
        i = f.argmin(1)
        best[a:a + 8000] = f[np.arange(len(i)), i]
        owner[a:a + 8000] = i
    tags = [ells[i].tag if i >= 0 else 'default' for i in owner]
    for p in spec.prims:
        if p.kind != 'mesh' or (part is not None and part != p.part):
            continue
        pr = PRIORITY.get(p.tag, 1.0)
        top = 9.0
        for n, co in enumerate(verts):
            if best[n] < 0.75 or co.z > top:   # (the snow pants inside the coat skirt stole the hips' colour)
                continue
            f = p.field(co) * pr
            if f < best[n]:
                best[n] = f
                tags[n] = p.tag
    return tags


# A layered thing sits over the thing it covers: lower = wins ties (scarf over coat, apron over sweater, cuffs over
# sleeves, fur over hood)
PRIORITY = {'scarf': 0.86, 'apron': 0.84, 'apron_pocket': 0.80, 'strap': 0.80, 'cuff': 0.88, 'fur': 0.84,
            'pocket': 0.90, 'placket': 0.88, 'felt': 0.9, 'pom': 0.85, 'brim': 0.85, 'collar': 0.92, 'hair': 0.95,
            'beard': 0.9, 'brow': 0.8}


# ------------------------------------------------------------------ surface detail (before decimation)
def frac(x):
    return x - math.floor(x)


CLOTH = ('plain', 'quilt', 'plaid', 'knit', 'canvas', 'denim', 'corduroy')


def detail(spec, body):
    """Fabric relief before decimation: soft gravity folds and elbow rings on cloth, knee bunching on trousers, down
    baffle seams, knit ribs, fur / hair clumps."""
    me = body.data
    me.update()
    vs = [v.co.copy() for v in me.vertices]
    ns = [v.normal.copy() for v in me.vertices]
    tags = tags_of(spec, vs)
    for i, v in enumerate(me.vertices):
        p, n, t = vs[i], ns[i], tags[i]
        fab = spec.fabric.get(t, {})
        pat = fab.get('pattern', 'plain')
        d = 0.0
        if pat in CLOTH and t not in RIGID:
            d += 0.0026 * noise.noise(Vector((p.x * 9, p.y * 9, p.z * 3.5)))
            if abs(p.x) > 0.2 and 1.02 < p.z < 1.24:
                d += 0.0018 * math.sin(p.z * 210 + noise.noise(p * 20) * 2) * (1 - abs(p.z - 1.13) / 0.11)
            if fab.get('knees') and 0.38 < p.z < 0.62:
                d += 0.002 * math.sin(p.z * 160 + p.x * 40)
        if pat == 'quilt':
            u = p.z / fab.get('period', 0.082)
            sq = 1.0 - min(frac(u), 1.0 - frac(u)) * 2.0
            d -= 0.0055 * sq ** 6
        if pat == 'knit':
            d += 0.0011 * math.sin(math.atan2(p.x, p.y + 0.01) * fab.get('rib', 70))
        if pat == 'fur':
            d += 0.006 * noise.noise(p * 90) + 0.003 * noise.noise(p * 230)
        if pat == 'hair':
            d += 0.0025 * noise.noise(Vector((p.x * 120, p.y * 120, p.z * 35)))
        v.co = p + n * d
    me.update()


def decimate(body, tris):
    activate(body)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    dc = body.modifiers.new('dc', 'DECIMATE')
    dc.ratio = tris / max(1, len(body.data.polygons))
    dc.use_symmetry = True
    dc.symmetry_axis = 'X'
    bpy.ops.object.modifier_apply(modifier='dc')
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(body.data)
    bm.free()
    for p in body.data.polygons:
        p.use_smooth = True
    log(body.name, 'tris', len(body.data.polygons))


# ------------------------------------------------------------------ weights
def bind(spec, body, tags):
    for b in BONES:
        if b not in body.vertex_groups:
            body.vertex_groups.new(name=b)
    dt = body.modifiers.new('dt', 'DATA_TRANSFER')
    dt.object = WSRC
    dt.use_vert_data = True
    dt.data_types_verts = {'VGROUP_WEIGHTS'}
    dt.vert_mapping = 'POLYINTERP_NEAREST'
    dt.layers_vgroup_select_src = 'ALL'
    dt.layers_vgroup_select_dst = 'NAME'
    activate(body)
    bpy.ops.object.modifier_apply(modifier='dt')
    gi = {g.name: g.index for g in body.vertex_groups}
    head = body.vertex_groups['head']
    rigid = RIGID
    for v in body.data.vertices:
        t = tags[v.index]
        if t in rigid:
            for gi_ in [g.group for g in v.groups]:
                body.vertex_groups[gi_].remove([v.index])
            head.add([v.index], 1.0, 'REPLACE')
    # body shell: no arm weights below the shoulder (the hem / pockets never follow a hand); arm shell: no leg / pelvis
    parts = parts_of(spec, [v.co for v in body.data.vertices], body.data)
    armb = {gi[b] for b in BONES if any(k in b for k in ('arm_', 'elbow', 'wrist', 'index', 'middle', 'ring', 'little', 'thumb'))}
    legb = {gi[b] for b in BONES if any(k in b for k in ('leg_', 'knee', 'ankle', 'pelvis'))}
    pel = body.vertex_groups['pelvis']
    spine, armg = body.vertex_groups['spine'], {'arm_l': body.vertex_groups['skin_zombie_arm_l'], 'arm_r': body.vertex_groups['skin_zombie_arm_r']}
    for v in body.data.vertices:
        pt = parts[v.index]
        if tags[v.index] in rigid:
            continue
        gs = [(g.group, g.weight) for g in v.groups]
        if pt == 'body':
            k = max(0.0, min(1.0, (v.co.z - 1.30) / 0.10))
            if tags[v.index] in ('fur', 'hood', 'scarf', 'collar', 'collar_knit', 'strap'):
                k = 0.0
            for gid, w in gs:
                if gid in armb:
                    if k <= 0:
                        body.vertex_groups[gid].remove([v.index])
                    else:
                        body.vertex_groups[gid].add([v.index], w * k, 'REPLACE')
        elif pt == 'pants':
            pass        # the fitted trousers' own (tested) weights, as transferred
        else:
            k = max(0.0, min(1.0, (v.co.z - 1.28) / 0.10))
            for gid, w in gs:
                if gid in legb or (gid == spine.index and k <= 0):
                    body.vertex_groups[gid].remove([v.index])
                elif gid == spine.index:
                    body.vertex_groups[gid].add([v.index], w * k, 'REPLACE')
        if pt == 'body' and tags[v.index] in ('fur', 'hood', 'scarf', 'collar', 'collar_knit', 'coat', 'sweater') \
                and v.co.z > 1.45:
            hw = sum(g.weight for g in v.groups if g.group == head.index)
            if hw > 0:
                head.remove([v.index])
                spine.add([v.index], hw + sum(g.weight for g in v.groups if g.group == spine.index), 'REPLACE')
        if sum(g.weight for g in v.groups) < 0.05:
            (spine if pt == 'body' else (pel if pt == 'pants' else armg[pt])).add([v.index], 1.0, 'REPLACE')
    # smooth everything below the head (spreads the armpit / crotch / hem shear over several cm, as cloth does)
    activate(body)
    bpy.context.tool_settings.mesh_select_mode = (True, False, False)
    for v in body.data.vertices:
        v.select = tags[v.index] not in rigid and v.co.z < 1.56
    for e in body.data.edges:
        e.select = False
    for f in body.data.polygons:
        f.select = False
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.object.vertex_group_smooth(group_select_mode='ALL', factor=0.5, repeat=SMOOTH_REPEAT, expand=0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    # hips / crotch / coat skirt: an analytic blend (a nearest-face transfer flips L / R leg along the crotch seam:
    # 15x spikes when the legs part). Left / right share ramps smoothly across the middle, pelvis takes over up the
    # hips; a coat skirt or apron mostly hangs from the pelvis. Below the thigh the transferred knee weights return.
    def sst(a, b, x):
        t = max(0.0, min(1.0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    LL, LR = body.vertex_groups['skin_zombie_leg_l'], body.vertex_groups['skin_zombie_leg_r']
    for v in body.data.vertices:
        pt = parts[v.index]
        z, x = v.co.z, v.co.x
        apron = tags[v.index] in ('apron', 'apron_pocket')
        if pt not in ('body', 'pants') or not ((0.50 if not apron else 0.3) < z < 1.0) or tags[v.index] in rigid:
            continue
        right = sst(-0.07, 0.07, x)            # character's right = +X
        pelv = sst(0.62, 0.92, z)
        if pt == 'body':
            pelv = max(pelv, 0.8 if tags[v.index] in ('apron', 'apron_pocket') else 0.6)
        ana = {pel.index: pelv, LL.index: (1 - pelv) * (1 - right), LR.index: (1 - pelv) * right}
        a = (1.0 if apron else sst(0.52, 0.62, z)) * (1 - sst(0.90, 1.0, z))   # fades out at both ends
        cur = {g.group: g.weight for g in v.groups}
        tot = sum(cur.values()) or 1.0
        new = {gid: (1 - a) * w / tot for gid, w in cur.items()}
        for gid, w in ana.items():
            new[gid] = new.get(gid, 0.0) + a * w
        for gid in list(cur):
            body.vertex_groups[gid].remove([v.index])
        for gid, w in new.items():
            if w > 1e-4:
                body.vertex_groups[gid].add([v.index], w, 'REPLACE')
    # smoothing diffused shoulder blends back down: re-cut them (spine on a sleeve, an arm on the torso, below the
    # shoulder) - a 0.3 spine share at the armpit tore the sleeve in a reach
    for v in body.data.vertices:
        pt = parts[v.index]
        if pt.startswith('arm'):
            k = sst(1.30, 1.40, v.co.z)
            for g in list(v.groups):
                if g.group in (spine.index, pel.index):
                    g.weight *= k
        elif pt == 'body':
            k = sst(1.30, 1.40, v.co.z)
            for g in list(v.groups):
                if g.group in armb:
                    g.weight *= k
    # a mitten is one stiff bag on the wrist: finger / thumb weights transferred from the bare hand under it tore a
    # 2.9x sliver at the thumb in every collapse. Rigid to the wrist, blending into the sleeve over the cuff.
    for v in body.data.vertices:
        if tags[v.index] != 'mitt':
            continue
        side = 'r' if v.co.x > 0 else 'l'
        wr = body.vertex_groups['wrist_' + side]
        k = 1.0 - sst(0.835, 0.865, v.co.z)
        cur = {g.group: g.weight for g in v.groups}
        tot = sum(cur.values()) or 1.0
        for gid in list(cur):
            body.vertex_groups[gid].remove([v.index])
        for gid, w in cur.items():
            if (1 - k) * w / tot > 1e-4:
                body.vertex_groups[gid].add([v.index], (1 - k) * w / tot, 'REPLACE')
        wr.add([v.index], k + (1 - k) * cur.get(wr.index, 0.0) / tot, 'REPLACE')
    bpy.ops.object.vertex_group_clean(group_select_mode='ALL', limit=0.01)
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    for v in body.data.vertices:
        v.select = False
    body.parent = rig
    am = body.modifiers.new('Armature', 'ARMATURE')
    am.object = rig
    if False:
        for v in body.data.vertices:
            if v.co.x < -0.205 and 1.18 < v.co.z < 1.24 and abs(v.co.y) < 0.06:
                print('DBG', tuple(round(c, 3) for c in v.co), parts[v.index], tags[v.index],
                      {body.vertex_groups[g.group].name: round(g.weight, 2) for g in v.groups if g.weight > 0.01})
    unweighted = sum(1 for v in body.data.vertices if sum(g.weight for g in v.groups) < 0.5)
    log(body.name, 'unweighted verts', unweighted)


SMOOTH_REPEAT = 20


# ------------------------------------------------------------------ texel painter (numpy)
def vhash(ix, iy, iz):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791)
    h = (h ^ (h >> 13)) * 1274126177
    return ((h ^ (h >> 16)) & 0xFFFF).astype(np.float64) / 65535.0


def vnoise(P, f):
    """Value noise 0..1 at points P (n,3) * frequency f (scalar or 3-vector)."""
    Q = P * np.asarray(f, dtype=np.float64)
    i = np.floor(Q).astype(np.int64)
    t = Q - i
    t = t * t * (3 - 2 * t)
    acc = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                acc = acc + w * vhash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz)
    return acc


def fbm(P, f, octaves=3):
    s, a, tot = 0.0, 1.0, 0.0
    for o in range(octaves):
        s = s + a * vnoise(P + o * 17.3, np.asarray(f) * (2.0 ** o))
        tot += a
        a *= 0.5
    return s / tot


def vertex_ao(body, parts, rays=24, dist=0.12):
    """Occlusion from the vertex's own part only: the arms swing in game, a baked arm shadow on the hip doesn't."""
    me = body.data
    bvhs = {}
    for pt in set(parts):
        bm = bmesh.new()
        bm.from_mesh(me)
        kill = [f for f in bm.faces if parts[f.verts[0].index] != pt]
        bmesh.ops.delete(bm, geom=kill, context='FACES')
        bvhs[pt] = BVHTree.FromBMesh(bm)
        bm.free()
    # fixed hemisphere directions
    dirs = []
    g = math.pi * (3 - math.sqrt(5))
    for k in range(rays):
        z = 1 - (k + 0.5) / rays
        r = math.sqrt(max(0, 1 - z * z))
        dirs.append(Vector((math.cos(g * k) * r, math.sin(g * k) * r, z)))
    ao = np.ones(len(me.vertices))
    for v in me.vertices:
        n = v.normal
        q = Vector((0, 0, 1)).rotation_difference(n)
        o = v.co + n * 0.0015
        hit = 0.0
        for d in dirs:
            dd = q @ d
            loc, nn, idx, dd2 = bvhs[parts[v.index]].ray_cast(o, dd, dist)
            if loc is not None:
                hit += (1 - dd2 / dist) * d.z
        ao[v.index] = 1 - hit / (rays * 0.5)
    return np.clip(ao, 0, 1)


def paint(spec, body, tags, size=1024):
    activate(body)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004, area_weight=0.0)
    bpy.ops.object.mode_set(mode='OBJECT')
    me = body.data
    me.calc_loop_triangles()
    uv = me.uv_layers.active.data
    nv = len(me.vertices)
    co = np.array([v.co[:] for v in me.vertices])
    nrm = np.array([v.normal[:] for v in me.vertices])
    tag_names = sorted(set(tags))
    tid = np.array([tag_names.index(t) for t in tags])
    ao = vertex_ao(body, parts_of(spec, [v.co for v in me.vertices], me))
    log(spec.name, 'ao mean', round(float(ao.mean()), 3))
    # rasterize
    TP, TN, TT, TA, PIX = [], [], [], [], []
    for lt in me.loop_triangles:
        vi = list(lt.vertices)
        uvs = np.array([uv[l].uv[:] for l in lt.loops]) * size - 0.5
        x0, y0 = np.floor(uvs.min(0)).astype(int)
        x1, y1 = np.ceil(uvs.max(0)).astype(int)
        xs, ys = np.meshgrid(np.arange(max(0, x0), min(size, x1 + 1)), np.arange(max(0, y0), min(size, y1 + 1)))
        xs, ys = xs.ravel(), ys.ravel()
        if xs.size == 0:
            continue
        a, b, c = uvs
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12:
            continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        w2 = 1 - w0 - w1
        m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not m.any():
            continue
        W = np.stack([w0[m], w1[m], w2[m]], 1).clip(0, 1)
        W /= W.sum(1, keepdims=True)
        TP.append(W @ co[vi])
        TN.append(W @ nrm[vi])
        TA.append(W @ ao[vi])
        TT.append(tid[vi][np.argmax(W, 1)])
        PIX.append(ys[m] * size + xs[m])
    P = np.concatenate(TP)
    N = np.concatenate(TN)
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    A = np.concatenate(TA)
    T = np.concatenate(TT)
    PX = np.concatenate(PIX)
    log(spec.name, 'texels', P.shape[0])
    col = shade(spec, P, N, A, T, tag_names)
    img = np.zeros((size * size, 4))
    filled = np.zeros(size * size, bool)
    img[PX, :3] = col
    img[PX, 3] = 1
    filled[PX] = True
    # dilate islands (mip / filtering bleed)
    im = img.reshape(size, size, 4)
    fm = filled.reshape(size, size)
    for it in range(8):
        acc = np.zeros_like(im)
        cnt = np.zeros((size, size))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(np.roll(im, dy, 0), dx, 1)
            sf = np.roll(np.roll(fm, dy, 0), dx, 1)
            acc[sf] += sh[sf]
            cnt[sf] += 1
        new = (~fm) & (cnt > 0)
        im[new] = acc[new] / cnt[new][:, None]
        fm = fm | new
    im[..., 3] = 1
    name = 'resident_%s_outer' % spec.name
    ib = bpy.data.images.get(name) or bpy.data.images.new(name, size, size, alpha=False)
    ib.pixels.foreach_set(im.astype(np.float32).ravel())
    ib.filepath_raw = str(OUT / (name + '.png'))
    ib.file_format = 'PNG'
    ib.save()
    ib.pack()
    mat = bpy.data.materials.new('HumanOuter_' + spec.name)
    mat.use_nodes = True
    bs = mat.node_tree.nodes.get('Principled BSDF')
    tx = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tx.image = ib
    mat.node_tree.links.new(tx.outputs['Color'], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.94
    bs.inputs['Specular IOR Level'].default_value = 0.18
    me.materials.clear()
    me.materials.append(mat)


def shade(spec, P, N, A, T, names):
    """Per-texel colour (sRGB). Everything a TLD painter does by hand: flat low-chroma fabric, a woven / quilted /
    knitted read, soft occlusion, a lighter top, grime low down, frost on the shoulders."""
    n = P.shape[0]
    pal = spec.palette
    C = np.zeros((n, 3))
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    theta = np.arctan2(x, y + 0.01)
    big = fbm(P, (3.0, 3.0, 2.0), 3)            # painterly blotches
    fine = vnoise(P, 160.0)
    for k, nm in enumerate(names):
        m = T == k
        if not m.any():
            continue
        fab = spec.fabric.get(nm, {})
        pat = fab.get('pattern', 'plain')
        base = np.array(pal.get(nm, pal.get('default', (0.3, 0.3, 0.3))), dtype=np.float64)
        c = np.repeat(base[None, :], m.sum(), 0)
        pm, xm, ym, zm, th = P[m], x[m], y[m], z[m], theta[m]
        if pat == 'plaid':
            # buffalo check: the horizontal coordinate wraps round the torso / round each sleeve
            per = fab.get('period', 0.072)
            sl = np.abs(xm) > 0.215
            hcoord = np.where(sl, np.arctan2(np.abs(xm) - 0.285, ym) * 0.07, th * 0.18)
            a = np.mod(hcoord / per, 1.0) < 0.5
            b = np.mod(zm / per, 1.0) < 0.5
            dark = np.array(fab.get('dark', (0.065, 0.055, 0.055)))
            mid = base * 0.55 + dark * 0.45
            c = np.where((a & b)[:, None], dark, np.where((a ^ b)[:, None], mid, base))
            c *= (0.93 + 0.14 * vnoise(pm, 260.0))[:, None]
        elif pat == 'quilt':
            u = zm / fab.get('period', 0.082)
            sq = 1.0 - np.minimum(np.mod(u, 1), 1 - np.mod(u, 1)) * 2.0
            c *= (1.06 - 0.22 * sq ** 5)[:, None]          # light on the puff, dark in the stitch line
            c *= (1.0 + 0.05 * (1 - sq))[:, None]
        elif pat == 'knit':
            rib = 0.5 + 0.5 * np.sin(th * fab.get('rib', 90))
            c *= (0.90 + 0.12 * rib)[:, None]
            c *= (0.94 + 0.1 * vnoise(pm, 300.0))[:, None]
            if 'stripe' in fab:
                if 'band' in fab:      # one band at a height (toque)
                    sb = (zm > fab['band'][0]) & (zm < fab['band'][1])
                else:                  # wrapped stripes (scarf)
                    sb = np.mod(zm * 22 + th * 0.3, 1.0) < 0.22
                c = np.where(sb[:, None], np.array(fab['stripe']), c)
        elif pat == 'fur':
            f = fbm(pm, 90.0, 2)
            c *= (0.72 + 0.5 * f)[:, None]
            tip = vnoise(pm, 400.0) > 0.6
            c = np.where(tip[:, None], c * 1.12, c)
        elif pat == 'hair':
            st = vnoise(pm * np.array([1, 1, 0.12]), 380.0)      # strands: stretched along the fall of the hair
            c *= (0.80 + 0.35 * st)[:, None]
            if 'grey' in fab:          # salt and pepper: fine grey strands, not patches
                g = np.clip((vnoise(pm * np.array([1, 1, 0.15]), 520.0) - 0.45) * 3.0, 0, 1) * fab.get('grey_k', 0.55)
                c = c * (1 - g[:, None]) + np.array(fab['grey']) * g[:, None]
        elif pat == 'denim':
            c *= (0.95 + 0.08 * np.sin(zm * 900 + xm * 300) * 0.5 + 0.06 * vnoise(pm, 220.0))[:, None]
        elif pat == 'canvas':
            c *= (0.86 + 0.25 * fbm(pm, 25.0, 2))[:, None]   # waxed canvas, rubbed lighter / stained darker
        elif pat == 'corduroy':
            c *= (0.88 + 0.12 * (0.5 + 0.5 * np.sin(th * 260)))[:, None]
        C[m] = c
    # ---- global painter passes
    C *= (0.88 + 0.24 * big)[:, None]
    C *= (0.93 + 0.07 * fine)[:, None]
    C *= (0.48 + 0.52 * np.clip(A, 0, 1) ** 1.3)[:, None]           # cavities / folds / under-arm
    C *= (0.92 + 0.14 * np.clip(N[:, 2], -1, 1))[:, None]           # top light: shoulders lighter, under-sides darker
    grime = np.clip((0.22 - z) / 0.22, 0, 1) * 0.35 + np.exp(-((z - spec.hem) / 0.03) ** 2) * 0.18
    C *= (1 - grime * (0.6 + 0.4 * big))[:, None]
    frost = np.clip((N[:, 2] - 0.55) / 0.3, 0, 1) * (z > 1.25) * (fbm(P, 40.0, 2) > 0.5) * spec.frost
    C = C * (1 - frost[:, None]) + np.array([0.80, 0.82, 0.86]) * frost[:, None]
    return np.clip(C, 0, 1)


# ------------------------------------------------------------------ hair / beard shells off the real head
HBVH = None


def head_shell(spec, region, thick, tag, inner=0.002):
    """Faces of the head where region(p) > 0, grown outward thick(p) * taper: a closed shell for the union."""
    c = dup(HEAD, '%s_%s' % (spec.name, tag))
    strip_mods(c)
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bm.normal_update()
    w = {v: region(v.co) for v in bm.verts}
    kill = [v for v in bm.verts if w[v] <= 0]
    bmesh.ops.delete(bm, geom=kill, context='VERTS')
    for v in bm.verts:
        t = thick(v.co) * min(1.0, w[v] / 0.35) if v in w else 0
        v.co = v.co + v.normal * max(0.0, t)
    bm.to_mesh(c.data)
    bm.free()
    sol = c.modifiers.new('so', 'SOLIDIFY')
    sol.thickness = 0.016
    sol.offset = -1.0
    activate(c)
    bpy.ops.object.modifier_apply(modifier='so')
    c.data.update()
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    spec.prims.append(Prim('mesh', tag, obj=c, off=0.0, bvh=bvh, part='head' if tag in RIGID else 'body'))


def th(p):
    return math.atan2(p.x, p.y + 0.01)


def hair_region(front=1.752, temple=1.728, side=1.665, back=1.585, ear_gap=True):
    def f(p):
        a = abs(th(p))
        if a < 0.55:
            zh = front
        elif a < 1.2:
            zh = front + (temple - front) * (a - 0.55) / 0.65
        elif a < 1.85:
            zh = temple + (side - temple) * (a - 1.2) / 0.65
        else:
            zh = side + (back - side) * min(1, (a - 1.85) / 0.6)
        r = (p.z - zh) / 0.012
        if ear_gap and abs(p.x) > 0.078 and 1.6 < p.z < 1.705 and p.y > -0.035:
            return -1
        return r
    return f


def beard_region(top_cheek=1.652, full=True):
    def f(p):
        a = abs(th(p))
        if a > 1.7 or p.z < 1.515:
            return -1
        if p.y < -0.02 and p.z < 1.56:
            return -1      # not round the back of the neck
        lips = abs(p.x) < 0.03 and 1.604 < p.z < 1.629
        if lips:
            return -1
        if a < 0.36:
            top = 1.643     # moustache line under the nose
        elif a < 1.25:
            top = top_cheek
        else:
            top = top_cheek + (1.70 - top_cheek) * (a - 1.25) / 0.45   # up into the sideburn
        if not full and not (a < 0.5 and p.z > 1.628):
            return -1
        return (top - p.z) / 0.01
    return f


def beard_balls(spec, top_cheek=1.652, thick=0.011, moustache_only=False, step=0.0075):
    """Beard / moustache as soft balls sitting on the real face (raycast onto the head): fluffy and continuous.
    (A shell grown off the face faces left a boxed hole round the chin.)"""
    bm = bmesh.new()
    bm.from_mesh(HEAD.data)
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    reg = beard_region(top_cheek=top_cheek, full=not moustache_only)
    n = 0
    a = -1.7
    while a <= 1.7:
        z = 1.515
        while z <= 1.71:
            axis = Vector((0, -0.01, z))
            d = Vector((math.sin(a), math.cos(a), 0))
            loc, nn, i, dist = bvh.ray_cast(axis + d * 0.3, -d, 0.35)
            if loc is not None and reg(loc) > 0:
                t = thick * (0.75 + 0.5 * noise.noise(loc * 60) * 0.5 + 0.25)
                if loc.z < 1.585:
                    t *= 1.25
                mouth = math.hypot(loc.x / 0.042, (loc.z - 1.618) / 0.022)
                if mouth < 1.6:          # thin round the mouth: lips show, not a hole cut in a balaclava
                    t *= 0.45 + 0.55 * max(0.0, (mouth - 0.8) / 0.8)
                c = loc + nn * t * 0.35
                spec.E(tuple(c), (t, t * 0.8, t * 1.1), 'beard')
                n += 1
            z += step
        a += step / 0.085
    log(spec.name, 'beard balls', n)


def brows(spec, lift=0.0, bushy=1.0):
    bm = bmesh.new()
    bm.from_mesh(HEAD.data)
    bvh = BVHTree.FromBMesh(bm)
    bm.free()
    for sx in (1, -1):
        for k in range(5):
            u = k / 4.0
            x = sx * (0.016 + 0.034 * u)
            z = 1.711 + lift + 0.004 * math.sin(u * math.pi) - 0.004 * u
            loc, nn, i, d = bvh.ray_cast(Vector((x, 0.2, z)), Vector((0, -1, 0)), 1.0)
            if loc is None:
                continue
            c = loc + nn * 0.0015
            spec.E(tuple(c), (0.0075 * bushy, 0.0045 * bushy, 0.0035 * bushy), 'brow')


# ------------------------------------------------------------------ skin per resident
def skin_image(name, tone, flush, stubble):
    S = 1024
    u = np.linspace(0, 1, S)
    U, V = np.meshgrid(u, u)
    xx = (U - 0.5) * 0.21
    yy = 1.49 + V * 0.32
    PX, PY = np.meshgrid(np.arange(S), np.arange(S))
    def g(cx, cy, sx, sy):
        return np.exp(-((xx - cx) / sx) ** 2 - ((yy - cy) / sy) ** 2)
    nz = 0.010 * np.sin(PX * 2.61 + PY * 0.79) * np.sin(PY * 1.63 - PX * 0.13) + 0.006 * np.sin(PX * 0.064) * np.cos(PY * 0.041)
    blot = (vnoise(np.stack([xx.ravel() * 40, yy.ravel() * 40, np.zeros(S * S)], 1), 1.0).reshape(S, S) - 0.5) * 0.03
    cheek = g(-0.048, 1.652, 0.028, 0.026) + g(0.048, 1.652, 0.028, 0.026)
    nose = g(0, 1.664, 0.012, 0.012)
    lips = g(0, 1.618, 0.026, 0.0075)
    mline = g(0, 1.6185, 0.024, 0.0014)
    socket = g(-0.033, 1.693, 0.026, 0.013) + g(0.033, 1.693, 0.026, 0.013)
    lash = g(-0.033, 1.6995, 0.019, 0.0028) + g(0.033, 1.6995, 0.019, 0.0028)
    lower = g(-0.033, 1.6885, 0.016, 0.0022) + g(0.033, 1.6885, 0.016, 0.0022)
    crease = g(-0.033, 1.7055, 0.02, 0.0035) + g(0.033, 1.7055, 0.02, 0.0035)
    brows = g(-0.033, 1.712, 0.023, 0.003) + g(0.033, 1.712, 0.023, 0.003)
    beard = np.clip(g(0, 1.60, 0.06, 0.035) + g(-0.05, 1.625, 0.03, 0.03) + g(0.05, 1.625, 0.03, 0.03)
                    + g(0, 1.637, 0.03, 0.006), 0, 1) * (1 - g(0, 1.618, 0.028, 0.007))
    t = np.array(tone)
    R = t[0] + nz + blot + cheek * flush * 0.10 + nose * flush * 0.09 + lips * 0.02 - mline * 0.16 - socket * 0.05 - lash * 0.20 - lower * 0.05 - crease * 0.05 - brows * 0.12
    G = t[1] + nz + blot - cheek * flush * 0.035 - nose * flush * 0.03 - lips * 0.085 - mline * 0.15 - socket * 0.055 - lash * 0.21 - lower * 0.06 - crease * 0.06 - brows * 0.10
    B = t[2] + nz + blot - cheek * flush * 0.03 - nose * flush * 0.03 - lips * 0.06 - mline * 0.13 - socket * 0.045 - lash * 0.20 - lower * 0.055 - crease * 0.055 - brows * 0.08
    st = beard * stubble * (0.6 + 0.4 * (np.sin(PX * 3.7) * np.sin(PY * 4.1) > 0))
    R, G, B = R - st * 0.16, G - st * 0.13, B - st * 0.10
    im = np.stack([R, G, B, np.ones_like(R)], -1).clip(0, 1)
    img = bpy.data.images.new(name, S, S, alpha=False)
    img.pixels.foreach_set(im.astype(np.float32).ravel())
    img.filepath_raw = str(OUT / (name + '.png'))
    img.file_format = 'PNG'
    img.save()
    img.pack()
    return img




def gloves(colour):
    c = dup(HANDS, 'Gloves')
    c.data.materials.clear()
    m = bpy.data.materials.new('HumanGlove')
    m.use_nodes = True
    bs = m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value = (*srgb2lin(tuple(colour)), 1)
    bs.inputs['Roughness'].default_value = 0.8
    c.data.materials.append(m)
    push(c, 0.0028)
    activate(c)
    dc = c.modifiers.new('dc', 'DECIMATE')
    dc.ratio = 0.42
    dc.use_symmetry = True
    dc.symmetry_axis = 'X'
    bpy.ops.object.modifier_apply(modifier='dc')
    c.parent = rig
    if not any(md.type == 'ARMATURE' for md in c.modifiers):
        am = c.modifiers.new('Armature', 'ARMATURE')
        am.object = rig
    return c


# ------------------------------------------------------------------ checks: stretch in the attack reach / walk pose
def pose_reach(angle=-1.15, leg=0.45):
    """Godot's drivers rotate a bone about X in its global rest frame: emulate on the pose bones."""
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    def rot(bn, a):
        pb = rig.pose.bones[bn]
        h = pb.head.copy()
        M = Matrix.Translation(h) @ Matrix.Rotation(a, 4, 'X') @ Matrix.Translation(-h)
        pb.matrix = M @ pb.matrix
        bpy.context.view_layer.update()
    rot('skin_zombie_arm_l', angle)
    rot('skin_zombie_arm_r', angle * 0.8)
    rot('skin_zombie_leg_l', -leg)
    rot('skin_zombie_leg_r', leg * 0.6)
    rot('skin_zombie_knee_r', 0.5)


def stretch(o):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = o.evaluated_get(dg)
    em = ev.to_mesh()
    ec = [v.co.copy() for v in em.vertices]
    ev.to_mesh_clear()
    rc = [v.co for v in o.data.vertices]
    worst, where = 1.0, None
    for e in o.data.edges:
        a, b = e.vertices
        l0 = (rc[a] - rc[b]).length
        if l0 > 0.001:
            r = (ec[a] - ec[b]).length / l0
            if r > worst:
                worst, where = r, tuple(round(x, 3) for x in rc[a])
    return worst, where


def rest():
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


# ------------------------------------------------------------------ renders
def render(tag, objs, views):
    if not RENDER:
        return
    scn = bpy.context.scene
    scn.render.engine = 'BLENDER_EEVEE'
    scn.render.resolution_x, scn.render.resolution_y = 700, 900
    world = bpy.data.worlds.get('World') or bpy.data.worlds.new('World')
    scn.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value = (0.55, 0.62, 0.72, 1)
    bg.inputs['Strength'].default_value = 0.9
    if not bpy.data.objects.get('w25sun'):
        sd = bpy.data.lights.new('w25sun', 'SUN')
        sd.energy = 3.2
        sd.angle = math.radians(8)
        so = bpy.data.objects.new('w25sun', sd)
        so.rotation_euler = Euler((math.radians(52), 0, math.radians(150)))
        scn.collection.objects.link(so)
        gm = bpy.data.meshes.new('w25ground')
        gm.from_pydata([(-4, -4, 0), (4, -4, 0), (4, 4, 0), (-4, 4, 0)], [], [(0, 1, 2, 3)])
        go = bpy.data.objects.new('w25ground', gm)
        mt = bpy.data.materials.new('w25snow')
        mt.use_nodes = True
        mt.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.8, 0.83, 0.88, 1)
        gm.materials.append(mt)
        scn.collection.objects.link(go)
        cd = bpy.data.cameras.new('w25cam')
        cam = bpy.data.objects.new('w25cam', cd)
        scn.collection.objects.link(cam)
    cam = bpy.data.objects['w25cam']
    scn.camera = cam
    keep = set(objs) | {bpy.data.objects['w25sun'], bpy.data.objects['w25ground'], cam, rig}
    for o in scn.objects:
        o.hide_render = o not in keep
    spots = {'front': ((0.0, 3.4, 1.0), (0, 0, 0.92), 50), 'side': ((3.4, 0.2, 1.0), (0, 0, 0.92), 50),
             'back34': ((-2.2, -2.6, 1.2), (0, 0, 0.92), 50), 'face': ((0.25, 0.75, 1.68), (0, 0.02, 1.66), 60),
             'face34': ((0.55, 0.55, 1.70), (0, 0.0, 1.67), 60)}
    for v in views:
        pos, tgt, lens = spots[v]
        cam.data.lens = lens
        cam.location = pos
        cam.rotation_euler = (Vector(tgt) - Vector(pos)).to_track_quat('-Z', 'Y').to_euler()
        scn.render.filepath = str(Path(RENDER) / ('%s_%s.png' % (tag, v)))
        bpy.ops.render.render(write_still=True)



# ------------------------------------------------------------------ base objects the wardrobe reads
TRS = bpy.data.objects['Trousers']
BOOTS = bpy.data.objects['Boots']
HANDS = bpy.data.objects['Hands']
EYES = bpy.data.objects['Eyes']
EYE_MAT = bpy.data.materials['HumanEye']
EYE_TEX = next(n for n in EYE_MAT.node_tree.nodes if n.type == 'TEX_IMAGE')


def eye_image(name, iris, size=512):
    """Eyes that read at 1 m: an off-white, lid-shadowed sclera (not paper white), a big iris with a dark limbal ring
    and radial fibres, a pupil. Same UV layout as the original (radial around the centre)."""
    u = np.linspace(0, 1, size)
    U, V = np.meshgrid(u, u)
    r = np.hypot(U - 0.5, V - 0.5)
    a = np.arctan2(V - 0.5, U - 0.5)
    sclera = np.array([0.66, 0.62, 0.57]) * (1 - 0.25 * np.clip((r - 0.24) / 0.2, 0, 1))[..., None]
    sclera = sclera * (1 - 0.12 * np.clip((V - 0.5) / 0.3, 0, 1))[..., None]   # upper lid shadow
    ir = np.array(iris)
    fib = 0.85 + 0.15 * np.sin(a * 67) * np.sin(a * 23 + r * 40)
    irisc = ir[None, None, :] * fib[..., None] * (0.75 + 0.5 * np.clip((r - 0.075) / 0.1, 0, 1))[..., None]
    limb = np.clip((r - 0.15) / 0.035, 0, 1)[..., None]
    irisc = irisc * (1 - 0.6 * limb)
    col = np.where((r < 0.185)[..., None], irisc, sclera)
    col = np.where((r < 0.072)[..., None], np.array([0.012, 0.011, 0.012]), col)
    im = np.concatenate([col, np.ones((size, size, 1))], -1).clip(0, 1)
    img = bpy.data.images.new(name, size, size, alpha=False)
    img.pixels.foreach_set(im.astype(np.float32).ravel())
    img.filepath_raw = str(OUT / (name + '.png'))
    img.file_format = 'PNG'
    img.save()
    img.pack()
    return img


# ------------------------------------------------------------------ face sliders (shape-key safe)
# name: (centres [(x, z)...], sigma (sx, sz), mode). Values in the definition are centimetres (+ = out / wider).
# Every delta is applied identically to the Basis, the Blink key and the mesh, so the blink stays exact, and it is
# masked off round the eyes (the Eyes mesh does not move).
FACE = {
    'nose_length': ([(0.0, 1.662)], (0.016, 0.02), 'y'),
    'nose_bridge': ([(0.0, 1.69)], (0.011, 0.014), 'y'),
    'nose_width': ([(0.0, 1.655)], (0.022, 0.02), 'xs'),
    'brow': ([(-0.033, 1.713), (0.033, 1.713)], (0.024, 0.008), 'y'),
    'cheekbones': ([(-0.056, 1.662), (0.056, 1.662)], (0.02, 0.018), 'yx'),
    'cheeks_hollow': ([(-0.05, 1.628), (0.05, 1.628)], (0.02, 0.018), 'yx'),
    'jaw_width': ([(-0.062, 1.575), (0.062, 1.575)], (0.03, 0.028), 'x'),
    'chin': ([(0.0, 1.583)], (0.022, 0.014), 'y'),
    'lips': ([(0.0, 1.618)], (0.022, 0.008), 'y'),
}
EYE_CENTRES = [(-0.033, 1.694), (0.033, 1.694)]


def face_delta(sliders):
    me = HEAD.data
    dl = np.zeros((len(me.vertices), 3))
    co = np.array([v.co[:] for v in me.vertices])
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    front = np.clip((y - 0.0) / 0.04, 0, 1)                    # the face, not the skull
    eye = np.zeros(len(x))
    for ex, ez in EYE_CENTRES:
        eye = np.maximum(eye, np.exp(-((x - ex) / 0.024) ** 2 - ((z - ez) / 0.011) ** 2))
    mask = front * (1 - eye)
    for k, val in sliders.items():
        if k not in FACE or not val:
            continue
        cs, (sx, sz), mode = FACE[k]
        g = sum(np.exp(-((x - cx) / sx) ** 2 - ((z - cz) / sz) ** 2) for cx, cz in cs) * mask * (val * 0.01)
        if 'y' in mode:
            dl[:, 1] += g
        if 'x' in mode:
            dl[:, 0] += g * np.sign(x) * (0.6 if mode == 'yx' else 1.0)
        if mode == 'xs':
            dl[:, 0] += g * np.clip(x / sx, -1, 1)
    return dl


class FaceShape:
    """with FaceShape(sliders): the shared Head carries this NPC's face for the export, then goes back."""
    def __init__(self, sliders):
        self.sl = sliders or {}

    def __enter__(self):
        me = HEAD.data
        self.keys = [(kb, np.array([d.co[:] for d in kb.data])) for kb in me.shape_keys.key_blocks]
        self.base = np.array([v.co[:] for v in me.vertices])
        dl = face_delta(self.sl)
        for kb, orig in self.keys:
            for i, d in enumerate(kb.data):
                d.co = Vector(orig[i] + dl[i])
        for i, v in enumerate(me.vertices):
            v.co = Vector(self.base[i] + dl[i])
        me.update()
        self.max = float(np.abs(dl).max()) if len(dl) else 0.0
        return self

    def __exit__(self, *a):
        me = HEAD.data
        for kb, orig in self.keys:
            for i, d in enumerate(kb.data):
                d.co = Vector(orig[i])
        for i, v in enumerate(me.vertices):
            v.co = Vector(self.base[i])
        me.update()


# ------------------------------------------------------------------ the pipeline
def build(spec, export=True, views=('front', 'side', 'back34', 'face', 'face34')):
    """Definition -> glb. Returns the manifest entry. Fails loudly on a budget or deformation gate."""
    nm = spec.name
    body = build_union(spec)
    detail(spec, body)
    decimate(body, spec.tris)
    tags = tags_of(spec, [v.co for v in body.data.vertices])
    bind(spec, body, tags)
    paint(spec, body, tags)
    extra = [gloves(spec.gloves)] if spec.gloves else []
    for p in spec.prims:
        if p.kind == 'mesh':
            bpy.data.objects.remove(p.obj)
    sk = spec.skin
    SKIN_TEX.image = skin_image('npc_skin_' + nm, sk['tone'], sk.get('flush', 1.0), sk.get('stubble', 0.0))
    EYE_TEX.image = eye_image('npc_eye_' + nm, spec.eyes.get('iris', (0.25, 0.17, 0.10)))
    keep = [k for k in spec.keep if not (k == 'Hands' and (spec.gloves or spec.mitts))]
    vis = [bpy.data.objects[k] for k in keep] + [body] + extra
    entry = None
    with FaceShape(spec.face) as fs:
        rest()
        render(nm + '_rest', vis, views)
        pose_reach()
        w_reach, at = stretch(body)
        render(nm + '_reach', vis, ('side',))
        rest()
        log(nm, 'reach stretch', round(w_reach, 2), at, 'face max delta', round(fs.max, 4))
        tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in vis)
        surf = sum(len(o.data.materials) for o in vis)
        entry = {'id': nm, 'triangles': tris, 'surfaces': surf, 'outer_tris': len(body.data.polygons),
                 'reach_stretch': round(w_reach, 3), 'face_max_delta_m': round(fs.max, 4),
                 'modules': [o.name for o in vis], 'mitts': bool(spec.mitts)}
        assert tris <= MAX_TRIS and surf <= MAX_SURFACES, entry
        assert w_reach < MAX_STRETCH * 1.2, ('reach stretch', entry, at)
        if export:
            bpy.ops.object.select_all(action='DESELECT')
            rig.select_set(True)
            for o in bpy.context.scene.objects:
                if o.type == 'EMPTY':
                    o.select_set(True)
            body.name = 'Outer'
            bare = None
            for e in extra:            # gloved hands ARE the hands (finger frames, the hand tests)
                bare = bpy.data.objects['Hands']
                bare.name = 'HandsBare'
                e.name = 'Hands'
            for o in vis:
                o.hide_set(False)
                o.select_set(True)
            path = Path(spec.export_dir) / (nm + '.glb')
            bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True, export_yup=True,
                                      export_skins=True, export_morph=True, export_animations=False)
            entry['sha256'] = sha(path)
            if bare is not None:
                for e in extra:
                    e.name = 'GlovesDone'
                bare.name = 'Hands'
    bpy.data.objects.remove(body)
    for e in extra:
        bpy.data.objects.remove(e)
    log('DONE', json.dumps(entry))
    return entry
