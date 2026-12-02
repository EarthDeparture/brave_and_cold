"""Author a reusable 6 x 5 m Southridge room lining in real metres.

Blender X/Y map to bunker-local X/Z; Blender Z maps to Godot Y after glTF
export. The structural boxes and their collision remain in Godot. This kit is
only the shallow interior finish, so posters 25 mm off the old wall stay clear.
"""
import bpy
import json
import math
import os
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
OUT = os.path.join(ROOT, "assets/architecture/bunker_wall_kit.glb")
SOURCE = os.path.abspath(os.path.join(ROOT, "../source_assets/bunker_wall_kit.blend"))
MANIFEST = os.path.join(ROOT, "assets/architecture/bunker_wall_kit.json")
CORRIDOR_OUT = os.path.join(ROOT, "assets/architecture/bunker_corridor_kit.glb")
CORRIDOR_SOURCE = os.path.abspath(os.path.join(ROOT, "../source_assets/bunker_corridor_kit.blend"))
CORRIDOR_MANIFEST = os.path.join(ROOT, "assets/architecture/bunker_corridor_kit.json")

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.context.scene.unit_settings.system = "METRIC"
bpy.context.scene.unit_settings.scale_length = 1.0


def material(name, color, metallic=0.0, roughness=0.9):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    mat.use_backface_culling = True
    return mat


concrete = material("ConcretePanel", (0.50, 0.49, 0.44))
ceiling = material("CeilingConcrete", (0.61, 0.60, 0.55))
joint = material("JointRecess", (0.19, 0.20, 0.19))
steel = material("DarkSteel", (0.27, 0.29, 0.28), 0.52, 0.71)
fastener = material("Fastener", (0.44, 0.45, 0.42), 0.53, 0.58)


def box(name, center, size, mat, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel:
        bevel_mod = obj.modifiers.new("Wear softened edge", "BEVEL")
        bevel_mod.width = bevel
        bevel_mod.segments = 1
        normal_mod = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        normal_mod.keep_sharp = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=bevel_mod.name)
        bpy.ops.object.modifier_apply(modifier=normal_mod.name)
    return obj


def panel_run(axis, fixed, low, high, count, inward, label):
    """Shallow field panels, real gaps, recessed dark backing and corner piers."""
    gap = 0.008
    band = (high - low) / count
    for i in range(count):
        a = low + i * band + gap * 0.5
        b = low + (i + 1) * band - gap * 0.5
        mid = (a + b) * 0.5
        if axis == "X":
            center = (mid, fixed + inward * 0.009, 1.455)
            dims = (b - a, 0.012, 2.69)
        else:
            center = (fixed + inward * 0.009, mid, 1.455)
            dims = (0.012, b - a, 2.69)
        box(f"Concrete {label} panel {i+1}", center, dims, concrete, 0.003)
        # Subtle form-tie marks; one dark disc per panel at each lift height.
        for height in (0.63, 2.19):
            tie(axis, fixed + inward * 0.016, mid, height, inward)
    for i in range(1, count):
        p = low + i * band
        if axis == "X":
            box(f"{label} recessed vertical joint {i}",
                (p, fixed + inward * 0.003, 1.455), (0.009, 0.003, 2.69), joint)
        else:
            box(f"{label} recessed vertical joint {i}",
                (fixed + inward * 0.003, p, 1.455), (0.003, 0.009, 2.69), joint)


def tie(axis, fixed, along, height, inward):
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.017, depth=0.002,
        location=(along, fixed, height) if axis == "X" else (fixed, along, height))
    obj = bpy.context.object
    obj.name = "Concrete form-tie recess"
    obj.rotation_euler[0 if axis == "X" else 1] = math.pi * 0.5
    obj.data.materials.append(joint)


