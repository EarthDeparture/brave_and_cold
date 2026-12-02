class_name Inventory
extends RefCounted
## Minimal inventory: stackable items + one body clothing slot that drives BodyTemperature insulation.

const ITEMS := {
	"military_backpack": {"name": "Military Backpack", "kind": "clothing", "stack": 1, "slot": "back", "weight": 2.1, "desc": "Weathered field rucksack. Equipping it increases pack space from 24 to 48 stacks. Weight limits still apply."},
	"military_boots": {"name": "Military Winter Boots", "kind": "clothing", "stack": 1, "slot": "feet", "weight": 1.1, "warmth": 0.14, "windproof": 0.17, "waterproof": 0.22, "desc": "Insulated service boots with thick soles and weather-resistant uppers."},
	"military_parka": {"name": "Military Winter Parka", "kind": "clothing", "stack": 1, "slot": "jacket", "weight": 2.0, "warmth": 0.82, "windproof": 0.86, "waterproof": 0.72, "desc": "Faded winter camouflage. Strong wind and rain protection; less insulation than a down parka."},
	"military_trousers": {"name": "Military Winter Trousers", "kind": "clothing", "stack": 1, "slot": "legs", "weight": 1.1, "warmth": 0.14, "windproof": 0.18, "waterproof": 0.16, "desc": "Reinforced winter field trousers with practical cargo pockets."},
	"fever_tablets": {"name": "Fever Tablets", "kind": "med", "stack": 4, "weight": 0.025, "desc": "Generic acetaminophen. Controls fever symptoms for four game hours. Does not cure infection."},
	"outbreak_treatment": {"name": "Outbreak Treatment", "kind": "med", "stack": 1, "weight": 0.3, "desc": "Scarce field countermeasure. Clears transmitted outbreak infection, even after fever begins. Restores no blood or health; does not treat ordinary wounds or grant immunity."},
	"restorative_broth": {"name": "Restorative Broth", "kind": "food", "stack": 2, "weight": 0.5, "shelf_h": 24, "kcal": 350.0, "water": 25.0, "hot_min": 30.0, "desc": "Potato, carrot and reishi in a nourishing broth. Controls fever symptoms for two game hours; underlying infection remains."},

	"venison_dried": {"shelf_h":240.0,"name":"Dried Venison","kind":"food","stack":4,"kcal":900.0,"weight":0.3,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},
	"wolf_meat_dried": {"shelf_h":240.0,"name":"Dried Wolf Meat","kind":"food","stack":4,"kcal":650.0,"weight":0.25,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},
	"bear_meat_dried": {"shelf_h":240.0,"name":"Dried Bear Meat","kind":"food","stack":4,"kcal":800.0,"weight":0.325,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},
	"trout_dried": {"shelf_h":240.0,"name":"Dried Trout","kind":"food","stack":4,"kcal":600.0,"weight":0.225,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},
	"whitefish_dried": {"shelf_h":240.0,"name":"Dried Whitefish","kind":"food","stack":4,"kcal":520.0,"weight":0.19,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},
	"pike_dried": {"shelf_h":240.0,"name":"Dried Pike","kind":"food","stack":4,"kcal":1000.0,"weight":0.6,"desc":"Stove-dried strips. Same energy as the cooked portion, half its weight. Ten-day shelf life when fresh; existing spoilage is retained."},

	"dc_fuse":{"name":"Matched DC Fuse","kind":"misc","stack":4,"desc":"One correctly rated spare for the compound solar circuit. Fit only to a diagnosed open fuse with your service kit."},
	"sealed_connector":{"name":"Sealed Connector Pair","kind":"misc","stack":2,"desc":"Matched weather-sealed plugs for the optional winter controller refit. Issued with the crew-cache fuse."},
	"dc_cable":{"name":"Recovered DC Cable","kind":"misc","stack":1,"desc":"Tested lead recovered once from the isolated crew spur. Repairs a damaged solar cable, or fits the winter controller."},
	"winter_controller":{"name":"Winter Charge Controller","kind":"misc","stack":1,"desc":"Matched replacement from North Ridge Supply. Fit at the compound array with recovered cable, sealed connectors and your service kit. More efficient conversion; does not fill the battery."},
	"whetstone":{"name":"Whetstone","kind":"tool","stack":1,"desc":"Hone an axe or knife at the lookout desk. Each session uses a rag and 8% stone condition."},
	"sewing_kit":{"name":"Sewing Kit","kind":"tool","stack":1,"desc":"Mend clothing at the lookout desk with two rags and cordage. Thread and needle supply wears down."},
	"clean_water": {"name":"Drinking Water • 0.5 L","kind":"drink","stack":4,"desc":"Boiled water. Drink +25% hydration; keeps its empty bottle."},
	"empty_bottle": {"name":"Empty Bottle • 0.5 L","kind":"misc","stack":4,"desc":"Reusable water container. Bring it and a snow portion to the lookout kettle."},
	"snow_portion": {"name":"Clean Snow Portion","kind":"misc","stack":4,"desc":"Gathered snow for 0.5 L of water. Boil it before drinking."},
	"service_kit": {"name":"Insulated Service Kit","kind":"tool","stack":1,"desc":"Meters, insulated tools and a lockout kit for the North Ridge relay assignment."},
	"power_relay": {"name":"Transfer Relay","kind":"misc","stack":1,"desc":"Reserved replacement for the lookout transfer cabinet. Install with your service kit."},
	"wood": {"name": "Firewood", "kind": "fuel", "stack": 4, "desc": "Split firewood. Fuels a stove or campfire (40 min per log at a campfire). Gear > Craft: hatchet one firewood into two planks."},
	"stick": {"name": "Sticks", "kind": "fuel", "stack": 8, "desc": "Dry branches. Kindling for fires; useful for crafting."},
	"thatch": {"name": "Dry Grass", "kind": "misc", "stack": 10, "desc": "Bundle of dry grass. Tinder and thatch."},
	"reed": {"name": "Cattail Reeds", "kind": "misc", "stack": 10, "desc": "Tough reed stalks. Future: cordage, torches."},
	"tinder": {"name": "Tinder", "kind": "misc", "stack": 10, "desc": "Dry lichen or a grass nest. Catches a spark from a bow drill."},
	"cordage": {"name": "Cordage", "kind": "misc", "stack": 10, "desc": "Twisted line. Binds, lashes and strings a bow drill."},
	"kindling": {"name": "Kindling", "kind": "fuel", "stack": 8, "desc": "Shaved sticks packed with dry grass. Two kindling plus one log start a campfire."},
	"bow_drill": {"name": "Bow Drill", "kind": "tool", "stack": 1, "desc": "Friction fire set. Lights a campfire without matches: needs tinder, can fail."},
	"jerky": {"name": "Venison Jerky", "kind": "food", "stack": 6, "kcal": 500.0, "desc": "Dried strips. Light and calorie dense."},
	"matches": {"name": "Matches", "kind": "misc", "stack": 10, "desc": "Wooden matches. One is used up to light a fire."},
	"flare": {"name": "Road Flare", "kind": "tool", "stack": 3, "desc": "Burns red for 60 seconds. Predators keep well away from it."},
	"axe": {"name": "Hatchet", "kind": "tool", "stack": 1, "desc": "Melee weapon. Loud. Zombies take two good hits."},
	"rifle": {"name": "Hunting Rifle", "kind": "weapon", "stack": 1, "desc": "Bolt-action hunting rifle. Loud: everything for a kilometre hears it."},
	"timber_bolt_carbine": {"name": "Timber Scout Carbine", "kind": "weapon", "stack": 1, "weight": 3.6, "desc": "Short camo-dipped bolt carbine with a forward 2x scout scope. Quick to the shoulder; five rounds. Loud: everything for a kilometre hears it."},
	"ranger_box_rifle": {"name": "Ranger Hunting Rifle", "kind": "weapon", "stack": 1, "weight": 3.6, "desc": "Walnut bolt-action deer rifle under a 4x scope. Four heavy rounds; the hunter's choice. Loud: everything for a kilometre hears it."},
	"frontier_vented_rifle": {"name": "Frontier Semi Carbine", "kind": "weapon", "stack": 1, "weight": 3.9, "desc": "SKS-type self-loader in red hardwood with a red-dot tube on the cover rail. Five rounds, quick follow-ups. Loud: everything for a kilometre hears it."},
	"ridge_scout_rifle": {"name": "Ridge Varmint Rifle", "kind": "weapon", "stack": 1, "weight": 4.8, "desc": "Heavy stainless barrel in grey laminate under a 3-9x scope with holdover marks. Threaded muzzle; no iron sights. Loud: everything for a kilometre hears it."},
	"brush_lever_rifle": {"name": "Brush Lever Carbine", "kind": "weapon", "stack": 1, "weight": 3.3, "desc": "Walnut lever carbine with a tube magazine and buckhorn sights. Six rounds fed one at a time. Loud: everything for a kilometre hears it."},
	"north_service_rifle": {"name": "North Service Rifle", "kind": "weapon", "stack": 1, "weight": 4.1, "desc": "Surplus military bolt rifle in old birch. Ten rounds, a fast bolt and an aperture sight; takes a clamp-on scout mount. Loud: everything for a kilometre hears it."},
	"compact_patrol_rifle": {"name": "Compact Rimfire Carbine", "kind": "weapon", "stack": 1, "weight": 2.5, "desc": "Light .22 rimfire carbine with a micro reflex sight and a barrel-clamp light. Ten quiet rounds, weak hits: aim for the head."},
	"reflex_micro": {"name": "Micro Reflex Sight", "kind": "attachment", "stack": 1, "weight": 0.12, "desc": "Small open red-dot sight on a rail clamp. Fits rifles with a scope rail."},
	"reddot_tube": {"name": "Red-Dot Tube Sight", "kind": "attachment", "stack": 1, "weight": 0.21, "desc": "One-inch red-dot tube on a riser. Fits rifles with a scope rail."},
	"scope_4x": {"name": "4x Hunting Scope", "kind": "attachment", "stack": 1, "weight": 0.40, "desc": "Fixed 4x hunting scope on rings. Fits rifles with a scope rail."},
	"light_clamp": {"name": "Barrel-Clamp Hunting Light", "kind": "attachment", "stack": 1, "weight": 0.18, "desc": "Night hunting light that clamps to a rifle barrel. Lights 30 m ahead, and shows you to everything else."},
	"light_taped": {"name": "Taped Flashlight", "kind": "attachment", "stack": 1, "weight": 0.32, "desc": "A household flashlight taped to a barrel. Fits anything; dimmer, wider, a little off the bore."},
	"cell_batteries": {"name": "Batteries", "kind": "misc", "stack": 8, "weight": 0.05, "desc": "A pair of AA cells. Refill a weapon light (hold it to your body first in deep cold)."},
	"expedition_rifle": {"name": "Expedition Magnum", "kind": "weapon", "stack": 1, "weight": 4.2, "desc": "Black synthetic magnum with a ported brake and a 4-12x scope. Four devastating rounds. Loud: everything for a kilometre hears it."},
	"scope_3_9x": {"name": "3-9x Variable Scope", "kind": "attachment", "stack": 1, "weight": 0.48, "desc": "3-9x40 hunting scope with holdover marks. Needs a rail or scope bases; a screwdriver to fit."},
	"scope_4_12x": {"name": "4-12x Long-Range Scope", "kind": "attachment", "stack": 1, "weight": 0.62, "desc": "4-12x50 on high rings. Fits drilled scope bases only; a screwdriver to fit."},
	"scope_scout_2x": {"name": "2x Scout Scope", "kind": "attachment", "stack": 1, "weight": 0.28, "desc": "Long-eye-relief 2x for a forward scout rail. Both eyes open."},
	"scout_mount_clamp": {"name": "Clamp-On Scout Mount", "kind": "attachment", "stack": 1, "weight": 0.16, "desc": "Short rail that clamps over a surplus barrel. Lets the service rifle take a scout scope or a red dot."},
	"muzzle_moderator": {"name": "Sound Moderator", "kind": "attachment", "stack": 1, "weight": 0.30, "desc": "Factory moderator for a threaded muzzle. Takes the crack off a .22; a big rifle is still loud."},
	"flashlight": {"name": "Flashlight", "kind": "tool", "stack": 1, "weight": 0.25, "desc": "Two-cell household flashlight. [L] with the rifle lowered. Tape it to a barrel in Craft."},
	"duct_tape": {"name": "Duct Tape", "kind": "misc", "stack": 3, "weight": 0.15, "desc": "Half a roll of grey tape. Holds a flashlight to a barrel, more or less."},
	"screwdriver": {"name": "Screwdriver Set", "kind": "tool", "stack": 1, "weight": 0.2, "desc": "Small drivers and hex keys. Needed to fit scope rings and mounts away from a workbench."},
	"service_9": {"name": "North Ridge Service 9", "kind": "weapon", "stack": 1, "weight": 0.8, "desc": "A 9 mm sidearm with raised iron sights and a threaded muzzle. Ten-round magazine."},
	"ammo_9mm": {"name": "9 mm Pistol Rounds", "kind": "ammo", "stack": 25, "weight": 0.012, "desc": "Subsonic 9 mm cartridges for the Service 9."},
	"service_9_suppressor": {"name": "Service 9 Suppressor", "kind": "attachment", "stack": 1, "weight": 0.24, "desc": "Fits the North Ridge Service 9. Reduces the firing report."},
	"north_ridge_357": {"name": "North Ridge .357 Revolver", "kind": "weapon", "stack": 1, "weight": 1.09, "desc": "Brushed stainless steel and a textured rubber grip. Six-shot swing-out cylinder, fixed fittings, and a heavy report."},
	"ammo_357": {"name": ".357 Magnum Rounds", "kind": "ammo", "stack": 18, "weight": 0.018, "desc": "Rimmed magnum cartridges for the North Ridge revolver."},
	"ammo": {"name": "Rifle Rounds", "kind": "ammo", "stack": 10, "desc": "Soft-point hunting rounds."},
	"beans": {"name": "Canned Beans", "kind": "food", "stack": 4, "kcal": 650.0, "desc": "Tinned beans. Safe to eat cold."},
	"venison_raw": {"shelf_h": 30.0, "name": "Raw Venison", "kind": "food", "stack": 4, "kcal": 900.0, "raw": true, "cooked": "venison_cooked", "desc": "Uncooked portion. Cook before eating; cooking removes water without adding calories."},
	"venison_cooked": {"shelf_h": 72.0, "name": "Cooked Venison", "kind": "food", "stack": 4, "kcal": 900.0, "desc": "Seared venison steak."},
	"tackle": {"name": "Fishing Tackle", "kind": "tool", "stack": 1, "desc": "Line, hook and lure. Fish through a hole in the ice. Wears with use."},
	"trout_raw": {"shelf_h": 24.0, "name": "Raw Trout", "kind": "food", "stack": 4, "kcal": 600.0, "raw": true, "cooked": "trout_cooked", "desc": "Fresh lake trout. Cook it."},
	"trout_cooked": {"shelf_h": 60.0, "name": "Cooked Trout", "kind": "food", "stack": 4, "kcal": 600.0, "desc": "Flaky, fatty trout."},
	"whitefish_raw": {"shelf_h": 24.0, "name": "Raw Whitefish", "kind": "food", "stack": 4, "kcal": 520.0, "raw": true, "cooked": "whitefish_cooked", "desc": "Lean lake whitefish. Cook it."},
	"whitefish_cooked": {"shelf_h": 60.0, "name": "Cooked Whitefish", "kind": "food", "stack": 4, "kcal": 520.0, "desc": "Mild, filling whitefish."},
	"pike_raw": {"shelf_h": 24.0, "name": "Raw Pike", "kind": "food", "stack": 2, "kcal": 1000.0, "raw": true, "cooked": "pike_cooked", "desc": "A big, bony pike. Cook it."},
	"pike_cooked": {"shelf_h": 60.0, "name": "Cooked Pike", "kind": "food", "stack": 2, "kcal": 1000.0, "desc": "A whole pike, roasted. A real meal."},
	"hammer": {"name": "Hammer", "kind": "tool", "stack": 1, "desc": "Claw hammer. Needed to board up windows and doors. Wears a little with every board (about six fully boarded houses) and breaks at 0%. Loud."},
	"cooking_pot": {"name": "Cooking Pot", "kind": "tool", "stack": 1, "desc": "Dented steel pot. Sits on a lit stove or campfire for teas and stews, and stays there until you collect."},
	"rose_hips": {"name": "Rose Hips", "kind": "misc", "stack": 12, "desc": "Wild rose fruit frozen on the cane. Two steep a cup of rose hip tea."},
	"reishi": {"name": "Reishi Mushroom", "kind": "misc", "stack": 6, "desc": "Lacquered bracket fungus cut from birch stumps. Its bitter tea fights early wound infection."},
	"birch_bark": {"name": "Birch Bark", "kind": "misc", "stack": 12, "desc": "Papery bark peeled from fallen birch. Two make a tea that eases aches."},
	"tea_rose_hip": {"name": "Rose Hip Tea", "kind": "food", "stack": 2, "kcal": 40.0, "water": 12.5, "hot_min": 40.0, "heal": 3.0, "desc": "Tart and hot. Warms you from the inside for a while."},
	"tea_birch": {"name": "Birch Bark Tea", "kind": "food", "stack": 2, "kcal": 10.0, "water": 12.5, "hot_min": 40.0, "heal": 8.0, "desc": "Woody and bitter. Eases aches: restores a little condition, and warms you."},
	"tea_reishi": {"name": "Reishi Tea", "kind": "food", "stack": 2, "kcal": 10.0, "water": 12.5, "hot_min": 30.0, "cure": "reishi", "desc": "Earthy, bitter. Clears a wound infection before fever sets in and only slows it after. Useless against the outbreak."},
	"meat_stew": {"shelf_h": 48.0, "name": "Meat Stew", "kind": "food", "stack": 2, "kcal": 1100.0, "water": 20.0, "hot_min": 60.0, "desc": "Meat simmered down in a pot of water. More filling than a steak, and hot."},
	"fish_stew": {"shelf_h": 40.0, "name": "Fish Stew", "kind": "food", "stack": 2, "kcal": 800.0, "water": 20.0, "hot_min": 60.0, "desc": "Fish boiled to a thin, hot chowder."},
	"potato": {"name": "Potato", "kind": "food", "stack": 8, "kcal": 110.0, "desc": "Greenhouse potato. Better in a stew; plant one to grow more."},
	"carrot": {"name": "Carrot", "kind": "food", "stack": 8, "kcal": 45.0, "desc": "Small, sweet, grown under poly in deep winter."},
	"kale": {"name": "Kale", "kind": "food", "stack": 8, "kcal": 35.0, "desc": "Tough winter greens. Fills a soup."},
	"carrot_seeds": {"name": "Carrot Seeds", "kind": "misc", "stack": 12, "desc": "Paper packet; one pinch sows a greenhouse plot."},
	"shallot": {"name": "Shallot", "kind": "food", "stack": 12, "kcal": 20.0, "desc": "Greenhouse shallot. Plant one bulb and a cluster of five grows around it."},
	"beet": {"name": "Beet", "kind": "food", "stack": 8, "kcal": 45.0, "desc": "Dark red winter beet. Borscht wants one."},
	"radish": {"name": "Radish", "kind": "food", "stack": 12, "kcal": 8.0, "desc": "Fast, peppery, almost no energy. Leave one to flower for seed."},
	"beet_seeds": {"name": "Beet Seeds", "kind": "misc", "stack": 12, "desc": "Paper packet. Beets set seed only in their second year, so the packet is all there is."},
	"radish_seeds": {"name": "Radish Seeds", "kind": "misc", "stack": 12, "desc": "Paper packet. Radishes left in the bed bolt and set seed: the one seed you can save."},
	"compost": {"name": "Compost", "kind": "misc", "stack": 6, "weight": 1.0, "desc": "Rotted down in the greenhouse bin. Worked into a plot: the crop grows faster and gives one more."},
	"gas_can": {"name": "Fuel Can • 5 L gasoline", "kind": "misc", "stack": 2, "weight": 4.3, "desc": "A red jerry can, full. Fuels a snowmobile or the Southridge bunker’s backup generator. Heavy: plan the carry."},
	"gas_can_empty": {"name": "Fuel Can (empty)", "kind": "misc", "stack": 2, "weight": 0.7, "desc": "Fill it at a drum, a tank valve, or siphon a wreck with a hose."},
	"siphon_hose": {"name": "Siphon Hose", "kind": "tool", "stack": 1, "weight": 0.4, "desc": "Two metres of clear tube. Draws the last litres out of an abandoned car's tank."},
	"lamp_oil": {"name": "Lamp Oil", "kind": "misc", "stack": 4, "weight": 0.45, "desc": "Half a litre of lantern fuel, about ten hours of light."},
	"borscht": {"shelf_h": 36.0, "name": "Borscht", "kind": "food", "stack": 2, "kcal": 700.0, "water": 25.0, "hot_min": 60.0, "desc": "Beet, potato and shallot soup, sour and red. Warms to the toes."},
	"kale_seeds": {"name": "Kale Seeds", "kind": "misc", "stack": 12, "desc": "Paper packet; one pinch sows a greenhouse plot."},
	"garden_stew": {"shelf_h": 48.0, "name": "Garden Stew", "kind": "food", "stack": 2, "kcal": 1500.0, "water": 20.0, "hot_min": 75.0, "desc": "Meat, potato and carrot, simmered. The best meal there is out here."},
	"veg_soup": {"shelf_h": 36.0, "name": "Vegetable Soup", "kind": "food", "stack": 2, "kcal": 450.0, "water": 25.0, "hot_min": 60.0, "desc": "Potato, carrot and kale in a thin hot broth."},
	"rabbit": {"name": "Rabbit Carcass", "kind": "misc", "stack": 4, "weight": 1.2, "desc": "A snowshoe hare, whole. Skin and gut it with a knife."},
	"rabbit_raw": {"shelf_h": 24.0, "name": "Raw Rabbit", "kind": "food", "stack": 4, "kcal": 450.0, "weight": 0.35, "raw": true, "cooked": "rabbit_cooked", "desc": "Lean rabbit meat. Cook it."},
	"rabbit_cooked": {"shelf_h": 60.0, "name": "Cooked Rabbit", "kind": "food", "stack": 4, "kcal": 450.0, "weight": 0.3, "desc": "Roast hare. Lean but welcome."},
	"rabbit_dried": {"shelf_h": 240.0, "name": "Dried Rabbit", "kind": "food", "stack": 4, "kcal": 450.0, "weight": 0.15, "desc": "Stove-dried strips of hare."},
	"bandage": {"name": "Bandage", "kind": "med", "stack": 6, "desc": "Stops bleeding. Recovery needs >900 kcal and >45% water."},
	"antiseptic": {"name": "Antiseptic", "kind": "med", "stack": 3, "desc": "Disinfectant. Clean recent wounds within two hours. Outbreak risk is separate."},
	"antibiotics": {"name": "Antibiotics", "kind": "med", "stack": 2, "desc": "A full course. Treats ordinary wound infection. Cannot cure outbreak transmission."},
	"nails": {"name": "Nails", "kind": "misc", "stack": 50, "desc": "Box of nails. One per board."},
	"plank": {"name": "Plank", "kind": "misc", "stack": 8, "desc": "Rough plank. Board windows from the inside (4 per window)."},
	"rag": {"name": "Rags", "kind": "misc", "stack": 10, "desc": "Cloth strips. Two make a curtain that hides your light and your silhouette."},
	"knife": {"name": "Hunting Knife", "kind": "tool", "stack": 1, "desc": "Sharp skinning knife. Needed to skin, gut and fully butcher animals."},
	"wolf_meat_raw": {"shelf_h": 30.0, "name": "Raw Wolf Meat", "kind": "food", "stack": 4, "kcal": 650.0, "raw": true, "cooked": "wolf_meat_cooked", "desc": "Gamey, lean. Cook it."},
	"wolf_meat_cooked": {"shelf_h": 72.0, "name": "Cooked Wolf Meat", "kind": "food", "stack": 4, "kcal": 650.0, "desc": "Tough but filling."},
	"bear_meat_raw": {"shelf_h": 30.0, "name": "Raw Bear Meat", "kind": "food", "stack": 4, "kcal": 800.0, "raw": true, "cooked": "bear_meat_cooked", "desc": "Rich, fatty meat. Cook it."},
	"bear_meat_cooked": {"shelf_h": 72.0, "name": "Cooked Bear Meat", "kind": "food", "stack": 4, "kcal": 800.0, "desc": "Fatty and calorie dense."},
	"fat": {"name": "Animal Fat", "kind": "misc", "stack": 4, "desc": "Rendered fat. Future: candles, waterproofing, tinder."},
	"gut": {"name": "Gut", "kind": "misc", "stack": 4, "desc": "Cleaned animal gut. Future: cordage, sewing."},
	"deer_hide": {"name": "Deer Hide", "kind": "misc", "stack": 2, "desc": "Raw hide. Cure it by a fire, then sew it into clothing."},
	"wolf_pelt": {"name": "Wolf Pelt", "kind": "misc", "stack": 2, "desc": "Thick grey fur. Cure it by a fire, then sew it into warm clothing."},
	"bear_pelt": {"name": "Bear Pelt", "kind": "misc", "stack": 1, "desc": "Huge heavy pelt. Cure it by a fire: the warmest coat there is."},
	"cured_hide": {"name": "Cured Hide", "kind": "misc", "stack": 4, "desc": "Scraped and smoked deer leather. Sews into hats, mitts, boots and leggings."},
	"wolf_fur": {"name": "Wolf Fur", "kind": "misc", "stack": 2, "desc": "Cured wolf pelt. Warm, thick fur for hats and mitts."},
	"bear_fur": {"name": "Bear Fur", "kind": "misc", "stack": 1, "desc": "Cured bear pelt. Enough for a full coat."},
	"toque": {"name": "Wool Toque", "kind": "clothing", "stack": 1, "slot": "head", "warmth": 0.08, "windproof": 0.05, "waterproof": 0.02, "desc": "Knit cap. Warm head, cold-day basics."},
	"hide_cap": {"name": "Hide Cap", "kind": "clothing", "stack": 1, "slot": "head", "warmth": 0.06, "windproof": 0.05, "waterproof": 0.02, "desc": "Crude leather cap."},
	"wolf_hat": {"name": "Wolf Fur Hat", "kind": "clothing", "stack": 1, "slot": "head", "warmth": 0.10, "windproof": 0.10, "waterproof": 0.05, "desc": "Fur hat with ear flaps. Keeps the wind off your skull."},
	"hide_mitts": {"name": "Hide Mitts", "kind": "clothing", "stack": 1, "slot": "hands", "warmth": 0.06, "windproof": 0.10, "waterproof": 0.05, "desc": "Rough leather mitts."},
	"work_gloves": {"name": "Leather Work Gloves", "kind": "clothing", "stack": 1, "slot": "hands", "warmth": 0.04, "windproof": 0.06, "waterproof": 0.02, "desc": "Lined leather work gloves. Fingers free for a trigger and a match."},
	"wolf_mitts": {"name": "Wolf Fur Mitts", "kind": "clothing", "stack": 1, "slot": "hands", "warmth": 0.10, "windproof": 0.12, "waterproof": 0.05, "desc": "Fur-lined mitts. Hands stay alive."},
	"hide_boots": {"name": "Hide Boots", "kind": "clothing", "stack": 1, "slot": "feet", "warmth": 0.08, "windproof": 0.10, "waterproof": 0.10, "desc": "Laced leather boots. Not pretty, dry-ish."},
	"hide_leggings": {"name": "Hide Leggings", "kind": "clothing", "stack": 1, "slot": "legs", "warmth": 0.10, "windproof": 0.10, "waterproof": 0.05, "desc": "Leather leggings tied at the knee."},
	"bear_coat": {"name": "Bear Fur Coat", "kind": "clothing", "stack": 1, "slot": "jacket", "warmth": 0.95, "windproof": 0.75, "waterproof": 0.45, "desc": "Heavy as sin, warmest thing you can wear. Weaker against rain than the parka."},
	"rotten_meat": {"name": "Rotten Meat", "kind": "misc", "stack": 4, "desc": "Spoiled. Slimy and green. Do not eat it; drop it before wolves smell it on you."},
	"sweater": {"name": "Wool Sweater", "kind": "clothing", "stack": 1, "slot": "top", "warmth": 0.55, "windproof": 0.2, "waterproof": 0.1, "desc": "Warm but lets the wind straight through."},
	"parka": {"name": "Down Parka", "kind": "clothing", "stack": 1, "slot": "jacket", "warmth": 0.85, "windproof": 0.8, "waterproof": 0.6, "desc": "Heavy insulated parka. Wind and water resistant."},
}
## God mode (set by GameWorld every frame from Player.god): ammo, flares and matches are never used up, nothing wears.
static var infinite := false
const INFINITE_IDS := ["ammo", "ammo_9mm", "ammo_357", "flare", "matches"]
const KIND_ORDER := ["weapon", "attachment", "tool", "ammo", "clothing", "food", "fuel", "misc"]
const CAPACITY := 24          # backpack cells

