"""Original inventory-only models for items without suitable standalone game art.

Metre-like authoring units, Blender Z up, front facing -Y. Geometry and procedural
materials are deterministic. These models never replace gameplay/world meshes.
"""

import math
import random
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector


SEED = 27112026
MATERIALS = {}


def material(name, color, roughness=0.75, metallic=0.0, grain=0.0):
    key = (name, tuple(color), roughness, metallic, grain)
    if key in MATERIALS:
        return MATERIALS[key]
    mat = bpy.data.materials.new("Inventory_" + name)
    mat.use_nodes = True
    mat.use_fake_user = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    surface = nodes.get("Principled BSDF")
    surface.inputs["Base Color"].default_value = (*color, 1)
    surface.inputs["Roughness"].default_value = roughness
    surface.inputs["Metallic"].default_value = metallic
    if grain:
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 34
        noise.inputs["Detail"].default_value = 3
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (*(c * 0.65 for c in color), 1)
        ramp.color_ramp.elements[1].color = (*(min(c * 1.15 + 0.015, 1) for c in color), 1)
        links.new(noise.outputs["Fac"], ramp.inputs[0])
        links.new(ramp.outputs[0], surface.inputs["Base Color"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = grain
        bump.inputs["Distance"].default_value = 0.025
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs[0], surface.inputs["Normal"])
    MATERIALS[key] = mat
    return mat


def finish(obj, mat, bevel=0.0):
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new("Soft manufactured edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
        obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    return obj


def box(name, pos, size, mat, bevel=0.025):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, mat, min(bevel, min(size) * 0.3))


def sphere(name, pos, size, mat, irregular=0.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, radius=1, location=pos)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    for face in obj.data.polygons:
        face.use_smooth = True
    if irregular:
        texture = bpy.data.textures.new(name + " surface", type="CLOUDS")
        texture.noise_scale = 0.18
        modifier = obj.modifiers.new("Natural surface", "DISPLACE")
        modifier.texture = texture
        modifier.strength = irregular
    return finish(obj, mat)


def cylinder(name, start, end, radius, mat, tip_radius=None):
    start, end = Vector(start), Vector(end)
    delta = end - start
    bpy.ops.mesh.primitive_cone_add(vertices=40, radius1=radius,
                                  radius2=radius if tip_radius is None else tip_radius,
                                  depth=delta.length, location=(start + end) * 0.5)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_euler = delta.to_track_quat("Z", "Y").to_euler()
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return finish(obj, mat, min(radius * 0.12, 0.012))


def tube(name, points, radius, mat, closed=False):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 12
    curve.bevel_depth = radius
    curve.bevel_resolution = 4
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for control, position in zip(spline.points, points):
        control.co = (*position, 1)
    spline.order_u = min(3, len(points))
    spline.use_endpoint_u = not closed
    spline.use_cyclic_u = closed
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    curve.materials.append(mat)
    return obj


def outline(name, points, depth, mat):
    vertices = [(x, y, z) for y in (-depth / 2, depth / 2) for x, z in points]
    count = len(points)
    faces = [tuple(reversed(range(count))), tuple(range(count, 2 * count))]
    faces.extend((i, (i + 1) % count, (i + 1) % count + count, i + count) for i in range(count))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return finish(obj, mat, 0.035)


def text(label, pos, size, mat):
    bpy.ops.object.text_add(location=pos, rotation=(math.pi / 2, 0, 0))
    obj = bpy.context.object
    obj.name = "Printed " + label
    obj.data.body = label
    obj.data.align_x = "CENTER"
    obj.data.size = size
    obj.data.extrude = 0.0003
    obj.data.materials.append(mat)
    return obj


def palettes():
    return {
        "steel": material("brushed steel", (0.40, 0.44, 0.45), 0.4, 0.72, 0.1),
        "dark": material("charcoal", (0.045, 0.055, 0.052), 0.7, 0.1, 0.15),
        "cream": material("canvas cream", (0.73, 0.68, 0.54), grain=0.4),
        "wood": material("cut timber", (0.37, 0.20, 0.08), grain=0.5),
        "paper": material("seed paper", (0.68, 0.55, 0.35), grain=0.2),
        "green": material("field enamel", (0.14, 0.25, 0.20), 0.5, 0.15),
        "red": material("red enamel", (0.48, 0.07, 0.045), 0.48, 0.15),
        "brass": material("cartridge brass", (0.55, 0.34, 0.08), 0.32, 0.75),
        "copper": material("copper", (0.42, 0.16, 0.065), 0.4, 0.65),
    }


def meat(item, p):
    dried = item.endswith("dried") or item == "jerky"
    cooked = item.endswith("cooked")
    colors = {"venison": (0.39, 0.035, 0.03), "wolf": (0.27, 0.045, 0.055),
              "bear": (0.32, 0.025, 0.022), "rabbit": (0.58, 0.24, 0.20)}
    species = next((key for key in colors if key in item), "venison")
    color = (0.20, 0.075, 0.025) if dried else ((0.26, 0.105, 0.035) if cooked else colors[species])
    flesh = material(item, color, grain=0.45)
    if dried:
        for i in range(4):
            points = [(-0.50 + j * 0.2, (i - 1.5) * 0.15 + math.sin(j * 1.8 + i) * 0.035,
                       0.035 + 0.018 * math.sin(j + i)) for j in range(6)]
            strip = tube("Dried muscle strip", points, 0.055, flesh)
            strip.scale.z = 0.4
        return
    sphere("Cut meat portion", (0, 0, 0.1), (0.48, 0.34, 0.11), flesh, 0.06)
    fat = material("fat marbling", (0.68, 0.49, 0.36) if cooked else (0.84, 0.73, 0.60), grain=0.2)
    if species in ("venison", "bear"):
        tube("Fat edge", [(-0.40, -0.21, 0.14), (-0.15, -0.31, 0.15), (0.21, -0.29, 0.15), (0.41, -0.12, 0.14)],
             0.025 if species == "venison" else 0.05, fat)
    for i in range(3):
        tube("Grain in cut", [(-0.25 + i * 0.15, -0.15, 0.20), (-0.15 + i * 0.15, 0, 0.218),
                             (-0.20 + i * 0.15, 0.18, 0.18)], 0.007, p["dark"] if cooked else fat)
    if species == "rabbit":
        cylinder("Leg bone", (-0.30, 0.1, 0.13), (-0.58, 0.26, 0.13), 0.035, fat)


def fish(item, p):
    species = item.split("_")[0]
    cooked = item.endswith("cooked")
    dried = item.endswith("dried")
    color = {"trout": (0.23, 0.34, 0.27), "whitefish": (0.47, 0.53, 0.50), "pike": (0.20, 0.29, 0.10)}[species]
    if dried:
        fillet = material("dried " + species, (0.56, 0.32, 0.14), grain=0.35)
        for i in range(2):
            sphere("Dried fish fillet", (0, (i - 0.5) * 0.27, 0.04), (0.60, 0.14, 0.035), fillet, 0.025)
            for j in range(5):
                tube("Dried muscle fibres", [(-0.4 + j * 0.18, (i - 0.5) * 0.27 - 0.1, 0.072),
                                            (-0.32 + j * 0.18, (i - 0.5) * 0.27 + 0.10, 0.072)], 0.007, p["cream"])
        return
    skin = material(item, (0.32, 0.18, 0.055) if cooked else color, 0.6 if cooked else 0.42, grain=0.4)
    length = 0.85 if species == "pike" else 0.65
    sphere("Whole fish", (0, 0, 0.13), (length, 0.17, 0.20 if species != "pike" else 0.15), skin)
    sphere("Fish head", (-length * 0.82, 0, 0.12), (0.19, 0.14, 0.14), skin)
    eye = material("fish eye", (0.015, 0.02, 0.015), 0.15)
    sphere("Visible eye", (-length * 0.90, -0.12, 0.20), (0.025, 0.016, 0.025), eye)
    fin = material("fish fin", (0.37, 0.17, 0.07) if species == "trout" else color, grain=0.1)
    tail = outline("Forked tail", [(length * 0.80, 0.12), (length + 0.25, -0.08), (length + 0.18, 0.12),
                                    (length + 0.25, 0.32)], 0.035, fin)
    tail.location.y = 0.02
    outline("Dorsal fin", [(-0.05, 0.27), (0.10, 0.43), (0.32, 0.25)], 0.025, fin)
    tube("Gill line", [(-length * 0.55, -0.14, 0.04), (-length * 0.60, -0.18, 0.15),
                       (-length * 0.62, -0.12, 0.25)], 0.008, p["dark"])
    for i in range(12):
        x = -length * 0.3 + i * length * 0.075
        sphere("Skin marks", (x, -0.15, 0.15 + 0.025 * math.sin(i * 2)), (0.012, 0.008, 0.012), p["cream"] if species == "pike" else p["dark"])


def vegetable(item, p):
    leaf = material("vegetable leaves", (0.12, 0.29, 0.055), grain=0.3)
    if item == "kale":
        for i in range(6):
            angle = i * math.tau / 6
            points = [(0, 0, 0), (math.cos(angle) * 0.27, math.sin(angle) * 0.27, 0.23),
                      (math.cos(angle) * 0.48, math.sin(angle) * 0.48, 0.27)]
            tube("Kale rib", points, 0.018, p["cream"])
            sphere("Curled kale leaf", points[1], (0.24, 0.15, 0.08), leaf, 0.07)
        return
    colors = {"potato": (0.44, 0.30, 0.13), "carrot": (0.76, 0.24, 0.025), "beet": (0.25, 0.015, 0.04),
              "radish": (0.60, 0.035, 0.07), "shallot": (0.51, 0.23, 0.11)}
    skin = material(item + " skin", colors[item], grain=0.3)
    if item == "carrot":
        cylinder("Carrot root", (0, 0, 0), (0.08, 0, 0.90), 0.018, skin, 0.16)
        for i in range(5):
            tube("Carrot shoulder cuts", [(-0.05, -0.12, 0.35 + i * 0.09), (0.1, -0.13, 0.38 + i * 0.09)], 0.006, p["wood"])
        top = 0.88
    else:
        size = (0.31, 0.22, 0.22) if item == "potato" else (0.26, 0.22, 0.30)
        sphere(item + " root", (0, 0, size[2]), size, skin, 0.025)
        top = size[2] * 1.9
        if item == "potato":
            for i in range(8):
                sphere("Potato eye", (math.sin(i * 2.4) * 0.23, -0.17, 0.2 + math.cos(i * 3) * 0.1),
                       (0.016, 0.006, 0.010), p["wood"])
            return
        tube("Fine root", [(0, 0, 0.02), (0.04, 0, -0.1), (0.02, 0, -0.17)], 0.009, p["cream"])
        if item == "radish":
            sphere("White radish tip", (0, 0, 0.07), (0.11, 0.10, 0.13), p["cream"])
    for i in range(4):
        tube("Leaf stems", [(0, 0, top), ((i - 1.5) * 0.08, 0, top + 0.20),
                             ((i - 1.5) * 0.16, 0.03, top + 0.32)], 0.02, leaf)


def prepared_food(item, p):
    tea = item.startswith("tea_")
    color = {"tea_rose_hip": (0.32, 0.055, 0.015), "tea_birch": (0.30, 0.17, 0.045), "tea_reishi": (0.13, 0.055, 0.015),
             "borscht": (0.33, 0.025, 0.045), "veg_soup": (0.29, 0.32, 0.07), "fish_stew": (0.57, 0.48, 0.28)}.get(item, (0.30, 0.13, 0.035))
    radius = 0.33 if tea else 0.50
    height = 0.48 if tea else 0.32
    vessel = cylinder("Enamel vessel", (0, 0, 0), (0, 0, height), radius * 0.82, p["green"], radius)
    mesh = bmesh.new()
    mesh.from_mesh(vessel.data)
    bmesh.ops.delete(mesh, geom=[face for face in mesh.faces if face.normal.z > 0.9], context="FACES")
    mesh.to_mesh(vessel.data)
    mesh.free()
    liquid = material(item + " broth", color, 0.35)
    cylinder("Visible contents", (0, 0, height - 0.03), (0, 0, height - 0.02), radius * 0.91, liquid)
    tube("Rolled enamel rim", [(math.cos(i * math.tau / 48) * radius, math.sin(i * math.tau / 48) * radius, height)
                              for i in range(48)], 0.023, p["cream"], True)
    if tea:
        tube("Mug handle", [(radius * 0.88, 0, height * 0.85), (radius * 1.6, 0, height * 0.80),
                            (radius * 1.65, 0, height * 0.18), (radius * 0.85, 0, height * 0.16)], 0.04, p["green"])
    else:
        for i in range(11):
            angle = i * 2.4
            chunk = p["cream"] if item == "fish_stew" else (p["red"] if i % 3 == 0 else p["cream"])
            if item == "veg_soup" and i % 2: chunk = p["green"]
            box("Meal ingredients", (math.cos(angle) * radius * 0.55, math.sin(angle) * radius * 0.55, height - 0.003),
                (0.09, 0.07, 0.045), chunk, 0.02)


def clothing(item, p):
    military = item.startswith("military_")
    wolf = "wolf" in item
    color = (0.38, 0.39, 0.36) if wolf else (0.36, 0.21, 0.10)
    if item == "parka": color = (0.15, 0.24, 0.18)
    if item == "sweater": color = (0.27, 0.33, 0.36)
    if item == "toque": color = (0.38, 0.10, 0.07)
    if item == "bear_coat": color = (0.13, 0.075, 0.035)
    if military: color = (.16,.18,.12) if item != "military_boots" else (.10,.105,.085)
    cloth = material(item + " textile", color, grain=0.65)
    seam = material(item + " stitching", tuple(min(c * 1.45 + 0.06, 1) for c in color), grain=0.2)
    if item in ("parka", "sweater", "bear_coat", "military_parka"):
        outline("Garment", [(-0.36, 0), (-0.42, 0.79), (-0.71, 0.30), (-0.91, 0.43), (-0.55, 1.12),
                            (-0.25, 1.27), (0.25, 1.27), (0.55, 1.12), (0.91, 0.43), (0.71, 0.30),
                            (0.42, 0.79), (0.36, 0)], 0.18, cloth)
        tube("Hem", [(-0.34, -0.104, 0.05), (0, -0.11, 0.035), (0.34, -0.104, 0.05)], 0.014, seam)
        tube("Collar", [(-0.25, -0.07, 1.24), (-0.18, -0.14, 1.13), (0.18, -0.14, 1.13), (0.25, -0.07, 1.24)], 0.045, seam)
        if item != "sweater":
            tube("Zipper", [(0, -0.106, 0.04), (0, -0.106, 1.16)], 0.012, p["steel"])
            for x in (-0.23, 0.23):
                box("Stitched pocket", (x, -0.105, 0.40), (0.19, 0.035, 0.22), cloth, 0.02)
            if item == "military_parka":
                for x in (-.23,.23):
                    box("Field chest pocket", (x,-.115,.87), (.20,.04,.20),cloth,.015)
                    box("Storm pocket flap", (x,-.14,.98), (.22,.025,.055),seam,.008)
                    box("Lower pocket flap", (x,-.13,.51), (.21,.025,.05),seam,.008)
            if item == "parka":
                for z in (0.2, 0.58, 0.79, 0.98):
                    tube("Quilt stitch", [(-0.35, -0.103, z), (0, -0.11, z - 0.015), (0.35, -0.103, z)], 0.005, seam)
        return
    if item in ("hide_leggings", "military_trousers"):
        outline("Leggings", [(-0.43, 1.25), (0.43, 1.25), (0.36, 0), (0.08, 0), (0, 0.78), (-0.08, 0), (-0.36, 0)], 0.16, cloth)
        for x in (-0.25, 0.25):
            tube("Leg seam", [(x, -0.10, 0.05), (x * 1.1, -0.10, 1.13)], 0.009, seam)
        box("Waistband", (0, 0, 1.21), (0.88, 0.20, 0.10), seam)
        if item == "military_trousers":
            for x in (-.28,.28):
                box("Cargo pocket", (x,-.105,.84), (.22,.06,.25),cloth,.015)
                box("Cargo pocket flap", (x,-.14,.98), (.24,.025,.055),seam,.008)
                box("Reinforced knee", (x,-.10,.40), (.23,.025,.19),seam,.015)
        return
    if item in ("hide_boots", "military_boots"):
        for x in (-0.23, 0.23):
            box("Boot sole", (x, -0.15, 0.04), (0.34, 0.66, 0.08), p["dark"], 0.04)
            sphere("Leather toe", (x, -0.29, 0.16), (0.17, 0.27, 0.13), cloth)
            cylinder("Boot upper", (x, 0, 0.10), (x, 0, 0.65), 0.15, cloth)
            for i in range(5):
                tube("Crossed boot lace", [(x - 0.09, -0.155, 0.22 + i * 0.07), (x + 0.09, -0.16, 0.28 + i * 0.07)], 0.009, p["cream"])
        return
    if item in ("toque", "hide_cap", "wolf_hat"):
        sphere("Cap crown", (0, 0, 0.25), (0.36, 0.28, 0.29), cloth, 0.01)
        cylinder("Turned cap cuff", (0, 0, 0.03), (0, 0, 0.14), 0.36, seam)
        if item == "wolf_hat":
            for x in (-0.30, 0.30):
                box("Fur ear flap", (x, 0, -0.05), (0.11, 0.27, 0.30), cloth, 0.04)
        return
    for x in (-0.25, 0.25):
        box("Glove cuff", (x, 0, 0.04), (0.29, 0.16, 0.16), seam)
        sphere("Glove palm", (x, 0, 0.28), (0.16, 0.09, 0.22), cloth)
        sphere("Thumb", (x - 0.17, -0.005, 0.25), (0.065, 0.07, 0.13), cloth)
        if item == "work_gloves":
            for i in range(4):
                sphere("Glove finger", (x - 0.11 + i * 0.075, 0, 0.49), (0.041, 0.065, 0.16 - abs(i - 1.5) * 0.025), cloth)


def miscellaneous(item, p, rng):
    if item == "military_backpack":
        military_pack(p)
        return
    if item in ("fever_tablets", "outbreak_treatment"):
        box("Medical carton", (0,0,.19), (.70,.22,.36), p["paper"], .025)
        band = p["red"] if item == "outbreak_treatment" else p["green"]
        box("Medical identification band", (0,-.115,.23), (.67,.012,.08), band,.002)
        text("OUTBREAK" if item == "outbreak_treatment" else "FEVER", (0,-.13,.31), .082, p["dark"])
        if item == "outbreak_treatment":
            cylinder("Sealed injector", (-.32,-.22,.05), (.24,-.22,.05), .045,p["cream"])
            cylinder("Protective cap", (.24,-.22,.05), (.38,-.22,.05), .05,band)
        else:
            box("Tablet blister foil", (0,-.28,.018), (.65,.24,.025),p["steel"],.01)
            for x in (-.23,0,.23): sphere("Fever tablet", (x,-.28,.055), (.08,.05,.025),p["cream"])
        return
    if item == "rabbit":
        fur = material("Winter hare fur", (0.74, 0.76, 0.70), grain=0.45)
        inner = material("Hare inner ear", (0.46, 0.34, 0.30), grain=0.2)
        sphere("Hare body on its side", (0.08, 0, 0.16), (0.46, 0.21, 0.23), fur)
        sphere("Hind haunch", (0.30, -0.10, 0.15), (0.23, 0.17, 0.20), fur)
        sphere("Hare head", (-0.40, 0, 0.15), (0.19, 0.14, 0.15), fur)
        sphere("Muzzle", (-0.54, -0.02, 0.11), (0.085, 0.10, 0.07), fur)
        sphere("Nose", (-0.60, -0.05, 0.12), (0.025, 0.035, 0.023), inner)
        tube("Closed eye", [(-0.46, -0.137, 0.19), (-0.42, -0.146, 0.18), (-0.39, -0.14, 0.19)], 0.009, p["dark"])
        for x, y in [(-0.35, 0.06), (-0.26, 0.14)]:
            sphere("Laid back long ear", (x + 0.06, y, 0.30), (0.21, 0.045, 0.075), fur)
            sphere("Inner ear", (x + 0.06, y - 0.024, 0.33), (0.17, 0.018, 0.036), inner)
        for x, y in [(-0.22, -0.20), (-0.05, -0.26), (0.38, -0.27), (0.49, -0.18)]:
            sphere("Relaxed paw", (x, y, 0.055), (0.16, 0.07, 0.06), fur)
        sphere("Short tail", (0.55, 0, 0.14), (0.10, 0.09, 0.08), fur)
        return
    if item in ("clean_water", "empty_bottle", "lamp_oil", "antiseptic"):
        color = (0.20, 0.39, 0.43) if item == "clean_water" else (0.28, 0.32, 0.29)
        if item == "lamp_oil": color = (0.47, 0.28, 0.065)
        if item == "antiseptic": color = (0.21, 0.32, 0.49)
        body = material(item + " bottle", color, 0.45, 0.1)
        cylinder("Bottle body", (0, 0, 0.03), (0, 0, 0.72), 0.22, body)
        cylinder("Bottle shoulder", (0, 0, 0.72), (0, 0, 0.86), 0.22, body, 0.095)
        cylinder("Bottle neck", (0, 0, 0.84), (0, 0, 0.98), 0.095, body)
        cylinder("Threaded cap", (0, 0, 0.96), (0, 0, 1.06), 0.11, p["dark"])
        if item != "empty_bottle":
            box("Bottle paper label", (0, -0.217, 0.43), (0.30, 0.012, 0.26), p["cream"], 0.004)
            text({"clean_water": "WATER", "lamp_oil": "OIL", "antiseptic": "ANTISEPTIC"}[item], (0, -0.229, 0.43), 0.052, p["dark"])
        return
    if item.endswith("_seeds"):
        crop = item.removesuffix("_seeds")
        packet = box("Folded seed envelope", (0, 0, 0.45), (0.62, 0.06, 0.90), p["paper"], 0.012)
        box("Paper seam", (0, -0.04, 0.84), (0.58, 0.012, 0.055), p["cream"], 0.003)
        text(crop.upper(), (0, -0.047, 0.69), 0.09, p["green"])
        text("SEEDS", (0, -0.047, 0.16), 0.08, p["green"])
        before = set(bpy.data.objects)
        vegetable(crop, p)
        for obj in set(bpy.data.objects) - before:
            obj.location = Vector((0, -0.12, 0.27)) + obj.location * 0.32
            obj.scale *= 0.32
        return
    if item in ("cordage", "siphon_hose", "gut", "duct_tape"):
        color = {"cordage": (0.48, 0.35, 0.18), "siphon_hose": (0.38, 0.46, 0.39), "gut": (0.57, 0.32, 0.28), "duct_tape": (0.38, 0.40, 0.39)}[item]
        mat = material(item, color, grain=0.35 if item == "cordage" else 0.1)
        for k in range(4 if item != "duct_tape" else 1):
            radius = 0.30 + k * 0.05
            tube(item + " coil", [(math.cos(i * math.tau / 48) * radius, math.sin(i * math.tau / 48) * radius, k * 0.025)
                                  for i in range(48)], 0.08 if item == "duct_tape" else 0.025, mat, True)
        if item == "duct_tape":
            cylinder("Cardboard core", (0, 0, -0.04), (0, 0, 0.11), 0.20, p["paper"])
            cylinder("Dark open core", (0, 0, 0.11), (0, 0, 0.115), 0.16, p["dark"])
        return
    if item in ("thatch", "reed", "tinder", "kindling"):
        mat = material(item, (0.42, 0.46, 0.24) if item == "tinder" else (0.55, 0.40, 0.19), grain=0.25)
        for i in range(22 if item != "kindling" else 8):
            x, y = rng.uniform(-0.20, 0.20), rng.uniform(-0.12, 0.12)
            end = (x + rng.uniform(-0.19, 0.19), y + 0.08, rng.uniform(0.52, 0.90))
            cylinder("Gathered fibres", (x, y, 0), end, 0.025 if item == "kindling" else 0.009, mat)
            if item == "reed" and i % 4 == 0:
                sphere("Cattail head", end, (0.045, 0.045, 0.13), p["wood"])
        if item != "tinder":
            tube("Bundle binding", [(-0.23, -0.10, 0.20), (0, -0.17, 0.18), (0.23, -0.1, 0.2)], 0.02, p["cream"])
        return
    if item in ("deer_hide", "wolf_pelt", "bear_pelt", "cured_hide", "wolf_fur", "bear_fur", "rag"):
        color = (0.39, 0.39, 0.35) if "wolf" in item else ((0.18, 0.09, 0.04) if "bear" in item else (0.48, 0.29, 0.12))
        if item == "rag": color = (0.39, 0.21, 0.17)
        mat = material(item, color, grain=0.65)
        if item in ("rag", "cured_hide", "wolf_fur", "bear_fur"):
            outline("Folded material", [(-0.5, 0), (0.45, 0.04), (0.52, 0.40), (-0.43, 0.51)], 0.07, mat)
            tube("Fold", [(-0.37, -0.048, 0.13), (0, -0.08, 0.19), (0.42, -0.046, 0.22)], 0.018, p["cream"])
        else:
            outline("Spread animal hide", [(-0.18, 0.72), (-0.5, 0.61), (-0.67, 0.78), (-0.75, 0.59), (-0.5, 0.37),
                                           (-0.46, -0.14), (-0.66, -0.42), (-0.5, -0.52), (-0.30, -0.29),
                                           (0, -0.39), (0.30, -0.29), (0.5, -0.52), (0.66, -0.42),
                                           (0.46, -0.14), (0.5, 0.37), (0.75, 0.59), (0.67, 0.78), (0.5, 0.61), (0.18, 0.72)], 0.06, mat)
        return
    if item in ("snow_portion", "fat", "rotten_meat", "compost"):
        color = {"snow_portion": (0.82, 0.87, 0.90), "fat": (0.77, 0.69, 0.50), "rotten_meat": (0.23, 0.27, 0.10), "compost": (0.12, 0.07, 0.03)}[item]
        mat = material(item, color, grain=0.45)
        if item == "compost":
            box("Compost sack", (0, 0.06, 0.22), (0.65, 0.45, 0.50), p["paper"], 0.09)
        for i in range(5):
            sphere("Organic material", (rng.uniform(-0.22, 0.22), rng.uniform(-0.17, 0.17), 0.25 if item == "compost" else 0.09),
                   (0.20, 0.14, 0.1), mat, 0.065)
        return
    if item in ("ammo", "ammo_9mm", "ammo_357"):
        height = 0.84 if item == "ammo" else (0.45 if item == "ammo_9mm" else 0.62)
        for x in (-0.19, 0, 0.19):
            cylinder("Brass cartridge", (x, 0, 0), (x, 0, height * 0.72), 0.065, p["brass"])
            cylinder("Cartridge rim", (x, 0, 0), (x, 0, 0.025), 0.078 if item == "ammo_357" else 0.067, p["brass"])
            cylinder("Bullet ogive", (x, 0, height * 0.72), (x, 0, height), 0.062, p["copper"], 0.012 if item == "ammo" else 0.035)
        return
    if item == "antibiotics":
        box("Medicine carton", (0, 0.04, 0.16), (0.70, 0.25, 0.35), p["cream"])
        text("ANTIBIOTICS", (0, -0.092, 0.19), 0.067, p["green"])
        box("Blister strip", (0, -0.18, 0.02), (0.65, 0.28, 0.025), p["steel"], 0.01)
        for x in (-0.22, 0, 0.22):
            sphere("Pill blister", (x, -0.18, 0.052), (0.08, 0.055, 0.025), p["cream"])
        return
    if item == "nails":
        box("Open nails carton", (0, 0.02, 0.12), (0.54, 0.38, 0.26), p["paper"])
        for i in range(7):
            x = (i - 3) * 0.07
            cylinder("Nail shaft", (x, -0.10, 0.10), (x, 0.05, 0.49), 0.012, p["steel"], 0.002)
            cylinder("Nail head", (x, -0.10, 0.08), (x, -0.10, 0.11), 0.034, p["steel"])
        text("NAILS", (0, -0.18, 0.12), 0.08, p["dark"])
        return
    if item == "flare":
        cylinder("Road flare", (0, 0, 0), (0, 0, 0.85), 0.09, p["red"])
        cylinder("Striker cap", (0, 0, 0.85), (0, 0, 1.02), 0.10, p["dark"])
        box("Flare label", (0, -0.09, 0.45), (0.13, 0.01, 0.35), p["cream"], 0.001)
        return
    if item in ("power_relay", "service_kit", "screwdriver"):
        box("Equipment case", (0, 0, 0.12), (0.72, 0.48, 0.25), p["paper"] if item == "screwdriver" else p["green"], 0.04)
        if item == "power_relay":
            box("Relay coil housing", (0, 0, 0.33), (0.48, 0.33, 0.26), p["cream"], 0.02)
            for i in range(4):
                cylinder("Relay contact", ((i - 1.5) * 0.13, -0.20, 0.03), ((i - 1.5) * 0.13, -0.35, 0.03), 0.018, p["brass"])
            text("RELAY", (0, -0.18, 0.31), 0.07, p["dark"])
        else:
            for i in range(3):
                x = (i - 1) * 0.20
                cylinder("Insulated tool handle", (x, 0.05, 0.25), (x, 0.05, 0.47), 0.055, p["red"])
                cylinder("Driver shaft", (x, 0.05, 0.47), (x, 0.05, 0.73), 0.017, p["steel"])
            if item == "service_kit":
                box("Service meter", (0, -0.14, 0.30), (0.25, 0.20, 0.11), p["cream"], 0.02)
                box("Meter display", (0, -0.15, 0.36), (0.17, 0.10, 0.01), p["dark"], 0.005)
                tube("Test lead", [(-0.2, -0.2, 0.2), (-0.4, -0.3, 0.4), (0.15, -0.3, 0.48)], 0.016, p["red"])
            else:
                for i in range(3):
                    x = (i - 1) * 0.17
                    tube("Hex key", [(x, -0.20, 0.27), (x, -0.20, 0.55), (x + 0.10, -0.20, 0.55)], 0.014, p["steel"])
        return
    if item == "tackle":
        cylinder("Line spool", (0, 0, 0), (0, 0, 0.18), 0.25, p["cream"])
        tube("Fish hook", [(0.33, 0, 0.5), (0.40, 0, 0.15), (0.58, 0, 0.05), (0.67, 0, 0.21), (0.62, 0, 0.28)], 0.018, p["steel"])
        sphere("Painted lure", (-0.32, 0, 0.12), (0.10, 0.05, 0.23), p["red"])
        return
    if item == "bow_drill":
        box("Hearth board", (0, 0.1, 0), (0.90, 0.16, 0.07), p["wood"])
        cylinder("Fire spindle", (0, 0.1, 0), (0, 0.1, 0.70), 0.035, p["wood"])
        tube("Curved fire bow", [(-0.60, -0.1, 0.2), (-0.35, -0.27, 0.38), (0.30, -0.25, 0.38), (0.60, -0.1, 0.2)], 0.035, p["wood"])
        tube("Bow cord", [(-0.60, -0.1, 0.2), (0, -0.07, 0.22), (0.60, -0.1, 0.2)], 0.012, p["cream"])
        return
    if item in ("rose_hips", "reishi", "birch_bark"):
        if item == "rose_hips":
            berry = material("Rose hip skin", (0.56, 0.045, 0.015), grain=0.1)
            for i in range(7):
                pos = (math.sin(i * 2.4) * 0.27, math.cos(i * 2.4) * 0.18, 0.09)
                sphere("Wild rose hip", pos, (0.075, 0.06, 0.10), berry)
                cylinder("Dried calyx", (pos[0], pos[1], 0.18), (pos[0], pos[1], 0.22), 0.025, p["wood"], 0.008)
        elif item == "reishi":
            fungus = material("Reishi lacquer", (0.31, 0.075, 0.018), 0.4, grain=0.2)
            for i in range(3):
                sphere("Bracket mushroom", ((i - 1) * 0.22, i * 0.1, 0.05), (0.27, 0.19, 0.06), fungus, 0.02)
        else:
            for i in range(3):
                sheet = box("Curled birch bark", ((i - 1) * 0.18, 0, i * 0.06), (0.44, 0.28, 0.025), p["cream"], 0.008)
                sheet.rotation_euler.y = (i - 1) * 0.25
                for j in range(4):
                    box("Birch lenticel", ((i - 1) * 0.18 + j * 0.08 - 0.1, -0.08, i * 0.06 + 0.02), (0.04, 0.012, 0.005), p["dark"], 0.001)
        return
    raise ValueError("No authored inventory model for " + item)


def military_pack(p):
    canvas = material("Weathered field canvas", (.19,.22,.13), grain=.65)
    web = material("Olive webbing", (.105,.125,.075), grain=.4)
    buckle = material("Matte field buckles", (.065,.07,.06))
    box("Padded pack body", (0,0,.48), (.65,.32,.80), canvas, .09)
    box("Top flap", (0,-.04,.88), (.70,.37,.15), canvas, .05)
    for x in (-.40,.40):
        box("Side pocket", (x,0,.36), (.20,.29,.43), canvas, .04)
        box("Pocket flap", (x,-.02,.60), (.22,.31,.08), web, .02)
    box("Front pouch", (0,-.19,.37), (.43,.16,.34), canvas, .04)
    for x in (-.23,.23):
        box("Compression strap", (x,-.18,.55), (.045,.025,.66), web,.007)
        box("Quick release buckle", (x,-.205,.45), (.074,.035,.09), buckle,.01)
        tube("Shoulder strap", [(x,.17,.84),(x*1.15,.30,.65),(x,.27,.22),(x,.17,.12)], .035, web)
    tube("Carry handle", [(-.12,.02,.95),(-.10,.02,1.04),(.10,.02,1.04),(.12,.02,.95)], .02, web)
    for z in (.27,.40,.53):
        box("Restrained horizontal webbing", (0,-.28,z), (.38,.02,.025), web,.004)


def build(item):
    rng = random.Random(SEED + sum((i + 1) * ord(c) for i, c in enumerate(item)))
    p = palettes()
    if item.split("_")[0] in ("trout", "whitefish", "pike"):
        fish(item, p)
    elif item in ("venison_raw", "venison_cooked", "venison_dried", "wolf_meat_raw", "wolf_meat_cooked", "wolf_meat_dried",
                  "bear_meat_raw", "bear_meat_cooked", "bear_meat_dried", "rabbit_raw", "rabbit_cooked", "rabbit_dried", "jerky"):
        meat(item, p)
    elif item in ("potato", "carrot", "kale", "shallot", "beet", "radish"):
        vegetable(item, p)
    elif item.startswith("tea_") or item in ("meat_stew", "fish_stew", "borscht", "garden_stew", "veg_soup", "restorative_broth"):
        prepared_food(item, p)
    elif item in ("sweater", "parka", "bear_coat", "hide_leggings", "hide_boots", "toque", "hide_cap", "wolf_hat",
                  "hide_mitts", "wolf_mitts", "work_gloves", "military_parka", "military_trousers", "military_boots"):
        clothing(item, p)
    else:
        miscellaneous(item, p, rng)
    if item in ("military_parka","military_trousers"): field_camouflage(item)


def field_camouflage(item):
    image_path=Path(__file__).resolve().parents[2]/'brave-and-cold/assets/infected/v3/field_camouflage.png'
    image=bpy.data.images.load(str(image_path),check_existing=True)
    image.use_fake_user=True
    for obj in list(bpy.data.objects):
        if obj.type!='MESH': continue
        if not any(mat and mat.name=='Inventory_'+item+' textile' for mat in obj.data.materials):continue
        uv=obj.data.uv_layers.active or obj.data.uv_layers.new(name='FieldTextile')
        for face in obj.data.polygons:
            normal=face.normal
            for loop in face.loop_indices:
                point=obj.matrix_world @ obj.data.vertices[obj.data.loops[loop].vertex_index].co
                uv.data[loop].uv=((point.x if abs(normal.y)>.3 else point.y)*1.3,point.z*1.3)
        for mat in obj.data.materials:
            if mat and mat.name=='Inventory_'+item+' textile':
                bsdf=mat.node_tree.nodes.get('Principled BSDF')
                tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=image
                mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
