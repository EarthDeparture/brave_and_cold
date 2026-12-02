# Hospital road and population lifecycle repair

## Road scope and physical support

The previous hospital grading could overwrite the main road's bench, and its driveway used long straight box meshes. Its connection also crossed a second leg of the switchback. That approach was rejected.

The hospital now uses an independent, curved access ribbon connected to the adjacent road leg at a compatible elevation. Candidate connections are checked against other road segments. The drive uses the existing winter road material, metric texture coordinates, a 4.8 m travelled formation, shoulders, rounded corners, and a 16 m turning court at the uphill entrance. The service entrance and main entrance remain connected at their respective elevations. The spur uses packed-track snowmobile handling; the existing through-road handling stays unchanged.

The existing through-road route, lane geometry, road props, bridge logic, and general grading parameters are unchanged. Only the hospital-side snowbank is opened at the junction. A before/after comparison of the actual road meshes finds **15 changed vertices, all within 8.21 m of the junction**. All 29,535 retained terrain samples across the original road lanes and unrelated shoulders are identical.

The drive's maximum measured grade is **8.21%**, both on its rendered surface and through the snowmobile's production ground-support function. Terrain intrusion into the driving surface is **0.000 m** in that test. Main-road/drive merging, pedestrians, infected and the snowmobile use the same support geometry; the turning court is also walkable. Grading of the court cannot weaken the driveway's core formation where their feathered margins overlap.

These changes are confined to the hospital site, its spur and the local junction. The retained samples are released after construction to avoid keeping a large debug dictionary in memory.

## Hospital interior

Treatment rooms, upper wards, reception, staff/storage rooms and the downhill laundry/plant area now have distinct furnishings. Beds have legs, bedding and headboards; rooms have sinks, cupboard doors and handles; reception has seating and a counter; corridors have wall protection, room labels and ceiling fittings. The lower stair towers are enclosed and the flights have continuous handrails. Open room door leaves leave the navigation aisles clear.

The hospital reuses the project's clinic plaster and linoleum textures. Signs use the project font, have no oversized outlines and are single-sided so outside signs do not read backwards through windows. The hospital remains unpowered; the ceiling fittings do not add free artificial light. Room doors are fixed open leaves, not a new operable-door system. Medical stock remains finite and saved.

## Findings behind the spawn issue

- The normal active actor cap is **60**, with the existing small scope-promotion allowance. Dead actors already left this count during the half-second despawn pass. Raising that cap would not solve a depleted airfield.
- The old garrison was seeded once, and killed infected were never replaced.
- On-demand construction could register a node twice in the world list. Registration is now unique, and stale/duplicate entries are repaired during despawning.
- Active sleepers could be written to both the living and sleeper save collections. Sleepers now save once, and legacy duplicate records are skipped during restoration. Living positions also preserve their height.

## New anonymous-infected lifecycle

All durations below are **seconds of running gameplay**, not accelerated calendar time or time spent offline.

| Stage | Conditions |
| --- | --- |
| Release living cap slot | Dead actors leave `active` during the next half-second despawn pass. |
| Stop corpse simulation | After 30 seconds, settled corpse processing stops; loot and visuals remain available. |
| Remove an old corpse | At least 300 seconds old, and the player has stayed more than 120 m away for 120 continuous seconds. Recognizable visible corpses, including scoped views, are protected. |
| Prepare a replacement | At least 600 seconds since death, and the player has stayed more than 180 m from both its home and death site for 300 continuous seconds. |
| Materialize on return | The replacement first exists as virtual data/sleeper data. Existing distance, spawn-rate and active-cap rules govern creation of a real actor. |

Returning resets the relevant continuous absence timer. Cleanup is limited to four corpses per half-second pass; renewal is limited to two records per pass. Each population death schedules one replacement. A fresh identity/loot roll replaces the old person; corpse items are never copied into the replacement.

Corpses return to the existing actor pool up to its 60-node budget; excess eligible corpses are freed. Parked corpses leave the body/noise/hostile registrations, drop their visible backpack attachment, and discard their Nearby item-reference children. Reactivation resets corpse metadata. Loot already dropped on the ground remains an independent pickup.

Home positions and original sleeper roles persist through population movement. Renewed military infected require a valid military origin; hospital sleepers remain civilian. Named story residents are excluded from renewal. The rare outbreak-treatment cache and other supply containers do not refill.

Renewal records, corpse absence time and the corpse-to-renewal identifier save together, preventing duplicate renewals or timer resets on reload. Older saves with an already depleted airfield receive a finite, delayed recovery toward 16 garrison members; subsequent saves retain the lifecycle data so migration is not repeated.

## Verification

- `test_medical_drive.gd`: standalone real-terrain/road mesh comparison and production snowmobile support checks.
- `test_hospital_and_corpses.gd`: full-world route grades, ground support, stair pursuit, shelter, finite supplies and corpse-loot persistence.
- `test_population_lifecycle.gd`: cap release, cleanup limits, visible-body protection, timer restoration, pool reset, single sleeper serialization, and **100 repeated kill/leave/renew/return cycles without new actor allocations or corpse accumulation**.
- `test_population_world_lifecycle.gd`: actual military death, save/reload, cleanup, pool reuse, re-entry, and depleted legacy-garrison recovery.
- Existing military progression/world, population reserve, ground items, field survival, field map, road detail and snowmobile airborne/ice regressions were checked.
- Native 1920 × 1080 Quality/MSAA4/TAA review captures are under `brave-and-cold/shots/military/repair-*.png`, covering the junction, approach, turning court and hospital interior.

Tests use an isolated profile and do not overwrite the active player save. This verification does not claim a broad GPU performance benchmark or a full manual playthrough.
