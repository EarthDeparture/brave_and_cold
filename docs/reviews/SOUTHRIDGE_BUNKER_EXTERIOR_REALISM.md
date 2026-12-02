# South Ridge bunker — exterior realism pass

The entrance retains the existing South Ridge site, underground footprint, door opening and stair layout. Concept A guides the recessed olive service door, rock surround, low snow-covered edges, and forest screening. The reference's compact cliff portal is adapted to the actual gentler hillside rather than adding a freestanding artificial cliff.

## Changes

- Replaced flat, plaster-textured excavation walls with lightly faceted rock and the same blue-grey fracture material used by nearby project rocks.
- Replaced broad rectangular snow patches with finer terrain-following geometry, irregular feathered outside seams and broken shallow snow lips. The rendered snow caps retain matching height-aware support.
- Added low approach drifts that narrow the visible exposed walkway while preserving the existing usable passage. Their floor query follows the visible drift height.
- Added five partly embedded local rocks, fourteen modest brush clumps and five young spruce in uneven groups. Their locations screen the flanks and break the cleared silhouette without placing a hedge across the door. Root planes for rocks and brush follow the measured local slope; stems stay upright rather than leaning all plants to match the hillside angle.
- Changed the former glazed door panels to opaque olive steel. The moving panels now include matching projectile coverage. New bunkers start with the door closed; saved open, shut and broken states retain precedence. Existing interaction and animation are reused.
- Extended the existing entrance terrain cut slightly downhill to keep the ramp transition clear. Runtime holes affect 70 vertices, within the entrance clearing. The source terrain and distant scatter remain untouched.

## Performance and collision

The exterior merges into one static rock mesh and one static snow mesh, plus five shared prop/vegetation batches: seven authored material/prop draws before renderer shadow passes. Vegetation has a 110-metre visibility limit; structural exterior meshes use 140 metres. Brush does not create invisible shot walls. Rocks use exact transformed mesh triangles for shots and small height-limited walking cores. Snow/cut/rock ray groups have local bounding boxes so a shot does not test every exterior triangle. This is a bounded geometry budget, not a frame-rate benchmark.

The existing underground footprint and cover remain unchanged. Interior equipment, power, water, filtration, hydroponics and furnishings remain outside this pass.

## Verification

`test_southridge_bunker.gd` includes exterior approach clearance, snow support and opaque-panel projectile checks alongside the existing terrain-cover/stair/headroom coverage. `test_southridge_bunker_world.gd` exercises opening the new closed entrance through its existing action, player descent/ascent, infected descent, item drops, shelter and save/reload. Native 1920 × 1080 captures show the front, close portal, oblique approach, hillside cover and more distant concealment.

Capture files and logs: `brave-and-cold/shots/military/bunker-exterior-*`. Asset source and budget receipt: `brave-and-cold/assets/environment_detail/bunker_exterior_manifest.json`.

Final results: structure/exterior **22/22**, full-world integration **16/16**, no failures. The native visual run completed five 1920 × 1080 views without script or shader errors. No total frame-time claim is made from these captures.
