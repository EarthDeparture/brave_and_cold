extends "res://tests/test_town_life.gd"
## Reproduce pushing against each wall added when the blind corridors were sealed.

func probe(w: Node3D, label: String, start: Vector3, heading: Vector3, sprint := false) -> Dictionary:
	var b: SouthRidgeBunker = w.southridge_bunker
	var p: Player = w.player
	p.position = b.to_global(start) + Vector3.UP * p.eye_h
	p.reset_jump(); p._vel = Vector2.ZERO; p._ready_ground = true
	p.sim_on = true; p.sim_sprint = sprint; p.admin_cursor = false; p.god = true
	p.sim_dir = b.global_basis * heading.normalized()
	var max_rise := -INF
	var max_camera_rise := -INF
	var max_planar_jump := 0.0
	var min_floor_gap := INF
	var worst: Dictionary = {}
	var last := p.position
	for frame in 240:
		p._move(1.0 / 60.0)
		var foot: Vector3 = p.position - Vector3.UP * p.eye_h
		var local: Vector3 = b.to_local(foot)
		var support: float = b.floor_at_world(foot)
		var rise: float = local.y - start.y
		var camera_rise: float = p.cam.global_position.y - (b.to_global(start).y + p.eye_h)
		var planar_jump := Vector2(p.position.x-last.x,p.position.z-last.z).length()
		if rise > max_rise or camera_rise > max_camera_rise or planar_jump > max_planar_jump:
			worst = {"frame":frame,"local_feet":local,"bunker_floor":support,
				"camera_rise":camera_rise,"airborne":p.airborne,"velocity":p._vel}
		max_rise = maxf(max_rise,rise)
		max_camera_rise = maxf(max_camera_rise,camera_rise)
		max_planar_jump = maxf(max_planar_jump,planar_jump)
		if not is_nan(support): min_floor_gap = minf(min_floor_gap,absf(foot.y-support))
		last = p.position
	p.sim_on = false
	var result := {"case":label,"max_feet_rise":max_rise,"max_camera_rise":max_camera_rise,
		"max_planar_step":max_planar_jump,"min_floor_gap":min_floor_gap,"worst":worst}
	print("BUNKER_WALL_REPRO ",JSON.stringify(result))
	check(max_rise < .6 and max_camera_rise < .6,"wall replay remains on the authored floor: "+label)
	return result

func jump_from_bank(w: Node3D, x: float, z: float) -> void:
	var b: SouthRidgeBunker = w.southridge_bunker
	var p: Player = w.player
	var bank := b.natural_height(b.to_global(Vector3(x,0,z))) - b.global_position.y
	var path := b.approach_floor(Vector2(0,z))
	p.position = b.to_global(Vector3(x,bank,z)) + Vector3.UP*p.eye_h
	p.reset_jump(); p._vel=Vector2.ZERO; p._ready_ground=true; p.stamina=100.0
	p.sim_on=true; p.sim_dir=b.global_basis*Vector3.LEFT; p.god=true
	var jumped := p.request_jump()
	var min_feet := INF
	var min_x := INF
	var final_ground := NAN
	for frame in 240:
		p._move(1.0/60.0)
		var foot := b.to_local(p.position-Vector3.UP*p.eye_h)
		min_feet=minf(min_feet,foot.y)
		min_x=minf(min_x,foot.x)
		if foot.x < 1.6: p.sim_dir=Vector3.ZERO
		final_ground=p.ground_at(p.position.x,p.position.z)
	p.sim_on=false
	print("BUNKER_EXTERIOR_JUMP ",JSON.stringify({"x":x,"z":z,"bank":bank,"path":path,"jumped":jumped,"min_feet":min_feet,"min_x":min_x,"final_local":b.to_local(p.position-Vector3.UP*p.eye_h),"final_ground":final_ground,"airborne":p.airborne}))

func jump_from_roof(w: Node3D, x: float, z: float) -> void:
	var b: SouthRidgeBunker = w.southridge_bunker
	var p: Player = w.player
	var bank := b.natural_height(b.to_global(Vector3(x,0,z))) - b.global_position.y
	p.position = b.to_global(Vector3(x,bank,z)) + Vector3.UP*p.eye_h
	p.reset_jump();p._vel=Vector2.ZERO;p._ready_ground=true;p.stamina=100.0
	p.sim_on=true;p.sim_dir=b.global_basis*Vector3.FORWARD;p.god=true
	var jumped := p.request_jump()
	var min_feet := INF
	var min_z := INF
	var first_hole: Dictionary = {}
	for frame in 300:
		p._move(1.0/60.0)
		var foot := b.to_local(p.position-Vector3.UP*p.eye_h)
		min_feet=minf(min_feet,foot.y);min_z=minf(min_z,foot.z)
		if foot.z < 7.0:p.sim_dir=Vector3.ZERO
		if first_hole.is_empty() and is_nan(p.ground_at(p.position.x,p.position.z)):first_hole={"frame":frame,"foot":foot,"probe_y":p._surface_probe_y()}
	p.sim_on=false
	print("BUNKER_ROOF_JUMP ",JSON.stringify({"x":x,"z":z,"bank":bank,"jumped":jumped,"min_feet":min_feet,"min_z":min_z,"final_local":b.to_local(p.position-Vector3.UP*p.eye_h),"final_ground":p.ground_at(p.position.x,p.position.z),"first_hole":first_hole,"airborne":p.airborne}))
	check(jumped and not first_hole.is_empty() and not p.airborne and absf(b.to_local(p.position-Vector3.UP*p.eye_h).y)<.02,"jump from upper bank lands on bunker approach path")

