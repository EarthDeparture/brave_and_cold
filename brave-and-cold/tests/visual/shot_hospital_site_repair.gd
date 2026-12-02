extends "res://tests/visual/shot_hospital_fixtures.gd"
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 cam=Camera3D.new();root.add_child(cam);cam.fov=66;cam.far=3000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 await shot("site-ground",Vector3(26,1.9,18),Vector3(12,1.3,10))
 await shot("site-apron",Vector3(6,1.69,19),Vector3(0,1.3,10))
 await shot("site-aerial",Vector3(34,27,38),Vector3(10,3,2))
 await shot("site-route",Vector3(28,65,8),Vector3(24,0,4))
 print("HOSPITAL_SITE_VISUAL complete");quit()
