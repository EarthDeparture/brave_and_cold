# Military welded-mesh fence — first asset pass

The approved Option B is implemented as an original parametric Godot mesh kit. Straight wires and rectangular panels are simpler to author and reuse than woven diamond links. Runtime assembly follows the existing terrain samples; no Blender mesh import, provider job, per-wire node, or physics body is required.

Only the airbase perimeter fence is changed. Barracks furniture and the remainder of the audit are still separate future asset passes.

## Model and provenance

- Nominal bay: 3 m wide, 2.4 m high; square 110 mm posts, 45 mm frame rails, 7 mm fine wire; rectangular openings approximately 65 by 150 mm.
- Worn matte olive paint, brackets and bolt heads, original 256 px paint modulation, low-poly powder caps, thin top-rail snow. No opaque sheet behind the mesh.
- Source geometry: `brave-and-cold/world/military_fence.gd`. Source paint generator: `tools/art/gen_fence_paint.py`, seed 20261128. Manifest and hashes: `brave-and-cold/assets/outpost/fence/manifest.json`.
- Approved visual reference: `docs/concepts/military-fence-welded-option-b.png`. The reference was generated concept art; the implemented mesh and texture are locally authored procedural assets.
- Mesh resources and materials are shared. Instanced geometry fits the existing route and slopes; corner posts are deduplicated. Gate gaps are unchanged.

## Collision policy

`MilitaryFenceBlock` extends the existing `OutpostBlock`, retaining the original continuous walking footprint. Exact transformed boxes cover posts, frame rails, brackets and bolts. Fine wire is intentionally penetrable; it is not represented as a solid bullet sheet. Snow is cosmetic. An infected can be hit through the mesh while walls behind the fence still stop shots.

Shot broad-phase bounds are derived from the actual steel, not the elevation of the run's endpoints. This matters on rolling ground: the endpoint bounds missed 44 real top rails in the first validation pass. Final coverage has zero misses across all 203 bays. There are still 55 coarse walking tiles, rather than hundreds of individual wire colliders.

Visibility through the fence is open to infected. Existing collision, spawning, hearing and population rules continue using their original APIs. Other OutpostBlock objects retain their original behavior.

## Rendering budget

- Wire: 114 triangles per bay, opaque open ribbon geometry; no alpha-textured full-panel overdraw and no wire shadows.
- Frame: 180 triangles per bay, including brackets, bolts and sparse paint chips.
- Post: 24 triangles. Powder cap: 24 triangles. Top-rail snow: 12 triangles per bay.
- Frame/post/snow geometry uses shared MultiMeshes. Wire is divided into eight-bay spatial batches, with 100 m visibility end and 20 m fade margin. Structural silhouette remains visible to 500 m; snow to 350 m.
- No fence `_process`, animation, per-frame geometry generation, or per-wire collision scans.

## Verification

99 passing checks across six suites: military fence (17), complete perimeter (8), outpost walls (3), infected senses (23), infected spacing (25), population lifecycle (23).

The full perimeter test checks all 203 mesh panels, all top rails and every post, the original gate openings, virtual population barriers, and a weapon trace hitting an actual infected through a panel. Unit coverage includes both firing directions, shots above the fence, brackets, sloped rails, and a solid wall behind the mesh.

Native 1920x1080 quality captures: `brave-and-cold/shots/military/fence-{close,detail,distance,overview}.png`. GPU comparison uses the same frozen world and camera, alternating the old two-rail geometry and new kit. This is a local comparison on the available hardware, not a guarantee for every GPU or anti-aliasing setting. Thin wire can still alias with anti-aliasing disabled.

Final local GPU comparison: previous 14.192 ms mean, welded kit 14.347 ms mean, delta +0.155 ms at 1920x1080 quality (MSAA4 and TAA), GTX 1080 Ti. Paired deltas were +0.218 and +0.092 ms; draw calls in this view were 1548 versus 1562. Whole-frame CPU readings varied materially (7.9–17.8 ms) and do not establish a precise CPU delta. Raw samples: `brave-and-cold/shots/military/fence-performance.json`. This result does not establish performance on lower-end hardware.
