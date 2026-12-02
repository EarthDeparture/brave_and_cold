class_name FurnitureProp
extends Node3D
## Shared, data-driven furnishing. Render and shot geometry have the same authored source.
static var _catalog:Dictionary={}
static var _manifests:Dictionary={}
static var _scenes:Dictionary={}
static var _materials:Dictionary={}
var asset_id:=""
var variant:=""
var dimensions:=Vector3.ZERO
var hx:=0.0
var hz:=0.0
var shot_boxes:Array[AABB]=[]
var shot_bounds:=AABB()
func configure(asset:String,version:String)->void:
 assert(asset_id.is_empty(),"FurnitureProp is configured once")
 if _catalog.is_empty():_catalog=JSON.parse_string(FileAccess.get_file_as_string("res://data/furniture.json"))
 assert(_catalog.has(asset),"Unknown furniture asset: "+asset)
 var entry:Dictionary=_catalog[asset]
 if not _manifests.has(asset):_manifests[asset]=JSON.parse_string(FileAccess.get_file_as_string(entry.manifest))
 var variants:Dictionary=_manifests[asset].variants
 assert(variants.has(version),"Unknown furniture variant: "+version)
 var spec:Dictionary=variants[version];asset_id=asset;variant=version
 dimensions=Vector3(spec.size[0],spec.size[1],spec.size[2]);hx=dimensions.x*.5;hz=dimensions.z*.5;name=asset+"_"+version
 for part:Dictionary in spec.shot_boxes:
  var center:=Vector3(part.center[0],part.center[1],part.center[2]);var size:=Vector3(part.size[0],part.size[1],part.size[2]);var box:=AABB(center-size*.5,size)
  shot_bounds=box if shot_boxes.is_empty() else shot_bounds.merge(box);shot_boxes.append(box)
 var path:String=spec.model
 if not _scenes.has(path):_scenes[path]=load(path)
 var model:Node3D=(_scenes[path] as PackedScene).instantiate();add_child(model)
 for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
  mesh.visibility_range_end=float(entry.get("visibility_end",1500))
  for surface in mesh.mesh.get_surface_count():
   var source:=mesh.mesh.surface_get_material(surface);var slot:=source.resource_name
   if not entry.materials.has(slot):continue
   var key:=asset+"/"+slot
   if not _materials.has(key):
    var properties:Dictionary=entry.materials[slot];var material:=StandardMaterial3D.new()
    material.albedo_texture=load(properties.texture);material.roughness=float(properties.roughness);material.metallic=float(properties.metallic)
    material.uv1_triplanar=bool(properties.get("triplanar",false));material.uv1_scale=Vector3.ONE*2 if material.uv1_triplanar else Vector3.ONE
    _materials[key]=material
   mesh.set_surface_override_material(surface,_materials[key])
func ray_t(eye:Vector3,direction:Vector3,max_t:float)->float:
 var inverse:=global_transform.affine_inverse();var origin:=inverse*eye;var ray:=inverse.basis*direction
 if not shot_bounds.has_point(origin) and shot_bounds.intersects_segment(origin,origin+ray*max_t)==null:return INF
 var best:=INF
 for box:AABB in shot_boxes:
  var near:=0.0;var far:=minf(best,max_t)
  for axis in 3:
   if absf(ray[axis])<.000001:
    if origin[axis]<box.position[axis] or origin[axis]>box.end[axis]:far=-1;break
   else:
    var a:float=(box.position[axis]-origin[axis])/ray[axis];var b:float=(box.end[axis]-origin[axis])/ray[axis]
    near=maxf(near,minf(a,b));far=minf(far,maxf(a,b))
  if near<=far and far>=0:best=minf(best,near)
 return best
func walking_rect()->Rect2:
 return Rect2(-dimensions.x*.5,-dimensions.z*.5,dimensions.x,dimensions.z)

## Collider API for future placements registered with a building/world's collider list.
func contains_xz(_x:float,_z:float)->bool:return false
func blocks_xz(x:float,z:float)->bool:
 var p:=to_local(Vector3(x,global_position.y,z));return walking_rect().has_point(Vector2(p.x,p.z))
func floor_at(_x:float,_z:float,_ground:float)->float:return NAN
func resolve(x:float,z:float,radius:float)->Vector2:
 var p:=to_local(Vector3(x,global_position.y,z));var rect:=walking_rect();var q:=Vector2(p.x,p.z)
 var closest:=Vector2(clampf(q.x,rect.position.x,rect.end.x),clampf(q.y,rect.position.y,rect.end.y));var offset:=q-closest;var length:=offset.length()
 if length>=radius:return Vector2(x,z)
 if length>.0001:q=closest+offset/length*radius
 else:
  var edges:Array[float]=[q.x-rect.position.x,rect.end.x-q.x,q.y-rect.position.y,rect.end.y-q.y]
  match edges.find(edges.min()):
   0:q.x=rect.position.x-radius
   1:q.x=rect.end.x+radius
   2:q.y=rect.position.y-radius
   3:q.y=rect.end.y+radius
 var result:=to_global(Vector3(q.x,0,q.y));return Vector2(result.x,result.z)
func noise_leak()->float:return 1.0
func sight_line_open(a:Vector3,b:Vector3)->bool:
 var distance:=a.distance_to(b);return distance<.0001 or ray_t(a,(b-a)/distance,distance)==INF
var _shot_debug:Node3D
func set_shot_debug(enabled:bool)->void:
 if _shot_debug!=null:_shot_debug.visible=enabled;return
 if not enabled:return
 _shot_debug=Node3D.new();_shot_debug.name="FurnitureShotVolumes";add_child(_shot_debug)
 var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.albedo_color=Color(.15,1,.3,.22)
 for box:AABB in shot_boxes:
  var mesh:=MeshInstance3D.new();var shape:=BoxMesh.new();shape.size=box.size;mesh.mesh=shape;mesh.position=box.get_center();mesh.material_override=material;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_shot_debug.add_child(mesh)
