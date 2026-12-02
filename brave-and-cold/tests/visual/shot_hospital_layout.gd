extends "res://tests/test_town_life.gd"
var w:Node3D
var cam:Camera3D
func shot(id:String,at:Vector3,look:Vector3)->void:
 var h:HillsideMedical=w.medical_center
 cam.position=h.to_global(at);cam.look_at(h.to_global(look));cam.make_current();w.terrain.set_camera(cam);w.player.position=cam.position
 for i in 50:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/hospital-layout-"+id+".png");print("HOSPITAL_LAYOUT_SHOT ",id)
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 cam=Camera3D.new();root.add_child(cam);cam.fov=66;cam.far=3000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 await shot("uphill",Vector3(-20,12,-24),Vector3(0,5,-3))
 await shot("downhill",Vector3(34,16,35),Vector3(0,4,2))
 await shot("reception",Vector3(0,4.89,-12.5),Vector3(0,4.65,-3))
 await shot("stairs",Vector3(-11.8,4.89,4.0),Vector3(-12,5.7,-2.4))
 await shot("landing",Vector3(-12,6.49,-3.8),Vector3(-10.8,7.3,2.0))
 await shot("ward",Vector3(-5.7,8.09,3.4),Vector3(-3.95,7.35,6))
 await shot("service",Vector3(-7,1.69,6.8),Vector3(-5.5,1,9.2))
 await shot("corner",Vector3(-13.6,4.89,-8.0),Vector3(-14.5,3.5,-5.5))
 await shot("escape",Vector3(24,7.5,11),Vector3(17.2,4.0,3.7))
 print("HOSPITAL_LAYOUT_VISUAL complete");quit()
