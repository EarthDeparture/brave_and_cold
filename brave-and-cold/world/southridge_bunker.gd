class_name SouthRidgeBunker
extends OutpostTower
## Structural first pass. Local +Z points into the hill. Entrance and buried volumes are distinct.
const BunkerHydroponicsScript = preload("res://world/bunker_hydroponics.gd")
const CENTER:=Vector2(200,250)
const BOUNDS_RADIUS:=46.0
const ROOM_Z_SHIFT:=2.2
static var instances:Array[SouthRidgeBunker]=[]
var world_ref:Node3D
var terrain_ref:Terrain3D
var solids:Array[AABB]=[]
var voids:Array[AABB]=[]
var buried_boxes:Array[AABB]=[]
var ray_triangles:Array[PackedVector3Array]=[]
var exterior_ray_groups:Array[Dictionary]=[]
var exterior_details:Dictionary={}
var exterior_doors:Dictionary={}
var door_fixtures:Array[Dictionary]=[]
var sign_fixtures:Array[Dictionary]=[]
var rooms:Array[Dictionary]=[]
var graph:=AStar3D.new()
var graph_nodes:Array[Vector3]=[]
var nav_edges:Array[Vector2i]=[]
var layout:Dictionary
var _materials:Dictionary={}
var natural:Dictionary={}
var hole_points:Array[Vector3]=[]
var approach_y:=0.0
var lights:Array[OmniLight3D]=[]
var light_mounts:Array[Transform3D]=[]
var furniture:Array[FurnitureProp]=[]
var decorations:Array[FurnitureProp]=[]
var utility_fixtures:Array[FurnitureProp]=[]
var stove:Stove
var hydroponics
var fixture_shot_groups:Array[Dictionary]=[]
var portal_light:OmniLight3D
var _light_tick:=0.0
var _built:=false
func configure(t:Terrain3D)->void:
 terrain_ref=t
 var y:float=t.data.get_height(Vector3(CENTER.x,0,CENTER.y))
 var dx:float=t.data.get_height(Vector3(CENTER.x+3,0,CENTER.y))-t.data.get_height(Vector3(CENTER.x-3,0,CENTER.y))
 var dz:float=t.data.get_height(Vector3(CENTER.x,0,CENTER.y+3))-t.data.get_height(Vector3(CENTER.x,0,CENTER.y-3))
 position=Vector3(CENTER.x,y-.15,CENTER.y);rotation.y=atan2(dx,dz)
 for x in range(140,261):
  for z in range(190,311):natural[Vector2i(x,z)]=t.data.get_height(Vector3(x,0,z))
 approach_y=natural_height(to_global(Vector3(0,0,-4)))-global_position.y
func _open_terrain()->void:
 # Cut only after deterministic surface vegetation has been generated.
 var t:=terrain_ref
 for x in range(185,220):
  for z in range(225,265):
   var p:=Vector3(x,0,z);var q:=to_local(p)
   if absf(q.x)<3.0 and q.z>=-1.5 and q.z<=10:
    t.data.set_control_hole(p,true);hole_points.append(p)
   elif absf(q.x)<3.3 and q.z>=-5 and q.z<0:
    var target:float=global_position.y+lerpf(approach_y,0,clampf((q.z+4)/4,0,1))-.16
    var blend:float=(1-smoothstep(2.0,3.3,absf(q.x)))*smoothstep(-5,-4,q.z)
    t.data.set_height(p,lerpf(t.data.get_height(p),target,blend))
 t.data.update_maps(Terrain3DRegion.TYPE_CONTROL,true,false)
 t.data.update_maps(Terrain3DRegion.TYPE_HEIGHT,true,false)
func natural_height(p:Vector3)->float:
 var x:=floori(p.x);var z:=floori(p.z);var u:=p.x-x;var v:=p.z-z
 return lerpf(lerpf(float(natural.get(Vector2i(x,z),0)),float(natural.get(Vector2i(x+1,z),0)),u),lerpf(float(natural.get(Vector2i(x,z+1),0)),float(natural.get(Vector2i(x+1,z+1),0)),u),v)
func is_cleared(x:float,z:float)->bool:
 var p:=to_local(Vector3(x,global_position.y,z))
 return Rect2(-6,-6,12,20).has_point(Vector2(p.x,p.z))
static func point_in_void(p:Vector3)->bool:
 for bunker:SouthRidgeBunker in instances:
  if is_instance_valid(bunker) and bunker.in_void(p):return true
 return false
func in_void(p:Vector3)->bool:
 var q:=to_local(p)
 if q.x< -11 or q.x>11 or q.z< -5 or q.z>35:return false
 for volume:AABB in voids:
  if volume.has_point(q):return true
 return false
func _exit_tree()->void:instances.erase(self)
func _mat(key:String,color:Color)->StandardMaterial3D:
 if _materials.has(key):return _materials[key]
 var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=.88
 var palette:Dictionary={"door_leaf":Color(.44,.51,.45),"door_enamel":Color(.29,.36,.32),"door_gasket":Color(.10,.12,.11),"door_metal":Color(.51,.54,.52),"door_glass":Color(.40,.54,.51,.20),"sign_frame":Color(.29,.36,.32),"sign_face":Color(.82,.83,.75),"sign_green":Color(.20,.34,.28),"equipment_olive":Color(.34,.39,.36),"equipment_dark":Color(.20,.25,.23),"equipment_detail":Color(.56,.58,.51),"bedding":Color(.48,.50,.44),"grow_leaf":Color(.28,.40,.29),"grow_light":Color(.72,.76,.62)}
 if palette.has(key):mat.albedo_color=palette[key]
 if key in ["concrete","floor","bunker_wet_floor","bunker_grow_floor","rock","snow","stair","stair_soffit"]:
  mat.albedo_texture=load("res://assets/environment_detail/textures/powder_alb.png" if key=="snow" else "res://assets/cc0/concfloor_alb.png" if key in ["concrete","floor","bunker_wet_floor","bunker_grow_floor","stair","stair_soffit"] else "res://assets/clinic/clinic_plaster.png")
  mat.uv1_triplanar=true;mat.uv1_world_triplanar=true;mat.uv1_scale=Vector3.ONE*.42
  if key in ["concrete","floor","bunker_wet_floor","bunker_grow_floor","stair","stair_soffit"]:
   mat.normal_enabled=true;mat.normal_texture=load("res://assets/cc0/concfloor_nrm.png");mat.normal_scale=.18 if key=="concrete" else .25 if key in ["stair","stair_soffit"] else .32;mat.roughness=.96
 if key=="concrete":mat.albedo_color=Color(.68,.68,.64)
 if key=="floor":mat.albedo_color=Color(.64,.66,.62)
 if key=="stair":mat.albedo_color=Color(.55,.58,.55)
 if key=="stair_soffit":mat.albedo_color=Color(.59,.61,.58)
 if key=="stair_steel":mat.albedo_color=Color(.29,.34,.33);mat.metallic=.62;mat.roughness=.72
 if key=="bunker_wet_floor":mat.albedo_color=Color(.54,.58,.56);mat.roughness=.88
 if key=="bunker_grow_floor":mat.albedo_color=Color(.54,.59,.49);mat.roughness=.91
 if key=="door_glass":mat.albedo_color=Color(.30,.36,.30);mat.roughness=.93
 if key=="lamp":mat.emission_enabled=true;mat.emission=Color(.7,.50,.25);mat.emission_energy_multiplier=.6
 if key=="grow_light":mat.emission_enabled=true;mat.emission=Color(.55,.62,.38);mat.emission_energy_multiplier=.32
 _materials[key]=mat;return mat
