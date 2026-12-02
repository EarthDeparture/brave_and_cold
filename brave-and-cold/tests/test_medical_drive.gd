extends SceneTree
class SiteWorld extends Node3D:
 var terrain:Terrain3D
 var player:Player
 var road:RoadNet
 func _ground_y(x:float,z:float)->float:return terrain.data.get_height(Vector3(x,0,z))
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func run()->void:
 var world:=SiteWorld.new();root.add_child(world)
 world.terrain=WorldEnvironmentBuilder.terrain(world,"res://data/terrain/valley_b","res://data/terrain/terrain_environment_assets.tres");world.terrain.set_physics_process(false)
 var road:=RoadNet.new();world.road=road;world.add_child(road);await road.plan();await road.grade_terrain(world.terrain)
 road.build_mesh(world.terrain)
 var before_mesh:MeshInstance3D=road.get_node("RoadMesh")
 var before:PackedVector3Array=before_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 for child:Node in road.get_children():road.remove_child(child);child.queue_free()
 var hospital:=HillsideMedical.new();world.add_child(hospital);hospital.configure(world.terrain,road)
 road.build_mesh(world.terrain);hospital.build(world)
 var after:PackedVector3Array=(road.get_node("RoadMesh") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
 var localized:=before.size()==after.size();var changed:=0;var radius:=0.0
 if localized:
  for i in before.size():
   if before[i].distance_to(after[i])<.00001:continue
   changed+=1;var delta:=Vector2(after[i].x,after[i].z)-hospital.drive.junction
   radius=maxf(radius,delta.length())
   localized=localized and delta.dot(hospital.drive.junction_side)>0 and absf(delta.dot(hospital.drive.junction_tangent))<6.1 and delta.length()<12
 check(localized and changed>0,"only hospital-side junction snowbank vertices change (%d vertices, %.2fm radius)"%[changed,radius])
 var direct:=true
 for i in 65:
  if hospital.to_local(hospital.drive.points[i]).x<22.95:direct=false
 check(direct,"entry spur joins the east lane directly without doubling back across the service yard")
 world.player=Player.new();world.add_child(world.player);world.player.set_process(false);world.player.set_physics_process(false);world.player.walk_ribbons.assign([road,hospital.drive])
 var sled:=Snowmobile.new();world.add_child(sled);sled.world=world;sled.set_process(false)
 var rows:Array=[];var maxgrade:=0.0;var maxintrusion:=0.0;var rendered_grade:=0.0;var last:Dictionary={};var worst:Dictionary={};var penetration:Dictionary={}
 for i in hospital.drive.points.size():
  var p:Vector3=hospital.drive.points[i];sled.position=p
  var top:float=hospital.drive.floor_at_world(Vector3(p.x,NAN,p.z));var support:float=sled._gnd(p.x,p.z)
  var row:Dictionary={"i":i,"p":[p.x,p.y,p.z],"render":top,"support":support,"terrain":world._ground_y(p.x,p.z),"road":hospital.drive.road_distance(Vector2(p.x,p.z)),"guard":hospital.drive.road_guard(Vector2(p.x,p.z),hospital.drive.road_distance(Vector2(p.x,p.z)))}
  if support-top>maxintrusion:maxintrusion=support-top;penetration=row
  if not last.is_empty():
   var distance:=maxf(.001,Vector2(p.x-float(last.p[0]),p.z-float(last.p[2])).length())
   var grade:float=absf(support-float(last.support))/distance
   if grade>maxgrade:maxgrade=grade;worst=row
   rendered_grade=maxf(rendered_grade,absf(top-float(last.render))/distance)
  rows.append(row);last=row
 var file:=FileAccess.open("res://shots/military/drive-surfaces.json",FileAccess.WRITE);file.store_string(JSON.stringify(rows));file.close()
 print("DRIVE_SUPPORT_MAX ",maxgrade," at ",worst," INTRUSION ",maxintrusion," at ",penetration)
 check(hospital.drive.guarded_count>20000 and hospital.drive.road_max_delta<.00001,"original road lanes and unrelated shoulders remain unchanged")
 check(rendered_grade<=.20,"rendered drive is usable (%.2f%%)"%(rendered_grade*100))
 check(maxgrade<=.20 and maxintrusion<=.12,"actual snowmobile support is usable (%.2f%%, %.3fm intrusion)"%[maxgrade*100,maxintrusion])
 sled.position=hospital.drive.points[hospital.drive.points.size()/2]
 check(sled.surface_max()==Snowmobile.MAX_TRACK and sled.last_surface=="track","hospital drive uses packed-track grip and speed")
 var original_point:Vector2=road.points[10];sled.position=Vector3(original_point.x,0,original_point.y)
 check(sled.surface_max()==Snowmobile.MAX_ROAD and sled.last_surface=="road","original through-road handling remains unchanged")
 print("MEDICAL_DRIVE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
