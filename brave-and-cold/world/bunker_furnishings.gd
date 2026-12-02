extends RefCounted
## Compact room dressing built around the approved utility tables and water assets.
static func build(host:Node3D,include_fixtures:=true)->void:
 if include_fixtures:_fixtures(host)
 _room_fit(host)
 var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/bunker_furnishings.json"))
 # Reuse the approved table asset for work surfaces; room-specific systems are batched below.
 for placement:Dictionary in layout.tables:
  var prop:=FurnitureProp.new();host.add_child(prop);prop.configure("utility_table",str(placement.variant));prop.name=str(placement.room).replace(" / ","_")+"_"+str(placement.variant)
  var p:Array=placement.position;prop.position=Vector3(p[0],p[1],p[2]);prop.set_meta("bunker_room",placement.room);host.furniture.append(prop)
  for mesh:Node in prop.find_children("*","MeshInstance3D",true,false):mesh.visibility_range_end=75
  var fixture_size:Vector3=prop.dimensions
  host._block.append({"r":Rect2(prop.position.x-fixture_size.x*.5,prop.position.z-fixture_size.z*.5,fixture_size.x,fixture_size.z),"y0":prop.position.y,"y1":prop.position.y+fixture_size.y})
 for placement:Dictionary in layout.utility_fixtures:
  var prop:=FurnitureProp.new();host.add_child(prop);prop.configure(str(placement.asset),str(placement.variant));prop.name=str(placement.variant).capitalize().replace(" ","")
  var p:Array=placement.position;prop.position=Vector3(p[0],p[1],p[2]);prop.set_meta("bunker_room",placement.room);host.utility_fixtures.append(prop)
  for mesh:Node in prop.find_children("*","MeshInstance3D",true,false):mesh.visibility_range_end=80
  var size:Vector3=prop.dimensions
  host._block.append({"r":Rect2(prop.position.x-size.x*.5,prop.position.z-size.z*.5,size.x,size.z),"y0":prop.position.y,"y1":prop.position.y+size.y})

static func fixtures(host:Node3D)->void:
 _fixtures(host)

static func _visual_box(host:Node3D,at:Vector3,size:Vector3,color:Color,key:String)->void:
 host._box(at,size,key,color,false)

static func _footprint(host:Node3D,at:Vector3,size:Vector3)->void:
 var box:=AABB(at-size*.5,size)
 host.solids.append(box)
 host._block.append({"r":Rect2(box.position.x,box.position.z,box.size.x,box.size.z),"y0":box.position.y,"y1":box.end.y})

static func _floor_overlay(host:Node3D,rect:Rect2,y:float,key:String,color:Color)->void:
 _visual_box(host,Vector3(rect.get_center().x,y+.006,rect.get_center().y),Vector3(rect.size.x,.012,rect.size.y),color,key)

static func _floor_drain(host:Node3D,center:Vector3,length:float)->void:
 _visual_box(host,center,Vector3(.13,.014,length),Color(.20,.24,.23),"drain_dark")
 for i in 7:
  _visual_box(host,center+Vector3(0,.009,-length*.42+i*length*.14),Vector3(.16,.012,.025),Color(.51,.54,.49),"drain_steel")

