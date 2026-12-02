extends "res://tests/test_town_life.gd"
var w:Node3D
var cam:Camera3D
func shot(id:String,room:OutpostHQ,at:Vector3,look:Vector3)->void:
 cam.position=room.to_global(at);cam.look_at(room.to_global(look));cam.make_current();w.terrain.set_camera(cam);w.player.position=cam.position
 for i in 55:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/table-"+id+".png");print("UTILITY_TABLE_SHOT ",id)
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=12;w.sky_rig.apply_hour(12);w.weather.lock_state(Weather.S.CLEAR)
 cam=Camera3D.new();root.add_child(cam);cam.fov=62;cam.far=2000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 var bar:OutpostHQ;var rec:OutpostHQ;var mess:OutpostHQ
 for room:OutpostHQ in w.outpost.interiors:
  match room.building_id:
   "bar1":bar=room
   "bar2":rec=room
   "mess":mess=room
 await shot("barracks",bar,Vector3(-4.8,1.85,2.5),Vector3(-6.5,.95,.6))
 await shot("underside",bar,Vector3(-5.1,.65,1.65),Vector3(-6.6,.65,.6))
 await shot("compact",rec,Vector3(5.4,1.85,.75),Vector3(7.6,.95,2.3))
 await shot("mess",mess,Vector3(.4,1.85,2.1),Vector3(-2.6,.95,.7))
 if OS.get_cmdline_user_args().has("measure"):await compare()
 print("UTILITY_TABLE_VISUAL complete");quit()

func sample()->Dictionary:
 for i in 80:await process_frame
 var gpu:=0.0;var cpu:=0.0
 for i in 140:
  await process_frame
  gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
  cpu+=Performance.get_monitor(Performance.TIME_PROCESS)*1000
 return {"gpu_ms":gpu/140,"process_ms":cpu/140,"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
func compare()->void:
 var swaps:Array[Dictionary]=[]
 for room:OutpostHQ in w.outpost.interiors:
  if room.furniture.is_empty():continue
  var doc:=GLTFDocument.new();var state:=GLTFState.new()
  var error:=doc.append_from_file("res://shots/military/table-before-"+room.building_id+".glb",state)
  if error!=OK:print("FAIL table baseline load ",error);quit(1);return
  var previous:Node3D=doc.generate_scene(state);room.add_child(previous);w.outpost._skin(previous,1500);previous.hide()
  swaps.append({"room":room,"previous":previous,"current":room.get_child(0)})
 RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
 for i in 120:await process_frame
 var results:Array=[]
 for pass_id in 4:
  var current:=pass_id%2==1
  for item:Dictionary in swaps:
   item.previous.visible=not current;item.current.visible=current
   for prop:FurnitureProp in item.room.furniture:prop.visible=current
  var result:=await sample();result.variant="reusable" if current else "baked_previous";results.append(result);print("TABLE_PERF ",result)
 var file:=FileAccess.open("res://shots/military/table-performance.json",FileAccess.WRITE);file.store_string(JSON.stringify(results," "));file.close()
