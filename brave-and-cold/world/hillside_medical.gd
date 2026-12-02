class_name HillsideMedical
extends OutpostTower
## First-pass referral centre. One geometry source supplies visuals, floors,
## height-banded collision, bullet occlusion and stair routing.
const CENTER := Vector2(-188.67,-200.67)
const YAW := -.257
const BOUNDS_RADIUS := 28.0
var floor_y := 0.0
var openings: Array = []
var world_ref: Node3D
var terrain_ref: Terrain3D
var solids: Array[AABB] = []
var graph := AStar3D.new()
var graph_nodes: Array[Vector3] = []
var nav_edges:Array[Vector2i]=[]
var loot_sites: Array = []
var access: Array[Vector3] = []
var _materials := {}
var _built := false
var drive:MedicalDrive
var layout:Dictionary={}
var room_defs:Array[Dictionary]=[]
var stair_flights:Array[Dictionary]=[]
var landings:Array[Dictionary]=[]
var oriented_solids:Array[Dictionary]=[]
var roof_triangles:Array[PackedVector3Array]=[]
var furniture:Array[FurnitureProp]=[]
var foundation_min_clearance:=INF
var exit_nodes:Array[int]=[]
var door_fixtures:Array[Dictionary]=[]
var sign_fixtures:Array[Dictionary]=[]
var exterior_doors:Dictionary={}
const LAYOUT_VERSION:=5

func configure(terrain: Terrain3D, road: RoadNet) -> void:
	terrain_ref = terrain
	position = Vector3(CENTER.x,terrain.data.get_height(Vector3(CENTER.x,0,CENTER.y))-2.0,CENTER.y)
	rotation.y = YAW; floor_y = position.y + 3.2
	drive=MedicalDrive.new();get_parent().add_child(drive);drive.plan(terrain,road,self)
	access=drive.points
	_grade()
	drive.grade()
	_seal_foundation()

func is_cleared(x:float,z:float)->bool:
	var p:=to_local(Vector3(x,global_position.y,z))
	return Rect2(-30,-27,60,54).has_point(Vector2(p.x,p.z)) or (drive!=null and drive.cleared(x,z))

func _grade()->void:
	for x in range(-226,-151):
		for z in range(-239,-162):
			var q:=Vector2(x,z)
			if drive.road_distance(q)<13:continue
			var point:=Vector3(x,0,z);var p:=to_local(point)
			var distance:=maxf(absf(p.x)-16,absf(p.z)-15)
			if distance>12:continue
			var target:=global_position.y+lerpf(3.08,-.12,smoothstep(-10,0,p.z))
			if absf(p.x)>10:target=global_position.y+lerpf(3.08,-.12,smoothstep(-10,-6,p.z))
			var weight:float=(1-smoothstep(0,12,maxf(0,distance)))*smoothstep(13,17,drive.road_distance(q))
			terrain_ref.data.set_height(point,lerpf(terrain_ref.data.get_height(point),target,weight))
	terrain_ref.data.update_maps(Terrain3DRegion.TYPE_HEIGHT,true,false)

func _mat(key: String,color: Color) -> StandardMaterial3D:
	if not _materials.has(key):
		var material := StandardMaterial3D.new(); material.albedo_color=color; material.roughness=.9
		var texture_path:=""
		if key=="slab":texture_path="res://assets/clinic/clinic_linoleum.png";material.albedo_color=Color(.86,.88,.82)
		elif key in ["plaster","gable","foundation","interior","ceiling"]:
			texture_path="res://assets/clinic/clinic_plaster.png"
			material.albedo_color=Color(.94,.92,.84) if key in ["plaster","gable"] else (Color(.62,.64,.60) if key=="foundation" else Color(.85,.88,.81))
		elif key=="paving":texture_path="res://assets/clinic/clinic_plaster.png";material.albedo_color=Color(.80,.83,.88)
		elif key=="timber":texture_path="res://assets/furniture/utility_table/table_wood.png";material.albedo_color=Color(.82,.78,.69)
		elif key=="blanket":texture_path="res://assets/clinic/clinic_cloth.png"
		if texture_path!="":
			material.albedo_texture=load(texture_path);material.uv1_triplanar=true;material.uv1_world_triplanar=true;material.uv1_scale=Vector3.ONE*.45
		if key=="glass":material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; material.albedo_color=Color(.18,.24,.22,.24);material.roughness=.25
		if key in ["door_leaf","door_enamel","door_gasket","door_metal","door_glass","sign_frame","sign_face","sign_green"]:
			var colors:Dictionary={"door_leaf":Color(.44,.51,.45),"door_enamel":Color(.29,.36,.32),"door_gasket":Color(.10,.12,.11),"door_metal":Color(.51,.54,.52),"door_glass":Color(.40,.54,.51,.20),"sign_frame":Color(.29,.36,.32),"sign_face":Color(.82,.83,.75),"sign_green":Color(.20,.34,.28)}
			material.albedo_color=colors[key];material.roughness=.64
			if key=="door_metal":material.metallic=.65;material.roughness=.40
			if key=="door_glass":material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.roughness=.18
		_materials[key]=material
	return _materials[key]