static func _room_fit(host:Node3D)->void:
 # Extra floor coatings are inset beneath thresholds. They visually mark wet and grow zones
 # without steps, trip hazards, or any change to the bunker navigation surface.
 for room:Dictionary in host.rooms:
  var id:String=room.id;var rect:Rect2=room.rect;var y:float=room.y
  # The room shell has already moved; this dressing is authored in its original
  # frame and moves with the rest of the furnishing section after construction.
  rect.position.y-=host.room_shift_z()
  if id in ["B2  /  WASH / PANTRY","B3  /  RAW WATER","B3  /  CLEAN WATER"]:
   _floor_overlay(host,rect.grow(-.035),y,"bunker_wet_floor",Color(.42,.47,.46))
  elif id=="B3  /  HYDROPONICS":
   _floor_overlay(host,rect.grow(-.035),y,"bunker_grow_floor",Color(.45,.50,.41))
 _floor_drain(host,Vector3(5.90,-7.986,28.40),.94)
 _floor_drain(host,Vector3(2.20,-11.986,23.85),.78)
 _floor_drain(host,Vector3(9.28,-11.986,23.85),.78)

 # B1 — working spaces. Equipment is consolidated against walls, leaving the door
 # approach and a central access lane clear in every 6 x 5 m room.
 # Two serviceable breathing-air filter vessels with removable lids, pleated-media
 # guards, isolated duct branches and analog pressure indication.
 _air_filter_station(host)
 _visual_box(host,Vector3(1.35,-1.04,22.60),Vector3(3.12,.26,.42),Color(.36,.41,.38),"equipment_olive")
 _visual_box(host,Vector3(.05,-1.23,22.60),Vector3(.10,.50,.12),Color(.50,.53,.47),"equipment_detail")
 _visual_box(host,Vector3(1.32,-2.43,23.68),Vector3(.52,.35,.10),Color(.55,.50,.37),"equipment_detail")
 _footprint(host,Vector3(3.05,-3.02,22.58),Vector3(1.05,2.26,2.75))

 # Stores: rugged shelving with a few closed supply cases (not a packed loot display).
 for z in [21.15,23.45]:
  _visual_box(host,Vector3(9.45,-2.85,z),Vector3(.16,2.10,2.45),Color(.25,.30,.28),"equipment_dark")
  for shelf_y in [-3.65,-3.0,-2.35]:
   _visual_box(host,Vector3(8.88,shelf_y,z),Vector3(1.24,.07,2.30),Color(.39,.43,.39),"equipment_olive")
  for j in 2:
   _visual_box(host,Vector3(8.70,-2.72,z-.61+j*.66),Vector3(.50,.46,.52),Color(.34,.38,.35),"equipment_olive")
 _footprint(host,Vector3(9.42,-3.15,22.30),Vector3(.32,2.05,4.70))

 # Workshop: a wall-mounted perforated toolboard and vice on the existing work table.
 _visual_box(host,Vector3(-1.74,-2.38,29.75),Vector3(.08,1.12,2.05),Color(.28,.34,.31),"equipment_dark")
 for zoff in [-.62,-.20,.22,.64]:
  _visual_box(host,Vector3(-1.67,-2.13,29.75+zoff),Vector3(.09,.52,.055),Color(.60,.56,.45),"equipment_detail")
 _visual_box(host,Vector3(.96,-3.32,31.24),Vector3(.42,.20,.20),Color(.31,.35,.33),"equipment_dark")
 _visual_box(host,Vector3(.96,-3.18,31.24),Vector3(.08,.12,.08),Color(.62,.60,.52),"equipment_detail")

 # Entry control: a modest status board and radio shelf mounted off the main path.
 _visual_box(host,Vector3(9.77,-2.05,29.40),Vector3(.09,1.05,1.72),Color(.29,.35,.32),"equipment_dark")
 _visual_box(host,Vector3(9.70,-2.03,29.40),Vector3(.04,.79,1.40),Color(.43,.48,.42),"equipment_olive")
 for zoff in [-.38,.08,.42]:_visual_box(host,Vector3(9.66,-1.78,29.40+zoff),Vector3(.035,.28,.06),Color(.68,.63,.45),"equipment_detail")
 _visual_box(host,Vector3(9.15,-3.02,30.45),Vector3(.72,.09,.45),Color(.32,.37,.34),"equipment_dark")
 _footprint(host,Vector3(9.76,-2.75,29.40),Vector3(.23,1.5,2.0))

 # B2 — habitation. Sleeping A remains the authored retro-corner; this narrow cot
 # uses the opposite wall and does not overlap the PC, poster, speaker, or desk footprint.
 _bunk(host,Vector3(-1.05,-8.0,22.55),true)
 _footprint(host,Vector3(-1.05,-7.46,22.55),Vector3(1.20,1.08,2.28))
 # Sleeping B receives a practical two-tier bunk and a locker, with a clear central path.
 _bunk(host,Vector3(9.05,-8.0,22.55),false)
 _visual_box(host,Vector3(4.72,-6.90,23.82),Vector3(.76,2.20,.48),Color(.33,.38,.35),"equipment_olive")
 _footprint(host,Vector3(9.05,-7.03,22.55),Vector3(1.30,1.94,1.0))
 _footprint(host,Vector3(4.72,-6.98,23.82),Vector3(.82,2.05,.54))

 # Galley: compact cookline on west wall; the existing mess table stays centered
 # toward the rear, with room to pass between table and stove.
 # Reusable, material-batched galley with an inset steel sink, faucet, drainboard,
 # framed enamel cabinets and shelf. Its east-facing work side stays clear of the
 # mess table; the independent stove sits just south of the counter.
 var galley:Node3D=(load("res://assets/furniture/bunker_galley.glb") as PackedScene).instantiate()
 galley.name="BunkerGalleySinkAndCabinet";galley.position=Vector3(-1.55,-8,30.0);host.add_child(galley)
 for mesh:Node in galley.find_children("*","MeshInstance3D",true,false):mesh.visibility_range_end=70
 # Keep walking collision broad enough for the cabinet, but ray collision follows
 # only the cabinet/counter, backsplash, shelf and canisters. Clear space above the
 # counter remains shoot-through instead of becoming an invisible 1.7 m wall.
 host._block.append({"r":Rect2(-2.01,28.775,.92,2.45),"y0":-8.0,"y1":-6.20})
 host.solids.append(AABB(Vector3(-2.01,-8.0,28.775),Vector3(.92,.96,2.45)))
 host.solids.append(AABB(Vector3(-2.0,-7.06,28.805),Vector3(.10,.16,2.39)))
 host.solids.append(AABB(Vector3(-1.55,-6.46,30.0),Vector3(.47,.075,1.95)))
 for zoff in [-.86,.86]:host.solids.append(AABB(Vector3(-1.575,-6.905,30.0+zoff)-Vector3(.025,.215,.03),Vector3(.05,.43,.06)))
 for zoff in [-.78,-.35,.94]:host.solids.append(AABB(Vector3(-1.58,-6.32,30.0+zoff)-Vector3(.095,.10,.095),Vector3(.19,.20,.19)))

 # Wash and pantry are separated by a short splash/privacy screen. Wet floor is matte
 # sealed concrete; this avoids an implausibly glossy tile look in an austere shelter.
 # Keep the splash divider clear of the wash-room route so the player and
 # infected can pass along its east side without clipping the collision volume.
 _visual_box(host,Vector3(6.40,-7.36,30.15),Vector3(.08,1.24,1.90),Color(.39,.44,.41),"equipment_olive")
 _footprint(host,Vector3(6.40,-7.36,30.15),Vector3(.14,1.24,1.90))
 _wash_fixtures(host)
 _pantry_shelf(host)
 _footprint(host,Vector3(5.15,-7.45,29.55),Vector3(1.55,1.05,1.25))
 _footprint(host,Vector3(5.0,-7.60,31.08),Vector3(1.0,.80,.72))
 _footprint(host,Vector3(8.93,-7.10,30.15),Vector3(.35,2.1,2.35))

 # B3 — water mains are concealed in wall and ceiling cavities. Only short drops
 # remain visible where the service reaches the cistern and machine connections.
 var water_pipe:=Color(.40,.47,.43);var pipe_y:float=-9.07
 # Raw-water supply follows the divider wall and ceiling slab to the cistern inlet.
 _pipe_run(host,Vector3(-2.0,-10.77,21.49),Vector3(-2.0,pipe_y,21.49),.055,water_pipe)
 _pipe_run(host,Vector3(-2.0,pipe_y,21.49),Vector3(.41,pipe_y,21.49),.055,water_pipe)
 _pipe_run(host,Vector3(.41,pipe_y,21.49),Vector3(.41,-9.80,21.49),.075,water_pipe)
 _pipe_run(host,Vector3(.41,-9.80,21.49),Vector3(.73,-9.80,21.49),.075,water_pipe)
 _pipe_run(host,Vector3(.73,-9.80,21.49),Vector3(.73,-10.77,21.49),.075,water_pipe)
 _pipe_run(host,Vector3(.73,-10.77,21.49),Vector3(.41,-10.77,21.49),.075,water_pipe)
 # Clean-water supply is concealed until the two exact equipment ports.
 _pipe_run(host,Vector3(4.0,-10.21,20.95),Vector3(4.0,pipe_y,20.95),.055,water_pipe)
 _pipe_run(host,Vector3(4.0,pipe_y,20.95),Vector3(6.18,pipe_y,20.95),.055,water_pipe)
 _pipe_run(host,Vector3(6.18,-9.19,20.95),Vector3(6.18,-10.21,20.95),.075,water_pipe)
 _pipe_run(host,Vector3(6.18,pipe_y,20.95),Vector3(7.93,pipe_y,20.95),.055,water_pipe)
 _pipe_run(host,Vector3(7.93,pipe_y,20.95),Vector3(7.93,pipe_y,20.78),.055,water_pipe)
 _pipe_run(host,Vector3(7.93,-9.19,20.78),Vector3(7.93,-10.40,20.78),.075,water_pipe)
 # Functional grow racks, pump and six crop trays are owned by BunkerHydroponics.

 # Mechanical room: quiet-looking standby genset and wall panel.
 _generator(host,Vector3(9.00,-11.45,29.75))
 _visual_box(host,Vector3(9.74,-10.95,31.15),Vector3(.11,1.42,1.25),Color(.25,.31,.29),"equipment_dark")
 _visual_box(host,Vector3(9.66,-10.92,31.15),Vector3(.04,1.02,.82),Color(.43,.47,.41),"equipment_olive")
 for zoff in [-.26,.0,.26]:_visual_box(host,Vector3(9.62,-10.88,31.15+zoff),Vector3(.04,.08,.12),Color(.67,.58,.40),"equipment_detail")
 _footprint(host,Vector3(9.00,-11.42,29.75),Vector3(1.52,1.22,2.0))

