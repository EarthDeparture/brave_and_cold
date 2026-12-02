# Ground item presentation

All 131 catalogue IDs have a ground presentation. Non-firearm items use original
inventory-art geometry exported as static GLBs with ground-contact pivots and
physical dimensions. Existing timber resource piles remain shared SurvivalProps
meshes. Firearms retain WeaponPresentation and their own attachments, cylinder,
rounds, zero and condition data.

The world export bakes albedo into one vertex-colour channel and one surface,
limits each model to 1,600–2,200 triangles, and strips skeletons, animations,
textures and collision bodies. Repeated units use a shared mesh and MultiMesh;
visible unit counts are capped, while the pickup retains its exact quantity.
Source hashes, generator hashes and dimensions are recorded in
`assets/items/ground/manifest.json`; runtime dimensions live in
`data/ground_items.json`. Small objects cull at 55 m, larger ones at 85 m.

Player drops reserve a footprint before inventory is modified. The bounded search
checks nearby pickups, walls, trunks, support height, edges and slope. It rejects
blocked or unsupported drops without consuming or unequipping the item. Accepted
drops align to gentle support slopes and vary their yaw without consuming world
RNG. A brief visual-only fall settles onto the already-reserved support point;
saves and pickup interactions always use that final logical position. Orientation
is saved; older saves retain deterministic default orientation. Authored shelf
placements retain their separate support contract.

These are static resting props, not persistent rigid-body objects. They cannot
push the player or start unstable physics piles. The drop action targets the
walkable ground/floor, rather than providing a furniture-placement editor.

Regenerate and validate:

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup -t 8 --python tools/blender/export_ground_items.py
& tools/terrain/.venv/Scripts/python.exe tools/validate_ground_items.py
```

Checks: `tests/test_ground_items.gd`, `tests/test_store_support.gd` and
`tests/visual/shot_ground_items.gd` (add `-- world` for actual valley drops).
