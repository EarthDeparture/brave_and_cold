# Hillside Medical Centre and corpse inventory — 2026-11-27

The hospital architecture and circulation were rebuilt on 2026-11-28. See [the layout rebuild review](HILLSIDE_MEDICAL_LAYOUT_REBUILD.md) for the current floor plan, internal stairwell, exterior escape, foundation repair and save migration. The first-pass architecture description below is historical; corpse inventory behavior remains current.

## Playable first pass

Option C is at world X/Z **(-188.67, -200.67)**, on the lower switchbacks' wooded bench. It has two principal floors and a partial downhill service level in a 30 × 20 m footprint. The independent service spur chooses a road connection by distance and usable grade, rather than the nearest steep cut. The corrected driveway has an 8.2% maximum grade; see HOSPITAL_ROAD_AND_POPULATION_REPAIR.md for the road and lifecycle follow-up. The main entrance is uphill at the middle level; the service entrance is downhill.

Native procedural geometry supplies treatment rooms, wards, staff/storage rooms, a laundry/plant area, framed beds, sinks, cupboards, reception seating, six medical supply cabinets, two enclosed end stairs, stepped gable roofs, snow caps and entrance canopy. The player map includes a labelled landmark. Four authored civilian sleepers seed the building, including existing saves on first migration. They start in clear circulation space. Anonymous infected now follow the departure-based renewal rules in the follow-up review. Military origins remain confined to the airbase.

Medical supplies include bandages, antiseptic, antibiotics and fever tablets. Cabinets save their depleted contents. This POI does not refill the rare outbreak cure or replace the existing clinic's story role.

The building participates in player/infected movement, height-aware floors, bullet and sight occlusion, room climate, precipitation shelter, particle cover and interior fog handling. Static box geometry is batched by material into MultiMeshes, with distance culling; nearby collision and ray queries have broadphase rejection. Site clearing happens after forest RNG consumption, preserving distant forest identities. Streamed grass is excluded from the site and drive.

This is playable first-pass architecture. Entrances and internal doorways are open passages; there are no operable hospital doors, ambulance vehicle, bespoke medical machinery, roof-access gameplay or final environmental storytelling pass. No broad performance benchmark is claimed.

## Military appearance

Soldiers use original four-tone woodland camouflage on their jackets and trousers. The clothing mask uses the actual models' UV triangles for trousers, including dark cloth missed by the older hue-only recolour. Skin, boots and blood retain their separate appearance. Medics retain grey smocks with camouflage trousers for role recognition.

The same original field textile is used by lootable clothing icons and ground garments. Dropped garments share one camouflage texture/material with a second UV channel distinguishing textile from seams and hardware. UV layer names are normalized before mesh joining so the actual fabric coordinates survive export. Each remains a single surface capped at 2,200 triangles, with automatic LODs retained. No external camouflage artwork or new provider assets are used.

Pack carriers wear the upright military pack on a chest BoneAttachment3D, following animation and corpse pose. Recoverable pack ownership controls visibility: taking it removes the attachment while other corpse contents remain.

## One authoritative corpse inventory

Tab → Nearby now lists individual items from dead infected and named resident corpses within 2.6 m horizontally and 1.35 m vertically. Building occlusion blocks access through walls; the vertical limit blocks looting from another floor. Entries have a “body” suffix and use existing item icons.

CorpseLootItem nodes are invisible references owned by the body. They never join the loose pickup group and are never saved as separate ground items. Both Tab transfers and hold-E quick loot mutate the same corpse dictionary, avoiding duplicate loot between interaction paths.

Right-click a corpse backpack → **Equip from body**, or drag it to the back slot. A full 24-stack pack can upgrade directly to 48 slots without first needing a spare slot. Weight and projected capacity are checked before mutation. Hold-E handles the pack first and equips it when upgrading, then transfers the rest using the existing overflow-drop behavior.

Partially looted anonymous corpses save their remaining contents in the existing corpse save collection; named residents keep them in resident history. Previously searched corpses remain empty. Pool activation clears the prior corpse dictionary. Medical stock and corpse loot remain depleted after reload.

## Verification

- Hospital/corpse integration: 30 checks, including actual infected ascent through both levels, all stair treads, civilian population, usable drive grade, wall/floor loot restrictions, full-pack Tab and hold-E upgrades, and partial-loot save/reload.
- Military world progression: 14 checks; military systems/integration compile: 34.
- Ground items: 426 checks; inventory thumbnails: 138; population reserve: 9.
- Field survival: 32 checks; player map/resolution layouts: 42.
- Python audits: all 138 icons and all 138 ground records, source hashes, framing and mesh budgets.
- Native 1920 × 1080 Quality/MSAA4/TAA captures reviewed under `brave-and-cold/shots/military/`: hospital exterior, uphill entrance, interior, military carrier, dropped equipment and corpse Nearby panel.

Godot checks use an isolated test profile and do not write the player's active save. Existing Terrain3D deprecation warnings and isolated-editor safe-save warnings are unrelated to these changes.
