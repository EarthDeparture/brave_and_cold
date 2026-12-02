class_name MedicalDrive
extends WalkRibbon3D
## Hospital-only spur: curved centreline, a graded formation and metric road UVs.
const HALF_WIDTH:=2.4
const SHOULDER:=3.5
const REACH:=9.0
var points:Array[Vector3]=[]
var terrain:Terrain3D
var main:RoadNet
var owner_site:Node3D
var junction:=Vector2.ZERO
var turnaround:=Vector3.ZERO
var yard_surface:=WalkSurface.new()
var junction_side:=Vector2.ZERO
var junction_tangent:=Vector2.ZERO
var local_edges:Array[Vector2]=[]
var protected_samples:Dictionary={}
var guarded_count:=0
var road_max_delta:=0.0
var road_changed_at:=Vector2.ZERO
var clear_bounds:=Rect2()
var _mesh:MeshInstance3D

func plan(t:Terrain3D,r:RoadNet,site:Node3D)->void:
 terrain=t;main=r;owner_site=site
 var apron:Vector3=site.to_global(Vector3(0,0,17))
 for i in r.points.size()-1:
  if Geometry2D.get_closest_point_to_segment(HillsideMedical.CENTER,r.points[i],r.points[i+1]).distance_to(HillsideMedical.CENTER)<260:
   local_edges.append(r.points[i]);local_edges.append(r.points[i+1])
 var distances:Array[float]=[0.0]
 for i in range(1,r.points.size()):distances.append(distances[-1]+r.points[i].distance_to(r.points[i-1]))
 r._grade_profile(t,distances)
 var best:=INF;var index:=0
 for i in range(2,r.points.size()-2):
  var q:Vector2=r.points[i];var pos:=Vector3(q.x,r.profile[i],q.y)
  var distance:=Vector2(pos.x-apron.x,pos.z-apron.z).length()
  if distance<30 or distance>220 or site.to_local(pos).z<24:continue
  var tangent:Vector2=(r.points[i+1]-r.points[i-1]).normalized()
  var normal:=Vector2(-tangent.y,tangent.x)
  var toward:Vector2=(Vector2(apron.x,apron.z)-q).normalized()
  var grade:=absf(pos.y-apron.y)/distance
  if grade>.14:continue
  var score:=distance+maxf(0,grade-.105)*1800+(1-absf(normal.dot(toward)))*35
  if score<best and _approach_clear(q,normal if normal.dot(toward)>0 else -normal,apron):best=score;index=i
 assert(best<INF,"Hospital driveway requires a clear junction with a usable grade")
 junction=r.points[index];junction_tangent=(r.points[index+1]-r.points[index-1]).normalized()
 junction_side=Vector2(-junction_tangent.y,junction_tangent.x)
 if junction_side.dot(Vector2(apron.x,apron.z)-junction)<0:junction_side=-junction_side
 var start2:=junction+junction_side*3.2
 var start:=Vector3(start2.x,r.profile[index]+.085,start2.y)
 # Join the east service lane directly instead of reaching the rear door and doubling back.
 apron=site.to_global(Vector3(23,0,17))
 var c1:=start+Vector3(junction_side.x,0,junction_side.y)*18
 var c2:Vector3=apron+site.global_basis*Vector3(0,0,8)
 for i in 65:
  var u:=float(i)/64;var v:=1-u
  var p:Vector3=start*v*v*v+c1*3*v*v*u+c2*3*v*u*u+apron*u*u*u
  p.y=lerpf(start.y,apron.y,lerpf(u,smoothstep(0,1,u),.20))
  points.append(p)
 turnaround=site.to_global(Vector3(0,3.2,-22))
 _rounded([apron,site.to_global(Vector3(23,3.2,-22)),turnaround])
 clear_bounds=Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
 for p:Vector3 in points:clear_bounds=clear_bounds.expand(Vector2(p.x,p.z))
 clear_bounds=clear_bounds.grow(5)
 main.bank_openings.append({"center":junction,"side":junction_side,"tangent":junction_tangent,"half_length":6.0})
 # Retain every main-road cross-section sample. Hospital work may not alter any.
 for i in r.points.size():
  var tangent:Vector2=(r.points[mini(i+1,r.points.size()-1)]-r.points[maxi(i-1,0)]).normalized()
  for cross:Array in RoadNet.XS:
   var side:float=cross[0]
   var q:Vector2=r.points[i]+Vector2(-tangent.y,tangent.x)*side
   if absf(side)<5 or absf((q-junction).dot(junction_tangent))>9 or (q-junction).dot(junction_side)<0 or (q-junction).dot(junction_side)>20:protected_samples[q]=t.data.get_height(Vector3(q.x,0,q.y))


