"""
Forest understory bank (F1): what a TLD forest floor is full of and ours had none of - snow-capped boulders,
fallen deadfall with snapped branch stubs, old broken stumps, buried brush with red-willow twigs poking out.
Real-metre units (the scatter adds +-30 % scale). Vertex colours (Godot: vertex colour albedo, roughness 1).

Run: blender.exe --background --factory-startup --python gen_understory.py -- <out_dir>
Outputs boulder_a..c.glb, deadfall_a/b.glb, stump_old.glb, brush_a/b.glb
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, noise, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "."
SNOW = (0.80, 0.84, 0.90)
SNOW_SHADE = (0.62, 0.68, 0.78)
ROCK = (0.20, 0.19, 0.175)        # (0.105 rendered near-black)
ROCK_DARK = (0.085, 0.085, 0.09)
LICHEN = (0.12, 0.13, 0.085)
BARK_DEAD = (0.20, 0.17, 0.14)   # weathered grey-brown (deadfall loses its bark colour)
WOOD_PALE = (0.30, 0.25, 0.18)      # snapped ends / bare wood
TWIG = (0.15, 0.050, 0.035)          # red-osier willow
TWIG_GREY = (0.09, 0.075, 0.065)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def snow_k(n, p, seed, edge=0.45, sharp=0.18):
    """Snow cover from an up-facing normal with a ragged edge (noise), 0..1."""
    jitter = noise.noise(Vector((p.x * 3.1 + seed, p.y * 3.1, p.z * 3.1))) * 0.22
    return max(0.0, min(1.0, (n.z - edge + jitter) / sharp))


def finish(bm, name, colfn):
    bm.normal_update()
    col = bm.loops.layers.color.new("Color")
    for f in bm.faces:
        for lp in f.loops:
            c = colfn(lp.vert.co, lp.vert.normal, f)   # P5b: smooth vertex normal (face normals painted every facet a different rock/snow tone)
            lp[col] = (c[0], c[1], c[2], 1.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.color_attributes.active_color = me.color_attributes[0]
    me.color_attributes.render_color_index = 0
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def export(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, ob.name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=False, export_vertex_color="ACTIVE")
    print("UNDERSTORY", ob.name, len(ob.data.polygons), "faces", os.path.getsize(path))


# ---------------------------------------------------------------- boulders
def boulder(name, seed, size, flat, bury):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)   # P5b: 320 faces read as a faceted gem
    off = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
    for v in bm.verts:
        d = v.co.normalized()
        # blocky glacial erratic: low-frequency lumps + a few flat facets (plane clamps)
        r = 1.0 + 0.22 * noise.noise(d * 1.3 + off) + 0.07 * noise.noise(d * 4.0 + off)
        v.co = d * r
    for k in range(5):   # facets: clamp against random planes so it reads as broken rock, not a potato
        pn = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1))).normalized()
        cut = rng.uniform(0.72, 0.9)
        for v in bm.verts:
            dd = v.co.dot(pn)
            if dd > cut:
                v.co -= pn * (dd - cut)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2] * flat))
        v.co.z -= bury * size[2] * flat
    zmax = max(v.co.z for v in bm.verts)

    def colfn(p, n, f):
        base = mix(ROCK, ROCK_DARK, 0.5 + 0.5 * noise.noise(p * 2.7 + off))
        if n.z < -0.2:
            base = mix(base, ROCK_DARK, 0.6)
        base = mix(base, LICHEN, max(0.0, noise.noise(p * 5.0 + off * 2.0)) * 0.6 * (1.0 - abs(n.z)))
        s = snow_k(n, p, seed, 0.42, 0.24) * (0.7 + 0.3 * min(1.0, (p.z / max(zmax, 0.01)) + 0.4))   # P5b: a real cap
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), s)
    return finish(bm, name, colfn)


# ---------------------------------------------------------------- deadfall
def tube(bm, a, b, r0, r1, sides, rng, wob=0.0, bend=0.0):
    ax = (b - a)
    L = ax.length
    ax.normalize()
    up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((1, 0, 0))
    u = ax.cross(up).normalized()
    w = ax.cross(u).normalized()
    rings = []
    segs = max(2, int(L / 0.35) + 1)
    for s in range(segs + 1):
        t = s / segs
        c = a + (b - a) * t + (u * math.sin(math.pi * t) + w * 0.5 * math.sin(2.0 * math.pi * t + 0.7)) * bend * L
        r = (r0 + (r1 - r0) * t) * (1.0 + 0.10 * math.sin(t * 17.0 + r0 * 50.0))
        ring = []
        for i in range(sides):
            ang = 2 * math.pi * i / sides
            rr = r * (1.0 + wob * (rng.random() - 0.5))
            ring.append(bm.verts.new(c + (u * math.cos(ang) + w * math.sin(ang)) * rr))
        rings.append(ring)
    for s in range(segs):
        for i in range(sides):
            bm.faces.new((rings[s][i], rings[s][(i + 1) % sides], rings[s + 1][(i + 1) % sides], rings[s + 1][i]))
    for ring, flip in ((rings[0], True), (rings[-1], False)):   # end caps (snapped wood shows)
        cap = bm.faces.new(ring[::-1] if flip else ring)
    return rings


def deadfall(name, seed, length, radius):
    rng = random.Random(seed)
    bm = bmesh.new()
    a = Vector((-length * 0.5, 0, radius * 0.75))
    b = Vector((length * 0.5, rng.uniform(-0.3, 0.3), radius * 0.6 + rng.uniform(0.0, 0.25)))   # one end propped up
    tube(bm, a, b, radius, radius * 0.62, 9, rng, wob=0.12, bend=rng.uniform(0.02, 0.04))
    # snapped branch stubs, mostly on the sides and top (the underside ones broke off when it fell)
    nstub = rng.randint(6, 10)
    for k in range(nstub):
        t = rng.uniform(0.12, 0.95)
        c = a.lerp(b, t)
        ang = rng.uniform(-0.3, math.pi + 0.3)
        d = Vector((rng.uniform(-0.3, 0.3), math.cos(ang), math.sin(ang))).normalized()
        L = rng.uniform(0.15, 0.7) * (1.4 if rng.random() < 0.25 else 1.0)
        r = radius * (1 - t * 0.4)
        tube(bm, c + d * r * 0.7, c + d * (r + L) + Vector((0, 0, -0.1 * L)), 0.035, 0.012, 5, rng)
    zmax = b.z + radius
    off = Vector((seed * 1.7, 3.1, 7.7))

    def colfn(p, nn, f):
        base = mix(BARK_DEAD, ROCK_DARK, 0.35 + 0.35 * noise.noise(p * 3.0 + off))
        if len(f.verts) > 6:   # end caps: pale snapped wood
            base = WOOD_PALE
        s = snow_k(nn, p, seed, 0.30, 0.2)
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, nn.z)), s)
    return finish(bm, name, colfn)


# ---------------------------------------------------------------- stump
def stump_old(name, seed):
    rng = random.Random(seed)
    bm = bmesh.new()
    sides = 11
    h = 0.55
    bot, top = [], []
    for i in range(sides):
        ang = 2 * math.pi * i / sides
        r0 = 0.30 * rng.uniform(0.95, 1.15)
        bot.append(bm.verts.new((math.cos(ang) * r0 * 1.25, math.sin(ang) * r0 * 1.25, -0.05)))   # root flare
        mid = bm.verts.new((math.cos(ang) * r0, math.sin(ang) * r0, h * 0.35))
        top.append((mid, bm.verts.new((math.cos(ang) * r0 * 0.93, math.sin(ang) * r0 * 0.93, h * rng.uniform(0.75, 1.35)))))   # jagged break
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((bot[i], bot[j], top[j][0], top[i][0]))
        bm.faces.new((top[i][0], top[j][0], top[j][1], top[i][1]))
    c = bm.verts.new((0, 0, h * 0.95))
    for i in range(sides):
        bm.faces.new((top[i][1], top[(i + 1) % sides][1], c))

    def colfn(p, n, f):
        base = mix(BARK_DEAD, ROCK_DARK, 0.4 + 0.3 * noise.noise(p * 7.0))
        if p.z > h * 0.6 and n.z > 0.3:
            base = WOOD_PALE
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), snow_k(n, p, seed, 0.55, 0.2))
    return finish(bm, name, colfn)


# ---------------------------------------------------------------- buried brush
def brush(name, seed, radius, twigs, red):
    rng = random.Random(seed)
    bm = bmesh.new()
    # the drift the brush holds: a low lumpy mound
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=7, radius=1.0)
    off = Vector((seed, 2.0, 5.0))
    for v in bm.verts:
        d = v.co.copy()
        z = max(d.z, -0.05)
        r = 1.0 + 0.18 * noise.noise(d * 1.8 + off)
        v.co = Vector((d.x * radius * r, d.y * radius * r * 0.8, z * radius * 0.38 * r))
    nmound = len(bm.faces)
    for k in range(twigs):
        ang = rng.uniform(0, 2 * math.pi)
        rr = radius * math.sqrt(rng.random()) * 0.8
        base = Vector((math.cos(ang) * rr, math.sin(ang) * rr * 0.8, 0.0))
        lean = Vector((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 1.0)).normalized()
        L = rng.uniform(0.5, 1.4)
        tip = base + lean * L
        tube(bm, base, tip, 0.016, 0.005, 3, rng)
        if rng.random() < 0.6:   # a side shoot
            m = base.lerp(tip, rng.uniform(0.4, 0.7))
            sd = (lean + Vector((rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), 0.2))).normalized()
            tube(bm, m, m + sd * L * 0.4, 0.008, 0.003, 3, rng)
    bm.faces.ensure_lookup_table()
    mound = set(f.index for f in list(bm.faces)[:nmound])

    def colfn(p, n, f):
        if f.index in mound:
            return mix(SNOW_SHADE, SNOW, 0.35 + 0.65 * max(0.0, n.z))
        tw = TWIG if red else TWIG_GREY
        return mix(tw, (0.05, 0.03, 0.025), 0.3 * (1.0 - min(1.0, p.z)))
    return finish(bm, name, colfn)


clear()
obs = [
    boulder("boulder_a", 3, (1.0, 0.8, 0.75), 1.0, 0.35),
    boulder("boulder_b", 8, (1.6, 1.1, 0.9), 0.85, 0.40),
    boulder("boulder_c", 13, (0.6, 0.5, 0.45), 1.0, 0.30),
    deadfall("deadfall_a", 21, 6.5, 0.20),
    deadfall("deadfall_b", 34, 4.2, 0.15),
    stump_old("stump_old", 5),
    brush("brush_a", 41, 0.9, 22, True),
    brush("brush_b", 52, 0.7, 16, False),
]
for ob in obs:
    export(ob)
# preview render: all in a row on a snow plane
bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
pl = bpy.context.active_object
mat = bpy.data.materials.new("snowp")
mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.84, 0.9, 1)
pl.data.materials.append(mat)
vm = bpy.data.materials.new("vc")
vm.use_nodes = True
nt = vm.node_tree
attr = nt.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
nt.links.new(attr.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
slots = {"boulder_a": (-6, 0), "boulder_b": (-1.5, 0.5), "boulder_c": (2.5, 0), "stump_old": (5.5, 0),
         "brush_a": (8.5, 0), "brush_b": (11.5, 0), "deadfall_a": (-1, 5), "deadfall_b": (7, 5.5)}
for ob in obs:
    ob.data.materials.append(vm)
    ob.location = (*slots[ob.name], 0)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
bpy.context.collection.objects.link(cam)
cam.location = (2.5, -15, 6.5)
cam.data.lens = 28
cam.rotation_euler = (math.radians(68), 0, 0)
bpy.context.scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3.0
sun.rotation_euler = (math.radians(50), 0, math.radians(30))
bpy.context.collection.objects.link(sun)
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.72, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
bpy.context.scene.world = w
scn = bpy.context.scene
scn.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
scn.render.resolution_x, scn.render.resolution_y = 1600, 700
scn.render.filepath = os.path.join(OUT, "understory_preview.png")
bpy.ops.render.render(write_still=True)
print("UNDERSTORY preview done")
