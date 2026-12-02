# Underground bunker — concept and site study

2026-11-28. **Planning and generated mockups only. No bunker, terrain edits, road, spawns or gameplay systems have been added.**

## Recommendation

Choose **A, Lake Ridge**, near world X/Z **(-450, -380)**, on the wooded uphill side northeast of the northern fishing huts. Use a small recessed service portal and three buried levels, rather than a large concrete facade or a new surface compound. A's entrance is the strongest visual direction; B's utilitarian service-room organization is worth borrowing. The exact door position should remain a search area of roughly 30–50 m until a ground-level sightline and approach-path review.

The flat western shore was considered and rejected. Sampled western points sit only a few metres above the water and have little uphill cover. Burying three levels there would require a contrived artificial hill or a much more flood-prone lowland excavation. A uses the existing mountainside.

## Map and measurements

`bunker-site-study.png` plots the three provisional entrances, both fishing-hut groups, the existing outpost footprint, hospital, hamlet and main road. Terrain/road/water sources come from the repository, not an invented concept map. `site-survey.json` records a read-only headless survey of the assembled game world, including authored terrain grading. The source probe is `brave-and-cold/shots/military/probe_bunker_sites.gd` (development capture only).

| Option | World X/Z | Nearest fishing hut, straight line | Entrance above that hut's ice | Slope at entrance | Nearest main road |
|---|---|---:|---:|---:|---:|
| **A — Lake Ridge** | **-450, -380** | **231 m** | **33.4 m** | **21.9°** | **61 m** |
| B — North Saddle | -520, -620 | 407 m | 81.0 m | 26.5° | 158 m |
| C — South Ridge | 200, 250 | 690 m | 70.2 m | 27.3° | 292 m |

Distances are horizontal distances, not surveyed walking routes or travel times. The nearest outpost landmark is approximately 386 m from A, 272 m from B, and 988 m from C; these are landmark distances, not perimeter clearances.

For A, an illustrative 20 × 12 m room footprint, centred 25 m into the hill along its measured uphill direction, has about **6.3 m minimum sampled terrain cover over the B1 roof**. This uses a 5 × 5 sample grid with B1 floor 4 m below entrance and a 3 m-high room. It is a useful feasibility check, not continuous clearance certification or geotechnical evidence. The deepest floor at -12 m would still be roughly 21 m above nearby ice. This does not prove the absence of perched groundwater, fractured-rock seepage or drainage problems.

A is close enough to the road that concealment needs deliberate sightline design. Put the portal behind an existing rock shoulder, offset it from the visible trail, keep its lamp off initially, and use a thin maintenance path from the lakeside rather than a fresh cleared vehicle road. Check views from the fishing huts, road and uphill shoulder before locking the site. Vent noise, a half-buried pipe or an old maintenance clue can make it discoverable without a map pin or a glowing entrance.

B gives a stronger remote military-service-adit mood and deeper cover, but crowds the established airfield's exploration space. C gives a more independent southern-lake expedition but is substantially farther from the actual fishing huts; its flush hatch is also vulnerable to deep snow and would need more access/animation work.

## Three visual directions

- `A-lake-ridge.png`: restrained rock-collared service portal above the lake; preferred access and overall character.
- `B-north-saddle.png`: rockfall adit, more overtly utilitarian military machinery and room organization; useful interior reference even if the site is rejected.
- `C-south-ridge.png`: concealed shaft/hatch, strongest concealment and vertical isolation, but the least convenient primary access in snow.

All three are original built-in ImageGen outputs. Exact prompts are preserved in `prompts.json`; provenance/hashes are in `manifest.json`. They are concept illustrations. Their stair drawings, plan insets, occupancy labels and vent-spacing annotations are not approved construction dimensions. In particular, C's illustrated 60–80 m vent note does not follow from its 18 m floor plate and must not become a hardcoded dimension. The visible ventilation equipment and hatch are additional surface elements even where A's generated caption calls the door the only surface presence.

The look is a target for simplified in-game geometry: matte olive steel, grey concrete, faded utility markings, modest warm lamps and winter forest. The illustrations contain more incidental detail than the current renderer/assets; they should not set a mandate for photoreal materials or thousands of props.

