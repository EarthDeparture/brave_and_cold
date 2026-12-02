# Hillside Medical doors and signs — 2026-11-28

Follow-up: [operable entrances and sprint balance](HOSPITAL_OPERABLE_DOORS_AND_SPRINT.md) supersedes the static-exterior-door behavior described below. Interior doors remain held open.

The refactored circulation is retained. This pass replaces placeholder door slabs and floating labels with original procedural hospital fixtures in `brave-and-cold/world/medical_fixtures.gd`, assembled by `medical_architecture.gd`.

## Doors

All 29 door openings now have fitted pairs and three-piece rebated frames: 18 clinical/service rooms, three stair-core entrances, two clean stores, a garage connection, main and service entrances, and three escape exits. Leaves match each opening's actual width and height, with consistent floor and edge clearances. The clinical pair uses a wider active leaf and narrow stretcher-access leaf. The escape pair uses an 800/1150 mm split so the held-open leaf clears the existing first tread; its geometry and navigation were checked together.

Each set includes hinge hardware, two-sided lever handles and latch plates, metal kick plates, inset vision-panel beading, a true vision opening, glass, threshold trim and floor catches. Opaque leaf segments and frames supply matching movement and bullet geometry. The vision opening does not acquire a hidden solid rectangle. The garage shutter remains closed as before.

Doors are static and held open by visible catches. This pass does not add opening/closing interactions, locks, sound, powered access or infected door-breaking behavior. Their geometry batches with the building; there is no per-door update function or animated physics body.

## Signage and materials

The 35 signs have modeled plates, border trim, a green accent and corner fixings. Labels are single-sided, lit by the scene, depth-tested and sized from the font's measured width. They neither billboard nor remain a fixed screen size. Text sits in front of the face rather than inside the plaster. Interior mounting points are ray-checked against actual walls or the reception counter.

Room labels use readable numbers and clinical names such as `101 / TREATMENT`, `201 / PATIENT ROOM` and `B01 / LAUNDRY`. Stair, clean-store, ambulance-bay, entrance and service labels share the same family. Exit plates use pale lettering on green. The exterior building-name and service plates have separate dimensions and larger type; the former full-width plate with undersized central lettering was rejected during native review.

Door paint, enamel frames, rubber seals, glass, metal hardware and sign faces have purpose-specific shared materials. Paint and signs use matte color, avoiding inappropriate stretched plaster/wood textures. Existing plaster, timber, floors and roof materials remain part of the hospital's established design language. Text uses the existing Barlow Semi Condensed font under its existing SIL OFL license. Original source provenance and hashes are in `brave-and-cold/assets/clinic/hillside_fixtures_manifest.json`.

The native upper-exit close-up exposed a sign intersecting the low roof bay's ceiling. That ceiling now sits 280 mm higher, still below the existing roof, giving the upper rooms 2.87 m clear height and leaving the plaques fully visible. A test checks every interior plaque's top against its actual ceiling from a probe below the sign, so an already-clipped sign cannot evade the check by starting above the room boundary.

The collision layout state advances to version 3 so older saves can relocate feet that now intersect a fitted door leaf. This uses the existing supported-point repair and preserves the six supply identities and corpse loot.

## Verification

- Medical layout: 15 checks, including fitted pair dimensions, sign rendering flags, mounting and ceiling clearance, opaque/vision-panel ray behavior, terrain clearance, every navigation edge's body clearance/support/headroom, and legacy position repair.
- Actual player traversal: 4 checks covering both internal levels and the exterior stair system, each ascending and descending without jumping.
- Hospital/corpse integration: 36 checks, including actual infected ascent on both routes, legacy-save restoration, depleted supplies and corpse-loot persistence.
- Native 1080p quality review: entrance, clinical doorway, corridor, stair door, escape, exit sign and service entrance, saved under `brave-and-cold/shots/military/hospital-fixtures-*.png`.

The complete hospital currently has 3,454 batched boxes in 36 shared-material batches (41,448 box triangles, plus static roof/snow/gable meshes and furniture). This is a geometry count, not an FPS benchmark. Signs cull at 90 m; the building retains existing distance culling. No frame-time improvement is claimed.