func _box(at: Vector3,size: Vector3,key: String,color: Color,solid := true) -> MeshInstance3D:
	var mesh := MeshInstance3D.new(); var shape := BoxMesh.new(); shape.size=size; mesh.mesh=shape
	mesh.position=at; mesh.material_override=_mat(key,color); mesh.visibility_range_end=350
	add_child(mesh)
	if solid: solids.append(AABB(at-size*.5,size)); _block.append({"r":Rect2(at.x-size.x*.5,at.z-size.z*.5,size.x,size.z),"y0":at.y-size.y*.5,"y1":at.y+size.y*.5})
	return mesh

func _surface(rect: Rect2,height: float,style:String="") -> void:
	_surf.append({"r":rect,"y0":height,"y1":height,"axis":"","dir":1,"steps":1})
	var depth:=.40 if style=="paving" else .24
	_box(Vector3(rect.get_center().x,height-depth*.5,rect.get_center().y),Vector3(rect.size.x,depth,rect.size.y),style if style!="" else ("slab" if height>0 else "paving"),Color(.42,.44,.42),false)
	if style not in ["paving","stairs"]:_box(Vector3(rect.get_center().x,height-depth-.015,rect.get_center().y),Vector3(rect.size.x,.025,rect.size.y),"ceiling",Color(.75,.78,.73),false)
	solids.append(AABB(Vector3(rect.position.x,height-depth,rect.position.y),Vector3(rect.size.x,depth,rect.size.y)))

func _node(p: Vector3) -> int:
	var id := graph_nodes.size(); graph_nodes.append(p); graph.add_point(id,p); return id
func _link(a: int,b: int) -> void:
	graph.connect_points(a,b);nav_edges.append(Vector2i(a,b))

func build(host:Node3D,saved:Dictionary={}) -> void:
	if _built:return
	_built=true;world_ref=host;world=host;name="HillsideMedicalCentre"
	MedicalArchitecture.build(self)
	_build_graph()
	_furnish(saved)
	_build_access()
	for id:String in exterior_doors:exterior_doors[id].restore(saved.get("exterior_doors",{}).get(id,{}))
	update_door_leak()
	_batch()

func _seal_foundation()->void:
	# Excavate below occupied slabs after driveway grading. A two-metre apron
	# prevents bilinear terrain interpolation from bleeding into corner cells.
	for x in range(-230,-147):
		for z in range(-241,-159):
			var point:=Vector3(x,0,z);var p:=to_local(point)
			var building:=Rect2(-17,-12,34,24).has_point(Vector2(p.x,p.z))
			var escape:=Rect2(14.0,-1.8,7.8,20.8).has_point(Vector2(p.x,p.z))
			var apron:=Rect2(-16,9.0,37.8,10.0).has_point(Vector2(p.x,p.z))
			var porch:=Rect2(-3.7,-14.7,7.4,4.8).has_point(Vector2(p.x,p.z))
			if not (building or escape or porch or apron):continue
			assert(drive.road_distance(Vector2(x,z))>20,"Hospital excavation must remain away from main road")
			var lower:=p.z>=-1.8 or (p.x< -7.0 and p.z> -6.7) or escape
			var target:=global_position.y+(-.7 if lower else 2.45)
			if escape or apron:target=global_position.y-.35
			terrain_ref.data.set_height(point,target if escape or apron else minf(terrain_ref.data.get_height(point),target))
	terrain_ref.data.update_maps(Terrain3DRegion.TYPE_HEIGHT,true,false)

func _line_box(a:Vector3,b:Vector3,width:float,key:String,color:Color)->void:
	var delta:=b-a
	if delta.length()<.001:return
	var mesh:=_box((a+b)*.5,Vector3(width,width,delta.length()),key,color,false)
	mesh.basis=Basis.looking_at(delta.normalized(),Vector3.UP)
	oriented_solids.append({"inverse":mesh.transform.affine_inverse(),"half":Vector3(width,width,delta.length())*.5})

