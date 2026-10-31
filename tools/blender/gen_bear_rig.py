"""
Run: blender.exe --background --factory-startup --python gen_bear_rig.py -- <out_dir> [render_dir] [--nostrips]
Bear v3 (R7, single model #3) on the wolf v3 pipeline. From Troy's TLD screenshots (2026-10-31): an American black
bear - charcoal-black coat with soft blue-grey mottling, tan / buff muzzle, small round ears set wide, small amber
eyes, massive barrel body with the back near level (slight shoulder hump), thick column legs, big paws with pale
tan claws, plantigrade hind feet, mouth usually a little open (orange-red gums, pale teeth), coarse fur plates behind
the forelegs and along the flanks; dead = on its side, legs out, jaw open.
Facing +Y, ground z = 0, shoulder ~1.0 m, nose to rump ~1.95 m.
"""
import sys
import os
import math
import random
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_wolf_rig as g
import wolf_anim as A

P = {
    "rump": (0, -0.78, 0.92), "hips": (0, -0.58, 0.96), "waist": (0, -0.22, 0.98), "chest": (0, 0.18, 0.96),
    "withers": (0, 0.40, 1.00), "neckb": (0, 0.52, 0.96), "neck": (0, 0.64, 0.90), "skull": (0, 0.78, 0.86),
    "head": (0, 0.85, 0.84), "stop": (0, 0.90, 0.82), "muzzle": (0, 0.97, 0.79), "nose": (0, 1.03, 0.775),
    "t1": (0, -0.86, 0.86), "t2": (0, -0.89, 0.82), "t3": (0, -0.90, 0.80), "t4": (0, -0.91, 0.78),
}
for s, sx in (("L", 1), ("R", -1)):
    P["sh" + s] = (sx * 0.20, 0.36, 0.76)
    P["elb" + s] = (sx * 0.20, 0.28, 0.48)
    P["wr" + s] = (sx * 0.19, 0.34, 0.17)
    P["fp" + s] = (sx * 0.19, 0.37, 0.07)
    P["ft" + s] = (sx * 0.19, 0.48, 0.02)
    P["hip" + s] = (sx * 0.21, -0.58, 0.82)
    P["stf" + s] = (sx * 0.21, -0.42, 0.50)
    P["hock" + s] = (sx * 0.20, -0.64, 0.20)
    P["hp" + s] = (sx * 0.20, -0.62, 0.06)
    P["ht" + s] = (sx * 0.20, -0.44, 0.02)

EARS = {s: Vector((sx * 0.115, 0.77, 0.955)) for s, sx in (("L", 1), ("R", -1))}   # set wide, low on the dome

BONES = [
    ("root", (0, -0.1, 0.0), (0, 0.1, 0.0), None),
    ("pelvis", "rump", "hips", "root"),
    ("spine1", "hips", "waist", "pelvis"),
    ("spine2", "waist", "chest", "spine1"),
    ("chest", "chest", "withers", "spine2"),
    ("neck1", "withers", "neck", "chest"),
    ("neck2", "neck", "skull", "neck1"),
    ("head", "skull", "nose", "neck2"),
    ("jaw", (0, 0.84, 0.745), (0, 1.0, 0.71), "head"),
    ("tail1", "rump", "t1", "pelvis"),
    ("tail2", "t1", "t2", "tail1"),
    ("tail3", "t2", "t4", "tail2"),
]
for s, sx in (("L", 1), ("R", -1)):
    e = EARS[s]
    BONES += [
        ("ear." + s, tuple(e), tuple(e + Vector((sx * 0.02, -0.01, 0.07))), "head"),
        ("upperarm." + s, "sh" + s, "elb" + s, "chest"),
        ("forearm." + s, "elb" + s, "wr" + s, "upperarm." + s),
        ("wrist." + s, "wr" + s, "fp" + s, "forearm." + s),
        ("fpaw." + s, "fp" + s, "ft" + s, "wrist." + s),
        ("thigh." + s, "hip" + s, "stf" + s, "pelvis"),
        ("shin." + s, "stf" + s, "hock" + s, "thigh." + s),
        ("hock." + s, "hock" + s, "hp" + s, "shin." + s),
        ("hpaw." + s, "hp" + s, "ht" + s, "hock." + s),
    ]