func _box(at:Vector3,size:Vector3,key:String,color:Color,solid:=true)->MeshInstance3D:
 var mi:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=size;mi.mesh=mesh;mi.position=at;mi.material_override=_mat(key,color);add_child(mi)
 if solid:
  var box:=AABB(at-size*.5,size);solids.append(box)
  _block.append({"r":Rect2(box.position.x,box.position.z,box.size.x,box.size.z),"y0":box.position.y,"y1":box.end.y})
 return mi
func room_shift_z()->float:return ROOM_Z_SHIFT
func room_world_pos(p:Vector3)->Vector3:return to_global(p+Vector3(0,0,ROOM_Z_SHIFT))
func _room_snapshot()->Dictionary:
 return {"children":get_child_count(),"surfaces":_surf.size(),"blockers":_block.size(),"solids":solids.size(),"voids":voids.size(),"buried":buried_boxes.size(),"rooms":rooms.size(),"mounts":light_mounts.size(),"signs":sign_fixtures.size(),"shots":fixture_shot_groups.size()}
func _shift_aabb_z(box:AABB)->AABB:
 box.position.z+=ROOM_Z_SHIFT;return box
func _shift_room_section(s:Dictionary)->void:
 # Move the authored room section as one unit: its render nodes and every matching
 # gameplay surface, blocker, shot box, room door, and light stay in register.
 for i in range(int(s.children),get_child_count()):
  var child:Node=get_child(i)
  if child is Node3D:(child as Node3D).position.z+=ROOM_Z_SHIFT
 for i in range(int(s.surfaces),_surf.size()):
  var surface:Dictionary=_surf[i];var rect:Rect2=surface.r;rect.position.y+=ROOM_Z_SHIFT;surface.r=rect;_surf[i]=surface
 for i in range(int(s.blockers),_block.size()):
  var blocker:Dictionary=_block[i];var rect:Rect2=blocker.r;rect.position.y+=ROOM_Z_SHIFT;blocker.r=rect;_block[i]=blocker
 for i in range(int(s.solids),solids.size()):solids[i]=_shift_aabb_z(solids[i])
 for i in range(int(s.voids),voids.size()):voids[i]=_shift_aabb_z(voids[i])
 for i in range(int(s.buried),buried_boxes.size()):buried_boxes[i]=_shift_aabb_z(buried_boxes[i])
 for i in range(int(s.rooms),rooms.size()):
  var room:Dictionary=rooms[i];var rect:Rect2=room.rect;rect.position.y+=ROOM_Z_SHIFT;room.rect=rect
  var door:Vector3=room.door;door.z+=ROOM_Z_SHIFT;room.door=door;rooms[i]=room
 for i in range(int(s.mounts),light_mounts.size()):
  var mount:Transform3D=light_mounts[i];mount.origin.z+=ROOM_Z_SHIFT;light_mounts[i]=mount
 for i in range(int(s.signs),sign_fixtures.size()):
  var sign:Dictionary=sign_fixtures[i];var pos:Vector3=sign.position;pos.z+=ROOM_Z_SHIFT;sign.position=pos;sign_fixtures[i]=sign
 for i in range(int(s.shots),fixture_shot_groups.size()):
  var group:Dictionary=fixture_shot_groups[i];group.bounds=_shift_aabb_z(group.bounds)
  var boxes:Array[AABB]=group.boxes
  for j in boxes.size():boxes[j]=_shift_aabb_z(boxes[j])
  group.boxes=boxes;fixture_shot_groups[i]=group
func _slab(rect:Rect2,y:float,roof:=false)->void:
 _box(Vector3(rect.get_center().x,y-.12,rect.get_center().y),Vector3(rect.size.x,.24,rect.size.y),"concrete" if roof else "floor",Color(.60,.64,.63) if roof else Color(.49,.54,.53),false)
 solids.append(AABB(Vector3(rect.position.x,y-.24,rect.position.y),Vector3(rect.size.x,.24,rect.size.y)))
 if not roof:_surf.append({"r":rect,"y0":y,"y1":y,"axis":"","dir":1,"steps":1})
func _wall(axis:String,c:float,lo:float,hi:float,y:float,height:float,door:float=INF,width:=1.6)->void:
 var edges:Array[float]=[lo,hi]
 if is_finite(door):edges.append(door-width*.5);edges.append(door+width*.5)
 edges.sort()
 for i in edges.size()-1:
  var a:=edges[i];var b:=edges[i+1];var open:=is_finite(door) and (a+b)*.5>door-width*.5 and (a+b)*.5<door+width*.5
  var h:float=height-2.4 if open else height;var yy:float=y+2.4+h*.5 if open else y+h*.5
  var at:=Vector3((a+b)*.5,yy,c) if axis=="x" else Vector3(c,yy,(a+b)*.5)
  _box(at,Vector3(b-a,h,.24) if axis=="x" else Vector3(.24,h,b-a),"concrete",Color(.66,.68,.63))
 if is_finite(door):
  for offset in [-width*.5,width*.5]:
   var at:=Vector3(door+offset,y+1.2,c) if axis=="x" else Vector3(c,y+1.2,door+offset)
   _box(at,Vector3(.07,2.4,.29) if axis=="x" else Vector3(.29,2.4,.07),"door_enamel",Color(.29,.36,.32),false)