static func _bunk(host:Node3D,center:Vector3,single:bool)->void:
  var levels:Array[float]=[.48,1.52]
  if single:levels=[.42]
  var linen:=StandardMaterial3D.new();linen.albedo_color=Color(.53,.55,.49);linen.albedo_texture=load("res://assets/clinic/clinic_cloth.png");linen.roughness=.98;linen.uv1_triplanar=true;linen.uv1_scale=Vector3(3.5,.6,3.5)
  var blanket:=StandardMaterial3D.new();blanket.albedo_color=Color(.31,.36,.33);blanket.albedo_texture=load("res://assets/clinic/clinic_cloth.png");blanket.roughness=.99;blanket.uv1_triplanar=true;blanket.uv1_scale=Vector3(3.0,.7,3.0)
  var post_height:float=1.05 if single else 1.94
  # Welded tube frame, braced legs and exposed rubber feet; the same geometry
  # reads as field-issued furniture rather than a blocky placeholder.
  for xoff in [-.47,.47]:
   for zoff in [-1.03,1.03]:
    _pipe_run(host,Vector3(center.x+xoff,center.y+.05,center.z+zoff),Vector3(center.x+xoff,center.y+post_height,center.z+zoff),.042,Color(.24,.29,.27))
    _visual_box(host,Vector3(center.x+xoff,center.y+.04,center.z+zoff),Vector3(.105,.08,.105),Color(.12,.15,.14),"cot_rubber_foot")
  for level:float in levels:
   var y:float=center.y+level
   _pipe_run(host,Vector3(center.x-.46,y,center.z-1.04),Vector3(center.x+.46,y,center.z-1.04),.035,Color(.24,.29,.27))
   _pipe_run(host,Vector3(center.x-.46,y,center.z+1.04),Vector3(center.x+.46,y,center.z+1.04),.035,Color(.24,.29,.27))
   _pipe_run(host,Vector3(center.x-.46,y,center.z-1.04),Vector3(center.x-.46,y,center.z+1.04),.035,Color(.24,.29,.27))
   _pipe_run(host,Vector3(center.x+.46,y,center.z-1.04),Vector3(center.x+.46,y,center.z+1.04),.035,Color(.24,.29,.27))
   _visual_box(host,Vector3(center.x,y+.075,center.z),Vector3(.88,.13,2.02),Color(.37,.40,.37),"cot_mattress_core")
   _cloth_surface(host,Vector3(center.x,y+.147,center.z),Vector2(.84,1.98),linen,false)
   _cloth_surface(host,Vector3(center.x,y+.166,center.z+.35),Vector2(.76,1.16),blanket,true)
   _visual_box(host,Vector3(center.x,y+.19,center.z-.72),Vector3(.49,.13,.40),Color(.53,.55,.49),"cot_pillow")
   _pipe_run(host,Vector3(center.x-.23,y+.26,center.z-.91),Vector3(center.x+.23,y+.26,center.z-.91),.009,Color(.70,.68,.58))
   _pipe_run(host,Vector3(center.x-.38,y+.20,center.z-.23),Vector3(center.x+.38,y+.20,center.z-.23),.012,Color(.50,.53,.48))
  if not single:
   # The upper berth has a restrained fall rail and an access ladder at its foot.
   for xoff in [-.46,.46]:
    _pipe_run(host,Vector3(center.x+xoff,center.y+1.63,center.z-.88),Vector3(center.x+xoff,center.y+1.91,center.z-.88),.027,Color(.24,.29,.27))
    _pipe_run(host,Vector3(center.x+xoff,center.y+1.91,center.z-.88),Vector3(center.x+xoff,center.y+1.91,center.z+.62),.027,Color(.24,.29,.27))
   _pipe_run(host,Vector3(center.x+.54,center.y+.18,center.z+.83),Vector3(center.x+.54,center.y+1.90,center.z+.83),.03,Color(.24,.29,.27))
   _pipe_run(host,Vector3(center.x+.76,center.y+.18,center.z+.83),Vector3(center.x+.76,center.y+1.90,center.z+.83),.03,Color(.24,.29,.27))
   for rung in range(1,6):
    var rung_y:=center.y+.18+rung*.28
    _pipe_run(host,Vector3(center.x+.54,rung_y,center.z+.83),Vector3(center.x+.76,rung_y,center.z+.83),.022,Color(.38,.43,.40))
  else:
   # A folded wool blanket and small under-cot kit roll make the empty berth feel used.
   _visual_box(host,Vector3(center.x-.22,center.y+.18,center.z+.55),Vector3(.30,.12,.44),Color(.34,.38,.35),"cot_kit_roll")

