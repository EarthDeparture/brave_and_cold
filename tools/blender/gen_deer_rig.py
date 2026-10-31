"""
Run: blender.exe --background --factory-startup --python gen_deer_rig.py -- <out_dir> [render_dir] [--nostrips]
Deer v3 (R7, single model #2): whitetail buck on the wolf v3 pipeline (gen_wolf_rig: metaball anatomy -> remesh ->
decimate -> auto-weighted 30-bone rig -> baked painted diffuse; wolf_anim: procedural clips with 2-bone leg IK).
TLD deer: slim, long-legged, small head on a long upright neck, big leaf ears, greyish-brown winter coat with a
darker back, white belly / throat / chin / muzzle band, black nose, dark eye, short tail brown on top and white
underneath (raised as a white "flag" when it bolts), black hooves; bucks carry antlers. Coat is short: only a few
hard flaps (belly line, throat, back of the thighs) break the silhouette.
Facing +Y, ground z = 0, withers ~1.02 m, nose to tail ~1.75 m.
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_wolf_rig as g
import wolf_anim as A

# ---------------------------------------------------------------- skeleton
P = {
    "rump": (0, -0.60, 0.96), "hips": (0, -0.42, 0.98), "waist": (0, -0.12, 0.97), "chest": (0, 0.18, 0.96),
    "withers": (0, 0.42, 1.02), "neckb": (0, 0.52, 1.08), "neck": (0, 0.64, 1.22), "skull": (0, 0.78, 1.40),
    "head": (0, 0.84, 1.38), "stop": (0, 0.87, 1.37), "muzzle": (0, 0.93, 1.34), "nose": (0, 0.985, 1.32),
    "t1": (0, -0.66, 0.93), "t2": (0, -0.70, 0.88), "t3": (0, -0.72, 0.85), "t4": (0, -0.74, 0.82),
}
for s, sx in (("L", 1), ("R", -1)):
    P["sh" + s] = (sx * 0.11, 0.42, 0.80)
    P["elb" + s] = (sx * 0.11, 0.33, 0.58)
    P["wr" + s] = (sx * 0.10, 0.42, 0.33)
    P["fp" + s] = (sx * 0.10, 0.45, 0.08)
    P["ft" + s] = (sx * 0.10, 0.50, 0.0)
    P["hip" + s] = (sx * 0.12, -0.45, 0.90)
    P["stf" + s] = (sx * 0.12, -0.32, 0.62)
    P["hock" + s] = (sx * 0.11, -0.55, 0.40)
    P["hp" + s] = (sx * 0.11, -0.50, 0.08)
    P["ht" + s] = (sx * 0.11, -0.45, 0.0)

EAR = {}   # side -> (base, direction)
for s, sx in (("L", 1), ("R", -1)):
    EAR[s] = (Vector((sx * 0.05, 0.765, 1.465)), Vector((sx * 0.72, -0.30, 0.62)).normalized())

BONES = [
    ("root", (0, -0.1, 0.0), (0, 0.1, 0.0), None),
    ("pelvis", "rump", "hips", "root"),
    ("spine1", "hips", "waist", "pelvis"),
    ("spine2", "waist", "chest", "spine1"),
    ("chest", "chest", "withers", "spine2"),
    ("neck1", "withers", "neck", "chest"),
    ("neck2", "neck", "skull", "neck1"),
    ("head", "skull", "nose", "neck2"),
    ("jaw", (0, 0.84, 1.33), (0, 0.955, 1.295), "head"),
    ("tail1", "rump", "t1", "pelvis"),
    ("tail2", "t1", "t2", "tail1"),
    ("tail3", "t2", "t4", "tail2"),
]
for s, sx in (("L", 1), ("R", -1)):
    b, d = EAR[s]
    BONES += [
        ("ear." + s, tuple(b), tuple(b + d * 0.16), "head"),
        ("upperarm." + s, "sh" + s, "elb" + s, "chest"),
        ("forearm." + s, "elb" + s, "wr" + s, "upperarm." + s),
        ("wrist." + s, "wr" + s, "fp" + s, "forearm." + s),
        ("fpaw." + s, "fp" + s, "ft" + s, "wrist." + s),
        ("thigh." + s, "hip" + s, "stf" + s, "pelvis"),
        ("shin." + s, "stf" + s, "hock" + s, "thigh." + s),
        ("hock." + s, "hock" + s, "hp" + s, "shin." + s),
        ("hpaw." + s, "hp" + s, "ht" + s, "hock." + s),
    ]

# ---------------------------------------------------------------- variant + palette (linear)
VARIANT = "doe" if "doe" in sys.argv else "stag"
STAG = VARIANT == "stag"
if STAG:
    COAT = (0.095, 0.055, 0.031)      # warm dark brown body
    BACK = (0.072, 0.042, 0.024)
    NECK = (0.034, 0.021, 0.014)      # near-black thick neck (TLD stag)
    LEGS = (0.19, 0.115, 0.055)       # tan legs
    LOWLEG = (0.13, 0.08, 0.04)
else:
    COAT = (0.11, 0.077, 0.058)       # grey-brown doe
    BACK = (0.08, 0.056, 0.043)
    NECK = COAT
    LEGS = (0.12, 0.082, 0.062)
    LOWLEG = (0.045, 0.034, 0.03)     # dark lower legs
WHITE = (0.50, 0.47, 0.42)
PALE = (0.25, 0.20, 0.14)             # stag muzzle / jaw band (buff, not snow white)
NOSE = (0.008, 0.007, 0.006)
HOOF = (0.012, 0.011, 0.010)
EYE = (0.012, 0.008, 0.006)
INNER_EAR = (0.36, 0.33, 0.30) if not STAG else (0.30, 0.25, 0.20)
ANTLER = (0.12, 0.095, 0.05)          # olive-brown (TLD), tips paler
ANTLER_TIP = (0.26, 0.23, 0.16)
MOTTLE = tuple(c * 1.55 for c in COAT)   # soft lighter patches in the coat colour (pale grey read as white spots)
EYE_POS = {1: Vector((0.062, 0.83, 1.425)), -1: Vector((-0.062, 0.83, 1.425))}

BLOBS = [
    ((0, 0.24, 0.84), (0.165, 0.28, 0.20), 0),       # ribcage (deep enough, narrow)
    ((0, 0.42, 0.95), (0.13, 0.12, 0.10), 0),        # withers
    ((0, 0.50, 0.84), (0.10, 0.08, 0.12), 0),        # brisket
    ((0, -0.02, 0.84), (0.165, 0.24, 0.17), 0),      # belly
    ((0, -0.22, 0.89), (0.15, 0.20, 0.14), 0),       # loin
    ((0, -0.42, 0.90), (0.15, 0.15, 0.15), 0),       # pelvis
    ((0, -0.56, 0.92), (0.12, 0.08, 0.12), 0),       # rump
    ((0, 0.55, 1.07), (0.155 if STAG else 0.12, 0.155 if STAG else 0.125, 0.17 if STAG else 0.15), -40),   # neck base
    ((0, 0.63, 1.18), (0.125 if STAG else 0.092, 0.125 if STAG else 0.10, 0.13 if STAG else 0.12), -40),
    ((0, 0.71, 1.30), (0.10 if STAG else 0.076, 0.105 if STAG else 0.088, 0.10), -40),                    # upper neck
    ((0, 0.80, 1.40), (0.07, 0.09, 0.075), 0),       # skull
    ((0, 0.885, 1.36), (0.055, 0.07, 0.055), -18),   # muzzle (shorter, deeper)
    ((0, 0.94, 1.335), (0.045, 0.045, 0.045), -18),  # muzzle tip
    ((0, 0.972, 1.322), (0.034, 0.02, 0.033), 0),    # nose (bigger, blunt)
    ((0, -0.63, 0.94), (0.05, 0.05, 0.07), -42),     # tail
    ((0, -0.69, 0.87), (0.05, 0.04, 0.06), -42),
]
for sx in (1, -1):
    BLOBS += [
        ((sx * 0.05, 0.81, 1.385), (0.04, 0.055, 0.045), 0),              # cheek
        # tilt sign: + leans the blob's top BACK (-Y), - leans it forward
        ((sx * 0.11, 0.39, 0.74), (0.062, 0.09, 0.14), -20),              # shoulder / upper arm (top forward)
        ((sx * 0.11, 0.335, 0.59), (0.05, 0.06, 0.06), 0),                # elbow
        ((sx * 0.105, 0.375, 0.47), (0.048, 0.052, 0.12), 18),            # forearm (top back)
        ((sx * 0.102, 0.405, 0.38), (0.034, 0.036, 0.06), 18),            # forearm -> knee
        ((sx * 0.10, 0.42, 0.33), (0.032, 0.035, 0.035), 0),              # knee (carpus)
        ((sx * 0.10, 0.435, 0.20), (0.031, 0.034, 0.12), 7),              # fore cannon
        ((sx * 0.10, 0.45, 0.08), (0.025, 0.028, 0.03), 0),               # fetlock
        ((sx * 0.10, 0.48, 0.03), (0.026, 0.04, 0.03), 30),               # hoof
        ((sx * 0.12, -0.39, 0.76), (0.07, 0.11, 0.15), 22),               # thigh
        ((sx * 0.12, -0.32, 0.63), (0.055, 0.065, 0.07), 0),              # stifle
        ((sx * 0.115, -0.42, 0.52), (0.048, 0.06, 0.13), -45),            # gaskin
        ((sx * 0.112, -0.50, 0.445), (0.036, 0.045, 0.07), -45),          # gaskin -> hock
        ((sx * 0.11, -0.55, 0.40), (0.032, 0.045, 0.04), 0),              # hock
        ((sx * 0.11, -0.525, 0.24), (0.033, 0.037, 0.15), 8),             # hind cannon
        ((sx * 0.11, -0.50, 0.08), (0.025, 0.028, 0.03), 0),              # fetlock
        ((sx * 0.11, -0.47, 0.03), (0.026, 0.04, 0.03), 30),              # hoof
    ]


def body_colour(p, n):
    x, y, z = p.x, p.y, p.z
    up = n.z
    if y > 0.96:                                     # black nose
        return NOSE
    if 0.925 < y <= 0.96:                            # pale muzzle band behind the nose
        return PALE if STAG else WHITE
    for sx, e in EYE_POS.items():                    # pale eye ring
        if (p - e).length < (0.022 if STAG else 0.03) and x * sx > 0:
            return g.mix(COAT, WHITE, 0.35 if STAG else 0.7)   # stag: faint ring; doe: clear white ring
    if z < 0.055 and abs(x) > 0.06:                  # hooves
        return HOOF
    if y < -0.62:                                    # tail: brown on top, white underneath
        return g.mix(WHITE, BACK, (up + 0.2) / 0.5)
    if y < -0.5 and n.y < -0.55 and z < 0.95:        # pale rump patch
        return g.mix(COAT, WHITE, 0.55)
    if z < 0.75 and abs(x) > 0.06:                   # legs
        if 0.055 <= z < 0.095 and not STAG: return g.mix(LOWLEG, WHITE, 0.6)   # doe: thin pale band just above the hoof
        c = g.mix(LEGS, LOWLEG, max(0.0, min(1.0, (0.45 - z) / 0.3)))
        if x * n.x < 0 and z > 0.35: c = g.mix(c, WHITE, 0.15)              # a little paler inside, upper leg only
        return c
    if y > 0.78 and z > 1.28:                        # head: medium brown, darker crown, pale chin + jaw band
        c = g.mix(g.mix(COAT, NECK, 0.35) if STAG else COAT, BACK, max(0.0, up) * 0.8)   # no tan stripe: medium-dark face
        if up < -0.35 and (not STAG or y > 0.82): c = g.mix(c, PALE if STAG else WHITE, 0.85)   # stag: chin only
        return c
    if 0.5 < y <= 0.80 and z > 1.0:                  # neck
        if STAG:
            if 0.765 < y < 0.80 and up < -0.45: return PALE                 # narrow buff band just under the jaw
            return g.mix(NECK, COAT, max(0.0, (0.56 - y) / 0.1))
        if y > 0.63 and up < -0.15 and n.y > -0.2: return g.mix(COAT, WHITE, 0.9)   # doe: white throat patch, jaw to mid-neck
        return COAT
    if up < -0.55 and z < 0.85:                      # pale belly / inner thighs
        return g.mix(COAT, WHITE, min(1.0, (-up - 0.55) / 0.25) * (0.22 if STAG else 0.85))   # stag: belly only a little paler (dead stag in TLD reads dark)
    return g.mix(COAT, BACK, max(0.0, (up - 0.2) / 0.6))


def body_mottle(p, n):
    k = max(0.0, min(1.0, (n.z - 0.2) / 0.6))
    if p.z < 0.75 and abs(p.x) > 0.06: k = 0.0
    return k * 0.6


def shard_specs():
    sp = []
    for y in (0.30, 0.18, 0.06, -0.06, -0.18):
        for sx in (1, -1):
            sp.append((Vector((sx * 0.03, y, 0.82)), Vector((sx * 0.3, 0, -1)).normalized(), Vector((sx * 0.15, -0.6, -1)).normalized(), 0.04, 0.07))
    for z in (1.12, 1.05):
        sp.append((Vector((0, 0.62, z + 0.05)), Vector((0, 0.35, -1)).normalized(), Vector((0, -0.3, -1)).normalized(), 0.045, 0.06))
    for sx in (1, -1):
        for z in (0.80, 0.70):
            sp.append((Vector((sx * 0.12, -0.45, z)), Vector((0, -1, -0.1)).normalized(), Vector((0, -0.45, -0.9)).normalized(), 0.04, 0.05))
    return sp


def tube(bm, layer, pts, r0, r1, sides, c0, c1):
    """Loft a tapering tube through pts (antler beams / tines)."""
    n = len(pts)
    stations = [(pts[i], r0 + (r1 - r0) * i / (n - 1), r0 + (r1 - r0) * i / (n - 1)) for i in range(n)]
    faces = g.loft(bm, layer, stations, sides, c0)
    for f in faces:
        for l in f.loops:
            t = max(0.0, min(1.0, (l.vert.co - Vector(pts[0])).length / max(0.001, (Vector(pts[-1]) - Vector(pts[0])).length)))
            l[layer] = (*g.mix(c0, c1, t ** 2), 1.0)


def build_parts(body):
    from mathutils.bvhtree import BVHTree
    objs = []

    def jaw(bm, layer):
        g.loft(bm, layer, [((0, 0.84, 1.33), 0.037, 0.018), ((0, 0.90, 1.31), 0.03, 0.015), ((0, 0.955, 1.296), 0.018, 0.01)], 8, PALE if STAG else WHITE)
    objs.append(g.part("jaw", jaw, "jaw"))

    for s_, sx in (("L", 1), ("R", -1)):
        base, d = EAR[s_]

        def ear(bm, layer, base=base, d=d, sx=sx):
            # broad leaf, cupped forward; pale inside, coat outside (single sheet: the game shader draws both sides)
            w = d.cross(Vector((0, 1, 0))).normalized()
            fwd = w.cross(d).normalized()
            if fwd.y < 0: fwd = -fwd
            L = 0.16 if STAG else 0.19
            k = 1.0 if STAG else 1.2
            prof = [(0.0, 0.022 * k), (0.25, 0.04 * k), (0.55, 0.042 * k), (0.8, 0.028 * k), (1.0, 0.0)]
            left, right = [], []
            for t, hw in prof:
                c = base + d * (L * t) + fwd * (0.012 * math.sin(math.pi * t))
                left.append(bm.verts.new(c + w * hw))
                right.append(bm.verts.new(c - w * hw) if hw > 0 else left[-1])
                ctr = None
            mids = [bm.verts.new(base + d * (L * t) - fwd * 0.004) for t, hw in prof[:-1]]
            for i in range(len(prof) - 1):
                quads = [[left[i], left[i + 1], mids[i + 1] if i + 1 < len(mids) else left[-1], mids[i]],
                         [mids[i], mids[i + 1] if i + 1 < len(mids) else right[-1], right[i + 1], right[i]]]
                for q in quads:
                    vs = []
                    for v in q:
                        if v not in vs: vs.append(v)
                    if len(vs) < 3: continue
                    f = bm.faces.new(vs)
                    for l in f.loops: l[layer] = (*INNER_EAR, 1.0)
            # outer (back) skin, a hair behind: coat colour
            for i in range(len(prof) - 1):
                a0, a1 = left[i].co - fwd * 0.003, left[i + 1].co - fwd * 0.003
                b0, b1 = right[i].co - fwd * 0.003, right[i + 1].co - fwd * 0.003
                vs = [bm.verts.new(a0), bm.verts.new(b0), bm.verts.new(b1)] if i + 1 == len(prof) - 1 else \
                     [bm.verts.new(a0), bm.verts.new(b0), bm.verts.new(b1), bm.verts.new(a1)]
                f = bm.faces.new(vs)
                for l in f.loops: l[layer] = (*COAT, 1.0)
        objs.append(g.part("ear_" + s_, ear, "ear." + s_))

    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for s_, sx in (("L", 1), ("R", -1)):
        def eye(bm, layer, sx=sx):   # big dark deer eye, ray cast onto the head
            o = Vector((0.0, 0.82, 1.41))
            dd = Vector((sx * 1.0, 0.35, 0.3)).normalized()
            hit, nrm, _i, _d = tree.ray_cast(o, dd)
            if hit is None: hit, nrm = o + dd * 0.05, dd
            nrm = nrm.normalized()
            u = (Vector((0, 1, 0)) - nrm * nrm.y).normalized()
            v = nrm.cross(u).normalized()
            c = hit + nrm * 0.002
            vv = [bm.verts.new(c + u * math.cos(a) * 0.017 + v * math.sin(a) * 0.012) for a in (0.0, 1.26, 2.51, 3.77, 5.03)]
            f = bm.faces.new(vv if sx > 0 else vv[::-1])
            for l in f.loops: l[layer] = (*EYE, 1.0)
        objs.append(g.part("eye_" + s_, eye, "head"))

        if not STAG:
            continue

        def antler(bm, layer, sx=sx):
            # big TLD rack: beam sweeps out, back and up, then forward; brow tine + 4 tall points
            beam = [(sx * 0.035, 0.775, 1.475), (sx * 0.10, 0.74, 1.54), (sx * 0.19, 0.72, 1.62), (sx * 0.25, 0.75, 1.72),
                    (sx * 0.27, 0.82, 1.82), (sx * 0.25, 0.90, 1.90), (sx * 0.20, 0.97, 1.95)]
            tube(bm, layer, beam, 0.022, 0.008, 6, ANTLER, ANTLER_TIP)
            for i, L, lean in ((1, 0.10, 0.06), (2, 0.16, 0.05), (3, 0.17, 0.05), (4, 0.14, 0.06), (5, 0.10, 0.06)):
                b0 = Vector(beam[i])
                mid = b0 + Vector((-sx * 0.008, lean * 0.3, L * 0.6))
                tine = [tuple(b0), tuple(mid), tuple(b0 + Vector((-sx * 0.02, lean, L)))]   # curve forward
                tube(bm, layer, tine, 0.013, 0.005, 5, ANTLER, ANTLER_TIP)
                if L >= 0.12:   # fork: a side point off the upper third, angled out-forward
                    fork = [tuple(mid), tuple(mid + Vector((sx * 0.03, 0.035, L * 0.22))), tuple(mid + Vector((sx * 0.05, 0.06, L * 0.4)))]
                    tube(bm, layer, fork, 0.009, 0.004, 5, ANTLER, ANTLER_TIP)
            tip = Vector(beam[-1])
            snag = [tuple(tip), tuple(tip + Vector((sx * 0.03, 0.04, 0.03))), tuple(tip + Vector((sx * 0.05, 0.07, 0.07)))]
            tube(bm, layer, snag, 0.007, 0.003, 5, ANTLER, ANTLER_TIP)
        objs.append(g.part("antler_" + s_, antler, "head"))
    return objs


# ---------------------------------------------------------------- wire the deer into the shared generator
g.P = P
g.SY = 1.0
g.BLOBS = BLOBS
g.BONES = BONES
g.MOTTLE = MOTTLE
g.DARK = BACK
g.BASE = COAT
g.body_colour = body_colour
g.body_mottle = body_mottle
g.shard_specs = shard_specs
g.build_collar = lambda bm, col, mot, tree: 0
g.build_parts = build_parts
g.add_tufts = lambda obj: None
g.CAM_K = 1.45
g.HEAD_TGT = Vector((0, 0.85, 1.38))

A.BODY_C = Vector((0.0, 0.0, 0.85))
A.DEATH_PIVOT = Vector((-0.17, 0.0, 0.0))
A.DEATH_DX = 1.0
import deer_anim
A.CLIPS = deer_anim.CLIPS

if __name__ == "__main__":
    rig, body = g.build_model()
    rig.name = "deer_rig"
    body.name = "deer_mesh"
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    print("DEER3", VARIANT, "tris", tris, "bones", len(rig.data.bones), "groups", len(body.vertex_groups))
    zs = [v.co.z for v in body.data.vertices]
    ys = [v.co.y for v in body.data.vertices]
    print("DEER3 dims z", round(min(zs), 3), round(max(zs), 3), "y", round(min(ys), 3), round(max(ys), 3))
    g.render_views(rig, body, "rest", views=("side", "front", "head", "back"))
    rep = A.author(rig)
    print("DEER3 clips", rep)
    print("DEER3 speeds", {k: round(v, 2) for k, v in deer_anim.CLIP_SPEED.items()})
    for nm in ("Col", "Mot"):
        ca = body.data.color_attributes.get(nm)
        if ca: body.data.color_attributes.remove(ca)
    if g.RENDER and "--nostrips" not in sys.argv:
        for name, (n, loop, fn) in A.CLIPS.items():
            rig.animation_data.action = bpy.data.actions[name]
            for i in range(6):
                f = round(i * n / 6) if loop else round(i * n / 5)
                g.render_views(rig, body, f"anim_{name}_{i}", frame=f, views=("side",))
        rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    glb = os.path.join(g.OUT, "deer_rig.glb" if STAG else "doe_rig.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_force_sampling=True,
                              export_frame_step=1, export_yup=True, export_apply=False)
    print("DEER3 glb", glb, os.path.getsize(glb))
