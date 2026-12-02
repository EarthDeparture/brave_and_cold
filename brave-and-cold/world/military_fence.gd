class_name MilitaryFence
extends RefCounted
## Original parametric welded-wire kit. Shared meshes; no per-wire nodes/physics.
const WIDTH:=3.0
const HEIGHT:=2.4
const POST:=.11
const RAIL:=.045
const WIRE:=.007
const WIRE_END:=100.0
static var _frame:ArrayMesh
static var _post:ArrayMesh
static var _snow:ArrayMesh
static var _wire:ArrayMesh
static var _snow_rail:ArrayMesh
static var _metal:StandardMaterial3D
static var _snow_mat:StandardMaterial3D
static var _wire_mat:StandardMaterial3D
static func _material(color:Color)->StandardMaterial3D:
 var m:=StandardMaterial3D.new();m.albedo_color=color;m.vertex_color_use_as_albedo=true;m.roughness=.88;m.metallic=.15
 return m
static func _box(st:SurfaceTool,at:Vector3,size:Vector3,color:Color)->void:
 var shape:=BoxMesh.new();shape.size=size
 var arrays:=shape.surface_get_arrays(0);var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL];var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
 for index in indices:
  st.set_normal(normals[index]);st.set_color(color);st.add_vertex(vertices[index]+at)
static func _ribbon(st:SurfaceTool,a:Vector3,b:Vector3,width:float)->void:
 var across:=(b-a).normalized().cross(Vector3.BACK)*width*.5
 var points:Array[Vector3]=[a-across,a+across,b+across,b-across]
 for i in [0,1,2,0,2,3]:
  st.set_normal(Vector3.BACK);st.set_color(Color.WHITE);st.add_vertex(points[i])
static func prepare()->void:
 if _frame!=null:return
 _metal=_material(Color(.48,.52,.43));_metal.metallic=.05
 _metal.albedo_texture=load("res://assets/outpost/fence/welded_olive_paint.png");_metal.uv1_triplanar=true;_metal.uv1_world_triplanar=true;_metal.uv1_scale=Vector3.ONE*2
 _snow_mat=_material(Color(.86,.90,.94));_snow_mat.metallic=0;_snow_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 _wire_mat=_material(Color(.30,.33,.29));_wire_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for x:float in [.09,WIDTH-.09]:_box(st,Vector3(x,HEIGHT*.5,0),Vector3(RAIL,HEIGHT-.19,RAIL),Color(.87,.91,.85))
 for y:float in [.12,HEIGHT-.095]:_box(st,Vector3(WIDTH*.5,y,0),Vector3(WIDTH-.18,RAIL,RAIL),Color(.92,.94,.89))
 for x:float in [.075,WIDTH-.075]:
  for y:float in [.30,HEIGHT-.30]:
   _box(st,Vector3(x,y,-.035),Vector3(.075,.095,.022),Color(.72,.65,.50))
   _box(st,Vector3(x,y,-.051),Vector3(.025,.025,.012),Color(.60,.61,.54))
 # Sparse worn paint, fixed in the asset rather than random expensive textures.
 for p:Vector3 in [Vector3(.09,.64,-.024),Vector3(2.91,1.67,-.024),Vector3(1.98,2.305,-.024)]:_box(st,p,Vector3(.025,.055,.002),Color(.73,.54,.33))
 _frame=st.commit();_frame.surface_set_material(0,_metal)
 st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 _box(st,Vector3(0,HEIGHT*.5-.04,0),Vector3(POST,HEIGHT+.12,POST),Color(.91,.95,.88))
 _box(st,Vector3(0,HEIGHT+.025,0),Vector3(.145,.045,.145),Color(.68,.72,.66))
 _post=st.commit();_post.surface_set_material(0,_metal)
 st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 # Rounded low-poly powder cap, rather than a white rectangular block.
 for i in 8:
  var angle:=TAU*i/8;var next:=TAU*(i+1)/8
  var a:=Vector3(cos(angle)*.083,HEIGHT+.05,sin(angle)*.083)
  var b:=Vector3(cos(next)*.083,HEIGHT+.05,sin(next)*.083)
  var top:=Vector3(.006,HEIGHT+.095,-.004)
  var normal:=(top-a).cross(b-a).normalized()
  for v:Vector3 in [a,top,b]:st.set_normal(normal);st.set_color(Color.WHITE);st.add_vertex(v)
  for v:Vector3 in [a,b,Vector3(b.x,HEIGHT+.038,b.z),a,Vector3(b.x,HEIGHT+.038,b.z),Vector3(a.x,HEIGHT+.038,a.z)]:st.set_normal(Vector3(a.x,0,a.z).normalized());st.set_color(Color.WHITE);st.add_vertex(v)
 _snow=st.commit();_snow.surface_set_material(0,_snow_mat)
 st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 _box(st,Vector3(WIDTH*.5,HEIGHT-.058,0),Vector3(WIDTH-.18,.028,.053),Color.WHITE)
 _snow_rail=st.commit();_snow_rail.surface_set_material(0,_snow_mat)
 st=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 # Real open geometry (no transparent sheet). Approx. 65 mm x 150 mm apertures.
 for i in range(1,44):
  var x:=.12+(WIDTH-.24)*float(i)/44
  _ribbon(st,Vector3(x,.145,.003),Vector3(x,HEIGHT-.12,.003),WIRE)
 for i in range(1,15):
  var y:=.145+(HEIGHT-.265)*float(i)/15
  _ribbon(st,Vector3(.115,y,.005),Vector3(WIDTH-.115,y,.005),WIRE)
 _wire=st.commit();_wire.surface_set_material(0,_wire_mat)