static func _cloth_surface(host:Node3D,center:Vector3,size:Vector2,material:Material,rumpled:bool)->void:
  var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
  var nx:=6;var nz:=12
  for iz in range(nz):
   for ix in range(nx):
    var u0:=float(ix)/nx;var u1:=float(ix+1)/nx;var v0:=float(iz)/nz;var v1:=float(iz+1)/nz
    var p00:=_cloth_point(size,u0,v0,rumpled);var p10:=_cloth_point(size,u1,v0,rumpled);var p01:=_cloth_point(size,u0,v1,rumpled);var p11:=_cloth_point(size,u1,v1,rumpled)
    st.add_vertex(p00);st.add_vertex(p01);st.add_vertex(p10)
    st.add_vertex(p10);st.add_vertex(p01);st.add_vertex(p11)
  st.generate_normals()
  var mi:=MeshInstance3D.new();mi.mesh=st.commit();mi.position=center;mi.material_override=material;mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;host.add_child(mi)

static func _cloth_point(size:Vector2,u:float,v:float,rumpled:bool)->Vector3:
  var y:float=-.017*sin(PI*u)*sin(PI*v)
  if rumpled:y+=.012*sin(v*PI*4.0+u*3.0)*sin(PI*u)
  return Vector3((u-.5)*size.x,y,(v-.5)*size.y)

