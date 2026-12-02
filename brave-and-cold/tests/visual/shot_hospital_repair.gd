extends SceneTree
var w:Node3D
var cam:Camera3D
func _initialize()->void:call_deferred("run")
func shot(id:String,eye:Vector3,target:Vector3)->void:
 w.player.position=eye;w.player._ready_ground=true
 w.player.yaw=0;w.player.pitch=0
 cam.position=eye;cam.look_at(target);cam.make_current();w.terrain.set_camera(cam)
 for frame in 80:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/repair-"+id+".png")
 print("HOSPITAL_REPAIR_SHOT ",id)
func run()->void:
 root.size=Vector2i(1920,1080);root.disable_3d=true;Engine.max_fps=60
 SaveGame.pending={};seed(20261127)
 w=load("res://world/game_world.gd").new();root.add_child(w)
 for frame in 3000:
  await process_frame
  if w.built:break
 if not w.built:quit(2);return
 w.out_path="";w._frames=1000;w._autosave_t=-10000
 w.player.frozen=true;w.player.sim_on=false;w.player.god=true;w.pop.enabled=false
 for z:Zombie in w.zombies:z.set_process(false)
 w.clock.time_scale=0;w.clock.hour=14;w.weather.lock_state(Weather.S.CLEAR);w.sky_rig.apply_hour(14)
 w.hud.hide();w.viewmodel.hide()
 Settings.graphics="quality";Settings.aa="msaa4";Settings.render_res="native";Settings.apply_graphics(root);root.use_taa=true
 cam=Camera3D.new();cam.fov=60;cam.far=4000;root.add_child(cam);root.disable_3d=false
 var h:HillsideMedical=w.medical_center;var d:MedicalDrive=h.drive
 if OS.get_cmdline_user_args().has("court_only"):
  await shot("turning-court",h.to_global(Vector3(0,17,-25)),h.to_global(Vector3(0,3.2,-14)))
  print("HOSPITAL_TURNING_COURT_VISUAL complete");quit();return
 var q:=Vector3(d.junction.x,w._ground_y(d.junction.x,d.junction.y),d.junction.y)
 var side:=Vector3(d.junction_side.x,0,d.junction_side.y);var tangent:=Vector3(d.junction_tangent.x,0,d.junction_tangent.y)
 await shot("junction",q+side*23+tangent*22+Vector3.UP*15,q+side*12+Vector3.UP*3)
 await shot("approach",h.to_global(Vector3(42,29,64)),h.to_global(Vector3(0,3,12)))
 await shot("turning-court",h.to_global(Vector3(0,17,-25)),h.to_global(Vector3(0,3.2,-14)))
 await shot("reception",h.to_global(Vector3(0,4.85,-3.7)),h.to_global(Vector3(0,4.3,-8.5)))
 await shot("ward",h.to_global(Vector3(8.8,8.05,3.9)),h.to_global(Vector3(7.3,7.3,6.5)))
 await shot("corridor",h.to_global(Vector3(-8.5,4.85,0)),h.to_global(Vector3(8.5,4.85,0)))
 await shot("service",h.to_global(Vector3(0,1.65,5.5)),h.to_global(Vector3(-5,1,9)))
 print("HOSPITAL_REPAIR_VISUAL complete");quit()
