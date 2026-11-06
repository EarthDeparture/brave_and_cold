"""Render a quick review sheet of glb props. blender -b --factory-startup --python preview_glbs.py -- <dir> <out.png>"""
import sys, os, bpy, math
argv = sys.argv[sys.argv.index("--") + 1:]
D, OUTP = argv[0], argv[1]
for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
x = 0.0
for f in sorted(os.listdir(D)):
    if not f.endswith(".glb"): continue
    bpy.ops.import_scene.gltf(filepath=os.path.join(D, f))
    obs = bpy.context.selected_objects
    w = max(max(o.dimensions.x, o.dimensions.y) for o in obs)
    for o in obs: o.location.x += x + w / 2
    x += w + 1.5
mat = bpy.data.materials.new("vc"); mat.use_nodes = True
vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
mat.node_tree.links.new(vc.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
for o in bpy.data.objects:
    if o.type == "MESH":
        o.data.materials.clear(); o.data.materials.append(mat)
bpy.ops.mesh.primitive_plane_add(size=200, location=(x / 2, 0, 0))
g = bpy.context.object; gm = bpy.data.materials.new("g"); gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.84, 0.9, 1); g.data.materials.append(gm)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam)
cam.location = (x / 2, -x * 0.75 - 4, x * 0.28 + 2); cam.rotation_euler = (math.radians(72), 0, 0)
bpy.context.scene.camera = cam
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); bpy.context.collection.objects.link(sun)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30)); sun.data.energy = 3.0
w = bpy.data.worlds.new("w"); bpy.context.scene.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.72, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
sc = bpy.context.scene; sc.render.engine = "BLENDER_EEVEE"; sc.render.resolution_x = 1600; sc.render.resolution_y = 600
sc.render.filepath = OUTP; bpy.ops.render.render(write_still=True)
