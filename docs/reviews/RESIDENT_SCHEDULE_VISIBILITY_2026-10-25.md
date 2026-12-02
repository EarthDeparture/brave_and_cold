# Resident schedule visibility correction

Base: `99c8af9`. This pass changes ordinary schedule deferral only. Opening pace, survival balance, map, assets and story deadlines are unchanged.

## Change

Ordinary transitions previously bypassed their observation checks after 18 game minutes. The timeout is removed: a transition waits while the resident is talking, while the visible resident is observed, or while the nearby destination is observed. Each update uses the current schedule block, so a delayed resident catches up without replaying missed activities.

This retains the existing visibility and occlusion rules, including the 120 m destination check. It does not add visible walks between workplaces and homes. Illness, infection, death and authored departures retain their existing priority over ordinary routines.

## Verification

Godot 4.7.2, headless, using the real world and building visibility checks:

- Schedule suite: **37 checks, zero failures**. Includes a watched departure beyond the old timeout, continued observation across another schedule block, catch-up to the current activity, a watched arrival destination, and conversation close while still watching.
- Town/save suite: **54 checks, zero failures**. Includes conversation interruption, illness, departure, transformation, permanent death, save restoration, legacy arrival safety and reserved supply collection.
- `git diff --check` passes.

The pre-fix run reproduced disappearing Sam after the timeout, relocation across the next block, and arrival into a watched destination. An additional conversation fixture initially placed its camera outside the rotated shop wall; its position was corrected in shop coordinates and its actual visibility is now asserted.

Final logs are local ignored files under `brave-and-cold/shots/`: `resident-visibility-after.log` and `resident-visibility-town.log`. Both runs retain existing certificate-store, Terrain3D deprecation and sound-board review JSON diagnostics. No GDScript errors occurred in the final runs. These checks establish schedule behavior, not human acceptance of the opening or a performance benchmark.

## Full-day player test

Use a fresh slot for the opening experience. Follow the normal assignment, make the town trip and prepare for the first night without trying to finish every optional stop. The fuller brief remains in [Opening quality playtest](../design/OPENING_QUALITY_PLAYTEST.md).

If convenient during the town visit, watch Lin around her day-one 12:00 lunch change or Rowan around his day-one 18:00 shift change. Continue watching beyond 20 game minutes. Ordinary scheduling should not make the resident jump or disappear. Close a conversation while keeping the resident in view too. Looking away from both the resident and the destination permits the current schedule to resume on a subsequent game-minute update.

For the opening assessment, note departure and return times, remaining food/water, stove fuel and wood, unclear instructions or landmarks, any collision snag, and what you wanted to do the following morning. Those observations should select the next small change.

Human full-day acceptance is pending the user's playtest.
