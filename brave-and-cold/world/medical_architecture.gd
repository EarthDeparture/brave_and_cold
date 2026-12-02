class_name MedicalArchitecture
extends RefCounted
## Shared measured plan: openings, circulation, stairs and their navigation use the same dimensions.
static func build(h:Node3D)->void:
 h.layout=JSON.parse_string(FileAccess.get_file_as_string("res://data/hillside_medical_layout.json"))
 h.room_defs.assign(h.layout.rooms)
 _floors(h)
 _shell(h)
 _rooms(h)
 _stairs(h,-13.2,-10.8,-2.6,2.6,1.7,false)
 _stairs(h,16.2,18.2,1.5,6.3,1.4,true)
 _entrances(h)
 _exterior(h)
static func _surface(h:Node3D,r:Rect2,y:float,style:String="")->void:h._surface(r,y,style)
static func _floors(h:Node3D)->void:
 for level in 3:
  var y:float=level*3.2
  # The well is genuinely open; no full-floor slab intersects a flight or half landing.
  _surface(h,Rect2(-8.6,0 if level==0 else -10,23.6,10 if level==0 else 20),y)
  _surface(h,Rect2(-15,4.8,6.4,5.2),y)
  if level>0:_surface(h,Rect2(-15,-10,6.4,5.2),y)
  _surface(h,Rect2(-14.55,2.6,5.95,2.2),y)
 _surface(h,Rect2(-15,10,30.3,8),0,"paving")
 _surface(h,Rect2(15.3,8.3,5.5,9.7),0,"paving")
 _surface(h,Rect2(-3.1,-14,6.2,4.0),3.2,"paving")
 _surface(h,Rect2(-2.4,-22,4.8,8.0),3.2,"paving")
static func _wall(h:Node3D,axis:String,c:float,lo:float,hi:float,y:float,holes:Array,material:="plaster")->void:
 var us:Array[float]=[lo,hi];var ys:Array[float]=[0,3.2]
 for hole:Rect2 in holes:
  us.append(clampf(hole.position.x,lo,hi));us.append(clampf(hole.end.x,lo,hi));ys.append(hole.position.y);ys.append(hole.end.y)
 us.sort();ys.sort()
 for i in us.size()-1:
  for j in ys.size()-1:
   if us[i+1]-us[i]<.001 or ys[j+1]-ys[j]<.001:continue
   var u:float=(us[i]+us[i+1])*.5;var v:float=(ys[j]+ys[j+1])*.5
   if holes.any(func(r:Rect2)->bool:return r.has_point(Vector2(u,v))):continue
   var at:=Vector3(u,y+v,c) if axis=="x" else Vector3(c,y+v,u)
   var size:=Vector3(us[i+1]-us[i],ys[j+1]-ys[j],.28) if axis=="x" else Vector3(.28,ys[j+1]-ys[j],us[i+1]-us[i])
   h._box(at,size,material,Color(.72,.72,.66))
static func _window(h:Node3D,x:float,y:float,z:float,width:float)->void:
 h._box(Vector3(x,y+1.64,z),Vector3(width,1.23,.055),"glass",Color(.18,.24,.22),false)
 for dx in [-width*.5,0,width*.5]:h._box(Vector3(x+dx,y+1.64,z),Vector3(.065,1.35,.20),"trim",Color(.28,.33,.28),false)
 for dy in [1.01,2.27]:h._box(Vector3(x,y+dy,z),Vector3(width+.14,.075,.22),"trim",Color(.28,.33,.28),false)
 h._box(Vector3(x,y+.97,z+signf(z)*.07),Vector3(width+.24,.08,.40),"sill",Color(.61,.61,.55),false)