func _roof(x:float,width:float,eave:float,color:Color)->void:
	var pitch:=.245;var rise:=tan(pitch)*10.3
	for side in [-1,1]:
		var roof:=_box(Vector3(x,eave+rise*.5,side*5.15),Vector3(width+.6,.16,sqrt(10.3*10.3+rise*rise)),"roof",color,false)
		roof.rotation.x=side*pitch
		oriented_solids.append({"inverse":roof.transform.affine_inverse(),"half":roof.mesh.size*.5})
		for k in range(ceili(width/.9)+1):
			var sx:=x-width*.5+float(k)*width/ceili(width/.9)
			var seam:=_box(Vector3(sx,eave+rise*.5+.085,side*5.15),Vector3(.025,.025,sqrt(10.3*10.3+rise*rise)),"trim",Color(.32,.38,.32),false)
			seam.rotation.x=side*pitch
		_box(Vector3(x,eave,side*10.35),Vector3(width+.7,.18,.14),"timber",Color(.65,.53,.39),false)
		_snow_roof(x,width,eave,rise,side)
	for edge in [-1,1]:
		var points:=PackedVector3Array([Vector3(x+edge*width*.5,eave,-10.3),Vector3(x+edge*width*.5,eave,10.3),Vector3(x+edge*width*.5,eave+rise,0)])
		roof_triangles.append(points)
		var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for point:Vector3 in points:st.add_vertex(point)
		st.generate_normals();var mesh:=MeshInstance3D.new();mesh.mesh=st.commit();mesh.material_override=_mat("gable",Color(.73,.72,.65));add_child(mesh)
		mesh.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
		for z in [-8.0,-4.0,0.0,4.0,8.0]:
			var height:=rise*(1-absf(z)/10.3)
			_box(Vector3(x+edge*(width*.5+.035),eave+height*.5,z),Vector3(.10,height,.12),"timber",Color(.65,.53,.39),false)

func _snow_roof(x:float,width:float,eave:float,rise:float,side:int)->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns:=ceili(width/.8);var rows:=8;var grid:Array[PackedVector3Array]=[]
	for i in range(columns+1):
		var row:=PackedVector3Array();var sx:=x-width*.5+width*float(i)/columns
		for j in range(rows+1):
			var end:=.83+.10*sin(sx*.51+side*1.7);var t:=float(j)/rows*end
			var thickness:=.22+.12*sin(sx*.8)*sin(t*3.7)+(.1*t if side>0 else 0.0)
			if j==rows:thickness=.065
			row.append(Vector3(sx,eave+rise*(1-t)+.11+thickness,side*10.3*t))
		grid.append(row)
	for i in columns:
		for j in rows:
			var points:Array[Vector3]=[grid[i][j],grid[i+1][j],grid[i][j+1],grid[i+1][j+1]]
			for k in [0,2,1,1,2,3]:st.add_vertex(points[k])
	var edges:Array[Vector2i]=[]
	for i in columns:edges.append(Vector2i(i,rows));edges.append(Vector2i(i,0))
	for j in rows:edges.append(Vector2i(-1,j));edges.append(Vector2i(-2,j))
	for edge:Vector2i in edges:
		var a:Vector3;var b:Vector3
		if edge.x>=0:a=grid[edge.x][edge.y];b=grid[edge.x+1][edge.y]
		else:a=grid[0 if edge.x==-1 else columns][edge.y];b=grid[0 if edge.x==-1 else columns][edge.y+1]
		var low_a:=Vector3(a.x,eave+rise*(1-absf(a.z)/10.3)+.085,a.z)
		var low_b:=Vector3(b.x,eave+rise*(1-absf(b.z)/10.3)+.085,b.z)
		for point:Vector3 in [a,b,low_a,low_a,b,low_b]:st.add_vertex(point)
	st.generate_normals();var mesh:=MeshInstance3D.new();mesh.mesh=st.commit();mesh.material_override=_mat("snow",Color(.88,.92,.94));mesh.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED;mesh.visibility_range_end=450;add_child(mesh)

func _porch_roof()->void:
	for side in [-1,1]:
		var roof:=_box(Vector3(side*1.8,6.45,-12.1),Vector3(3.74,.14,4.6),"roof",Color(.28,.34,.28),false);roof.rotation.z=-side*atan2(1,3.6)
		oriented_solids.append({"inverse":roof.transform.affine_inverse(),"half":roof.mesh.size*.5})
		var snow:=_box(Vector3(side*1.8,6.62,-12.1),Vector3(3.68,.19,4.65),"snow",Color(.88,.92,.94),false);snow.rotation.z=roof.rotation.z
		_box(Vector3(side*3.6,5.93,-12.1),Vector3(.15,.18,4.7),"timber",Color(.65,.53,.39),false)
	for x in [-3.15,3.15]:_box(Vector3(x,2.8,-12.1),Vector3(.22,.8,4.2),"foundation",Color(.48,.49,.46))
	_box(Vector3(0,5.87,-14.42),Vector3(7.3,.18,.18),"timber",Color(.65,.53,.39),false)