static func _wash_fixtures(host:Node3D)->void:
 # Compact stainless basin and a floor-mounted sanitation fixture; abstracted enough
 # to read clearly at game distance without introducing a custom hero asset.
 _visual_box(host,Vector3(5.00,-7.54,31.08),Vector3(.88,.18,.56),Color(.51,.55,.52),"equipment_detail")
 _visual_box(host,Vector3(5.00,-7.70,31.08),Vector3(.12,.60,.12),Color(.34,.39,.37),"equipment_dark")
 _visual_box(host,Vector3(5.00,-7.86,29.00),Vector3(.58,.22,.86),Color(.48,.51,.48),"equipment_detail")
 _visual_box(host,Vector3(5.00,-7.54,29.00),Vector3(.58,.18,.60),Color(.54,.56,.51),"equipment_detail")
 _visual_box(host,Vector3(5.00,-7.92,29.0),Vector3(.55,.16,.82),Color(.32,.37,.34),"equipment_dark")

static func _pantry_shelf(host:Node3D)->void:
 for y in [-7.75,-7.10,-6.45]:
  _visual_box(host,Vector3(8.90,y,30.15),Vector3(.34,.065,2.20),Color(.39,.44,.41),"equipment_olive")
 for z in [29.15,31.15]:_visual_box(host,Vector3(8.90,-7.05,z),Vector3(.34,1.90,.07),Color(.28,.34,.31),"equipment_dark")
 for y in [-7.58,-6.93]:
  for z in [29.55,30.25,30.95]:_visual_box(host,Vector3(8.72,y,z),Vector3(.28,.38,.38),Color(.43,.45,.39),"equipment_detail")

static func _pipe_run(host:Node3D,a:Vector3,b:Vector3,thickness:float,color:Color)->void:
 var delta:=b-a;var center:Vector3=(a+b)*.5;var direction:Vector3=delta.normalized()
 var mesh:=CylinderMesh.new();mesh.top_radius=thickness*.5;mesh.bottom_radius=thickness*.5;mesh.height=delta.length();mesh.radial_segments=8
 var material_key:="pipe_"+color.to_html(false);var material:StandardMaterial3D=host._mat(material_key,color);material.roughness=.68;material.metallic=.3;mesh.material=material
 var instance:=MeshInstance3D.new();instance.mesh=mesh;instance.position=center;instance.basis=Basis(Quaternion(Vector3.UP,direction));host.add_child(instance)