func capacity() -> int:
	return capacity_for(extra)

func capacity_for(worn: Dictionary) -> int:
	return 48 if worn.get("back", "") == "military_backpack" and count("military_backpack") > 0 else CAPACITY

func equipment_change_reason(id: String) -> String:
	if count(id) < 1: return "You don't have that item"
	var projected := extra.duplicate()
	var slot := slot_of(id)
	if projected.get(slot, "") == id: projected.erase(slot)
	else: projected[slot] = id
	if stacks_for(counts, projected.values()).size() > capacity_for(projected):
		return "Make room before changing equipment"
	return ""

func backpack_removal_reason(n: int) -> String:
	if not is_worn("military_backpack") or n < count("military_backpack"): return ""
	var projected := counts.duplicate(); projected.erase("military_backpack")
	var worn := extra.duplicate(); worn.erase("back")
	return "Make room before removing the backpack" if stacks_for(projected,worn.values()).size() > CAPACITY else ""
const EQUIP_ITEMS := ["rifle", "axe"]   # live in equipment slots, not backpack cells
## Eight real rifles (rifle sheet art). "rifle" stays a legacy alias: count("rifle") = rifles carried,
## add("rifle") gives the default carbine, remove("rifle") drops the one in the equipment slot.
const RIFLE_IDS := ["timber_bolt_carbine", "ranger_box_rifle", "frontier_vented_rifle", "ridge_scout_rifle", "brush_lever_rifle", "north_service_rifle", "compact_patrol_rifle", "expedition_rifle"]
const DEFAULT_RIFLE := "timber_bolt_carbine"
const WEIGHTS := {"whetstone":.25,"sewing_kit":.15,"clean_water":.6,"empty_bottle":.1,"snow_portion":.5,"service_kit":1.4,"power_relay":0.7,"wood": 1.2, "stick": 0.15, "thatch": 0.05, "cordage": 0.05, "kindling": 0.1, "bow_drill": 0.4, "jerky": 0.2, "reed": 0.06, "tinder": 0.02, "matches": 0.02, "flare": 0.3, "axe": 1.1, "rifle": 3.6, "ammo": 0.03, "beans": 0.45, "venison_raw": 0.9, "knife": 0.25, "wolf_meat_raw": 0.7, "wolf_meat_cooked": 0.5, "bear_meat_raw": 0.9, "bear_meat_cooked": 0.65, "fat": 0.4, "gut": 0.3, "deer_hide": 1.5, "wolf_pelt": 0.9, "bear_pelt": 4.0, "venison_cooked": 0.6, "sweater": 0.7, "parka": 1.6, "cured_hide": 1.0, "wolf_fur": 0.7, "bear_fur": 3.0, "toque": 0.1, "hide_cap": 0.3, "wolf_hat": 0.3, "hide_mitts": 0.3, "wolf_mitts": 0.3, "hide_boots": 0.8, "hide_leggings": 0.8, "bear_coat": 4.5, "rotten_meat": 0.5, "hammer": 0.8, "nails": 0.01, "plank": 0.9, "bandage": 0.05, "antiseptic": 0.2, "antibiotics": 0.05, "rag": 0.05, "tackle": 0.1, "trout_raw": 0.6, "trout_cooked": 0.45, "whitefish_raw": 0.5, "whitefish_cooked": 0.38, "pike_raw": 1.6, "pike_cooked": 1.2}
const WEIGHT_SOFT := 30.0   # kg carried before you slow down
const WEIGHT_HARD := 45.0   # kg hard cap (cannot pick up more)
const BASE_WARMTH := 0.25
const BASE_WINDPROOF := 0.1
const BASE_WATERPROOF := 0.1
const WARM_CAP := 0.97
const PROOF_CAP := 0.95
## Clothing slots, in the order the gear screen draws them. TOP (sweater) goes under JACKET (parka / coat) and the two
## layer: a jacket alone is as warm as before, a top alone replaces the bare base, both together beat either one.
const EXTRA_SLOTS := ["head", "top", "jacket", "legs", "hands", "feet", "back"]
const WORN_ORDER := ["jacket", "top", "head", "legs", "hands", "feet", "back"]
const LAYER_K := 0.4          # share of the top's warmth above bare that survives under a jacket (compression)

