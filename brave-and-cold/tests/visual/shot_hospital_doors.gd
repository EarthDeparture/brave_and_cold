extends "res://tests/visual/shot_hospital_fixtures.gd"
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 cam=Camera3D.new();root.add_child(cam);cam.fov=66;cam.far=3000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 if OS.get_cmdline_user_args().has("service_only"):
  await shot("service-clear",Vector3(0,1.69,14),Vector3(0,1.3,8.4))
  print("HOSPITAL_SERVICE_VISUAL complete");quit();return
 var door:MedicalDoor=w.medical_center.exterior_doors.main_entrance
 door.restore({"open":false})
 await shot("door-closed",Vector3(-3.3,4.89,-15.5),Vector3(0,4.7,-10))
 door.fraction=.5;door._pose()
 await shot("door-half",Vector3(-3.3,4.89,-15.5),Vector3(0,4.7,-10))
 door.restore({"open":true})
 await shot("door-open",Vector3(-3.3,4.89,-15.5),Vector3(0,4.7,-10))
 await shot("service-clear",Vector3(0,1.69,14),Vector3(0,1.3,8.4))
 print("HOSPITAL_DOORS_VISUAL complete");quit()
