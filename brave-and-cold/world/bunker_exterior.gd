extends RefCounted
## Hand-placed, bounded entrance dressing. Never consumes the world's scatter RNG.
var b:Node3D
var rock_material:ShaderMaterial
var brush_material:ShaderMaterial
var snow_material:ShaderMaterial
var mesh_cache:Dictionary={}
var groups:Dictionary={}
var placements:Array[Dictionary]=[]
var visual_meshes:Array[MeshInstance3D]=[]

static func build(host:Node3D)->void:
 var exterior:=new();exterior.b=host;exterior._build()

func _build()->void:
 brush_material=ShaderMaterial.new();brush_material.shader=load("res://world/shaders/understory.gdshader")
 rock_material=brush_material.duplicate();rock_material.set_shader_parameter("rock_k",1.0)
 rock_material.set_shader_parameter("rock_alb",load("res://assets/environment_detail/textures/rock_facets_alb.png"))
 rock_material.set_shader_parameter("rock_nrm",load("res://assets/environment_detail/textures/rock_facets_nrm.png"))
 snow_material=ShaderMaterial.new();snow_material.shader=load("res://world/shaders/bunker_snow_blend.gdshader")
 snow_material.set_shader_parameter("powder",load("res://assets/environment_detail/textures/powder_alb.png"))
 _cut_faces();_snow_banks();_snow_lips();_approach_snow();_dress();_batches();_merge_visuals()
 b.exterior_details={"placements":placements,"visual_draws":groups.size()+3,"ray_groups":b.exterior_ray_groups.size()}

func _ground(x:float,z:float)->float:
 return b.natural_height(b.to_global(Vector3(x,0,z)))-b.global_position.y

func _triangle(st:SurfaceTool,triangles:Array[PackedVector3Array],a:Vector3,c:Vector3,d:Vector3,normal:Vector3,color:Color)->void:
 var points:PackedVector3Array=PackedVector3Array([a,c,d])
 if (c-a).cross(d-a).dot(normal)>0:points=PackedVector3Array([a,d,c])
 for p:Vector3 in points:st.set_color(color);st.add_vertex(p)
 triangles.append(points)

func _finish(st:SurfaceTool,triangles:Array[PackedVector3Array],material:Material,title:String,shadows:=true)->void:
 st.generate_normals();var mesh:ArrayMesh=st.commit();var model:=MeshInstance3D.new();model.name=title;model.mesh=mesh;model.material_override=material;model.visibility_range_end=140;b.add_child(model)
 if not shadows:model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 visual_meshes.append(model)
 b.exterior_ray_groups.append({"box":mesh.get_aabb().grow(.02),"triangles":triangles})

func _cut_faces()->void:
 for side in [-1,1]:
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var triangles:Array[PackedVector3Array]=[]
  for z in range(0,12):
   for row in 4:
    var points:Array[Vector3]=[]
    for uv:Vector2 in [Vector2(z,row*.25),Vector2(z+1,row*.25),Vector2(z,(row+1)*.25),Vector2(z+1,(row+1)*.25)]:
     var top:float=_ground(side*2.03,uv.x)+.045
     var bulge:float=sin(uv.y*PI)*(.11+.10*sin(uv.x*2.7+side))
     points.append(Vector3(side*(2.03+bulge),lerpf(-.25,top,uv.y),uv.x))
    var tint:=Color(.16,.17,.19)*(1+.12*sin(z*2.1+row*3.2))
    _triangle(st,triangles,points[0],points[1],points[2],Vector3(-side,0,0),tint)
    _triangle(st,triangles,points[1],points[3],points[2],Vector3(-side,0,0),tint)
   b._block.append({"r":Rect2(side*2.03-.10,z,.20,1),"y0":-.25,"y1":maxf(_ground(side*2.03,z),_ground(side*2.03,z+1))+.045})
  _finish(st,triangles,rock_material,"CutRockLeft" if side<0 else "CutRockRight")
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var triangles:Array[PackedVector3Array]=[]
 for i in 8:
  var x0:float=-2.03+i*.5075;var x1:float=x0+.5075
  var a:=Vector3(x0,3,8);var c:=Vector3(x1,3,8)
  var d:=Vector3(x0,_ground(x0,8)+.045,8);var e:=Vector3(x1,_ground(x1,8)+.045,8)
  _triangle(st,triangles,a,c,d,Vector3.FORWARD,Color(.16,.17,.19));_triangle(st,triangles,c,e,d,Vector3.FORWARD,Color(.16,.17,.19))
 _finish(st,triangles,rock_material,"PortalOverburden")