var counts: Dictionary = {}
const WEAR_IDS := ["whetstone","sewing_kit","axe", "knife", "hammer", "bow_drill", "tackle"]   # items whose condition is tracked and shown in the Gear screen
var cond: Dictionary = {}       # id -> 0..1 condition for tools/weapons (missing = 1.0)
var age: Dictionary = {}           # perishable id -> average age of the stack, game seconds
var extra: Dictionary = {}          # slot (head/top/jacket/legs/hands/feet) -> id
var active_rifle := ""              # rifle in the equipment slot (others ride in the pack)
var holstered_sidearm := ""
var revolver_cylinder := RevolverCylinder.normalize({})
var loaded: Dictionary = {}         # rifle id -> rounds in its magazine / tube (taken from "ammo")
var fitted: Dictionary = {}         # v3 rifle id -> {optic, light, light_h}; missing = factory fit (RifleDB.fitted)
var light_on := false               # weapon light switched on (only shines while that rifle is raised)
var light_charge: Dictionary = {}   # weapon light id -> battery hours left while it rides in the pack
var zero: Dictionary = {}           # v3 rifle id -> [x, y] mrad point-of-impact offset (0 = zeroed at a bench)
var spares: Dictionary = {}         # rifle id -> [state, ...] for the 2nd, 3rd... rifle of that id carried
var last_removed_states: Array = [] # states of the rifles the last remove() took out (drop / store keep them)
var torch_on := false               # handheld flashlight (rifle lowered)
var torch_h := 6.0                  # its battery hours left
var body: BodyTemperature
var needs: Needs


