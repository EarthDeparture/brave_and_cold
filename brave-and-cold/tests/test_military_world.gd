extends "res://tests/test_town_life.gd"
func run() -> void:
	StoryTime.compressed = false
	create_timer(190).timeout.connect(func() -> void: print("FAIL timeout"); quit(2))
	var w: Node3D = await build()
	var packs := 0; var treatments := 0
	for building: OutpostHQ in w.outpost.interiors:
		if building.stock.has("field_pack_cache"): packs += building.stock.field_pack_cache.count("military_backpack")
		if building.stock.has("countermeasure_cache"):
			treatments += building.stock.countermeasure_cache.count("outbreak_treatment")
			building.stock.countermeasure_cache.remove("outbreak_treatment",1)
	check(packs == 1 and treatments == 1, "one finite equipment reserve and one countermeasure at airbase")
	w.inv.counts.clear(); w.inv.extra.clear(); w.inv.add("military_backpack"); w.inv.use("military_backpack")
	w.inv.add("matches",Inventory.stack_max("matches") * 40)
	check(w.inv.capacity() == 48 and w.inv.slots_used() == 40, "real world carries more than 24 stacks")
	w.gear.open(); w.gear._pscroll = 4; await process_frame
	check(w.gear._pack_rect(24).position == GearScreen.PACK_O and w.gear._pscroll == 4, "second page uses correct scrolled hit coordinates")
	w.gear.close()
	var origin := Vector3.ZERO
	for i in 100:
		var point: Vector2 = w.outpost.world_xz(230 + i * .7,70)
		if w.outpost.outfit_at(point.x,point.y) == "soldier": origin = w._ground(point.x,point.y); break
	var zombie: Zombie = w._add_zombie(origin,991123)
	var profile: Dictionary = zombie.get_meta("military_profile").duplicate(true)
	check(profile.outfit == "soldier" and zombie.outfit == "soldier", "actual military actor uses correct uniform")
	profile.pack = true; zombie.set_meta("military_profile",profile); zombie.refresh_military_pack()
	check(zombie._military_pack != null, "recoverable pack appears on the actual actor")
	zombie.position += Vector3(500,0,0)
	zombie.hp = 0; zombie._die()
	var expected := MilitaryLoot.contents(profile)
	check(expected.has("military_backpack"), "moved carrier retains original loot")
	# Save a moved military corpse before searching it.
	w.player.injury.outbreak_t = Injury.INCUBATION_S
	w.player.injury.outbreak_exposed = true; w.player.injury.relief_s = 8000
	var saved: Dictionary = JSON.parse_string(JSON.stringify(w._save_data()))
	check(saved.military_corpses.size() >= 1 and saved.inv.extra.back == "military_backpack", "save includes military corpse and equipped capacity source")
	w.queue_free(); await process_frame; await process_frame
	w = await build(saved)
	check(w.inv.capacity() == 48 and w.inv.slots_used() == 40 and w.player.injury.relief_s == 8000, "actual reload preserves pack contents and fever relief")
	var found: Zombie
	for actor: Zombie in w.zombies:
		if actor.is_dead() and actor.get_meta("military_profile",{}).get("seed",0) == profile.seed: found = actor
	check(found != null and found.outfit == "soldier" and not found.get_meta("searched",false), "moved military corpse restores uniform and unsearched identity")
	if found != null:
		w.player.position = found.position + Vector3.UP * w.player.eye_h
		w._search_body(found)
		check(found.get_meta("searched",false) and found._military_pack == null, "search detaches the recovered pack and records one-time loot")
	var remaining := 0
	for building: OutpostHQ in w.outpost.interiors:
		if building.stock.has("countermeasure_cache"): remaining += building.stock.countermeasure_cache.count("outbreak_treatment")
	check(remaining == 0, "reload does not refill the countermeasure reserve")
	var rowan: TownResident = w.town_life.actors.rowan
	when(w,3,12); w.inv.add("outbreak_treatment")
	check(w.town_life.treat_rowan().contains("begins to ease") and w.inv.count("outbreak_treatment") == 0, "one treatment can rescue living ill Rowan")
	when(w,4,12)
	check(not rowan.infected and not rowan.is_dead() and w.town_life.history.record("rowan").outbreak_treated, "treated Rowan does not follow the terminal infection schedule")
	var history := TownResidentState.new(); history.restore(w.town_life.history.to_dict())
	check(history.phase("rowan",4,12) == TownResidentState.Phase.WORRIED, "Rowan treatment survives history restoration")
	w.queue_free(); await process_frame; await process_frame; SaveGame.pending = {}
	print("MILITARY_WORLD_TEST checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)