static func _shell(h:Node3D)->void:
 for level in 3:
  var y:float=level*3.2
  for z in ([10.0] if level==0 else [-10.0,10.0]):
   var holes:Array=[]
   for x:float in [-12.5,-7.5,-2.8,2.8,7.5,12.5]:
    if level==0 and x< -10:continue
    var width:=3.1 if absf(x)<4 else 3.35
    if level==0:width=2.5 if absf(x)<4 else (2.4 if x< -6 else width)
    holes.append(Rect2(x-width*.5,1.02,width,1.23));_window(h,x,y,z,width)
   if (level==1 and z<0) or (level==0 and z>0):holes.append(Rect2(-1.1 if level==1 else -1.4,0,2.2 if level==1 else 2.8,2.35))
   if level==0:holes.append(Rect2(-14.3,0,5.3,2.65))
   _wall(h,"x",z,-15,15,y,holes,"foundation" if level==0 else "plaster")
  for side in [-1,1]:
   var holes:Array=[]
   if side>0:holes.append(Rect2(6.3,0,2.0,2.3))
   if level>0:
    for z:float in ([-7.2,0.0,7.2] if side<0 else [-6.0,2.0]):
     holes.append(Rect2(z-1.2,1.02,2.4,1.23))
     _side_window(h,side*15.0,y,z)
   _wall(h,"z",side*15.0,0 if level==0 else -10,10,y,holes,"foundation" if level==0 else "plaster")
  if level==0:
   h._box(Vector3(0,1.6,-10),Vector3(30,3.2,.28),"foundation",Color(.48,.49,.46))
   h._box(Vector3(3.2,1.6,-.2),Vector3(23.6,3.2,.28),"foundation",Color(.48,.49,.46))
   h._box(Vector3(-14.85,1.6,-2.5),Vector3(.28,3.2,5),"foundation",Color(.48,.49,.46))
   h._box(Vector3(-11.8,1.6,-4.9),Vector3(6.4,3.2,.28),"foundation",Color(.48,.49,.46))
  # Substantial trim bands and vertical framing break up the former blank slab facade.
  for z in [-10.17,10.17]:
   if level==0 and z<0:continue
   var gaps:Array[Vector2]=[]
   if level==1 and z<0:gaps.append(Vector2(-1.13,1.13))
   if level==0 and z>0:gaps.assign([Vector2(-14.3,-9.0),Vector2(-1.43,1.43)])
   var cursor:float=-15.15
   for gap:Vector2 in gaps:
    h._box(Vector3((cursor+gap.x)*.5,y+.13,z),Vector3(gap.x-cursor,.16,.16),"timber",Color(.65,.53,.39),false)
    cursor=gap.y
   h._box(Vector3((cursor+15.15)*.5,y+.13,z),Vector3(15.15-cursor,.16,.16),"timber",Color(.65,.53,.39),false)
   for x:float in [-14.7,-10,-5,5,10,14.7]:h._box(Vector3(x,y+1.65,z),Vector3(.14,2.9,.13),"timber",Color(.65,.53,.39),false)
 # Rear uphill foundation remains buried, enclosed and invisible from occupied rooms.
 for x in [-15.0,15.0]:h._box(Vector3(x,1.6,-5),Vector3(.28,3.2,10),"foundation",Color(.48,.49,.46))
 # Supported flat ceilings under two offset pitched attic roofs.
 h._box(Vector3(-5.75,9.52,0),Vector3(18.5,.16,20),"ceiling",Color(.80,.81,.75),false)
 h.solids.append(AABB(Vector3(-15,9.44,-10),Vector3(18.5,.16,20)))
 h._box(Vector3(9.25,9.35,0),Vector3(11.5,.16,20),"ceiling",Color(.80,.81,.75),false)
 h.solids.append(AABB(Vector3(3.5,9.27,-10),Vector3(11.5,.16,20)))
 h._box(Vector3(3.5,10.05,0),Vector3(.18,.9,20),"plaster",Color(.72,.72,.66),false)
 for z in [-10.0,10.0]:h._box(Vector3(-5.75,10.05,z),Vector3(18.5,.9,.28),"plaster",Color(.72,.72,.66),false)
 h._box(Vector3(-15,10.05,0),Vector3(.28,.9,20),"plaster",Color(.72,.72,.66),false)
 h._roof(-5.75,18.5,10.5,Color(.28,.34,.28))
 h._roof(9.25,11.5,9.6,Color(.28,.34,.28))
