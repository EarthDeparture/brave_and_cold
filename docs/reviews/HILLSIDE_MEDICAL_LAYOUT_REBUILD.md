# Hillside Medical layout rebuild — 2026-11-28

The original Option C concept remains the reference: pale plaster and timber, offset snow-covered metal gables, an uphill entrance canopy, a downhill service/ambulance level and a separate external escape. The existing site, driveway alignment, three floor elevations and six saved medical supply identities are retained.

## Architecture and circulation

`brave-and-cold/data/hillside_medical_layout.json` records the room rectangles and measured plan. `world/medical_architecture.gd` builds the shell, partitions, real window/door openings, floors, stairs and exterior details. `world/hillside_medical.gd` supplies collision, floors, furnishing and the matching navigation graph.

- A 3 m main corridor serves four rear treatment rooms and two front examination rooms on the entrance floor. The upper floor has six ward rooms and two staff rooms. West-side stores and lounges are reached from side circulation; the partial lower level holds service rooms and garage storage.
- The internal U stair has 1.7 m flights, ten 160 mm risers per flight, two-metre-deep turning platforms and actual floor openings. Thin supported treads replace filled stair wedges, preserving headroom under the next storey. The unused floating ledge beside the well was removed.
- The exterior U stair has 1.4 m flights, full floor and half landings, support posts with footings, and four shallow steps to the excavated terrace. Its navigation connects every occupied level and the ground.
- Windows have separate piers, lintels, sills and frames. Side windows continue through the stairwell lining. Timber facade bands, framed gables, roof seams, exposed metal below uneven snow edges, chimney caps, an entrance canopy, signage and a service shutter develop the concept without changing the game's materials language.
- Beds, bedside cabinets, sinks, reception seating and staff tables leave the actual door and aisle routes clear. Existing finite supplies remain in the six original stock identities.

The entrance and escape passages remain open; this rebuild does not add an operable hospital door system or powered electrical lighting. Daylight enters measured wall openings. The ambulance is the existing static original vehicle asset.

## Ground and persistence

Foundation excavation runs after the local driveway grade, with a buffer beyond the shell so interpolated terrain cannot reappear in an interior corner. Dense half-metre interior samples show at least 0.70 m between terrain and the lowest occupied surface. The exterior escape terrace is separately graded. A protected-road assertion prevents foundation changes within 20 m of the main road; 29,535 protected samples retain zero height change. The existing local junction snowbank opening is preserved.

Hospital state now records layout version 2. Older saves whose player, infected or sleeper positions intersect new walls or unsupported stair openings move to nearby supported clear graph points. Positions already compatible with the plan are preserved. The migration preserves medical depletion, corpse contents, population identities and equipment. The four authored hospital sleepers remain civilian; one spawn position moved away from a new partition.

## Verification

- `test_medical_layout.gd`: 9 checks, including dense terrain clearance, floor support, standing headroom and body clearance along every graph edge, measured landings and legacy-position repair.
- `test_medical_player_traversal.gd`: 4 checks using the actual player movement function: both internal levels up/down and the exterior stairs plus terrace steps up/down, without jumping.
- `test_hospital_and_corpses.gd`: 36 checks, including actual infected ascent on both stair systems, weather shelter, floor support, civilian sleepers, road and snowmobile support, old-save migration, depleted supplies and partial corpse-loot reload.
- `test_medical_drive.gd`: 6 checks comparing road geometry and drivable support before/after grading.
- `tests/visual/shot_hospital_layout.gd`: nine native 1080p quality captures in `brave-and-cold/shots/military/hospital-layout-*.png`, covering both elevations, reception, stairs, landing, ward, service room, previously affected corner and exterior escape.

Box geometry remains statically batched by shared material into MultiMeshes, with distance culling. Roof snow and gables are static meshes; there is no per-frame geometry generation. This is a correctness and architectural pass, not a measured frame-time optimization claim.