func _sign(text: String,at: Vector3,yaw: float) -> void:
	MedicalFixtures.signboard(self,text,at,yaw,Vector2(4.8,.50) if text=="HILLSIDE MEDICAL" else Vector2(3.6,.40),true)

func _bed(at:Vector3,ward:bool)->void:
	_box(at+Vector3(0,.48,0),Vector3(1.18,.16,2.2),"bedframe",Color(.26,.32,.30))
	_box(at+Vector3(0,.64,0),Vector3(1.1,.18,2.08),"mattress",Color(.65,.69,.63),false)
	_box(at+Vector3(0,.88,1.12),Vector3(1.1,.35,.06),"cabinetdoor",Color(.54,.59,.53),false)
	_box(at+Vector3(0,.76,.73),Vector3(.8,.16,.4),"linen",Color(.82,.82,.73),false)
	_box(at+Vector3(0,.755,-.3),Vector3(1.06,.05,1.25),"blanket",Color(.35,.46,.43),false)
	for x in [-.48,.48]:
		for z in [-.93,.93]:_box(at+Vector3(x,.23,z),Vector3(.06,.46,.06),"bedframe",Color(.26,.32,.30),false)
	for z in [-1.12,1.12]:
		_box(at+Vector3(0,.77,z),Vector3(1.15,.055,.045),"rail",Color(.40,.46,.43),false)
		for x in [-.52,.52]:_box(at+Vector3(x,.65,z),Vector3(.04,.3,.04),"rail",Color(.40,.46,.43),false)
	if ward:
		_box(at+Vector3(.65,.4,1.9),Vector3(.5,.8,.45),"cabinet",Color(.42,.49,.45))
		_box(at+Vector3(.65,.83,1.9),Vector3(.54,.06,.5),"worktop",Color(.72,.73,.66),false)
	else:
		_box(at+Vector3(-.84,1,1),Vector3(.035,2,.035),"rail",Color(.40,.46,.43),false)
		_box(at+Vector3(-.84,1.63,1),Vector3(.16,.28,.10),"bottle",Color(.67,.75,.71),false)

func _cupboard(p:Vector3,size:Vector3,face:float=-1)->void:
	_box(p+Vector3(0,size.y*.5,0),size,"cabinet",Color(.42,.49,.45))
	for x in [-size.x*.25,size.x*.25]:
		_box(p+Vector3(x,size.y*.5,face*(size.z*.5+.015)),Vector3(size.x*.48,size.y*.92,.025),"cabinetdoor",Color(.54,.59,.53),false)
		_box(p+Vector3(x-signf(x)*size.x*.12,size.y*.56,face*(size.z*.5+.045)),Vector3(.025,.13,.035),"rail",Color(.40,.46,.43),false)

func _sink(p:Vector3)->void:
	_cupboard(p,Vector3(.95,.86,.46))
	_box(p+Vector3(0,.89,0),Vector3(1,.07,.5),"worktop",Color(.72,.73,.66),false)
	_box(p+Vector3(0,.93,-.03),Vector3(.45,.025,.27),"basin",Color(.23,.31,.29),false)
	_box(p+Vector3(0,1.08,.14),Vector3(.035,.3,.035),"rail",Color(.40,.46,.43),false)
	_box(p+Vector3(0,1.22,.07),Vector3(.035,.035,.17),"rail",Color(.40,.46,.43),false)
	_box(p+Vector3(.34,1.05,.08),Vector3(.10,.22,.10),"bottle",Color(.67,.75,.71),false)

func _room_label(text:String,p:Vector3,yaw:=0.0)->void:
	MedicalFixtures.signboard(self,text,p,yaw,Vector2(2.5 if text.length()>22 else 1.45,.30))

