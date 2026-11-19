extends SceneTree
var failures:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,why:String)->void:
 checks+=1
 if not ok:failures+=1;push_error("FAIL "+why)
 else:print("PASS "+why)
func freeze(n:Node)->void:
 n.set_process(false);n.set_physics_process(false)
 for c:Node in n.get_children():freeze(c)
func build(saved:Dictionary={})->Node3D:
 SaveGame.pending=saved;var w:Node3D=load("res://world/game_world.gd").new();root.add_child(w)
 for f in 800:
  await process_frame
  if w.collapse!=null and w.reading!=null:break
 freeze(w);w.out_path="test-no-autosave";return w
func run()->void:
 create_timer(160).timeout.connect(func()->void:quit(2));var w:Node3D=await build();var c:Clinic=w.collapse.clinic
 check(c!=null,"survey finds a buildable clinic near the existing town")
 if c==null:quit(1);return
 check(c.global_position.distance_to(w.stores[0].global_position)<100,"clinic is a connected town destination")
 check(w.player.cabins.has(c) and w._building_list().has(c),"clinic participates in walking, sight and projectile collision")
 check(c.stock.size()==3 and c.stock[0].count("bandage")==5,"three rooms have actual finite supply inventories")
 # Troy 11-07: every room reachable from the front door with the rear exit shut (capsule r .35 swept walk)
 var was_rear:=c.rear_open;c.rear_open=false
 var reach:=func(pts:Array)->bool:
  var at:Vector2=pts[0]
  for i in range(1,pts.size()):
   var to:Vector2=pts[i]
   for k in 60:
    var nxt:Vector2=at.move_toward(to,.05)
    var g:=c.to_global(Vector3(nxt.x,.3,nxt.y));var r:Vector2=c.resolve(g.x,g.z,.35);var lr:=c.to_local_xz(r.x,r.y)
    at=lr
    if at.distance_to(to)<.06:break
   if at.distance_to(to)>.15:return false
  return true
 check(reach.call([Vector2(0,4.4),Vector2(0,2.6),Vector2(-2.5,1.2),Vector2(-2.5,-1.4),Vector2(-4.1,-1.6)]),"front door -> supply room shelves without the rear exit")
 check(reach.call([Vector2(0,4.4),Vector2(0,2.6),Vector2(.4,1.1),Vector2(2.2,1.1),Vector2(3.4,.1)]),"front door -> exam room")
 check(reach.call([Vector2(-2.5,-1.4),Vector2(-2.0,-.3),Vector2(-.8,-.3)]),"staff space behind the reception counter, from the supply door")
 check(reach.call([Vector2(-2.5,-1.4),Vector2(-2.5,-3.3)]),"supply room -> rear exit")
 c.rear_open=was_rear
 var visible_ramps:=0
 for child:Node in c.get_children():
  if not child is MeshInstance3D:continue
  visible_ramps+=1;var ramp:Array=c.ramps[visible_ramps-1]
  var vertices:PackedVector3Array=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
  var normals:PackedVector3Array=child.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
  var aligned:=true
  for i in 6:
   var pt:Vector3=child.global_transform*vertices[i];var height:float=c.floor_at(pt.x,pt.z,0)
   # The exact side boundary is excluded by the controller's strict width test.
   var mid:Vector3=pt.lerp((ramp[0] as Vector3).lerp(ramp[1],.5),.01)
   height=c.floor_at(mid.x,mid.z,0)
   aligned=aligned and absf(mid.y-height)<.002 and (child.global_basis*normals[i]).y>.8
  check(aligned,"visible ramp top coincides with the walking surface and faces upward")
 check(visible_ramps==2,"both clinic exits have correctly transformed visible ramps")
 var scene_count:int=w.forest.felled.size();check(scene_count==0,"construction clearing does not impersonate player-felled trees")
 for side:Array in [[0,1],[-2.5,-1]]:
  var prior:=NAN
  for k in 81:
   var lp:=Vector3(side[0],.3,side[1]*(2.8+k*.05));var p:=c.to_global(lp);var h:float=w.player.ground_at(p.x,p.z)
   if not is_nan(prior):check(absf(h-prior)<.12,"entrance floor has no ledge along five-centimetre travel steps")
   prior=h
 c.door_open=true;c.rear_open=true
 for lp:Vector3 in [Vector3(0,0,3.8),Vector3(-2.5,0,-3.8),Vector3(1,0,1.05),Vector3(-2.5,0,-.7)]:
  var pt:=c.to_global(lp);check(c.resolve(pt.x,pt.z,.25).distance_to(Vector2(pt.x,pt.z))<.001,"exit and partition circulation remain unobstructed")
 var n:=c.stock[0].count("bandage");w.chest_take(c.stock[0],"bandage",2);check(c.stock[0].count("bandage")==n-2,"medical supplies are withdrawn exactly once")
 w.opening_zombie_count=40;check(w.pop.count_alive()==0,"normal assignment begins without infected")
 var identity:int=w.pop._next_id;var reserve_goal:int=w.pop.reserve_target
 for step in reserve_goal+1:w.pop._prepare_reserve()
 check(w.pop.pool.size()==reserve_goal and w.pop.count_alive()==0 and w.pop._next_id==identity,"real-model preparation leaves fresh opening population and identity unchanged")
 check(w.zombies.is_empty() and w.pop.all_alive().is_empty(),"actual prepared actors stay outside world population and save records")
 var plan:Array=w.opening_state.infected_cohorts();w.opening_state.last_s=float(plan[0].at_s)-1;w.collapse.update(0);check(w.pop.count_alive()==0 and w.collapse.stage==0 and w.collapse.clinic.collapse_phase==1,"W20: the working morning has no infected; the clinic still runs its fever routine")
 w.opening_state.last_s=float(plan[0].at_s);w.collapse.update(0);check(w.pop.count_alive()==2 and w.collapse.stage==1,"first cohort (road strays) is sparse instead of full map population")
 w.opening_state.last_s=float(plan[1].at_s)-1;w.collapse.update(0);check(w.collapse.clinic.collapse_phase==2 and w.collapse._triage.visible,"W20: yard triage just before the clinic attack, despite the early strays")
 w.collapse.update(0);check(w.pop.count_alive()==2,"repeated updates do not refill issued cohort")
 for entry:Dictionary in w.pop.all_alive():check(Vector2(entry.x,entry.z).distance_to(Vector2(w.player.position.x,w.player.position.z))>=120,"arrival is outside player observation distance")
 w.opening_state.last_s=float(plan[-1].at_s);w.collapse.update(0);check(w.pop.count_alive()==40 and w.collapse.stage==5,"five cohorts issue the exact configured total")
 check(w.collapse.clinic.collapse_phase==3 and not w.collapse._triage.visible and w.collapse._abandoned.visible,"clinic phase follows calendar rather than load time")
 var save:Dictionary=JSON.parse_string(JSON.stringify(w._save_data()));var loc:Vector3=c.position;w.queue_free();await process_frame;await process_frame
 w=await build(save);c=w.collapse.clinic
 check(c.position==loc and c.stock[0].count("bandage")==n-2,"clinic identity and withdrawals survive a full fresh-world reload")
 var count:int=w.pop.count_alive();w.collapse.update(0);check(w.collapse.stage==5 and w.pop.count_alive()==count,"restored issued cohorts cannot respawn kills")
 check(c.rear_open,"rear exit state survives reload")
 check(c._dressing_units[2].visible and not c._dressing_units[3].visible,"real-world reload restores individual finite dressing visibility")
 var pos:Vector3=w._ground(c.global_position.x+10,c.global_position.z+8);var z:Zombie=w._add_zombie(pos,71);z.set_process(false)
 check((z.v3 and z.anim.has_animation("attack") and z.anim.has_animation("death")) or (not z.v3 and z._knees.size()==2 and z._knees[0]!=null and z._elbows[0]!=null),"new infected is articulated (v3 clips, or the old nested knee / elbow joints)")
 z._animate(.1);z._attack_windup=.2;z._animate(.1);z.activate(pos,72);check(z._attack_windup<0 and ((z.v3 and z.clip=="idle") or (not z.v3 and z._arms[0].rotation==Vector3.ZERO)),"pool activation clears old attack and articulation state")
 z.set_process(false);z.state=Zombie.State.CHASE;z.rotation.y=0;w.player.position=pos+Vector3(0,1.6,-.65);var hp:float=w.player.health
 z._process(.1);check(w.player.health==hp and z._attack_windup>0,"attack begins with visible preparation rather than immediate damage")
 z._process(.3);check(w.player.health==hp-Zombie.DAMAGE and z.grabs==1,"damage lands once at the end of the attack wind-up")
 z._cd=0;z._process(.1);hp=w.player.health;w.player.position=pos+Vector3(0,1.6,-4);z._process(.3);check(w.player.health==hp,"moving beyond reach during the wind-up avoids the hit")
 var timings:Array[int]=[];z._die()
 for i in 20:
  var before:=Time.get_ticks_usec();z._death_pose(float(i)/19);timings.append(Time.get_ticks_usec()-before)
 timings.sort();print("REAL_WORLD_COLLAPSE_COST median_us=",timings[10]," max_us=",timings[-1])
 check(z.is_dead() and z._model.position.is_finite(),"corpse settlement works against actual terrain and building floors")
 print("FIRST_WEEK_COLLAPSE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
