# Reusable wood-and-steel utility table

The approved barracks card-table concept is implemented as original Blender GLBs with shared Godot materials and data-driven placements. The reusable `FurnitureProp` implementation contains no table-specific geometry: its asset catalog resolves a manifest, model variant, dimensions and authored bullet volumes.

## Current placements

- Barracks A: one 1.8 x 0.9 m card table, height 0.76 m.
- Barracks B recreation room: one 1.0 x 1.0 m compact card table, height 0.72 m.
- Mess hall: five upright 2.4 x 0.8 m tables, height 0.76 m.

These replace only the matching baked-in upright tables. Office desks, the ping-pong table, workbenches, benches and the overturned mess barricade remain separate audit items. Existing chairs, dressing, routes, story markers and storage identities are preserved. Original footprint rectangles are unchanged. No save migration is required.

## Model and budget

The model has a lightly beveled wood top, four square olive steel legs, small feet, shallow apron, low end braces, corner plates and bolt heads. Construction is authored in metres in `tools/art/utility_table_spec.py`. That same part list supplies the Blender geometry and bullet volumes. Tabletop bevels are conservatively enclosed by their box, with at most 8 mm corner padding.

Each variant has 484 triangles and two material slots, below the 650-triangle policy. All seven placements total 3,388 triangles before engine LODs. Repeated sizes share imported meshes. All variants share two runtime materials and their original 512x256 wood / 256x256 steel textures. Structural meshes retain the owning room's 1,500 m visibility distance, so they do not disappear at 150 m while still blocking long-range shots. There are no per-frame scripts, animation rigs or physics bodies on the prop.

Sources and provenance:

- `tools/blender/gen_utility_table.py`: original model exporter; all three portable GLBs.
- `tools/art/gen_utility_table_textures.py`: original deterministic textures, seed 20261129.
- `brave-and-cold/assets/furniture/utility_table/manifest.json`: variants, dimensions, triangle counts, source/asset hashes, collision boxes and original-project license.
- `docs/concepts/barracks-card-table-approved.png`: approved concept reference; generated concept art is not represented as an implemented screenshot.

## Collision and extension

`OutpostHQ` retains `_walls` as its existing walking/navigation footprints. Its separate `_shot_walls` excludes the reusable prop footprints; weapon queries test each prop's transformed structural volumes instead. Real walls, closed doors and legacy furniture retain their existing behavior. A tabletop, apron, leg, brace or fastening can stop a shot; the space above and between them remains open. Small existing tabletop dressing is unchanged.

To place another supported table in an outpost-style room, add a `furniture` entry to its source generator with `asset`, `variant`, `pos`, `yaw`, and the existing `walking_rect`, keeping the footprint in `solids`. `Bld.utility_table` does this for the current placements. `tools/outpost/update_utility_tables.py` rebuilds only bar1/bar2/mess and asserts that unrelated gameplay metadata stays unchanged.

For another building or a standalone furnishing, create `FurnitureProp`, call `configure("utility_table", "barracks")` (or compact/mess), and set its transform. Register it once with the owning building/world's appropriate shot and walking collider lists. `HitZones.building_block` supports it directly; it exposes the existing resolve/footprint API. Outpost-owned props are already queried through their parent room. Walking remains a footprint obstacle; this work does not introduce climbing or standing on furniture.

Additional furniture assets can supply the same manifest contract through `data/furniture.json`. Add geometry/size variants through the shared authoring specification, rather than stretching a finished mesh and thickening its legs. Optional `set_shot_debug(true)` displays the authored volumes, and remains off by default.

## Validation

Static GLB checks verify two meshes/materials, no skins/animations/cameras, source hashes and asset hashes. Room metadata comparison verifies unchanged walls, doors, windows, walking solids, stock, story reads and exterior props, plus unchanged entries for every other outpost model.

Unit checks cover above/underneath clearance, top/leg/apron/brace cover, transformed placement, imported dimensions, resource sharing, debug volumes, standalone weapon integration, and room-owned walking/shot separation. Full-world checks cover all seven placements and real ballistic shots hitting an infected above and beneath the table while stopping on the tabletop.

Regression checks cover outpost navigation/walls and stock save/restore, cabin furniture fuel, military fence collision, infected senses, and military progression. Three outdated outpost test assertions were corrected to the previously approved civilian/military mix; no outfit/spawn gameplay was changed. A transient infected drift timing failure occurred with concurrent asset import work; its final timing check is run in isolation.

Native captures are in `brave-and-cold/shots/military/table-{barracks,underside,compact,mess}.png`. The optional `-- measure` visual runner compares against pre-change room GLBs stored in the ignored shots folder. It does not alter active gameplay or saves. Local measurements are not a guarantee for every GPU or graphics configuration.

Final local measurement at 1920x1080 quality (MSAA4/TAA), GTX 1080 Ti: old baked geometry averaged 10.932 ms GPU; reusable tables averaged 11.154 ms, a +0.222 ms change in the fixed mess-hall view. Paired deltas were +0.138 and +0.306 ms; draw calls were 690 versus 705. Whole-frame process timing varied considerably (6.0–14.5 ms), so this run does not establish a precise CPU delta. Raw values: `brave-and-cold/shots/military/table-performance.json`. All visible placements in this comparison are within 150 m; the final model retains the room's longer structural draw distance to avoid invisible long-range cover.
