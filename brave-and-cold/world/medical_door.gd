class_name MedicalDoor
extends Node3D
## One paired door. Only moving doors process; visual parts share material batches.
const SECONDS:=.65
var host:Node3D
var id:String
var axis:String
var center:Vector3
var width:float
var height:float
var into:int
var is_open:=true
var broken:=false
var hp:=120.0
var fraction:=0.0 # 0 = held open, 1 = shut
var leaves:Array[Dictionary]=[]
var batches:Array[Dictionary]=[]
var _player_yield:=false
func configure(h:Node3D,p_id:String,p_axis:String,p_center:Vector3,p_width:float,p_height:float,p_into:int)->void:
 host=h;id=p_id;axis=p_axis;center=p_center;width=p_width;height=p_height;into=p_into;set_process(false)
func add_leaf(hinge:Vector3,span:float,tall:float,closed_angle:float,meshes:Array[MeshInstance3D],boxes:Array[AABB])->void:
 var pivot:=Node3D.new();add_child(pivot);pivot.position=hinge
 var shift:=Vector3(0,0,-into*.025) if axis=="x" else Vector3(-into*.025,0,0)
 var opaque:Array[AABB]=[]
 for box:AABB in boxes:opaque.append(AABB(box.position-hinge+shift,box.size))
 var parts:Array[Dictionary]=[]
 for mesh:MeshInstance3D in meshes:
  var pose:=mesh.transform;pose.origin+=shift-hinge
  pose.basis=pose.basis*Basis.from_scale((mesh.mesh as BoxMesh).size)
  parts.append({"pose":pose,"material":mesh.material_override})
  host.remove_child(mesh);mesh.queue_free()
 var walk:=AABB(Vector3(-.024,.035,0),Vector3(.048,tall,span)) if axis=="x" else AABB(Vector3(0,.035,-.024),Vector3(span,tall,.048))
 if into<0:walk.position[2 if axis=="x" else 0]=-span
 leaves.append({"pivot":pivot,"angle":closed_angle,"parts":parts,"boxes":opaque,"walk":walk,"span":span})
func finish()->void:
 var groups:Dictionary={}
 for leaf:Dictionary in leaves:
  for part:Dictionary in leaf.parts:
   var mat:Material=part.material
   if not groups.has(mat):groups[mat]=[]
   groups[mat].append({"pivot":leaf.pivot,"pose":part.pose})
 for mat:Material in groups:
  var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
  var box:=BoxMesh.new();box.material=mat;box.size=Vector3.ONE;mm.mesh=box;mm.instance_count=groups[mat].size()
  var model:=MultiMeshInstance3D.new();add_child(model);model.multimesh=mm;model.visibility_range_end=100
  batches.append({"mm":mm,"parts":groups[mat],"model":model})
 _pose()
func _pose()->void:
 for leaf:Dictionary in leaves:(leaf.pivot as Node3D).rotation.y=float(leaf.angle)*smoothstep(0,1,fraction)
 for batch:Dictionary in batches:
  batch.model.visible=not broken
  for i in batch.parts.size():
   var part:Dictionary=batch.parts[i];batch.mm.set_instance_transform(i,(part.pivot as Node3D).transform*part.pose)
func restore(saved:Dictionary)->void:
 broken=bool(saved.get("broken",false));hp=clampf(float(saved.get("hp",120)),0,120)
 is_open=bool(saved.get("open",true)) or broken;fraction=0 if is_open else 1;_player_yield=false;_pose();set_process(false)
func state_dict()->Dictionary:
 # An interrupted swing reloads open rather than snapping a shut leaf through an occupant.
 var occupied:=false
 if _player_yield and host.world_ref!=null and host.world_ref.get("player")!=null:
  var player:Node3D=host.world_ref.player
  occupied=touches(host.to_local(player.global_position-Vector3.UP*player.eye_h),.40)
 return {"open":is_open or fraction<.999 or occupied,"hp":hp,"broken":broken}
func interaction_pos(index:int=0,along_leaf:float=.84)->Vector3:
 # Target the moving face of the requested leaf, including after it swings open.
 var leaf:Dictionary=leaves[clampi(index,0,leaves.size()-1)]
 var pivot:Node3D=leaf.pivot
 var p:=Vector3(-.055,1.04,into*float(leaf.span)*along_leaf) if axis=="x" else Vector3(into*float(leaf.span)*along_leaf,1.04,-.055)
 return pivot.to_global(p)
func request_toggle()->bool:
 if broken:return false
 if is_open and _sweep_occupied():
  if host.world_ref!=null and host.world_ref.has_method("_say"):host.world_ref._say("Stand clear of the door's swing.")
  return false
 is_open=not is_open;set_process(true);host.update_door_leak()
 _sound("door_open" if is_open else "door_swing")
 return true