static func _side_window(h:Node3D,x:float,y:float,z:float)->void:
 h._box(Vector3(x,y+1.64,z),Vector3(.055,1.23,2.4),"glass",Color(.18,.24,.22),false)
 for dz in [-1.2,0.0,1.2]:h._box(Vector3(x,y+1.64,z+dz),Vector3(.20,1.35,.065),"trim",Color(.28,.33,.28),false)
 for dy in [1.01,2.27]:h._box(Vector3(x,y+dy,z),Vector3(.22,.075,2.54),"trim",Color(.28,.33,.28),false)
 h._box(Vector3(x+signf(x)*.07,y+.97,z),Vector3(.40,.08,2.64),"sill",Color(.61,.61,.55),false)
static func _partition(h:Node3D,axis:String,c:float,lo:float,hi:float,y:float,door:float)->void:
 _wall(h,axis,c,lo,hi,y,[Rect2(door-.8,0,1.6,2.2)],"interior")
static func _rooms(h:Node3D)->void:
 for level in 3:
  var y:float=level*3.2
  _wall(h,"z",-8.6,-4.8,4.8,y,[Rect2(2.6,0,2.0,2.35)],"interior")
  MedicalFixtures.door(h,"core_%d"%level,"z",-8.6,3.6,y,2.0,2.35,-1,true)
  MedicalFixtures.signboard(h,"STAIRS",Vector3(-8.40,y+2.65,3.6),PI*.5,Vector2(1.1,.30))
  _wall(h,"z",-14.5,-4.8,4.8,y,[Rect2(-1.2,1.02,2.4,1.23)] if level>0 else [],"interior")
  for z in [-4.8,4.8]:
   if level==0 and z>0:continue
   h._box(Vector3(-11.55,y+1.6,z),Vector3(6.1,3.2,.16),"interior",Color(.66,.69,.62))
  # A front-west store, reached from the side hall, not through a stair flight.
  if level>0:
   _partition(h,"z",-8.6,-9.8,-4.8,y,-7.2)
   MedicalFixtures.door(h,"store_%d"%level,"z",-8.6,-7.2,y,1.6,2.2,-1)
   MedicalFixtures.signboard(h,"CLEAN STORE",Vector3(-8.40,y+2.5,-7.2),PI*.5,Vector2(1.3,.30))
 var numbers:Dictionary={0:0,1:0,2:0}
 for room:Dictionary in h.room_defs:
  var r:=Rect2(room.rect[0],room.rect[1],room.rect[2],room.rect[3]);var y:=float(room.level)*3.2
  var door:=r.get_center().x;var front:float=r.position.y if int(room.side)>0 else r.end.y
  _partition(h,"x",front,r.position.x,r.end.x,y,door)
  h._box(Vector3(r.position.x,y+1.6,r.get_center().y),Vector3(.16,3.2,r.size.y),"interior",Color(.66,.69,.62))
  if r.end.x<14.7:h._box(Vector3(r.end.x,y+1.6,r.get_center().y),Vector3(.16,3.2,r.size.y),"interior",Color(.66,.69,.62))
  MedicalFixtures.door(h,str(room.id),"x",front,door,y,1.6,2.2,int(room.side))
  numbers[int(room.level)]+=1
  var number:="B%02d"%numbers[0] if int(room.level)==0 else str(int(room.level)*100+int(numbers[int(room.level)]))
  var title:String={"exam":"EXAMINATION","treatment":"TREATMENT","ward":"PATIENT ROOM","staff":"STAFF ROOM","stores":"MEDICAL STORES","plant":"PLANT ROOM","service":"SERVICE","laundry":"LAUNDRY"}.get(str(room.kind),str(room.kind).to_upper())
  MedicalFixtures.signboard(h,number+"  /  "+title,Vector3(door,y+2.53,front-float(room.side)*.20),PI if int(room.side)>0 else 0,Vector2(1.45,.32))
  for dx in [-1.65,1.65]:h._box(Vector3(door+dx,y+.95,front-float(room.side)*.13),Vector3(1.5,.12,.065),"rail",Color(.43,.50,.44),false)
 # Main-floor reception opens onto a full 3 m cross corridor and a 2.2 m side hall.
 for y:float in [3.2,6.4]:
  for x:float in [-7.4,-2,4,10]:
   h._box(Vector3(x,y+3.02,0),Vector3(1.2,.055,.4),"fixture",Color(.72,.75,.68),false)
 _partition(h,"x",4.8,-15,-8.6,0,-11.8)
 MedicalFixtures.door(h,"garage_access","x",4.8,-11.8,0,1.6,2.2,1)
 h._room_label("AMBULANCE BAY",Vector3(-11.8,2.53,4.60),PI)