func _init(b: BodyTemperature = null) -> void:
	body = b


static func shelf_s(id: String) -> float:
	return float(ITEMS[id].get("shelf_h", 0.0)) * 3600.0 if ITEMS.has(id) else 0.0


## 1.0 fresh .. 0.0 about to spoil (always 1.0 for non-perishables).
func freshness(id: String) -> float:
	var s := shelf_s(id)
	if s <= 0.0:
		return 1.0
	return clampf(1.0 - float(age.get(id, 0.0)) / s, 0.0, 1.0)


## Age perishables by game seconds. A whole stack spoils at once into Rotten Meat. Returns names of spoiled items.
## rate: Spoilage.rate_c(air where the pack is); 1.0 = baseline shelf life.
func tick(game_s: float, rate: float = 1.0) -> Array:
	var spoiled: Array = []
	for id in counts.keys():
		var s := shelf_s(String(id))
		if s <= 0.0:
			continue
		age[id] = float(age.get(id, 0.0)) + game_s * rate
		if float(age[id]) >= s:
			spoiled.append(String(id))
	var names: Array = []
	for id in spoiled:
		var n: int = count(id)
		names.append(name_of(id))
		counts.erase(id)
		cond.erase(id)
		age.erase(id)
		add("rotten_meat", n)
	return names


