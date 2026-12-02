extends SceneTree
class Site extends Node3D:
 var terrain:Terrain3D
 var player:Player
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1;print(("PASS " if ok else "FAIL ")+label)
 if not ok:failures+=1
func run()->void:
 var site:=Site.new();root.add_child(site)
 site.terrain=WorldEnvironmentBuilder.terrain(site,"res://data/terrain/valley_b","res://data/terrain/terrain_environment_assets.tres");site.terrain.set_physics_process(false)
 var bunker:=SouthRidgeBunker.new();site.add_child(bunker);bunker.configure(site.terrain);bunker.build(site);bunker.set_process(false)
 bunker.exterior_doors.main_entrance.restore({"open":true})
 check(bunker.rooms.size()==12,"three levels reserve twelve coherent room bays")
 var room_kits:=0;var corridor_kits:=0;var kit_collision:=false
 for child in bunker.get_children():
  if child.name.begins_with("WallKit_Corridor_B"):corridor_kits+=1
  elif child.name.begins_with("WallKit_"):room_kits+=1
  if child.name.begins_with("WallKit_"):
   for descendant in child.find_children("*", "CollisionObject3D", true, false):kit_collision=true
 check(room_kits==12 and corridor_kits==3,"all room and corridor wall finishes are present (%d rooms, %d corridors)"%[room_kits,corridor_kits])
 check(not kit_collision,"decorative wall kit adds no duplicate collision")
 check(bunker.hole_points.size()>10 and bunker.hole_points.size()<130,"terrain opening stays confined to the entrance cut (%d vertices)"%bunker.hole_points.size())
 var cover:=INF
 for box:AABB in bunker.buried_boxes:
  for ix in 11:
   for iz in 8:
    var p:=Vector3(lerpf(box.position.x,box.end.x,float(ix)/10),box.end.y,lerpf(box.position.z,box.end.z,float(iz)/7))
    var world_p:=bunker.to_global(p);cover=minf(cover,bunker.natural_height(world_p)-world_p.y)
 check(cover>3,"complete occupied shell remains beneath original hillside (minimum sampled cover %.2fm)"%cover)
 var roof_cover:=INF
 for x in [-1.9,0,1.9]:
  for z in range(8,21):
   var roof:=bunker.to_global(Vector3(x,3.05,z));roof_cover=minf(roof_cover,bunker.natural_height(roof)-roof.y)
 for x in range(-10,-3):
  for z in range(20,33):
   var roof:=bunker.to_global(Vector3(x,3.05,z));roof_cover=minf(roof_cover,bunker.natural_height(roof)-roof.y)
 check(roof_cover>.2,"entry tunnel and stair roof stay below the hillside (minimum %.2fm)"%roof_cover)
 var cap_support:=true
 for local:Vector2 in [Vector2(-3,5),Vector2(3,5),Vector2(0,9)]:
  var p:=bunker.to_global(Vector3(local.x,0,local.y));p.y=bunker.natural_height(p)+.045
  cap_support=cap_support and absf(bunker.floor_at_world(p)-p.y)<.01
 check(cap_support,"surface walking above the terrain cut retains matching snow-cap support")
 var blocked:=0;var unsupported:=0;var headroom:=0
 for link:Vector2i in bunker.nav_edges:
  var a:=bunker.graph_nodes[link.x];var b:=bunker.graph_nodes[link.y]
  for i in range(ceili(a.distance_to(b)/.15)+1):
   var p:=a.lerp(b,float(i)/maxi(1,ceili(a.distance_to(b)/.15)));var world_p:=bunker.to_global(p)
   var q:=bunker.resolve_at(world_p,world_p,.35)
   var obstructed:=q.distance_to(Vector2(world_p.x,world_p.z))>.01
   for part:Dictionary in bunker._block:
    if p.y+1.75<float(part.y0) or p.y>=float(part.y1)-.1:continue
    if (part.r as Rect2).grow(.33).has_point(Vector2(p.x,p.z)):obstructed=true
   if obstructed:blocked+=1;print("BLOCKED ",p)
   if is_nan(bunker.floor_at_world(world_p)):unsupported+=1;print("UNSUPPORTED ",p)
   if bunker.ceiling_at_world(world_p+Vector3.UP*1.7)<world_p.y+1.95:headroom+=1;print("LOW_HEADROOM ",p)
 check(blocked==0,"all graph links clear walls and stair guards (%d blocked)"%blocked)
 check(unsupported==0,"all graph links retain floor support (%d unsupported)"%unsupported)
 check(headroom==0,"all graph links have standing headroom (%d violations)"%headroom)
 var entrance:MedicalDoor=bunker.exterior_doors.main_entrance
 entrance.restore({"open":false})
 check(bunker.ray_t(bunker.to_global(Vector3(0,1.65,7)),bunker.global_basis.z,3)<3,"opaque service-door panels block projectiles at their former glazing height")
 entrance.restore({"open":true})
 var clear_approach:=true
 for x in [-.55,0,.55]:
  for step in 49:
   var z:float=-4+step*.25;var h:float=bunker.approach_floor(Vector2(x,z))
   var p:=bunker.to_global(Vector3(x,h,z));var old:=bunker.to_global(Vector3(x,h,z-.04))
   var resolved:Vector2=bunker.resolve_at(p,old,.35)
   if resolved.distance_to(Vector2(p.x,p.z))>.015:clear_approach=false
 check(clear_approach,"snow banks and rock dressing keep a usable approach and door opening clear")
 check(bunker.exterior_details.visual_draws<=7,"exterior detail batches stay within seven material/prop draws")
 for y in [-4,-8,-12]:
  var p:=bunker.room_world_pos(Vector3(3,y,26))
  check(absf(bunker.floor_at_world(p)-p.y)<.01,"height-aware support at floor %d"%y)
  check(bunker.is_sheltered_at(p+Vector3.UP*1.7),"underground precipitation shelter at floor %d"%y)
  check(HitZones.world_block(site.terrain,null,p+Vector3.UP*1.5,bunker.global_basis.x,2)==INF,"terrain above does not block an interior ray at floor %d"%y)
  var portal_samples:Array[float]=[]
  for step in 61:
   var z:float=24.0+step*.1
   var eye:=bunker.to_global(Vector3(-4.5,y+1.55,z))
   if bunker.ray_t(eye,bunker.global_basis.x,1.0)>.99:portal_samples.append(z)
  var hall_z:float=(bunker.rooms[(int(-y/4)-1)*4].door.z+bunker.rooms[(int(-y/4)-1)*4+2].door.z)*.5
  var portal_z:float=(portal_samples.front()+portal_samples.back())*.5 if not portal_samples.is_empty() else INF
  var direct_eye:=bunker.to_global(Vector3(-4.5,y+1.55,portal_z))
  check(absf(portal_z-hall_z)<.2 and bunker.ray_t(direct_eye,bunker.global_basis.x,4.5)>4.4,"floor %d stair portal lines up with all room entrances (portal %.1f, hall %.1f)"%[y,portal_z,hall_z])
  var stair_approach:=bunker.to_global(Vector3(-4.5,y+1.55,28.2))
  check(bunker.ray_t(stair_approach,bunker.global_basis.x,2.0)>1.8,"floor %d stair portal opens directly into its corridor"%y)
  var landing:=bunker.to_global(Vector3(-5.0,y,28.2))
  var jutting_wall:=false
  for blocker:Dictionary in bunker._block:
   var r:Rect2=blocker.r
   if float(blocker.y0)<=y+1.0 and float(blocker.y1)>y and r.position.x< -4.75 and r.end.x> -5.25 and r.position.y<28.65 and r.end.y>27.75:jutting_wall=true
  check(not is_nan(bunker.floor_at_world(landing)) and not jutting_wall,"floor %d portal opens onto an unobstructed supported landing"%y)
  var hall:=bunker.room_world_pos(Vector3(-3,y+1.55,26))
  check(bunker.ray_t(hall,-bunker.global_basis.z,1.5)<1.5 and bunker.ray_t(hall,bunker.global_basis.z,1.5)<1.5,"floor %d straight corridor has finished side walls"%y)
  var last_door:=bunker.room_world_pos(Vector3(7,y+1.55,26))
  check(bunker.ray_t(last_door,bunker.global_basis.x,4.0)<4.0,"floor %d corridor ends after the final room doors"%y)
 var rock:=bunker.to_global(Vector3(0,15,26))
 check(is_nan(bunker.floor_at_world(rock)),"surface walking cannot snap down to a buried floor")
 check(bunker.ray_t(bunker.to_global(Vector3(3,-6.5,26)),Vector3.DOWN,4)<4,"inter-storey floor blocks shots")
 print("BUNKER_STRUCTURE_TEST checks=%d failures=%d"%[checks,failures]);quit(1 if failures else 0)
