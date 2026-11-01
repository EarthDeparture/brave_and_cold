"""
Run: blender.exe --background --factory-startup --python gen_wolf_rig.py -- <out_dir> [render_dir]
Wolf v3 (R7 / single-model pass): ONE skinned mesh on an armature, painted diffuse texture, authored clips.
TLD look (from the art analyses: "broad areas of subtle texture encased in sharp and simple silhouettes",
hand-painted diffuse, no normal maps, low poly, hard readable silhouette):
  - one continuous body made with the Skin modifier from a skeleton graph (legs, neck, tail branch properly),
    subdivided once, then shaped analytically (deep keel chest, tucked waist, narrow hips, ruff);
  - jagged fur-tuft silhouette on the ruff, cheeks, belly line and tail (no fur cards);
  - separate lower jaw (opens for growl / bark / howl / bite), ears with their own bones (flatten when growling);
  - a 1024 painted diffuse baked in Cycles: region colours (saddle, flanks, cream belly / legs / cheeks, muzzle,
    nose) broken by stretched stroke noise along the fur flow;
  - armature 30 bones, automatic (heat) weights; Godot gets wolf_rig.glb with a Skeleton3D + AnimationPlayer.
Facing Blender +Y (-> Godot -Z), ground at z = 0, ~1.30 m nose to tail root, 0.80 m at the withers.
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "."
RENDER = argv[1] if len(argv) > 1 else ""
rng = random.Random(11)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# ---------------------------------------------------------------- skeleton graph (points, Blender coords)
P = {
    "rump": (0, -0.45, 0.65), "hips": (0, -0.30, 0.65), "waist": (0, -0.12, 0.66), "chest": (0, 0.06, 0.63),
    "withers": (0, 0.20, 0.675), "neckb": (0, 0.29, 0.735), "neck": (0, 0.375, 0.80), "skull": (0, 0.46, 0.855),
    "head": (0, 0.53, 0.84), "stop": (0, 0.56, 0.826), "muzzle": (0, 0.603, 0.81), "nose": (0, 0.655, 0.803),
    # TLD refs: tail held out back-and-down ~35 deg, not hanging
    "t1": (0, -0.56, 0.60), "t2": (0, -0.65, 0.535), "t3": (0, -0.72, 0.485), "t4": (0, -0.79, 0.43),
}
SY = 1.12   # TLD refs: torso length / withers height ~1.18 -> the whole model is stretched along Y after building
for s, sx in (("L", 1), ("R", -1)):
    P["sh" + s] = (sx * 0.095, 0.20, 0.55)
    P["elb" + s] = (sx * 0.095, 0.165, 0.40)
    P["wr" + s] = (sx * 0.09, 0.19, 0.12)
    P["fp" + s] = (sx * 0.09, 0.212, 0.034)
    P["ft" + s] = (sx * 0.09, 0.255, 0.018)
    P["hip" + s] = (sx * 0.095, -0.30, 0.58)
    P["stf" + s] = (sx * 0.095, -0.19, 0.39)
    P["hock" + s] = (sx * 0.09, -0.32, 0.17)
    P["hp" + s] = (sx * 0.09, -0.295, 0.034)
    P["ht" + s] = (sx * 0.09, -0.25, 0.018)

R = {"rump": 0.10, "hips": 0.15, "waist": 0.135, "chest": 0.19, "withers": 0.17, "neckb": 0.15, "neck": 0.12,
     "skull": 0.09, "head": 0.076, "stop": 0.052, "muzzle": 0.038, "nose": 0.024,
     "t1": 0.05, "t2": 0.075, "t3": 0.07, "t4": 0.03}
for s in "LR":
    R.update({"sh" + s: 0.085, "elb" + s: 0.052, "wr" + s: 0.028, "fp" + s: 0.032, "ft" + s: 0.026,
              "hip" + s: 0.11, "stf" + s: 0.075, "hock" + s: 0.03, "hp" + s: 0.03, "ht" + s: 0.026})

EDGES = [("rump", "hips"), ("hips", "waist"), ("waist", "chest"), ("chest", "withers"), ("withers", "neckb"),
         ("neckb", "neck"), ("neck", "skull"), ("skull", "head"), ("head", "stop"), ("stop", "muzzle"),
         ("muzzle", "nose"), ("rump", "t1"), ("t1", "t2"), ("t2", "t3"), ("t3", "t4")]
for s in "LR":
    EDGES += [("withers", "sh" + s), ("sh" + s, "elb" + s), ("elb" + s, "wr" + s), ("wr" + s, "fp" + s),
              ("fp" + s, "ft" + s), ("hips", "hip" + s), ("hip" + s, "stf" + s), ("stf" + s, "hock" + s),
              ("hock" + s, "hp" + s), ("hp" + s, "ht" + s)]

# bones: name -> (head point, tail point, parent)
HEAD_OFF = Vector((0.0, -0.075, -0.14))   # (legacy)
JAW_OFF = Vector((0.0, -0.095, -0.13))      # jaw / teeth / tongue were drawn for a head at y 0.60, z 0.95
EAR_OFF = Vector((0.0, -0.073, -0.08))


def HO(x, y, z, off=None):
    return tuple(Vector((x, y, z)) + (JAW_OFF if off is None else off))


BONES = [
    ("root", (0, -0.1, 0.0), (0, 0.1, 0.0), None),
    ("pelvis", "rump", "hips", "root"),
    ("spine1", "hips", "waist", "pelvis"),
    ("spine2", "waist", "chest", "spine1"),
    ("chest", "chest", "withers", "spine2"),
    ("neck1", "withers", "neck", "chest"),
    ("neck2", "neck", "skull", "neck1"),
    ("head", "skull", "nose", "neck2"),
    ("jaw", HO(0, 0.575, 0.905), HO(0, 0.73, 0.89), "head"),
    ("tail1", "rump", "t1", "pelvis"),
    ("tail2", "t1", "t2", "tail1"),
    ("tail3", "t2", "t4", "tail2"),
]
for s, sx in (("L", 1), ("R", -1)):
    BONES += [
        ("ear." + s, HO(sx * 0.056, 0.544, 0.97, EAR_OFF), HO(sx * 0.07, 0.53, 1.11, EAR_OFF), "head"),
        ("upperarm." + s, "sh" + s, "elb" + s, "chest"),
        ("forearm." + s, "elb" + s, "wr" + s, "upperarm." + s),
        ("wrist." + s, "wr" + s, "fp" + s, "forearm." + s),
        ("fpaw." + s, "fp" + s, "ft" + s, "wrist." + s),
        ("thigh." + s, "hip" + s, "stf" + s, "pelvis"),
        ("shin." + s, "stf" + s, "hock" + s, "thigh." + s),
        ("hock." + s, "hock" + s, "hp" + s, "shin." + s),
        ("hpaw." + s, "hp" + s, "ht" + s, "hock." + s),
    ]

# ---------------------------------------------------------------- palette (linear-ish vertex colours; TLD grey timber wolf)
# TLD refs (Troy's screenshots 2026-10-30): the game wolf is near-black charcoal all over - legs, belly and head
# included - with painterly blue-grey mottling on the back / shoulders / neck plates; no cream belly, no tan legs.
BASE = (0.026, 0.026, 0.029)
DARK = (0.016, 0.016, 0.018)
MOTTLE = (0.058, 0.064, 0.076)      # blue-grey blotches (mixed in at bake time where "Mot" is high)
INNER_EAR = (0.05, 0.045, 0.045)
NOSE = (0.008, 0.008, 0.008)
EYE = (0.28, 0.16, 0.03)   # amber, set dark (TLD eyes do not glow)
TEETH = (0.78, 0.74, 0.64)
GUM = (0.20, 0.055, 0.06)
TONGUE = (0.42, 0.13, 0.14)
CLAW = (0.09, 0.085, 0.08)   # TLD claws: dull horn, only a little paler than the coat
# (legacy names still used by a few helpers)
SADDLE, FLANK, GREY, CREAM, TAN, MUZ = DARK, BASE, BASE, BASE, BASE, BASE


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


HEAD_Y = 0.42   # in front of this the head / neck front is shifted by the stretch, not scaled


def SYf(y):
    return y * SY if y <= HEAD_Y else HEAD_Y * SY + (y - HEAD_Y)


def V(p):
    """Bone point after the Y stretch."""
    v = Vector(P[p]) if isinstance(p, str) else Vector(p)
    return Vector((v.x, SYf(v.y), v.z))


def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for c in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures, bpy.data.actions):
        for d in list(c):
            c.remove(d)


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# ---------------------------------------------------------------- body: metaball anatomy
# (centre, half extents x/y/z, tilt about X in degrees). Each muscle mass is its own blob so the junctions blend
# like flesh: deep ribcage, withers, loin, pelvis, haunch, shoulder, ruff, skull, cheeks, muzzle, legs, paws.
BLOBS = [
    # proportions from the TLD refs: deep chest (~54% of withers height), level back, thick neck under a big layered
    # collar, long wedge head held up with the snout tipped down, column legs, big paws, tail out back-and-down
    ((0, 0.07, 0.585), (0.135, 0.20, 0.225), 0),      # ribcage
    ((0, 0.19, 0.675), (0.125, 0.11, 0.13), 0),       # withers
    ((0, 0.24, 0.53), (0.095, 0.075, 0.115), 0),      # brisket
    ((0, -0.11, 0.66), (0.11, 0.17, 0.12), 0),        # loin
    ((0, -0.30, 0.655), (0.125, 0.13, 0.14), 0),      # pelvis
    ((0, -0.42, 0.66), (0.095, 0.075, 0.095), 0),     # rump
    ((0, 0.29, 0.735), (0.15, 0.13, 0.17), -30),      # neck base under the collar
    ((0, 0.375, 0.80), (0.125, 0.105, 0.13), -40),    # neck
    ((0, 0.46, 0.857), (0.09, 0.09, 0.084), 0),      # skull (broad)
    ((0, 0.508, 0.878), (0.062, 0.035, 0.045), 0),    # brow ridge (the stop)
    ((0, 0.562, 0.818), (0.056, 0.062, 0.05), -10),   # muzzle (flat top, deep sides)
    ((0, 0.607, 0.805), (0.043, 0.046, 0.04), -10),   # muzzle tip
    ((0, 0.635, 0.803), (0.026, 0.022, 0.023), 0),    # nose
    ((0, -0.50, 0.64), (0.045, 0.05, 0.045), 35),     # tail root
    ((0, -0.56, 0.60), (0.05, 0.065, 0.055), 35),
    ((0, -0.625, 0.555), (0.058, 0.07, 0.062), 35),
    ((0, -0.69, 0.51), (0.058, 0.07, 0.06), 38),
    ((0, -0.75, 0.465), (0.045, 0.06, 0.048), 40),
    ((0, -0.795, 0.43), (0.026, 0.04, 0.03), 40),     # tail tip
]
for sx in (1, -1):
    BLOBS += [
        ((sx * 0.055, 0.49, 0.83), (0.055, 0.055, 0.052), 0),             # cheek
        ((sx * 0.066, 0.505, 0.818), (0.032, 0.05, 0.03), -8),            # cheekbone (zygomatic arch)
        ((sx * 0.095, 0.19, 0.53), (0.068, 0.085, 0.125), -15),           # shoulder / upper arm
        ((sx * 0.095, 0.168, 0.40), (0.055, 0.058, 0.06), 0),             # elbow
        ((sx * 0.092, 0.178, 0.30), (0.047, 0.048, 0.08), 0),             # forearm (thick column)
        ((sx * 0.09, 0.186, 0.19), (0.04, 0.04, 0.06), 0),
        ((sx * 0.09, 0.19, 0.12), (0.036, 0.037, 0.032), 0),              # wrist
        ((sx * 0.09, 0.198, 0.075), (0.032, 0.034, 0.04), 15),            # pastern
        ((sx * 0.09, 0.228, 0.028), (0.04, 0.062, 0.025), 0),             # big fore paw
        ((sx * 0.097, -0.265, 0.53), (0.08, 0.115, 0.165), 28),           # haunch
        ((sx * 0.095, -0.205, 0.39), (0.06, 0.068, 0.075), 0),            # stifle
        ((sx * 0.093, -0.24, 0.32), (0.052, 0.056, 0.08), -30),           # gaskin
        ((sx * 0.09, -0.285, 0.24), (0.04, 0.044, 0.065), -30),
        ((sx * 0.09, -0.32, 0.17), (0.036, 0.042, 0.034), 0),             # hock
        ((sx * 0.09, -0.312, 0.11), (0.032, 0.034, 0.055), 10),           # hind cannon
        ((sx * 0.09, -0.30, 0.06), (0.031, 0.033, 0.035), 10),
        ((sx * 0.09, -0.285, 0.028), (0.04, 0.062, 0.025), 0),            # big hind paw
    ]


def build_body():
    mb = bpy.data.metaballs.new("wolf_mb")
    mb.resolution = 0.012
    mb.render_resolution = 0.012
    mb.threshold = 0.6
    mo = bpy.data.objects.new("wolf_mb", mb)
    bpy.context.collection.objects.link(mo)
    for c, h, tilt in BLOBS:
        e = mb.elements.new(type="ELLIPSOID")
        e.co = Vector(c)
        e.radius = 1.55   # a lone element's surface sits at ~0.59 r (stiffness 2.2, threshold 0.6); neighbours add bulk
        e.size_x, e.size_y, e.size_z = h
        e.stiffness = 2.2
        e.rotation = Euler((math.radians(tilt), 0, 0)).to_quaternion()
    bpy.context.view_layer.update()
    activate(mo)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.name = "wolf"
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = 0.011
    bpy.ops.object.modifier_apply(modifier="remesh")
    sm = obj.modifiers.new("smooth", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = 4
    bpy.ops.object.modifier_apply(modifier="smooth")
    dc = obj.modifiers.new("dec", "DECIMATE")
    dc.ratio = 3200.0 / max(1, len(obj.data.polygons) * 2)
    dc.use_symmetry = True
    dc.symmetry_axis = "X"
    bpy.ops.object.modifier_apply(modifier="dec")
    return obj


def build_body_skin():
    names = list(P.keys())
    idx = {n: i for i, n in enumerate(names)}
    me = bpy.data.meshes.new("wolf_body")
    me.from_pydata([P[n] for n in names], [(idx[a], idx[b]) for a, b in EDGES], [])
    obj = bpy.data.objects.new("wolf", me)
    bpy.context.collection.objects.link(obj)
    activate(obj)
    sk = obj.modifiers.new("skin", "SKIN")
    sk.branch_smoothing = 0.6
    sk.use_x_symmetry = True
    for n in names:
        d = me.skin_vertices[0].data[idx[n]]
        d.radius = (R[n], R[n])
        d.use_root = (n == "chest")
    bpy.ops.object.modifier_apply(modifier="skin")
    sub = obj.modifiers.new("sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    bpy.ops.object.modifier_apply(modifier="sub")
    shape_body(obj)
    return obj


def smooth01(x, a, b):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def spine_z(y):
    """Interpolated spine centre height along y (for above / below tests)."""
    pts = sorted([(P[n][1], P[n][2]) for n in ("rump", "hips", "waist", "chest", "withers", "neckb", "neck", "skull", "head", "stop", "muzzle", "nose")])
    if y <= pts[0][0]: return pts[0][1]
    for (y0, z0), (y1, z1) in zip(pts, pts[1:]):
        if y <= y1: return z0 + (z1 - z0) * (y - y0) / (y1 - y0)
    return pts[-1][1]


def shape_body(obj):
    """Analytic sculpt of the skinned tube into a wolf: keel chest, tucked waist, flat flanks, ruff, head wedge."""
    me = obj.data
    for v in me.vertices:
        p = v.co.copy()
        y, z = p.y, p.z
        sz = spine_z(y)
        torso = smooth01(y, -0.50, -0.42) * (1 - smooth01(y, 0.28, 0.36)) * smooth01(z, 0.36, 0.46)
        below = max(0.0, sz - z)
        # deep chest (keel) under the withers, tucked waist under the loins
        keel = smooth01(y, -0.02, 0.10) * (1 - smooth01(y, 0.24, 0.34))
        tuck = smooth01(y, -0.30, -0.18) * (1 - smooth01(y, -0.04, 0.04))
        if below > 0.0 and torso > 0.0:
            p.z -= below * 0.95 * keel * torso
            p.z += below * 0.32 * tuck * torso
        # flanks flatter than they are deep (a wolf is narrow), hips a touch wider than the waist
        if torso > 0.0 and abs(p.x) > 0.01:
            p.x *= 1.0 - 0.18 * torso + 0.06 * smooth01(y, -0.40, -0.30) * (1 - smooth01(y, -0.22, -0.15))
        # back line: slight dip behind the withers, level loin
        if z > sz and torso > 0.0:
            p.z -= 0.012 * smooth01(y, 0.0, 0.1) * (1 - smooth01(y, 0.16, 0.24))
        # neck ruff: thicker mane over the nape and under the throat
        ruff = smooth01(y, 0.25, 0.31) * (1 - smooth01(y, 0.44, 0.50))
        if ruff > 0.0:
            c = Vector((0, y, sz))
            d = p - c
            p = c + d * (1.0 + 0.16 * ruff)
        # head: wedge - wide cheeks at the back of the skull, narrowing to the muzzle; flat skull top
        hd = smooth01(y, 0.425, 0.495)
        if hd > 0.0 and y < 0.645:
            cheek = smooth01(y, 0.445, 0.505) * (1 - smooth01(y, 0.545, 0.615))
            p.x *= 1.0 + 0.22 * cheek
            if z > sz: p.z = sz + (z - sz) * (1.0 - 0.25 * hd)
        if y > 0.585 and z < sz:   # muzzle: the skin tube's underside is the upper lip line; jaw is separate
            p.z = sz - (sz - z) * 0.7
        v.co = p
    me.update()


def add_tufts(obj):
    """Jagged fur silhouette: push selected vertices out along their normals in the ruff, cheeks, belly line and
    tail (TLD reads fur as a ragged outline, not as cards)."""
    me = obj.data
    me.update()
    for v in me.vertices:
        p = v.co
        n = v.normal
        k = 0.0
        sz = spine_z(p.y)
        if 0.26 < p.y < 0.50: k = max(k, 1.0 * (1.0 if p.z < sz + 0.05 else 0.7))                 # ruff / throat
        if 0.445 < p.y < 0.545 and abs(p.x) > 0.05: k = max(k, 1.0)                                      # cheek tufts
        if -0.25 < p.y < 0.20 and p.z < sz - 0.08 and p.z > 0.35: k = max(k, 0.55)                 # belly fringe
        if p.y < -0.52: k = max(k, 0.6)                                                                 # tail
        if -0.40 < p.y < -0.26 and p.z < 0.52 and p.z > 0.30: k = max(k, 0.5)                      # breeches
        if k <= 0.0: continue
        h = math.sin(p.x * 61.0 + p.y * 37.0 + math.sin(p.z * 23.0) * 2.0) * math.sin(p.z * 47.0 + p.y * 11.0 + p.x * 17.0)
        jag = max(0.0, h) ** 3 * 0.02 * k
        v.co = p + n * jag
    me.update()


def loft(bm, layer, stations, sides, col):
    rings = []
    n = len(stations)
    for k, (c, w, h) in enumerate(stations):
        c = Vector(c)
        t = (Vector(stations[min(k + 1, n - 1)][0]) - Vector(stations[max(k - 1, 0)][0])).normalized()
        a = Vector((1, 0, 0))
        b = a.cross(t).normalized()
        a = t.cross(b).normalized()
        if b.z < 0: b = -b
        rings.append([bm.verts.new(c + a * math.cos(2 * math.pi * i / sides) * w + b * math.sin(2 * math.pi * i / sides) * h) for i in range(sides)])
    faces = []
    for k in range(n - 1):
        for i in range(sides):
            i2 = (i + 1) % sides
            faces.append(bm.faces.new([rings[k][i], rings[k + 1][i], rings[k + 1][i2], rings[k][i2]]))
    for k in (0, n - 1):
        cv = bm.verts.new(Vector(stations[k][0]))
        for i in range(sides):
            i2 = (i + 1) % sides
            faces.append(bm.faces.new([cv, rings[k][i2], rings[k][i]] if k == 0 else [cv, rings[k][i], rings[k][i2]]))
    for f in faces:
        for l in f.loops:
            l[layer] = (*col, 1.0)
    return faces


def part(name, build, group):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    build(bm, layer)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    vg = obj.vertex_groups.new(name=group) if isinstance(group, str) else None
    if vg: vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")
    for p in me.polygons: p.use_smooth = True
    return obj


def build_parts(body):
    objs = []

    def jaw(bm, layer):   # lower jaw: dark lips outside, gum on top, tongue lying in it, teeth along the edge
        faces = loft(bm, layer, [((0, 0.575, 0.905), 0.042, 0.022), ((0, 0.645, 0.898), 0.033, 0.018), ((0, 0.70, 0.892), 0.022, 0.012), ((0, 0.728, 0.890), 0.01, 0.006)], 8, BASE)
        bm.normal_update()
        for f in faces:
            if f.normal.z > 0.6:
                for l in f.loops: l[layer] = (*GUM, 1.0)
        tf = loft(bm, layer, [((0, 0.59, 0.927), 0.018, 0.004), ((0, 0.66, 0.925), 0.017, 0.004), ((0, 0.712, 0.92), 0.011, 0.003)], 6, TONGUE)
        for sx in (-1, 1):
            for k in range(4):
                y = 0.62 + k * 0.03
                b = Vector((sx * (0.022 - k * 0.004), y, 0.900 - k * 0.003))
                f = bm.faces.new([bm.verts.new(b), bm.verts.new(b + Vector((0, 0.012, 0))), bm.verts.new(b + Vector((0, 0.006, 0.016 if k == 3 else 0.008)))])
                for l in f.loops: l[layer] = (*TEETH, 1.0)
    objs.append(part("jaw", jaw, "jaw"))

    def teeth_up(bm, layer):   # upper canines + incisors under the muzzle (seen when the jaw drops)
        for sx in (-1, 1):
            for k in range(4):
                y = 0.625 + k * 0.03
                b = Vector((sx * (0.022 - k * 0.004), y, 0.912 - k * 0.004))
                f = bm.faces.new([bm.verts.new(b), bm.verts.new(b + Vector((0, 0.012, 0))), bm.verts.new(b + Vector((0, 0.006, -(0.018 if k == 3 else 0.008))))])
                for l in f.loops: l[layer] = (*TEETH, 1.0)
        f = bm.faces.new([bm.verts.new(Vector((-0.03, 0.6, 0.902))), bm.verts.new(Vector((0.03, 0.6, 0.902))), bm.verts.new(Vector((0.012, 0.735, 0.895))), bm.verts.new(Vector((-0.012, 0.735, 0.895)))])
        for l in f.loops: l[layer] = (*GUM, 1.0)   # palate
    objs.append(part("teeth", teeth_up, "head"))
    for o in objs:
        o.location = JAW_OFF

    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for s_, sx in (("L", 1), ("R", -1)):
        def ear(bm, layer, sx=sx):
            # TLD: big, upright, pointed ears with a wide base set on the back of the skull (~13 cm visible)
            base = [Vector((sx * 0.02, 0.582, 0.975)), Vector((sx * 0.102, 0.552, 0.955)), Vector((sx * 0.05, 0.50, 0.978))]
            tip = Vector((sx * 0.068, 0.535, 1.095))
            vs = [bm.verts.new(b) for b in base]
            tv = bm.verts.new(tip)
            for i in range(3):
                f = bm.faces.new([vs[i], vs[(i + 1) % 3], tv])
                for l in f.loops:
                    l[layer] = (*(INNER_EAR if i == 0 else BASE), 1.0)
            f = bm.faces.new([vs[2], vs[1], vs[0]])
            for l in f.loops: l[layer] = (*BASE, 1.0)
        eo = part("ear_" + s_, ear, "ear." + s_)
        eo.location = EAR_OFF
        objs.append(eo)

        def eye(bm, layer, sx=sx):   # amber eye with a dark pupil, set ON the head surface (ray cast)
            o = Vector((0.0, 0.53, 0.865))
            d = Vector((sx * 1.0, 0.35, 0.25)).normalized()
            hit, nrm, _i, _d = tree.ray_cast(o, d)
            if hit is None:
                hit, nrm = o + d * 0.05, d
            nrm = nrm.normalized()
            fwd = Vector((0, 1, 0))
            u = (fwd - nrm * fwd.dot(nrm)).normalized()
            v = nrm.cross(u).normalized()
            c = hit + nrm * 0.0025
            for rad, col, lift in ((0.0085, EYE, 0.0), (0.0038, NOSE, 0.0012)):
                cc = c + nrm * lift
                vv = [bm.verts.new(cc + u * math.cos(a) * rad * 1.3 + v * math.sin(a) * rad * 0.8) for a in (0.0, 2.1, 4.2)]
                f = bm.faces.new(vv if sx > 0 else vv[::-1])
                for l in f.loops: l[layer] = (*col, 1.0)
        objs.append(part("eye_" + s_, eye, "head"))
    # claws (TLD refs show pale claws on every toe): 4 small pyramids per paw on the paw bone
    for s_, sx in (("L", 1), ("R", -1)):
        for bone, (py, front) in (("fpaw.", (0.228, 0.282)), ("hpaw.", (-0.285, -0.231))):
            def claws(bm, layer, sx=sx, front=front):
                for dx in (-0.021, -0.007, 0.007, 0.021):
                    b = Vector((sx * 0.09 + dx * 0.9, front - 0.012, 0.011))
                    tip = b + Vector((0.0, 0.016, -0.008))
                    q = [bm.verts.new(b + Vector((-0.004, 0, 0.004))), bm.verts.new(b + Vector((0.004, 0, 0.004))),
                         bm.verts.new(b + Vector((0.0, 0, -0.004)))]
                    tv = bm.verts.new(tip)
                    for i in range(3):
                        f = bm.faces.new([q[i], q[(i + 1) % 3], tv])
                        for l in f.loops: l[layer] = (*CLAW, 1.0)
            objs.append(part("claws_" + bone + s_, claws, bone + s_))
    return objs


# ---------------------------------------------------------------- jagged fur plates (TLD silhouette)
def shard_specs():
    """(inside origin, ray direction, shard direction, length, width). TLD reads fur as hard polygonal flaps: a
    layered collar of plates around the neck, flaps under the chest and belly, feathering behind the elbows and
    forearms, breeches behind the thighs, a notched tail."""
    sp = []
    rr = random.Random(5)
    for sx in (1, -1):
        for dz in (0.0, -0.035):
            sp.append((Vector((0, 0.47, 0.84 + dz)), Vector((sx, -0.2, -0.25)).normalized(), Vector((sx * 0.3, -0.8, -0.4)).normalized(), 0.045, 0.055))
    for y in (0.30, 0.24, 0.18):
        for x in (-0.04, 0.04):
            sp.append((Vector((x, y, 0.60)), Vector((0, 0.3, -1)).normalized(), Vector((x * 3, -0.3, -1)).normalized(), 0.05, 0.07))
    for y in (0.12, 0.04, -0.04, -0.12):
        for sx in (1, -1):
            sp.append((Vector((sx * 0.02, y, 0.60)), Vector((sx * 0.35, 0, -1)).normalized(), Vector((sx * 0.2, -0.6, -1)).normalized(), 0.04, 0.07))
    for sx in (1, -1):
        for z, L in ((0.41, 0.065), (0.33, 0.055), (0.25, 0.045)):
            sp.append((Vector((sx * 0.095, 0.17, z)), Vector((0, -1, 0)), Vector((0, -0.6, -0.8)).normalized(), L * 0.75, 0.05))
        for z, L in ((0.52, 0.07), (0.44, 0.07), (0.37, 0.06)):
            sp.append((Vector((sx * 0.097, -0.27, z)), Vector((0, -1, -0.15)).normalized(), Vector((0, -0.6, -0.8)).normalized(), L * 0.7, 0.065))
        sp.append((Vector((sx * 0.09, -0.32, 0.20)), Vector((0, -1, 0)), Vector((0, -0.6, -0.8)).normalized(), 0.04, 0.035))
    ax = Vector((0, -0.819, -0.574))
    under = Vector((0, 0.574, -0.819))
    for (y, z) in ((-0.56, 0.60), (-0.625, 0.555), (-0.69, 0.51), (-0.75, 0.465)):
        o = Vector((0, y, z))
        for r in (under, (under * 0.4 + Vector((0.8, 0, 0))).normalized(), (under * 0.4 + Vector((-0.8, 0, 0))).normalized()):
            sp.append((o, r, (ax * 0.85 + r * 0.25).normalized(), 0.055, 0.07))
    return sp


def build_collar(bm, col, mot, tree):
    """TLD's neck: two-three stacked rings of coarse fur, each a skirt rooted in the neck and hanging back toward the
    shoulders, its free edge cut into a zig-zag. Built as a closed thin band (top + underside) so it reads from all
    sides and survives back-face culling."""
    axis = Vector((0, 0.82, 0.57))            # neck axis (withers -> skull), pointing forward-up
    back = -axis
    rings = ((0.425, 0.825, 0.075, 18), (0.355, 0.785, 0.095, 20), (0.285, 0.74, 0.10, 22))
    made = 0
    for ri, (yc, zc, L, N) in enumerate(rings):
        c = Vector((0, yc, zc))
        u = Vector((1, 0, 0))
        v = axis.cross(u).normalized()
        inner, outer = [], []
        for k in range(N):
            a = 2 * math.pi * k / N + ri * 0.4
            r = u * math.cos(a) + v * math.sin(a)
            hit, nrm, _i, _d = tree.ray_cast(c, r)
            if hit is None:
                hit, nrm = c + r * 0.12, r
            nrm = nrm.normalized()
            zig = 1.0 if k % 2 == 0 else 0.5
            down = max(0.0, -r.z)                   # longer under the throat, shorter over the nape
            Lk = L * zig * (1.0 + 0.35 * down) * (0.75 if r.z > 0.6 else 1.0)
            inner.append(hit - nrm * 0.012)
            outer.append(hit + back * Lk + nrm * Lk * 0.42)
        T = 0.005
        for side in (1, -1):
            vi = [bm.verts.new(p + (outer[i] - inner[i]).cross(axis).normalized() * 0 + Vector((0, 0, 0)) + (inner[i] - c).normalized() * T * side) for i, p in enumerate(inner)]
            vo = [bm.verts.new(p + (inner[i] - c).normalized() * T * side) for i, p in enumerate(outer)]
            for k in range(N):
                j = (k + 1) % N
                f = bm.faces.new([vi[k], vi[j], vo[j], vo[k]] if side > 0 else [vi[k], vo[k], vo[j], vi[j]])
                cc = mix(BASE, MOTTLE, 0.25 + 0.15 * ((k + ri) % 2))
                for l in f.loops:
                    l[col] = (*cc, 1.0)
                    l[mot] = (0.8, 0.8, 0.8, 1.0)
                made += 1
    return made


def build_shards(body):
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    me = bpy.data.meshes.new("shards")
    bm = bmesh.new()
    col = bm.loops.layers.float_color.new("Col")
    mot = bm.loops.layers.float_color.new("Mot")
    rr = random.Random(9)
    n = 0
    for o, ray, d, L, W in shard_specs():
        hit, nrm, _i, _dist = tree.ray_cast(o, ray)
        if hit is None:
            continue
        nrm = nrm.normalized()
        d = (d - nrm * d.dot(nrm) * 0.85).normalized()           # lie along the coat, standing a little off it
        w = nrm.cross(d).normalized()
        base = hit - nrm * 0.012
        tip = hit + d * L + nrm * L * 0.10
        T = nrm * 0.006
        b1, b2 = base + w * W * 0.5, base - w * W * 0.5
        vt = [bm.verts.new(q + T) for q in (b1, b2, tip)]
        vb = [bm.verts.new(q - T) for q in (b1, b2, tip)]
        fs = [bm.faces.new(vt), bm.faces.new(vb[::-1])]
        for i in range(3):
            j = (i + 1) % 3
            fs.append(bm.faces.new([vt[i], vb[i], vb[j], vt[j]]))
        c = mix(body_colour(hit, nrm), MOTTLE, 0.3)   # plates catch light like the coat's blue-grey tips (were reading pure black)
        k = rr.uniform(0.85, 1.2)
        m = 0.55 if o.y > 0.2 else 0.3
        for f in fs:
            for l in f.loops:
                l[col] = (c[0] * k, c[1] * k, c[2] * k, 1.0)
                l[mot] = (m, m, m, 1.0)
        n += 1
    n += build_collar(bm, col, mot, tree)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("shards", me)
    bpy.context.collection.objects.link(obj)
    for poly in me.polygons: poly.use_smooth = False
    print("WOLF3 shards", n)
    return obj


# ---------------------------------------------------------------- colours on the body (painted regions)
def paint_body(obj):
    me = obj.data
    for nm in ("Col", "Mot"):
        if not me.color_attributes.get(nm):
            me.color_attributes.new(nm, "FLOAT_COLOR", "CORNER")
    ca = me.color_attributes["Col"]
    cm = me.color_attributes["Mot"]
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            p = me.vertices[vi].co
            n = me.vertices[vi].normal
            ca.data[li].color = (*body_colour(p, n), 1.0)
            m = body_mottle(p, n)
            cm.data[li].color = (m, m, m, 1.0)


def body_colour(p, n):
    y, z = p.y, p.z
    if y > 0.622:                                    # black nose leather
        return mix(BASE, NOSE, (y - 0.622) / 0.015)
    if z < 0.30 and abs(p.x) > 0.04:                 # lower legs a shade darker
        return mix(BASE, DARK, (0.30 - z) / 0.25)
    if y < -0.70:                                    # darker tail end
        return mix(BASE, DARK, (-0.70 - y) / 0.08)
    return BASE


def body_mottle(p, n):
    """Where the blue-grey painterly blotches go (0..1): back, shoulders, neck collar, crown, a little on the flanks;
    almost none on legs and belly."""
    up = n.z
    k = max(0.0, min(1.0, (up + 0.15) / 0.75))
    if p.z < 0.42 and abs(p.x) > 0.04: k *= 0.25
    if 0.22 < p.y < 0.45: k = max(k, 0.55)         # collar
    if p.y > 0.6: k *= 0.4
    return k


# ---------------------------------------------------------------- armature + weights
def build_armature():
    arm = bpy.data.armatures.new("wolf_armature")
    ao = bpy.data.objects.new("wolf_rig", arm)
    bpy.context.collection.objects.link(ao)
    activate(ao)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for name, h, t, parent in BONES:
        b = arm.edit_bones.new(name)
        b.head = V(h)
        b.tail = V(t)
        d = (b.tail - b.head).normalized()
        b.align_roll(Vector((0, 1, 0)) if abs(d.z) > 0.7 else Vector((0, 0, 1)))   # local X = lateral everywhere
        if b.x_axis.x < 0.0:   # bones pointing back-down (deer shin, every tail root) came out with X = -world X:
            b.roll += math.pi  # +rx then turned them the wrong way (IK missed by 12+ cm, tail clips inverted)
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
        b.use_deform = name != "root"
        eb[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ao.pose.bones:
        pb.rotation_mode = "XYZ"
    return ao


def bind(body, parts, shards, rig):
    activate(body)
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    if shards is not None:   # loose plates: copy the weights of the coat under them (heat weights fail on islands)
        dt = shards.modifiers.new("dt", "DATA_TRANSFER")
        dt.object = body
        dt.use_vert_data = True
        dt.data_types_verts = {"VGROUP_WEIGHTS"}
        dt.vert_mapping = "POLYINTERP_NEAREST"
        dt.layers_vgroup_select_src = "ALL"
        dt.layers_vgroup_select_dst = "NAME"
        activate(shards)
        bpy.ops.object.datalayout_transfer(modifier="dt")
        bpy.ops.object.modifier_apply(modifier="dt")
        parts = parts + [shards]
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    for m in list(body.modifiers):
        if m.type == "ARMATURE" and m.object == rig and m.name != body.modifiers[0].name:
            body.modifiers.remove(m)
    return body


def stretch_y(objs):
    """Apply object offsets, then stretch every mesh along Y by SY (bones use V(), which does the same)."""
    for o in objs:
        me = o.data
        for v in me.vertices:
            w = o.matrix_world @ v.co
            v.co = Vector((w.x, SYf(w.y), w.z))
        o.location = (0, 0, 0)
        me.update()


# ---------------------------------------------------------------- painted texture bake
QUILT_PERIOD = 0.0   # > 0: seams baked where a "Quilt" colour attribute is set (clothing)
QUILT_WIDTH = 0.008
QUILT_DARK = 0.5
QUILT_PUFF = 0.0    # > 0: each padded band shades darker toward its seams (rounded puff read in the diffuse)
NOISE_SCALE = (34.0, 5.0, 34.0)   # painted-stroke noise: stretched along the body (fur); cloth sets a coarser, even one
RAMP_LO = (0.78, 0.78, 0.8, 1)
RAMP_HI = (1.15, 1.15, 1.18, 1)


def bake_texture(body, size=1024):
    activate(body)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new("wolf_diffuse", size, size, alpha=False)
    mat = bpy.data.materials.new("wolf_fur")
    mat.use_nodes = True
    nt = mat.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    # painted strokes: noise stretched along the body (object Y) and down the legs (object Z), plus voronoi dabs
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = NOISE_SCALE
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 6.0
    nz.inputs["Roughness"].default_value = 0.62
    mp2 = nt.nodes.new("ShaderNodeMapping")
    mp2.inputs["Scale"].default_value = (22.0, 6.0, 9.0)
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 2.2
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = RAMP_LO
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = RAMP_HI
    mixv = nt.nodes.new("ShaderNodeMix")
    mixv.data_type = "RGBA"
    mixv.blend_type = "MULTIPLY"
    mixv.inputs["Factor"].default_value = 1.0
    mix2 = nt.nodes.new("ShaderNodeMix")
    mix2.data_type = "RGBA"
    mix2.blend_type = "OVERLAY"
    mix2.inputs["Factor"].default_value = 0.12
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    # TLD painterly mottling: big soft blue-grey blotches where "Mot" says (back, shoulders, collar, crown)
    amot = nt.nodes.new("ShaderNodeVertexColor")
    amot.layer_name = "Mot"
    mp3 = nt.nodes.new("ShaderNodeMapping")
    mp3.inputs["Scale"].default_value = (7.0, 3.5, 7.0)
    nb = nt.nodes.new("ShaderNodeTexNoise")
    nb.inputs["Scale"].default_value = 1.6
    nb.inputs["Detail"].default_value = 3.0
    nb.inputs["Roughness"].default_value = 0.55
    rb = nt.nodes.new("ShaderNodeValToRGB")
    rb.color_ramp.elements[0].position = 0.50
    rb.color_ramp.elements[0].color = (0, 0, 0, 1)
    rb.color_ramp.elements[1].position = 0.68
    rb.color_ramp.elements[1].color = (1, 1, 1, 1)
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    bwm = nt.nodes.new("ShaderNodeRGBToBW")
    bwb = nt.nodes.new("ShaderNodeRGBToBW")
    mixm = nt.nodes.new("ShaderNodeMix")
    mixm.data_type = "RGBA"
    mixm.blend_type = "MIX"
    mixm.inputs["B"].default_value = (*MOTTLE, 1.0)
    nt.links.new(tc.outputs["Object"], mp3.inputs["Vector"])
    nt.links.new(mp3.outputs["Vector"], nb.inputs["Vector"])
    nt.links.new(nb.outputs["Fac"], rb.inputs["Fac"])
    nt.links.new(rb.outputs["Color"], bwb.inputs["Color"])
    nt.links.new(amot.outputs["Color"], bwm.inputs["Color"])
    nt.links.new(bwb.outputs["Val"], mul.inputs[0])
    nt.links.new(bwm.outputs["Val"], mul.inputs[1])
    nt.links.new(mul.outputs["Value"], mixm.inputs["Factor"])
    nt.links.new(attr.outputs["Color"], mixm.inputs["A"])
    nt.links.new(mixm.outputs["Result"], mixv.inputs["A"])
    nt.links.new(ramp.outputs["Color"], mixv.inputs["B"])
    nt.links.new(tc.outputs["Object"], mp2.inputs["Vector"])
    nt.links.new(mp2.outputs["Vector"], vo.inputs["Vector"])
    nt.links.new(mixv.outputs["Result"], mix2.inputs["A"])
    bw = nt.nodes.new("ShaderNodeRGBToBW")
    nt.links.new(vo.outputs["Color"], bw.inputs["Color"])
    nt.links.new(bw.outputs["Val"], mix2.inputs["B"])
    final = mix2.outputs["Result"]
    if body.data.color_attributes.get("Quilt") is not None and QUILT_PERIOD > 0.0:
        # stitched seams painted in texture space (a 9 mm line vanished between the vertices of a 9k-tri mesh):
        # thin dark bands every QUILT_PERIOD m of object Z, only where the "Quilt" attribute marks padded cloth
        aq = nt.nodes.new("ShaderNodeVertexColor")
        aq.layer_name = "Quilt"
        md = nt.nodes.new("ShaderNodeMath")
        md.operation = "PINGPONG"   # triangle wave 0..p/2 .. 0 over each period
        md.inputs[1].default_value = QUILT_PERIOD * 0.5
        if body.data.attributes.get("QuiltU") is not None:
            # seams run across the limb, not across world Z (a hanging sleeve got tilted stripes): a per-vertex
            # coordinate measured along the torso / arm axis
            qu = nt.nodes.new("ShaderNodeAttribute")
            qu.attribute_type = "GEOMETRY"
            qu.attribute_name = "QuiltU"
            nt.links.new(qu.outputs["Fac"], md.inputs[0])
        else:
            sep = nt.nodes.new("ShaderNodeSeparateXYZ")
            nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
            nt.links.new(sep.outputs["Z"], md.inputs[0])
        lt = nt.nodes.new("ShaderNodeMath")
        lt.operation = "LESS_THAN"
        lt.inputs[1].default_value = QUILT_WIDTH * 0.5
        nt.links.new(md.outputs["Value"], lt.inputs[0])
        bwq = nt.nodes.new("ShaderNodeRGBToBW")
        nt.links.new(aq.outputs["Color"], bwq.inputs["Color"])
        mq = nt.nodes.new("ShaderNodeMath")
        mq.operation = "MULTIPLY"
        nt.links.new(lt.outputs["Value"], mq.inputs[0])
        nt.links.new(bwq.outputs["Val"], mq.inputs[1])
        mq2 = nt.nodes.new("ShaderNodeMath")
        mq2.operation = "MULTIPLY"
        mq2.inputs[1].default_value = QUILT_DARK
        nt.links.new(mq.outputs["Value"], mq2.inputs[0])
        mixq = nt.nodes.new("ShaderNodeMix")
        mixq.data_type = "RGBA"
        mixq.blend_type = "MIX"
        mixq.inputs["B"].default_value = (0.0, 0.0, 0.0, 1.0)
        nt.links.new(mq2.outputs["Value"], mixq.inputs["Factor"])
        nt.links.new(final, mixq.inputs["A"])
        final = mixq.outputs["Result"]
        if QUILT_PUFF > 0.0:
            v = nt.nodes.new("ShaderNodeMath")          # 0 at a seam .. 1 mid-band
            v.operation = "MULTIPLY"
            v.inputs[1].default_value = 2.0 / QUILT_PERIOD
            v.use_clamp = True
            nt.links.new(md.outputs["Value"], v.inputs[0])
            iv = nt.nodes.new("ShaderNodeMath")
            iv.operation = "SUBTRACT"
            iv.inputs[0].default_value = 1.0
            nt.links.new(v.outputs["Value"], iv.inputs[1])
            sq = nt.nodes.new("ShaderNodeMath")          # (1 - v)^2: rounded, dark only close to the seam
            sq.operation = "POWER"
            sq.inputs[1].default_value = 2.0
            nt.links.new(iv.outputs["Value"], sq.inputs[0])
            mk = nt.nodes.new("ShaderNodeMath")
            mk.operation = "MULTIPLY"
            nt.links.new(sq.outputs["Value"], mk.inputs[0])
            nt.links.new(bwq.outputs["Val"], mk.inputs[1])
            am = nt.nodes.new("ShaderNodeMath")
            am.operation = "MULTIPLY_ADD"                # 1 - PUFF * mask * (1-v)^2
            am.inputs[1].default_value = -QUILT_PUFF
            am.inputs[2].default_value = 1.0
            nt.links.new(mk.outputs["Value"], am.inputs[0])
            mp = nt.nodes.new("ShaderNodeMix")
            mp.data_type = "RGBA"
            mp.blend_type = "MULTIPLY"
            mp.inputs["Factor"].default_value = 1.0
            nt.links.new(final, mp.inputs["A"])
            nt.links.new(am.outputs["Value"], mp.inputs["B"])
            final = mp.outputs["Result"]
    nt.links.new(final, emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.nodes.active = tex
    body.data.materials.clear()
    body.data.materials.append(mat)
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.samples = 4
    scn.cycles.device = "CPU"
    img.generated_color = (*DARK, 1.0)   # unbaked texels (poorly covered islands, paw soles) must be coat, not grey
    bpy.ops.object.bake(type="EMIT", margin=16)
    img.filepath_raw = os.path.join(OUT, "wolf_diffuse.png")
    img.file_format = "PNG"
    img.save()
    # final material: just the painted image (Godot replaces it with the fur shader + this texture)
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    t2 = nt.nodes.new("ShaderNodeTexImage")
    t2.image = img
    nt.links.new(t2.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return img


# ---------------------------------------------------------------- review renders
CAM_K = 1.0                          # camera distance / height scale (the deer is bigger)
HEAD_TGT = Vector((0, 0.6, 0.85))   # where the head close-up looks
PAW_TGT = Vector((0.1, 0.25, 0.05))   # where the paw close-up looks


def render_views(rig, body, tag, frame=None, views=("side", "front", "top")):
    if not RENDER: return
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 900
    scn.render.resolution_y = 700
    scn.render.film_transparent = False
    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    scn.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.62, 0.68, 0.76, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    if not bpy.data.objects.get("sun"):
        sd = bpy.data.lights.new("sun", "SUN")
        sd.energy = 3.0
        so = bpy.data.objects.new("sun", sd)
        so.rotation_euler = Euler((math.radians(50), math.radians(10), math.radians(140)))
        bpy.context.collection.objects.link(so)
        gm = bpy.data.meshes.new("ground")
        gm.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
        go = bpy.data.objects.new("ground", gm)
        gmat = bpy.data.materials.new("snow")
        gmat.use_nodes = True
        gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.85, 0.87, 0.9, 1)
        gm.materials.append(gmat)
        bpy.context.collection.objects.link(go)
    cam = bpy.data.objects.get("cam")
    if cam is None:
        cd = bpy.data.cameras.new("cam")
        cd.lens = 50
        cam = bpy.data.objects.new("cam", cd)
        bpy.context.collection.objects.link(cam)
    scn.camera = cam
    if frame is not None:
        scn.frame_set(frame)
    look = Vector((0, 0.05, 0.45)) * CAM_K
    spots = {"side": Vector((3.2, 0.1, 0.75)) * CAM_K, "front": Vector((1.6, 2.6, 0.95)) * CAM_K, "top": Vector((0.01, 0.1, 3.4)) * CAM_K,
             "back": Vector((-1.4, -2.6, 1.0)) * CAM_K, "head": HEAD_TGT + Vector((0.9, 0.9, 0.2)) * CAM_K,
             "paw": PAW_TGT + Vector((0.55, 0.65, 0.25))}
    for vname in views:
        pos = spots[vname]
        cam.location = pos
        tgt = HEAD_TGT if vname == "head" else (PAW_TGT if vname == "paw" else look)
        d = (tgt - pos).normalized()
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        scn.render.filepath = os.path.join(RENDER, f"{tag}_{vname}.png")
        bpy.ops.render.render(write_still=True)


def build_model():
    clear()
    body = build_body()
    add_tufts(body)   # (shape comes from the metaballs; shape_body() is for the old skin body)
    for p in body.data.polygons: p.use_smooth = True
    paint_body(body)
    parts = build_parts(body)
    shards = build_shards(body)
    stretch_y([body, shards] + parts)
    rig = build_armature()
    body = bind(body, parts, shards, rig)
    body.name = "wolf_mesh"
    bake_texture(body)
    return rig, body


if __name__ == "__main__":
    rig, body = build_model()
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    print("WOLF3 tris", tris, "bones", len(rig.data.bones), "groups", len(body.vertex_groups))
    def zr(y0, y1, xmax=0.06):
        zs = [v.co.z for v in body.data.vertices if y0 < v.co.y < y1 and abs(v.co.x) < xmax]
        return (round(min(zs), 3), round(max(zs), 3)) if zs else None
    print("WOLF3 dims chest", zr(0.0, 0.15), "withers", zr(0.18, 0.26), "waist", zr(-0.18, -0.06), "hips", zr(-0.36, -0.26),
          "len y", round(min(v.co.y for v in body.data.vertices), 3), round(max(v.co.y for v in body.data.vertices), 3),
          "maxz", round(max(v.co.z for v in body.data.vertices), 3))
    render_views(rig, body, "rest", views=("side", "front", "top", "head", "back"))
    # clips
    import wolf_anim
    rep = wolf_anim.author(rig)
    print("WOLF3 clips", rep)
    print("WOLF3 speeds", {k: round(v, 2) for k, v in wolf_anim.CLIP_SPEED.items()})
    for nm in ("Col", "Mot"):
        ca = body.data.color_attributes.get(nm)
        if ca: body.data.color_attributes.remove(ca)
    # strips: 6 frames per clip, side view (3/4 view for death so the roll reads)
    if RENDER and "--nostrips" not in sys.argv:
        scn = bpy.context.scene
        only = [a[6:] for a in sys.argv if a.startswith("strip=")]
        for name, (n, loop, fn) in wolf_anim.CLIPS.items():
            if only and name not in only[0].split(","): continue
            rig.animation_data.action = bpy.data.actions[name]
            k = 6
            for i in range(k):
                f = round(i * (n - (0 if not loop else n / k)) / (k - 1)) if not loop else round(i * n / k)
                render_views(rig, body, f"anim_{name}_{i}", frame=f, views=("side",))
        rig.animation_data.action = None
        scn.frame_set(0)
    # export
    for pb in rig.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    glb = os.path.join(OUT, "wolf_rig.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_force_sampling=True,
                              export_frame_step=1, export_yup=True, export_apply=False)
    print("WOLF3 glb", glb, os.path.getsize(glb))
