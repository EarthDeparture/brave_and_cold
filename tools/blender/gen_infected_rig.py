"""
Infected v3: a bulky winter civilian, TLD silhouette (layered parka, toque, work pants, heavy boots), PZ-style variety
by palette, and an infection read: grey-blue pallor, dark sunken eyes, blood round the mouth and down the front,
frost on the shoulders. Same pipeline as the R7 animals (gen_wolf_rig): metaball anatomy -> voxel remesh -> smooth ->
decimate, painted vertex colours baked to a 1024 diffuse, a skinned armature, glb export.

Run: blender.exe --background --factory-startup --python gen_infected_rig.py -- <out_dir> [render_dir] [variant=N]
Blender coords: +Y forward (glTF -> Godot -Z), +Z up, feet on z = 0, ~1.78 m tall. .L bones sit at +X (as the animals).
"""
import sys
import os
import math
import random
import bpy
from mathutils import Vector, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_wolf_rig as g

VARIANT = 0
for a in sys.argv:
    if a.startswith("variant="):
        VARIANT = int(a[8:])
rng = random.Random(7000 + VARIANT)
GIRTH = [1.0, 1.12, 0.93, 1.06][VARIANT % 4]     # body variety: heavy-set .. lean (torso / limb girth)

# ---------------------------------------------------------------- wardrobe palettes (linear) - muted TLD colours
# (first game capture: the first palette read as candy-bright under the game sun - mustard, sky blue, tomato. TLD
# clothing is dusty and low-chroma, so every colour sits well down in value and saturation)
PARKAS = [(0.050, 0.058, 0.036),   # olive drab
          (0.085, 0.030, 0.024),   # faded oxblood
          (0.026, 0.034, 0.050),   # navy
          (0.080, 0.064, 0.042),   # tan canvas
          (0.14, 0.062, 0.022),    # road-crew orange (dirty)
          (0.032, 0.032, 0.033)]   # charcoal
PANTS = [(0.030, 0.036, 0.050), (0.042, 0.038, 0.031), (0.020, 0.020, 0.023), (0.050, 0.046, 0.038)]
TOQUES = [(0.065, 0.016, 0.014), (0.04, 0.04, 0.045), (0.018, 0.034, 0.02), (0.02, 0.03, 0.05), None]   # (a beige one read as a bald skull)
PARKA = PARKAS[VARIANT % len(PARKAS)]
PANT = PANTS[(VARIANT * 3 + 1) % len(PANTS)]
TOQUE = TOQUES[(VARIANT * 2) % len(TOQUES)]
HAIR = (0.03, 0.022, 0.015)
SKIN = (0.055, 0.06, 0.057)        # grey-green pallor (not living pink); 0.095 still read chalk-white at 1.4 m in the sun
SKIN_DARK = (0.018, 0.018, 0.023)  # bruised / sunken
EYE = (0.015, 0.012, 0.012)        # dark sockets
BLOOD = (0.022, 0.0045, 0.0035)    # old, dark, almost black-red (0.045 still read as bright paint in the sun)
BOOT = (0.030, 0.022, 0.015)
SOLE = (0.02, 0.02, 0.02)
LINER = (0.13, 0.12, 0.10)         # fleece cuff / hood lining (grubby)
ZIP = (0.015, 0.015, 0.015)