## Proposed measured program

Keep the first shelter compact: **three underground occupied levels**, approximately **20 × 12 m gross footprint each**, designed for a former team of 12–16. That is about 720 m² gross before walls, stairs, shafts and circulation, not 720 m² of usable rooms. Capacity is architectural context, not a commitment to spawn sixteen NPCs.

| Level | Proposed floor below entrance | Rooms and role |
|---|---:|---|
| Surface entry | 0 m | Recessed door, drainage channel, dogleg airlock/access stair; no inhabited surface building. |
| B1 | -4 m | Entry control, air filtration/ventilation, equipment stores, small maintenance area. |
| B2 | -8 m | Separate bunk rooms, kitchen, mess, pantry, washroom; quieter than the plant floor. |
| B3 | -12 m | Raw-water collection, treatment and separate potable storage; hydroponics; separately enclosed generator/electrical/workshop. |

Use one protected main U stair, approximately 1.6 m clear flights and 2 m turning landings, plus a separate emergency stair/exit. Draw and check actual stair runs, doors and headroom before modeling. Keep a clear circulation route past every room and tank; the concept art's room fronts are not a substitute for a real corridor plan.

Provide a realistic water source and overflow route, drainage sumps with backup capacity, separated dirty/clean water equipment, and filtered ventilation distinct from generator exhaust. Do not place a giant unsupported underground open hall beneath a thin hillside roof. Surface intakes and exits must remain clear of snow; primary access should not rely on a ladder or a flush hatch that snow can bury.

## Gameplay and story constraints

The shelter should first be an interesting place to discover and explore, with evidence of its former occupants. A proposed local sequence is discovery, a readable maintenance problem, restoration of one utility, then access to a limited reward or a useful but costly base. Its specific story and relation to the existing airfield remain proposals, not established lore or a mandatory extension of the main collapse story.

Do not ship an effortless infinite-food/infinite-water safe house. Hydroponics should supplement scavenged food and require power, seeds, nutrients, water and growth time; a small greens room should not imply complete nutrition for sixteen people. Air and water equipment need service supplies, and a generator needs fuel. Depicting lamps and plants in restored condition is not a promise that everything works on discovery. Avoid permanently lethal air timers or an unreadable oxygen meter in the first pass; the existing survival loop should remain understandable.

Stock is finite and persistent. Military appearance/loot, zombie origin profiles, respawn rules and any outbreak-cure stock need explicit decisions rather than accidental inheritance from the airbase. First-pass room models and their utility gameplay should be scoped separately. Existing original bunk beds, utility tables, kitchen components, doors and storage can be reused where they fit, with new assets developed one at a time.

## Critical engine work before a full build

1. Validate an entrance and trail on actual terrain. Keep the main road intact; test sightlines from the lake/road and the location of a second exit.
2. Approve measured floor plans and a longitudinal section. Check corridor widths, all stair transitions, room doors, furniture clearance and independent escape routes before dressing.
3. Prototype a narrow sealed terrain entrance and one underground test room. Terrain3D is a heightfield: burying ordinary hospital-style geometry does not create an enterable cave. Use a tightly bounded terrain opening with a rock/concrete collar and a complete interior ceiling/wall shell. No broad terrain hole or missing mountain roof.
4. Give the underground volume height-aware floor/ceiling/shelter queries. Surface terrain above the player must not snap feet up to the mountainside, appear inside rooms, leak snow particles or permit looting/shooting between storeys. AI navigation must explicitly follow descending stairs and portals.
5. Save level/local position and safe entry anchors, along with door state, stock and utility state. X/Z alone cannot distinguish three underground floors. Verify reloads on stairs, in each room and near sealed doors before releasing a populated shelter.
6. Use room/floor visibility and light culling. Reuse shared materials, batch fixtures, keep shadow-casting lights sparse and avoid simulating every plant while distant. Keep an uninterrupted exit path if power fails. Benchmark the worst interior view on the existing reproducible performance workflow once it exists.

The best next step after visual feedback is the **measured plan and entry/terrain prototype**, not a fully furnished three-floor base. That prevents repeating the hospital's early stair, terrain and collision mistakes at a harder underground site.