func build(host:Node3D,saved:Dictionary={})->void:
 if _built:return
 _built=true;world_ref=host;world=host;name="SouthRidgeBunker";instances.append(self)
 layout=JSON.parse_string(FileAccess.get_file_as_string("res://data/southridge_bunker_layout.json"))
 _open_terrain()
 _entry()
 var room_start:=_room_snapshot();_levels();_shift_room_section(room_start)
 _stairs()
 for y in [-4.0,-8.0,-12.0]:_wall("z",-4,32,32+ROOM_Z_SHIFT,y,3)
 _navigation();_collar()
 preload("res://world/bunker_wall_kit.gd").build(self,rooms,[-4.0,-8.0,-12.0])
 MedicalFixtures.door(self,"main_entrance","x",8,0,0,2.4,2.4,1,true)
 preload("res://world/bunker_exterior.gd").finish_door(self)
 room_start=_room_snapshot();preload("res://world/bunker_furnishings.gd").build(self,false);_shift_room_section(room_start)
 preload("res://world/bunker_furnishings.gd").fixtures(self)
 room_start=_room_snapshot();hydroponics=BunkerHydroponicsScript.new();hydroponics.build(self,saved.get("hydroponics",{}));_shift_room_section(room_start)
 room_start=_room_snapshot();_build_kitchen_stove(saved);_shift_room_section(room_start)
 var stove_rect:Rect2=stove.footprint;stove_rect.position.y+=ROOM_Z_SHIFT;stove.footprint=stove_rect
 _entry_flue_terminal()
 room_start=_room_snapshot();preload("res://world/bunker_retro_corner.gd").build(self);_shift_room_section(room_start)
 exterior_doors.main_entrance.restore(saved.get("door",{"open":false}));update_door_leak();_batch()
 refresh_lights(Vector3.INF)
func _entry()->void:
 _surf.append({"r":Rect2(-2,-4,4,4),"y0":approach_y,"y1":0.0,"axis":"z","dir":1,"steps":40,"ramp":true,"approach":true})
 var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for p:Vector3 in [Vector3(-2,approach_y,-4),Vector3(2,approach_y,-4),Vector3(-2,0,0),Vector3(2,approach_y,-4),Vector3(2,0,0),Vector3(-2,0,0)]:st.add_vertex(p)
 ray_triangles.append(PackedVector3Array([Vector3(-2,approach_y,-4),Vector3(-2,0,0),Vector3(2,approach_y,-4)]))
 ray_triangles.append(PackedVector3Array([Vector3(2,approach_y,-4),Vector3(-2,0,0),Vector3(2,0,0)]))
 st.generate_normals();var mesh:=MeshInstance3D.new();mesh.mesh=st.commit();mesh.material_override=_mat("floor",Color(.49,.54,.53));add_child(mesh)
 _slab(Rect2(-2,0,4,20),0);_surf.back()["approach"]=true;_slab(Rect2(-4,18,2,11.2),0)
 _slab(Rect2(-2,8,4,12),3.05,true);_slab(Rect2(-4,18,2,11.2),3.05,true)
 _wall("z",-2,8,18,0,3);_wall("z",2,8,20,0,3);_wall("x",20,-2,2,0,3)
 _wall("x",18,-4,-2,0,3);_wall("z",-4,18,20.0,0,3)
 _wall("z",-2,20,29.2,0,3);_wall("x",29.2,-4,-2,0,3)
 _wall("x",8,-2,2,0,3,0,2.4)
 MedicalFixtures.signboard(self,"STAIRWELL",Vector3(0,1.88,19.86),PI,Vector2(1.9,.30))
 # Shallow formwork reveals and a protected base line break up the otherwise
 # featureless cast tunnel without putting any new collision in the walkway.
 for side in [-1,1]:
  var face:float=side*1.87
  _box(Vector3(face,.09,13.0),Vector3(.025,.18,9.7),"stair_steel",Color(.29,.34,.33),false)
  for seam_z in [10.5,13.5,16.5]:
   _box(Vector3(face,1.53,seam_z),Vector3(.018,2.65,.018),"form_joint",Color(.42,.43,.41),false)
   for tie_y in [.72,2.22]:_box(Vector3(face-side*.012,tie_y,seam_z+1.05),Vector3(.028,.035,.035),"stair_steel",Color(.29,.34,.33),false)
 voids.append(AABB(Vector3(-2,0,8),Vector3(4,2.8,12)))
 voids.append(AABB(Vector3(-4,0,18),Vector3(2,2.8,11.2)))
 _light(Vector3(0,2.81,13),9)
 _light(Vector3(0,2.81,17.5),7)
 _light(Vector3(-3,2.81,25.8),7)
 _box(Vector3(0,2.65,7.75),Vector3(.38,.14,.20),"lamp",Color(.75,.65,.40),false)
 portal_light=OmniLight3D.new();add_child(portal_light);portal_light.position=Vector3(0,2.45,7.5);portal_light.omni_range=7;portal_light.light_energy=3.0;portal_light.light_color=Color(.88,.82,.66);portal_light.shadow_enabled=false;portal_light.light_volumetric_fog_energy=0;portal_light.distance_fade_enabled=false