func _furnish(saved:Dictionary)->void:
	var locations:Array[Vector3]=[Vector3(-7.5,3.2,-9.35),Vector3(2.5,3.2,-9.35),Vector3(7.5,3.2,9.35),Vector3(-7.5,6.4,9.35),Vector3(2.5,6.4,9.35),Vector3(-7.6,0,5.15)]
	var items:Array=[{"bandage":3,"antiseptic":1},{"antibiotics":1,"fever_tablets":2},{"rag":4,"clean_water":2},{"bandage":2,"sewing_kit":1},{"fever_tablets":1,"beans":1},{"cooking_pot":1,"carrot":2,"potato":2}]
	for i in locations.size():
		var p:=locations[i];var id:="medical_%d"%i;_cupboard(p,Vector3(1.4,.9,.5),1 if i==5 else -1)
		var chest:=StorageChest.new();chest.visual_enabled=false;chest.label="Medical supplies";add_child(chest);chest.position=p+Vector3(0,1,0)
		if saved.get("stock",{}).has(id):chest.load_dict(saved.stock[id])
		else:
			for item:String in items[i]:chest.put(item,int(items[i][item]),1,0)
		stock[id]=chest;loot_sites.append(chest)
	for room:Dictionary in room_defs:
		var r:=Rect2(room.rect[0],room.rect[1],room.rect[2],room.rect[3]);var y:=float(room.level)*3.2;var x:=r.get_center().x
		if room.kind in ["ward","exam","treatment"]:
			_bed(Vector3(x,y,-6.3 if room.kind=="ward" and room.side<0 else r.get_center().y),room.kind=="ward")
			_sink(Vector3(x-r.size.x*.3,y,9.35 if room.side>0 else -9.35))
		elif room.kind=="staff":
			var table:=FurnitureProp.new();add_child(table);table.configure("utility_table","compact");table.position=Vector3(x,y,-6);furniture.append(table)
			_block.append({"r":Rect2(x-.5,-6.5,1,1),"y0":y,"y1":y+.72})
			_cupboard(Vector3(x,y,-9.35),Vector3(1.4,1.8,.5))
		elif room.kind=="laundry":
			for dx in [-1,1]:
				_box(Vector3(x+dx,.5,9.2),Vector3(1,1,.8),"linen",Color(.82,.82,.73))
				_box(Vector3(x+dx,.5,8.78),Vector3(.55,.55,.03),"equipment",Color(.18,.24,.22),false)
		elif room.kind in ["stores","plant","service"]:
			for dx in [-1,1]:_cupboard(Vector3(x+dx*(2.25 if room.kind=="stores" else 1.0),0,9.3),Vector3(1.0 if room.kind=="stores" else 1.2,1.8,.55))
	# Reception counter leaves a wide approach from the uphill vestibule to the corridor.
	_box(Vector3(2.8,3.75,-5.7),Vector3(2.4,1.1,.7),"desk",Color(.36,.40,.33))
	_box(Vector3(2.8,4.33,-5.7),Vector3(2.55,.07,.85),"worktop",Color(.72,.73,.66),false)
	_room_label("RECEPTION",Vector3(2.8,4,-6.08),PI)
	for x in [-4.6,-2.8]:
		_box(Vector3(x,3.67,-8.7),Vector3(1.4,.15,.55),"seat",Color(.26,.36,.31))
		_box(Vector3(x,4,-8.98),Vector3(1.4,.65,.08),"seat",Color(.26,.36,.31),false)
		for dx in [-.55,.55]:_box(Vector3(x+dx,3.42,-8.7),Vector3(.055,.44,.4),"rail",Color(.40,.46,.43),false)
	for level in [1,2]:
		var y:=float(level)*3.2
		var table:=FurnitureProp.new();add_child(table);table.configure("utility_table","compact");table.position=Vector3(-11.5,y,7.2);furniture.append(table)
		_block.append({"r":Rect2(-12,6.7,1,1),"y0":y,"y1":y+.72})
		_cupboard(Vector3(-13.8,y,-9.3),Vector3(1.4,1.8,.5))
		_room_label("STAFF REST",Vector3(-11.5,y+2.4,4.93),0)
	_room_label("WARD / STAFF",Vector3(0,8.85,1.30),PI)
	_room_label("LAUNDRY / STORES / PLANT",Vector3(0,2.4,4.59),PI)

func _build_access()->void:
	drive.build()

