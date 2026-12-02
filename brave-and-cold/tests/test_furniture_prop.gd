extends SceneTree
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func run()->void:
 var tables:Array[FurnitureProp]=[]
 for variant in ["barracks","compact","mess"]:
  var table:=FurnitureProp.new();root.add_child(table);table.configure("utility_table",variant);tables.append(table)
  var height:=table.dimensions.y;var half:=table.dimensions.z*.5
  check(table.ray_t(Vector3(0,height+.10,-half-1),Vector3.BACK,half*2+2)==INF,variant+": clear air above top is open")
  check(table.ray_t(Vector3(0,.40,-half-1),Vector3.BACK,half*2+2)==INF,variant+": open under-table path passes between legs")
  check(table.ray_t(Vector3(0,height-.0175,-half-1),Vector3.BACK,half*2+2)<2,variant+": tabletop blocks shots at its real height")
  var x:=table.dimensions.x*.5-.075
  check(table.ray_t(Vector3(x,.40,-half-1),Vector3.BACK,half*2+2)<2,variant+": steel leg blocks shots")
  check(table.ray_t(Vector3(x,.18,-half-1),Vector3.BACK,half*2+2)<2,variant+": visible low end brace blocks shots")
  check(table.ray_t(Vector3(0,height-.0625,-half-1),Vector3.BACK,half*2+2)<2,variant+": shallow apron blocks shots")
  check(table.walking_rect().size==Vector2(table.dimensions.x,table.dimensions.z),variant+": precise walking footprint retained")
  var meshes:=table.find_children("*","MeshInstance3D",true,false);var triangles:=0
  for mesh:MeshInstance3D in meshes:
   for i in mesh.mesh.get_surface_count():triangles+=mesh.mesh.surface_get_array_index_len(i)/3
  check(meshes.size()==2 and triangles<=650,variant+": two surfaces within triangle budget (%d)"%triangles)
  check(meshes.all(func(mesh:MeshInstance3D)->bool:return mesh.visibility_range_end>=900),variant+": structural cover remains visible throughout weapon range")
  var bounds:=AABB();var first_mesh:=true
  for mesh:MeshInstance3D in meshes:
   var local:=table.global_transform.affine_inverse()*mesh.global_transform;var box:=local*mesh.get_aabb()
   bounds=box if first_mesh else bounds.merge(box);first_mesh=false
  check(bounds.size.distance_to(table.dimensions)<.003 and absf(bounds.position.y)<.002,variant+": imported model bounds agree with authored collision dimensions")
 var first:FurnitureProp=tables[0];first.position=Vector3(11,4,-6);first.rotation.y=PI*.37
 var from:=first.to_global(Vector3(0,.40,-2));var direction:=first.global_basis*Vector3.BACK
 check(first.ray_t(from,direction,4)==INF,"rotated elevated table keeps its open underside")
 from=first.to_global(Vector3(0,.7425,-2))
 check(first.ray_t(from,direction,4)<2,"rotated elevated table has aligned bullet volumes")
 var another:=FurnitureProp.new();root.add_child(another);another.configure("utility_table","barracks")
 var a:MeshInstance3D=first.find_children("*","MeshInstance3D",true,false)[0];var b:MeshInstance3D=another.find_children("*","MeshInstance3D",true,false)[0]
 check(a.mesh==b.mesh and a.get_surface_override_material(0)!=null and a.get_surface_override_material(0)==b.get_surface_override_material(0),"repeated placements share mesh and material resources")
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/outpost/manifest.json"))
 var scene:Node3D=load("res://assets/outpost/bar1.glb").instantiate();var barracks:=OutpostHQ.new();root.add_child(barracks);barracks.setup(manifest.bar1,scene,Vector3.ZERO,0);barracks.set_process(false)
 check(barracks.furniture.size()==1,"barracks creates the reusable prop from placement data")
 check(barracks.ray_t(Vector3(-7.2,1.75,.6),Vector3.RIGHT,1.4)==INF,"barracks no longer treats air above the table as a wall")
 check(barracks.ray_t(Vector3(-7.2,.70,.6),Vector3.RIGHT,1.4)==INF,"barracks weapon query sees the open under-table path")
 check(barracks.ray_t(Vector3(-7.2,1.0425,.6),Vector3.RIGHT,1.4)<1.4,"barracks weapon query retains the actual tabletop")
 var pushed:=barracks.resolve(-6.5,.6,.35)
 check(pushed.distance_to(Vector2(-6.5,.6))>.1,"walking still resolves away from the table")
 another.set_shot_debug(true)
 check(another._shot_debug.get_child_count()==another.shot_boxes.size(),"optional debug shows authored bullet shapes")
 another.set_shot_debug(false)
 check(not another._shot_debug.visible,"debug rendering is disabled on request")
 check(HitZones.building_block([another],Vector3(0,1,-2),Vector3.BACK,4)==INF,"standalone reusable placement participates in shared trace API")
 check(HitZones.building_block([another],Vector3(0,.7425,-2),Vector3.BACK,4)<2,"standalone reusable placement preserves tabletop cover")
 print("FURNITURE_PROP_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
