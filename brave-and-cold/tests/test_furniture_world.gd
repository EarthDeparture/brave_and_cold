extends "res://tests/test_town_life.gd"
func run()->void:
 create_timer(220).timeout.connect(func()->void:print("FAIL timeout");quit(2))
 root.disable_3d=true
 var w:Node3D=await build();var total:=0;var bad_air:=0;var bad_under:=0;var missing_top:=0;var walking_bad:=0
 var barracks:OutpostHQ
 for room:OutpostHQ in w.outpost.interiors:
  if room.building_id=="bar1":barracks=room
  for prop:FurnitureProp in room.furniture:
   total+=1;var z:=prop.dimensions.z*.5+.2;var direction:=prop.global_basis*Vector3.BACK
   var a:=prop.to_global(Vector3(0,prop.dimensions.y+.2,-z))
   if room.ray_t(a,direction,z*2)!=INF:bad_air+=1
   a=prop.to_global(Vector3(0,.4,-z))
   if room.ray_t(a,direction,z*2)!=INF:bad_under+=1
   a=prop.to_global(Vector3(0,prop.dimensions.y-.0175,-z))
   if room.ray_t(a,direction,z*2)==INF:missing_top+=1
   var q:=room.resolve(prop.global_position.x,prop.global_position.z,.35)
   if q.distance_to(Vector2(prop.global_position.x,prop.global_position.z))<.1:walking_bad+=1
 check(total==7,"two barracks card tables and five upright mess tables use the shared kit")
 check(bad_air==0,"all seven real placements allow shooting above the tabletop")
 check(bad_under==0,"all seven real placements allow shooting through the open frame")
 check(missing_top==0,"all seven tabletops retain cover at the correct height")
 check(walking_bad==0,"all seven retain stable walking obstacles")
 var stock_count:=0
 for room:OutpostHQ in w.outpost.interiors:stock_count+=room.stock.size()
 check(stock_count>20,"existing outpost loot interactions are retained")
 var prop:FurnitureProp=barracks.furniture[0];var direction:=prop.global_basis*Vector3.BACK
 var target:Zombie=w._add_zombie(prop.to_global(Vector3(0,0,prop.dimensions.z*.5+.8)),863001);target.set_process(false)
 var above:=prop.to_global(Vector3(0,1.44,-prop.dimensions.z*.5-.2))
 var result:=shoot(w,above,direction)
 check(result.get("node")==target,"actual ballistic shot can hit infected above the barracks table")
 var low:=prop.to_global(Vector3(0,.4,-prop.dimensions.z*.5-.2))
 result=shoot(w,low,direction)
 check(result.get("node")==target,"actual ballistic shot can hit infected through open under-table space")
 var top:=prop.to_global(Vector3(0,prop.dimensions.y-.0175,-prop.dimensions.z*.5-.2))
 result=shoot(w,top,direction)
 check(result.get("world",false) and result.get("node")!=target,"actual ballistic shot hits visible tabletop before infected")
 check(barracks.ray_t(barracks.to_global(Vector3(0,1.5,-3.7)),barracks.global_basis*Vector3.FORWARD,1)!=INF,"ordinary barracks walls still stop shots")
 print("FURNITURE_WORLD_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
func shoot(w:Node3D,eye:Vector3,direction:Vector3)->Dictionary:
 var b:Dictionary={"p":eye,"v":direction*400,"damage":1.0,"dist":0.0,"t":0.0,"crack":false,"next_crack":20.0}
 for step in 10:
  var hit:Dictionary=w._step_bullet(b,.004)
  if not hit.is_empty():return hit
 return {}
