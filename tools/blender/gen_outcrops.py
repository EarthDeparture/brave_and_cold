"""
W25 rock outcrops: the big angular snow-capped rocks of a TLD clearing / hillside (ref04 Milton, tld_06: 2-5 m blocks
with flat broken faces, dark navy sides and thick pillowed snow on every top). The understory boulders are knee-high
lumps near trees; these stand out in the open. Real-metre units, base at z=0 (the outcrop pass sinks them).
Vertex colours (Godot: understory.gdshader maps the grey rock onto the blue ramp; snow stays white).

Run: blender.exe --background --factory-startup --python gen_outcrops.py -- <out_dir> [render]
Outputs outcrop_a..c.glb
"""
import sys
import os
import math
import random
import bpy
import bmesh
from mathutils import Vector, noise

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


def outcrop(name, seed, size, cuts, steps):
    """Icosphere -> lumpy -> clamped by many near-vertical planes (cliff faces) and a few tilted ones (ledges),
    then stepped: vertices above a random ledge height pulled in (a broken shelf). Hard edges split for flat facets."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    off = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
    for v in bm.verts:
        d = v.co.normalized()
        v.co = d * (1.0 + 0.18 * noise.noise(d * 1.2 + off) + 0.05 * noise.noise(d * 3.5 + off))
    for k in range(cuts):
        steep = k < cuts * 0.7
        a = rng.uniform(0, math.tau)
        pz = rng.uniform(-0.15, 0.25) if steep else rng.uniform(0.55, 0.95)
        pn = Vector((math.cos(a), math.sin(a), pz)).normalized()
        cut = rng.uniform(0.62, 0.86)
        for v in bm.verts:
            dd = v.co.dot(pn)
            if dd > cut:
                v.co -= pn * (dd - cut)
    for s in range(steps):   # shelves: everything above h gets pushed back from one side
        h = rng.uniform(0.15, 0.6)
        a = rng.uniform(0, math.tau)
        dirv = Vector((math.cos(a), math.sin(a), 0))
        for v in bm.verts:
            if v.co.z > h and v.co.dot(dirv) > 0.1:
                v.co -= dirv * min(0.22, (v.co.z - h) * 0.9) * min(1.0, v.co.dot(dirv) * 2.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], (v.co.z + 0.35) * size[2]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.02)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.005)
    bm.normal_update()
    # the snow pillow: up-facing vertices lifted into a soft cap that rounds the broken top (TLD caps are thick)
    zmax = max(v.co.z for v in bm.verts)
    lift = {}
    for v in bm.verts:
        nz = v.normal.z
        jitter = noise.noise(Vector((v.co.x * 1.7 + seed, v.co.y * 1.7, v.co.z * 1.7))) * 0.18
        k = max(0.0, min(1.0, (nz - 0.38 + jitter) / 0.22))
        lift[v] = k
    for v, k in lift.items():
        v.co.z += k * 0.16 * size[2] * (0.6 + 0.4 * v.co.z / zmax)
    bm.normal_update()
    # hard facets where rock meets rock (not on the snow)
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(38)
             and lift[e.verts[0]] < 0.5 and lift[e.verts[1]] < 0.5]
    bmesh.ops.split_edges(bm, edges=sharp)
    bm.normal_update()
    col = bm.loops.layers.color.new("Color")
    for f in bm.faces:
        for lp in f.loops:
            p = lp.vert.co
            n = lp.vert.normal
            base = mix(ROCK, ROCK_DARK, 0.5 + 0.6 * noise.noise(p * 0.9 + off))
            base = mix(base, ROCK_DARK, max(0.0, -n.z) * 0.7)            # undersides darker
            base = mix(base, ROCK, max(0.0, noise.noise(p * 3.0 + off * 2.0)) * 0.5)   # weathered streaks
            # the cap is painted per pixel in Godot (understory.gdshader normal_snow); only the foot drift is baked
            s = max(0.0, min(1.0, (0.18 - p.z) / 0.18)) * 0.9
            if PREVIEW_CAP:
                jit = noise.noise(Vector((p.x * 2.3 + seed, p.y * 2.3, p.z * 2.3))) * 0.2
                s = max(s, max(0.0, min(1.0, (n.z - 0.40 + jit) / 0.16)))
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
    outcrop("outcrop_a", 11, (2.6, 1.9, 1.9), 16, 2),   # a block
    outcrop("outcrop_b", 27, (3.6, 2.2, 1.5), 18, 3),   # a long low shelf
    outcrop("outcrop_c", 43, (1.7, 1.5, 2.4), 14, 2),   # a tall tor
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
        ob.location = (-8 + i * 8, 0, -0.4)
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
