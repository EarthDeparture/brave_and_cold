class_name MedicalFixtures
extends RefCounted
## Static, held-open hospital doors and surface-mounted signs. All dimensions are metres.
const FONT=preload("res://assets/fonts/Barlow_Semi_Condensed/BarlowSemiCondensed-SemiBold.ttf")
static func point(axis:String,c:float,u:float,y:float,n:float)->Vector3:
 return Vector3(u,y,c+n) if axis=="x" else Vector3(c+n,y,u)
static func part(h:Node3D,axis:String,c:float,u:float,y:float,n:float,size:Vector3,key:String,solid:=false)->void:
 h._box(point(axis,c,u,y,n),size if axis=="x" else Vector3(size.z,size.y,size.x),key,Color.WHITE,solid)
static func door(h:Node3D,id:String,axis:String,c:float,u:float,y:float,width:float,height:float,into:int,exterior:=false,left_span:float=-1)->void:
 # A rebated three-piece frame, not trim floating beside an unfinished opening.
 for edge in [-1,1]:
  part(h,axis,c,u+edge*(width*.5+.035),y+height*.5,0,Vector3(.07,height,.34),"door_enamel",true)
  part(h,axis,c,u+edge*(width*.5-.012),y+height*.5,into*.075,Vector3(.025,height,.035),"door_gasket")
 part(h,axis,c,u,y+height+.035,0,Vector3(width+.14,.07,.34),"door_enamel",true)
 part(h,axis,c,u,y+.012,0,Vector3(width,.024,.28),"door_metal")
 var leaf_height:=height-.055
 # Clinical pairs have a wide active leaf and narrow stretcher-access leaf.
 var active:=width*.5-.025 if exterior else minf(1.05,width-.47-.05)
 if left_span>0:active=left_span
 var passive:=width-.05-active
 var leaves:Array[Dictionary]=[]
 var moving:Node3D=null
 if id in ["main_entrance","service_entrance","escape_0","escape_1","escape_2"]:
  moving=MedicalDoor.new();h.add_child(moving);moving.configure(h,id,axis,point(axis,c,u,y,0),width,height,into);h.exterior_doors[id]=moving
 for index in 2:
  var edge:float=-1 if index==0 else 1
  var span:float=active if index==0 else passive
  var hinge:=u+edge*(width*.5-.025)
  var normal:=into*(span*.5+.025)
  # At ninety degrees, local U is thickness and local N is leaf width.
  var pane_width:=span*.60 if exterior else minf(.22,span-.16)
  var pane_height:=1.04 if exterior else .50
  var pane_y:=1.49 if exterior else 1.57
  var edge_width:float=(span-pane_width)*.5
  var bottom:float=pane_y-pane_height*.5
  var top:float=pane_y+pane_height*.5
  var first_child:int=h.get_child_count();var first_solid:int=h.solids.size();var first_block:int=h._block.size()
  for offset in [-1,1]:
   part(h,axis,c,hinge,y+.035+leaf_height*.5,normal+offset*(span+pane_width)*.25,Vector3(.048,leaf_height,edge_width),"door_leaf",true)
  part(h,axis,c,hinge,y+.035+bottom*.5,normal,Vector3(.048,bottom,pane_width),"door_leaf",true)
  part(h,axis,c,hinge,y+.035+(top+leaf_height)*.5,normal,Vector3(.048,leaf_height-top,pane_width),"door_leaf",true)
  part(h,axis,c,hinge,y+.035+pane_y,normal,Vector3(.012,pane_height,pane_width),"door_glass")
  for face in [-1,1]:
   # Vision-panel beads and metal protection are present on both faces.
   for offset in [-1,1]:
    part(h,axis,c,hinge+face*.028,y+.035+pane_y,normal+offset*pane_width*.5,Vector3(.013,pane_height+.035,.022),"door_enamel")
   for v in [bottom,top]:part(h,axis,c,hinge+face*.028,y+.035+v,normal,Vector3(.013,.022,pane_width+.035),"door_enamel")
   part(h,axis,c,hinge+face*.029,y+.23,normal,Vector3(.012,.32,span-.08),"door_metal")
   var latch:=into*(span-.12)
   part(h,axis,c,hinge+face*.034,y+1.04,latch,Vector3(.017,.24,.065),"door_metal")
   part(h,axis,c,hinge+face*.07,y+1.04,latch-into*.045,Vector3(.065,.022,.12),"door_metal")
  if moving!=null:
   var meshes:Array[MeshInstance3D]=[]
   for child_index in range(first_child,h.get_child_count()):meshes.append(h.get_child(child_index))
   var boxes:Array[AABB]=[];boxes.assign(h.solids.slice(first_solid))
   h.solids.resize(first_solid);h._block.resize(first_block)
   moving.add_leaf(point(axis,c,hinge,y,0),span,leaf_height,edge*into*(1 if axis=="z" else -1)*PI*.5,meshes,boxes)
  for v in [.25,1.04,leaf_height-.20]:part(h,axis,c,hinge,y+v,0,Vector3(.075,.11,.075),"door_metal")
  # A floor-mounted catch explains why the doors remain open during this pass.
  part(h,axis,c,hinge-edge*.06,y+.035,into*(span-.13),Vector3(.07,.07,.07),"door_gasket")
  leaves.append({"hinge":point(axis,c,hinge,y,0),"span":span,"height":leaf_height})
 if moving!=null:moving.finish()
 h.door_fixtures.append({"id":id,"axis":axis,"center":point(axis,c,u,y,0),"width":width,"height":height,"leaves":leaves,"into":into,"held_open":moving==null})

