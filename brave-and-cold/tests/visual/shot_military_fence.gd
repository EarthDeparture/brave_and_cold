extends "res://tests/test_town_life.gd"
var w:Node3D
var cam:Camera3D
var old:Node3D
var fresh:Array[Node]=[]
func shot(id:String,eye:Vector3,target:Vector3)->void:
 cam.position=eye;cam.look_at(target);cam.make_current();w.terrain.set_camera(cam)
 w.player.position=eye
 for i in 55:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/fence-"+id+".png")
 print("FENCE_SHOT ",id)
func sample()->Dictionary:
 for i in 80:await process_frame
 var gpu:=0.0;var cpu:=0.0
 for i in 100:
  await process_frame
  gpu+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
  cpu+=Performance.get_monitor(Performance.TIME_PROCESS)*1000
 return {"gpu":gpu/100,"cpu":cpu/100,"draws":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
func baseline()->void:
 old=Node3D.new();w.outpost.add_child(old);old.name="PreviousFenceBenchmark"
 var posts:PackedVector3Array=w.outpost.get_meta("fence_posts");var bays:Array=w.outpost.get_meta("fence_bays")
 var post_xf:Array[Transform3D]=[];var rail_xf:Array[Transform3D]=[]
 for p:Vector3 in posts:post_xf.append(Transform3D(Basis.IDENTITY,p+Vector3.UP*1.1))
 for bay:Dictionary in bays:
  var a:Vector3=bay.a;var b:Vector3=bay.b;var d:=b-a
  var bs:=Basis.looking_at(d.normalized(),Vector3.UP).scaled(Vector3(1,1,d.length()))
  for y:float in [.35,2.25]:rail_xf.append(Transform3D(bs,(a+b)*.5+Vector3.UP*y))
 var pm:=BoxMesh.new();pm.size=Vector3(.09,2.4,.09);pm.material=MilitaryFence._material(Color(.20,.21,.22))
 var rm:=BoxMesh.new();rm.size=Vector3(.05,.05,1);rm.material=pm.material
 MilitaryFence._batch(old,"OldPosts",pm,post_xf,500);MilitaryFence._batch(old,"OldRails",rm,rail_xf,500);old.hide()
func run()->void:
 root.size=Vector2i(1920,1080);root.disable_3d=true;Engine.max_fps=60
 w=await build();w.out_path="";w._autosave_t=-10000
 w.clock.time_scale=0;w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 w.hud.hide();w.viewmodel.hide();w.player.god=true
 Settings.graphics="quality";Settings.aa="msaa4";Settings.render_res="native";Settings.apply_graphics(root);root.use_taa=true
 cam=Camera3D.new();root.add_child(cam);cam.fov=62;cam.far=3000;root.disable_3d=false
 for node:Node in w.outpost.get_children():
  if node is MultiMeshInstance3D and node.name.begins_with("Fence"):fresh.append(node)
 baseline()
 var bays:Array=w.outpost.get_meta("fence_bays");var selected:Dictionary=bays[8]
 var a:Vector3=selected.a;var b:Vector3=selected.b;var xf:=MilitaryFence.bay_transform(a,b,2.4);var middle:Vector3=(a+b)*.5;var normal:=xf.basis.z;var tangent:=xf.basis.x.normalized()
 await shot("close",middle-normal*6-tangent*1+Vector3.UP*1.8,middle+tangent*.4+Vector3.UP*1.15)
 await shot("detail",a-normal*1.25+tangent*.6+Vector3.UP*2.5,a+tangent*.2+Vector3.UP*2.1)
 await shot("distance",middle-normal*55+Vector3.UP*5,middle+Vector3.UP*1.3)
 await shot("overview",middle-normal*9-tangent*10+Vector3.UP*2.7,middle+tangent*7+Vector3.UP*1.1)
 RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
 # Allow shader compilation / readback / forest streaming to settle before A/B.
 for i in 160:await process_frame
 var measures:Array=[]
 for pass_id in 4:
  var use_new:=pass_id%2==1
  for n:Node3D in fresh:n.visible=use_new
  old.visible=not use_new
  var result:=await sample();result.variant="welded" if use_new else "previous";measures.append(result)
  print("FENCE_PERF ",result)
 var file:=FileAccess.open("res://shots/military/fence-performance.json",FileAccess.WRITE);file.store_string(JSON.stringify(measures," "));file.close()
 print("FENCE_VISUAL complete");quit()
