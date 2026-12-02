"""Render the complete inventory catalogue with a consistent transparent studio treatment.

blender --background --factory-startup -t 8 --python tools/blender/render_gear_icons.py
Optional -- --only item,item renders a review subset.
"""
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "brave-and-cold/assets"
KIT = ROOT / "tools/blender/generated/field_survival_kit_v1/godot"
OUTPUT = ASSETS / "ui/gear"
sys.path.insert(0, str(Path(__file__).parent))
import inventory_icon_models as models

SOURCE_MODELS = {
    "axe": KIT / "woodcutting_hatchet.glb",
    "knife": KIT / "hunting_knife.glb",
    "matches": KIT / "matchbox_open.glb",
    "beans": KIT / "food_can_beans.glb",
    "cell_batteries": KIT / "battery_aa.glb",
    "cooking_pot": KIT / "camp_pot_small.glb",
    "gas_can": KIT / "fuel_jerrycan.glb",
    "gas_can_empty": KIT / "fuel_jerrycan.glb",
    "whetstone": ASSETS / "maintenance/whetstone.glb",
    "sewing_kit": ASSETS / "maintenance/sewing_kit.glb",
    "bandage": ASSETS / "maintenance/dressing_roll.glb",
    "wood": ASSETS / "survival_props/resource_wood.glb",
    "stick": ASSETS / "survival_props/resource_stick.glb",
    "plank": ASSETS / "survival_props/resource_plank.glb",
    "hammer": ASSETS / "survival_props/work_hammer.glb",
    "dc_fuse": ASSETS / "electrical_fieldwork/dc_fuse.glb",
    "sealed_connector": ASSETS / "electrical_fieldwork/sealed_connector.glb",
    "dc_cable": ASSETS / "electrical_fieldwork/dc_cable.glb",
    "winter_controller": ASSETS / "electrical_fieldwork/winter_controller.glb",
    "flashlight": ASSETS / "weapons/v3/lights/flashlight_hand.glb",
    "service_9": ASSETS / "weapons/v3/pistol/service_9.glb",
    "service_9_suppressor": ASSETS / "weapons/v3/pistol/service_9.glb",
    "north_ridge_357": ASSETS / "weapons/v3/revolver/north_ridge_357.glb",
}


def catalogue():
    source = (ROOT / "brave-and-cold/systems/inventory.gd").read_text(encoding="utf-8")
    block = source.split("const ITEMS := ", 1)[1].split("\n}", 1)[0] + "\n}"
    return json.loads(re.sub(r",(\s*[}\]])", r"\1", block))