func _levels()->void:
 for level:Dictionary in layout.levels:
  var y:=float(level.floor);_slab(Rect2(-4,20,14,12),y);_slab(Rect2(-4,20,14,12),y+3.05,true)
  _wall("x",20,-4,10,y,3);_wall("x",32,-4,10,y,3);_wall("z",10,20,32,y,3)
  # Join the stair portal directly to the two-metre central corridor. The old
  # 1 m strips beside the first room bays read as blind side passages.
  _wall("x",25,-4,-2,y,3);_wall("x",27,-4,-2,y,3)
  # Stop the hall after the last two room doors, leaving enough space to turn.
  _wall("z",8.6,25,27,y,3)
  voids.append(AABB(Vector3(-4,y,20),Vector3(14,2.8,12)))
  for side in 2:
   for col in 2:
    var x:float=-2+col*6;var z:float=20 if side==0 else 27;var front:float=25 if side==0 else 27;var door:float=x+3
    _wall("x",front,x,x+6,y,3,door)
    _wall("z",x,z,z+5,y,3)
    var title:String=str(level.id)+"  /  "+str(level.rooms[side*2+col])
    MedicalFixtures.signboard(self,title,Vector3(door,y+2.65,front+(.19 if side==0 else -.19)),0 if side==0 else PI,Vector2(2.4,.28))
    rooms.append({"id":title,"rect":Rect2(x,z,6,5),"y":y,"door":Vector3(door,y,front),"side":-1 if side==0 else 1})
  _light(Vector3(3,y+2.81,26),10)
  for room:Dictionary in rooms:
   if absf(float(room.y)-y)<.01:
    var center:Vector2=(room.rect as Rect2).get_center();_light(Vector3(center.x,y+2.81,center.y),7)
  _box(Vector3(3,y+.65,31.84),Vector3(6,.045,.025),"stripe",Color(.42,.46,.29),false)
  buried_boxes.append(AABB(Vector3(-10.2,y-.24,19.8),Vector3(20.4,3.3,12.4)))
func _light(at:Vector3,reach:float,normal:=Vector3.DOWN)->void:
 var basis:=Basis(Quaternion(Vector3.DOWN,normal));light_mounts.append(Transform3D(basis,at))
 var light:=OmniLight3D.new();add_child(light);light.position=at+normal*.23;light.omni_range=reach;light.light_color=Color(.91,.87,.76);light.light_energy=3.2;light.shadow_enabled=false;light.light_volumetric_fog_energy=0;light.distance_fade_enabled=false;lights.append(light)
func _stairs()->void:
 # Overlap the connecting corridor volumes, including the open stair doorways.
 voids.append(AABB(Vector3(-9.88,-12,20.12),Vector3(6.0,14.8,11.76)))
 _slab(Rect2(-10,20,6,12),3.05,true)
 _wall("z",-10,20,32,-12,15);_wall("x",20,-10,-4,-12,15);_wall("x",32,-10,-4,-12,15)
 for level in 4:
  var y:float=-4*level;_slab(Rect2(-10,26.2,6,5.8),y)
  # The floor doorway opens on the full-width landing, behind the stair mouth.
  # No bridge or railing intrudes into its two-metre clear approach.
  _landing_guard(y,26.2)
  # Keep the landing fixture above the walking route, clear of the doorway.
  _light(Vector3(-6.5,y+2.81,28.0),8)
  _wall("z",-4,20,32,y,3 if level==0 else 4,28.2,2)
  MedicalFixtures.signboard(self,"ENTRY" if level==0 else "B%d"%level,Vector3(-4.18,y+2.65,28.2),-PI*.5,Vector2(1,.28))
  MedicalFixtures.signboard(self,"STAIRS  >",Vector3(-9.86,y+1.8,28.2),PI*.5,Vector2(1.65,.28))
 # The final flight reaches B3 at y=-12. Cap the lower landing so the stairwell
 # closes against the B3 corridor floor instead of exposing the terrain below.
 # The bottom landing ends at z=22. Extending this floor beneath the stair
 # flight makes it win floor snapping over the tread tops and traps the player.
 _slab(Rect2(-10,20,6,2),-12)
 for level in 3:
  var upper:float=-4*level;_slab(Rect2(-10,20,6,2),upper-2)
  _landing_guard(upper-2,22)
  for flight in 2:
   var x:float=-8.7 if flight==0 else -5.7;var top:float=upper-flight*2
   # Keep a continuous camera-only ramp, but register the actual flat tread tops
   # as the player's support surfaces. The old computed stair ramp could disagree
   # with the visible boxes at their seams and let the player appear to pass through.
   _surf.append({"r":Rect2(x-.8,22,1.6,4.2),"y0":top,"y1":top-2,"axis":"z","dir":-1 if flight==0 else 1,"steps":12,"camera_only":true})
   for step in 12:
    var z:float=26.2-(step+.5)*.35 if flight==0 else 22+(step+.5)*.35
    var tread:float=top-(step+1)/6.0
    _box(Vector3(x,tread-.06,z),Vector3(1.6,.12,.35),"stair",Color(.55,.58,.55),false)
    var high_edge:float=z+(.155 if flight==0 else -.155)
    _box(Vector3(x,tread+.08,high_edge),Vector3(1.6,.16,.04),"stair",Color(.55,.58,.55),false)
    var low_edge:float=z+(-.15 if flight==0 else .15)
    _box(Vector3(x,tread+.008,low_edge),Vector3(1.54,.016,.04),"stair_steel",Color(.29,.34,.33),false)
    _surf.append({"r":Rect2(x-.8,z-.175,1.6,.35),"y0":tread,"y1":tread,"axis":"","dir":1,"steps":1,"stair_tread":true})
    solids.append(AABB(Vector3(x-.8,tread-.12,z-.175),Vector3(1.6,.12,.35)))
   # A continuous cast-concrete soffit supports the open treads visually.
   # It is decorative; the registered tread tops remain the walking surfaces.
   var soffit:=_box(Vector3(x,top-1.14,24.1),Vector3(1.62,.14,4.58),"stair_soffit",Color(.59,.61,.58),false)
   soffit.rotation.x=(-1.0 if flight==0 else 1.0)*atan2(2.0,4.2)
   for edge in [-1,1]:
    var h0:float=top-2 if flight==0 else top;var h1:float=top if flight==0 else top-2
    for i in 8:
     var u:float=float(i)/7;var z:float=lerpf(22.25,25.95,u);var foot:float=lerpf(h0,h1,u)
     _box(Vector3(x+edge*.84,foot+.48,z),Vector3(.04,.96,.04),"rail",Color(.34,.41,.37),false)
    _rail(Vector3(x+edge*.84,h0+.95,22.25),Vector3(x+edge*.84,h1+.95,25.95))
    _block.append({"r":Rect2(x+edge*.84-.025,22.25,.05,3.7),"y0":top-2,"y1":top+1})
  _light(Vector3(-7,upper+.2,20.15),8.5,Vector3.BACK)
 for level in [0,3]:
  var x:float=-5.7 if level==0 else -8.7;var y:float=-4*level
  _rail(Vector3(x-.8,y+1,26.2),Vector3(x+.8,y+1,26.2))
  for edge in [-1,1]:_box(Vector3(x+edge*.8,y+.5,26.2),Vector3(.045,1,.045),"rail",Color(.34,.41,.37),false)
  _block.append({"r":Rect2(x-.8,26.16,1.6,.08),"y0":y,"y1":y+1})
