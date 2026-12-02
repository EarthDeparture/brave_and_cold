extends RefCounted
## One reference-led nostalgic computer corner; no embedded game executable or render viewport.
static func build(host:Node3D)->void:
 var prop:=FurnitureProp.new();host.add_child(prop);prop.configure("retro_pc","desk_set");prop.name="RetroComputerCorner";prop.position=Vector3(2.95,-7.28,20.9);prop.set_meta("bunker_room","B2  /  SLEEPING A");host.decorations.append(prop)
 var screen:=ShaderMaterial.new();screen.shader=load("res://world/shaders/retro_crt.gdshader");screen.set_shader_parameter("reference_photo",load("res://assets/furniture/retro_pc/reference_photo.png"))
 for node:Node in prop.find_children("*","MeshInstance3D",true,false):
  var mesh:MeshInstance3D=node
  for surface in mesh.mesh.get_surface_count():
   var material:Material=mesh.mesh.surface_get_material(surface)
   if material!=null and material.resource_name=="CRTScreen":mesh.set_surface_override_material(surface,screen)
 var spill:=SpotLight3D.new();spill.name="CRTLocalSpill";prop.add_child(spill);spill.position=Vector3(0,.31,.065);spill.basis=Basis.looking_at(Vector3(0,-.24,.28),Vector3.UP);spill.light_color=Color(.36,.61,.68);spill.light_energy=.18;spill.spot_range=.75;spill.spot_angle=62;spill.shadow_enabled=false;spill.light_volumetric_fog_energy=0;spill.distance_fade_enabled=true;spill.distance_fade_begin=2.5;spill.distance_fade_length=1.5
 var music:AudioStreamPlayer3D=preload("res://world/retro_computer_audio.gd").new();prop.add_child(music);music.call("configure",host)
 _poster(host,"HalfLifePoster","poster_half_life.png",Vector3(2.17,-6.36,20.145),Vector2(.48,.66),-.025)
 _poster(host,"CounterStrikePoster","poster_counter_strike.png",Vector3(3.03,-6.30,20.146),Vector2(.52,.78),.018)

static func _poster(host:Node3D,title:String,file:String,at:Vector3,size:Vector2,tilt:float)->void:
 var root:=Node3D.new();root.name=title;host.add_child(root);root.position=at;root.rotation.z=tilt
 var paper:=MeshInstance3D.new();paper.name="PrintedPaper";var quad:=QuadMesh.new();quad.size=size;paper.mesh=quad
 var material:=StandardMaterial3D.new();material.albedo_texture=load("res://assets/furniture/retro_pc/"+file);material.roughness=.95;paper.material_override=material;paper.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;paper.visibility_range_end=50;root.add_child(paper)
 var tape_mat:=StandardMaterial3D.new();tape_mat.albedo_color=Color(.56,.53,.40);tape_mat.roughness=.95
 for corner:Vector2 in [Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,-1)]:
  var tape:=MeshInstance3D.new();var strip:=BoxMesh.new();strip.size=Vector3(.045,.018,.001);tape.mesh=strip;tape.material_override=tape_mat;tape.position=Vector3(corner.x*(size.x*.5-.016),corner.y*(size.y*.5-.010),.002);tape.rotation.z=corner.x*corner.y*.45;tape.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(tape)