static func bay_transform(a:Vector3,b:Vector3,height:float)->Transform3D:
 var d:=b-a;var normal:=Vector3(-d.z,0,d.x).normalized()
 return Transform3D(Basis(d/WIDTH,Vector3.UP*(height/HEIGHT),normal),a)
static func _batch(parent:Node3D,label:String,mesh:Mesh,transforms:Array[Transform3D],distance:float,wire:=false)->void:
 if transforms.is_empty():return
 var origin:=transforms[0].origin
 var instance:=MultiMeshInstance3D.new();instance.name=label;parent.add_child(instance);instance.position=origin
 var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=transforms.size()
 for i in transforms.size():
  var xf:Transform3D=transforms[i];xf.origin-=origin;mm.set_instance_transform(i,xf)
 instance.multimesh=mm;instance.visibility_range_end=distance
 if wire:
  instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  instance.visibility_range_end_margin=20
  instance.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
static func build(parent:Node3D,posts:PackedVector3Array,bays:Array[Dictionary],height:float)->Array[Dictionary]:
 prepare()
 var frame_xf:Array[Transform3D]=[];var post_xf:Array[Transform3D]=[];var wire_xf:Array[Transform3D]=[]
 var shapes:Array[Dictionary]=[]
 for p:Vector3 in posts:
  var xf:=Transform3D(Basis.IDENTITY.scaled(Vector3(1,height/HEIGHT,1)),p);post_xf.append(xf)
  shapes.append({"xf":Transform3D(Basis.IDENTITY,p+Vector3.UP*(height*.5-.04)),"half":Vector3(POST*.5,height*.5+.06,POST*.5)})
  shapes.append({"xf":Transform3D(Basis.IDENTITY,p+Vector3.UP*(height+.025*height/HEIGHT)),"half":Vector3(.0725,.0225*height/HEIGHT,.0725)})
 for bay:Dictionary in bays:
  var xf:=bay_transform(bay.a,bay.b,height);frame_xf.append(xf);wire_xf.append(xf)
  for x:float in [.09,WIDTH-.09]:shapes.append({"xf":xf*Transform3D(Basis.IDENTITY,Vector3(x,HEIGHT*.5,0)),"half":Vector3(RAIL*.5,(HEIGHT-.19)*.5,RAIL*.5)})
  for y:float in [.12,HEIGHT-.095]:shapes.append({"xf":xf*Transform3D(Basis.IDENTITY,Vector3(WIDTH*.5,y,0)),"half":Vector3((WIDTH-.18)*.5,RAIL*.5,RAIL*.5)})
  for x:float in [.075,WIDTH-.075]:
   for y:float in [.30,HEIGHT-.30]:
    shapes.append({"xf":xf*Transform3D(Basis.IDENTITY,Vector3(x,y,-.035)),"half":Vector3(.0375,.0475,.011)})
    shapes.append({"xf":xf*Transform3D(Basis.IDENTITY,Vector3(x,y,-.051)),"half":Vector3(.0125,.0125,.006)})
 _batch(parent,"FenceFrames",_frame,frame_xf,500)
 _batch(parent,"FencePosts",_post,post_xf,500)
 _batch(parent,"FenceSnowCaps",_snow,post_xf,350)
 _batch(parent,"FenceSnowRails",_snow_rail,frame_xf,350)
 # Small spatial batches keep distant wire from drawing across the entire compound.
 for i in range(0,wire_xf.size(),8):
  var group:Array[Transform3D]=[];group.assign(wire_xf.slice(i,mini(i+8,wire_xf.size())))
  _batch(parent,"FenceWire_%d"%i,_wire,group,WIRE_END,true)
 return shapes