def import_model(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    objects = list(set(bpy.data.objects) - before)
    for obj in objects:
        if obj.type != "MESH":
            continue
        for mat in obj.data.materials:
            if mat is None or not mat.use_nodes:
                continue
            nodes = mat.node_tree.nodes
            surface = next((node for node in nodes if node.type == "BSDF_PRINCIPLED"), None)
            albedo = next((node for node in nodes if node.type == "TEX_IMAGE" and node.image
                           and node.image.colorspace_settings.name == "sRGB"), None)
            # The weapon shader reads its albedo directly; vertex colours are a wear mask.
            if surface and albedo:
                mat.node_tree.links.new(albedo.outputs["Color"], surface.inputs["Base Color"])
    return objects


def find(objects, suffix):
    return next((obj for obj in objects if obj.name.endswith(suffix)), None)


def attach(objects, path, socket):
    if socket is None:
        raise ValueError("Missing attachment socket for " + str(path))
    added = import_model(path)
    root = next(obj for obj in added if obj.parent is None)
    mount = find(added, "Socket_Mount")
    if mount is None:
        raise ValueError("Missing part mount in " + str(path))
    bpy.context.view_layer.update()
    root.matrix_world = socket.matrix_world @ (root.matrix_world.inverted() @ mount.matrix_world).inverted()
    bpy.context.view_layer.update()
    objects.extend(added)
    return added


def ancestry(obj):
    names = []
    while obj is not None:
        names.append(obj.name)
        obj = obj.parent
    return "/".join(names)


def load_item(item, rifles, attachments):
    sources = []
    if item in rifles and rifles[item].get("v3") and item not in SOURCE_MODELS:
        source = ASSETS / f"weapons/v3/rifles/{item}.glb"
        objects = import_model(source)
        sources.append(source)
        fit = rifles[item].get("factory", {})
        optic_socket = find(objects, "Socket_OpticMount")
        if fit.get("mount"):
            part = ROOT / "brave-and-cold" / attachments[fit["mount"]]["glb"].removeprefix("res://")
            added = attach(objects, part, find(objects, "Socket_ScoutMount"))
            sources.append(part)
            optic_socket = find(added, "Socket_OpticMount")
        for slot, socket in [("optic", optic_socket), ("light", find(objects, "Socket_LightMount")),
                             ("muzzle", find(objects, "Socket_MuzzleThread"))]:
            if fit.get(slot):
                part = ROOT / "brave-and-cold" / attachments[fit[slot]]["glb"].removeprefix("res://")
                attach(objects, part, socket)
                sources.append(part)
    elif item in attachments and "glb" in attachments[item]:
        source = ROOT / "brave-and-cold" / attachments[item]["glb"].removeprefix("res://")
        objects = import_model(source)
        sources.append(source)
    elif item in SOURCE_MODELS:
        source = SOURCE_MODELS[item]
        objects = import_model(source)
        sources.append(source)
        if item == "gas_can_empty":
            before = set(bpy.data.objects)
            palette = models.palettes()
            models.box("Empty fuel tag", (0, -0.084, 0.26), (0.22, 0.008, 0.13), palette["cream"])
            models.text("EMPTY", (0, -0.091, 0.211), 0.032, palette["dark"])
            for sign in (-1, 1):
                models.tube("Empty tag cross", [(-0.05, -0.092, 0.265 - sign * 0.035),
                                               (0.05, -0.092, 0.265 + sign * 0.035)], 0.009, palette["red"])
            objects.extend(set(bpy.data.objects) - before)
    else:
        before = set(bpy.data.objects)
        models.build(item)
        if item in ("military_parka","military_trousers"): sources.append(ASSETS / "infected/v3/field_camouflage.png")
        objects = list(set(bpy.data.objects) - before)
    # Curve bounds can retain the unit control cage until conversion.
    curves = [obj for obj in objects if obj.type in ("CURVE", "FONT")]
    if curves:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in curves:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = curves[0]
        bpy.ops.object.convert(target="MESH")
    bpy.context.view_layer.update()
    for obj in objects:
        if obj.type != "MESH":
            continue
        chain = ancestry(obj)
        hidden = "Pivot_SpentCase" in chain or "Pivot_InsertRound" in chain
        if item == "service_9_suppressor":
            hidden = not obj.name.startswith("Suppressor_")
        elif item == "service_9":
            hidden = obj.name.startswith("Suppressor_") or "Magazine_Round" in chain
        elif item == "north_ridge_357":
            hidden = "Spent_" in chain or "Reload_Round" in chain
        obj.hide_render = hidden or max(abs(value) for value in obj.matrix_world.to_scale()) < 0.001
    return objects, sources


def setup():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.seed = models.SEED
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.world.use_nodes = True
    background = scene.world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.32, 0.36, 0.40, 1)
    background.inputs["Strength"].default_value = 0.55
    bpy.ops.object.camera_add()
    camera = bpy.context.object
    camera.data.type = "ORTHO"
    scene.camera = camera
    lamps = []
    for position, strength, color in [((-3, -4, 6), 650, (1, 0.94, 0.85)),
                                       ((4, -2, 2), 280, (0.80, 0.88, 1)),
                                       ((2, 3, 4), 400, (1, 0.98, 0.93))]:
        bpy.ops.object.light_add(type="AREA")
        lamp = bpy.context.object
        lamp.data.color = color
        lamps.append((lamp, Vector(position), strength))
    return scene, camera, lamps


