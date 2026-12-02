extends "res://tests/test_town_life.gd"
var w:Node3D
var camera:Camera3D
var stage:="baseline"
var detail_only:=false
var records:Array[Dictionary]=[]
func clear_camera(room:Dictionary,wanted:Vector3)->Vector3:
 var r:Rect2=room.rect;var best:=Vector3.INF;var distance:=INF
 for ix in 11:
  for iz in 9:
   var p:=Vector3(r.position.x+.65+ix*.45,float(room.y),r.position.y+.65+iz*.45);var blocked:=false
   for part:Dictionary in w.southridge_bunker._block:
    if p.y+1.75<float(part.y0) or p.y>=float(part.y1)-.1:continue
    if (part.r as Rect2).grow(.36).has_point(Vector2(p.x,p.z)):blocked=true;break
   if not blocked and p.distance_squared_to(wanted)<distance:best=p;distance=p.distance_squared_to(wanted)
 return best+Vector3.UP*1.65
func shot(id:String,position:Vector3,target:Vector3)->void:
 var b:SouthRidgeBunker=w.southridge_bunker
 camera.position=b.to_global(position);camera.look_at(b.to_global(target));camera.make_current();w.player.position=camera.position;w.terrain.set_camera(camera)
 var ground:float=b.floor_at_world(camera.position-Vector3.UP*1.65)
 if is_nan(ground):ground=b.floor_at_world(camera.position-Vector3.UP*.6)
 b.refresh_lights(Vector3(camera.position.x,ground,camera.position.z) if not is_nan(ground) else camera.position-Vector3.UP)
 for i in 16:await process_frame
 await RenderingServer.frame_post_draw
 var path:String="res://shots/bunker-rooms/"+stage+"/"+id+".png"
 root.get_texture().get_image().save_png(path)
 records=records.filter(func(record:Dictionary)->bool:return record.id!=id)
 records.append({"id":id,"position":[position.x,position.y,position.z],"target":[target.x,target.y,target.z],"path":path})
 print("BUNKER_ROOM_SHOT ",stage," ",id)
func run()->void:
 for arg:String in OS.get_cmdline_user_args():
  if arg.begins_with("stage="):stage=arg.trim_prefix("stage=")
  if arg=="detail_only=1":detail_only=true
 if detail_only and FileAccess.file_exists("res://shots/bunker-rooms/"+stage+"/views.json"):
  records.assign(JSON.parse_string(FileAccess.get_file_as_string("res://shots/bunker-rooms/"+stage+"/views.json")))
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/bunker-rooms/"+stage))
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 camera=Camera3D.new();root.add_child(camera);camera.fov=74;camera.far=1000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 for room:Dictionary in w.southridge_bunker.rooms:
  if detail_only and room.id!="B2  /  SLEEPING A":continue
  var r:Rect2=room.rect;var y:float=room.y;var center:=Vector3(r.get_center().x,y+1.0,r.get_center().y)
  var id:String=room.id.replace(" / ","_").replace("  ","_").replace(" ","_").replace("/","-")
  await shot(id+"_a",clear_camera(room,Vector3(r.position.x+.65,y,r.position.y+.65)),center)
  await shot(id+"_b",clear_camera(room,Vector3(r.end.x-.65,y,r.end.y-.65)),center)
  await shot(id+"_door",room.door+Vector3(0,1.65,float(room.side)*.85),center)
 camera.fov=60
 await shot("retro_hero",Vector3(3.10,-6.70,21.72),Vector3(2.95,-6.98,20.9))
 await shot("retro_room",Vector3(1.5,-6.35,23),Vector3(2.55,-6.75,20.9))
 await shot("retro_keyboard",Vector3(3.13,-6.72,21.47),Vector3(2.95,-7.225,21.14))
 await shot("retro_tower",Vector3(3.50,-7.4,21.7),Vector3(2.7,-7.65,20.9))
 await shot("stairs_overview",Vector3(-7.2,1.7,29),Vector3(-8,-3,23))
 await shot("stairs_landing",Vector3(-8.6,-.35,22),Vector3(-5.4,-.35,20.5))
 var f:=FileAccess.open("res://shots/bunker-rooms/"+stage+"/views.json",FileAccess.WRITE);f.store_string(JSON.stringify(records,"  "));f.close()
 print("BUNKER_ROOM_CAPTURE_COMPLETE ",records.size());quit()
