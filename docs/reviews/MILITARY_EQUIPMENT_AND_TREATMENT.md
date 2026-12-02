# Military equipment and illness treatment

Military identity originates only inside the authored airbase frame (s 20–440,
d -25–180). The HQ compound has a 78% military share; other areas have 50%.
Medical-area military members include medics. Civilians remain in both mixes.
Existing population counts and AI are retained. Moving into or out of the area
never changes a person's assigned identity.

Population stores an origin-derived loot seed, outfit and backpack-carrier flag
alongside each virtual position. These travel through drift, horde movement,
unblocking, pooling, sleeper saves and world saves. Distant proxies use the same
identity for their wardrobe color without adding another crowd draw call.
Military corpses preserve their identity and searched state through saves.
Older saves without identity metadata infer it once from the loaded position;
their earlier origin cannot be reconstructed. Subsequent movement is persistent.

Military body searches have a 60% ammunition chance (2–7 rounds), 20% boot chance,
15% parka chance and 12% trouser chance. Approximately one in 17 soldiers carries
a visible, guaranteed recoverable backpack. Medics carry dressings and may carry
ordinary medicine. No body produces outbreak treatment. Searches use the stable
seed and remove the visible backpack; moving or reloading cannot reroll loot.

HQ stores have a separately saved field-equipment reserve containing one pack
and boots. The operating-room reserve has one outbreak treatment and fever
tablets. These new cache IDs are introduced once in older saves as well; empty
saved caches remain empty. Their visible objects use the actual new item meshes.
The ward chart identifies the countermeasure's location.

## Equipment and art

The military backpack increases capacity from 24 to 48 stack slots when equipped
in the back slot. It weighs 2.1 kg. Weight slowdown remains 30 kg, hard limit
45 kg. Spare packs do not add capacity. Unequipping, removing or dropping a pack
checks the resulting inventory before mutation. The pack grid retains six
columns and four visible rows, with wheel scrolling, a draggable scrollbar and
drag-edge scrolling. Actual stack indices drive selection and hit targets.

Military boots, parka and trousers use the existing clothing condition, repair
and weather-protection systems. The parka favors wind/water protection over the
down parka's insulation. A broken pack does not silently shrink capacity and
destroy access to contents. The backpack is excluded from thermal calculations.

Seven new icons and ground models extend the original Blender art recipes:
military_backpack, military_boots, military_parka, military_trousers,
fever_tablets, outbreak_treatment and restorative_broth. Inventory icons keep the
existing neutral matte lighting and transparent cutouts. Ground meshes retain
the shared one-surface, vertex-color and 2,250-triangle validation limit.
The ground pack rests on its back; an upright version is exported from the same
recipe for the infected's chest-bone attachment. Attachments are cosmetic, have
no physics bodies, cull at 50 m and do not add shadow casters. Existing soldier
and medic atlases and the existing infected rig/animations remain canonical.

## Illness

Ordinary wound infection and outbreak infection remain independent. Antibiotics
clear ordinary infection, including after fever onset. Reishi clears ordinary
infection before fever; later use now provides bounded relief instead of
rewinding its clock indefinitely.

Fever tablets provide four game hours of relief. Craftable restorative broth
provides two hours, food and hydration; it uses potato, carrot, reishi and clean
water in the existing 30-minute pot-cooking workflow. Relief halves symptom
health drain while active. Durations take the longer remaining window rather
than adding together. Infection onset, progression and terminal clocks still
advance fully, including during sleep. Untreated symptomatic infection still
blocks natural recovery. Relief is not immunity or an infection cure.

The fictional outbreak countermeasure treats infected-contact exposure and
clears transmitted outbreak infection, even during fever. It does not restore
health, remove bleeding, cure ordinary infection, revive the dead or prevent a
later bite. Treating suspected exposure consumes the dose too, avoiding a free
test of the hidden transmission roll. Unexposed players cannot waste a dose.
The UI reports controlled symptoms separately from the underlying causes.

A player carrying a dose can offer it to living, ill Rowan through conversation.
This consumes one dose, preserves his current health and finite stock, records
his treatment in resident history and prevents his scheduled outbreak death.
It cannot treat him after he becomes unresponsive, infected or dead.

## Verification

`test_military_progression.gd` covers capacity/removal, treatment clocks and item
consumption, origin/movement identity, authored mix and catalogue coverage.
`test_military_world.gd` exercises actual world saves, a moved military corpse,
one-time searches, finite reserves, 40-stack loadout restoration and Rowan's
treatment history. `tests/visual/shot_military_equipment.gd` captures uniforms,
the worn pack, both inventory pages and dropped gear in the native renderer.
Existing ground-item, inventory-icon, survival, field-survival and population
reserve checks cover integration. Python validators audit all 138 icons and
all 138 ground-presentation records and their hashes.
