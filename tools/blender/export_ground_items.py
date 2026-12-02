"""Export original inventory art as bounded, one-surface world meshes.

blender --background --factory-startup -t 8 --python tools/blender/export_ground_items.py
No textures, skeletons, cameras, scripts or collision bodies in the exported GLBs.
"""
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import render_gear_icons as art
import inventory_icon_models as models

ROOT = art.ROOT
OUT = art.ASSETS / "items/ground"
SIZES = {
    "military_backpack": .65, "military_boots":.36, "military_parka":.95, "military_trousers":.95,
    "fever_tablets":.12, "outbreak_treatment":.18, "restorative_broth":.20,
    "axe": .62, "knife": .26, "hammer": .34, "flashlight": .22,
    "wood": .42, "plank": .65, "stick": .54, "gas_can": .40, "gas_can_empty": .40,
    "cooking_pot": .28, "clean_water": .23, "empty_bottle": .23, "lamp_oil": .22,
    "antiseptic": .15, "beans": .12, "cell_batteries": .051, "matches": .075,
    "bandage": .10, "whetstone": .15, "sewing_kit": .18, "service_kit": .32,
    "winter_controller": .29, "power_relay": .18, "dc_fuse": .055,
    "sealed_connector": .10, "dc_cable": .25, "screwdriver": .24,
    "parka": .95, "bear_coat": 1.05, "sweater": .85, "hide_leggings": .95,
    "hide_boots": .34, "work_gloves": .30, "hide_mitts": .30, "wolf_mitts": .30,
    "toque": .23, "hide_cap": .24, "wolf_hat": .30, "rabbit": .46,
    "bear_pelt": 1.3, "wolf_pelt": 1.0, "deer_hide": .95,
    "cured_hide": .40, "wolf_fur": .40, "bear_fur": .48, "rag": .23,
    "ammo": .071, "ammo_9mm": .030, "ammo_357": .040,
    "carrot": .20, "potato": .11, "beet": .14, "radish": .12, "shallot": .10,
    "kale": .25, "compost": .25, "siphon_hose": .32, "cordage": .18,
    "gut": .22, "duct_tape": .12, "flare": .30, "bow_drill": .45,
    "kindling": .27, "tinder": .15, "reed": .40, "thatch": .32,
    "antibiotics": .13, "nails": .12, "rose_hips": .12, "reishi": .19, "birch_bark": .22,
    "tackle": .15, "fat": .20, "snow_portion": .23, "rotten_meat": .22,
    "service_9_suppressor": .18,
}
LAY_FLAT = {"axe", "knife", "hammer", "parka", "sweater", "bear_coat", "hide_leggings",
            "work_gloves", "hide_mitts", "wolf_mitts", "deer_hide", "wolf_pelt", "bear_pelt",
            "cured_hide", "wolf_fur", "bear_fur", "rag", "flare", "flashlight", "dc_fuse",
            "sealed_connector", "reed", "kindling", "thatch", "tinder"}
LAY_FLAT.update(("military_backpack", "military_parka", "military_trousers", "ammo", "ammo_9mm", "ammo_357"))
FLAT_DEPTH = {"military_parka":.35,"military_trousers":.35,"parka": .35, "sweater": .35, "bear_coat": .35, "hide_leggings": .35,
              "work_gloves": .65, "hide_mitts": .65, "wolf_mitts": .65,
              "deer_hide": .12, "wolf_pelt": .12, "bear_pelt": .12,
              "cured_hide": .4, "wolf_fur": .4, "bear_fur": .4, "rag": .4}


def target_size(item):
    if item in SIZES: return SIZES[item]
    if item.endswith("_seeds"): return .13
    if item.startswith("tea_"): return .12
    if "stew" in item or item in ("borscht", "veg_soup"): return .20
    if item.startswith("pike_"): return .50 if not item.endswith("dried") else .22
    if item.startswith(("trout_", "whitefish_")): return .30 if not item.endswith("dried") else .20
    if "meat" in item or item.startswith(("venison_", "rabbit_")) or item == "jerky": return .22
    return .25  # loose weapon attachments; explicitly recorded in the manifest


