# NPC base (tools/blender/npc)

Every town NPC is the same universal body with a different definition. No new pipeline code per NPC.

```
defs/<id>.json  --gen_npc.py-->  brave-and-cold/assets/resident_presence/<id>.glb   (model)
                                 brave-and-cold/assets/resident_presence/manifest.json
                                 brave-and-cold/data/npc_roster.json                 (runtime: seed, pace, scale, idle)
```

## Add a new NPC
1. Copy a definition in `defs/` (closest outfit), change `id`, `role`, `runtime.seed` (unique), colours, face sliders.
2. Build: `blender -b --factory-startup --python tools/blender/npc/gen_npc.py -- render=shots/review/npc` (all NPCs -
   the manifest and roster are rewritten only on a full build; `only=<id>` is for quick looks and writes neither).
3. Look at `shots/review/npc/<id>_rest_*.png` and `<id>_reach_side.png`.
4. Godot: `--import`, then `tests/test_npc_roster.gd` (rig, joints, blink, eyes, soles, hands or mitts, budgets, exact
   bind, attack + standing / walking / crawler death deformation < 2.5x). It reads the manifest, so a new NPC is
   tested automatically.
5. Spawn it: `TownResident.initialize(owner, "<id>", route, saved)` takes its body from `NpcRoster.entry("<id>")`.
   Story behaviour (schedules, lines, where they live) is TownLife's job, not the body's.

## Definition fields
- `runtime`: `seed`, `walk_speed`, `pause_s`, `scale` (height; 0.94-1.06 is believable), `idle_arm`, `idle_elbow`,
  `breath` -> data/npc_roster.json.
- `body.girth`: torso volume scale (0.93 lean .. 1.12 heavy).
- `skin`: `tone` (sRGB), `flush` (cold cheeks / nose), `stubble`.
- `eyes.iris`: sRGB.
- `face`: sliders in cm, +out / wider: nose_length, nose_bridge, nose_width, brow, cheekbones, cheeks_hollow,
  jaw_width, chin, lips. Applied identically to the Basis + Blink keys (blink stays exact), masked off the eyes.
  Keep |value| <= 0.6.
- `tris`: Outer budget (whole NPC must stay <= 40k with Head 17.7k + Eyes 1.4k + Hands 7.6k).
- `frost`: snow on the shoulders (0 for indoor NPCs).
- `outfit`: list of wardrobe items, each `{"item": name, ...params}`. Needs a torso garment and `pants`.

## Wardrobe items (wardrobe.py)
parka, mackinaw, sweater, apron, scarf, toque, trapper_hat, hair (full / receding / tucked / short_under_hat),
beard (full / moustache), brows, pants, felt_cuffs, mitts, gloves.
Adding a garment: one function in `wardrobe.py` (volumes with `s.E / s.chain / s.ring / s.shell`, fabrics with
`s.add_fabric(tag, colour, pattern)`), register in `ITEMS`. Patterns: plain, quilt, plaid, knit, fur, hair, canvas,
denim, corduroy.

## Rules that are not optional (each cost a failed gate)
- Sleeves / cuffs / mitts: `part='arm'`. Hats, hair, brows, beards: head-rigid tags (`RIGID`) - separate mesh.
  Trousers / felt: the pants part. One shared union fused sleeve to hem (28x tear) and hair knot to hood (5x).
- Mitts are rigid on the wrist; gloves are a pushed copy of the real hands (finger frames keep working).
- New torso garments must keep the torso inside x +-0.20 at the arms (a 2.5 cm gap to the sleeve) or the parts touch.
- The hips / crotch / skirt weights are analytic (npc_core.bind); do not "fix" them with more smoothing.