static func signboard(h:Node3D,text:String,at:Vector3,yaw:float,size:Vector2,exterior:=false,subtitle:="")->void:
 var basis:=Basis(Vector3.UP,yaw)
 var normal:=basis.z;var right:=basis.x
 var exit_sign:=text=="EXIT"
 var board:MeshInstance3D=h._box(at,Vector3(size.x,size.y,.025),"sign_frame",Color.WHITE,false)
 board.rotation.y=yaw
 var face:MeshInstance3D=h._box(at+normal*.017,Vector3(size.x-.024,size.y-.024,.012),"sign_green" if exit_sign else "sign_face",Color.WHITE,false);face.rotation.y=yaw
 var stripe:MeshInstance3D=h._box(at+normal*.025-right*(size.x*.5-.045),Vector3(.035,size.y-.045,.007),"sign_green",Color.WHITE,false);stripe.rotation.y=yaw
 for x in [-1,1]:
  for v in [-1,1]:
   var screw:MeshInstance3D=h._box(at+right*x*(size.x*.5-.026)+Vector3.UP*v*(size.y*.5-.026)+normal*.026,Vector3(.009,.009,.005),"door_metal",Color.WHITE,false);screw.rotation.y=yaw
 var text_height:=size.y*.43 if subtitle!="" else size.y*(.90 if exterior else .55)
 var offset:=size.y*.15 if subtitle!="" else 0.0
 _lettering(h,text,at+normal*.028+Vector3.UP*offset,yaw,size.x-.18,text_height,Color(.90,.92,.84) if exit_sign else Color(.12,.20,.17))
 if subtitle!="":_lettering(h,subtitle,at+normal*.028-Vector3.UP*size.y*.23,yaw,size.x-.18,size.y*.22)
 h.sign_fixtures.append({"text":text,"subtitle":subtitle,"position":at,"size":size,"normal":normal,"exterior":exterior})
static func _lettering(h:Node3D,text:String,at:Vector3,yaw:float,width:float,height:float,color:=Color(.12,.20,.17))->void:
 var label:=Label3D.new();label.text=text;label.font=FONT;label.font_size=64;label.outline_size=0
 var measured:=FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,64).x
 label.pixel_size=minf(height/FONT.get_height(64),width/maxf(measured,1))
 label.double_sided=false;label.shaded=true;label.no_depth_test=false;label.fixed_size=false
 label.modulate=color;label.position=at;label.rotation.y=yaw;label.visibility_range_end=90
 label.set_meta("medical_sign_text",true);h.add_child(label)
