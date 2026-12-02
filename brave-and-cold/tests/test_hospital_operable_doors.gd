extends "res://tests/test_town_life.gd"
func advance(door:MedicalDoor,t:float)->void:
 for frame in ceili(t*60):door._process(1.0/60)
func run()->void:
 create_timer(200).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 var w:Node3D=await build();var h:HillsideMedical=w.medical_center
 check(h.exterior_doors.size()==5,"main, service and all three exterior escapes are operable")
 var poses_ok:=true
 for set:MedicalDoor in h.exterior_doors.values():
  set.restore({"open":false});poses_ok=poses_ok and set.touches(set.center,.35)
  set.restore({"open":true});poses_ok=poses_ok and not set.touches(set.center,.35)
 check(poses_ok,"all five pairs close across and open clear of their own apertures")
 var clear:=true
 for x in [-.9,0.0,.9]:
  for i in 16:
   if not h._clear_foot(Vector3(x,0,8.4+i*.2)):clear=false
 check(clear,"rear entrance has a wide clear path past all cabinets and supply storage")
 check(h.stock.medical_5.position.x< -3,"rear medical stock moves aside with its persistent identity")
 w.player.position=h.to_global(Vector3(5,3.2,-15))+Vector3.UP*w.player.eye_h
 var door:MedicalDoor=h.exterior_doors.main_entrance
 check(door.request_toggle(),"main entrance close action starts")
 advance(door,.32)
 check(door.fraction>.3 and door.fraction<.7 and absf(door.leaves[0].pivot.rotation.y)>.2,"door animation moves through an intermediate hinge pose")
 advance(door,1)
 check(not door.is_open and is_equal_approx(door.fraction,1) and not door.is_processing(),"closed door settles and stops processing")
 var blocked:=door.resolve(Vector3(0,3.2,-10),Vector3(0,3.2,-10.4),.35)
 check(blocked.distance_to(Vector3(0,3.2,-10))>.1,"closed door blocks the player across its full aperture")
 var near:=h.to_global(Vector3(-.3,4.0,-10.6));var ray:=h.global_basis*Vector3(0,0,1)
 check(h.ray_t(near,ray,1)<1,"closed opaque door panels block bullets")
 check(h.actions().any(func(a:Dictionary)->bool:return a.text=="Open main entrance"),"closed door offers the open interaction")
 var accessible:=true
 for z in [-11.4,-8.6]:
  var eye:=h.to_global(Vector3(0,3.2+w.player.eye_h,z));var target:=door.interaction_pos();var delta:=target-eye
  accessible=accessible and delta.length()<2.1 and h.ray_t(eye,delta.normalized(),delta.length())>=delta.length()-.25
 check(accessible,"closed-door interaction is reachable and visible from both sides")
 var inside_eye:=h.to_global(Vector3(0,3.2+w.player.eye_h,-10));var handle:=door.interaction_pos();var toward:=handle-inside_eye
 check(h.actions().any(func(a:Dictionary)->bool:return a.get("medical_door_id","")=="main_entrance") and h.ray_t(inside_eye,toward.normalized(),toward.length(),"main_entrance")>=toward.length()-.25,"door cannot hide its own interaction while touching the player's camera")
 check(door.request_toggle(),"main entrance open action starts")
 advance(door,1)
 check(door.fraction<.001 and not door.touches(Vector3(0,3.2,-10),.35),"open door clears the aperture")
 w.player.position=h.to_global(Vector3(-.2,3.2,-10))+Vector3.UP*w.player.eye_h
 check(door.request_toggle(),"door accepts closing while player occupies the swing")
 advance(door,1)
 check(not door.is_open and is_equal_approx(door.fraction,1),"door completes closing through player contact")
 w.player.sim_on=true;w.player.sim_dir=h.global_basis*Vector3(0,0,-1);w.player._vel=Vector2.ZERO
 for frame in 60:w.player._move(1.0/60)
 w.player.sim_on=false
 check(h.to_local(w.player.position).z< -10.6 and not door._player_yield,"player can step clear and normal closed-door collision resumes")
 w.player.position=h.to_global(Vector3(5,3.2,-15))+Vector3.UP*w.player.eye_h
 check(not door.is_open,"door remains closed after player steps away")
 advance(door,1)
 var stock:StorageChest=h.stock.medical_5;stock.remove("cooking_pot",stock.count("cooking_pot"))
 var saved:Dictionary=JSON.parse_string(JSON.stringify(w._save_data()))
 check(not saved.medical_center.exterior_doors.main_entrance.open,"save stores exterior door states separately")
 w.queue_free();await process_frame;await process_frame;w=await build(saved);h=w.medical_center;door=h.exterior_doors.main_entrance
 check(not door.is_open and is_equal_approx(door.fraction,1),"reload restores closed pose and collision immediately")
 check(h.stock.medical_5.count("cooking_pot")==0,"moving the supply cabinet does not refill saved contents")
 check(h.bash_nearby_door(h.to_global(Vector3(0,3.2,-10.7)),150),"infected can damage the shut entrance")
 check(door.broken and door.is_open and not door.touches(Vector3(0,3.2,-10),.35),"breached door frees the route without crushing its attacker")
 var occupant:Zombie=w._add_zombie(h.to_global(Vector3(0,3.2,-9.5)),817791)
 var service:MedicalDoor=h.exterior_doors.service_entrance
 service.restore({"open":true})
 # A body in the lower doorway must also prevent closure.
 occupant.position=h.to_global(Vector3(-1,0,10.5));occupant.hp=0;occupant._die()
 w.player.position=h.to_global(Vector3(5,0,15))+Vector3.UP*w.player.eye_h
 check(not service.request_toggle(),"corpse in door swing prevents closing")
 door.restore({"open":false})
 w.player.position=h.to_global(Vector3(0,3.2,-7.7))+Vector3.UP*w.player.eye_h
 var attacker:Zombie=w._add_zombie(h.to_global(Vector3(0,3.2,-10.7)),817792)
 attacker._set_state(Zombie.State.CHASE)
 for frame in 40:attacker._process(.1)
 check(door.hp<120,"actual chasing infected damages the closed main door through its movement/brain integration")
 door.restore({"open":true});w.player.position=h.to_global(Vector3(5,3.2,-15))+Vector3.UP*w.player.eye_h
 attacker.queue_free();await process_frame
 door.request_toggle();advance(door,.25)
 check(door.state_dict().open,"saving an interrupted swing restores open instead of trapping an occupant")
 var fraction:=door.fraction;var pivot:Node3D=door.leaves[0].pivot
 w.player.position=h.to_global(pivot.transform*Vector3(.20,0,float(door.leaves[0].span)*.5))+Vector3.UP*w.player.eye_h
 door._process(1.0/60)
 check(door.fraction>fraction,"animation continues when player enters the moving leaf's path")
 w.player.position=h.to_global(Vector3(5,3.2,-15))+Vector3.UP*w.player.eye_h
 advance(door,1)
 check(is_equal_approx(door.fraction,1),"contact-tolerant door finishes its full swing")
 w.queue_free();await process_frame;SaveGame.pending={}
 print("HOSPITAL_DOORS_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