func _approach_clear(q:Vector2,normal:Vector2,apron:Vector3)->bool:
 var start:=q+normal*3.2;var c1:=start+normal*18
 var c2p:Vector3=apron+owner_site.global_basis*Vector3(0,0,12)
 var c2:=Vector2(c2p.x,c2p.z);var end:=Vector2(apron.x,apron.z)
 for i in range(1,33):
  var u:=float(i)/32;var v:=1-u
  var p:=start*v*v*v+c1*3*v*v*u+c2*3*v*u*u+end*u*u*u
  if p.distance_to(q)>26 and road_distance(p)<18:return false
 return true
func _rounded(anchors:Array)->void:
 var previous:Vector3=anchors[0]
 for i in range(1,anchors.size()-1):
  var corner:Vector3=anchors[i];var next:Vector3=anchors[i+1]
  var entry:Vector3=corner+(previous-corner).normalized()*6
  var exit:Vector3=corner+(next-corner).normalized()*6
  _line(points[-1],entry)
  for k in range(1,13):
   var u:=float(k)/12;points.append(entry*(1-u)*(1-u)+corner*2*(1-u)*u+exit*u*u)
  previous=corner
 _line(points[-1],anchors[-1])
func _line(a:Vector3,b:Vector3)->void:
 for i in range(1,maxi(2,ceili(a.distance_to(b)))+1):points.append(a.lerp(b,float(i)/maxi(2,ceili(a.distance_to(b)))))
func road_distance(q:Vector2)->float:
 var best:=INF
 for i in range(0,local_edges.size(),2):best=minf(best,Geometry2D.get_closest_point_to_segment(q,local_edges[i],local_edges[i+1]).distance_to(q))
 return best
func throat(q:Vector2)->bool:
 var relative:=q-junction
 return relative.dot(junction_side)>6.0 and relative.dot(junction_side)<18 and absf(relative.dot(junction_tangent))<7
func road_guard(q:Vector2,road_d:float)->float:
 if road_d>=13:return 1.0
 if not throat(q):return 0.0
 var relative:=q-junction
 return smoothstep(6.0,7.5,relative.dot(junction_side))*(1-smoothstep(15,18,relative.dot(junction_side)))*(1-smoothstep(4,7,absf(relative.dot(junction_tangent))))
func cleared(x:float,z:float)->bool:
 var q:=Vector2(x,z)
 if q.distance_to(Vector2(turnaround.x,turnaround.z))<12:return true
 if not clear_bounds.has_point(q):return false
 for i in points.size()-1:
  if Geometry2D.get_closest_point_to_segment(q,Vector2(points[i].x,points[i].z),Vector2(points[i+1].x,points[i+1].z)).distance_to(q)<5:return true
 return false
func grade()->void:
 var best:Dictionary={}
 for i in points.size()-1:
  var a:=points[i];var b:=points[i+1];var ab:=Vector2(b.x-a.x,b.z-a.z)
  for x in range(floori(minf(a.x,b.x)-REACH),ceili(maxf(a.x,b.x)+REACH)+1):
   for z in range(floori(minf(a.z,b.z)-REACH),ceili(maxf(a.z,b.z)+REACH)+1):
    var q:=Vector2(x,z);var u:=clampf((q-Vector2(a.x,a.z)).dot(ab)/maxf(.001,ab.length_squared()),0,1)
    var distance:=q.distance_to(Vector2(a.x,a.z)+ab*u)
    if distance<=REACH and (not best.has(q) or distance<best[q].x):best[q]=Vector2(distance,lerpf(a.y,b.y,u))
 for x in range(floori(turnaround.x)-14,ceili(turnaround.x)+15):
  for z in range(floori(turnaround.z)-14,ceili(turnaround.z)+15):
   var q:=Vector2(x,z);var d:=q.distance_to(Vector2(turnaround.x,turnaround.z))
   if d<13 and (not best.has(q) or maxf(0,d-4)<best[q].x):best[q]=Vector2(maxf(0,d-4),turnaround.y)
 for q:Vector2 in best:
  var road_d:=road_distance(q)
  var guard:=road_guard(q,road_d)
  if guard<=0:continue # Only this junction may cut its shoulder; main lanes remain protected.
  var value:Vector2=best[q];var p:=Vector3(q.x,0,q.y)
  var weight:float=(1-smoothstep(SHOULDER,REACH,value.x))*guard
  terrain.data.set_height(p,lerpf(terrain.data.get_height(p),value.y-.05,weight))
  if main.road_mask!=null and value.x<REACH:
   var px:=Vector2i(roundi(q.x)+1024,roundi(q.y)+1024)
   main.road_mask.set_pixelv(px,Color(1,1,1,1))
 terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT,true,false)
 if main.road_mask!=null:terrain.material.set_shader_param("road_mask",ImageTexture.create_from_image(main.road_mask))
 for q:Vector2 in protected_samples:
  var difference:float=absf(terrain.data.get_height(Vector3(q.x,0,q.y))-float(protected_samples[q]))
  if difference>road_max_delta:road_max_delta=difference;road_changed_at=q
 guarded_count=protected_samples.size();protected_samples.clear()
 print("HOSPITAL_ROAD_GUARD samples=",guarded_count," delta=",road_max_delta," at=",road_changed_at)