def color_at(mat, uv, pos, cache, vertex_color=None):
    color = (0.45, .45, .40, 1)
    if mat and mat.use_nodes:
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf: color = tuple(bsdf.inputs["Base Color"].default_value)
        image = next((n.image for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image
                      and n.image.colorspace_settings.name == "sRGB"), None)
        if image and uv is not None:
            if image.name not in cache: cache[image.name] = list(image.pixels)
            width, height = image.size
            x, y = min(int((uv.x % 1) * width), width - 1), min(int((uv.y % 1) * height), height - 1)
            index = (y * width + x) * 4
            color = cache[image.name][index:index + 4]
        elif vertex_color is not None:
            color = vertex_color
    # Subtle, deterministic variation supplies surface character without textures.
    variation = 0.95 + 0.05 * math.sin(pos.x * 37 + math.sin(pos.y * 53) * 3 + pos.z * 71)
    return (*(max(0, min(1, c * variation)) for c in color[:3]), 1)


def bake(item, objects, worn=False):
    deps = bpy.context.evaluated_depsgraph_get()
    pieces, image_cache = [], {}
    for obj in objects:
        if obj.type != "MESH" or obj.hide_render: continue
        if item in ("ammo", "ammo_9mm", "ammo_357") and abs(obj.location.x) > .05: continue
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(deps), depsgraph=deps)
        mesh.transform(obj.matrix_world)
        source_colors = mesh.color_attributes.active_color
        colors = mesh.color_attributes.new(name="GroundColor", type="FLOAT_COLOR", domain="CORNER")
        uv = mesh.uv_layers.active
        if uv:
            # Joining meshes with UVMap/FieldTextile names creates separate layers;
            # the garment then renders its empty UV0 instead of the textile UVs.
            for layer in list(mesh.uv_layers):
                if layer!=uv:mesh.uv_layers.remove(layer)
            uv.name="GroundUV";uv.active_render=True
        textile_mask=mesh.uv_layers.new(name="GroundTextileMask") if item in ("military_parka","military_trousers") else None

        for face in mesh.polygons:
            mat = mesh.materials[face.material_index] if face.material_index < len(mesh.materials) else None
            for loop in face.loop_indices:
                colors.data[loop].color = color_at(mat, uv.data[loop].uv if uv else None,
                                                  mesh.vertices[mesh.loops[loop].vertex_index].co, image_cache,
                                                  tuple(source_colors.data[loop if source_colors.domain == "CORNER" else mesh.loops[loop].vertex_index].color) if source_colors else None)
            if textile_mask is not None:
                textile=bool(mat and mat.name=='Inventory_'+item+' textile')
                for loop in face.loop_indices:textile_mask.data[loop].uv=(1.0 if textile else 0.0,0.0)
        # glTF renders COLOR_0. Weapon source colour sets can be white wear masks;
        # retaining them would export the correct albedo as an unused COLOR_1.
        for attribute in list(mesh.color_attributes):
            if attribute.name != "GroundColor": mesh.color_attributes.remove(attribute)
        mesh.color_attributes.active_color_index = 0
        mesh.materials.clear()
        for face in mesh.polygons: face.material_index = 0
        piece = bpy.data.objects.new("Ground " + item, mesh)
        bpy.context.collection.objects.link(piece)
        pieces.append(piece)
    if not pieces: raise ValueError("No geometry for " + item)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces: obj.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    result = bpy.context.object
    if not worn and (item in LAY_FLAT or item.endswith("_seeds")):
        # The icon-facing side is -Y; rotate it UP (+Z), not into the floor.
        result.data.transform(Matrix.Rotation(-math.pi / 2, 4, "X"))
    if item in FLAT_DEPTH:
        # Icon garments face the camera with exaggerated depth. On a floor,
        # fabric and hides must rest flat rather than look like rigid foam props.
        for vertex in result.data.vertices: vertex.co.z *= FLAT_DEPTH[item]
    low = Vector([min(v.co[i] for v in result.data.vertices) for i in range(3)])
    high = Vector([max(v.co[i] for v in result.data.vertices) for i in range(3)])
    scale = target_size(item) / max(high - low)
    # A ground-contact pivot: X/Y centred, lowest Z exactly zero before glTF axis conversion.
    center = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
    for vertex in result.data.vertices: vertex.co = (vertex.co - center) * scale
    tris = sum(max(0, len(face.vertices) - 2) for face in result.data.polygons)
    budget = 2200 if item in LAY_FLAT or item == "rabbit" else 1600
    if tris > budget:
        decimate = result.modifiers.new("Ground triangle budget", "DECIMATE")
        decimate.ratio = budget / tris
        bpy.ops.object.modifier_apply(modifier=decimate.name)
    result.data.calc_loop_triangles()
    mat = bpy.data.materials.new("Ground matte vertex colour")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = .82
    attribute = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attribute.layer_name = "GroundColor"
    mat.node_tree.links.new(attribute.outputs["Color"], bsdf.inputs["Base Color"])
    result.data.materials.append(mat)
    result.name = "Ground_" + item
    bpy.ops.object.select_all(action="DESELECT"); result.select_set(True)
    bpy.context.view_layer.objects.active = result
    path = (OUT.parent / "worn" if worn else OUT) / (item + ".glb")
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
                              export_animations=False, export_cameras=False, export_lights=False)
    extent = result.dimensions
    return {"scene": "res://assets/items/" + ("worn/" if worn else "ground/") + path.name,
            "size": [extent.x, extent.z, extent.y], "triangles": len(result.data.loop_triangles),
            "sha256": art.digest(path), "radius": max(.045, math.hypot(extent.x, extent.y) / 2),
            "height": extent.z}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    items = art.catalogue()
    rifles = json.loads((ROOT / "brave-and-cold/data/rifles.json").read_text())
    attachments = json.loads((ROOT / "brave-and-cold/data/attachments.json").read_text())
    for obj in list(bpy.data.objects): bpy.data.objects.remove(obj, do_unlink=True)
    records = {}
    only = set(sys.argv[sys.argv.index("--only") + 1].split(",")) if "--only" in sys.argv else set(items)
    for item in items:
        if item not in only: continue
        if item == "rifle" or item in rifles:
            records[item] = {"presentation": "firearm", "radius": .58 if items[item].get("slot") != "sidearm" else .20}
            continue
        objects, sources = art.load_item(item, rifles, attachments)
        worn_record = bake(item, objects, worn=True) if item == "military_backpack" else None
        record = bake(item, objects)
        if worn_record: record["worn"] = worn_record
        record["sources"] = [{"path": str(p.relative_to(ROOT)).replace("\\", "/"), "sha256": art.digest(p)} for p in sources]
        records[item] = record
        for obj in list(bpy.data.objects): bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.orphans_purge(do_recursive=True)
        print("GROUND_ITEM", item, record["triangles"], flush=True)
    manifest_path = OUT / "manifest.json"
    if only != set(items) and manifest_path.exists():
        records = {**json.loads(manifest_path.read_text())["items"], **records}
    manifest = {"schema": 1, "seed": models.SEED, "license": "Original project geometry; existing project-owned models. No external assets.",
                "scripts": {str(p.relative_to(ROOT)).replace("\\", "/"): art.digest(p) for p in [Path(__file__), Path(art.__file__), Path(models.__file__)]},
                "items": records}
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
    (ROOT / "brave-and-cold/data/ground_items.json").write_text(json.dumps({k: {a: b for a, b in v.items() if a in ("scene", "radius", "height", "size", "presentation")} for k, v in records.items()}, indent=2) + "\n")
    print("GROUND_ITEMS_COMPLETE", len(records), flush=True)


if __name__ == "__main__": main()
