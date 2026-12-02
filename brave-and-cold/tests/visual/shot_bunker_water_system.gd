extends "res://tests/test_town_life.gd"
var w:Node3D
var camera:Camera3D

func capture(id:String, position:Vector3, target:Vector3, field_of_view:float=56.0)->void:
 var b:SouthRidgeBunker=w.southridge_bunker
 camera.fov=field_of_view;camera.position=b.to_global(position);camera.look_at(b.to_global(target));camera.make_current();w.player.position=camera.position
 w.terrain.set_camera(camera)
 var ground:float=b.floor_at_world(camera.position-Vector3.UP*1.65)
 if is_nan(ground):ground=b.floor_at_world(camera.position-Vector3.UP*.6)
 b.refresh_lights(Vector3(camera.position.x,ground,camera.position.z) if not is_nan(ground) else camera.position-Vector3.UP)
 for i in 16:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://shots/bunker-water-system/"+id+".png")
 print("BUNKER_WATER_VIEW ",id)

func run()->void:
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/bunker-water-system"))
 root.disable_3d=true;root.size=Vector2i(1920,1080);Engine.max_fps=60
 w=await build();w.out_path="";w.hud.hide();w.viewmodel.hide();w.player.god=true
 w.clock.hour=14;w.sky_rig.apply_hour(14);w.weather.lock_state(Weather.S.CLEAR)
 camera=Camera3D.new();root.add_child(camera);camera.fov=56;camera.far=1000
 Settings.graphics="quality";Settings.render_res="native";Settings.aa="msaa4";Settings.apply_graphics(root);root.use_taa=true;root.disable_3d=false
 await capture("raw_water_front",Vector3(-.35,-10.35,24.15),Vector3(-2.0,-11.05,21.15))
 await capture("raw_water_angle",Vector3(.25,-10.25,23.80),Vector3(-1.45,-11.00,21.15))
 await capture("clean_water_front",Vector3(7.0,-10.35,26.0),Vector3(7.0,-11.05,21.15),65.0)
 await capture("clean_water_angle",Vector3(6.8,-10.25,24.15),Vector3(5.4,-11.05,21.15))
 await capture("clean_storage_detail",Vector3(8.65,-10.25,24.15),Vector3(8.65,-11.05,21.15))
 quit()
