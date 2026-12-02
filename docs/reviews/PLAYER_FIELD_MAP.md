# Player field map

M opens a north-up survey and pauses play. Escape/M returns to the previous view;
Tab returns to a suspended inventory or opens Gear. Mouse drag/arrows pan;
wheel/+/- zoom; click sets one destination; Fit valley and Find me recover orientation.
The destination is saved as optional world X/Z metres in `field_map.destination`.
Old saves require no migration. Malformed or out-of-bounds pins are ignored.

The background derives from the terrain pipeline's height, canopy and water rasters.
Roads, the lookout trail, named places and player position come from the current
world at open time. Printed places are visible without discovery; visited places
have filled green symbols. The map deliberately does not expose loot, enemies,
fuel, dynamic ice safety, secret locations or automatic routes. Destination distance
is straight-line distance. Both existing game modes retain position assistance.

Labels/symbols keep their screen size during zoom and scale with the window.
Nearby labels try alternate positions and suppress overlap. Bounds, contour
interval and terrain attribution ship in `data/field_map.json`; the image and
source hashes live in `assets/ui/map/manifest.json`.

The full-screen map stops simulation and disables the covered 3D viewport until
closed. It restores the prior pause, viewport, cursor, HUD, held model and inventory
state. OS quit confirmation can cover it and return to it. Dead/asleep/struggling
players and other modal owners cannot open it. Snowmobile controls and stored
suspension preload are cleared before pausing.

Regenerate with:

```powershell
& tools/terrain/.venv/Scripts/python.exe tools/terrain/generate_field_map.py
```

Verification:

- `tests/test_field_map.gd`: blank-scene coordinate/input/save/modal/layout checks.
  Add `-- capture` in a rendered run for screenshots at 1024×768 through 4K.
- `tests/visual/shot_field_map.gd`: build the real world, dispatch M/Tab/Escape,
  inspect real geometry and the world save snapshot, and capture the map.
- `tests/test_main_menu.gd`: menu and Controls regression coverage.