func _snow_banks()->void:
 # Fine terrain samples and an irregular fading edge replace the conspicuous flat rectangular patches.
 for band in 3:
  var x0:float=-5.8 if band==0 else (2.03 if band==1 else -2.03)
  var x1:float=-2.03 if band==0 else (5.8 if band==1 else 2.03)
  var start:float=8 if band==2 else -3.5
  var nx:=ceili((x1-x0)/.4);var nz:=ceili((13.2-start)/.5)
  for section in range(0,nz,4):
   var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var triangles:Array[PackedVector3Array]=[]
   for iz in range(section,mini(section+4,nz)):
    for ix in nx:
     var points:Array[Vector3]=[];var colors:Array[Color]=[]
     for cell:Vector2i in [Vector2i(ix,iz),Vector2i(ix+1,iz),Vector2i(ix,iz+1),Vector2i(ix+1,iz+1)]:
      var x:float=lerpf(x0,x1,float(cell.x)/nx);var z:float=lerpf(start,13.2,float(cell.y)/nz)
      var edge:float=5.55+.22*sin(z*1.9)+.10*sin(z*4.1)
      var alpha:float=(1-smoothstep(4.4,edge,absf(x)))*smoothstep(-3.5,-2.9,z)*(1-smoothstep(11.6,13.2,z))
      points.append(Vector3(x,_ground(x,z)+.045,z));colors.append(Color(1,1,1,alpha))
     # Keep alpha per vertex; collision uses the opaque terrain-matching surface below it.
     for indices:Array in [[0,1,2],[1,3,2]]:
      var tri:=PackedVector3Array()
      for k:int in indices:st.set_color(colors[k]);st.add_vertex(points[k]);tri.append(points[k])
      triangles.append(tri)
   _finish(st,triangles,snow_material,"SnowTransition%d_%d"%[band,section],false)

func _mesh(kind:String)->Mesh:
 if mesh_cache.has(kind):return mesh_cache[kind]
 var scene:Node3D=(load(ForestUnderstory.BANK+kind+".glb") as PackedScene).instantiate();var mesh:Mesh=null
 for child:Node in scene.find_children("*","MeshInstance3D",true,false):mesh=child.mesh;break
 scene.free();mesh_cache[kind]=mesh;return mesh

func _snow_lips()->void:
 for side in [-1,1]:
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var triangles:Array[PackedVector3Array]=[]
  for i in 24:
   var z0:float=i*.5;var z1:float=(i+1)*.5;var points:Array[Vector3]=[]
   for z:float in [z0,z1]:
    var inner:float=side*(1.91+.07*sin(z*2.1)+.035*sin(z*5.4))
    var h:float=_ground(side*2.03,z)+.045
    points.append(Vector3(inner,h-.12,z));points.append(Vector3(inner,h+.055,z));points.append(Vector3(side*2.30,_ground(side*2.30,z)+.045,z))
   _triangle(st,triangles,points[0],points[3],points[1],Vector3(-side,0,0),Color.WHITE)
   _triangle(st,triangles,points[3],points[4],points[1],Vector3(-side,0,0),Color.WHITE)
   _triangle(st,triangles,points[1],points[4],points[2],Vector3.UP,Color.WHITE)
   _triangle(st,triangles,points[4],points[5],points[2],Vector3.UP,Color.WHITE)
  _finish(st,triangles,snow_material,"BrokenSnowLipLeft" if side<0 else "BrokenSnowLipRight",false)

func _approach_snow()->void:
 for side in [-1,1]:
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES);var triangles:Array[PackedVector3Array]=[]
  for iz in 24:
   for ix in 8:
    var points:Array[Vector3]=[];var colors:Array[Color]=[]
    for cell:Vector2i in [Vector2i(ix,iz),Vector2i(ix+1,iz),Vector2i(ix,iz+1),Vector2i(ix+1,iz+1)]:
     var x:float=side*(.48+float(cell.x)*1.52/8);var z:float=-4+cell.y*.5
     var inner:float=.65+.12*sin(z*1.7)+.06*sin(z*4.3)
     var alpha:float=smoothstep(inner,inner+.43,absf(x))*(1-smoothstep(7.3,8,z))
     points.append(Vector3(x,b.approach_floor(Vector2(x,z))+.018,z));colors.append(Color(1,1,1,alpha))
    for indices:Array in ([[0,1,2],[1,3,2]] if side>0 else [[0,2,1],[1,2,3]]):
     var tri:=PackedVector3Array()
     for k:int in indices:st.set_color(colors[k]);st.add_vertex(points[k]);tri.append(points[k])
     triangles.append(tri)
  _finish(st,triangles,snow_material,"ApproachSnowLeft" if side<0 else "ApproachSnowRight",false)