func _build_graph()->void:
	var centers:Array[int]=[];var internal:Array[int]=[];var escape:Array[int]=[]
	for level in 3:
		var y:=level*3.2;var cz:=3.5 if level==0 else 0.0
		var center:=_node(Vector3(0,y,cz));centers.append(center)
		var west:=_node(Vector3(-7.5,y,cz));_link(center,west)
		var aisle:=_node(Vector3(-7.5,y,3.6));_link(west,aisle)
		if level>0:
			var lounge_hall:=_node(Vector3(-7.5,y,7.2));_link(aisle,lounge_hall)
			var lounge:=_node(Vector3(-10.2,y,7.2));_link(lounge_hall,lounge)
		var gate:=_node(Vector3(-8.7,y,3.6));_link(aisle,gate)
		var floor_landing:=_node(Vector3(-11.8,y,3.6));_link(gate,floor_landing);internal.append(floor_landing)
		var east:=_node(Vector3(12,y,cz));_link(center,east)
		var front:=4.8 if level==0 else 1.5
		var door:=_node(Vector3(11.9,y,front));_link(east,door)
		var threshold:=_node(Vector3(11.9,y,front+1.8));_link(door,threshold)
		var side_aisle:=_node(Vector3(13.4,y,front+1.8));_link(threshold,side_aisle)
		var side_exit:=_node(Vector3(13.4,y,7.3));_link(side_aisle,side_exit)
		var outside:=_node(Vector3(17.2,y,7.3));_link(side_exit,outside);escape.append(outside);exit_nodes.append(outside)
		if level>0:
			var front_hall:=_node(Vector3(-7.5,y,-7.2));_link(west,front_hall)
			var store_door:=_node(Vector3(-8.6,y,-7.2));_link(front_hall,store_door)
			var store:=_node(Vector3(-11.3,y,-7.2));_link(store_door,store)
		else:
			var garage_door:=_node(Vector3(-11.8,0,4.8));_link(floor_landing,garage_door)
			var garage:=_node(Vector3(-11.8,0,7.5));_link(garage_door,garage)
	for room:Dictionary in room_defs:
		var r:=Rect2(room.rect[0],room.rect[1],room.rect[2],room.rect[3]);var y:=float(room.level)*3.2;var side:=int(room.side)
		var x:=r.get_center().x;var front:=r.position.y if side>0 else r.end.y
		var hall:=_node(Vector3(x,y,3.5 if int(room.level)==0 else 0.0));_link(centers[int(room.level)],hall)
		var door:=_node(Vector3(x,y,front));_link(hall,door)
		var entry:=_node(Vector3(x,y,front+side*1.8));_link(door,entry)
		for direction in [-1,1]:
			var aisle:=_node(Vector3(x+direction*1.35,y,front+side*1.8));_link(entry,aisle)
			var back:=_node(Vector3(x+direction*1.35,y,side*8.4));_link(aisle,back)
	for external in [false,true]:
		var nodes:=escape if external else internal
		var left:=16.2 if external else -13.2;var right:=18.2 if external else -10.8
		var back:=1.5 if external else -2.6;var front:=6.3 if external else 2.6
		for level in 2:
			var y:=level*3.2
			var points:Array[Vector3]=[Vector3(left,y,front),Vector3(left,y+1.6,back),Vector3(left,y+1.6,back-1),Vector3(right,y+1.6,back-1),Vector3(right,y+1.6,back),Vector3(right,y+3.2,front)]
			var previous:int=nodes[level]
			for point:Vector3 in points:
				var next:=_node(point);_link(previous,next);previous=next
			_link(previous,nodes[level+1])
	var escape_ground:=_node(Vector3(17.2,0,10.5));exit_nodes.append(escape_ground)
	var escape_foot:=_node(Vector3(17.2,0,9.7));_link(escape_ground,escape_foot)
	var escape_top:=_node(Vector3(17.2,0,8.3));_link(escape_foot,escape_top);_link(escape_top,escape[0])
	var lower_entry:=_node(Vector3(0,0,11.5));exit_nodes.append(lower_entry);var service_door:=_node(Vector3(0,0,9));_link(lower_entry,service_door);_link(service_door,centers[0])
	var main_entry:=_node(Vector3(0,3.2,-13));exit_nodes.append(main_entry);var lobby:=_node(Vector3(0,3.2,-5));_link(main_entry,lobby);_link(lobby,centers[1])

func floor_at_world(foot: Vector3,_terrain_height: float=NAN) -> float:
	return super.floor_at_world(foot,_terrain_height)
func resolve_at(candidate: Vector3,previous: Vector3,radius: float) -> Vector2:
	if Vector2(candidate.x-global_position.x,candidate.z-global_position.z).length()>30:return Vector2(candidate.x,candidate.z)
	var p:=to_local(candidate);var old:=to_local(previous);var q:=Vector2(p.x,p.z)
	for b: Dictionary in _block:
		if old.y+1.75<float(b.y0) or old.y>=float(b.y1)-.1:continue
		var rect:Rect2=b.r;var near:=Vector2(clampf(q.x,rect.position.x,rect.end.x),clampf(q.y,rect.position.y,rect.end.y));var delta:=q-near
		if delta.length()<radius:
			q=near+delta.normalized()*radius if delta.length()>.001 else Vector2(old.x,old.z)
	var resolved:=Vector3(q.x,p.y,q.y)
	var player_move:=false
	if world_ref!=null and world_ref.get("player")!=null:
		var feet:Vector3=to_local(world_ref.player.global_position-Vector3.UP*world_ref.player.eye_h)
		player_move=Vector2(feet.x-p.x,feet.z-p.z).length()<.02 and absf(feet.y-p.y)<.3
	for door:MedicalDoor in exterior_doors.values():resolved=door.resolve(resolved,old,radius,player_move)
	var result:=to_global(resolved);return Vector2(result.x,result.z)