func _landing_guard(y:float,z:float)->void:
 # Close the gaps between flight mouths; a landing must not spill into the stair void.
 # The east edge is the occupied route into the floor corridor; a rail here
 # squeezes the portal to less than the player's collision diameter.
 for span:Vector2 in [Vector2(-10,-9.5),Vector2(-7.9,-6.5),Vector2(-4.9,-4.0)]:
  _rail(Vector3(span.x,y+1,z),Vector3(span.y,y+1,z))
  for x in [span.x,span.y]:_box(Vector3(x,y+.5,z),Vector3(.045,1,.045),"rail",Color(.34,.41,.37),false)
  _block.append({"r":Rect2(span.x,z-.04,span.y-span.x,.08),"y0":y,"y1":y+1})

func _build_kitchen_stove(saved:Dictionary)->void:
  # This is the same Box Stove / FireSource used elsewhere, so fuel, fire starting,
  # cooking, audio, heat and saved cooking batches all use the existing systems.
  stove=Stove.new()
  stove.build(self,"box_stove",Vector3(-1.34,-8,28.18),Vector3(2.14,2.23,12.0),PI*.5)
  _block.append({"r":stove.footprint,"y0":-8.0,"y1":-7.36})
  var half:=Vector3(stove.footprint.size.x*.5,.31,stove.footprint.size.y*.5)
  solids.append(AABB(Vector3(stove.footprint.get_center().x,-7.69,stove.footprint.get_center().y)-half,half*2.0))
  if saved.has("stove") and saved.stove is Dictionary and not saved.stove.is_empty():
    stove.fire.restore(saved.stove)
  # The steel flue stays separate from breathing-air filters. It passes through a
  # utility chase outside the stairwell, and exits flush through the portal
  # sidewall; a small louver avoids an exterior stack that would reveal the hill.
  var iron:=Color(.20,.24,.23)
  var steel:=Color(.38,.42,.40)
  var fittings:=preload("res://world/bunker_furnishings.gd")
  # The stove model already includes its 2.4 m flue; this short offset elbow joins
  # its crown to the building's duct without drawing a second pipe over it.
  fittings._pipe_run(self,Vector3(-1.44,-5.60,28.18),Vector3(-1.34,-5.12,28.18),.13,iron)
  fittings._pipe_run(self,Vector3(-1.34,-5.12,28.18),Vector3(-1.34,-5.12,31.55),.19,steel)
  # The long run is concealed inside the concrete service chase. Do not model
  # pipe through the stairwell or entry: it crossed the visible circulation path.
  # The vertical riser is buried beyond the stairwell wall. Its horizontal
  # runs remain within the floor and roof slabs, clear of every walking route.
  # Potable-water piping travels inside the B3 ceiling slab, then rises through
  # the rear-wall utility chase and follows the B2 ceiling/west-wall cavities to
  # the galley. This route must not hang in the corridor or cross either room.
  var water:=Color(.38,.47,.49)
  var b3_ceiling:float=-9.07
  var b2_ceiling:float=-4.95
  fittings._pipe_run(self,Vector3(4.45,b3_ceiling,20.40),Vector3(4.45,b3_ceiling,24.25),.07,water)
  fittings._pipe_run(self,Vector3(4.45,b3_ceiling,24.25),Vector3(7.0,b3_ceiling,24.25),.07,water)
  fittings._pipe_run(self,Vector3(7.0,b3_ceiling,24.25),Vector3(7.0,b3_ceiling,26.05),.07,water)
  fittings._pipe_run(self,Vector3(7.0,b3_ceiling,26.05),Vector3(1.0,b3_ceiling,26.05),.07,water)
  fittings._pipe_run(self,Vector3(1.0,b3_ceiling,26.05),Vector3(1.0,b3_ceiling,27.85),.07,water)
  fittings._pipe_run(self,Vector3(1.0,b3_ceiling,27.85),Vector3(-1.80,b3_ceiling,27.85),.07,water)
  fittings._pipe_run(self,Vector3(-1.80,b3_ceiling,27.85),Vector3(-1.80,b3_ceiling,31.97),.07,water)
  # The chase sits within the rear concrete wall, carrying the branch through B2.
  fittings._pipe_run(self,Vector3(-1.80,b3_ceiling,31.97),Vector3(-1.80,b2_ceiling,31.97),.07,water)
  # B2 ceiling and west-wall cavities meet above the galley. The final stub stops
  # inside the cabinet at the faucet service point; no corridor pipe remains exposed.
  fittings._pipe_run(self,Vector3(-1.80,b2_ceiling,31.97),Vector3(-1.95,b2_ceiling,31.97),.07,water)
  fittings._pipe_run(self,Vector3(-1.95,b2_ceiling,31.97),Vector3(-1.95,b2_ceiling,30.0),.07,water)
  fittings._pipe_run(self,Vector3(-1.95,b2_ceiling,30.0),Vector3(-1.95,-6.88,30.0),.07,water)
  fittings._pipe_run(self,Vector3(-1.95,-6.88,30.0),Vector3(-1.72,-6.88,30.0),.045,water)

func _entry_flue_terminal()->void:
 var fittings:=preload("res://world/bunker_furnishings.gd")
 fittings._pipe_run(self,Vector3(2.03,3.01,12.0),Vector3(2.03,2.23,12.0),.19,Color(.38,.42,.40))
 _box(Vector3(2.115,2.23,12.0),Vector3(.025,.28,.76),"equipment_dark",Color(.20,.25,.23),false)
 for i in 5:_box(Vector3(2.132,2.14+i*.045,12.0),Vector3(.012,.018,.68),"equipment_detail",Color(.48,.52,.48),false)