# ---------------------------------------------------------------- volumes: (centre, half extents, tilt X deg, tilt Y deg)
SH = 1.40      # shoulder height
B = [
    ((0, 0.0, 0.96), (0.175, 0.125, 0.12), 0, 0),       # pelvis
    ((0, 0.0, 0.86), (0.22, 0.17, 0.09), 0, 0),         # parka skirt over the hips
    ((0, 0.0, 0.78), (0.215, 0.165, 0.06), 0, 0),       # parka hem (mid-thigh, TLD long parka)
    ((0, 0.015, 1.10), (0.205, 0.155, 0.17), 0, 0),     # belly under the parka
    ((0, 0.012, 1.27), (0.235, 0.17, 0.19), 0, 0),      # chest: one round padded mass (separate pec / shoulder
                                                        # blobs read as a muscled bare torso at 1.4 m)
    ((0, 0.162, 1.12), (0.02, 0.012, 0.30), 0, 0),      # zip placket (raised strip)
    ((0, 0.075, 1.485), (0.092, 0.035, 0.05), 0, 0),    # stand-up collar, front
    ((0, 0.003, 1.695), (0.104, 0.117, 0.024), 0, 0),   # toque cuff (folded band)
    ((0, -0.02, 1.38), (0.21, 0.14, 0.09), 0, 0),       # upper back
    ((0, -0.075, 1.49), (0.15, 0.10, 0.065), 0, 0),     # hood bunched behind the neck
    ((0, 0.035, 1.47), (0.11, 0.09, 0.055), 0, 0),      # collar
    ((0, 0.015, 1.52), (0.06, 0.06, 0.06), 0, 0),       # neck
    ((0, 0.02, 1.635), (0.092, 0.105, 0.118), 0, 0),    # cranium
    ((0, 0.055, 1.565), (0.068, 0.07, 0.052), 0, 0),    # jaw
    ((0, 0.094, 1.668), (0.076, 0.032, 0.025), 0, 0),   # brow ridge (heavy: deep-set eyes)
    ((0, 0.122, 1.612), (0.021, 0.03, 0.036), 15, 0),   # nose
    ((0, 0.10, 1.575), (0.045, 0.025, 0.02), 0, 0),     # mouth / lips (slack)
    ((0, 0.005, 1.715), (0.098, 0.112, 0.07), 0, 0),    # toque / hair cap
]
for sx in (1, -1):
    B += [
        ((sx * 0.072, 0.075, 1.605), (0.032, 0.03, 0.03), 0, 0),          # cheekbone
        ((sx * 0.094, 0.005, 1.625), (0.016, 0.028, 0.034), 0, 0),        # ear
        ((sx * 0.19, 0.0, 1.39), (0.092, 0.10, 0.075), 0, 0),             # padded shoulder (low, rounded)
        ((sx * 0.077, 0.0, 1.49), (0.035, 0.07, 0.05), 0, 0),              # collar sides
        ((sx * 0.12, 0.152, 1.0), (0.062, 0.013, 0.028), 0, 0),           # pocket flap
        ((sx * 0.495, 0.04, 0.885), (0.062, 0.064, 0.045), 0, -30 * sx), # cuff
        ((sx * 0.53, 0.058, 0.80), (0.024, 0.045, 0.05), 0, -30 * sx),   # hand (bare, grey; back of the hand)
        ((sx * 0.105, 0.0, 0.76), (0.098, 0.108, 0.21), 0, 0),           # thigh (bulky work / snow pants)
        ((sx * 0.108, 0.005, 0.62), (0.085, 0.092, 0.08), 0, 0),         # lower thigh
        ((sx * 0.11, 0.01, 0.52), (0.075, 0.08, 0.075), 0, 0),           # knee
        ((sx * 0.11, -0.005, 0.36), (0.074, 0.08, 0.15), 0, 0),          # shin
        ((sx * 0.11, -0.005, 0.24), (0.072, 0.078, 0.08), 0, 0),         # lower shin
        ((sx * 0.11, 0.0, 0.15), (0.078, 0.085, 0.055), 0, 0),           # boot shaft
        ((sx * 0.11, 0.045, 0.06), (0.068, 0.145, 0.06), 0, 0),          # boot
    ]


for sx in (1, -1):   # sleeve: an even padded tube (four separate arm blobs read as biceps / forearm muscles)
    a, b = Vector((sx * 0.215, 0.0, 1.40)), Vector((sx * 0.49, 0.038, 0.895))
    for i in range(11):
        u = i / 10.0
        c = a.lerp(b, u)
        r = 0.074 - 0.010 * u + 0.004 * math.exp(-((u - 0.5) / 0.12) ** 2)   # slight fullness at the elbow
        B.append(((c.x, c.y, c.z), (r, r * 1.05, 0.07), 0, -30 * sx))
NEG = [((0.037, 0.118, 1.638), (0.026, 0.03, 0.018)), ((-0.037, 0.118, 1.638), (0.026, 0.03, 0.018)),
       ((0.0, 0.128, 1.573), (0.032, 0.022, 0.011))]
for sx in (1, -1):   # fingers (four, curled together) and a thumb, instead of one mitten blob
    B += [((sx * 0.556, 0.075, 0.735), (0.012, 0.03, 0.032), 0, -30 * sx),
          ((sx * 0.548, 0.090, 0.745), (0.011, 0.012, 0.03), 0, -30 * sx),
          ((sx * 0.540, 0.083, 0.80), (0.012, 0.022, 0.012), 25, -30 * sx)]