static func _air_filter_station(host:Node3D)->void:
 var shell:StandardMaterial3D=host._mat("equipment_olive",Color(.34,.39,.36));shell.metallic=.28;shell.roughness=.76
 var steel:StandardMaterial3D=host._mat("equipment_detail",Color(.50,.54,.50));steel.metallic=.56;steel.roughness=.52
 var dark:StandardMaterial3D=host._mat("equipment_dark",Color(.17,.21,.20));dark.metallic=.34;dark.roughness=.70
 var brass:StandardMaterial3D=host._mat("equipment_detail",Color(.50,.42,.27));brass.metallic=.62;brass.roughness=.46
 for z:float in [21.95,23.20]:
  var shell_mesh:=CylinderMesh.new();shell_mesh.top_radius=.345;shell_mesh.bottom_radius=.345;shell_mesh.height=1.34;shell_mesh.radial_segments=20;shell_mesh.material=shell
  var vessel:=MeshInstance3D.new();vessel.name="BreathingAirFilterCanister";vessel.mesh=shell_mesh;vessel.position=Vector3(3.05,-2.77,z);host.add_child(vessel)
  for y in [-3.46,-2.08]:
   var flange:=CylinderMesh.new();flange.top_radius=.385;flange.bottom_radius=.385;flange.height=.075;flange.radial_segments=20;flange.material=steel
   var ring:=MeshInstance3D.new();ring.mesh=flange;ring.position=Vector3(3.05,y,z);ring.name="FilterServiceFlange";host.add_child(ring)
   var torus:=TorusMesh.new();torus.inner_radius=.352;torus.outer_radius=.366;torus.rings=10;torus.ring_segments=24
   var seal:=MeshInstance3D.new();seal.mesh=torus;seal.position=Vector3(3.05,y+.045,z);seal.material_override=dark;seal.name="FilterGasket";host.add_child(seal)
  var lid:=CylinderMesh.new();lid.top_radius=.31;lid.bottom_radius=.34;lid.height=.12;lid.radial_segments=20;lid.material=shell
  var lid_mi:=MeshInstance3D.new();lid_mi.mesh=lid;lid_mi.position=Vector3(3.05,-2.0,z);lid_mi.name="FilterHead";host.add_child(lid_mi)
  # Repeated vertical guard ribs protect the pleated cartridge while leaving most
  # of the canister circumference open to read as a serviceable filter housing.
  for rib in 8:
   var angle:=TAU*float(rib)/8.0
   var x:float=3.05+cos(angle)*.355;var zz:float=z+sin(angle)*.355
   _pipe_run(host,Vector3(x,-3.37,zz),Vector3(x,-2.16,zz),.018,Color(.50,.54,.50))
  # Differential-pressure dial and its copper impulse line face the aisle.
  _visual_box(host,Vector3(2.62,-2.17,z),Vector3(.075,.48,.38),Color(.17,.21,.20),"filter_gauge_mount")
  var gauge:=MeshInstance3D.new();var gauge_mesh:=CylinderMesh.new();gauge_mesh.top_radius=.13;gauge_mesh.bottom_radius=.13;gauge_mesh.height=.06;gauge_mesh.radial_segments=20;gauge_mesh.material=steel
  gauge.mesh=gauge_mesh;gauge.position=Vector3(2.56,-2.16,z);gauge.basis=Basis(Quaternion(Vector3.UP,Vector3.LEFT));gauge.name="DifferentialPressureGauge";host.add_child(gauge)
  _visual_box(host,Vector3(2.515,-2.16,z),Vector3(.015,.16,.015),Color(.66,.48,.26),"gauge_needle")
  _pipe_run(host,Vector3(2.58,-2.37,z),Vector3(2.58,-2.50,z),.018,Color(.50,.42,.27))
  _visual_box(host,Vector3(2.49,-2.72,z),Vector3(.045,.43,.50),Color(.17,.21,.20),"filter_service_grille")
  for slat in 7:
   _visual_box(host,Vector3(2.455,-2.88+slat*.055,z),Vector3(.03,.018,.40),Color(.50,.54,.50),"filter_grille_slat")
  for xoff in [-.16,.16]:
   for yoff in [-.16,.16]:
    var bolt:=MeshInstance3D.new();var bm:=CylinderMesh.new();bm.top_radius=.021;bm.bottom_radius=.021;bm.height=.018;bm.radial_segments=8;bm.material=brass
    bolt.mesh=bm;bolt.position=Vector3(2.43,-2.72+yoff,z+xoff);bolt.basis=Basis(Quaternion(Vector3.UP,Vector3.LEFT));bolt.name="FilterPanelFastener";host.add_child(bolt)
  # The top union leaves room to remove either canister without dismantling the trunk.
  _pipe_run(host,Vector3(3.05,-1.94,z),Vector3(3.05,-1.35,z),.09,Color(.36,.41,.38))
 _pipe_run(host,Vector3(3.05,-1.35,21.95),Vector3(3.05,-1.35,23.20),.11,Color(.36,.41,.38))
 _pipe_run(host,Vector3(3.05,-1.35,22.58),Vector3(1.48,-1.35,22.58),.15,Color(.36,.41,.38))
 _visual_box(host,Vector3(1.32,-2.43,23.68),Vector3(.52,.35,.10),Color(.55,.50,.37),"filter_status_box")
 _visual_box(host,Vector3(1.32,-2.43,23.62),Vector3(.22,.08,.025),Color(.18,.24,.20),"filter_status_screen")
 _footprint(host,Vector3(3.05,-3.02,22.58),Vector3(1.05,2.26,2.75))

