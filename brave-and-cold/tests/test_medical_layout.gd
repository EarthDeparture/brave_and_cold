extends SceneTree
class Site extends Node3D:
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
 var world:=Site.new();root.add_child(world)
 world.terrain=WorldEnvironmentBuilder.terrain(world,"res://data/terrain/valley_b","res://data/terrain/terrain_environment_assets.tres");world.terrain.set_physics_process(false)
 world.road=RoadNet.new();world.add_child(world.road);await world.road.plan();await world.road.grade_terrain(world.terrain)
 var hospital:=HillsideMedical.new();world.add_child(hospital);hospital.configure(world.terrain,world.road);hospital.build(world)
 check(hospital.door_fixtures.size()==hospital.room_defs.size()+11,"every clinical, store, core and exterior opening has a fitted door set")
 var fitted:=true
 for door:Dictionary in hospital.door_fixtures:
  fitted=fitted and absf(float(door.leaves[0].span)+float(door.leaves[1].span)+.05-float(door.width))<.001
 check(fitted,"door pairs fit their actual openings with consistent edge clearances")
 var lettering_ok:=true;var letter_count:=0
 for child:Node in hospital.get_children():
  if child is Label3D and child.get_meta("medical_sign_text",false):
   letter_count+=1
   lettering_ok=lettering_ok and child.shaded and not child.no_depth_test and not child.fixed_size and not child.double_sided
 check(lettering_ok and letter_count>=hospital.sign_fixtures.size() and hospital.sign_fixtures.size()>25,"mounted signage uses lit, depth-tested, single-sided lettering")
 var mounted:=true
 for sign:Dictionary in hospital.sign_fixtures:
  if sign.exterior:continue
  var normal:Vector3=hospital.global_basis*sign.normal
  var eye:=hospital.to_global(sign.position)+normal*.1
  if hospital.ray_t(eye,-normal,.4)>=.4:
   mounted=false;print("UNSUPPORTED_SIGN ",sign.text," at ",sign.position)
 check(mounted,"every interior sign is mounted in front of a real wall or counter")
 var below_ceiling:=true
 for sign:Dictionary in hospital.sign_fixtures:
  if sign.exterior:continue
  var p:Vector3=sign.position
  var toward:Vector3=sign.normal
  var eye:=hospital.to_global(p+toward*.30-Vector3.UP*.50)
  var ceiling:=hospital.ceiling_at_world(eye)
  if is_finite(ceiling) and hospital.to_global(p+Vector3.UP*(sign.size.y*.5)).y>ceiling-.015:
   below_ceiling=false;print("CLIPPED_SIGN ",sign.text," at ",p)
 check(below_ceiling,"all interior sign plates fit below their actual bay ceiling")
 var clinical:Dictionary=hospital.door_fixtures.filter(func(d:Dictionary)->bool:return d.id=="1B0")[0]
 var hinge:Vector3=clinical.leaves[0].hinge;var span:float=clinical.leaves[0].span
 var panel:=hinge+Vector3(-.30,.65,span*.5+.025)
 var glass:=hinge+Vector3(-.30,1.605,span*.5+.025)
 check(hospital.ray_t(hospital.to_global(panel),hospital.global_basis.x,.6)<.6 and hospital.ray_t(hospital.to_global(glass),hospital.global_basis.x,.6)>=.6,"door leaves block shots at opaque panels while the modeled vision opening stays clear")
 check(hospital.stair_flights.size()==8,"two complete internal and external switchbacks connect all storeys")
 var narrow:=false
 for landing:Dictionary in hospital.landings:
  var r:Rect2=landing.rect
  if minf(r.size.x,r.size.y)<1.99:narrow=true
 check(not narrow,"every floor and half landing has at least two metres of clear platform depth")
 var min_clearance:=INF;var worst:=Vector3.ZERO
 for x in range(-29,30):
  for z in range(-19,20):
   var p:=Vector2(x*.5,z*.5);var floor:=INF
   for surface:Dictionary in hospital._surf:
    var h:=hospital._surface_h(surface,p)
    if not is_nan(h):floor=minf(floor,h)
   if not is_finite(floor):continue
   var point:=hospital.to_global(Vector3(p.x,0,p.y));var ground:float=world.terrain.data.get_height(point)-hospital.position.y
   if floor-ground<min_clearance:min_clearance=floor-ground;worst=Vector3(p.x,ground,p.y)
 check(is_finite(min_clearance) and min_clearance>.30,"terrain stays below every occupied floor including corners (%.2fm at %s)"%[min_clearance,worst])
 check(hospital.drive.road_max_delta<.00001,"hospital work preserves main road samples")
 var overlaps:=0
 for i in hospital._surf.size():
  var a:Dictionary=hospital._surf[i]
  if a.axis!="":continue
  for j in range(i+1,hospital._surf.size()):
   var b:Dictionary=hospital._surf[j]
   if b.axis!="" or absf(float(a.y0)-float(b.y0))>.001:continue
   var shared:Rect2=(a.r as Rect2).intersection(b.r)
   if shared.get_area()>.0001:overlaps+=1
 check(overlaps==0,"flat floor and landing slabs meet at edges without coplanar overlap")
 var apron_clear:=true
 for x in range(-14,21):
  for z in range(11,18):
   var sample:=hospital.to_global(Vector3(x,0,z))
   if world.terrain.data.get_height(sample)>hospital.position.y-.28:apron_clear=false
 check(apron_clear,"terrain stays beneath the complete rear and stair apron")
 var blocked:=0;var unsupported:=0;var low_headroom:=0;var example:="";var bad_edges:Dictionary={}
 for edge:Vector2i in hospital.nav_edges:
  var a:Vector3=hospital.graph_nodes[edge.x];var b:Vector3=hospital.graph_nodes[edge.y]
  var steps:=maxi(2,ceili(a.distance_to(b)/.2))
  for i in range(steps+1):
   var p:=a.lerp(b,float(i)/steps);var world_p:=hospital.to_global(p)
   var q:=hospital.resolve_at(world_p,world_p,.35)
   if not hospital._clear_foot(p):
    blocked+=1
    bad_edges[str(a)+" -> "+str(b)]=p
    if example=="":example="%s -> %s at %s"%[a,b,p]
   if is_nan(hospital.floor_at_world(world_p)):unsupported+=1
   var ceiling:=hospital.ceiling_at_world(world_p+Vector3.UP*1.69)
   if ceiling<world_p.y+1.95:low_headroom+=1
 for edge:String in bad_edges:print("BAD_NAV_EDGE ",edge," at ",bad_edges[edge])
 print("MEDICAL_NAV blocked=",blocked," unsupported=",unsupported," headroom=",low_headroom," example=",example)
 check(blocked==0,"all navigation links clear walls, doors, beds and stair guards")
 check(unsupported==0,"all navigation links retain floor support through landings and stairs")
 check(low_headroom==0,"all navigation links preserve standing headroom")
 var previous:=hospital.to_global(Vector3(-13.8,6.4,0));var safe:=hospital.safe_legacy_foot(previous)
 check(safe.distance_to(previous)>.1 and hospital._clear_foot(hospital.to_local(safe)),"old stair-well save positions migrate to a clear supported point")
 check(hospital.state_dict().layout_version==HillsideMedical.LAYOUT_VERSION and hospital.stock.size()==6,"layout version preserves six saved supply identities")
 var batches:=0;var instances:=0
 for child:Node in hospital.get_children():
  if child is MultiMeshInstance3D:batches+=1;instances+=child.multimesh.instance_count
 print("MEDICAL_STATIC_GEOMETRY batches=%d box_instances=%d doors=%d signs=%d"%[batches,instances,hospital.door_fixtures.size(),hospital.sign_fixtures.size()])
 print("MEDICAL_LAYOUT_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