static func slot_of(id: String) -> String:
	return String(ITEMS[id].get("slot", "")) if ITEMS.has(id) else ""


static func stack_max(id: String) -> int:
	return int(ITEMS[id].get("stack", 1)) if ITEMS.has(id) else 1


static func weight_of(id: String) -> float:
	if id in ["dc_fuse","sealed_connector","dc_cable","winter_controller"]:return {"dc_fuse":.025,"sealed_connector":.12,"dc_cable":1.1,"winter_controller":.65}[id]
	return float(ITEMS.get(id,{}).get("weight",WEIGHTS.get(id, 0.5)))


## Total carried weight in kg (backpack + worn + equipment slots).
func total_weight() -> float:
	var w := 0.0
	for id in counts.keys():
		w += weight_of(String(id)) * float(counts[id])
	return w


## Movement multiplier from encumbrance: 1.0 up to WEIGHT_SOFT, easing to 0.6 at WEIGHT_HARD.
func speed_mult() -> float:
	return clampf(remap(total_weight(), WEIGHT_SOFT, WEIGHT_HARD, 1.0, 0.6), 0.6, 1.0)


func condition(id: String) -> float:
	return float(cond.get(id, 1.0))


## Wear a tool by amt (0..1 fraction). Returns remaining condition.
func wear(id: String, amt: float) -> float:
	if infinite:
		return condition(id)
	var c := clampf(condition(id) - amt, 0.0, 1.0)
	cond[id] = c
	if is_worn(id):_recompute()
	return c