static func _guard(h:Node3D,x:float,z0:float,z1:float,y0:float,y1:float)->void:
 h._block.append({"r":Rect2(x-.04,z0,.08,z1-z0),"y0":minf(y0,y1),"y1":maxf(y0,y1)+1})
 h._line_box(Vector3(x,y0+.95,z0),Vector3(x,y1+.95,z1),.045,"rail",Color(.40,.46,.42))
 h._line_box(Vector3(x,y0+.50,z0),Vector3(x,y1+.50,z1),.032,"rail",Color(.40,.46,.42))
 for i in 7:
  var u:=float(i)/6;h._box(Vector3(x,lerpf(y0,y1,u)+.48,lerpf(z0,z1,u)),Vector3(.04,.96,.04),"rail",Color(.40,.46,.42),false)
static func _stairs(h:Node3D,left:float,right:float,back:float,front:float,width:float,external:bool)->void:
 var lo:=left-width*.5-.2;var hi:=right+width*.5+.2
 for level in 3:
  var y:=float(level)*3.2;var rect:=Rect2(lo,front,hi-lo,2.0)
  if external:_surface(h,rect,y,"stairs")
  h.landings.append({"rect":rect,"height":y,"external":external})
  if external:
   _surface(h,Rect2(15.0,front,lo-15.0,2),y,"stairs")
   h._line_box(Vector3(hi,y+.98,front),Vector3(hi,y+.98,front+2),.045,"rail",Color(.40,.46,.42))
   h._block.append({"r":Rect2(hi-.04,front,.08,2),"y0":y,"y1":y+1})
 for level in 2:
  var base:=float(level)*3.2
  var landing:=Rect2(lo,back-2,hi-lo,2)
  _surface(h,landing,base+1.6,"stairs" if external else "");h.landings.append({"rect":landing,"height":base+1.6,"external":external})
  for flight in 2:
   var x:=left if flight==0 else right;var low:=base+flight*1.6;var dir:=-1 if flight==0 else 1
   var s:Dictionary={"r":Rect2(x-width*.5,back,width,front-back),"y0":low,"y1":low+1.6,"axis":"z","dir":dir,"steps":10}
   h._surf.append(s);h.stair_flights.append(s)
   for step in 10:
    var z:=front-(step+.5)*(front-back)/10 if flight==0 else back+(step+.5)*(front-back)/10
    var top:=low+(step+1)*.16
    h._box(Vector3(x,top-.08,z),Vector3(width,.16,(front-back)/10),"stairs",Color(.46,.50,.46),false)
    h.solids.append(AABB(Vector3(x-width*.5,top-.16,z-(front-back)/20),Vector3(width,.16,(front-back)/10)))
   for side in [-1,1]:
    var y0:=low+1.6 if flight==0 else low;var y1:=low if flight==0 else low+1.6
    # Steel stringers support the treads; they stay below the walking envelope.
    h._line_box(Vector3(x+side*(width*.5-.07),y0-.13,back),Vector3(x+side*(width*.5-.07),y1-.13,front),.10,"rail",Color(.40,.46,.42))
    _guard(h,x+side*(width*.5+.035),back+.35,front-.35,y0,y1)
  if external:
   h._line_box(Vector3(lo,base+2.55,back-2),Vector3(hi,base+2.55,back-2),.045,"rail",Color(.40,.46,.42))
   h._line_box(Vector3(lo,base+2.08,back-2),Vector3(hi,base+2.08,back-2),.032,"rail",Color(.40,.46,.42))
   for x:float in [lo,(lo+hi)*.5,hi]:h._box(Vector3(x,base+2.08,back-2),Vector3(.045,.96,.045),"rail",Color(.40,.46,.42),false)
   h._block.append({"r":Rect2(lo,back-2.04,hi-lo,.08),"y0":base+1.6,"y1":base+2.6})
  # Floor landings have a guard at the unused lower/upper mouth, never across a valid flight.
 for level in [0,2]:
  var x:=right if level==0 else left;var y:float=level*3.2
  h._line_box(Vector3(x-width*.5,y+1,front),Vector3(x+width*.5,y+1,front),.045,"rail",Color(.40,.46,.42))
  for edge in [-1,1]:h._box(Vector3(x+edge*width*.5,y+.5,front),Vector3(.045,1,.045),"rail",Color(.40,.46,.42),false)
  h._block.append({"r":Rect2(x-width*.5,front-.04,width,.08),"y0":y,"y1":y+1})
 if external:
  for x in [lo,hi]:
   for z in [back-1.8,front+1.8]:
    h._box(Vector3(x,2.65,z),Vector3(.11,7.1,.11),"trim",Color(.35,.40,.35))
    h._box(Vector3(x,-.78,z),Vector3(.5,.24,.5),"foundation",Color(.48,.49,.46),false)
  # The bottom landing joins the continuous service apron at the same elevation.
