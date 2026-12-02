# Hospital apron, access and door contact — 2026-11-28

## Geometry and access

The screenshot's protruding block was one of two freestanding retaining walls at local X ±16, Z 13. Both are removed. They did not support a meaningful change in grade and fenced the service yard off from the stairs.

The rear entrance and bottom escape landing now share a continuous level service apron at local Y 0. The redundant four steps down to a separate Y -0.7 pad are removed. Two adjoining apron rectangles form one L-shaped paved area without overlapping top faces. All escape bridges start at the shell edge and finish at the landing edge; the old 100 mm landing overlap and 200 mm intrusion into the indoor floor are gone. The uphill porch/path overlap was also removed.

Outdoor concrete uses a 400 mm slab embedded in its graded sub-base rather than a 240 mm slab floating over the excavation. Ground under the apron and escape is graded to Y -0.35, with a margin outside the visible edge. Interior ground remains below the occupied floors. Paving has a cooler concrete tint. Previously unsupported guard bars now have posts; the external half-landings also have a backed guard.

The hospital spur now joins the east lane at local (23, 0, 17), continuing uphill to the existing main-entrance turning court. Previously it drove to (0, 0, 17) behind the building, reversed east to X 23, then went uphill. That unnecessary 23 m return across the yard is removed. The incoming curve has a shorter final control handle. The concrete/asphalt overlap stays below the concrete top and extra cross-section vertices align the transition. The existing main-road junction, main lanes and unrelated shoulders are retained.

## Door contact

The player no longer prevents a door from starting or completing a swing. If a leaf crosses the player's position, it temporarily yields collision to that player until they step clear, then restores normal closed-door blocking. This avoids pushing someone off a narrow exterior landing. It is an intentional brief overlap allowance, not a physical push simulation. Infected and corpses retain their existing obstruction checks; opaque panels continue blocking shots throughout animation.

The door interaction's visibility ray excludes only its own leaf, so camera contact cannot hide that leaf's Open/Close prompt. Static building geometry and other doors still occlude the prompt; bullet and general visibility queries continue to include every door.

An interrupted swing, or a closed leaf currently overlapping the player, saves as open so reload cannot trap the player. A closed door whose player has stepped clear saves closed normally. Site collision version 5 retains the previous save migration and medical supply identities. Stamina tuning from the previous pass is unchanged.

## Verification

- Medical layout: 17 checks, including zero coplanar overlap between flat structural surfaces, dense interior/apron ground clearance, every route's body clearance, floor support and standing headroom, signs and legacy repair.
- Medical drive: 7 checks, including the direct east-lane join, original road mesh comparison, protected main-road samples, rendered grade and actual snowmobile support. Maximum drive grade remains approximately 8.21%.
- Door integration: 28 checks, including completing a close while touching the player, actual player movement out of the leaf and restored blocking, camera-contact interaction visibility, contact during animation, occupied saves, corpse obstruction and infected breach behavior.
- Player traversal: 4 checks, both internal levels up/down and both exterior levels up/down from the new level apron.
- Hospital/corpse integration: 36 checks covering floor support, shelter, infected ascent, save restoration and depleted supplies/corpse loot.
- Native quality captures: `shots/military/hospital-fixtures-site-{ground,apron,aerial,route}.png`.

Geometry remains static and batched except the existing operable door leaves. No new per-frame site process or performance improvement claim is introduced.
