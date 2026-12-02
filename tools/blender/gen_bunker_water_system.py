"""Original low-poly bunker water hardware; Blender 5.2, shared muted materials."""
import bpy, json, math, hashlib
from pathlib import Path

bpy.context.preferences.filepaths.save_version = 0

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "brave-and-cold/assets/furniture/bunker_water_system"
OUT.mkdir(parents=True, exist_ok=True)
GEN = ROOT / "tools/blender/generated/bunker_water_system"
GEN.mkdir(parents=True, exist_ok=True)

PALETTE = {
    "Enamel": (0.135, 0.19, 0.15, 1),
    "Steel": (0.34, 0.36, 0.34, 1),
    "DarkSteel": (0.105, 0.125, 0.12, 1),
    "RawMark": (0.48, 0.26, 0.15, 1),
    "CleanMark": (0.27, 0.39, 0.42, 1),
    "Ceramic": (0.43, 0.43, 0.36, 1),
    "Rubber": (0.055, 0.063, 0.06, 1),
    "Glass": (0.24, 0.32, 0.30, 1),
}

def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

MATS = {}
for name, color in PALETTE.items():
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = color
    shader.inputs["Roughness"].default_value = .78 if name not in ("Steel", "DarkSteel") else .6
    shader.inputs["Metallic"].default_value = .18 if name in ("Steel", "DarkSteel") else .02
    MATS[name] = mat

def pos(x, y, z):
    return (x, -z, y)