func _rail(a:Vector3,b:Vector3)->void:
 var mesh:MeshInstance3D=_box((a+b)*.5,Vector3(.045,.045,a.distance_to(b)),"rail",Color(.34,.41,.37),false)
 mesh.basis=Basis.looking_at((b-a).normalized(),Vector3.UP)
func _navigation()->void:
 var prior:=_node(Vector3(0,approach_y,-4))
 for p:Vector3 in [Vector3(0,0,0),Vector3(0,0,9),Vector3(0,0,19),Vector3(-3,0,19),Vector3(-3,0,28.2),Vector3(-4.1,0,28.2),Vector3(-7.2,0,27.2)]:
  var next:=_node(p);_link(prior,next);prior=next
 for level in 3:
  var upper:float=-4*level
  for p:Vector3 in [Vector3(-8.7,upper,26.2),Vector3(-8.7,upper-2,22),Vector3(-8.7,upper-2,21),Vector3(-5.7,upper-2,21),Vector3(-5.7,upper-2,22),Vector3(-5.7,upper-4,26.2),Vector3(-7.2,upper-4,27.2)]:
   var next:=_node(p);_link(prior,next);prior=next
  var turn:=_node(Vector3(-4.1,upper-4,28.2));_link(prior,turn)
  var gate:=_node(Vector3(-3,upper-4,28.2));_link(turn,gate)
  var prior_hall:=gate
  var hall_z:float=26+ROOM_Z_SHIFT
  for x in [1,7]:
   var hall:=_node(Vector3(x,upper-4,hall_z));_link(prior_hall,hall);prior_hall=hall
   for side in [-1,1]:
    var door:=_node(Vector3(x,upper-4,hall_z+side));_link(hall,door)
    var room:=_node(Vector3(x,upper-4,hall_z+side*3.5));_link(door,room)
func _node(p:Vector3)->int:
 var id:=graph_nodes.size();graph_nodes.append(p);graph.add_point(id,p);return id
func _link(a:int,b:int)->void:graph.connect_points(a,b);nav_edges.append(Vector2i(a,b))
func _collar()->void:
 preload("res://world/bunker_exterior.gd").build(self)
func _surface_h(s:Dictionary,p:Vector2,ramp:=false)->float:
 var bounds:Rect2=s.r
 if s.get("camera_only",false):
  if not ramp or not bounds.has_point(p):return NAN
  var t:float=(p.y-bounds.position.y)/bounds.size.y
  if int(s.dir)<0:t=1.0-t
  return lerpf(float(s.y0),float(s.y1),clampf(t,0.0,1.0))
 if s.get("stair_tread",false) and ramp:return NAN
 if not bounds.has_point(p) and bounds.grow(.002).has_point(p):p=Vector2(clampf(p.x,bounds.position.x+.00001,bounds.end.x-.00001),clampf(p.y,bounds.position.y+.00001,bounds.end.y-.00001))
 if s.get("approach",false) and bounds.has_point(p) and p.y<8:return approach_floor(p)
 if s.get("ramp",false):
  var r:Rect2=s.r
  return lerpf(float(s.y0),float(s.y1),clampf((p.y-r.position.y)/r.size.y,0,1)) if r.has_point(p) else NAN
 return super._surface_h(s,p,ramp)
func approach_floor(p:Vector2)->float:
 var base:float=lerpf(approach_y,0,clampf((p.y+4)/4,0,1)) if p.y<0 else 0
 var bank:float=pow(smoothstep(.72+.10*sin(p.y*1.7),1.98,absf(p.x)),1.5)
 return base+.24*bank*smoothstep(-4,-2,p.y)*(1-smoothstep(6.7,8,p.y))
func _floor_local(p:Vector2,foot_y:float,ramp:=false)->float:
 var h:=super._floor_local(p,foot_y,ramp)
 if not is_nan(h):return h
 if p.y< -3.5 or p.y>13.2 or absf(p.x)>5.8:return NAN
 var rim:float=1.91+.07*sin(p.y*2.1)+.035*sin(p.y*5.4) if p.y>=0 else 2.03
 if absf(p.x)<rim and p.y<8:return NAN
 var cap:float=natural_height(to_global(Vector3(p.x,0,p.y)))-global_position.y+.045
 return cap if absf(cap-foot_y)<=REACH else NAN
func floor_at_world(foot:Vector3,_terrain_height:float=NAN)->float:
 if foot.distance_squared_to(global_position)>3600:return NAN
 return super.floor_at_world(foot,_terrain_height)
func contains_xz(x:float,z:float)->bool:
 var p:=to_local(Vector3(x,global_position.y,z));return Rect2(-10.2,0,20.4,34.4).has_point(Vector2(p.x,p.z))
func contains_room(eye:Vector3)->bool:return in_void(eye)
func is_sheltered_at(eye:Vector3)->bool:return in_void(eye)
func ceiling_at_world(eye:Vector3)->float:
 if not in_void(eye):return INF
 var p:=to_local(eye);var best:=INF
 for box:AABB in solids:
  if p.x>=box.position.x and p.x<=box.end.x and p.z>=box.position.z and p.z<=box.end.z and box.position.y>p.y+.02:best=minf(best,box.position.y)
 for group:Dictionary in fixture_shot_groups:
  var bounds:AABB=group.bounds
  if p.x<bounds.position.x or p.x>bounds.end.x or p.z<bounds.position.z or p.z>bounds.end.z:continue
  for box:AABB in group.boxes:
   if p.x>=box.position.x and p.x<=box.end.x and p.z>=box.position.z and p.z<=box.end.z and box.position.y>p.y+.02:best=minf(best,box.position.y)
 return global_position.y+best
func resolve_at(candidate:Vector3,previous:Vector3,radius:float)->Vector2:
 var p:=to_local(candidate);var old:=to_local(previous)
 if absf(p.x)>13 or p.z< -5 or p.z>34:return Vector2(candidate.x,candidate.z)
 var q:=Vector2(p.x,p.z)
 for b:Dictionary in _block:
  if old.y+1.75<float(b.y0) or old.y>=float(b.y1)-.1:continue
  var rect:Rect2=b.r;var near:=Vector2(clampf(q.x,rect.position.x,rect.end.x),clampf(q.y,rect.position.y,rect.end.y));var delta:=q-near
  if delta.length()<radius:q=near+delta.normalized()*radius if delta.length()>.0001 else Vector2(old.x,old.z)
 var result:=Vector3(q.x,p.y,q.y)
 var player_move:=false
 if world_ref!=null and world_ref.get("player")!=null:
  var foot:Vector3=to_local(world_ref.player.global_position-Vector3.UP*world_ref.player.eye_h)
  player_move=Vector2(foot.x-p.x,foot.z-p.z).length()<.02
 for door:MedicalDoor in exterior_doors.values():result=door.resolve(result,old,radius,player_move)
 result=to_global(result);return Vector2(result.x,result.z)
