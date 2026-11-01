"""
Far-crowd proxy for infected v3 (Population's MultiMesh ring, 85-240 m): the v3 body posed with arms hanging and
the head forward (idle frame), armature applied, decimated to ~700 tris, the baked diffuse sampled into vertex
colours (the proxy shader reads COLOR). Exported as one static mesh, glTF -> Godot -Z forward like the full model.

Run: blender.exe --background --factory-startup --python gen_infected_proxy.py -- <out_dir> [variant=N]
"""
import sys
import os
import math
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUTD = argv[0] if argv else "."
VAR = "variant=2"
for a in argv:
    if a.startswith("variant="):
        VAR = a
sys.argv = [sys.argv[0], "--", OUTD, "", VAR]
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import gen_infected_rig as M
import gen_wolf_rig as g
import infected_anim as IA

rig, body = M.build_model()
IA.author(rig)
rig.animation_data.action = bpy.data.actions["idle"]
bpy.context.scene.frame_set(0)
bpy.context.view_layer.update()
img = next(n.image for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
W, H = img.size
px = list(img.pixels)
# apply the posed armature
g.activate(body)
dg = bpy.context.evaluated_depsgraph_get()
me = bpy.data.meshes.new_from_object(body.evaluated_get(dg))
ob = bpy.data.objects.new("infected_proxy", me)
bpy.context.collection.objects.link(ob)
ob.matrix_world = body.matrix_world.copy()
# colours from the texture (per corner, by UV), linearised (image is sRGB)
def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
uv = me.uv_layers.active.data
# alpha = 1 on the parka (the "Quilt" mask, carried through the posed copy): the crowd shader re-tints only that,
# per instance, so the far ring is not one navy coat repeated 200 times
qm = me.color_attributes.get("Quilt")
qd = [c.color[0] for c in qm.data] if qm is not None else None
ca = me.color_attributes.new("ProxyCol", "FLOAT_COLOR", "CORNER")
for li, l in enumerate(me.loops):
    u, v = uv[li].uv
    x = min(W - 1, max(0, int(u * W)))
    y = min(H - 1, max(0, int(v * H)))
    i = (y * W + x) * 4
    q = 1.0 if (qd is not None and qd[li] > 0.5) else 0.0
    ca.data[li].color = (lin(px[i]), lin(px[i + 1]), lin(px[i + 2]), q)
for nm in [c.name for c in me.color_attributes if c.name != "ProxyCol"]:
    me.color_attributes.remove(me.color_attributes[nm])
me.color_attributes.active_color = me.color_attributes["ProxyCol"]
me.color_attributes.render_color_index = 0
print("INFPROXY parka corners", sum(1 for c in ca.data if c.color[3] > 0.5), "of", len(ca.data), "base", M.PARKA)
# decimate
g.activate(ob)
dc = ob.modifiers.new("dec", "DECIMATE")
dc.ratio = 700.0 / max(1, len(me.polygons))
bpy.ops.object.modifier_apply(modifier="dec")
ob.data.materials.clear()
mat = bpy.data.materials.new("proxy")
ob.data.materials.append(mat)
for o in list(bpy.data.objects):
    if o != ob:
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
glb = os.path.join(OUTD, "infected_v3_proxy.glb")
bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True,
                          export_animations=False, export_skins=False, export_vertex_color="ACTIVE",
                          export_all_vertex_colors=True)
print("INFPROXY tris", sum(len(p.vertices) - 2 for p in ob.data.polygons), glb, os.path.getsize(glb))