def cube(name, center, size, material, bevel=.012):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos(*center))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(MATS[material])
    if bevel:
        mod = obj.modifiers.new("Soft worn edges", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj

def cyl(name, center, radius, height, material, vertices=20, axis="y"):
    # Vertical cylinders are along game Y; horizontal ones along game Z.
    rot = (math.pi / 2, 0, 0) if axis == "z" else (0, 0, 0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=height,
        location=pos(*center), rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(MATS[material])
    bevel = obj.modifiers.new("Rolled edge", "BEVEL")
    bevel.width = .008
    bevel.segments = 1
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    return obj

def pipe(name, points, radius, material, cyclic=False):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 1
    curve.bevel_resolution = 1
    curve.bevel_depth = radius
    curve.bevel_resolution = 1
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, point in zip(spline.points, points):
        p.co = (*pos(*point), 1)
    spline.use_cyclic_u = cyclic
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(MATS[material])
    return obj

def gauge(x, y, z, material="Ceramic"):
    cyl("Analog pressure gauge", (x, y, z), .105, .075, "DarkSteel", 16, "z")
    cyl("Gauge face", (x, y, z + .044), .079, .012, material, 16, "z")
    # One dark pointer, thin and recessed behind the face.
    cube("Gauge needle", (x, y + .008, z + .052), (.012, .065, .008), "DarkSteel", .002)

def merge_material_groups():
    curves = [o for o in bpy.context.scene.objects if o.type == "CURVE"]
    if curves:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in curves:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = curves[0]
        bpy.ops.object.convert(target="MESH")
    for material in MATS.values():
        members = [o for o in bpy.context.scene.objects if o.type == "MESH" and material.name in o.data.materials.keys()]
        if not members:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for obj in members:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = members[0]
        bpy.ops.object.join()
        bpy.context.object.name = material.name
        bpy.context.object.data.materials.clear()
        bpy.context.object.data.materials.append(material)

def export(kind, size, boxes):
    merge_material_groups()
    triangles = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
    assert triangles <= 4500, (kind, triangles)
    path = OUT / (kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
        export_materials="EXPORT", export_normals=True, export_texcoords=True,
        export_cameras=False, export_lights=False)
    bpy.ops.wm.save_as_mainfile(filepath=str(GEN / (kind + ".blend")))
    return {"model": "res://assets/furniture/bunker_water_system/" + path.name,
        "size": list(size), "triangles": triangles, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "shot_boxes": boxes}

def raw_water():
    reset()
    # Containment base and a strapped, serviceable 900 L tank (visual scale, not gameplay capacity).
    cube("Raised containment tray", (0, .075, 0), (2.30, .15, 1.40), "DarkSteel", .025)
    cube("Tray lip front", (0, .19, -.66), (2.20, .12, .045), "Steel")
    cube("Tray lip rear", (0, .19, .66), (2.20, .12, .045), "Steel")
    cube("Tray lip left", (-1.08, .19, 0), (.045, .12, 1.28), "Steel")
    cube("Tray lip right", (1.08, .19, 0), (.045, .12, 1.28), "Steel")
    cyl("Raw water cistern", (-.48, 1.02, .03), .64, 1.55, "Enamel", 24)
    cyl("Cistern shoulder", (-.48, 1.80, .03), .59, .08, "Steel", 24)
    cyl("Manway lid", (-.48, 1.88, .03), .34, .08, "Enamel", 20)
    cyl("Manway latch", (-.48, 1.94, .03), .10, .04, "DarkSteel", 12)
    for yy in (.50, 1.43):
        cyl("Cistern retaining strap", (-.48, yy, .03), .652, .045, "Steel", 24)
    # Standpipe and guarded narrow sight tube on the tank shoulder.
    pipe("Vent riser", [(-.48, 1.84, -.16), (-.48, 1.98, -.16), (-.48, 2.02, -.10)], .035, "DarkSteel")
    cube("Level tube backing", (.22, 1.00, -.02), (.075, .88, .10), "DarkSteel", .018)
    cube("Level tube glass", (.222, 1.00, -.076), (.035, .70, .025), "Glass", .008)
    for yy in (.60, 1.38):
        cube("Level tube clamp", (.23, yy, -.092), (.11, .045, .035), "Steel", .006)
    # Inlet on the rear side, guarded transfer pump and raw-marked hand wheel.
    pipe("Inlet pipe", [(-.08, .72, .50), (.18, .72, .50), (.18, .72, -.38), (.40, .72, -.38)], .052, "RawMark")
    cyl("Intake flange", (.40, .72, -.38), .13, .08, "Steel", 16, "z")
    cube("Transfer pump body", (.66, .45, -.38), (.55, .43, .43), "Enamel", .045)
    cyl("Pump motor", (.66, .45, -.64), .22, .42, "DarkSteel", 16, "z")
    cube("Pump foot left", (.45, .16, -.38), (.10, .18, .48), "Steel")
    cube("Pump foot right", (.87, .16, -.38), (.10, .18, .48), "Steel")
    pipe("Transfer line", [(.92, .55, -.38), (.92, .55, .30), (.96, .55, .34), (.96, .98, .34)], .045, "Steel")
    cyl("Isolation valve body", (.96, 1.06, .34), .12, .16, "DarkSteel", 12, "z")
    cube("Valve stem", (.96, 1.24, .34), (.045, .20, .045), "Steel", .004)
    cube("Raw isolation handwheel", (.96, 1.36, .34), (.30, .045, .045), "RawMark", .012)
    gauge(.75, .88, .565)
    size = (2.44, 2.08, 1.55)
    boxes = [
        {"center": [0, .12, 0], "size": [2.30, .24, 1.40]},
        {"center": [-.48, 1.02, .03], "size": [1.32, 1.70, 1.32]},
        {"center": [.66, .47, -.38], "size": [.62, .48, .50]},
        {"center": [.66, .45, -.64], "size": [.45, .45, .45]},
        {"center": [.96, 1.23, .34], "size": [.38, .42, .38]},
        {"center": [.05, .72, .50], "size": [.28, .14, .14]},
        {"center": [.18, .72, .06], "size": [.14, .14, .94]},
        {"center": [.29, .72, -.38], "size": [.28, .14, .14]},
        {"center": [.92, .55, -.04], "size": [.14, .14, .74]},
        {"center": [.94, .55, .32], "size": [.14, .14, .12]},
        {"center": [.96, .77, .34], "size": [.14, .48, .14]},
        {"center": [.75, .88, .565], "size": [.24, .22, .14]},
    ]
    return export("raw_water_cistern", size, boxes)

def treatment():
    reset()
    # Low open steel skid, clear sight between vessels, serviceable pipe manifold.
    cube("Treatment skid bed", (0, .10, 0), (2.60, .20, .88), "DarkSteel", .025)
    for x in (-1.17, 1.17):
        for z in (-.34, .34):
            cube("Skid foot", (x, .28, z), (.14, .32, .14), "Steel", .012)
    cube("Rear pipe rail", (0, .48, -.36), (2.26, .08, .08), "Steel")
    # Two service housings with removable heads: sediment and carbon stages.
    for x, material in ((-.58, "Ceramic"), (.20, "Enamel")):
        cyl("Filter pressure vessel", (x, 1.05, -.05), .28, 1.28, material, 20)
        cyl("Filter retaining foot", (x, .40, -.05), .31, .10, "DarkSteel", 20)
        cyl("Filter head", (x, 1.72, -.05), .30, .09, "DarkSteel", 20)
        cyl("Filter cap bolt", (x, 1.80, -.05), .075, .08, "Steel", 12)
        for yy in (.60, 1.48):
            cyl("Filter clamp band", (x, yy, -.05), .288, .035, "Steel", 20)
    # Braced pressure vessel and clean line are blue-grey, the untreated run is rust red.
    cyl("Pressure accumulator", (.92, .89, -.03), .25, .96, "Enamel", 20)
    cyl("Accumulator foot", (.92, .40, -.03), .27, .08, "DarkSteel", 20)
    cyl("Accumulator top", (.92, 1.38, -.03), .24, .06, "Steel", 20)
    pipe("Raw inlet manifold", [(-1.15, 1.52, -.32), (-1.02, 1.52, -.32), (-1.02, .92, -.32), (-.58, .92, -.32), (.20, .92, -.32)], .045, "RawMark")
    pipe("Filtered outlet manifold", [(.20, 1.25, -.30), (.42, 1.25, -.30), (.42, 1.58, -.30), (.92, 1.58, -.30), (1.10, 1.58, -.30)], .047, "CleanMark")
    pipe("Lower balancing line", [(-.58, .57, -.28), (.20, .57, -.28), (.92, .57, -.28)], .036, "Steel")
    for x in (-.93, -.02, .57):
        cyl("Line union", (x, 1.25, -.30), .09, .12, "Steel", 12, "z")
        cube("Valve neck", (x, 1.42, -.30), (.045, .16, .045), "DarkSteel", .004)
        cube("Service lever", (x, 1.52, -.30), (.20, .035, .04), "CleanMark" if x > .3 else "RawMark", .008)
    gauge(-.95, 1.04, -.16)
    gauge(.53, 1.79, -.20, "CleanMark")
    # Compact pump at the side of the skid, mounted well inside the frame.
    cube("Booster pump housing", (1.03, .53, .34), (.48, .42, .34), "Enamel", .04)
    cyl("Booster motor", (1.02, .54, .10), .17, .32, "DarkSteel", 16, "z")
    cube("Control box", (-1.02, .79, .30), (.26, .42, .18), "Enamel", .018)
    for z, color in ((.20, "RawMark"), (.30, "CleanMark")):
        cyl("Status lamp bezel", (-1.02, .88, z), .035, .025, "DarkSteel", 12, "z")
        cyl("Status lamp glass", (-1.02, .88, z + .018), .021, .012, color, 12, "z")
    size = (2.76, 2.02, 1.24)
    boxes = [
        {"center": [0, .10, 0], "size": [2.60, .24, .88]},
        {"center": [-.58, 1.05, -.05], "size": [.60, 1.48, .60]},
        {"center": [.20, 1.05, -.05], "size": [.60, 1.48, .60]},
        {"center": [.92, .89, -.03], "size": [.52, 1.08, .52]},
        {"center": [1.03, .53, .34], "size": [.52, .46, .38]},
        {"center": [-1.02, .79, .30], "size": [.30, .45, .22]},
        {"center": [-.19, 1.22, -.32], "size": [1.82, .18, .14]},
        {"center": [.76, 1.415, -.30], "size": [1.26, .40, .14]},
        {"center": [.17, .57, -.28], "size": [1.68, .13, .13]},
        {"center": [-.95, 1.04, -.16], "size": [.24, .24, .14]},
        {"center": [.53, 1.79, -.20], "size": [.24, .24, .14]},
    ]
    return export("water_treatment_skid", size, boxes)

def potable_storage():
    reset()
    cube("Potable drip tray", (0, .075, 0), (1.62, .15, 1.52), "DarkSteel", .025)
    for x in (-.73, .73):
        cube("Tank tray lip", (x, .19, 0), (.05, .11, 1.42), "Steel", .008)
    for z in (-.68, .68):
        cube("Tank tray lip", (0, .19, z), (1.42, .11, .05), "Steel", .008)
    cyl("Potable water vessel", (0, .96, -.04), .62, 1.55, "Enamel", 24)
    cyl("Vessel lower retaining band", (0, .32, -.04), .64, .055, "Steel", 24)
    cyl("Vessel upper retaining band", (0, 1.56, -.04), .64, .055, "Steel", 24)
    cyl("Blue-grey potable identification band", (0, 1.02, -.04), .627, .11, "CleanMark", 24)
    cyl("Vessel head rim", (0, 1.76, -.04), .57, .09, "Steel", 24)
    cyl("Manway cover", (0, 1.83, -.04), .37, .075, "Enamel", 20)
    cyl("Manway centre latch", (0, 1.89, -.04), .085, .045, "DarkSteel", 12)
    pipe("Tank vent", [(-.37, 1.77, -.18), (-.37, 1.98, -.18), (-.25, 2.02, -.18)], .032, "Steel")
    # A guarded level sight tube faces the service aisle, with a capped sample tap below it.
    cube("Sight glass guard", (.39, 1.01, .565), (.11, .96, .08), "DarkSteel", .012)
    cube("Potable level glass", (.39, 1.01, .611), (.045, .73, .025), "Glass", .008)
    for y in (.57, 1.45):
        cube("Sight tube clamp", (.39, y, .63), (.15, .05, .035), "Steel", .006)
    pipe("Inlet neck", [(-.48, 1.67, -.37), (-.72, 1.67, -.37), (-.72, 1.52, -.37)], .045, "CleanMark")
    cyl("Inlet union", (-.72, 1.52, -.37), .095, .12, "Steel", 12, "z")
    pipe("Low outlet", [(.48, .64, -.14), (.70, .64, -.14), (.70, .64, .32)], .044, "Steel")
    cyl("Outlet valve body", (.70, .64, .32), .12, .14, "DarkSteel", 12, "z")
    cube("Outlet valve stem", (.70, .81, .32), (.045, .20, .045), "Steel", .004)
    cube("Clean outlet handwheel", (.70, .93, .32), (.27, .045, .045), "CleanMark", .01)
    gauge(.44, .87, .655, "CleanMark")
    size = (1.70, 2.08, 1.72)
    boxes = [
        {"center": [0, .12, 0], "size": [1.62, .24, 1.52]},
        {"center": [0, .96, -.04], "size": [1.28, 1.62, 1.28]},
        {"center": [.70, .78, .32], "size": [.32, .38, .34]},
        {"center": [-.72, 1.60, -.37], "size": [.28, .20, .18]},
        {"center": [.39, 1.01, .61], "size": [.18, 1.0, .12]},
        {"center": [.44, .87, .655], "size": [.24, .24, .14]},
    ]
    return export("potable_storage_tank", size, boxes)

variants = {"raw_cistern": raw_water(), "treatment_skid": treatment(), "potable_storage": potable_storage()}
manifest = {"asset": "bunker_water_system", "version": 1, "license": "original project-authored geometry",
    "generator": "tools/blender/gen_bunker_water_system.py", "coordinate_note": "local +Y is up in game space",
    "editable_blend_sources": ["tools/blender/generated/bunker_water_system/raw_water_cistern.blend", "tools/blender/generated/bunker_water_system/water_treatment_skid.blend"],
    "budget_triangles_each": 4500, "variants": variants,
    "brief": "Compact formerly military water rooms: enamelled cistern, isolation intake hardware and a separate muted two-stage filter/pressure treatment skid. Readable aged industrial shapes; shared materials, no glowing futurism. Decorative only in this pass.",
    "source_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest()}
(OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
print("BUNKER_WATER_SYSTEM", {k: v["triangles"] for k, v in variants.items()})