def trim_run(name, a, b, inward):
    """Closed steel cove section; joins are hidden beneath piers or door frame."""
    profile = [(0.000, 0.000), (0.043, 0.000), (0.043, 0.013),
               (0.037, 0.027), (0.023, 0.073), (0.011, 0.109),
               (0.000, 0.109)]
    vertices = []
    for point in (a, b):
        for depth, height in profile:
            vertices.append((point[0] + inward[0] * depth,
                             point[1] + inward[1] * depth, height))
    n = len(profile)
    faces = [(i, i+1, n+i+1, n+i) for i in range(n-1)]
    faces.extend([tuple(range(n-1, -1, -1)), tuple(range(n, n*2))])
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(steel)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    # Recalculate the closed section's winding, then keep only front faces.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    length = math.dist(a, b)
    positions = max(2, math.ceil(length / 1.7) + 1)
    for i in range(positions):
        u = 0.16 + (length - 0.32) * i / (positions - 1)
        t = u / length
        x = a[0] + (b[0] - a[0]) * t + inward[0] * 0.014
        y = a[1] + (b[1] - a[1]) * t + inward[1] * 0.014
        screw(name, (x, y, 0.093), inward)


def screw(label, center, inward):
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.0075, depth=0.002,
        location=center)
    obj = bpy.context.object
    obj.name = f"{label} countersunk fixing"
    obj.rotation_euler[0 if abs(inward[1]) > 0.5 else 1] = math.pi * 0.5
    obj.data.materials.append(fastener)


# The old structural wall faces are x = ±2.88, y = ±2.38. Panel front faces
# project 15 mm inward; the two preserved posters are 25 mm off that old face.
panel_run("X", -2.38, -2.80, 2.80, 3, +1, "rear")
panel_run("Y", -2.88, -2.30, 2.30, 3, +1, "west")
panel_run("Y", 2.88, -2.30, 2.30, 3, -1, "east")
panel_run("X", 2.38, -2.80, -0.90, 1, -1, "entry left")
panel_run("X", 2.38, 0.90, 2.80, 1, -1, "entry right")
box("Door head concrete panel", (0, 2.371, 2.600), (1.80, 0.012, 0.400), concrete, 0.003)

# Corner pilasters cover panel ends and make a clean, repeatable base junction.
for x in (-2.825, 2.825):
    for y in (-2.325, 2.325):
        box("Cast concrete corner pilaster", (x, y, 1.402),
            (0.106, 0.106, 2.804), concrete, 0.005)

# Six ceiling slabs give the mockup its restrained, modular ceiling seams.
# The existing structural ceiling underside is 2.81 m above the floor.
for ix in range(3):
    for iy in range(2):
        x = -1.86 + ix * 1.86
        y = -1.15 + iy * 2.30
        box("Inset concrete ceiling slab", (x, y, 2.800),
            (1.845, 2.283, 0.014), ceiling, 0.003)

trim_run("Rear metal cove", (-2.77, -2.38), (2.77, -2.38), (0, 1))
trim_run("West metal cove", (-2.88, 2.27), (-2.88, -2.27), (1, 0))
trim_run("East metal cove", (2.88, -2.27), (2.88, 2.27), (-1, 0))
trim_run("Entry left metal cove", (-0.91, 2.38), (-2.77, 2.38), (0, -1))
trim_run("Entry right metal cove", (2.77, 2.38), (0.91, 2.38), (0, -1))

# Pressed steel doorway surround sits over the old enamel jamb geometry.
for x in (-0.86, 0.86):
    box("Doorway steel jamb", (x, 2.326, 1.265),
        (0.125, 0.038, 2.53), steel, 0.007)
box("Doorway steel lintel", (0, 2.326, 2.480),
    (1.845, 0.038, 0.108), steel, 0.007)
box("Low steel threshold", (0, 2.38, 0.006),
    (1.71, 0.21, 0.012), steel, 0.004)

# Keep four material roles and four imported mesh nodes per room, regardless of
# the number of panels, ties and fasteners.
for mat in (concrete, ceiling, joint, steel, fastener):
    batch = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"
             and any(slot.material == mat for slot in obj.material_slots)]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in batch:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = batch[0]
    if len(batch) > 1:
        bpy.ops.object.join()
    bpy.context.object.name = mat.name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
os.makedirs(os.path.dirname(SOURCE), exist_ok=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=SOURCE)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True,
    export_yup=True, export_materials="EXPORT", export_cameras=False,
    export_lights=False)

