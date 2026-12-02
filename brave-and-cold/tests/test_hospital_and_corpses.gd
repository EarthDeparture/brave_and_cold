extends "res://tests/test_town_life.gd"
func run() -> void:
	create_timer(200).timeout.connect(func()->void: print("FAIL timeout");quit(2))
	var w:Node3D=await build()
	var hospital:HillsideMedical=w.medical_center
	check(hospital.drive.guarded_count>20000 and hospital.drive.road_max_delta<.00001,"all main road lanes and unrelated shoulders retain original terrain samples")
	check(w.road.bank_openings.size()==1,"snowbank opening is restricted to the hospital junction")
	var route_grade:=0.0
	for i in hospital.access.size()-1:
		var delta:Vector3=hospital.access[i+1]-hospital.access[i]
		route_grade=maxf(route_grade,absf(delta.y)/Vector2(delta.x,delta.z).length())
	check(route_grade<=.16,"hospital access drive grade remains usable (%.1f%%)"%(route_grade*100))
	var draped_grade:=0.0
	var worst_leg:=""
	for i in range(1,hospital.drive.points.size()):
		var a:Vector3=hospital.drive.points[i-1];var b:Vector3=hospital.drive.points[i]
		var a_y:float=hospital.drive.floor_at_world(Vector3(a.x,NAN,a.z));var b_y:float=hospital.drive.floor_at_world(Vector3(b.x,NAN,b.z))
		var grade:=absf(b_y-a_y)/maxf(.001,Vector2(a.x-b.x,a.z-b.z).length())
		if grade>draped_grade:draped_grade=grade;worst_leg="%d %s / %s heights %.3f / %.3f"%[i,a,b,a_y,b_y]
	print("DRIVE_WORST ",worst_leg)
	check(draped_grade<=.20,"actual rendered driveway stays drivable (%.1f%% max)"%(draped_grade*100))

	var sled:=Snowmobile.new();w.add_child(sled);sled.world=w;sled.set_process(false)
	var support_grade:=0.0;var intrusion:=0.0;var last_support:=NAN
	var support_at:="";var intrusion_at:=""
	for i in hospital.drive.points.size():
		var p:Vector3=hospital.drive.points[i];sled.position=p
		var supported:float=sled._gnd(p.x,p.z)
		var rendered:float=hospital.drive.floor_at_world(Vector3(p.x,NAN,p.z))
		if supported-rendered>intrusion:intrusion=supported-rendered;intrusion_at="%d %s supported %.3f rendered %.3f road %.3f"%[i,p,supported,rendered,hospital.drive.road_distance(Vector2(p.x,p.z))]
		if i>0:
			var previous:Vector3=hospital.drive.points[i-1]
			var g:=absf(supported-last_support)/maxf(.001,Vector2(p.x-previous.x,p.z-previous.z).length())
			if g>support_grade:support_grade=g;support_at="%d %s support %.3f previous %.3f"%[i,p,supported,last_support]
		last_support=supported
	print("DRIVE_SUPPORT_WORST ",support_at," INTRUSION ",intrusion_at)
	check(support_grade<=.20 and intrusion<=.12,"snowmobile support follows the drive without terrain humps (%.1f%%, %.3fm)"%[support_grade*100,intrusion])
	sled.queue_free();await process_frame
	check(w.grass.exclude.call(hospital.global_position.x,hospital.global_position.z),"hospital footprint excludes streamed grass") if w.grass!=null else check(true,"grass disabled in test scenario")
	check(hospital!=null and hospital.stock.size()==6,"medical centre built with six persistent supply locations")
	check(w._world_landmarks().any(func(p:Dictionary)->bool:return p.id=="hillside_medical"),"medical centre is printed on the player map")
	check(w.player.spatial_structures.has(hospital) and Zombie.climbers.has(hospital),"player and infected share hospital floors and stairs")
	for level in 3:
		var local:=Vector3(0,level*3.2,5 if level==0 else 0)
		var floor:=hospital.floor_at_world(hospital.to_global(local))
		check(absf(floor-hospital.position.y-level*3.2)<.01,"floor support at level %d"%level)
		check(hospital.is_sheltered_at(hospital.to_global(local+Vector3.UP*1.6)),"roof protection at level %d"%level)
	var medical_sleepers:=0
	for point:Vector3 in w.pop.specials:
		if Vector2(point.x-hospital.position.x,point.z-hospital.position.z).length()<28:
			medical_sleepers+=1
			check(w.pop.profiles.get(w.pop._profile_key(point),{}).get("outfit","")=="","hospital sleeper retains civilian origin")
	check(medical_sleepers==4,"four finite civilian sleepers populate medical centre")
	var wall_body:Zombie=w._add_zombie(hospital.to_global(Vector3(-6,3.2,3.3)),812905)
	wall_body.hp=0;wall_body._die()
	w.player.position=hospital.to_global(Vector3(-6,3.2+w.player.eye_h,1))
	check(not CorpseLoot.in_reach(w.player,wall_body),"nearby corpse cannot be looted through an interior wall")
	wall_body.queue_free();await process_frame
	var treads_ok:=true
	for surface:Dictionary in hospital._surf:
		if surface.axis=="":continue
		for step in 20:
			var rect:Rect2=surface.r;var p:=rect.position+Vector2(rect.size.x*.5,(step+.5)*rect.size.y/20)
			var y:=hospital._surface_h(surface,p)
			treads_ok=treads_ok and not is_nan(hospital.floor_at_world(hospital.to_global(Vector3(p.x,y,p.y))))
	check(treads_ok,"all internal and external stair flights expose walkable treads")
	var pursuer:Zombie=w._add_zombie(hospital.to_global(Vector3(0,0,12)),812904)
	pursuer._set_state(Zombie.State.CHASE);w.player.position=hospital.to_global(Vector3(0,6.4,0))+Vector3.UP*w.player.eye_h
	var climbed:=0.0
	for frame in 5000:
		var goal:Vector3=hospital.route_climb(pursuer.position,w.player.position-Vector3.UP*w.player.eye_h)
		pursuer._target=goal if goal!=Vector3.INF else w.player.position
		pursuer._move(1.0,.05)
		climbed=maxf(climbed,hospital.to_local(pursuer.position).y)
		if climbed>6.2:break
	check(climbed>6.2,"actual infected movement climbs both hospital levels (height %.2f)"%climbed)
	pursuer.queue_free();await process_frame
	var escape_pursuer:Zombie=w._add_zombie(hospital.to_global(Vector3(17.2,0,10.5)),812906)
	escape_pursuer._set_state(Zombie.State.CHASE)
	var escape_height:=0.0
	for frame in 5000:
		var goal:Vector3=hospital.route_climb(escape_pursuer.position,hospital.to_global(Vector3(17.2,6.4,7.3)))
		escape_pursuer._target=goal if goal!=Vector3.INF else hospital.to_global(Vector3(17.2,6.4,7.3))
		escape_pursuer._move(1.0,.05)
		escape_height=maxf(escape_height,hospital.to_local(escape_pursuer.position).y)
		if escape_height>6.2:break
	check(escape_height>6.2,"actual infected movement climbs terrace steps and both exterior switchbacks (height %.2f)"%escape_height)
	escape_pursuer.queue_free();await process_frame
	check(hospital.ray_t(hospital.to_global(Vector3(0,4.8,0)),hospital.global_basis.x,40)<40,"hospital walls occlude bullets")
	if OS.get_cmdline_user_args().has("geometry_only"):
		print("HOSPITAL_GEOMETRY_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0);return
	var supplies:StorageChest=hospital.stock.medical_0
	supplies.remove("bandage",supplies.count("bandage"))
	w.inv.counts.clear();w.inv.extra.clear();w.inv.add("matches",Inventory.stack_max("matches")*24)
	var location:Vector3=hospital.to_global(Vector3(0,0,17))
	location.y=w.player.ground_at(location.x,location.z)
	var body:Zombie=w._add_zombie(location,912332)
	var profile:=MilitaryLoot.profile(location,"soldier");profile.pack=true
	body.set_meta("military_profile",profile);body.set_outfit("soldier");body.hp=0;body._die()
	body.set_meta("corpse_loot",{"military_backpack":1,"ammo":6,"bandage":1});body.refresh_military_pack()
	w.player.position=location+Vector3.UP*w.player.eye_h
	var nearby:Array=w.gear._nearby()
	check(nearby.filter(func(e:Dictionary)->bool:return e.node is CorpseLootItem).size()==3,"Tab Nearby lists individual corpse items while standing on body")
	var pack:CorpseLootItem
	for entry:Dictionary in nearby:
		if entry.node is CorpseLootItem and entry.node.id=="military_backpack":pack=entry.node
	pack.take_from_corpse(w,true)
	check(w.inv.capacity()==48 and w.inv.is_worn("military_backpack"),"full 24-slot inventory can equip a backpack directly from the corpse")
	check(not CorpseLoot.contents(body).has("military_backpack") and not body.get_meta("searched",false) and body._military_pack==null,"partial loot removes visible backpack without emptying remaining items")
	w.player.position.y+=3.2
	check(not CorpseLoot.in_reach(w.player,body),"corpse cannot be looted through the floor above")
	w.player.position.y-=3.2
	var saved:Dictionary=JSON.parse_string(JSON.stringify(w._save_data()))
	# Simulate a pre-rebuild save on a slab that is now the open stair well.
	var old_stair_foot:=hospital.to_global(Vector3(-13.8,6.4,0))
	saved.player.x=old_stair_foot.x;saved.player.z=old_stair_foot.z;saved.admin_ground_y=old_stair_foot.y
	saved.medical_center.erase("layout_version")
	check(saved.military_corpses.any(func(c:Dictionary)->bool:return c.loot.has("ammo") and not c.loot.has("military_backpack")),"partial corpse contents are serialized without duplicate pack")
	w.queue_free();await process_frame;await process_frame;w=await build(saved)
	var restored_foot:Vector3=w.player.position-Vector3.UP*w.player.eye_h
	check(restored_foot.distance_to(old_stair_foot)>.1 and w.medical_center._clear_foot(w.medical_center.to_local(restored_foot)),"legacy hospital save relocates player out of the rebuilt open stair well")
	check(w.medical_center.stock.medical_0.count("bandage")==0,"medical supplies do not refill on reload")
	var restored:Zombie
	for z:Zombie in w.zombies:
		if z.is_dead() and z.get_meta("military_profile",{}).get("seed",0)==profile.seed:restored=z
	check(restored!=null and CorpseLoot.contents(restored).get("ammo",0)==6 and not CorpseLoot.contents(restored).has("military_backpack"),"partial loot restores correctly")
	if restored!=null:
		w.player.position=restored.position+Vector3.UP*w.player.eye_h
		w._search_body(restored)
		check(w.inv.count("ammo")==6 and CorpseLoot.contents(restored).is_empty() and restored.get_meta("searched",false),"hold-E quick loot collects only remaining contents")
		w._search_body(restored)
		check(w.inv.count("ammo")==6 and w.inv.count("military_backpack")==1,"repeated quick loot cannot duplicate items")
	w.inv.counts.clear();w.inv.extra.clear();w.inv.add("matches",Inventory.stack_max("matches")*24)
	var quick:Zombie=w._add_zombie(w.player.position-Vector3.UP*w.player.eye_h,912333)
	quick.hp=0;quick._die();quick.set_meta("corpse_loot",{"ammo":6,"military_backpack":1})
	w._search_body(quick)
	check(w.inv.capacity()==48 and w.inv.count("ammo")==6 and CorpseLoot.contents(quick).is_empty(),"hold-E upgrades a full pack before transferring ammunition")
	w.queue_free();await process_frame;await process_frame;SaveGame.pending={}
	print("HOSPITAL_CORPSES_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
