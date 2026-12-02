extends SceneTree
var checks := 0
var failures := 0
class Patient extends RefCounted:
	var dead := false
	var health := 100.0
	func hurt(amount: float, _cause: String) -> void: health -= amount
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print(("PASS " if ok else "FAIL ") + label)
func run() -> void:
	var inv := Inventory.new(BodyTemperature.new())
	check(inv.capacity() == 24, "legacy/base capacity is 24")
	inv.add("military_backpack"); inv.use("military_backpack")
	check(inv.capacity() == 48 and inv.is_worn("military_backpack"), "equipped backpack doubles space")
	inv.add("matches", Inventory.stack_max("matches") * 26)
	check(inv.slots_used() == 26 and inv.equipment_change_reason("military_backpack") != "", "full large pack cannot be unequipped")
	check(not inv.remove("military_backpack") and inv.capacity() == 48, "low-level removal cannot lose capacity under contents")
	inv.remove("matches", inv.count("matches")); inv.use("military_backpack")
	check(inv.capacity() == 24 and inv.count("military_backpack") == 1, "carried spare pack grants no capacity")
	inv.use("military_backpack"); inv.add("matches",Inventory.stack_max("matches") * 24)
	check(inv.equipment_change_reason("military_backpack") != "" and inv.backpack_removal_reason(1) == "", "dropping a pack distinguishes its removed item from a loose unequipped pack")
	check(inv.remove("military_backpack") and inv.capacity() == 24 and inv.slots_used() == 24, "dropping a worn pack safely preserves exactly 24 remaining stacks")
	inv.remove("matches",inv.count("matches"))
	inv.use("military_boots")
	check(not inv.is_worn("military_boots"), "equipment cannot create unowned items")
	var injury := Injury.new()
	injury.outbreak_t = Injury.INCUBATION_S; injury.outbreak_exposed = true
	check(injury.fever_relief(14400) != "" and injury.outbreak_t == Injury.INCUBATION_S, "fever relief never rewinds outbreak")
	injury.fever_relief(7200)
	check(injury.relief_s == 14400, "food cannot stack fever relief indefinitely")
	var saved := injury.to_dict(); var restored := Injury.new(); restored.from_dict(saved)
	check(restored.relief_s == 14400 and restored.symptomatic(), "fever relief and underlying infection survive saves")
	injury.inf_t = Injury.INCUBATION_S
	check(injury.treat_outbreak() != "" and injury.outbreak_t < 0 and not injury.outbreak_exposed and injury.inf_t >= 0, "rare treatment clears outbreak independently of ordinary infection")
	check(injury.antibiotics() and not injury.symptomatic(), "antibiotics clear ordinary fever")
	check(injury.treat_outbreak() == "", "no cure consumed without transmitted infection")
	injury.wound(.2,1,true)
	check(injury.outbreak_t == 0, "a new bite can transmit after treatment")
	var patient := Patient.new(); injury.player = patient
	injury.outbreak_t = Injury.INCUBATION_S; injury.relief_s = 1800
	injury.update(3600,0)
	check(is_equal_approx(patient.health,98.875) and injury.outbreak_t == Injury.INCUBATION_S + 3600 and injury.relief_s == 0, "partial relief reduces only symptom drain while infection clock advances fully")
	patient.health = 100; injury.outbreak_t = Injury.INCUBATION_S - 1800; injury.relief_s = 3600
	injury.update(3600,0)
	check(is_equal_approx(patient.health,99.625), "accelerated time only charges symptom damage after fever onset")
	Inventory.injury = injury
	inv.add("outbreak_treatment"); inv.use("outbreak_treatment")
	check(injury.outbreak_t < 0 and inv.count("outbreak_treatment") == 0, "actual medical item clears transmitted infection and consumes exactly one dose")
	inv.add("fever_tablets"); inv.use("fever_tablets")
	check(inv.count("fever_tablets") == 1, "healthy player does not waste fever tablets")
	injury.outbreak_exposed = true; inv.add("outbreak_treatment"); inv.use("outbreak_treatment")
	check(inv.count("outbreak_treatment") == 0 and not injury.outbreak_exposed, "treating uncertain exposure consumes the dose without revealing the hidden roll")
	var outpost := Outpost.new(); outpost.load_site()
	var military := 0; var civilian := 0
	for x in range(20,440,10):
		for z in range(-25,180,10):
			var point := outpost.world_xz(x,z)
			if outpost.outfit_at(point.x,point.y) == "": civilian += 1
			else: military += 1
	check(military > 0 and civilian > 0, "airbase deliberately mixes civilian and military infected")
	var outside := outpost.world_xz(-50,250)
	check(outpost.outfit_at(outside.x,outside.y) == "", "military does not originate outside airbase footprint")
	var population := Population.new(); population.outfit_at = outpost.outfit_at
	var civilian_origin := Vector3(outside.x,0,outside.y)
	population.add_virtual(civilian_origin)
	var base := outpost.world_xz(240,70); var moved := Vector3(base.x,0,base.y)
	population._move_profile(civilian_origin,moved)
	check(population.profile_at(moved).outfit == "", "a civilian wandering into the airbase never changes uniform")
	var identity := {"outfit":"soldier","seed":123,"pack":true}
	population.profiles[population._profile_key(moved)] = identity
	population._move_profile(moved,civilian_origin)
	check(population.profile_at(civilian_origin) == identity, "military identity and reward survive movement beyond the airbase")
	population.free()
	var profile := MilitaryLoot.profile(Vector3(1,0,2),"soldier"); profile.pack = true
	check(MilitaryLoot.contents(profile) == MilitaryLoot.contents(profile) and MilitaryLoot.contents(profile).has("military_backpack"), "visible pack carrier has stable recoverable backpack")
	for id: String in ["military_backpack","military_boots","military_parka","military_trousers","fever_tablets","outbreak_treatment","restorative_broth"]:
		check(ResourceLoader.exists("res://assets/ui/gear/"+id+".png") and ResourceLoader.exists("res://assets/items/ground/"+id+".glb"), "matched icon and ground asset: " + id)
	check(PotCooking.by_id("restorative_broth").inputs.has("reishi"), "broth uses existing forage and cooking workflow")
	# Parse the actual integration, including the custom inventory view.
	check(load("res://world/game_world.gd").can_instantiate() and load("res://ui/gear_screen.gd").can_instantiate(), "world/UI integration compiles")
	outpost.free()
	print("MILITARY_PROGRESSION_TEST checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