static func _entrances(h:Node3D)->void:
 MedicalFixtures.door(h,"main_entrance","x",-10,0,3.2,2.2,2.35,1,true)
 MedicalFixtures.door(h,"service_entrance","x",10,0,0,2.8,2.35,1,true)
 h._room_label("MAIN ENTRANCE",Vector3(0,5.88,-10.22),PI)
 for level in 3:
  MedicalFixtures.door(h,"escape_%d"%level,"z",15,7.3,level*3.2,2.0,2.3,1,true,.80)
  MedicalFixtures.signboard(h,"EXIT",Vector3(14.80,level*3.2+2.6,7.3),-PI*.5,Vector2(1.1,.30))
 for x in [-3.25,3.25]:h._box(Vector3(x,4.75,-13.4),Vector3(.18,3.1,.18),"timber",Color(.65,.53,.39))
 h._porch_roof()
 h._sign("HILLSIDE MEDICAL",Vector3(0,5.57,-14.56),PI)
 h._sign("SERVICE ENTRANCE",Vector3(0,2.75,10.22),0)
 h._box(Vector3(0,6.34,-14.44),Vector3(.9,.9,.10),"trim",Color(.29,.37,.30),false)
 h._box(Vector3(0,6.34,-14.51),Vector3(.18,.63,.06),"symbol",Color(.87,.88,.80),false)
 h._box(Vector3(0,6.34,-14.51),Vector3(.63,.18,.06),"symbol",Color(.87,.88,.80),false)
 # A closed ambulance shutter and a separate open service entrance.
 h._box(Vector3(-11.65,1.3,10.02),Vector3(5.3,2.6,.14),"trim",Color(.29,.37,.30))
 for x in [-12.8,-10.5]:h._box(Vector3(x,1.65,10.11),Vector3(1.45,.35,.06),"glass",Color(.18,.24,.22),false)
 for y in [.35,.75,1.15,2.05,2.45]:h._box(Vector3(-11.65,y,10.12),Vector3(5.2,.025,.035),"rail",Color(.40,.46,.42),false)
 for x in [-2.7,2.7]:
  h._box(Vector3(x,4.0,-12.3),Vector3(.8,.16,.5),"timber",Color(.65,.53,.39),false)
 for x in [-3.7,3.7]:h._box(Vector3(x,.5,12.2),Vector3(.10,1,.10),"trim",Color(.29,.37,.30),false)
static func _exterior(h:Node3D)->void:
 # No freestanding retaining walls: the apron is supported by its graded sub-base.
 for x in [-15.3,15.3]:
  h._box(Vector3(x,4.65,-8),Vector3(.10,2.6,.10),"trim",Color(.29,.37,.30),false)
 for x in [-11,10]:
  var ridge:float=(10.5 if x<3.5 else 9.6)+tan(.245)*10.3
  h._box(Vector3(x,ridge+.55,0),Vector3(.48,1.0,.48),"foundation",Color(.48,.49,.46),false)
  h._box(Vector3(x,ridge+1.08,0),Vector3(.65,.10,.65),"trim",Color(.29,.37,.30),false)
 # Only the existing original ambulance kit is reused here; no vehicle behavior is added.
 var ambulance:=VehicleKit.instance("ambulance")
 if ambulance!=null:h.add_child(ambulance);ambulance.position=Vector3(-11.5,0,14.5);ambulance.rotation.y=PI*.5