triangles = sum(len(poly.vertices)-2 for obj in bpy.context.scene.objects
                if obj.type == "MESH" for poly in obj.data.polygons)
with open(MANIFEST, "w", encoding="utf-8") as file:
    json.dump({"name": "Southridge bunker room wall kit", "dimensions_m": [6, 5, 2.81],
               "triangles_per_room": triangles, "material_roles":
               [mat.name for mat in (concrete, ceiling, joint, steel, fastener)],
               "collision": "Existing Godot structural walls only"}, file, indent=2)
print("WALL_KIT_EXPORTED", OUT, "triangles", triangles,
      "bytes", os.path.getsize(OUT))


# A companion corridor uses the same measured panel, joint, cove and doorway
# grammar. Its 12.6 x 2 m plan has four 1.6 m room doors and one stair opening.
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for side_y, inward in ((-0.88, +1), (0.88, -1)):
    for index, (low, high, count) in enumerate(((-6.78, -2.90, 2),
                                                  (-1.10, 3.10, 2),
                                                  (4.90, 5.38, 1))):
        panel_run("X", side_y, low, high, count, inward,
                  f"corridor side {side_y} run {index}")
        if inward > 0:
            trim_run("Corridor south cove", (low, side_y), (high, side_y), (0, inward))
        else:
            trim_run("Corridor north cove", (high, side_y), (low, side_y), (0, inward))
    for door_x in (-2.0, 4.0):
        face = side_y + inward * 0.054
        for jamb_x in (door_x-0.86, door_x+0.86):
            box("Corridor steel door jamb", (jamb_x, face, 1.265),
                (0.125, 0.038, 2.53), steel, 0.007)
        box("Corridor steel door lintel", (door_x, face, 2.480),
            (1.845, 0.038, 0.108), steel, 0.007)

# East end stops shortly after the final room doors. The west end stays open.
panel_run("Y", 5.48, -0.78, 0.78, 1, -1, "east end")
trim_run("Corridor east end cove", (5.48, -0.78), (5.48, 0.78), (-1, 0))
for x, y in ((-6.81, 0.81), (5.41, 0.81), (5.41, -0.81)):
    box("Corridor concrete corner pilaster", (x, y, 1.402),
        (0.106, 0.106, 2.804), concrete, 0.005)
for i in range(6):
    box("Corridor inset ceiling slab", (-5.88 + i*1.96, 0, 2.800),
        (1.944, 1.735, 0.014), ceiling, 0.003)
box("Corridor end ceiling slab", (5.13, 0, 2.800),
    (0.46, 1.735, 0.014), ceiling, 0.003)

for mat in (concrete, ceiling, joint, steel, fastener):
    batch = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"
             and any(slot.material == mat for slot in obj.material_slots)]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in batch:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = batch[0]
    if len(batch) > 1:
        bpy.ops.object.join()
    bpy.context.object.name = mat.name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

os.makedirs(os.path.dirname(CORRIDOR_SOURCE), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=CORRIDOR_SOURCE)
bpy.ops.export_scene.gltf(filepath=CORRIDOR_OUT, export_format="GLB", export_apply=True,
    export_yup=True, export_materials="EXPORT", export_cameras=False,
    export_lights=False)
corridor_triangles = sum(len(poly.vertices)-2 for obj in bpy.context.scene.objects
                         if obj.type == "MESH" for poly in obj.data.polygons)
with open(CORRIDOR_MANIFEST, "w", encoding="utf-8") as file:
    json.dump({"name": "Southridge bunker corridor wall kit", "dimensions_m": [12.6, 2, 2.81],
               "triangles_per_level": corridor_triangles,
               "material_roles": [mat.name for mat in
                   (concrete, ceiling, joint, steel, fastener)],
               "collision": "Existing Godot structural walls only"}, file, indent=2)
print("CORRIDOR_KIT_EXPORTED", CORRIDOR_OUT, "triangles",
      corridor_triangles, "bytes", os.path.getsize(CORRIDOR_OUT))