static func _generator(host:Node3D,center:Vector3)->void:
 var case_mat:StandardMaterial3D=host._mat("equipment_olive",Color(.32,.37,.34));case_mat.metallic=.28;case_mat.roughness=.76
 var steel:StandardMaterial3D=host._mat("equipment_detail",Color(.47,.50,.46));steel.metallic=.58;steel.roughness=.55
 var dark:StandardMaterial3D=host._mat("equipment_dark",Color(.17,.21,.20));dark.metallic=.32;dark.roughness=.72
 var safety:StandardMaterial3D=host._mat("equipment_detail",Color(.52,.40,.22));safety.metallic=.28;safety.roughness=.72
 # Isolated skid with rubber mounts keeps a serviceable compact gasoline set off the wet floor.
 _visual_box(host,center+Vector3(0,-.48,0),Vector3(1.62,.12,1.98),Color(.17,.21,.20),"generator_skid")
 for xoff in [-.66,.66]:
  for zoff in [-.82,.82]:
   _visual_box(host,center+Vector3(xoff,-.39,zoff),Vector3(.17,.13,.16),Color(.12,.15,.14),"generator_isolator")
 _visual_box(host,center+Vector3(-.08,.03,-.10),Vector3(1.22,.82,1.34),Color(.32,.37,.34),"generator_engine_case")
 _visual_box(host,center+Vector3(-.08,.47,-.10),Vector3(1.29,.075,1.40),Color(.17,.21,.20),"generator_cover_seam")
 # Alternator end bell and intake guard.
 _pipe_run(host,center+Vector3(.56,.08,-.48),center+Vector3(.56,.08,.30),.40,Color(.21,.26,.24))
 _visual_box(host,center+Vector3(.625,.08,-.10),Vector3(.055,.53,.70),Color(.47,.50,.46),"alternator_guard")
 for yoff in [-.13,-.04,.05,.14,.23]:
  _visual_box(host,center+Vector3(.66,yoff,-.10),Vector3(.035,.025,.60),Color(.17,.21,.20),"alternator_vent")
 # Compact fuel tank, cap and fuel cock above the cylinder head.
 var tank:=MeshInstance3D.new();var tank_mesh:=CylinderMesh.new();tank_mesh.top_radius=.23;tank_mesh.bottom_radius=.23;tank_mesh.height=.34;tank_mesh.radial_segments=16;tank_mesh.material=steel
 tank.mesh=tank_mesh;tank.position=center+Vector3(-.36,.53,.33);tank.rotation.z=PI*.5;tank.name="GeneratorFuelTank";host.add_child(tank)
 _pipe_run(host,center+Vector3(-.36,.70,.33),center+Vector3(-.36,.78,.33),.075,Color(.17,.21,.20))
 # Pull-start cover, recoil grille, exhaust muffler and a restrained wallward pipe.
 _visual_box(host,center+Vector3(-.57,.12,-.46),Vector3(.12,.37,.54),Color(.17,.21,.20),"recoil_housing")
 for zoff in [-.31,-.20,-.09,.02,.13]:
  _visual_box(host,center+Vector3(-.64,.12,zoff),Vector3(.025,.23,.018),Color(.47,.50,.46),"recoil_grille")
 _pipe_run(host,center+Vector3(-.55,.46,-.56),center+Vector3(-.12,.46,-.56),.12,Color(.47,.50,.46))
 _pipe_run(host,center+Vector3(-.12,.46,-.56),center+Vector3(-.12,.60,-.56),.085,Color(.17,.21,.20))
 # The controls face the service aisle: analog output meter, key switch and guarded breaker.
 _visual_box(host,center+Vector3(-.08,.24,.61),Vector3(.82,.48,.08),Color(.17,.21,.20),"generator_control_panel")
 _visual_box(host,center+Vector3(-.24,.28,.66),Vector3(.34,.24,.025),Color(.48,.49,.42),"generator_analog_meter")
 _visual_box(host,center+Vector3(-.24,.28,.678),Vector3(.015,.16,.012),Color(.67,.47,.24),"generator_meter_needle")
 _visual_box(host,center+Vector3(.12,.31,.66),Vector3(.10,.18,.055),Color(.52,.40,.22),"generator_breaker")
 _visual_box(host,center+Vector3(.30,.31,.66),Vector3(.09,.16,.05),Color(.47,.50,.46),"generator_key_switch")
 _pipe_run(host,center+Vector3(.39,.30,.69),center+Vector3(.47,.30,.69),.035,Color(.52,.40,.22))
 # Heavy feet, exposed output conduit and a plausible exhaust route: rise from the
 # muffler, turn toward the service wall, then join a supported overhead vent trunk.
 var exhaust_base:=center+Vector3(-.36,.52,-.65)
 var exhaust_rise:=center+Vector3(-.36,1.80,-.65)
 var exhaust_elbow:=center+Vector3(0,1.80,-.65)
 var exhaust_turn:=center+Vector3(0,1.80,0)
 var exhaust_ceiling:=center+Vector3(0,2.17,0)
 _pipe_run(host,exhaust_base,exhaust_rise,.075,Color(.36,.41,.38))
 _pipe_run(host,exhaust_rise,exhaust_elbow,.075,Color(.36,.41,.38))
 _pipe_run(host,exhaust_elbow,exhaust_turn,.075,Color(.36,.41,.38))
 _pipe_run(host,exhaust_turn,exhaust_ceiling,.075,Color(.36,.41,.38))
 _pipe_run(host,exhaust_ceiling,Vector3(9.0,-9.28,31.82),.14,Color(.30,.35,.33))
 for z:float in [30.05,30.75,31.45]:
  _pipe_run(host,Vector3(9.0,-9.19,z),Vector3(9.0,-9.28,z),.022,Color(.50,.53,.48))
 _visual_box(host,Vector3(9.0,-9.28,31.86),Vector3(.44,.40,.06),Color(.25,.31,.29),"exhaust_wall_sleeve")
 _visual_box(host,Vector3(9.0,-9.28,31.82),Vector3(.28,.24,.025),Color(.47,.50,.46),"exhaust_vent_grille")
 # The heavy generator lead returns to the breaker at the service wall.
 _pipe_run(host,center+Vector3(.38,.30,.66),Vector3(9.50,-10.92,31.15),.045,Color(.17,.21,.20))