func contains_room(eye: Vector3) -> bool:
	var p:=to_local(eye)
	return Rect2(-14.8,-9.8,29.6,19.6).has_point(Vector2(p.x,p.z)) and p.y>.1 and p.y<(9.44 if p.x<3.5 else 9.27) and (p.y>3.2 or p.z>0 or (p.x< -8.2 and p.z> -4.8))
func contains_xz(x:float,z:float) -> bool:
	var p:=to_local(Vector3(x,position.y,z));return Rect2(-15,-10,30,20).has_point(Vector2(p.x,p.z))
func is_sheltered_at(eye: Vector3) -> bool:return contains_room(eye)
func ceiling_at_world(eye:Vector3)->float:
	if not contains_room(eye):return INF
	var p:=to_local(eye);var best:=INF
	for box:AABB in solids:
		if p.x<box.position.x or p.x>box.end.x or p.z<box.position.z or p.z>box.end.z:continue
		if box.position.y>p.y+.02:best=minf(best,box.position.y)
	return global_position.y+best if is_finite(best) else INF
func ray_t(eye: Vector3,dir: Vector3,max_t:float,ignore_door:String="") -> float:
	var center:=global_position+Vector3.UP*5
	if Geometry3D.get_closest_point_to_segment(center,eye,eye+dir*max_t).distance_to(center)>35:return INF
	var origin:=to_local(eye);var direction:=global_basis.inverse()*dir;var best:=INF
	for box: AABB in solids:
		var near:=0.0;var far:=max_t
		for axis in 3:
			if absf(direction[axis])<.00001:
				if origin[axis]<box.position[axis] or origin[axis]>box.end[axis]:far=-1;break
			else:
				var a:float=(box.position[axis]-origin[axis])/direction[axis];var b:float=(box.end[axis]-origin[axis])/direction[axis]
				near=maxf(near,minf(a,b));far=minf(far,maxf(a,b))
		if near<=far and far>=0:best=minf(best,near)
	for part:Dictionary in oriented_solids:
		var inv:Transform3D=part.inverse;var o:=inv*origin;var d:=inv.basis*direction;var half:Vector3=part.half
		var near:=0.0;var far:=max_t
		for axis in 3:
			if absf(d[axis])<.000001:
				if absf(o[axis])>half[axis]:far=-1;break
			else:
				var a:float=(-half[axis]-o[axis])/d[axis];var b:float=(half[axis]-o[axis])/d[axis]
				near=maxf(near,minf(a,b));far=minf(far,maxf(a,b))
		if near<=far and far>=0:best=minf(best,near)
	for triangle:PackedVector3Array in roof_triangles:
		var point:Variant=Geometry3D.ray_intersects_triangle(origin,direction,triangle[0],triangle[1],triangle[2])
		if point is Vector3:
			var t:float=(point-origin).dot(direction)/direction.length_squared()
			if t>=0 and t<=max_t:best=minf(best,t)
	for prop:FurnitureProp in furniture:best=minf(best,prop.ray_t(eye,dir,max_t))
	for door:MedicalDoor in exterior_doors.values():
		if door.id!=ignore_door:best=minf(best,door.ray_t(origin,direction,max_t))
	return best
func route_climb(wpos:Vector3,goal:Vector3) -> Vector3:
	if graph_nodes.is_empty():return Vector3.INF
	var p:=to_local(wpos);var target:=to_local(goal)
	if Vector2(p.x,p.z).length()>55 or (not contains_xz(goal.x,goal.z) and is_nan(floor_at_world(goal)) and not contains_xz(wpos.x,wpos.z) and is_nan(floor_at_world(wpos))):return Vector3.INF
	if not contains_xz(wpos.x,wpos.z) and is_nan(floor_at_world(wpos)):
		if p.x>15 and absf(p.z)<12:return to_global(Vector3(17.2,clampf(roundf(p.y/3.2)*3.2,0,6.4),7.3))
		return to_global(Vector3(0,3.2,(-8 if absf(p.x)<1.1 else -13)) if p.z<0 else Vector3(0,0,(8 if absf(p.x)<1.1 else 13)))
	# Goals passed by the infected brain use eye height; manual path fixtures use feet.
	if is_nan(floor_at_world(goal)) and not is_nan(floor_at_world(goal-Vector3.UP*1.69)):target.y-=1.69
	var end:=graph.get_closest_point(target)
	if not contains_xz(goal.x,goal.z) and is_nan(floor_at_world(goal)) and not exit_nodes.is_empty():
		var distance:=INF
		for id:int in exit_nodes:
			var point:Vector3=graph_nodes[id];var value:=point.distance_squared_to(target)
			if value<distance:distance=value;end=id
	var best:=INF;var chosen:=Vector2i(-1,-1)
	var weighted:=Vector3(p.x,p.y*2,p.z)
	for edge:Vector2i in nav_edges:
		var a:Vector3=graph_nodes[edge.x];var b:Vector3=graph_nodes[edge.y]
		var closest:=Geometry3D.get_closest_point_to_segment(weighted,Vector3(a.x,a.y*2,a.z),Vector3(b.x,b.y*2,b.z))
		var distance:=weighted.distance_squared_to(closest)
		if distance<best:best=distance;chosen=edge
	if chosen.x<0:return Vector3.INF
	var selected:=Vector3.INF;var cost:=INF
	for start:int in [chosen.x,chosen.y]:
		var path:=graph.get_point_path(start,end)
		if path.is_empty():continue
		var length:=p.distance_to(path[0])
		for i in path.size()-1:length+=path[i].distance_to(path[i+1])
		if length<cost:
			cost=length
			selected=path[1] if p.distance_to(path[0])<.55 and path.size()>1 else path[0]
	if selected==Vector3.INF:return selected
	if p.distance_to(selected)<.55 and graph_nodes[end].distance_to(selected)<.1:return to_global(target)
	return to_global(selected)

