# Bunker room audit, first furnishing assets and retro corner

## Scope and sequence

The first new model is one reusable sealed industrial strip light. B1 Workshop is the pilot furnishing room,
with the approved military utility tables reused for its two benches. The same light and existing table
variants are then used in suitable dry rooms. The user's follow-up adds one reference-led retro computer
corner in B2 Sleeping A. This follow-up adds one small matched water-system asset set in the two B3 wet
rooms. Bunks, kitchen appliances, air filtration and grow beds remain reserved for their own asset passes;
none of the newly placed water equipment represents an operational utility.

The general floor plan, entrance, exterior dressing and road remain unchanged.

## Light fixture

`assets/furniture/bulkhead_strip/bulkhead_strip.glb`: original 1.20 m sealed olive housing, continuous gasket,
frosted diffuser, protective guard, mounting feet and fasteners. **668 triangles, four material surfaces**.
The existing utility-table steel texture gives the hardware a consistent project palette. The mounting
origin is the ceiling/wall contact plane. The portable GLB, manifest and Blender source are retained.

There are 23 ceiling/wall mounts, drawn in four shared mesh/material batches. Each room receives a fixture;
entry, corridors, floor landings and stair half-landings also receive properly mounted lights. This replaces
the floating temporary stair lamps. At most three interior shadow-casting lights activate near the player.
Fixture shot parts use per-mount broad-phase bounds; they also limit jumping head clearance. The CRT has
one separate, short-range, shadowless blue spill light that fades within four metres. This is an authored
render budget, not a measured frame-rate claim. Electrical power gameplay remains a later system.

## Room-by-room review

Each room has three native 1920 × 1080 views: opposite clear corners and its doorway. Baseline and final
sets preserve the audit, with additional close views of the computer and stair lighting. Camera corners
are checked against furniture walking footprints rather than placed inside a table.

| Level / room | Current treatment and review |
|---|---|
| B1 Air Filters | Mounted fixture, compact dry inspection bench. Main equipment and door approach stay clear. |
| B1 Equipment Store | Mounted fixture and reused barracks inspection table against the back wall. Reserve racks and aisles. |
| B1 Workshop | First worked room: back workbench and compact side bench, with a clear central working lane. Shots pass above and below table parts. |
| B1 Entry Control | Back-wall operator table; direct circulation from the corridor remains open. |
| B2 Sleeping A | Compact military table carries the reference-led PC corner. Remaining floor area is reserved for sleeping furniture. |
| B2 Sleeping B | Matching compact shared table, with the main room reserved for the later bunk asset. |
| B2 Kitchen / Mess | Reused long and compact prep tables. Future appliance/circulation zones remain available. |
| B2 Wash / Pantry | Mounted ambient fixture; no generic wooden wet-area counter inserted. |
| B3 Raw Water | Contained olive cistern, inlet pump, isolation handwheel and level tube against the rear wall. |
| B3 Clean Water | Separate two-stage filter skid and potable-water storage vessel against the rear wall; service aisle remains open. |
| B3 Hydroponics | Mounted service light only. No claim that it is a grow lamp or functioning cultivation system. |
| B3 Mechanical | Dry inspection bench; main equipment footprint reserved. |

The audit found and corrected dark unlit rooms, floating temporary light mounts, survey cameras intersecting
furniture footprints, hovering keyboard controls, and computer cables initially descending through the
tabletop. Light rectangles cast through open doorways are expected doorway projections, rather than
applied wall textures. Wet bays remain free of inappropriate timber worktops.

## B3 water-system fixture set

The raw and clean rooms now have distinct equipment rather than a duplicated tank prop. The raw room uses
an enamelled, strapped holding tank on a shallow containment tray, with a guarded level tube, vent, intake
line and serviceable handwheel. The clean room uses a low, open steel skid with separate sediment/carbon
vessels, analog gauges, isolation valves and a muted blue-grey outlet line, plus a separate potable storage
vessel with a level sight tube and sample/outlet valves. Each GLB has embedded shared materials, a fixed
triangle budget and visible-part shot boxes; the wall-side footprints leave the service aisle usable. The
props are decorative only: there is no collection, purification, power, consumption, refill or
infinite-resource gameplay behind them. No B2 computer, poster, speaker or audio source was edited.