static func wears(id: String) -> bool:
	return WEAR_IDS.has(id) or kind_of(id)=="clothing"


static func kind_of(id: String) -> String:
	return String(ITEMS[id].get("kind", "misc")) if ITEMS.has(id) else "misc"


## Ids currently worn, outermost first (jacket, top, head, legs, hands, feet).
func worn_list() -> Array:
	var out: Array = []
	for s in WORN_ORDER:
		if extra.has(s):
			out.append(extra[s])
	return out


func is_worn(id: String) -> bool:
	return id != "" and extra.values().has(id)


func jacket() -> String:
	return String(extra.get("jacket", ""))


func top() -> String:
	return String(extra.get("top", ""))


## Backpack cells: [{id, n}] sorted by kind. Worn clothing (one unit each) and equipment-slot items are not counted.
func stacks_for(cnt: Dictionary, worn: Array) -> Array:
	var out: Array = []
	var eq := _equipped_rifle(cnt)
	var lg := _long_gun(cnt)   # W18: the slung long gun and the holstered sidearm both live in equipment slots
	var handgun := _sidearm(cnt)
	for id in cnt.keys():
		if EQUIP_ITEMS.has(id):
			continue
		var n: int = int(cnt[id]) - (1 if worn.has(id) or id == eq or id == lg or id == handgun else 0)
		var sm := stack_max(id)
		while n > 0:
			out.append({"id": id, "n": mini(n, sm)})
			n -= sm
	out.sort_custom(func(a, b) -> bool:
		var ka := KIND_ORDER.find(kind_of(a["id"]))
		var kb := KIND_ORDER.find(kind_of(b["id"]))
		if ka != kb:
			return ka < kb
		if a["id"] != b["id"]:
			return String(a["id"]) < String(b["id"])
		return int(a["n"]) > int(b["n"]))
	return out


func stacks() -> Array:
	return stacks_for(counts, worn_list())


func slots_used() -> int:
	return stacks().size()


func can_add(id: String, n: int = 1) -> bool:
	if id == "rifle": return true   # legacy query: the equipment slot always takes a rifle
	if EQUIP_ITEMS.has(id) or (is_firearm(id) and firearm_id() == ""):
		return true
	if RifleDB.SIDEARMS.has(id) and sidearm_id() == "" and n == 1:
		return true   # the holster is free
	if total_weight() + weight_of(id) * float(n) > WEIGHT_HARD:
		return false
	var c := counts.duplicate()
	c[id] = int(c.get(id, 0)) + n
	return stacks_for(c, worn_list()).size() <= capacity()


func count(id: String) -> int:
	if id == "rifle":
		var n := int(counts.get("rifle", 0))
		for r: String in RIFLE_IDS: n += int(counts.get(r, 0))
		return n
	return int(counts.get(id, 0))


static func is_rifle(id: String) -> bool:
	return RIFLE_IDS.has(id)


static func is_firearm(id: String) -> bool:
	return RifleDB.SIDEARMS.has(id) or is_rifle(id)


## The legacy "rifle" alias always resolves a long gun.
func rifle_id() -> String:
	if is_rifle(active_rifle) and count(active_rifle) > 0: return active_rifle
	for id: String in RIFLE_IDS:
		if count(id) > 0: return id
	return ""


func firearm_id() -> String:
	return _equipped_rifle(counts)


## W18: a holster. The sidearm rides on the belt, not in the pack: one pistol never takes a backpack cell, and you
## can always pick one up (like the long gun's sling). active_rifle says which of the two is in your hands.
func sidearm_id() -> String:
	return _sidearm(counts)


func _sidearm(cnt: Dictionary) -> String:
	if RifleDB.SIDEARMS.has(holstered_sidearm) and int(cnt.get(holstered_sidearm, 0)) > 0:
		return holstered_sidearm
	for id: String in RifleDB.SIDEARMS:
		if int(cnt.get(id, 0)) > 0: return id
	return ""


func long_gun_id() -> String:
	return rifle_id()


func _long_gun(cnt: Dictionary) -> String:
	if is_rifle(active_rifle) and int(cnt.get(active_rifle, 0)) > 0: return active_rifle
	for r: String in RIFLE_IDS:
		if int(cnt.get(r, 0)) > 0: return r
	return ""


func _equipped_rifle(cnt: Dictionary) -> String:
	if active_rifle != "" and int(cnt.get(active_rifle, 0)) > 0: return active_rifle
	for r: String in RIFLE_IDS:
		if int(cnt.get(r, 0)) > 0: return r
	return _sidearm(cnt)


## Rounds ready in the equipped rifle (never more than the loose "ammo" actually carried).
## Fit or remove a v3 rifle attachment (slot "mount" | "optic" | "light" | "muzzle"). The old one goes
## to the pack; the new one must be carried and must fit. Removing an adapter mount also takes
## off the optic riding on it. Returns "" or the reason it can't be done.
func attachment_change_reason(rid: String, slot: String, aid: String, bench: bool, copy_index := 0) -> String:
	if count(rid) < 1 or copy_index < 0 or copy_index > spare_count(rid): return "You don't have that firearm"
	if not RifleDB.accepts_attachments(rid): return "This firearm takes no attachments"
	if not RifleDB.SLOTS.has(slot): return "Wrong slot"
	var f: Dictionary = state_of(rid, copy_index).fit
	var old := String(f.get(slot, ""))
	if old == aid: return "Nothing to change"
	if aid != "":
		if count(aid) < 1: return "You don't have it"
		if String(RifleDB.attachment(aid).get("kind", "")) != slot: return "Wrong slot"
		if not RifleDB.fits(rid, aid, f): return RifleDB.fit_reason(rid, aid, f)
	if not bench:
		for tool: String in RifleDB.attachment(aid if aid != "" else old).get("tools", []):
			if count(tool) < 1: return "Needs a %s, or a workbench" % name_of(tool).to_lower()
	var projected := counts.duplicate()
	if aid != "": projected[aid] = count(aid) - 1
	if old != "": projected[old] = count(old) + 1
	f[slot] = aid
	var optic_id := String(f.get("optic", ""))
	if slot == "mount" and optic_id != "" and not RifleDB.fits(rid, optic_id, f):
		projected[optic_id] = int(projected.get(optic_id, 0)) + 1
	var worn := worn_list()
	var occupied := stacks_for(projected, worn).size()
	if occupied > capacity() and occupied > stacks_for(counts, worn).size():
		return "No backpack space for the removed parts"
	return ""


