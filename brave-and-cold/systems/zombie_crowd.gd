class_name ZombieCrowd
extends RefCounted
## One immutable spatial snapshot per frame: nearby steering, independent of AI LOD.
const CELL:=2.0
const HEIGHT_TOLERANCE:=.75
static var _frame:=-1
static var _tree_id:=0
static var _buckets:Dictionary={}
static var rebuilds:=0
static var comparisons:=0
static func reset()->void:
 _frame=-1;_tree_id=0;_buckets.clear()
static func prepare(tree:SceneTree)->void:
 var frame:=Engine.get_process_frames()
 if _frame==frame and _tree_id==tree.get_instance_id():return
 _frame=frame;_tree_id=tree.get_instance_id();_buckets.clear();rebuilds+=1
 for node:Node in tree.get_nodes_in_group("hostile"):
  var actor:=node as Zombie
  if not eligible(actor):continue
  var p:=actor.global_position;var key:=Vector2i(floori(p.x/CELL),floori(p.z/CELL))
  if not _buckets.has(key):_buckets[key]=[]
  _buckets[key].append({"actor":actor,"position":p,"life":actor._id,"uid":actor.get_instance_id()})
static func eligible(actor:Zombie)->bool:
 return is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor.is_inside_tree() and actor.visible and actor.is_in_group("hostile") and actor.state not in [Zombie.State.DEAD,Zombie.State.SLEEP] and not actor.knocked and actor._vault_t<0
static func pressure(actor:Zombie,p:Vector3,radius:float)->Vector3:
 if not eligible(actor):return Vector3.ZERO
 prepare(actor.get_tree())
 var key:=Vector2i(floori(p.x/CELL),floori(p.z/CELL));var result:=Vector2.ZERO;var urgent:=Vector2.ZERO;var nearest:=INF;var nearest_dir:=Vector2.ZERO
 for x in range(key.x-1,key.x+2):
  for z in range(key.y-1,key.y+2):
   for item:Dictionary in _buckets.get(Vector2i(x,z),[]):
    var other:Zombie=item.actor
    if other==actor or not eligible(other) or other._id!=int(item.life):continue
    comparisons+=1
    var op:Vector3=item.position
    if absf(p.y-op.y)>HEIGHT_TOLERANCE:continue
    var difference:=Vector2(p.x-op.x,p.z-op.z);var distance:=difference.length()
    if distance>=radius:continue
    if actor._crowd_blocked(op):continue
    var direction:Vector2
    if distance>.0001:direction=difference/distance
    else:
     # The same pair gets equal/opposite directions, including exact overlap.
     var a:int=mini(actor.get_instance_id(),int(item.uid));var b:int=maxi(actor.get_instance_id(),int(item.uid))
     var angle:=float(posmod(a*73856093 ^ b*19349663,65521))/65521.0*TAU
     direction=Vector2(cos(angle),sin(angle))*(1 if actor.get_instance_id()==a else -1)
    result+=direction*(1-distance/radius)
    if radius>1.0 and distance<.85:
     urgent+=direction*(1-distance/.85)
     if distance<nearest:nearest=distance;nearest_dir=direction
 # Comfort forces can cancel inside a compressed cluster. Prioritize opening body
 # clearance, with enough intent to carry the existing slow-snow walk animation.
 if nearest<.85:
  if urgent.length_squared()<.0025:urgent=nearest_dir
  result=urgent.normalized()*clampf(urgent.length(),.65,1.0)
 return Vector3(result.x,0,result.y).limit_length(1.0)