func _place(kind:String,x:float,z:float,scale:Vector3,yaw:float)->void:
 var mesh:Mesh=_mesh(kind);var basis:=Basis(Vector3.UP,yaw).scaled(scale)
 # Shear the root plane onto the local slope while keeping upright stems vertical.
 var dx:float=(_ground(x+.6,z)-_ground(x-.6,z))/1.2;var dz:float=(_ground(x,z+.6)-_ground(x,z-.6))/1.2
 basis.x.y+=dx*basis.x.x+dz*basis.x.z;basis.z.y+=dx*basis.z.x+dz*basis.z.z
 var transform:=Transform3D(basis,Vector3(x,_ground(x,z)-(.20 if kind.begins_with("boulder") else .05),z))
 if not groups.has(kind):groups[kind]={"mesh":mesh,"poses":[]}
 groups[kind].poses.append(transform);placements.append({"kind":kind,"position":transform.origin,"scale":scale})
 if kind.begins_with("boulder"):
  var box:AABB=transform*mesh.get_aabb();var triangles:Array[PackedVector3Array]=[]
  var faces:PackedVector3Array=mesh.get_faces()
  for i in range(0,faces.size(),3):triangles.append(PackedVector3Array([transform*faces[i],transform*faces[i+1],transform*faces[i+2]]))
  b.exterior_ray_groups.append({"box":box.grow(.02),"triangles":triangles})
  # Walking proxy stays at the rock's low core; no full-height invisible rectangular wall.
  var r:float=minf(box.size.x,box.size.z)*.29
  b._block.append({"r":Rect2(box.get_center().x-r,box.get_center().z-r,r*2,r*2),"y0":box.position.y,"y1":box.position.y+box.size.y*.78})

func _dress()->void:
 # Irregular small groups: neither a hedge nor a symmetric entrance avenue.
 for spec:Vector4 in [Vector4(-3.0,2.5,.85,.7),Vector4(3.4,5.8,.95,2.4),Vector4(-3.2,9.6,1.05,1.7),Vector4(3.4,10.6,.80,.2),Vector4(-3.6,-2.5,.60,2.9)]:
  _place("boulder_a" if spec.z>.8 else "boulder_c",spec.x,spec.y,Vector3(spec.z,spec.z*.85,spec.z),spec.w)
 var rng:=RandomNumberGenerator.new();rng.seed=28112026
 for i in 14:
  var side:float=-1 if i%3==0 else 1
  var x:float=side*rng.randf_range(2.9,6.5);var z:float=rng.randf_range(-5.5,13)
  var scale:float=rng.randf_range(.50,.90)
  _place("brush_a" if i%2==0 else "brush_b",x,z,Vector3.ONE*scale,rng.randf()*TAU)
 var forest:ForestScatter=b.world_ref.get("forest") as ForestScatter
 if forest==null:return
 var mesh:Mesh=forest.tree_mesh(0);var poses:Array[Transform3D]=[]
 for spec:Vector4 in [Vector4(-3.6,1.8,5.2,.4),Vector4(3.8,8.7,5.3,2.5),Vector4(-5.1,10.5,4.5,1.8),Vector4(6.3,.8,2.7,.9),Vector4(-6.9,-2.8,2.9,2.8)]:
  var pose:=Transform3D(Basis(Vector3.UP,spec.w).scaled(Vector3(spec.z*.9,spec.z,spec.z*.9)),Vector3(spec.x,_ground(spec.x,spec.y)-.24,spec.y))
  poses.append(pose);placements.append({"kind":"sapling","position":pose.origin,"scale":Vector3.ONE*spec.z})
 _batch(mesh,poses,forest.tree_mat(),"EntranceYoungSpruce",110)

func _batch(mesh:Mesh,poses:Array,material:Material,title:String,distance:float)->void:
 var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=poses.size()
 for i in poses.size():mm.set_instance_transform(i,poses[i])
 var model:=MultiMeshInstance3D.new();model.name=title;model.multimesh=mm;model.material_override=material;model.visibility_range_end=distance;model.visibility_range_end_margin=12;b.add_child(model)
 if "brush" in title:model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _batches()->void:
 for kind:String in groups:_batch(groups[kind].mesh,groups[kind].poses,rock_material if kind.begins_with("boulder") else brush_material,"Entrance_"+kind,110)

func _merge_visuals()->void:
 # Render one rock mesh and one snow mesh; retain the smaller ray groups for collision broad phases.
 for material:Material in [rock_material,snow_material]:
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
  for model:MeshInstance3D in visual_meshes:
   if model.material_override!=material:continue
   st.append_from(model.mesh,0,model.transform);b.remove_child(model);model.queue_free()
  var merged:=MeshInstance3D.new();merged.name="EntranceRock" if material==rock_material else "EntranceSnow";merged.mesh=st.commit();merged.material_override=material;merged.visibility_range_end=140;b.add_child(merged)
  if material==snow_material:merged.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func finish_door(host:Node3D)->void:
 # The service portal has opaque steel panels, so its projectile surface must fill those panels too.
 var door:MedicalDoor=host.exterior_doors.main_entrance
 for leaf:Dictionary in door.leaves:leaf.boxes.append(leaf.walk)
