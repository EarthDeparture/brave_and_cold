"""Export the approved Service 9 Blender review model for the Godot weapon slot."""
from pathlib import Path
import math
import sys
import bpy
from mathutils import Matrix, Vector

target = Path(sys.argv[sys.argv.index("--") + 1])
target.parent.mkdir(parents=True, exist_ok=True)
asset = bpy.data.collections["01  SERVICE 9"]
root = bpy.data.objects["Visual_Assembly"]
magazine = bpy.data.objects["Magazine"]
for obj in [o for o in asset.all_objects if o != None]:
    obj.hide_set(False)
    obj.hide_render = False

# Keep the display round separate so an empty magazine can show its follower.
loaded = bpy.data.objects.new("Magazine_Round", None)
asset.objects.link(loaded)
loaded.parent = magazine
for obj in list(magazine.children):
    if obj.name.startswith("Display cartridge"):
        world = obj.matrix_world.copy()
        obj.parent = loaded
        obj.matrix_world = world

# Retain animation pivots and sockets. Merge static details by pivot and material.
bpy.context.view_layer.update()
for parent in [o for o in asset.all_objects if o != None and o.type == "EMPTY"]:
    batches = {}
    for obj in list(parent.children):
        if obj.type != "MESH":
            continue
        material = obj.data.materials[0] if len(obj.data.materials) == 1 else None
        if material:
            batches.setdefault(material, []).append(obj)
    for material, objects in batches.items():
        for obj in objects:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            if obj.modifiers:
                bpy.ops.object.convert(target="MESH")
        if len(objects) > 1:
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objects:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = objects[0]
            bpy.ops.object.join()
        bpy.context.object.name = parent.name + "_" + material.name[4:].replace(" ", "_")

root.rotation_euler.z = math.pi / 2
root.location = (0, -.039, -.066)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="DESELECT")
for obj in [o for o in asset.all_objects if o != None]:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(target), export_format="GLB", use_selection=True,
                          export_apply=True, export_animations=False)
print("SERVICE9_EXPORT", target, target.stat().st_size)


