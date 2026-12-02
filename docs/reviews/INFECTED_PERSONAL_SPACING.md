# Infected personal spacing

Implemented 2026-11-28. Scope: living infected movement and occupied materialization positions. No population caps, corpse timers, loot probabilities, story spawns, or save schema changes.

## Behavior

- Idle outdoor infected prefer 1.4 m centre-to-centre spacing; investigating infected prefer 1.2 m. These are soft comfort radii, not exclusion zones. Groups can still form naturally.
- Below 0.85 m outdoors, opening close body space takes priority over balanced comfort forces. This prevents a compressed cluster from cancelling its own steering. An exactly overlapping pair receives deterministic opposite directions, even if its appearance seed is identical.
- Idle infected turn and shuffle using the existing movement and animation pipeline. They retain their original wander/investigation destination. Slow snow still slows these steps; existing severe overlaps untangle gradually.
- Chasing infected receive no comfort steering. Their existing 0.62 m close separation remains, and a stopped melee attacker is not moved away from the player. No attack range, damage, awareness, hearing, or chase-speed changes.
- Indoor comfort radius is reduced to 0.68 m. Soft steering is suppressed on stairs; close corrections that leave stair support or change its height by over 0.35 m are rejected. Wall visibility and 0.75 m vertical separation prevent pressure through solid walls or between floors.
- Sleepers, dead/knocked/vaulting actors, hidden pooled nodes, and friendly residents are excluded. Feeding, hit reactions, and attack animations suppress comfort steering.
- Actual movement retains existing tree, building, road, and hospital collision resolution.

## Spawning and identities

An occupied awake spawn searches deterministic rings at 0.9, 1.8, and 2.7 m, with 16 candidates per ring. Clearance is at least 0.8 m from living actors at the same height. Candidates must pass building checks, terrain-height checks, and the short sampled route's wall/tree/height checks. The search consumes no gameplay random numbers. If every candidate is blocked, the original record is materialized and movement resolves its crowding rather than losing a population member.

Authored sleeper positions and distant scope promotions are not nudged. Appearance/loot profiles move with the spawn; renewal home and pre-spacing archetype are preserved. Existing saved clumps benefit from movement spacing without save migration.

## Cost and limits

A single immutable snapshot of eligible hostile actors is rebuilt per rendered frame. A 2 m spatial grid restricts each pressure query to nine nearby buckets. Both intermediate and distant active AI LODs participate. Pooled actor life IDs invalidate stale snapshot entries. There is no persistent actor registry to leak across pooling or world reloads.

Far virtual/proxy population remains data, rather than gaining full crowd AI. Occupancy checks run when it materializes. Local avoidance does not replace route planning: it does not promise perfect individual paths through a blocked doorway. Narrow entrances and pursuit may still compress a group, intentionally.

## Validation

- `test_infected_spacing.gd`: exact overlaps; chase clearance; walls; floors; dead/sleeping/knocked/vaulting/friendly/pooled exclusions; active AI LODs; one-frame snapshots and pooled life identity; spatial bucket comparisons; deterministic bounded spawn search.
- `test_infected_spacing_world.gd`: ten real animated v3 actors deliberately stacked on deep snow, actual movement/collision integration, chase progress and stopped attacks, overlapping military materialization with preserved loot/home, actual hospital floor separation. Optional `-- capture` writes before/after images.
- Regression coverage: population lifecycle and reserve, military progression, hospital/corpse loot, infected senses, population world save/restore lifecycle.

## Design references

[Reynolds: crowd path following](https://red3d.com/cwr/steer/CrowdPath.html) combines route following and local separation. [Epic: navigation avoidance](https://dev.epicgames.com/documentation/en-us/unreal-engine/using-avoidance-with-the-navigation-system-in-unreal-engine) documents the distinction between local agent avoidance and remaining within navigable space. Those principles inform the approach; this change does not claim to reproduce another survival game's unpublished implementation or introduce a new navigation engine.
