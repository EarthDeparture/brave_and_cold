extends SceneTree
class SoundSpy extends Node:
 var calls:Array[Dictionary]=[]
 func play_at(id:String,_p:Vector3,_db:float,pitch:float,_unit:float,_range:float)->void:calls.append({"id":id,"pitch":pitch})
class Site extends Node3D:
 var terrain:Terrain3D
 var player:Player
 var audio:SoundSpy
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func run()->void:
 var site:=Site.new();root.add_child(site);site.audio=SoundSpy.new();site.add_child(site.audio)
 site.terrain=WorldEnvironmentBuilder.terrain(site,"res://data/terrain/valley_b","res://data/terrain/terrain_environment_assets.tres");site.terrain.set_physics_process(false)
 var b:=SouthRidgeBunker.new();site.add_child(b);b.configure(site.terrain);b.build(site);b.set_process(false)
 var lit:=true;var headroom:=true;var budget:=true
 for room:Dictionary in b.rooms:
  var center:Vector2=(room.rect as Rect2).get_center();var foot:=Vector3(center.x,float(room.y),center.y)
  var mount:=Vector3(center.x,float(room.y)+2.81,center.y)
  lit=lit and b.light_mounts.any(func(p:Transform3D)->bool:return p.origin.distance_to(mount)<.01)
  b.refresh_lights(b.to_global(foot))
  var active:int=b.lights.filter(func(light:OmniLight3D)->bool:return light.visible).size()
  budget=budget and active>=1 and active<=3
  headroom=headroom and b.ceiling_at_world(b.to_global(foot+Vector3.UP*1.7))-b.to_global(foot).y>2.6
 check(lit,"each of the twelve rooms has a mounted fixture")
 check(budget,"every room is lit while at most three interior shadow lights remain active")
 b.refresh_lights(b.to_global(Vector3(-7.2,0,29)))
 check(b.lights.any(func(light:OmniLight3D)->bool:return light.visible and light.position.z<21 and absf(light.position.y-.2)<.1),"stair half-landing light remains active when viewing the steps from the upper landing")
 check(headroom,"fixture guards retain standing and jumping ceiling clearance")
 check(b.fixture_shot_groups.size()==b.light_mounts.size(),"fixture shot parts are grouped by mount for broad-phase rejection")
 var fixture_batches:int=b.get_children().filter(func(node:Node)->bool:return str(node.name).begins_with("BulkheadStripBatch")).size()
 check(fixture_batches==4,"all mounted fixtures share four mesh/material batches")
 var fitted:=true;var dry_only:=true
 for prop:FurnitureProp in b.furniture:
  var room_id:String=prop.get_meta("bunker_room");var found:Array=b.rooms.filter(func(room:Dictionary)->bool:return room.id==room_id)
  if found.size()!=1:fitted=false;continue
  var r:Rect2=(found[0].rect as Rect2).grow(-.15);var p:=Vector2(prop.position.x,prop.position.z);var half:=Vector2(prop.dimensions.x,prop.dimensions.z)*.5
  fitted=fitted and r.has_point(p-half) and r.has_point(p+half)
  dry_only=dry_only and not ("WATER" in room_id or "HYDROPONICS" in room_id or "WASH" in room_id)
 check(fitted and b.furniture.size()==10,"all reused military tables fit their room with wall clearance")
 check(dry_only,"wooden tables stay out of reserved wet utility rooms")
 check(b.decorations.size()==1 and b.decorations[0].get_meta("bunker_room")=="B2  /  SLEEPING A","one retro computer set is placed in the sleeping-room corner")
 var pc:FurnitureProp=b.decorations[0];var pc_bounds:AABB=ItemPickup.visual_bounds(pc,pc)
 check(absf(pc.position.y+pc_bounds.position.y-(-8.0))<.015,"tower feet sit on the bunker floor rather than hovering below the desk")
 var world_box:AABB=pc.transform*pc_bounds
 check(world_box.position.z>20.125 and world_box.end.x<3.88,"computer, cords and wall outlet stay inside the room envelope")
 check(b.ray_t(pc.to_global(Vector3(0,.305,.4)),-b.global_basis.z,.5)<.5,"visible CRT glass has matching shot coverage")
 check(is_inf(b.ray_t(pc.to_global(Vector3(0,.60,.4)),-b.global_basis.z,.5)),"open air above the CRT remains shootable")
 var screen_found:=false
 for node:Node in pc.find_children("*","MeshInstance3D",true,false):
  for surface in node.mesh.get_surface_count():
   var material:Material=node.get_surface_override_material(surface)
   if material is ShaderMaterial and material.shader.resource_path=="res://world/shaders/retro_crt.gdshader":screen_found=true
 check(screen_found,"CRT display uses the supplied photograph through its dedicated screen material")
 var music:AudioStreamPlayer3D=pc.get_node("ComputerSpeakerMusic")
 check(music.playing and music.stream is AudioStreamWAV and absf(music.stream.get_length()-138.94)<.01,"supplied full-length song is playing on the computer emitter")
 check(music.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and is_equal_approx(music.pitch_scale,1.0),"computer song loops at its original pitch")
 check(music.bus==GameAudio.WORLD_BUS and music.max_distance<=14,"computer music is positional world audio with bounded range")
 var room_mix:Dictionary=music.call("listener_mix",b.to_global(Vector3(1,-6.35,24.7)))
 var hall_mix:Dictionary=music.call("listener_mix",b.to_global(Vector3(1,-6.35,28.2)))
 var wall_mix:Dictionary=music.call("listener_mix",b.to_global(Vector3(7,-6.35,24.7)))
 var upstairs:Dictionary=music.call("listener_mix",b.to_global(Vector3(1,-2.35,24.7)))
 check(room_mix.db>hall_mix.db and hall_mix.db>wall_mix.db,"speaker music is clearer in its room, quieter at the doorway and muffled through walls")
 check(upstairs.db<=-80,"computer music cannot bleed through slabs onto another bunker level")
 var hl:MeshInstance3D=b.get_node("HalfLifePoster/PrintedPaper");var cs:MeshInstance3D=b.get_node("CounterStrikePoster/PrintedPaper")
 check(absf(hl.mesh.size.x/hl.mesh.size.y-400.0/550)<.001 and absf(cs.mesh.size.x/cs.mesh.size.y-452.0/678)<.001,"supplied promotional poster aspect ratios remain intact")
 var origin:=b.to_global(Vector3(1,-2.5,29.7));var forward:=b.global_basis.z
 check(is_inf(b.ray_t(origin,forward,1.9)),"a shot above the workshop table passes through open air")
 check(is_inf(b.ray_t(b.to_global(Vector3(1,-3.6,29.7)),forward,1.9)),"a shot below the workshop tabletop passes between its legs")
 check(b.ray_t(b.to_global(Vector3(1,-3.2575,29.7)),forward,1.9)<1.9,"the visible workshop tabletop stops a shot")
 var high:=b.to_global(Vector3(1,0,31.25));var q:=b.resolve_at(high,b.to_global(Vector3(1,0,31.21)),.35)
 check(q.distance_to(Vector2(high.x,high.z))<.01,"table walking collision cannot block another vertical level")
 var moved:Vector3=b.safe_saved_feet(Vector3(1,-4,31.25))
 check(b._saved_feet_clear(moved) and absf(moved.y+4)<.01 and Rect2(-2,27,6,5).has_point(Vector2(moved.x,moved.z)),"an older save inside a newly added bench relocates safely within the same room and level")
 var door:MedicalDoor=b.exterior_doors.main_entrance;door.restore({"open":false});door.request_toggle()
 for i in 50:door._process(1.0/60)
 door.request_toggle()
 for i in 50:door._process(1.0/60)
 check(site.audio.calls.map(func(call:Dictionary)->String:return call.id)==["door_open","door_swing","door_shut"],"door audio separates release, swing and final frame impact without duplicate latches")
 check(site.audio.calls.all(func(call:Dictionary)->bool:return is_equal_approx(float(call.pitch),1.0)),"recorded door mechanisms retain their natural pitch")
 for id in ["door_open","door_swing","door_shut","gate_hinge","gate_latch","gate_stop"]:
  var stream:=Sfx.get_stream(id)
  check(stream!=null and stream.get_length()>.2 and stream.get_length()<.8,"recorded mechanical clip loads: "+id)
 print("BUNKER_FURNISHINGS_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