COAT = (0.030, 0.029, 0.031)
DARK = (0.016, 0.016, 0.017)
MOTTLE = (0.085, 0.088, 0.10)
MUZZLE = (0.22, 0.15, 0.085)      # tan / buff
NOSE = (0.012, 0.011, 0.011)
EYE = (0.17, 0.085, 0.022)  # amber (x1.9 in game): 0.30 read as an orange dot, 0.09 vanished into the coat
CLAW = (0.34, 0.28, 0.17)   # pale horn (TLD claws read clearly against the black paw)
GUM = (0.17, 0.05, 0.035)   # the game lifts the bear texture x1.9: keep the gums a dull red
TEETH = (0.70, 0.64, 0.50)
INNER_EAR = (0.05, 0.045, 0.045)

BLOBS = [
    # TLD refs: a deep low barrel (belly ~0.42 m) on thick straight columns, back near level, small hump
    ((0, 0.18, 0.72), (0.30, 0.34, 0.33), 0),         # chest barrel
    ((0, -0.20, 0.72), (0.31, 0.36, 0.32), 0),        # belly barrel
    ((0, -0.55, 0.74), (0.29, 0.25, 0.30), 0),        # haunches
    ((0, -0.74, 0.76), (0.21, 0.12, 0.22), 0),        # rump
    ((0, 0.34, 0.92), (0.22, 0.17, 0.15), 0),         # shoulder hump
    ((0, 0.42, 0.62), (0.19, 0.14, 0.20), 0),         # brisket
    ((0, 0.56, 0.84), (0.19, 0.15, 0.19), -20),       # neck (thick, low)
    ((0, 0.69, 0.84), (0.16, 0.12, 0.16), -10),
    ((0, 0.80, 0.87), (0.165, 0.12, 0.15), 0),        # skull (broad, domed)
    ((0, 0.90, 0.81), (0.085, 0.075, 0.08), -12),     # muzzle (short, deep)
    ((0, 0.975, 0.785), (0.06, 0.055, 0.055), -12),
    ((0, 1.025, 0.775), (0.045, 0.025, 0.04), 0),     # nose pad
    ((0, -0.84, 0.80), (0.05, 0.05, 0.05), 0),        # stub tail
]
for sx in (1, -1):
    BLOBS += [
        ((sx * 0.10, 0.82, 0.82), (0.09, 0.085, 0.085), 0),               # cheeks (wide jowls)
        ((sx * 0.20, 0.32, 0.62), (0.13, 0.16, 0.22), -8),                # shoulder / upper arm
        ((sx * 0.20, 0.30, 0.40), (0.115, 0.12, 0.16), 0),                # forearm column (one even thickness)
        ((sx * 0.195, 0.32, 0.22), (0.11, 0.115, 0.14), 4),
        ((sx * 0.19, 0.34, 0.10), (0.105, 0.115, 0.08), 0),               # wrist
        ((sx * 0.19, 0.40, 0.045), (0.10, 0.12, 0.045), 0),               # big fore paw
        ((sx * 0.21, -0.52, 0.66), (0.16, 0.22, 0.25), 12),               # thigh
        ((sx * 0.21, -0.48, 0.44), (0.13, 0.14, 0.16), -10),              # stifle / gaskin (column)
        ((sx * 0.205, -0.56, 0.26), (0.11, 0.12, 0.15), -15),
        ((sx * 0.20, -0.62, 0.12), (0.10, 0.11, 0.08), 0),                # heel
        ((sx * 0.20, -0.52, 0.045), (0.10, 0.14, 0.045), 0),              # long hind paw (plantigrade)
    ]
    for dx in (-0.06, -0.03, 0.0, 0.03, 0.06):
        BLOBS += [((sx * 0.19 + dx, 0.545 - abs(dx) * 0.45, 0.032), (0.026, 0.034, 0.03), 0),     # fore toes
                  ((sx * 0.20 + dx, -0.345 - abs(dx) * 0.45, 0.032), (0.026, 0.034, 0.03), 0)]    # hind toes


def body_colour(p, n):
    y, z = p.y, p.z
    up = n.z
    if y > 1.02:
        return NOSE
    if y > 0.885 and z < 0.875:                      # tan muzzle (top + sides) forward of the eyes, dark brow above
        return g.mix(COAT, MUZZLE, min(1.0, (y - 0.885) / 0.03) * min(1.0, (0.875 - z) / 0.02))
    if z < 0.12 and abs(p.x) > 0.1:                  # paws darkest
        return DARK
    return g.mix(DARK, COAT, (up + 0.6) / 0.8)