DEC_TRIS = 4300.0       # (head / hands protected: face 630 -> ~1860 polys; total ~9.5k tris, was 9.0k)
DEC_VG_FACTOR = 1.0
DEC_VG_INVERT = True
for a in sys.argv:
    if a.startswith("decvg="):
        DEC_VG_FACTOR = float(a[6:].split(",")[0])
        DEC_VG_INVERT = a[6:].split(",")[1] == "inv"
    if a.startswith("dectris="):
        DEC_TRIS = float(a[8:])


def build_body():
    mb = bpy.data.metaballs.new("inf_mb")
    mb.resolution = 0.011
    mb.render_resolution = 0.011
    mb.threshold = 0.6
    mo = bpy.data.objects.new("inf_mb", mb)
    bpy.context.collection.objects.link(mo)
    for c, h, tx, ty in B:
        e = mb.elements.new(type="ELLIPSOID")
        e.co = Vector(c)
        e.radius = 1.55
        k = GIRTH if (c[2] < 1.49 and c[2] > 0.18) else 1.0      # head and boots keep their size
        e.size_x, e.size_y, e.size_z = h[0] * k, h[1] * k, h[2]
        e.stiffness = 2.2
        e.rotation = Euler((math.radians(tx), math.radians(ty), 0)).to_quaternion()
    for c, h in NEG:   # carved: eye sockets, mouth (paint alone read as a flat mask at 3 m)
        e = mb.elements.new(type="ELLIPSOID")
        e.co = Vector(c)
        e.radius = 1.0
        e.size_x, e.size_y, e.size_z = h
        e.stiffness = 2.0
        e.use_negative = True
    bpy.context.view_layer.update()
    g.activate(mo)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    obj.name = "infected"
    rm = obj.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = 0.010
    bpy.ops.object.modifier_apply(modifier="remesh")
    sm = obj.modifiers.new("smooth", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = 3
    bpy.ops.object.modifier_apply(modifier="smooth")
    # the face needs the triangles: a uniform 4500-tri collapse left the eyes / nose / mouth 2-3 tris each (a blur at
    # 1.4 m). A vertex-group weighted collapse keeps the head dense and takes the budget back from the parka and legs.
    vg = obj.vertex_groups.new(name="dec")
    for v in obj.data.vertices:
        head = v.co.z > 1.53 and abs(v.co.x) < 0.14 and v.co.y > -0.03
        hand = abs(v.co.x) > 0.5 and v.co.z < 0.86
        vg.add([v.index], 1.0 if (head or hand) else 0.0, "REPLACE")
    dc = obj.modifiers.new("dec", "DECIMATE")
    dc.ratio = DEC_TRIS / max(1, len(obj.data.polygons))
    dc.use_symmetry = True
    dc.symmetry_axis = "X"
    if DEC_VG_FACTOR > 0.0:
        dc.vertex_group = "dec"
        dc.invert_vertex_group = DEC_VG_INVERT
        dc.vertex_group_factor = DEC_VG_FACTOR
    bpy.ops.object.modifier_apply(modifier="dec")
    obj.vertex_groups.remove(obj.vertex_groups["dec"])
    nh = sum(1 for pl in obj.data.polygons if pl.center.z > 1.53 and abs(pl.center.x) < 0.14 and pl.center.y > -0.03)
    print("INF3 decimate polys", len(obj.data.polygons), "face", nh)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def blood_noise(p):
    """Blotchy 0..1 field for blood drips / stains (no texture lookup: cheap hash of position)."""
    v = math.sin(p.x * 61.0 + p.z * 23.0) * math.sin(p.z * 47.0 - p.x * 11.0 + VARIANT) + 0.5 * math.sin(p.z * 130.0 + p.x * 90.0)
    return max(0.0, min(1.0, 0.5 + 0.6 * v))


def body_colour(p, n):
    x, y, z = p.x, p.y, p.z
    ax = abs(x)
    # boots
    if z < 0.215 and ax > 0.03:
        return SOLE if z < 0.018 else BOOT
    # pants
    if z < 0.735 and ax < 0.30:
        c = PANT
        if 0.47 < z < 0.58 and y > 0.0:                          # worn knees
            c = mix(c, (0.13, 0.12, 0.10), 0.35)
        return c
    # head
    if z > 1.495 and ax < 0.15:
        if TOQUE is not None and z > 1.70 - 0.03 * max(0.0, y):
            return TOQUE
        if TOQUE is None and z > 1.69 and y < 0.07:
            return HAIR
        if ax > 0.08 and y < 0.03 and z > 1.6:                    # hair over the ears
            return HAIR
        c = SKIN
        if y > 0.06:
            # eye sockets: two dark sunken patches under the brow
            for ex in (0.038, -0.038):
                d = math.hypot((x - ex) / 0.026, (z - 1.635) / 0.018)
                if d < 1.0:
                    return mix(EYE, SKIN_DARK, d * d)
                if d < 1.7:
                    c = mix(SKIN_DARK, c, (d - 1.0) / 0.7)
            # mouth: blood smeared round it and down the chin
            dm = math.hypot(x / 0.038, (z - 1.575) / 0.022)
            if dm < 1.0:
                return mix(BLOOD, (0.05, 0.01, 0.01), 0.3)
            if z < 1.585 and ax < 0.045 and blood_noise(p) > 0.55:
                return BLOOD
            if 1.6 < z < 1.62 and ax > 0.05:                       # sallow under the cheekbone
                c = mix(c, SKIN_DARK, 0.25)
        elif y < -0.06 and z < 1.6:                                  # nape
            c = mix(c, SKIN_DARK, 0.2)
        if z < 1.535:                                                # neck in the collar shadow
            c = mix(c, SKIN_DARK, 0.4)
        return c
    # bare hands
    if ax > 0.49 and z < 0.875:
        return mix(SKIN, SKIN_DARK, 0.35 + 0.45 * (0.84 - z) / 0.1)
    # parka
    c = PARKA
    if ax > 0.47 and z < 0.93:                                      # fleece cuffs
        c = LINER
    if y < -0.04 and 1.44 < z < 1.56:                                # hood lining showing at the rim
        c = mix(PARKA, LINER, 0.55 if n.z > 0.3 else 0.0)
    if ax < 0.010 and y > 0.1 and 0.80 < z < 1.46:                   # zip (subtle: a hard black line read as a scar)
        c = mix(c, ZIP, 0.4)
    if 0.10 < ax < 0.19 and y > 0.1 and 0.95 < z < 1.06:             # hand-warmer pockets (a shade darker)
        c = mix(c, (0, 0, 0), 0.25)
    # quilting: stitched seams every 9 cm round the body and down the sleeves, a yoke seam across the shoulders
    if 1.33 < z < 1.338:
        c = mix(c, (0, 0, 0), 0.45)
    if 0.11 < y < 0.2 and 0.06 < ax < 0.18 and 0.97 < z < 1.03:      # pocket flap edge
        c = mix(c, (0, 0, 0), 0.3)
    if 0.735 < z < 0.765:                                            # hem band
        c = mix(c, (0, 0, 0), 0.3)
    # blood: a dried bib under the chin soaked into the collar and chest, a few long streaks below it
    if y > 0.05 and z > 1.05 and ax < 0.13:
        bib = max(0.0, (z - 1.24) / 0.22) * (1.0 - ax / 0.13)
        streak = (0.5 + 0.5 * math.sin(x * 140.0 + 1.3 * VARIANT)) * max(0.0, (z - 1.05) / 0.4) * (1.0 - ax / 0.13)
        k = max(bib * (0.75 + 0.25 * blood_noise(p)), streak if streak > 0.55 else 0.0)
        if k > 0.35:
            c = mix(c, BLOOD, min(0.9, k))
    # grime toward the hem and sleeves
    if z < 0.9:
        c = mix(c, (0.04, 0.035, 0.03), 0.25 * (1.0 - (z - 0.735) / 0.165))
    return c


def is_quilted(p):
    """Padded parka body and sleeves (seams are baked there in texture space, see g.QUILT_PERIOD)."""
    ax = abs(p.x)
    if p.z < 0.77 or p.z > 1.45:
        return False
    if ax > 0.47 and p.z < 0.93:            # cuffs
        return False
    if ax < 0.03 and p.y > 0.1:              # zip placket
        return False
    return True


def quilt_u(p):
    """Coordinate the parka seams are spaced along: object Z on the torso, distance down the arm axis on a sleeve
    (shoulder -> elbow -> wrist), so sleeve seams ring the arm instead of slanting across it."""
    sx = 1.0 if p.x >= 0 else -1.0
    sh = Vector((sx * 0.215, 0.0, 1.40))
    el = Vector((sx * 0.37, 0.012, 1.135))
    wr = Vector((sx * 0.505, 0.042, 0.865))
    best = None
    for a, b, base in ((sh, el, 0.0), (el, wr, (el - sh).length)):
        d = b - a
        t = max(0.0, min(1.0, (p - a).dot(d) / d.length_squared))
        dist = (p - (a + d * t)).length
        if best is None or dist < best[0]:
            best = (dist, base + t * d.length, t, a is sh)
    dist, u, t, upper = best
    if abs(p.x) < 0.19 or dist > 0.12 or (upper and t <= 0.0):
        return p.z
    return 1.40 - u      # starts at the yoke height, increases downward like the torso's Z decreases


def body_mottle(p, n):
    """Frost / snow dusting on up-facing surfaces of the shoulders, hood and toque (0..1)."""
    if n.z < 0.5 or p.z < 1.33:
        return 0.0
    if abs(p.x) < 0.12 and p.y > -0.02 and p.z < 1.70:   # never the face
        return 0.0
    if abs(p.x) < 0.15 and 1.44 < p.z < 1.69:            # nor the neck / jaw / ears (white blotches read as mould)
        return 0.0
    return min(1.0, (n.z - 0.5) / 0.4) * (0.55 if abs(p.x) > 0.12 else 0.35)


# ---------------------------------------------------------------- skeleton (Blender coords)
BONES = [
    ("root", (0, -0.1, 0.0), (0, 0.1, 0.0), None),
    ("pelvis", (0, 0.0, 0.93), (0, 0.0, 1.05), "root"),
    ("spine1", (0, 0.0, 1.05), (0, 0.0, 1.19), "pelvis"),
    ("spine2", (0, 0.0, 1.19), (0, 0.0, 1.32), "spine1"),
    ("chest", (0, 0.0, 1.32), (0, 0.0, 1.47), "spine2"),
    ("neck", (0, 0.01, 1.47), (0, 0.02, 1.565), "chest"),
    ("head", (0, 0.02, 1.565), (0, 0.03, 1.77), "neck"),
    ("jaw", (0, 0.03, 1.585), (0, 0.105, 1.55), "head"),
]
for s, sx in (("L", 1), ("R", -1)):
    BONES += [
        ("shoulder." + s, (sx * 0.04, 0.0, 1.43), (sx * 0.19, 0.0, 1.41), "chest"),
        ("upperarm." + s, (sx * 0.215, 0.0, 1.40), (sx * 0.37, 0.012, 1.135), "shoulder." + s),
        ("forearm." + s, (sx * 0.37, 0.012, 1.135), (sx * 0.505, 0.042, 0.865), "upperarm." + s),
        ("hand." + s, (sx * 0.505, 0.042, 0.865), (sx * 0.56, 0.07, 0.74), "forearm." + s),
        ("thigh." + s, (sx * 0.105, 0.0, 0.94), (sx * 0.11, 0.012, 0.52), "pelvis"),
        ("shin." + s, (sx * 0.11, 0.012, 0.52), (sx * 0.11, -0.005, 0.10), "thigh." + s),
        ("foot." + s, (sx * 0.11, -0.005, 0.10), (sx * 0.11, 0.12, 0.035), "shin." + s),
        ("toe." + s, (sx * 0.11, 0.12, 0.035), (sx * 0.11, 0.20, 0.03), "foot." + s),
    ]

# hook the shared pipeline
g.BONES = BONES
g.body_colour = body_colour
g.body_mottle = body_mottle
g.SY = 1.0
g.HEAD_Y = 99.0
g.BASE = PARKA
g.DARK = (0.03, 0.03, 0.03)
g.MOTTLE = (0.45, 0.50, 0.55)      # frost dusting
g.CAM_K = 2.0
g.QUILT_PERIOD = 0.09
g.QUILT_WIDTH = 0.007
g.QUILT_DARK = 0.45
g.QUILT_PUFF = 0.22
g.NOISE_SCALE = (9.0, 9.0, 9.0)    # cloth: even, coarse mottling (the fur stretch read as a fine knit grid)
g.RAMP_LO = (0.90, 0.90, 0.91, 1)
g.RAMP_HI = (1.07, 1.07, 1.08, 1)
g.HEAD_TGT = Vector((0, 0.05, 1.62))
g.PAW_TGT = Vector((0.5, 0.05, 0.8))


def fill_unweighted(body):
    """Heat weights skip detached islands (a pocket flap, a finger tip the remesh split off): the glTF export then
    binds them to a 'neutral_bone' and they hang in the air while the body moves. Give each such vertex the weights
    of the nearest weighted one."""
    from mathutils.kdtree import KDTree
    me = body.data
    gn = {vg.index: vg.name for vg in body.vertex_groups}
    weighted = [v for v in me.vertices if any(ge.weight > 1e-4 for ge in v.groups)]
    empty = [v for v in me.vertices if not any(ge.weight > 1e-4 for ge in v.groups)]
    if not empty:
        print("INF3 unweighted 0")
        return
    kd = KDTree(len(weighted))
    for i, v in enumerate(weighted):
        kd.insert(v.co, i)
    kd.balance()
    for v in empty:
        _co, i, _d = kd.find(v.co)
        for ge in weighted[i].groups:
            if ge.weight > 1e-4:
                body.vertex_groups[gn[ge.group]].add([v.index], ge.weight, "REPLACE")
    print("INF3 unweighted", len(empty), "filled from nearest")


def build_model():
    g.clear()
    body = build_body()
    g.paint_body(body)
    me = body.data
    qa = me.color_attributes.new("Quilt", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            q = 1.0 if is_quilted(me.vertices[me.loops[li].vertex_index].co) else 0.0
            qa.data[li].color = (q, q, q, 1.0)
    qu = me.attributes.new("QuiltU", "FLOAT", "POINT")
    for v in me.vertices:
        qu.data[v.index].value = quilt_u(v.co)
    rig = g.build_armature()
    body = g.bind(body, [], None, rig)
    body.name = "infected_mesh"
    fill_unweighted(body)
    g.bake_texture(body)
    return rig, body


if __name__ == "__main__":
    rig, body = build_model()
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    zs = [v.co.z for v in body.data.vertices]
    xs = [v.co.x for v in body.data.vertices]
    print("INF3 variant", VARIANT, "tris", tris, "bones", len(rig.data.bones), "groups", len(body.vertex_groups),
          "height", round(max(zs), 3), "span x", round(min(xs), 3), round(max(xs), 3))
    g.render_views(rig, body, "rest", views=("side", "front", "head", "back"))
    # weight check: a reach-and-lurch pose (arms up and forward, head forward, one knee bent)
    pb = rig.pose.bones
    pb["upperarm.L"].rotation_euler = (math.radians(70), 0, math.radians(-20))
    pb["upperarm.R"].rotation_euler = (math.radians(55), 0, math.radians(20))
    pb["forearm.L"].rotation_euler = (math.radians(20), 0, 0)
    pb["neck"].rotation_euler = (math.radians(25), 0, 0)
    pb["spine2"].rotation_euler = (math.radians(12), 0, 0)
    pb["thigh.R"].rotation_euler = (math.radians(35), 0, 0)
    pb["shin.R"].rotation_euler = (math.radians(-50), 0, 0)
    pb["jaw"].rotation_euler = (math.radians(-18), 0, 0)
    bpy.context.view_layer.update()
    g.render_views(rig, body, "posetest", views=("side", "front"))
    for p in rig.pose.bones:
        p.rotation_euler = (0, 0, 0)
        p.location = (0, 0, 0)
    import infected_anim as IA
    rep = IA.author(rig)
    print("INF3 clips", rep)
    print("INF3 speeds", {k: round(v, 2) for k, v in IA.CLIP_SPEED.items()})
    if g.RENDER and "--nostrips" not in sys.argv:
        for name, (n, loop, fn) in IA.CLIPS.items():
            rig.animation_data.action = bpy.data.actions[name]
            for i in range(6):
                f = round(i * n / 6) if loop else round(i * n / 5)
                g.render_views(rig, body, f"anim_{name}_{i}", frame=f, views=("side",))
        rig.animation_data.action = None
    for p in rig.pose.bones:
        p.rotation_euler = (0, 0, 0)
        p.location = (0, 0, 0)
    for nm in ("Col", "Mot", "Quilt"):
        ca = body.data.color_attributes.get(nm)
        if ca: body.data.color_attributes.remove(ca)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.context.scene.render.fps = 30
    glb = os.path.join(g.OUT, "infected_v3_%d.glb" % VARIANT)
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_force_sampling=True,
                              export_frame_step=1, export_yup=True, export_apply=False)
    print("INF3 glb", glb, os.path.getsize(glb))