func _box_ray(o:Vector3,d:Vector3,box:AABB,max_t:float)->float:
 var low:=0.0;var high:=max_t
 for k in 3:
  if absf(d[k])<.000001:
   if o[k]<box.position[k] or o[k]>box.end[k]:return INF
  else:
   var a:float=(box.position[k]-o[k])/d[k];var c:float=(box.end[k]-o[k])/d[k];low=maxf(low,minf(a,c));high=minf(high,maxf(a,c))
 return low if low<=high and high>=0 else INF
func ray_t(eye:Vector3,dir:Vector3,max_t:float,ignore_door:String="")->float:
 var o:=to_local(eye);var d:=global_basis.inverse()*dir;var best:=INF
 if Geometry3D.get_closest_point_to_segment(global_position+global_basis*Vector3(0,-5,18),eye,eye+dir*max_t).distance_to(global_position+global_basis*Vector3(0,-5,18))>35:return INF
 for prop:FurnitureProp in furniture:best=minf(best,prop.ray_t(eye,dir,max_t))
 for prop:FurnitureProp in decorations:best=minf(best,prop.ray_t(eye,dir,max_t))
 for prop:FurnitureProp in utility_fixtures:best=minf(best,prop.ray_t(eye,dir,max_t))
 for box:AABB in solids:best=minf(best,_box_ray(o,d,box,max_t))
 for group:Dictionary in fixture_shot_groups:
  if is_inf(_box_ray(o,d,group.bounds,max_t)):continue
  for box:AABB in group.boxes:best=minf(best,_box_ray(o,d,box,max_t))
 for door:MedicalDoor in exterior_doors.values():
  if door.id!=ignore_door:best=minf(best,door.ray_t(o,d,max_t))
 for group:Dictionary in exterior_ray_groups:
  var bounds:AABB=group.box
  if not bounds.has_point(o) and bounds.intersects_segment(o,o+d*max_t)==null:continue
  for tri:PackedVector3Array in group.triangles:
   var hit:Variant=Geometry3D.ray_intersects_triangle(o,d,tri[0],tri[1],tri[2])
   if hit is Vector3:
    var along:float=(hit-o).dot(d)
    if along>=0 and along<=max_t:best=minf(best,along)
 for tri:PackedVector3Array in ray_triangles:
  var point:Variant=Geometry3D.ray_intersects_triangle(o,d,tri[0],tri[1],tri[2])
  if point is Vector3:
   var t:float=(point-o).dot(d)
   if t>=0 and t<=max_t:best=minf(best,t)
 return best
func route_climb(wpos:Vector3,goal:Vector3)->Vector3:
 if Vector2(wpos.x-global_position.x,wpos.z-global_position.z).length()>70:return Vector3.INF
 if not (in_void(wpos+Vector3.UP) or in_void(goal+Vector3.UP)):return Vector3.INF
 if not in_void(wpos+Vector3.UP) and is_nan(floor_at_world(wpos)):return to_global(Vector3(0,approach_y,-4))
 var p:=to_local(wpos);var target:=to_local(goal);var end:=graph.get_closest_point(target)
 if not in_void(goal+Vector3.UP):end=0
 var best:=INF;var edge:=Vector2i(-1,-1)
 for link:Vector2i in nav_edges:
  var a:=graph_nodes[link.x];var b:=graph_nodes[link.y]
  var near:=Geometry3D.get_closest_point_to_segment(Vector3(p.x,p.y*2,p.z),Vector3(a.x,a.y*2,a.z),Vector3(b.x,b.y*2,b.z))
  var cost:=near.distance_squared_to(Vector3(p.x,p.y*2,p.z))
  if cost<best:best=cost;edge=link
 var choice:=Vector3.INF;var length:=INF
 for start:int in [edge.x,edge.y]:
  var path:=graph.get_point_path(start,end);var cost:=p.distance_to(path[0])
  for i in path.size()-1:cost+=path[i].distance_to(path[i+1])
  if cost<length:length=cost;choice=path[1] if p.distance_to(path[0])<.35 and path.size()>1 else path[0]
 if choice.distance_to(graph_nodes[end])<.01 and p.distance_to(choice)<.35:return to_global(target)
 return to_global(choice)
func update_door_leak()->void:door_open=not exterior_doors.is_empty() and (exterior_doors.main_entrance.is_open or exterior_doors.main_entrance.fraction<.99)
func noise_leak()->float:return .68 if door_open else .08
func bash_nearby_door(foot:Vector3,damage:float)->bool:
 var p:=to_local(foot)
 if p.distance_to(Vector3(0,0,8))>1.5:return false
 var door:MedicalDoor=exterior_doors.main_entrance
 if door.broken or door.is_open:return false
 door.bash(damage);return true
func actions()->Array:
  var out:Array=[]
  if world_ref==null:return out
  if world_ref.get("opening")!=null:
   var door:MedicalDoor=exterior_doors.main_entrance
   if not door.broken:
    for leaf_index in door.leaves.size():
     var action:Dictionary=world_ref.opening._action(door.interaction_pos(leaf_index,.45),"Close bunker entrance" if door.is_open else "Open bunker entrance",door.request_toggle,0,-.05)
     action.bunker_door_id="main_entrance";action.tol=.38;out.append(action)
  if hydroponics!=null and world_ref.get("inv")!=null:out.append_array(hydroponics.actions(world_ref.inv,Callable(world_ref,"_say")))
  return out
func state_dict()->Dictionary:return {"version":3,"door":exterior_doors.main_entrance.state_dict(),"stove":stove.fire.to_dict() if stove!=null else {},"hydroponics":hydroponics.state_dict() if hydroponics!=null else {}}
func advance_farming(game_s:float,air_c:float)->void:
 if hydroponics!=null:hydroponics.advance(game_s,air_c)