def body_mottle(p, n):
    k = max(0.0, min(1.0, (n.z + 0.2) / 0.8))
    if p.y > 0.885 and p.z < 0.875: return 0.0
    if p.z < 0.3: k *= 0.3
    return k * 0.8


def shard_specs():
    """Coarse plates: behind each foreleg (the big flap in the refs), along the flank / belly line, behind the thighs,
    a ragged crest over the shoulders."""
    sp = []
    for sx in (1, -1):
        for z, L in ((0.70, 0.10), (0.58, 0.10), (0.46, 0.09), (0.34, 0.07)):
            sp.append((Vector((sx * 0.20, 0.30, z)), Vector((0, -1, 0)), Vector((0, -0.6, -0.8)).normalized(), L, 0.10))
        for y in (0.10, -0.10, -0.30):
            sp.append((Vector((sx * 0.05, y, 0.70)), Vector((sx * 0.6, 0, -0.8)).normalized(), Vector((sx * 0.2, -0.4, -1)).normalized(), 0.07, 0.11))
        for z in (0.80, 0.66, 0.52):
            sp.append((Vector((sx * 0.20, -0.62, z)), Vector((0, -1, -0.1)).normalized(), Vector((0, -0.5, -0.85)).normalized(), 0.08, 0.10))
    for y in (0.52, 0.44, 0.36, 0.28, 0.20):
        for sx in (1, -1):
            sp.append((Vector((sx * 0.06, y, 0.85)), Vector((sx * 0.35, 0, 1)).normalized(), Vector((sx * 0.3, -1.0, 0.12)).normalized(), 0.085, 0.12))
    return sp


def build_parts(body):
    from mathutils.bvhtree import BVHTree
    objs = []

    def jaw(bm, layer):
        faces = g.loft(bm, layer, [((0, 0.84, 0.745), 0.075, 0.035), ((0, 0.93, 0.725), 0.058, 0.028), ((0, 1.0, 0.712), 0.036, 0.018)], 8, MUZZLE)
        bm.normal_update()
        for f in faces:
            if f.normal.z > 0.6:
                for l in f.loops: l[layer] = (*GUM, 1.0)
        for sx in (-1, 1):
            for k in range(5):
                b = Vector((sx * (0.045 - k * 0.006), 0.87 + k * 0.027, 0.748))
                f = bm.faces.new([bm.verts.new(b), bm.verts.new(b + Vector((0, 0.014, 0))), bm.verts.new(b + Vector((0, 0.007, 0.025 if k == 4 else 0.012)))])
                for l in f.loops: l[layer] = (*TEETH, 1.0)
    objs.append(g.part("jaw", jaw, "jaw"))

    def teeth_up(bm, layer):
        for sx in (-1, 1):
            for k in range(5):
                b = Vector((sx * (0.045 - k * 0.006), 0.87 + k * 0.027, 0.765))
                f = bm.faces.new([bm.verts.new(b), bm.verts.new(b + Vector((0, 0.014, 0))), bm.verts.new(b + Vector((0, 0.007, -(0.028 if k == 4 else 0.012))))])
                for l in f.loops: l[layer] = (*TEETH, 1.0)
        f = bm.faces.new([bm.verts.new(Vector((-0.05, 0.86, 0.762))), bm.verts.new(Vector((0.05, 0.86, 0.762))),
                          bm.verts.new(Vector((0.02, 1.0, 0.757))), bm.verts.new(Vector((-0.02, 1.0, 0.757)))])
        for l in f.loops: l[layer] = (*GUM, 1.0)
    objs.append(g.part("teeth", teeth_up, "head"))

    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for s_, sx in (("L", 1), ("R", -1)):
        e = EARS[s_]

        def ear(bm, layer, e=e, sx=sx):   # small, round, thick
            faces = g.loft(bm, layer, [(tuple(e - Vector((0, 0, 0.02))), 0.04, 0.02), (tuple(e + Vector((sx * 0.01, 0, 0.035))), 0.04, 0.018),
                                       (tuple(e + Vector((sx * 0.02, -0.005, 0.07))), 0.012, 0.008)], 8, COAT)
            for f in faces:
                f.normal_update()
                if f.normal.y > 0.5:
                    for l in f.loops: l[layer] = (*INNER_EAR, 1.0)
        objs.append(g.part("ear_" + s_, ear, "ear." + s_))

        def eye(bm, layer, sx=sx):
            o = Vector((0.0, 0.875, 0.87))   # just above / behind the tan, front of the skull (was at the ear line)
            dd = Vector((sx * 1.0, 0.35, 0.08)).normalized()
            hit, nrm, _i, _d = tree.ray_cast(o, dd)
            if hit is None: hit, nrm = o + dd * 0.1, dd
            nrm = nrm.normalized()
            u = (Vector((0, 1, 0)) - nrm * nrm.y).normalized()
            v = nrm.cross(u).normalized()
            c = hit + nrm * 0.002
            for rad, col, lift in ((0.012, EYE, 0.0), (0.0065, NOSE, 0.0012)):
                cc = c + nrm * lift
                vv = [bm.verts.new(cc + u * math.cos(a) * rad + v * math.sin(a) * rad * 0.85) for a in (0.0, 1.26, 2.51, 3.77, 5.03)]
                f = bm.faces.new(vv if sx > 0 else vv[::-1])
                for l in f.loops: l[layer] = (*col, 1.0)
        objs.append(g.part("eye_" + s_, eye, "head"))

        for bone, toe_y in (("fpaw.", 0.575), ("hpaw.", -0.325)):
            def claws(bm, layer, sx=sx, toe_y=toe_y):
                for dx in (-0.06, -0.03, 0.0, 0.03, 0.06):
                    b = Vector((sx * 0.19 + dx, toe_y - 0.035, 0.03 - abs(dx) * 0.12))
                    tip = b + Vector((0.0, 0.048, -0.026))   # short, hooked into the snow
                    q = [bm.verts.new(b + Vector((-0.008, 0, 0.008))), bm.verts.new(b + Vector((0.008, 0, 0.008))),
                         bm.verts.new(b + Vector((0.0, 0, -0.006)))]
                    tv = bm.verts.new(tip)
                    for i in range(3):
                        f = bm.faces.new([q[i], q[(i + 1) % 3], tv])
                        for l in f.loops: l[layer] = (*CLAW, 1.0)
            objs.append(g.part("claws_" + bone + s_, claws, bone + s_))
    return objs


