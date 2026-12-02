# South Ridge underground bunker — structural first pass

## Decision and site

Use concept A's recessed service portal at concept C's South Ridge site, world X/Z **200, 250**. The entrance aligns with the measured uphill terrain gradient. This keeps the base in the mountains above the fishing area without inventing a broad military access road or exposing a freestanding building. No public map marker was added.

The entrance is a short excavated approach, a paired working door, a covered passage, and a dogleg to the stair core. Terrain control holes affect only 61 entrance vertices. A sealed rock collar and terrain-following snow caps conceal the opening edges. The cap also has height-aware walking support; it is not merely a visual cover. These runtime changes do not save over the terrain source files. Surface vegetation generation runs before excavation so the terrain cut does not disturb the random sequence used to place distant trees.

## Interior structure

Three floors at entrance-relative heights **−4, −8, and −12 metres**, reached by a continuous two-flight return stair. The staircase has actual slab openings, half-landings, guard rails, 1.6-metre flights, and standing headroom. Rooms connect through two-metre corridors rather than opening onto stair treads.

Twelve empty 6 × 5 metre room bays reserve the following program:

| Floor | Reserved spaces |
|---|---|
| B1 | Air filters, equipment store, workshop, entry control |
| B2 | Two sleeping rooms, kitchen/mess, wash/pantry |
| B3 | Raw water, clean water, hydroponics, mechanical |

All levels have walls, floors, ceilings, measured openings, temporary wayfinding signs, and inspection lighting. The three room-floor shells have **10.52 metres minimum sampled natural terrain cover**; the shallow entrance tunnel roof has **1.26 metres minimum sampled cover**. The upper stair-core roof is also checked against the original hillside. The exterior and interior were captured in the running renderer at 1920 × 1080.

## Game integration

- Existing player movement and height-aware floor queries support descent, ascent, and surface walking above the bunker.
- Floor/ceiling/wall/door shot queries distinguish underground space from terrain above it. Buried structures do not capture surface walkers.
- Infected can follow the connected stair route. Corpse support and ordinary player item placement use the underground floor instead of hillside height. Above-ground tree trunks cannot obstruct movement or drops below them.
- Shelter, room climate, and snow-particle masks include the bunker. Masks use the existing 16-volume shader budget and leave the open approach outside the sheltered volumes.
- Saves retain the player's underground level and local position, plus entrance-door state. The room-climate entry is appended so older saves keep their existing room indices.
- Structural boxes batch by material; only nearby relevant floor lights activate. Lighting is temporary inspection lighting, not a working generator system. This pass does not claim a measured frame-rate improvement.

## Verification

Automated coverage lives in `tests/test_southridge_bunker.gd` and `tests/test_southridge_bunker_world.gd`. It checks terrain cover, stair and corridor clearances, floor support, standing headroom, actual player traversal in both directions, infected descent, corpse support, drops on each floor, shelter, snow masks, shot obstruction, and save/reload. Hospital layout, road handling, corpse loot, and sprint regressions were also run. Logs and eight native captures are under `brave-and-cold/shots/military/bunker-*`.

Final results: bunker structure **19/19**, full-world bunker integration **14/14**, hospital layout **17/17**, hospital drive **7/7**, sprint endurance **10/10**, hospital/corpse integration **36/36**. Total **103 checks passed**. The full-world final log is `bunker-rough-world-final.log`; the native capture run completed all eight views.

## Deliberate limits for the next pass

This is an explorable structural rough-in, not a finished base. Equipment models, room furnishings, final military door treatment, refined entrance rock/snow blending, working filtration/water/hydroponics/power, loot, and story content remain for later. A concealed secondary escape and utility shafts should be designed with that equipment pass before treating this as a realistic occupied facility; the current first pass has one functional entrance. The labeled bays reserve space, not finished engineering layouts.

Geometry is original project-native procedural geometry, reusing existing project concrete/snow textures and the existing operable-door component. No generated concept images were substituted for playable world geometry.