func saved_location(eye:Vector3,eye_h:float)->Dictionary:
 var p:=to_local(eye-Vector3.UP*eye_h)
 return {"version":2,"feet":[p.x,p.y,p.z]} if in_void(eye) else {}
func restore_location(player:Node3D,saved:Dictionary)->void:
 if not saved.has("feet"):return
 var a:Array=saved.feet
 if a.size()!=3:return
 var p:=Vector3(float(a[0]),float(a[1]),float(a[2]))
 # Existing saves recorded the room block before it moved with the corridor.
 if int(saved.get("version",1))<2 and p.y< -2 and p.x>=-4 and p.z>=20 and p.z<=32:p.z+=ROOM_Z_SHIFT
 if is_nan(_floor_local(Vector2(p.x,p.z),p.y)):p=Vector3(0,0,9)
 p=safe_saved_feet(p)
 player.position=to_global(p)+Vector3.UP*player.eye_h;player._ready_ground=true;player.reset_jump()
func _saved_feet_clear(p:Vector3)->bool:
 for part:Dictionary in _block:
  if p.y+1.75<float(part.y0) or p.y>=float(part.y1)-.1:continue
  if (part.r as Rect2).grow(.36).has_point(Vector2(p.x,p.z)):return false
 for door:MedicalDoor in exterior_doors.values():
  if door.touches(p,.36):return false
 return true
func safe_saved_feet(p:Vector3)->Vector3:
 # Older saves may stand where a newly furnished room now has a bench.
 if _saved_feet_clear(p):return p
 var room_bounds:=Rect2(-9.5,.5,19,33.9)
 for room:Dictionary in rooms:
  if absf(float(room.y)-p.y)<.95 and (room.rect as Rect2).has_point(Vector2(p.x,p.z)):room_bounds=(room.rect as Rect2).grow(-.45);break
 for ring in range(1,9):
  for direction in 24:
   var angle:float=direction*TAU/24;var q:=p+Vector3(cos(angle),0,sin(angle))*(ring*.4)
   if not room_bounds.has_point(Vector2(q.x,q.z)):continue
   var support:float=_floor_local(Vector2(q.x,q.z),p.y)
   if is_nan(support):continue
   q.y=support
   if _saved_feet_clear(q):return q
 return Vector3(0,0,9)
func _process(delta:float)->void:
 _light_tick-=delta
 if _light_tick>0:return
 _light_tick=.20
 if world_ref!=null and world_ref.get("player")!=null:refresh_lights(world_ref.player.position-Vector3.UP*world_ref.player.eye_h)
func refresh_lights(foot:Vector3)->void:
 if portal_light!=null:portal_light.visible=foot.distance_squared_to(portal_light.global_position)<625
 var inside:=in_void(foot+Vector3.UP);var p:=to_local(foot) if inside else Vector3.INF
 # Opaque structural slabs separate the three floors. Cull decorative finishes
 # on hidden floors, but retain neighbouring levels while using the stairwell.
 var stairwell:=inside and p.x< -3.6 and p.z>=19.5
 var floor_y:=clampf(roundf(p.y/4.0)*4.0,-12.0,-4.0) if inside else INF
 for child:Node in get_children():
  if not child.name.begins_with("WallKit_"):continue
  var kit:=child as Node3D
  kit.visible=inside and (absf(kit.position.y-floor_y)<.5 or (stairwell and absf(kit.position.y-p.y)<5.2))
 for light:OmniLight3D in lights:
  var target:=p+Vector3.UP*1.5
  var same_level:=inside and absf(light.position.y-target.y)<2.7
  var horizontal_distance:=Vector2(light.position.x-target.x,light.position.z-target.z).length()
  # Different entry/exit radii prevent the active set chattering at room boundaries.
  var reach:=light.omni_range+(3.0 if light.visible else 1.5)
  light.visible=same_level and horizontal_distance<reach
func _batch()->void:
 var groups:Dictionary={}
 var pipe_groups:Dictionary={}
 for child:Node in get_children():
  if not child is MeshInstance3D:continue
  var instance:=child as MeshInstance3D
  if instance.mesh is BoxMesh:
   var mat:Material=instance.material_override
   if not groups.has(mat):groups[mat]=[]
   var pose:Transform3D=instance.transform;pose.basis=pose.basis*Basis.from_scale((instance.mesh as BoxMesh).size);groups[mat].append(pose);remove_child(child);child.queue_free()
  elif instance.mesh is CylinderMesh:
   var cylinder:=instance.mesh as CylinderMesh
   var pipe_mat:Material=instance.material_override if instance.material_override!=null else cylinder.material
   if not pipe_groups.has(pipe_mat):pipe_groups[pipe_mat]=[]
   var pipe_pose:Transform3D=instance.transform
   pipe_pose.basis=pipe_pose.basis*Basis.from_scale(Vector3(cylinder.top_radius*2,cylinder.height,cylinder.top_radius*2))
   pipe_groups[pipe_mat].append(pipe_pose);remove_child(child);child.queue_free()
 for mat:Material in groups:
  var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;var mesh:=BoxMesh.new();mesh.material=mat;mm.mesh=mesh;mm.instance_count=groups[mat].size()
  for i in mm.instance_count:mm.set_instance_transform(i,groups[mat][i])
  var model:=MultiMeshInstance3D.new();model.multimesh=mm;model.visibility_range_end=180;add_child(model)
 for pipe_material:Material in pipe_groups:
  var pipe_mm:=MultiMesh.new();pipe_mm.transform_format=MultiMesh.TRANSFORM_3D;var pipe_mesh:=CylinderMesh.new();pipe_mesh.top_radius=.5;pipe_mesh.bottom_radius=.5;pipe_mesh.height=1;pipe_mesh.radial_segments=8;pipe_mesh.material=pipe_material;pipe_mm.mesh=pipe_mesh;pipe_mm.instance_count=pipe_groups[pipe_material].size()
  for pipe_index in pipe_mm.instance_count:pipe_mm.set_instance_transform(pipe_index,pipe_groups[pipe_material][pipe_index])
  var pipe_model:=MultiMeshInstance3D.new();pipe_model.multimesh=pipe_mm;pipe_model.visibility_range_end=180;add_child(pipe_model)
