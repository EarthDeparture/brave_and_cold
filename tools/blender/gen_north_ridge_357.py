"""Build the original North Ridge .357 game prop and articulated glTF.

Blender background: -b --python-exit-code 1 -P tools/blender/gen_north_ridge_357.py
All measurements describe the visual asset in metres in Godot's coordinate frame.
"""
from pathlib import Path
from math import cos, sin, tau, pi
import json
import sys
import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "brave-and-cold"
ASSET = GAME / "assets/weapons/v3/revolver"
SOURCE = ROOT / "tools/blender/generated/north_ridge_357"
ICONS = GAME / "assets/ui/gear"
for directory in (ASSET, SOURCE, ICONS):
    directory.mkdir(parents=True, exist_ok=True)


def coordinate(p):
    return (p[0], -p[2], p[1])


def material(name, tone, roughness, metallic, texture=""):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*tone, 1)
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*tone, 1)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if texture:
        size = 384
        rng = np.random.default_rng(782 if texture == "metal" else 363)
        y, x = np.mgrid[0:size, 0:size] / size
        micro = rng.normal(0, 1, (size, size))
        if texture == "rubber":
            # Shallow moulded stipple. Stagger the rows so it does not read as a knit grid.
            row = np.floor(y * 100)
            dx = (x * 100 + row * .5) % 1 - .5
            dy = (y * 100) % 1 - .5
            pits = np.exp(-16 * (dx * dx + dy * dy))
            shade = 1.05 - .32 * pits + .045 * micro
        else:
            strata = np.sin(tau * (137 * y + .095 * np.sin(tau * .8 * x)))
            patina = .035 * np.sin(tau * (2.3 * y + .45 * x)) + .038 * np.cos(tau * (2.4 * x - 1.9 * y))
            scratches = np.maximum(0.0, np.cos(tau * (44.7 * y + .11 * x))) ** 29
            shade = .96 + .032 * strata + .019 * micro + patina + .042 * scratches
        pixels = np.ones((size, size, 4), dtype=np.float32)
        pixels[:, :, :3] = np.clip(shade[:, :, None] * np.array(tone), .007, 1.0)
        img = bpy.data.images.new(name + " color", width=size, height=size)
        img.pixels.foreach_set(pixels.reshape(-1))
        img.pack()
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = img
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if texture == "rubber":
            dx = (np.roll(pits, -1, axis=1) - np.roll(pits, 1, axis=1)) * .23
            dy = (np.roll(pits, -1, axis=0) - np.roll(pits, 1, axis=0)) * .23
            pixels[:, :, :3] = np.stack((dx, dy, np.sqrt(1 - dx * dx - dy * dy)), axis=2) * .5 + .5
            img = bpy.data.images.new(name + " normal", width=size, height=size)
            img.colorspace_settings.name = "Non-Color"
            img.pixels.foreach_set(pixels.reshape(-1))
            img.pack()
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = img
            normals = nodes.new("ShaderNodeNormalMap")
            mat.node_tree.links.new(tex.outputs["Color"], normals.inputs["Color"])
            mat.node_tree.links.new(normals.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def empty(name, p, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = coordinate(p)
    return obj


def unwrap(mesh):
    uv = mesh.uv_layers.new()
    mesh.uv_layers.active = uv
    for face in mesh.polygons:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        u_index, v_index = ((1, 2), (0, 2), (1, 0))[axis]
        for loop in face.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            uv.data[loop].uv = (p[u_index] * 6 + .48, p[v_index] * 7 + .55)


def mesh_object(name, coords, faces, parent, mat, bevel=0.0, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([coordinate(p) for p in coords], [], faces)
    mesh.update()
    unwrap(mesh)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(mat)
    if smooth:
        for face in mesh.polygons:
            face.use_smooth = True
    if bevel:
        b = obj.modifiers.new("Edge radius", "BEVEL")
        b.width = bevel
        b.segments = 3 if bevel >= .003 else 2 if bevel >= .00075 else 1
        n = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        n.keep_sharp = True
    return obj


def cross_section(pts, x0, x1):
    count = len(pts)
    coords = [(x, y, z) for x in (x0, x1) for z, y in pts]
    faces = [tuple(reversed(range(count))), tuple(range(count, 2 * count))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, j, j + count, i + count))
    # The (z,y) outline can be authored in either direction.
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
    return coords, [tuple(reversed(f)) for f in faces] if area > 0 else faces


def profile(name, pts, x0, x1, mat, bevel, parent):
    coords, faces = cross_section(pts, x0, x1)
    return mesh_object(name, coords, faces, parent, mat, bevel)


def softened(points, amount=.24, steps=4):
    """Round each corner with a quadratic fillet while retaining straight runs."""
    outline = []
    for i, center in enumerate(points):
        a = Vector(center).lerp(Vector(points[i - 1]), amount)
        c = Vector(center).lerp(Vector(points[(i + 1) % len(points)]), amount)
        b = Vector(center)
        for j in range(steps + 1):
            u = j / steps
            outline.append(tuple(a.lerp(b, u).lerp(b.lerp(c, u), u)))
    return outline


def ring_loft(name, rings, parent, mat):
    count = len(rings[0])
    coords = [p for ring in rings for p in ring]
    faces = [tuple(reversed(range(count))), tuple(range(len(coords) - count, len(coords)))]
    for offset in range(0, len(coords) - count, count):
        for i in range(count):
            j = (i + 1) % count
            faces.append((offset + i, offset + j, offset + count + j, offset + count + i))
    obj = mesh_object(name, coords, faces, parent, mat, smooth=True)
    recalc(obj)
    return obj


def guard_loop(points, parent, mat):
    rings = []
    centers = softened(points, .40, 5)
    for i, (z, y) in enumerate(centers):
        a = Vector(centers[i - 1])
        b = Vector(centers[(i + 1) % len(centers)])
        tangent = (b - a).normalized()
        rings.append([(cos(tau * j / 12) * .0066,
                       y + tangent.x * sin(tau * j / 12) * .00215,
                       z - tangent.y * sin(tau * j / 12) * .00215) for j in range(12)])
    coords = [p for ring in rings for p in ring]
    faces = []
    for i in range(len(rings)):
        a, b = i * 12, (i + 1) % len(rings) * 12
        for j in range(12):
            k = (j + 1) % 12
            faces.append((a + j, b + j, b + k, a + k))
    obj = mesh_object("Continuous forged trigger guard", coords, faces, parent, mat, smooth=True)
    recalc(obj)


def stamp(name, text, p, size, parent, mat):
    text_mesh = bpy.data.curves.new(name, "FONT")
    text_mesh.body = text
    text_mesh.size = size
    text_mesh.space_character = 1.16
    text_mesh.resolution_u = 2
    obj = bpy.data.objects.new(name, text_mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = parent
    obj.location = coordinate(p)
    obj.rotation_euler = (pi / 2, 0, -pi / 2)
    obj.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")


def box(name, center, size, parent, mat, bevel=.001):
    x, y, z = center
    sx, sy, sz = [v / 2 for v in size]
    pts = [(z - sz, y - sy), (z - sz, y + sy), (z + sz, y + sy), (z + sz, y - sy)]
    return profile(name, pts, x - sx, x + sx, mat, bevel, parent)


def turned(name, sections, x, y, parent, mat, sides=48, closed=True):
    coords = [(x + r * cos(tau * i / sides), y + r * sin(tau * i / sides), z)
              for z, r in sections for i in range(sides)]
    faces = []
    for k in range(len(sections) if closed else len(sections) - 1):
        a = k * sides
        b = (k + 1) % len(sections) * sides
        faces.extend((a + i, a + (i + 1) % sides, b + (i + 1) % sides, b + i) for i in range(sides))
    obj = mesh_object(name, coords, faces, parent, mat, smooth=True)
    recalc(obj)
    return obj


def recalc(obj):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(obj.data)
    bm.free()


def cutter(name, x, y, z, radius, depth, parent):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius, depth=depth, location=coordinate((x, y, z)),
                                      rotation=(pi / 2, 0, 0))
    ob = bpy.context.object
    ob.name = name
    ob.parent = parent
    return ob


def cut(target, negative):
    mod = target.modifiers.new("Recess", "BOOLEAN")
    mod.object = negative
    mod.operation = "DIFFERENCE"
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(negative, do_unlink=True)


def cartridge(name, p, parent, live=True):
    round_root = empty(name, p, parent)
    turned("Brass body", [(.001, .0001), (.001, .0057), (-.0015, .0061),
        (-.003, .0051), (-.027, .0051), (-.029, .0048), (-.029, .0001)], 0, 0, round_root, BRASS, 20)
    turned("Primer" if live else "Spent primer",
        [(.0013, .0001), (.0013, .0013 if live else .0008), (.0011, .0023),
         (-.0002, .0022), (-.0002, .0001)], 0, 0, round_root, SILVER, 16)
    if live:
        turned("Jacketed projectile", [(-.027, .0001), (-.027, .0048), (-.032, .0048),
            (-.0375, .0035), (-.039, .0012), (-.039, .0001)], 0, 0, round_root, COPPER, 20)
    return round_root


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
STEEL = material("Satin stainless frame", (.41, .44, .48), .33, .79, "metal")
EDGE = material("Polished stainless flats", (.58, .61, .65), .26, .87, "metal")
DARK = material("Recessed metal", (.024, .030, .034), .47, .72)
RUBBER = material("Textured black rubber", (.026, .028, .030), .82, 0.0, "rubber")
STAMP = material("Stamped lettering", (.077, .085, .096), .46, .59)
BRASS = material("Tarnished brass", (.55, .34, .10), .36, .76)
COPPER = material("Bullet jacket", (.47, .19, .086), .38, .72)
SILVER = material("Primer and screws", (.31, .33, .34), .38, .73)
RED = material("Burnt orange ramp insert", (.46, .128, .062), .5, .0)
model = empty("North_Ridge_357", (0, 0, 0))

# One forged silhouette with a real through-window. The top strap, rear frame and
# lower cradle share a continuous edge so they read as one piece in an open pose.
frame_outline = [(-.105, .026), (-.104, .071), (-.099, .082), (-.033, .084),
    (-.017, .083), (-.009, .075), (-.007, .061), (.003, .051), (.013, .044),
    (.026, .038), (.030, .027), (.031, .017), (.026, .009), (.017, .006),
    (.009, .001), (.003, -.012), (-.008, -.013), (-.017, -.008),
    (-.030, .000), (-.050, .003), (-.068, .008), (-.084, .006), (-.099, .008)]
frame = profile("Forged frame", softened(frame_outline, .28, 3), -.0173, .0173, STEEL, 0, model)
opening = [(-.094, .027), (-.041, .027), (-.035, .035), (-.035, .069),
           (-.040, .0758), (-.095, .0758)]
cut(frame, profile("Cylinder window cut", softened(opening, .13, 3), -.045, .045, DARK, 0, model))
recalc(frame)
unwrap(frame.data)
for face in frame.data.polygons:
    face.use_smooth = True
bevel = frame.modifiers.new("Forged edge highlights", "BEVEL")
bevel.width, bevel.segments = .0017, 3
frame.modifiers.new("Frame normals", "WEIGHTED_NORMAL").keep_sharp = True

# Separate curved barrel and open-sided underlug. The cutout exposes the rod
# in profile and leaves the barrel's round crown visible from the front.
lug = profile("Rounded ejector shroud", softened([(-.100, .037), (-.206, .039),
    (-.209, .044), (-.208, .051), (-.199, .054), (-.105, .056), (-.097, .050)], .30),
    -.0097, .0097, STEEL, 0, model)
slot = []
for center, start in ((-.104, -pi / 2), (-.170, pi / 2)):
    for i in range(11):
        theta = start + pi * i / 10
        slot.append((center + .0043 * cos(theta), .046 + .0043 * sin(theta)))
cut(lug, profile("Rod clearance", slot, -.024, .024, DARK, 0, model))
recalc(lug)
unwrap(lug.data)
bevel = lug.modifiers.new("Small machined edge", "BEVEL")
bevel.width, bevel.segments = .0015, 3
lug.modifiers.new("Shroud normals", "WEIGHTED_NORMAL").keep_sharp = True
turned("Exposed ejector rod", [(-.172, .0001), (-.172, .0024), (-.167, .0032), (-.164, .0032),
    (-.163, .0026), (-.101, .0026), (-.099, .0001)], 0, .046, model, DARK, 28)
turned("Recessed barrel and crown", [(-.099, .0145), (-.113, .0141), (-.145, .0134),
    (-.203, .013), (-.2085, .0128), (-.210, .0114), (-.210, .0055),
    (-.207, .0048), (-.190, .0048), (-.189, .0002), (-.099, .0002)], 0, .064, model, EDGE, 64)
turned("Bore shadow", [(-.194, .0001), (-.194, .0048), (-.193, .0048), (-.193, .0001)], 0, .064, model, DARK, 28)
profile("Low barrel rib", softened([(-.101, .077), (-.204, .0755),
    (-.205, .0800), (-.113, .082), (-.103, .083)], .23, 3), -.0057, .0057, STEEL, .0011, model)
stamp("Barrel calibre mark", "NORTH RIDGE  .357 MAG.", (-.0144, .061, -.192), .0042, model, STAMP)

guard_loop([(-.081, .009), (-.064, .010), (-.037, .008), (-.020, .001), (-.015, -.011),
            (-.017, -.031), (-.024, -.045), (-.038, -.051), (-.057, -.051),
            (-.072, -.044), (-.080, -.032), (-.084, -.014)], model, STEEL)

# The heel is fuller than the neck. Slight finger relief below the guard and a
# single wraparound moulding give a hand-width cross-section from every angle.
grip_rings = []
for y, z, half_width, half_depth in [
        (-.101, .044, .0114, .016), (-.100, .043, .0168, .022),
        (-.096, .043, .0190, .024), (-.088, .042, .0197, .026),
        (-.076, .037, .0196, .026), (-.066, .034, .0191, .025),
        (-.060, .032, .0190, .0233), (-.055, .030, .0188, .0245),
        (-.048, .027, .0183, .0247), (-.039, .023, .0176, .0227),
        (-.030, .022, .0170, .020), (-.021, .019, .0155, .0172),
        (-.010, .021, .0145, .0129), (.002, .025, .0134, .0118),
        (.015, .028, .0116, .009), (.020, .027, .0070, .0065)]:
    grip_rings.append([(half_width * cos(tau * i / 32), y,
                        z + half_depth * sin(tau * i / 32)) for i in range(32)])
ring_loft("Moulded wraparound rubber grip", grip_rings, model, RUBBER)
for side in (-1, 1):
    x0, x1 = sorted((side * .0164, side * .0195))
    profile("Recoil shield shoulder", softened([(-.034, .031), (-.033, .049), (-.035, .067),
        (-.036, .074), (-.029, .0745), (-.023, .068), (-.022, .057),
        (-.024, .042), (-.029, .033)], .31, 3), x0, x1, STEEL, .0016, model)
    x0, x1 = sorted((side * .0168, side * .0180))
    head = [(-.011 + .0029 * cos(tau * i / 16), .020 + .0029 * sin(tau * i / 16)) for i in range(16)]
    profile("Circular frame pin", head, x0, x1, EDGE, .0004, model)
    box("Screw slot", (side * .01815, .020, -.011), (.0004, .0009, .0046), model, DARK, .00015)
box("Rear sight base", (0, .0835, -.023), (.021, .0065, .024), model, DARK, .0014)
for side in (-1, 1):
    box("Rear notch ear", (side * .0058, .091, -.019), (.0077, .009, .009), model, DARK, .001)
profile("Front sight ramp", [(-.173, .074), (-.189, .0924), (-.201, .0924),
    (-.201, .074)], -.0028, .0028, DARK, .001, model)
box("Sight insert", (0, .0926, -.1884), (.0043, .0026, .0034), model, RED, .0005)
profile("Thumb latch", softened([(-.030, .047), (-.026, .052), (-.018, .058), (-.009, .056),
    (-.006, .048), (-.012, .043), (-.023, .043)], .30, 4), -.0212, -.016, EDGE, .0009, model)
for i in range(5):
    box("Latch rib", (-.0214, .049, -.021 + i * .0025), (.0007, .006, .00075), model, STEEL, .00025)

hammer = empty("Hammer", (0, .051, .013), model)
profile("Checkered hammer", softened([(-.015, -.017), (-.015, .011), (-.010, .021), (.004, .027),
    (.018, .032), (.020, .028), (.017, .024), (.008, .017), (.008, .003), (.003, -.013)], .30, 4),
    -.0048, .0048, EDGE, .0015, hammer)
for i in range(5):
    box("Hammer serration", (0, .0285 + .00056 * i, .008 + i * .0020), (.0095, .00065, .0008), hammer, DARK, .00018)
trigger = empty("Trigger", (0, -.003, -.039), model)
profile("Curved trigger", softened([(.004, .007), (-.004, .008), (-.007, .003),
    (-.007, -.009), (-.010, -.020), (-.015, -.029), (-.022, -.035),
    (-.021, -.039), (-.013, -.036), (-.005, -.028), (.000, -.016), (.004, -.003)], .30, 4),
    -.0037, .0037, EDGE, .001, trigger)

yoke_pos = (-.013, .023, -.084)
axis_pos = (.013, .028, .022)
yoke = empty("Yoke", yoke_pos, model)
profile("Crane", [(-.017, 0), (-.015, .010), (-.011, .031), (.004, .037), (.010, .027),
    (.003, .014), (.003, .003)], -.004, .017, STEEL, .0022, yoke)
drum = empty("Cylinder", axis_pos, yoke)
shell = turned("Fluted six-chamber cylinder", [(-.028, .002), (-.028, .0202), (-.0275, .0214),
    (-.0261, .0224), (.0184, .0224), (.020, .0219), (.021, .0208),
    (.021, .0001), (-.028, .0001)], 0, 0, drum, EDGE, 64)
for i in range(6):
    angle = tau * i / 6
    x, y = -sin(angle) * .013, cos(angle) * .013
    cut(shell, cutter("Chamber", x, y, -.003, .0055, .060, drum))
    angle += pi / 6
    flute = turned("Rounded flute relief", [(-.024, .0001), (-.022, .0033), (-.0195, .0060),
        (-.016, .0070), (.002, .0070), (.005, .0055), (.007, .0028), (.008, .0001)],
        -sin(angle) * .0266, cos(angle) * .0266, drum, DARK, 18)
    cut(shell, flute)
    notch = box("Cylinder stop recess", (0, .0227, .012), (.007, .0052, .0058), drum, DARK, .0006)
    notch.rotation_euler.y = -angle
    cut(shell, notch)
recalc(shell)
unwrap(shell.data)
modifier = shell.modifiers.new("Machined edges", "BEVEL")
modifier.width = .00048
modifier.segments = 2
modifier = shell.modifiers.new("Cylinder normals", "WEIGHTED_NORMAL")
modifier.keep_sharp = True
extractor = empty("Extractor", (0, 0, 0), drum)
turned("Extractor hub", [(.022, .0001), (.022, .0065), (.0185, .0065),
    (-.029, .0021), (-.038, .0021), (-.038, .0001)], 0, 0, extractor, EDGE, 24)
for i in range(6):
    angle = tau * i / 6
    x, y = -sin(angle) * .013, cos(angle) * .013
    cartridge("Live_%d" % i, (x, y, .020), extractor)
    cartridge("Spent_%d" % i, (x, y, .020), extractor, False)
    empty("Chamber_%d" % i, (x, y, .021), drum)

loose = cartridge("Reload_Round", (0, 0, 0), model)
empty("Socket_Aim", (0, .0934, -.019), model)
empty("Socket_Muzzle", (0, .064, -.211), model)
empty("Socket_Trigger", (.006, -.025, -.041), model)
empty("Socket_Grip", (0, -.046, .023), model)
bpy.context.view_layer.update()
model_objects = [model, *model.children_recursive]
bpy.context.scene.unit_settings.system = "METRIC"
bpy.context.preferences.filepaths.save_version = 0
display_rounds = [mesh for ob in model_objects if ob.name.startswith(("Live_", "Spent_", "Reload_Round"))
                  for mesh in ob.children_recursive if mesh.type == "MESH"]
for mesh in display_rounds:
    mesh.hide_set(True)
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "north_ridge_357.blend"), compress=True)
for mesh in display_rounds:
    mesh.hide_set(False)