func fit_attachment(rid: String, slot: String, aid: String, bench := false, copy_index := 0) -> String:
	# Low-level fits also serve save/setup callers. The world checks tools at the start and end of work.
	var why := attachment_change_reason(rid, slot, aid, true, copy_index)
	if why != "": return "" if why == "Nothing to change" else why
	var state := state_of(rid, copy_index)
	var f: Dictionary = state.fit
	var old := String(f.get(slot, ""))
	if old == aid: return ""
	if aid != "": remove(aid)
	if old != "": add(old)
	f[slot] = aid
	if slot == "light":
		if old != "": light_charge[old] = float(f.get("light_h", 0.0))
		f["light_h"] = float(light_charge.get(aid, RifleDB.attachment(aid).get("light", {}).get("battery_h", 0.0))) if aid != "" else 0.0
		if aid != "": light_charge.erase(aid)
	if slot == "mount":
		var o := String(f.get("optic", ""))
		if o != "" and not RifleDB.fits(rid, o, f):
			add(o); f["optic"] = ""
	if slot in ["optic", "mount"]:
		# A sight moved in the field loses its zero (re-zero at a bench); bench work keeps it.
		state.zero = [0.0, 0.0] if bench or String(f.get("optic", "")) == "" else _field_zero()
	if copy_index == 0: _apply_state(rid, state)
	else: (spares[rid] as Array)[copy_index - 1] = state
	return ""


## The top rifle of an id as a portable state.
func state_of(rid: String, copy_index := 0) -> Dictionary:
	if copy_index > 0 and copy_index <= spare_count(rid):
		return _norm_state(rid, (spares[rid] as Array)[copy_index - 1])
	var top := {"fit": fitted.get(rid, {}), "zero": zero.get(rid, [0.0, 0.0]), "loaded": loaded.get(rid, RifleDB.initial_rounds(rid))}
	if rid == RifleDB.REVOLVER: top.cylinder = revolver_cylinder
	return _norm_state(rid, top)

func _norm_state(rid: String, st: Dictionary) -> Dictionary:
	if rid == RifleDB.REVOLVER:
		var cylinder := RevolverCylinder.normalize(st.get("cylinder", {}), int(st.get("loaded", 0)))
		return {"fit": {}, "zero": [0.0, 0.0], "loaded": cylinder.chambers.count(RevolverCylinder.LIVE), "cylinder": cylinder}
	var f: Dictionary = (st.get("fit", {}) as Dictionary).duplicate() if st.get("fit", {}) is Dictionary else {}
	if RifleDB.is_v3(rid) and f.is_empty(): f = RifleDB.factory(rid)
	var z: Array = st.get("zero", [0.0, 0.0]) if st.get("zero") is Array else [0.0, 0.0]
	return {"fit": f, "zero": [float(z[0]), float(z[1])] if z.size() == 2 else [0.0, 0.0], "loaded": clampi(int(st.get("loaded", RifleDB.initial_rounds(rid))), 0, RifleDB.mag(rid))}

func _apply_state(rid: String, st: Dictionary) -> void:
	var s := _norm_state(rid, st)
	if rid == RifleDB.REVOLVER: revolver_cylinder = s.cylinder
	if RifleDB.accepts_attachments(rid): fitted[rid] = s.fit
	zero[rid] = s.zero; loaded[rid] = s.loaded

## How many rifles of this id are carried beyond the one on top.
func spare_count(rid: String) -> int:
	return (spares.get(rid, []) as Array).size()

## Bring the next carried rifle of this id to the top (the top one goes to the back of the line).
func cycle_spare(rid: String) -> bool:
	var sp: Array = spares.get(rid, [])
	if sp.is_empty(): return false
	var top := state_of(rid)
	_apply_state(rid, sp.pop_front()); sp.append(top); spares[rid] = sp
	return true

## Point-of-impact shift after fitting a sight by hand: 1.5-4 mrad (5-14 MOA) in a random direction.
func _field_zero() -> Array:
	var a := randf() * TAU; var m := randf_range(1.5, 4.0)
	return [cos(a) * m, sin(a) * m]


## Current zero error of a rifle in mrad (Vector2; x right, y up).
func zero_of(rid: String) -> Vector2:
	var z: Array = zero.get(rid, [0.0, 0.0])
	return Vector2(float(z[0]), float(z[1]))


func rifle_loaded() -> int:
	var r := rifle_id()
	return mini(int(loaded.get(r, 0)), count("ammo")) if r != "" else 0


func firearm_loaded() -> int:
	var id := firearm_id()
	if id == RifleDB.REVOLVER:
		return mini(revolver_cylinder.chambers.count(RevolverCylinder.LIVE), count(RifleDB.ammo_id(id)))
	return mini(int(loaded.get(id, 0)), count(RifleDB.ammo_id(id))) if id != "" else 0


func set_firearm_loaded(n: int) -> void:
	var id := firearm_id()
	if id == RifleDB.REVOLVER:
		revolver_cylinder = RevolverCylinder.normalize({}, n)
	if id != "": loaded[id] = clampi(n, 0, RifleDB.mag(id))


func set_loaded(n: int) -> void:
	var r := rifle_id()
	if r != "": loaded[r] = clampi(n, 0, RifleDB.mag(r))


## Old saves / tests stored the single "rifle" item.
func migrate_legacy() -> void:
	if counts.has("rifle"):
		var n := int(counts["rifle"]); counts.erase("rifle")
		counts[DEFAULT_RIFLE] = int(counts.get(DEFAULT_RIFLE, 0)) + n
		if not loaded.has(DEFAULT_RIFLE): loaded[DEFAULT_RIFLE] = RifleDB.mag(DEFAULT_RIFLE)


func add_aged(id:String,n:int,seconds:float) -> void:
	if n<=0:return
	var had:=count(id);var prior:=float(age.get(id,0))
	add(id,n)
	if shelf_s(id)>0:age[id]=(prior*had+maxf(0,seconds)*n)/float(had+n)

## Rifles are instances: the one on top (fitted / zero / loaded for that id) plus spares[id].
## states = [{fit, zero, loaded}] for the rifles being added (a dropped or stored rifle keeps its own
## sight, light, zero and rounds); missing states = a found rifle with its factory fit, loaded.
func add(id: String, n: int = 1, states: Array = []) -> void:
	if n<=0:return
	if id == "rifle": id = DEFAULT_RIFLE
	if is_firearm(id):
		for k in n:
			var st: Dictionary = states[k] if k < states.size() and states[k] is Dictionary else {}
			if count(id) + k == 0: _apply_state(id, st)
			else:
				if not spares.has(id): spares[id] = []
				(spares[id] as Array).append(_norm_state(id, st))
	if shelf_s(id) > 0.0:
		var old := count(id)
		age[id] = float(age.get(id, 0.0)) * float(old) / float(old + n)   # new items are fresh: stack age averages down
	counts[id] = count(id) + n


