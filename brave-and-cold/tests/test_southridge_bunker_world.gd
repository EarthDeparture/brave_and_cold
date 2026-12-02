extends "res://tests/test_town_life.gd"
func walk(w:Node3D,start:Vector3,finish:Vector3)->bool:
 var b:SouthRidgeBunker=w.southridge_bunker;var p:Player=w.player
 p.position=b.to_global(start)+Vector3.UP*p.eye_h;p.reset_jump();p._vel=Vector2.ZERO;p._camera_ground=NAN;p.sim_on=true;p.sim_sprint=false;p.admin_cursor=false;p.god=true
 var target:=b.to_global(finish)
 for frame in 20000:
  var foot:=p.position-Vector3.UP*p.eye_h
  if foot.distance_to(target)<.4:p.sim_on=false;return true
  var next:=b.route_climb(foot,target)
  if next==Vector3.INF:next=target # Exterior movement no longer needs the bunker route.
  var delta:=next-foot;delta.y=0;p.sim_dir=delta.normalized();p._move(1.0/60)
 print("BUNKER_PLAYER_STOP ",b.to_local(p.position-Vector3.UP*p.eye_h)," target ",finish)
 p.sim_on=false;return false
func run()->void:
 create_timer(240).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 var w:Node3D=await build();var b:SouthRidgeBunker=w.southridge_bunker
 check(not b.exterior_doors.main_entrance.is_open,"new bunker entrance starts closed without replacing saved door states")
 w.player.position=b.to_global(Vector3(0,0,6.8))+Vector3.UP*w.player.eye_h
 var entry_targets:Array=b.actions().filter(func(a:Dictionary)->bool:return a.get("bunker_door_id","")=="main_entrance")
 check(entry_targets.size()==2 and entry_targets[0].pos.distance_to(entry_targets[1].pos)>1.0,"both closed door leaves have separate panel targets")
 if entry_targets.size()==2:
  for leaf_index in 2:
   var target_pos:Vector3=entry_targets[leaf_index].pos
   var direction:Vector3=(target_pos-w.player.position).normalized()
   w.player.yaw=atan2(-direction.x,-direction.z);w.player.pitch=asin(direction.y)
   check(w._aim_ok(target_pos,2.1,.38) and not w._aim_ok(entry_targets[1-leaf_index].pos,2.1,.38),"looking at leaf %d selects that leaf rather than the opposite panel"%leaf_index)
 var entry_action:Dictionary=b.actions()[0]
 entry_action.act.call()
 for i in 50:b.exterior_doors.main_entrance._process(1.0/60)
 check(b.exterior_doors.main_entrance.is_open and b.exterior_doors.main_entrance.fraction<.01,"existing entrance interaction opens the solid service doors")
 var open_targets:Array=b.actions().filter(func(a:Dictionary)->bool:return a.get("bunker_door_id","")=="main_entrance")
 check(open_targets.size()==2 and open_targets[0].pos.distance_to(open_targets[1].pos)>2.0,"either open leaf exposes a separate close target")
 if open_targets.size()==2:
  w.player.position=b.to_global(Vector3(0,0,7.0))+Vector3.UP*w.player.eye_h
  check(open_targets[0].pos.distance_to(w.player.position)<2.1 and open_targets[1].pos.distance_to(w.player.position)<2.1,"both open leaves can be reached from the entrance")
  open_targets[1].act.call()
  for i in 50:b.exterior_doors.main_entrance._process(1.0/60)
  check(not b.exterior_doors.main_entrance.is_open and b.exterior_doors.main_entrance.fraction>.99,"second leaf closes the paired doors")
  b.actions()[0].act.call()
  for i in 50:b.exterior_doors.main_entrance._process(1.0/60)
 check(walk(w,Vector3(0,b.approach_y,-4),Vector3(7,-12,31.7)),"actual player enters and descends all three levels into a room")
 check(walk(w,Vector3(7,-12,31.7),Vector3(0,b.approach_y,-4)),"actual player returns through all stairs to the exterior")
 var target:=Vector3(7,-8,31.7);w.player.position=b.to_global(target)+Vector3.UP*w.player.eye_h
 check(absf(w.player.ground_at(w.player.position.x,w.player.position.z)-b.to_global(target).y)<.01,"player floor query wins over the mountain above")
 check(w.player.is_under_roof() and w.player.is_sheltered(),"bunker participates in shelter and precipitation cover")
 var music:AudioStreamPlayer3D=b.decorations[0].get_node("ComputerSpeakerMusic")
 var before_music_position:Vector3=w.player.position;var before_music_setting:float=Settings.music
 w.player.position=b.to_global(Vector3(1,-8,24.7))+Vector3.UP*w.player.eye_h;Settings.music=.7;music.call("_process",1.0)
 check(music.playing and music.volume_db> -20,"actual player hears the supplied song when entering the computer room")
 Settings.music=0;music.call("_process",1.0)
 check(music.volume_db<= -79.9,"music volume mute silences the computer speakers")
 Settings.music=before_music_setting;w.player.position=before_music_position
 w.snowfall._mask_position=Vector3.INF;w.snowfall._update_shelter_masks()
 var flakes_masked:=true
 for floor_y in [-4,-8,-12]:
  var point:=b.to_global(Vector3(7,floor_y+1.5,31.7));var covered:=false
  for i in w.snowfall._shelter_frames.size():
   var frame:Vector4=w.snowfall._shelter_frames[i];var bounds:Vector4=w.snowfall._shelter_bounds[i]
   var dx:float=point.x-frame.x;var dz:float=point.z-frame.y
   if absf(frame.z*dx-frame.w*dz)<bounds.x and absf(frame.w*dx+frame.z*dz)<bounds.y and point.y>bounds.z and point.y<bounds.w:covered=true
  flakes_masked=flakes_masked and covered
 check(flakes_masked and w.snowfall._shelter_frames.size()<=16,"snow particle masks cover all buried levels within the existing shader budget")
 var drops_ok:=true
 for y in [-4,-8,-12]:
  w.player.position=b.to_global(Vector3(7,y,31.7))+Vector3.UP*w.player.eye_h;w.player.yaw=b.rotation.y
  var placement:Dictionary=w.find_item_drop("beans",1)
  drops_ok=drops_ok and not placement.is_empty()
  if not placement.is_empty():drops_ok=drops_ok and absf(b.to_local(placement.transform.origin).y-y)<.1
 check(drops_ok,"ordinary item drops find the correct underground floor on every level")
 w.player.position=b.to_global(target)+Vector3.UP*w.player.eye_h
 var actor:Zombie=w._add_zombie(b.to_global(Vector3(0,0,9)),834192);actor._set_state(Zombie.State.CHASE)
 var reached:=0.0
 for frame in 7000:
  actor._target=b.route_climb(actor.position,w.player.position-Vector3.UP*w.player.eye_h)
  if actor._target==Vector3.INF:break
  actor._move(1,.05);reached=minf(reached,b.to_local(actor.position).y)
  if reached< -7.8:break
 check(reached< -7.8,"actual infected can descend stairs rather than snapping to the hillside")
 actor.position=b.to_global(Vector3(7,-8,31.7))
 check(absf(actor._corpse_floor(actor.position+Vector3.UP*1.5)-actor.position.y)<.01,"corpse contact probes stay on the underground floor")
 actor.queue_free();await process_frame
 var door:MedicalDoor=b.exterior_doors.main_entrance;door.restore({"open":false})
 check(b.ray_t(b.to_global(Vector3(0,1.2,7)),b.global_basis.z,3)<3,"closed entrance blocks shots through its visible leaves")
 door.restore({"open":true})
 check(is_inf(b.ray_t(b.to_global(Vector3(0,1.2,7)),b.global_basis.z,3)),"open entrance clears the visible opening")
 door.restore({"open":false})
 var saved:Dictionary=JSON.parse_string(JSON.stringify(w._save_data()))
 check(saved.bunker_location.get("feet",[]).size()==3,"save records underground floor height and local position")
 var before:Vector3=w.player.position
 w.queue_free();await process_frame;await process_frame;w=await build(saved);b=w.southridge_bunker
 check(w.player.position.distance_to(before)<.03,"reload restores the exact underground level rather than the terrain surface")
 check(not b.exterior_doors.main_entrance.is_open,"entrance door state survives reload")
 var no_mark:bool=not w._world_landmarks().any(func(l:Dictionary)->bool:return "bunker" in str(l.id))
 check(no_mark,"hidden bunker does not announce itself on the map")
 w.queue_free();await process_frame;SaveGame.pending={};print("BUNKER_WORLD_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