# Fuse details sharing a rigid pivot and material. Preserve the editable pieces in the Blend,
# and keep the cartridge poses independent so they can toggle and eject in Godot.
for parent in [o for o in model_objects if o.type == "EMPTY"]:
    batches = {}
    for obj in parent.children:
        if obj.type == "MESH":
            batches.setdefault(obj.data.materials[0], []).append(obj)
    for mat, members in batches.items():
        if len(members) <= 1:
            continue
        for obj in members:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            if obj.modifiers:
                bpy.ops.object.convert(target="MESH")
        bpy.ops.object.select_all(action="DESELECT")
        for obj in members:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = members[0]
        bpy.ops.object.join()
        members[0].name = parent.name + " " + mat.name
model_objects = [model, *model.children_recursive]
bpy.ops.object.select_all(action="DESELECT")
for node in model_objects:
    node.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(ASSET / "north_ridge_357.glb"), export_format="GLB", use_selection=True,
                         export_animations=False, export_apply=True)
triangles = 0
for ob in model_objects:
    if ob.type != "MESH":
        continue
    mesh = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    mesh.calc_loop_triangles()
    triangles += len(mesh.loop_triangles)
print("REVOLVER_TRIANGLES", triangles)
(SOURCE / "manifest.json").write_text(json.dumps({
    "asset": "North Ridge .357 Revolver", "license": "Original project-authored asset",
    "generator": "tools/blender/gen_north_ridge_357.py", "triangles": triangles,
    "visual_length_m": .278, "cylinder_chambers": 6,
    "finish": "brushed stainless and moulded rubber"
}, indent=2) + "\n", encoding="utf-8")

