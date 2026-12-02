extends "res://tests/test_town_life.gd"
var w:Node3D
var camera:Camera3D
func capture(id:String,p:Vector3,target:Vector3)->void:
 var b:SouthRidgeBunker=w.southridge_bunker
 camera.position=b.to_global(p);camera.look_at(b.to_global(target));camera.make_current();w.player.position=camera.position;w.terrain.set_camera(camera);b.refresh_lights(camera.position-Vector3.UP*1.7)
 for i in 50:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/military/bunker-exterior-"+id+".png");print("BUNKER_EXTERIOR_SHOT ",id)
func run()->void:
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 camera=Camera3D.new();root.add_child(camera);camera.fov=68;camera.far=2500
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 w.southridge_bunker.exterior_doors.main_entrance.restore({"open":false})
 await capture("approach",Vector3(-5,0,-7),Vector3(0,1.3,9))
 await capture("front",Vector3(0,0,-6),Vector3(0,1.4,8))
 await capture("portal",Vector3(0,1.7,3),Vector3(0,1.5,9))
 await capture("cover",Vector3(15,35,20),Vector3(0,5,20))
 await capture("concealed",Vector3(-11,2,-18),Vector3(0,1,8))
 print("BUNKER_EXTERIOR_VISUAL complete");quit()