func actions() -> Array:
	var out:Array=[]
	if world_ref==null or world_ref.opening==null:return out
	for id:String in exterior_doors:
		var door:MedicalDoor=exterior_doors[id]
		if door.broken:continue
		var title:="main entrance" if id=="main_entrance" else ("service entrance" if id=="service_entrance" else "fire escape doors")
		var action:Dictionary=world_ref.opening._action(door.interaction_pos(),("Close " if door.is_open else "Open ")+title,door.request_toggle,0,-.05)
		action.medical_door_id=id;out.append(action)
	for chest:StorageChest in loot_sites:
		out.append(world_ref.opening._action(chest.global_position,"Search medical supplies"+(" (empty)" if chest.is_empty() else ""),func()->void:world_ref.gear.open_chest(chest),0,.02))
	return out

func _batch() -> void:
	var groups: Dictionary={}
	for child in get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh and not child.is_queued_for_deletion():
			var key:Material=child.material_override
			if not groups.has(key):groups[key]=[]
			var transform:Transform3D=child.transform
			transform.basis=transform.basis * Basis.from_scale(child.mesh.size)
			groups[key].append(transform)
			remove_child(child);child.queue_free()
	for material:Material in groups:
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
		var box:=BoxMesh.new();box.size=Vector3.ONE;box.material=material;mm.mesh=box
		mm.instance_count=groups[material].size()
		for i in mm.instance_count:mm.set_instance_transform(i,groups[material][i])
		var batch:=MultiMeshInstance3D.new();batch.multimesh=mm;batch.visibility_range_end=450;add_child(batch)

func state_dict()->Dictionary:
	var state:=super.state_dict();state.layout_version=LAYOUT_VERSION;state.exterior_doors={}
	for id:String in exterior_doors:state.exterior_doors[id]=exterior_doors[id].state_dict()
	return state

func update_door_leak()->void:
	door_open=false;door_broken=false
	for door:MedicalDoor in exterior_doors.values():
		door_open=door_open or door.is_open or door.fraction<.99
		door_broken=door_broken or door.broken

func bash_nearby_door(foot:Vector3,damage:float)->bool:
	var p:=to_local(foot)
	for door:MedicalDoor in exterior_doors.values():
		if door.broken or (door.is_open and door.fraction<.1):continue
		var delta:=p-door.center
		if absf(delta.y)<.9 and Vector2(delta.x,delta.z).length()<1.5:door.bash(damage);return true
	return false

func _clear_foot(p:Vector3)->bool:
	if is_nan(_floor_local(Vector2(p.x,p.z),p.y)):return false
	for block:Dictionary in _block:
		if p.y+1.75<float(block.y0) or p.y>=float(block.y1)-.1:continue
		if (block.r as Rect2).grow(.33).has_point(Vector2(p.x,p.z)):return false
	for door:MedicalDoor in exterior_doors.values():
		if door.touches(p,.33):return false
	return true

func safe_legacy_foot(foot:Vector3)->Vector3:
	var p:=to_local(foot)
	if not Rect2(-15.5,-10.5,31,21).has_point(Vector2(p.x,p.z)) or p.y<-.5 or p.y>9:return foot
	if _clear_foot(p):return foot
	var best:=INF;var selected:=p
	for point:Vector3 in graph_nodes:
		if not _clear_foot(point):continue
		var difference:=point-p;difference.y*=4
		if difference.length_squared()<best:best=difference.length_squared();selected=point
	return to_global(selected)