func _sound(effect:String)->void:
 if host.world_ref!=null and host.world_ref.get("audio")!=null:host.world_ref.audio.play_at(effect,host.to_global(center+Vector3.UP),-12,1.0,1.5,14)
func _people()->Array[Vector3]:
 var people:Array[Vector3]=[]
 if host.world_ref==null:return people
 var world:Node3D=host.world_ref
 # Player contact yields temporarily instead of refusing or pausing the door.
 # Other bodies still obstruct the sweep; never shove a player off an escape landing.
 if world.get("zombies")!=null:
  for actor:Variant in world.zombies:
   if not is_instance_valid(actor):continue
   if actor.global_position.distance_squared_to(host.to_global(center))<16:people.append(host.to_local(actor.global_position))
 return people
func _sweep_occupied()->bool:
 for p:Vector3 in _people():
  if p.y+1.75<center.y or p.y>center.y+height:continue
  for index in leaves.size():
   var leaf:Dictionary=leaves[index];var hinge:Vector3=(leaf.pivot as Node3D).position;var delta:=p-hinge
   var u:float=delta.x if axis=="x" else delta.z;var n:float=delta.z if axis=="x" else delta.x
   var edge:float=-1 if index==0 else 1
   if n*into>=-.38 and u*-edge>=-.38 and Vector2(u,n).length()<float(leaf.span)+.40:return true
 return false
func _process(delta:float)->void:
 var previous:=fraction;var target:=0.0 if is_open else 1.0
 if is_equal_approx(fraction,target):set_process(false);return
 fraction=move_toward(fraction,target,delta/SECONDS);_pose()
 for p:Vector3 in _people():
  if touches(p,.38):fraction=previous;_pose();return
 if host.world_ref!=null and host.world_ref.get("player")!=null:
  var player:Node3D=host.world_ref.player
  if touches(host.to_local(player.global_position-Vector3.UP*player.eye_h),.40):_player_yield=true
 host.update_door_leak()
 if is_equal_approx(fraction,target):
  set_process(false)
  if not is_open:_sound("door_shut")
func touches(p:Vector3,radius:float)->bool:
 if broken:return false
 for leaf:Dictionary in leaves:
  var q:Vector3=(leaf.pivot as Node3D).transform.affine_inverse()*p;var box:AABB=leaf.walk
  if q.y+1.75<box.position.y or q.y>=box.end.y:continue
  var near:=Vector2(clampf(q.x,box.position.x,box.end.x),clampf(q.z,box.position.z,box.end.z))
  if Vector2(q.x,q.z).distance_to(near)<radius:return true
 return false
func resolve(p:Vector3,old:Vector3,radius:float,player_move:=false)->Vector3:
 if broken:return p
 if player_move and _player_yield:
  if touches(old,radius+.05):return p
  _player_yield=false
 if Vector2(p.x-center.x,p.z-center.z).length()>width+2:return p
 for leaf:Dictionary in leaves:
  var pivot:Node3D=leaf.pivot;var inv:=pivot.transform.affine_inverse();var q:=inv*p;var prior:=inv*old;var box:AABB=leaf.walk
  if q.y+1.75<box.position.y or q.y>=box.end.y:continue
  var near:=Vector2(clampf(q.x,box.position.x,box.end.x),clampf(q.z,box.position.z,box.end.z));var offset:=Vector2(q.x,q.z)-near
  if offset.length()>=radius:continue
  var result:Vector2
  if offset.length()>.0001:result=near+offset.normalized()*radius
  else:result=Vector2(prior.x,prior.z)
  p=pivot.transform*Vector3(result.x,q.y,result.y)
 return p
func ray_t(origin:Vector3,dir:Vector3,max_t:float)->float:
 if broken:return INF
 var best:=INF
 for leaf:Dictionary in leaves:
  var inv:Transform3D=(leaf.pivot as Node3D).transform.affine_inverse();var o:=inv*origin;var d:=inv.basis*dir
  for box:AABB in leaf.boxes:
   var lo:=0.0;var hi:=max_t
   for k in 3:
    if absf(d[k])<.000001:
     if o[k]<box.position[k] or o[k]>box.end[k]:hi=-1;break
    else:
     var a:float=(box.position[k]-o[k])/d[k];var b:float=(box.end[k]-o[k])/d[k]
     lo=maxf(lo,minf(a,b));hi=minf(hi,maxf(a,b))
   if lo<=hi and hi>=0:best=minf(best,lo)
 return best
func bash(damage:float)->void:
 if broken or (is_open and fraction<.1):return
 hp=maxf(0,hp-damage)
 if hp<=0:broken=true;is_open=true;fraction=0;_pose();set_process(false);host.update_door_leak()