g.P = P
g.SY = 1.0
g.BLOBS = BLOBS
g.BONES = BONES
g.MOTTLE = MOTTLE
g.DARK = DARK
g.BASE = COAT
g.body_colour = body_colour
g.body_mottle = body_mottle
g.shard_specs = shard_specs
g.build_collar = lambda bm, col, mot, tree: 0
g.build_parts = build_parts
g.add_tufts = lambda obj: None
g.CAM_K = 1.6
g.HEAD_TGT = Vector((0, 0.9, 0.85))
g.PAW_TGT = Vector((0.19, 0.45, 0.05))

A.BODY_C = Vector((0.0, 0.0, 0.8))
A.DEATH_PIVOT = Vector((-0.28, 0.0, 0.0))
A.DEATH_DX = 1.0
A.FORE_C = -0.03   # with the 0.60 gallop stride: fore touchdown reach stays within 2 cm of arm + scapula (was 4.8)
import bear_anim
A.CLIPS = bear_anim.CLIPS

if __name__ == "__main__":
    rig, body = g.build_model()
    rig.name = "bear_rig"
    body.name = "bear_mesh"
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    print("BEAR3 tris", tris, "bones", len(rig.data.bones), "groups", len(body.vertex_groups))
    zs = [v.co.z for v in body.data.vertices]
    ys = [v.co.y for v in body.data.vertices]
    print("BEAR3 dims z", round(min(zs), 3), round(max(zs), 3), "y", round(min(ys), 3), round(max(ys), 3))
    g.render_views(rig, body, "rest", views=("side", "front", "head", "back", "paw"))
    rep = A.author(rig)
    print("BEAR3 clips", rep)
    print("BEAR3 speeds", {k: round(v, 2) for k, v in bear_anim.CLIP_SPEED.items()})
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
    glb = os.path.join(g.OUT, "bear_rig.glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_animations=True,
                              export_animation_mode="ACTIONS", export_skins=True, export_force_sampling=True,
                              export_frame_step=1, export_yup=True, export_apply=False)
    print("BEAR3 glb", glb, os.path.getsize(glb))
