# Hospital entrances and sprint endurance — 2026-11-28

Follow-up: [apron, access and door contact](HOSPITAL_APRON_AND_ACCESS_REALISM.md) supersedes the player-obstruction behavior and separate terrace steps described below. The sprint balance remains current.

## Clear entrances

The two tall cabinets in the lower stores room now sit at X ±2.25 m rather than ±1 m, leaving the rear doorway and its approach clear. Medical supply cabinet `medical_5` moves to the laundry's front-left wall at local (-7.6, 0, 5.15), facing into the room. Its saved identity and depleted contents are preserved. This placement avoids the existing laundry machines as well as the door swing. Facade base trim is interrupted across the main/service openings instead of appearing as a timber bar across the threshold.

## Operable exterior doors

The main entrance, service entrance and all three exterior escape pairs now use `world/medical_door.gd`. The existing interaction system offers Open/Close at the moving handle. The interior doors remain static and held open.

Paired leaves rotate on their actual hinges over 0.65 seconds with eased motion. Their visual parts share material batches; movement and bullet queries transform into the same current leaf pose. Movement collision includes the glass; shot queries retain the modeled vision-panel opening. Frames and thresholds remain static. Existing local metal hinge/latch sounds supply quiet feedback.

Closing checks the swept area for the player and infected/corpses. If someone enters a moving leaf's path, the swing pauses and resumes when clear. Freed population entries are ignored before assigning a typed node, avoiding errors after despawn. Only moving doors process each frame; stationary doors stop processing and leaf geometry is not rebuilt during animation.

Each entrance independently saves open/closed, damage and broken state. Settled closed doors reload shut; interrupted swings reload open to avoid snapping a leaf through an occupant. Old saves default to the previous open appearance. Collision layout version 4 uses existing supported-position repair for older saves. Any open exterior door contributes to the existing building door-leak flag.

Chasing infected use a hospital-specific nearby-door breach hook. A broken pair loses leaf collision and visuals while retaining its frame, freeing the route rather than becoming an invulnerable barrier or swinging through the attacker. Breach damage persists. Other buildings retain their existing door behavior.

## Sprint balance

`Player.STAMINA_DRAIN` changes from 12 to 4.8 points per real second: **2.5 times the previous duration** under the same conditions. At full rested capacity, bare-ground sprint goes from approximately 8.3 to 20.8 seconds; deepest snow goes from approximately 5.4 to 13.4 seconds. Walking/rest regeneration, jumping costs, snow penalties, sprint speed and fatigue-based capacity are unchanged. Calories, hydration and long-term fatigue still apply.

## Verification

- Medical layout: 15 checks, including measured routes, floor/ceiling/terrain clearance, sign fit and door dimensions.
- Operable hospital integration: 25 checks covering all five aperture poses, cleared cabinets, both-side interaction reach/visibility, animation intermediate pose, occupied swing refusal/pause/resume, shot and movement blocking, persistence, supply depletion, corpse obstruction, actual infected breach integration and interrupted-swing saves.
- Player traversal: 4 checks, both directions on internal and exterior stairs.
- Hospital/corpse integration: 36 checks including infected stair traversal, legacy saves, stock depletion and partial corpse inventory.
- Sprint endurance: 10 checks, all six snow tiers, exhaustion timing, unchanged walking/rest recovery and fatigue capacity.
- Native quality captures: `shots/military/hospital-fixtures-door-{closed,half,open}.png` and `hospital-fixtures-service-clear.png`.

No FPS improvement is claimed. Dynamic doors batch their leaf parts by shared material, cull at 100 m and update instance transforms only during a swing. The rest of the hospital retains its existing static batches.