def frame_item(item, objects, scene, camera, lamps, long_gun):
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    points = [obj.matrix_world @ Vector(point) for obj in objects
              if obj.type in ("MESH", "CURVE", "FONT") and not obj.hide_render
              for point in obj.evaluated_get(depsgraph).bound_box]
    if not points:
        raise ValueError("No visible geometry for " + item)
    low = Vector([min(point[axis] for point in points) for axis in range(3)])
    high = Vector([max(point[axis] for point in points) for axis in range(3)])
    center = (low + high) * 0.5
    size = max(high - low)
    scene.render.resolution_x = 512 if long_gun else 256
    scene.render.resolution_y = 256
    direction = Vector((3.0, -0.8, 1.1)) if long_gun or item in ("service_9", "north_ridge_357") else Vector((2.0, -4.0, 2.8))
    if item in ("parka", "sweater", "bear_coat", "hide_leggings") or item.endswith("_seeds"):
        direction = Vector((0.8, -5.0, 1.6))
    camera.location = center + direction * size
    camera.rotation_euler = (center - camera.location).to_track_quat("-Z", "Y").to_euler()
    basis = camera.rotation_euler.to_matrix().inverted()
    projected = [basis @ (point - center) for point in points]
    aspect = scene.render.resolution_x / scene.render.resolution_y
    camera.data.ortho_scale = 2.26 * max(max(abs(point.x), abs(point.y) * aspect) for point in projected)
    for lamp, offset, strength in lamps:
        lamp.location = center + offset * size
        lamp.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
        lamp.data.energy = strength * size ** 2
        lamp.data.size = 3.5 * size


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def render():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    items = catalogue()
    rifles = json.loads((ROOT / "brave-and-cold/data/rifles.json").read_text(encoding="utf-8"))
    attachments = json.loads((ROOT / "brave-and-cold/data/attachments.json").read_text(encoding="utf-8"))
    only = set(sys.argv[sys.argv.index("--only") + 1].split(",")) if "--only" in sys.argv else set(items)
    if only - items.keys():
        raise ValueError("Unknown inventory IDs: " + str(only - items.keys()))
    scene, camera, lamps = setup()
    records = {}
    for item in items:
        if item not in only or item == "rifle":
            continue
        objects, sources = load_item(item, rifles, attachments)
        long_gun = item in rifles and rifles[item].get("v3", False) and item not in SOURCE_MODELS
        frame_item(item, objects, scene, camera, lamps, long_gun)
        path = OUTPUT / f"{item}.png"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        records[item] = {
            "file": path.name, "name": items[item]["name"],
            "sources": [{"path": str(source.relative_to(ROOT)).replace("\\", "/"), "sha256": digest(source)} for source in sources],
            "recipe": None if sources else item,
            "size": [scene.render.resolution_x, scene.render.resolution_y],
            "sha256": digest(path),
        }
        for obj in objects:
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.orphans_purge(do_recursive=True)
        print("INVENTORY_ICON", item, flush=True)
    if "rifle" in only:
        path = OUTPUT / "rifle.png"
        shutil.copyfile(OUTPUT / "timber_bolt_carbine.png", path)
        records["rifle"] = {"file": path.name, "alias": "timber_bolt_carbine", "sha256": digest(path), "size": [512, 256]}
    manifest_path = OUTPUT / "manifest.json"
    if only == set(items) or manifest_path.exists():
        if only != set(items):
            previous = json.loads(manifest_path.read_text(encoding="utf-8"))
            records = {**previous["items"], **records}
        manifest = {
            "schema": 1,
            "license": "Original project geometry and existing project-owned source models. No external image sources.",
            "seed": models.SEED,
            "style": "Orthographic cutouts; neutral matte materials, warm key and cool fill, transparent RGBA; 24-sample Cycles/AgX.",
            "scripts": {str(path.relative_to(ROOT)).replace("\\", "/"): digest(path) for path in [Path(__file__), Path(models.__file__)]},
            "items": records,
        }
        manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print("INVENTORY_ICONS_COMPLETE", len(records), flush=True)


if __name__ == "__main__":
    render()