## Retro computer corner

The original Blender model follows the user's photograph: deep tapered CRT enclosure, continuous moulded
bezel and curved glass, 104 individually modelled keycaps, printed legends, chunky multimedia case/palm
rest, blue controls, wired mouse, speakers, floor-standing tower and visible mains connection. Wires pass
over the rear table edge before descending. The tower sits on the floor between the desk legs. Its
reference photo and source hashes are retained in `assets/furniture/retro_pc/`.

The final desk set has **11,934 triangles and ten material surfaces**, with a 55-metre visibility limit.
New fixed furnishings include same-room, same-level save-position repair so an older save cannot strand
the player inside a newly placed bench.

The actual CS image in the supplied photo is sampled directly through the glass UVs, with subtle stationary
scan-line modulation. It is a decorative screen, not a playable or emulated CS executable. No render
viewport, video decoder, network client or extra game process is used.

The posters now use the exact original Half-Life and Half-Life: Counter-Strike promotional images supplied
by the user, with their original aspect ratios preserved. These replace the initial generated fan art.
`retro_pc/art_sources.json` records the attachment filenames and hashes. The old generation prompts are
retained only as superseded history; no generated wall artwork is used at runtime. No publisher
authorization is represented.

The user-supplied `C:/Users/parst/Development/dnb_theme.wav` is copied unchanged to
`assets/audio/music/bunker_dnb_theme.wav`. Its full 138.94-second stereo track loops at the original pitch
from one positional source between the computer speakers. A single source avoids phase-doubled playback.
Room walls muffle it, other bunker levels and the exterior are isolated, and the music-volume setting
controls it. The source uses the World audio bus so existing hearing effects remain consistent.
Godot imports it with QOA compression; the source WAV is preserved byte-for-byte.
`world/retro_computer_audio.gd` handles smooth proximity/occlusion changes at five queries per second.

## Door and gate audio

The synthetic tonal gate squeak is replaced by edited steel-door and latch recordings from the existing
Sonniss GDC 2026 library. Natural pitch is preserved. Paired doors now separate release/opening, closing
movement and final frame impact. Gate handling no longer doubles the release transient. Root-cellar
handling also uses the recorded clips at natural pitch. The final impact fires when the door completes
its closing animation. Source slices, processing, duration and hashes are in `recorded_doors.json`.

## Evidence and limits

Room captures: `brave-and-cold/shots/bunker-rooms/final/`; per-view positions are recorded in `views.json`.
There are 36 room views plus four computer and two stair inspections. Per-level review sheets make all
three angles of every room easy to compare. The audio review sequence is `door_mechanism_preview.wav`.
The focused water-room review is `brave-and-cold/shots/bunker-water-system/index.html`, with four native
1920 × 1080 in-game views of the new B3 fixtures.
Bunker structure, furnishing/asset/collision/audio and full-world traversal/save checks are retained in
the test suite, alongside the shared hospital door regression.

Initial furnishing validation: bunker structure **22/22**, furnishings/retro/lighting/audio/save repair **27/27**,
full-world bunker traversal and save/reload **16/16**, shared hospital operable doors **28/28**: **93 checks
passed**. Binary GLB/hash/geometry-budget, poster-hash and six recorded PCM-clip validation also passes;
the receipt is `shots/bunker-rooms/asset_validation.json`. No script or shader errors occurred in the
completed native room/detail captures. The local `shots/bunker-rooms/index.html` gallery groups the
36 room angles by level and includes the six detail views and audio preview.

The supplied promotional-art/music revision passes **33/33** furnishing, image-aspect and spatial-music
checks plus **18/18** full-world checks. These include actual listener entry into the computer room,
music-volume mute, loop/original pitch, wall muffling and vertical isolation. SHA-256 comparisons confirm
that both supplied promotional images and the source song were copied unchanged. The refreshed native
detail capture uses the supplied artwork and completed without script or shader errors.

The broader lookout route test still fails its six full-trail walking cases at the two distant trail
sections near X/Z **538/−420** and **518/−688**. Repeating it with bunker collision removed reproduces the
same failures. Its gate-motion, gate-audio loading, route geometry and contact-error cases pass. That
separate route problem is recorded rather than altering roads or the approved bunker layout here.