func remove(id: String, n: int = 1) -> bool:
	if id == "military_backpack" and backpack_removal_reason(n) != "": return false
	if infinite and INFINITE_IDS.has(id):
		return true
	if id == "rifle":
		id = rifle_id()
		if id == "": return false
	if count(id) < n:
		return false
	if is_firearm(id):
		last_removed_states = []
		for k in n:
			last_removed_states.append(state_of(id))
			var sp: Array = spares.get(id, [])
			if not sp.is_empty():
				_apply_state(id, sp.pop_front())
				if sp.is_empty(): spares.erase(id)
			elif count(id) - k <= 1:
				fitted.erase(id); zero.erase(id); loaded.erase(id)
	counts[id] = count(id) - n
	if counts[id] <= 0:
		counts.erase(id)
		cond.erase(id)
		if is_firearm(id):
			loaded.erase(id)
			if active_rifle == id: active_rifle = ""
			if holstered_sidearm == id: holstered_sidearm = ""
			if id == RifleDB.REVOLVER: revolver_cylinder = RevolverCylinder.normalize({})
		age.erase(id)
		for s in EXTRA_SLOTS:
			if extra.get(s, "") == id:
				extra.erase(s)
		_recompute()
	return true


func ids() -> Array:
	return counts.keys()


func name_of(id: String) -> String:
	return String(ITEMS[id]["name"])


func has_raw() -> bool:
	for id in counts.keys():
		if ITEMS.has(id) and ITEMS[id].get("raw", false):
			return true
	return false


func is_wearable(id: String) -> bool:
	return ITEMS.has(id) and ITEMS[id].has("slot")


func _use_med(id: String) -> String:
	if injury == null or count(id) < 1:
		return "None left"
	if id in ["fever_tablets", "outbreak_treatment"]:
		var message := injury.fever_relief(4 * 3600.0) if id == "fever_tablets" else injury.treat_outbreak()
		if message == "": return ("Fever already controlled" if injury.symptomatic() else "No active fever to relieve") if id == "fever_tablets" else "No transmitted outbreak infection to treat"
		remove(id)
		return message
	if id == "bandage":
		if not injury.bandage():
			return "Not bleeding"
		remove(id)
		return "Bandaged: bleeding stopped"
	if id == "antiseptic":
		var m := injury.antiseptic()
		if m == "":
			return "No fresh wound to clean"
		remove(id)
		return m
	if not injury.antibiotics():
		return "No ordinary wound infection to treat; outbreak risk cannot be removed" if injury.outbreak_exposed else "You feel no sign of infection"
	remove(id)
	return "Ordinary wound infection cleared; outbreak risk remains" if injury.outbreak_exposed else "Took the antibiotics: infection cleared"


## Pot food extras (N3): water, a hot-drink warmth window, condition, reishi's cure.
func _food_effects(id: String) -> String:
	var it: Dictionary = ITEMS[id]; var out := ""
	if it.has("water") and needs != null:
		needs.drink(float(it.water)); out += ", +%.2f L water" % (float(it.water) / 50.0)
	if it.has("hot_min") and body != null:
		body.hot_s = maxf(body.hot_s, float(it.hot_min) * 60.0); out += ", warming you"
	if it.has("heal") and injury != null and injury.player != null:
		injury.player.health = minf(100.0, float(injury.player.health) + float(it.heal))
	if String(it.get("cure", "")) == "reishi" and injury != null:
		out += ". " + injury.reishi()
	if id == "restorative_broth" and injury != null:
		var relief := injury.fever_relief(2 * 3600.0)
		if relief != "": out += ". " + relief
	return out


## Toggle equip/unequip. Returns a short status message.
static var injury: Injury   # set by the world; medical items act on it


func use(id: String) -> String:
	if is_firearm(id):
		if count(id) < 1: return ""
		active_rifle = id
		if RifleDB.SIDEARMS.has(id): holstered_sidearm = id
		return "Slung the " + name_of(id)
	if id=="clean_water":
		if needs==null or count(id)<1:return "No drinking water"
		if needs.water>=100:return "Already hydrated"
		# Reserve space for the retained container before mutating either pool.
		remove(id)
		if not can_add("empty_bottle"):
			add(id);return "Make room for the empty bottle first"
		add("empty_bottle");needs.drink(25);return "Drank 0.5 L; empty bottle retained"
	if kind_of(id) == "med":
		return _use_med(id)
	if ITEMS.has(id) and ITEMS[id].has("kcal") and needs != null:
		if ITEMS[id].get("raw",false):
			return "Cook %s at a lit stove before eating" % name_of(id)
		var k: float = ITEMS[id]["kcal"]
		if not remove(id):
			return 'None left'
		needs.eat(k)
		return "%s %s (+%d kcal)%s" % ["Drank" if id.begins_with("tea_") else "Ate", name_of(id), int(k), _food_effects(id)]
	if not is_wearable(id):
		return "%s: nothing to do" % name_of(id)
	var why := equipment_change_reason(id)
	if why != "": return why
	var slot := slot_of(id)
	if extra.get(slot, "") == id:
		extra.erase(slot)
		_recompute()
		return "Took off %s" % name_of(id)
	extra[slot] = id
	_recompute()
	return "Wearing %s" % name_of(id)


## Torso layers set the base: jacket alone, top alone, or both layered (the top is squashed under the jacket, so it adds
## LAYER_K of its warmth above bare and a little wind / water resistance). Head / legs / hands / feet add on top.
## Capped so no outfit is a perfect shell.
func _recompute() -> void:
	if body == null:
		return
	var w := BASE_WARMTH
	var wp := BASE_WINDPROOF
	var wa := BASE_WATERPROOF
	var jd: Dictionary = _garment_data(extra["jacket"]) if extra.has("jacket") else {}
	var td: Dictionary = _garment_data(extra["top"]) if extra.has("top") else {}
	if not jd.is_empty() and not td.is_empty():
		w = float(jd["warmth"]) + (float(td["warmth"]) - BASE_WARMTH) * LAYER_K
		wp = float(jd["windproof"]) + (1.0 - float(jd["windproof"])) * float(td["windproof"]) * 0.5
		wa = float(jd["waterproof"]) + (1.0 - float(jd["waterproof"])) * float(td["waterproof"]) * 0.5
	elif not jd.is_empty():
		w = float(jd["warmth"])
		wp = float(jd["windproof"])
		wa = float(jd["waterproof"])
	elif not td.is_empty():
		w = float(td["warmth"])
		wp = float(td["windproof"])
		wa = float(td["waterproof"])
	for s in EXTRA_SLOTS:
		if s in ["top", "jacket", "back"]:
			continue
		if extra.has(s):
			var e: Dictionary = _garment_data(extra[s])
			w += float(e["warmth"])
			wp += float(e["windproof"])
			wa += float(e["waterproof"])
	body.warmth = minf(w, WARM_CAP)
	body.windproof = minf(wp, PROOF_CAP)
	body.waterproof = minf(wa, PROOF_CAP)

func _garment_data(id:String)->Dictionary:
	var d:Dictionary=ITEMS[id].duplicate();var k:=lerpf(.35,1,condition(id))
	for prop:String in ["warmth","windproof","waterproof"]:d[prop]=float(d.get(prop,0))*k
	return d
func wear_clothing(gs:float,activity:int,precip:float)->void:
	if gs<=0 or infinite or activity==0:return
	var amount:=gs/3600*(.0045 if activity==1 else .008)*(1+clampf(precip,0,1))
	for id:String in worn_list():wear(id,amount)
