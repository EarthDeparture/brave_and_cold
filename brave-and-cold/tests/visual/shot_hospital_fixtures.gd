extends "res://tests/visual/shot_hospital_layout.gd"
func shot(id:String,at:Vector3,look:Vector3)->void:
 var h:HillsideMedical=w.medical_center
 cam.position=h.to_global(at);cam.look_at(h.to_global(look));cam.make_current();w.terrain.set_camera(cam);w.player.position=cam.position
 for i in 50:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/hospital-fixtures-"+id+".png");print("HOSPITAL_FIXTURES_SHOT ",id)
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 cam=Camera3D.new();root.add_child(cam);cam.fov=66;cam.far=3000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 if OS.get_cmdline_user_args().has("fixture_details"):
  await shot("stair-door",Vector3(-7.0,4.89,3.6),Vector3(-8.6,5.0,3.6))
  await shot("exit-sign",Vector3(12.6,8.09,5.0),Vector3(15.0,8.2,7.3))
  print("HOSPITAL_FIXTURES_DETAILS complete");quit();return
 await shot("entrance",Vector3(-5.8,5.4,-19.5),Vector3(0,5.0,-11))
 await shot("clinical-door",Vector3(-3.95,4.89,-2.4),Vector3(-3.95,4.55,2.4))
 await shot("corridor",Vector3(1,4.89,0),Vector3(10,4.8,.3))
 await shot("stair-door",Vector3(-7.0,4.89,3.6),Vector3(-8.6,5.0,3.6))
 await shot("escape",Vector3(19.8,8.3,9.8),Vector3(15.0,7.7,7.3))
 await shot("exit-sign",Vector3(12.6,8.09,5.0),Vector3(15.0,8.2,7.3))
 await shot("service",Vector3(4,2.0,16.8),Vector3(0,1.6,10))
 print("HOSPITAL_FIXTURES_VISUAL complete");quit()
