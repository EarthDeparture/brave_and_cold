"""
W25 rock outcrops: the big angular snow-capped rocks of a TLD clearing / hillside (ref04 Milton, tld_06: 2-5 m blocks
with flat broken faces, stepped ledges, dark navy sides, thick pillowed snow on every top and a drift banked round
the foot). The understory boulders are knee-high lumps near trees; these stand out in the open.

v2 (S3b): built from stacked, offset, tilted slabs (bevelled boxes with chamfered corners) instead of a clamped
sphere - v1 read as rounded blobs. Each outcrop carries its own snow drift skirt (white vertex colour, stays white
in understory.gdshader). Real-metre units; ground at z=0 (the outcrop pass sinks them 0.15 m).
The cap is painted per pixel in Godot (understory.gdshader normal_snow) - vertex caps saw-tooth on 1k-tri rocks.

Run: blender.exe --background --factory-startup --python gen_outcrops.py -- <out_dir> [render] [bakecap]
Outputs outcrop_a..c.glb and the forest boulder_a..c.glb (gen_understory no longer writes boulders)
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "."
RENDER = "render" in argv
PREVIEW_CAP = "bakecap" in argv   # bake the cap into the vertex colours (Blender preview only)
SNOW = (0.80, 0.84, 0.90)
SNOW_SHADE = (0.62, 0.68, 0.78)
ROCK = (0.20, 0.19, 0.18)
ROCK_DARK = (0.075, 0.075, 0.08)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def slab(bm, rng, off, centre, size, yaw, tilt, chamfers, cuts=3):
    """One bevelled box, corners chamfered by random planes, lightly displaced, then placed."""
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    bmesh.ops.subdivide_edges(tmp, edges=tmp.edges[:], cuts=cuts, use_grid_fill=True)
    for v in tmp.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    for k in range(chamfers):   # knock corners / edges off: flat broken faces at odd angles
        sx, sy = rng.choice((-1, 1)), rng.choice((-1, 1))
        sz = rng.choice((-1, 1, 1))
        pn = Vector((sx * rng.uniform(0.4, 1.0), sy * rng.uniform(0.4, 1.0), sz * rng.uniform(0.2, 0.9))).normalized()
        corner = Vector((sx * hx, sy * hy, sz * hz))
        cut = corner.dot(pn) * rng.uniform(0.42, 0.80)
        for v in tmp.verts:
            dd = v.co.dot(pn)
            if dd > cut:
                v.co -= pn * (dd - cut)
    for v in tmp.verts:   # weathering: low noise, a touch more on the sides than the faces' middles
        p = v.co + off
        v.co += Vector((noise.noise(p * 0.9), noise.noise(p * 0.9 + Vector((7, 0, 0))), noise.noise(p * 0.9 + Vector((0, 9, 0))) * 0.5)) * 0.09 * max(size)
    m = Matrix.Translation(centre) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y")
    tmp.transform(m)
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def outcrop(name, seed, plan, k=1.0, cuts=3):
    """plan: list of (centre, size, yaw_deg, (tiltx_deg, tilty_deg)) slabs. Lowest slab sits ~1/4 under ground."""
    rng = random.Random(seed)
    off = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
    bm = bmesh.new()
    for c, s, yaw, tilt in plan:
        slab(bm, rng, off, Vector(c), s, math.radians(yaw), (math.radians(tilt[0]), math.radians(tilt[1])), rng.randint(7, 11), cuts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.004)
    # thick pillow caps (TLD: 0.2-0.4 m of snow sat on every flat top, with a visible white edge): the up-facing
    # regions are extruded up, swollen a little past the rock edge and rounded at the rim
    bm.normal_update()
    tops = [f for f in bm.faces if f.normal.z > 0.72]
    cap_faces = set()
    if tops:
        res = bmesh.ops.extrude_face_region(bm, geom=tops)
        nv = [e for e in res["geom"] if isinstance(e, bmesh.types.BMVert)]
        nset = set(nv)
        rim = set(v for v in nv if any(e.other_vert(v) not in nset for e in v.link_edges))   # on the extruded wall
        cx = sum((v.co for v in nv), Vector()) / max(1, len(nv))
        for v in nv:
            t = (0.16 + 0.14 * (0.5 + 0.5 * noise.noise(v.co * 1.3 + off))) * k
            d = Vector((v.co.x - cx.x, v.co.y - cx.y, 0))
            # S3c: the rim rides out past the rock edge and lower than the crown - a drooping overhang lip
            # (TLD caps hang over the edge; v2's vertical white wall read as a box lid)
            v.co.z += t * (0.55 if v in rim else 1.0)
            if d.length > 0.01:
                v.co += d.normalized() * (0.16 if v in rim else 0.05) * k
        nvs = set(nv)
        for f in bm.faces:
            if any(v in nvs for v in f.verts):
                cap_faces.add(f)
    rock_faces = set(bm.faces) - cap_faces
    # the drift skirt: snow banked round the foot (TLD rocks never meet the snow with a hard line)
    pts = [v.co.copy() for v in bm.verts if -0.3 * k < v.co.z < 0.6 * k]
    segs = 28
    inner = []
    for i in range(segs):
        a = math.tau * i / segs
        d = Vector((math.cos(a), math.sin(a), 0))
        r = max([p.x * d.x + p.y * d.y for p in pts] + [0.3 * k])
        inner.append((a, r))
    # (out, z, shade): the last ring dives under the ground so on a downhill side the bank never floats
    rings = [(-0.10, 0.0, 0.0), (0.0, 0.42, 0.3), (0.45, 0.28, 0.7), (0.95, 0.02, 1.0), (1.35, -0.9, 1.0)]
    vrows = []
    for (dr, z, _) in rings:
        row = []
        for a, r in inner:
            j = noise.noise(Vector((math.cos(a) * 2.0, math.sin(a) * 2.0, seed * 0.1)))
            rr = r + dr * k * (1.0 + 0.35 * j)
            zz = (z * (1.0 + 0.5 * j) if z > 0 else z) * k
            row.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, zz)))
        vrows.append(row)
    drift_faces = set()
    for k in range(len(vrows) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            f = bm.faces.new((vrows[k][i], vrows[k + 1][i], vrows[k + 1][j], vrows[k][j]))
            drift_faces.add(f)
    bm.normal_update()
    for f in drift_faces:   # face up
        if f.normal.z < 0:
            f.normal_flip()
    bm.normal_update()
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and all(f in rock_faces for f in e.link_faces)
             and e.calc_face_angle(0) > math.radians(34)]
    bmesh.ops.split_edges(bm, edges=sharp)
    bm.normal_update()
    col = bm.loops.layers.color.new("Color")
    for f in bm.faces:
        drift = f in drift_faces
        for lp in f.loops:
            p = lp.vert.co
            n = lp.vert.normal
            if drift or f in cap_faces:
                c = mix(SNOW_SHADE, SNOW, 0.55 + 0.45 * max(0.0, n.z))
            else:
                strata = 0.5 + 0.5 * math.sin(p.z * 9.0 + noise.noise(p * 0.7 + off) * 3.0)
                base = mix(ROCK, ROCK_DARK, 0.35 + 0.45 * noise.noise(p * 0.8 + off) + 0.2 * strata)
                base = mix(base, ROCK_DARK, max(0.0, -n.z) * 0.7)
                s = max(0.0, min(1.0, (0.10 * k - p.z) / (0.25 * k))) * 0.8   # a little snow where rock meets drift
                if PREVIEW_CAP:
                    jit = noise.noise(Vector((p.x * 2.3 + seed, p.y * 2.3, p.z * 2.3))) * 0.2
                    s = max(s, max(0.0, min(1.0, (n.z - 0.45 + jit) / 0.12)))
                c = mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), s)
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
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    dims = ob.dimensions
    print("OUTCROP", ob.name, tris, "tris", "%.2f x %.2f x %.2f" % (dims.x, dims.y, dims.z), os.path.getsize(path))


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
obs = [
    # a block: a big base slab with a tilted cap slab stepped back (ledge on the front)
    outcrop("outcrop_a", 11, [((0, 0, 0.55), (3.0, 2.3, 2.0), 0, (4, -3)),
                              ((0.35, 0.25, 1.85), (2.2, 1.7, 0.9), 12, (-6, 5)),
                              ((-1.2, -0.6, 0.15), (1.3, 1.1, 0.8), 30, (10, 0))]),
    # a long low shelf: three slabs in a line, tilted like bedding
    outcrop("outcrop_b", 27, [((0, 0, 0.35), (4.4, 2.4, 1.4), 0, (0, 8)),
                              ((1.6, 0.3, 1.15), (2.0, 1.8, 0.8), -8, (3, 10)),
                              ((-1.9, -0.2, 0.9), (1.6, 1.6, 1.1), 15, (-4, 6))]),
    # a tall tor: stacked blocks, the top one offset
    outcrop("outcrop_c", 43, [((0, 0, 0.8), (2.0, 1.8, 2.4), 0, (3, 2)),
                              ((0.15, -0.1, 2.25), (1.6, 1.4, 1.1), 20, (-5, 4)),
                              ((0.9, 0.7, 0.2), (1.1, 1.0, 0.9), -25, (0, 12))]),
]
# S3b: the forest boulders (were gen_understory icospheres: 5k-tri smooth lumps) - same slab language, small
obs += [
    outcrop("boulder_a", 61, [((0, 0, 0.22), (1.5, 1.2, 0.9), 0, (6, -4)),
                              ((0.25, 0.1, 0.78), (0.9, 0.8, 0.4), 15, (-8, 4))], k=0.45, cuts=2),
    outcrop("boulder_b", 67, [((0, 0, 0.25), (2.4, 1.6, 1.1), 0, (0, 7)),
                              ((-0.7, 0.2, 0.75), (1.0, 1.0, 0.6), 20, (5, -6)),
                              ((0.9, -0.2, 0.55), (0.9, 0.8, 0.5), -15, (0, 10))], k=0.55, cuts=2),
    outcrop("boulder_c", 71, [((0, 0, 0.12), (0.9, 0.75, 0.55), 0, (8, 5))], k=0.3, cuts=2),
]
for ob in obs:
    export(ob)
if RENDER:
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    pl = bpy.context.active_object
    m = bpy.data.materials.new("snowp")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.84, 0.9, 1)
    pl.data.materials.append(m)
    vm = bpy.data.materials.new("vc")
    vm.use_nodes = True
    nt = vm.node_tree
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Color"
    nt.links.new(at.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    for i, ob in enumerate(obs):
        ob.data.materials.append(vm)
        ob.location = (-8 + i * 8, 0, -0.15) if i < 3 else (-6 + (i - 3) * 6, -7, -0.05)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    bpy.context.collection.objects.link(cam)
    cam.location = (0, -17, 4.5)
    cam.data.lens = 30
    cam.rotation_euler = (math.radians(80), 0, 0)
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
    scn.render.resolution_x, scn.render.resolution_y = 1600, 600
    scn.render.filepath = os.path.join(OUT, "outcrops_preview.png")
    bpy.ops.render.render(write_still=True)
    print("OUTCROP preview done")