# Closed side view and separate ammunition icon. Review geometry remains editable in the Blend file.
for ob in model_objects:
    if ob.name.startswith(("Live_", "Spent_", "Reload_Round")):
        for mesh in ob.children_recursive:
            mesh.hide_render = True
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 16
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.view_settings.view_transform = "AgX"
scene.world.color = (.19, .19, .19)
scene.render.resolution_percentage = 100
scene.render.resolution_x = 480
scene.render.resolution_y = 400
bpy.ops.object.camera_add()
camera = bpy.context.object
scene.camera = camera
camera.data.type = "ORTHO"


def look(obj, p):
    obj.rotation_euler = (Vector(p) - obj.location).to_track_quat("-Z", "Y").to_euler()


def lamp(name, location, p, energy, size):
    bpy.ops.object.light_add(type="AREA", location=location)
    obj = bpy.context.object
    obj.name = name
    obj.data.energy = energy
    obj.data.shape = "DISK"
    obj.data.size = size
    look(obj, p)


lamp("Key", (-.31, .19, .47), (0, .06, 0), 21, .42)
lamp("Long fill", (.29, -.18, .23), (0, .05, 0), 13, .50)
lamp("Rim", (-.13, .35, -.15), (0, .08, 0), 19, .30)
camera.location = (-.57, .113, .132)
look(camera, (0, .071, -.006))
camera.data.ortho_scale = .340
scene.render.filepath = str(ICONS / "north_ridge_357.png")
bpy.ops.render.render(write_still=True)
if "--review" in sys.argv:
    scene.render.resolution_x = 1160
    scene.render.resolution_y = 760
    scene.cycles.samples = 32
    scene.render.filepath = str(ROOT / "shots/revolver_stainless_profile.png")
    bpy.ops.render.render(write_still=True)
    yoke.rotation_euler.y = -1.52
    for slot_name in ("Live_0", "Live_2"):
        for ob in bpy.data.objects[slot_name].children_recursive:
            ob.hide_render = False
    camera.location = (-.54, -.41, .231)
    look(camera, (0, .064, -.004))
    camera.data.ortho_scale = .401
    scene.render.filepath = str(ROOT / "shots/revolver_stainless_open.png")
    bpy.ops.render.render(write_still=True)
    yoke.rotation_euler.y = 0
if "--keep-ammo-icon" not in sys.argv:
    for ob in model_objects:
        if ob.type == "MESH":
            ob.hide_render = True
    for ob in loose.children_recursive:
        ob.hide_render = False
    scene.render.resolution_x = 480
    scene.render.resolution_y = 400
    camera.location = (.126, -.075, .086)
    look(camera, (0, .019, 0))
    camera.data.ortho_scale = .055
    scene.render.filepath = str(ICONS / "ammo_357.png")
    bpy.ops.render.render(write_still=True)
print("REVOLVER_EXPORT", ASSET / "north_ridge_357.glb")