func build()->void:
 var rows:Array=[];var distance:=0.0;var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var offsets:Array[float]=[-3.5,-2.4,-2.2,-1.2,0,1.2,2.2,2.4,3.5]
 for i in points.size():
  var p:=points[i]
  if i>0:distance+=Vector2(p.x-points[i-1].x,p.z-points[i-1].z).length()
  var delta:Vector3=points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]
  var normal:=Vector2(-delta.z,delta.x).normalized();var row:Array=[]
  for offset in offsets:
   var q:=Vector2(p.x,p.z)+normal*offset
   var height:=terrain.data.get_height(Vector3(q.x,0,q.y))+.025
   # The throat drapes over the existing road's actual walk mesh; never a floating overlay.
   if road_distance(q)<6.5:height=maxf(RoadNet.lift(height,q.x,q.y)+.012,p.y-.025)
   elif absf(offset)<=HALF_WIDTH:height=p.y-.025
   var local:Vector3=owner_site.to_local(Vector3(q.x,height,q.y))
   if Rect2(-15,10,30.3,8).has_point(Vector2(local.x,local.z)) or Rect2(15.3,8.3,5.5,9.7).has_point(Vector2(local.x,local.z)):
    height=minf(height,owner_site.global_position.y-.025)
   row.append(Vector3(q.x,height,q.y))
  rows.append(row)
  if i==0:continue
  var d0:=distance-Vector2(p.x-points[i-1].x,p.z-points[i-1].z).length()
  for j in offsets.size()-1:
   for v:Array in [[rows[i-1][j],Vector2(offsets[j]*1.4,d0+20)],[row[j],Vector2(offsets[j]*1.4,distance+20)],[rows[i-1][j+1],Vector2(offsets[j+1]*1.4,d0+20)],[rows[i-1][j+1],Vector2(offsets[j+1]*1.4,d0+20)],[row[j],Vector2(offsets[j]*1.4,distance+20)],[row[j+1],Vector2(offsets[j+1]*1.4,distance+20)]]:
    st.set_uv(v[1]);st.set_color(Color.WHITE);st.add_vertex(v[0])
 walk_surface.build(rows);st.generate_normals();st.generate_tangents()
 _mesh=MeshInstance3D.new();_mesh.mesh=st.commit();_mesh.material_override=main._road_material;_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_mesh.visibility_range_end=400;add_child(_mesh)

 _build_turning_court()
 main.service_ribbons.append(self)
func _build_turning_court()->void:
 var rows:Array=[];var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var center:=turnaround+Vector3.UP*.025
 for i in 49:
  var angle:=TAU*float(i)/48;var edge:=center+Vector3(cos(angle),0,sin(angle))*8
  rows.append([center,edge])
  if i==0:continue
  for p:Vector3 in [center,rows[i-1][1],edge]:
   st.set_normal(Vector3.UP);st.set_uv(Vector2(p.x-center.x,p.z-center.z));st.add_vertex(p)
 yard_surface.build(rows)
 var mesh:=MeshInstance3D.new();mesh.mesh=st.commit()
 var mat:=ShaderMaterial.new();mat.shader=preload("res://world/shaders/medical_forecourt.gdshader")
 mat.set_shader_parameter("powder_albedo",preload("res://assets/environment_detail/textures/powder_alb.png"))
 mat.set_shader_parameter("powder_normal",preload("res://assets/environment_detail/textures/powder_nrm.png"))
 mesh.material_override=mat;mesh.visibility_range_end=350;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(mesh)
func floor_at_world(foot:Vector3,_terrain_height:float=NAN)->float:
 var road_height:=super.floor_at_world(foot,_terrain_height)
 var yard_height:=yard_surface.height_at(foot.x,foot.z,foot.y)
 return yard_height if is_nan(road_height) else (road_height if is_nan(yard_height) else maxf(road_height,yard_height))