static func _fixtures(host:Node3D)->void:
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/furniture/bulkhead_strip/manifest.json"))
 var source:Node3D=(load(manifest.model) as PackedScene).instantiate();var pieces:Array[Dictionary]=[]
 for node:Node in source.find_children("*","MeshInstance3D",true,false):
  var mi:MeshInstance3D=node;var pose:Transform3D=mi.transform
  var parent:Node=mi.get_parent()
  while parent!=source:pose=(parent as Node3D).transform*pose;parent=parent.get_parent()
  pieces.append({"mesh":mi.mesh,"pose":pose})
 for index in pieces.size():
  var piece:Dictionary=pieces[index];var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=piece.mesh;mm.instance_count=host.light_mounts.size()
  for i in host.light_mounts.size():mm.set_instance_transform(i,host.light_mounts[i]*piece.pose)
  var model:=MultiMeshInstance3D.new();model.name="BulkheadStripBatch%d"%index;model.multimesh=mm;model.visibility_range_end=90;host.add_child(model)
 for mount:Transform3D in host.light_mounts:
  var boxes:Array[AABB]=[];var bounds:=AABB()
  for spec:Dictionary in manifest.shot_boxes:
   var c:Array=spec.center;var s:Array=spec.size;var center:=Vector3(c[0],c[1],c[2]);var size:=Vector3(s[0],s[1],s[2]);var box:AABB=mount*AABB(center-size*.5,size)
   bounds=box if boxes.is_empty() else bounds.merge(box);boxes.append(box)
  host.fixture_shot_groups.append({"bounds":bounds,"boxes":boxes})
 source.free()