func run() -> void:
	create_timer(180).timeout.connect(func() -> void: quit(2))
	var w: Node3D = await build()
	for floor_y in [-4.0,-8.0,-12.0]:
		probe(w,"B%d exposed portal walk" % int(-floor_y/4),Vector3(-3,floor_y,25.65),Vector3.LEFT)
		probe(w,"B%d exposed portal sprint" % int(-floor_y/4),Vector3(-3,floor_y,25.65),Vector3.LEFT,true)
		probe(w,"B%d east end walk" % int(-floor_y/4),Vector3(7.5,floor_y,26),Vector3.RIGHT)
		probe(w,"B%d east end sprint" % int(-floor_y/4),Vector3(7.5,floor_y,26),Vector3.RIGHT,true)
		probe(w,"B%d north blind pocket" % int(-floor_y/4),Vector3(-3,floor_y,25.8),Vector3.FORWARD)
		probe(w,"B%d south blind pocket" % int(-floor_y/4),Vector3(-3,floor_y,26.2),Vector3.BACK)
		probe(w,"B%d inside old north pocket" % int(-floor_y/4),Vector3(-3,floor_y,24.2),Vector3.BACK)
		probe(w,"B%d inside old south pocket" % int(-floor_y/4),Vector3(-3,floor_y,28.1),Vector3.FORWARD)
		probe(w,"B%d inside old east stub" % int(-floor_y/4),Vector3(9.25,floor_y,26),Vector3.LEFT)
		probe(w,"B%d stair corner" % int(-floor_y/4),Vector3(-4.8,floor_y,26.85),Vector3(1,0,-.30))
	probe(w,"entry dead pocket",Vector3(-3,0,26.2),Vector3.BACK)
	probe(w,"entry exposed portal",Vector3(-3,0,25.65),Vector3.LEFT)
	probe(w,"inside old entry pocket",Vector3(-3,0,27.6),Vector3.FORWARD)
	var b: SouthRidgeBunker = w.southridge_bunker
	var p: Player = w.player
	var dangerous: Array[Dictionary] = []
	var checked := 0
	for y in [0.0,-4.0,-8.0,-12.0]:
		for xi in range(-48,102):
			var x := float(xi)*.1
			if x > -1.0 and x < 7.8: continue
			for zi in range(197,323):
				var z := float(zi)*.1
				if z < 24.0 and x < 7.8: continue
				if z > 28.5 and x < 7.8: continue
				if (z < 24.0 or z > 28.0) and x > 7.8: continue
				var old: Vector3 = b.to_global(Vector3(x,y,z))
				if is_nan(b.floor_at_world(old)): continue
				if not b._saved_feet_clear(Vector3(x,y,z)): continue
				for dir: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
					var next := old + b.global_basis * Vector3(dir.x*.08,0,dir.y*.08)
					var q: Vector2 = b.resolve_at(next,old,.35)
					var end := Vector3(q.x,old.y,q.y)
					p.position = end + Vector3.UP*p.eye_h
					var h: float = p.ground_at(end.x,end.z)
					checked += 1
					if h-old.y > .6:
						dangerous.append({"old":Vector3(x,y,z),"dir":dir,"end":b.to_local(end),"rise":h-old.y,"bunker_floor":b.floor_at_world(end)})
						if dangerous.size() >= 20: break
				if dangerous.size() >= 20: break
				if dangerous.size() >= 20: break
			if dangerous.size() >= 20: break
		if dangerous.size() >= 20: break
	print("BUNKER_WALL_EDGE_SCAN ",JSON.stringify({"checked":checked,"dangerous":dangerous}))
	check(checked>10000 and dangerous.is_empty(),"bunker wall edges retain floor support instead of selecting mountain terrain")
	for z in [3.0,5.0,7.0]:
		for x in [2.5,3.0,3.5]:jump_from_bank(w,x,z)
	for z in [10.5,11.0,11.5]:jump_from_roof(w,0,z)
	w.queue_free(); await process_frame; SaveGame.pending = {}
	print("BUNKER_WALL_LAUNCH_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
