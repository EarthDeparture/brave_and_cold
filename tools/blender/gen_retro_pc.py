"""Reference-led original CRT / 104-key multimedia keyboard desk set, Blender 5.2. No ripped models."""
from pathlib import Path
import bpy,math,json,hashlib,sys
ROOT=Path(__file__).resolve().parents[2];OUT=ROOT/'brave-and-cold/assets/furniture/retro_pc'
sys.path.insert(0,str(ROOT/'tools/art'));from retro_keyboard_spec import keys
for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
def mat(name,color,rough=.8,texture=None,emit=False):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=rough
 if texture:
  node=m.node_tree.nodes.new('ShaderNodeTexImage');node.image=bpy.data.images.load(str(OUT/texture),check_existing=True);m.node_tree.links.new(node.outputs['Color'],p.inputs['Base Color'])
 if emit:p.inputs['Emission Color'].default_value=(*color,1);p.inputs['Emission Strength'].default_value=.5
 return m
mats={'case':mat('AgedBeige',(.72,.71,.64)),'key':mat('KeyPlastic',(.79,.79,.72)),'ink':mat('KeyLegends',(.79,.79,.72),texture='key_legends.png'),'dark':mat('DarkRubber',(.075,.09,.085)),'blue':mat('BlueMultimedia',(.08,.22,.32)),'grille':mat('SpeakerGrille',(.20,.23,.25)),'screen':mat('CRTScreen',(.55,.70,.72),.24,'reference_photo.png',True),'badge':mat('HPBadge',(.7,.7,.65),texture='reference_photo.png'),'keyboard_badge':mat('KeyboardBrand',(.7,.7,.65),texture='keyboard_badge.png'),'led':mat('PowerLED',(.10,.6,.16),.4,emit=True)}
objects=[];shots=[]
def remember(o,material,center=None,size=None):
 o.data.materials.append(mats[material]);o['group']=material;objects.append(o)
 if center is not None:shots.append({'center':list(center),'size':list(size)})
 return o
def box(name,c,s,material='case',bevel=0):
 x,y,z=c;w,h,d=s;bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-z,y));o=bpy.context.object;o.name=name;o.scale=(w,d,h);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel:
  mod=o.modifiers.new('Rounded period plastic','BEVEL');mod.width=bevel;mod.segments=1 if name.startswith('key_') else 2;bpy.ops.object.modifier_apply(modifier=mod.name)
 return remember(o,material,c,s)
def cylinder(name,c,r,depth,material='case',axis='y',vertices=16):
 x,y,z=c;bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=r,depth=depth,location=(x,-z,y),rotation=(math.pi/2,0,0) if axis=='z' else (0,0,0));o=bpy.context.object;o.name=name
 return remember(o,material,c,(2*r,depth,2*r) if axis=='y' else (2*r,2*r,depth))
def plane(name,c,size,material,uv=None):
 x,y,z=c;w,h=size;verts=[(x-w/2,-z,y-h/2),(x+w/2,-z,y-h/2),(x+w/2,-z,y+h/2),(x-w/2,-z,y+h/2)]
 mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],[(0,1,2,3)]);o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o)
 layer=mesh.uv_layers.new()
 for loop in mesh.loops:layer.data[loop.index].uv=(uv or [(0,0),(1,0),(1,1),(0,1)])[loop.vertex_index]
 return remember(o,material)
# Deep tapered tube enclosure; front points towards local +Z.
front=[(-.245,.095,.004),(.245,.095,.004),(.245,.510,.004),(-.245,.510,.004)]
rear=[(-.153,.158,-.445),(.153,.158,-.445),(.153,.438,-.445),(-.153,.438,-.445)]
verts=[(x,-z,y) for x,y,z in front+rear];mesh=bpy.data.meshes.new('TaperedCRTCase');mesh.from_pydata(verts,[],[(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0),(4,7,6,5)]);o=bpy.data.objects.new('TaperedCRTCase',mesh);bpy.context.collection.objects.link(o);remember(o,'case')
shots.append({'center':[0,.30,-.21],'size':[.35,.285,.42]})
def rounded_loop(width,height,cy,radius,z,arched=False):
 result=[]
 for cx,yy,start in [(width/2-radius,cy+height/2-radius,0),(-width/2+radius,cy+height/2-radius,90),(-width/2+radius,cy-height/2+radius,180),(width/2-radius,cy-height/2+radius,270)]:
  for k in range(5):
   angle=math.radians(start+k*22.5);x=cx+radius*math.cos(angle);y=yy+radius*math.sin(angle)
   if arched and y>cy+height/2-radius:y+=.009*(1-(x/(width/2))**2)
   result.append((x,-z,y))
 return result
loops=[rounded_loop(.49,.415,.3025,.015,.044,True),rounded_loop(.386,.285,.305,.004,.030),rounded_loop(.49,.415,.3025,.015,-.023),rounded_loop(.386,.285,.305,.004,-.023)]
verts=sum(loops,[]);faces=[];n=len(loops[0])
for i in range(n):
 j=(i+1)%n;faces.extend([(i,j,n+j,n+i),(i,2*n+i,2*n+j,j),(n+i,n+j,3*n+j,3*n+i),(2*n+i,3*n+i,3*n+j,2*n+j)])
mesh=bpy.data.meshes.new('ContinuousMouldedBezel');mesh.from_pydata(verts,[],faces);o=bpy.data.objects.new('ContinuousMouldedBezel',mesh);bpy.context.collection.objects.link(o)
import bmesh
bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(mesh);bm.free();remember(o,'case')
for c,s in [((0,.481,.013),(.49,.062,.055)),((0,.126,.016),(.49,.067,.061)),((-.218,.303,.014),(.055,.312,.056)),((.218,.303,.014),(.055,.312,.056))]:shots.append({'center':list(c),'size':list(s)})
box('dark_screen_rebate',(0,.305,.012),(.397,.300,.018),'dark')
# Curved glass grid UV-samples the CS screenshot in the supplied photograph, without inventing a replacement frame.
verts=[];faces=[];uvs=[];nx=24;ny=18
for j in range(ny+1):
 t=j/ny
 for i in range(nx+1):
  s=i/nx;x=(s-.5)*.386;y=.305+(t-.5)*.285;z=.027+.012*(1-(2*s-1)**2)*(1-(2*t-1)**2)
  verts.append((x,-z,y))
  bx=99*(1-s)+357*s;by=350*(1-s)+355*s;tx=82*(1-s)+369*s;ty=151*(1-s)+149*s
  uvs.append(((bx*(1-t)+tx*t)/459,1-(by*(1-t)+ty*t)/668))
for j in range(ny):
 for i in range(nx):
  a=j*(nx+1)+i;faces.append((a,a+1,a+nx+2,a+nx+1))
mesh=bpy.data.meshes.new('CurvedGlass');mesh.from_pydata(verts,[],faces);layer=mesh.uv_layers.new()
for loop in mesh.loops:layer.data[loop.index].uv=uvs[loop.vertex_index]
for poly in mesh.polygons:poly.use_smooth=True
o=bpy.data.objects.new('CurvedGlass',mesh);bpy.context.collection.objects.link(o);remember(o,'screen');shots.append({'center':[0,.305,.030],'size':[.386,.285,.024]})
cylinder('swivel_base',(0,.020,-.19),.128,.040)
box('pedestal',(0,.066,-.19),(.13,.075,.13),bevel=.018)
for x in [-.09,-.055,-.020,.015]:cylinder('OSD_button',(x,.124,.051),.0048,.006,axis='z',vertices=12)
cylinder('power_button',(.174,.124,.052),.008,.007,axis='z')
cylinder('standby_led',(.198,.125,.054),.0025,.004,'led','z',8)
plane('HP_badge',(0,.480,.045),(.021,.017),'badge',[(214/459,1-122/668),(234/459,1-122/668),(234/459,1-106/668),(214/459,1-106/668)])
for side in [-1,1]:
 for row in range(8):box('side_vent',(side*.208,.25+row*.014,-.18),(.004,.003,.15),'dark')
# Chunky wired multimedia keyboard with a substantial rounded palm rest.
box('keyboard_deck',(0,.030,.224),(.500,.045,.223),bevel=.017)
box('curved_palm_rest',(0,.022,.365),(.500,.036,.112),bevel=.016)
# Sloped key well seats the raised rear keycaps; none of the controls float above the housing.
verts=[]
for x,y,z in [(-.239,.043,.126),(.244,.043,.126),(.244,.043,.288),(-.239,.043,.288),(-.239,.060,.126),(.244,.060,.126),(.244,.049,.288),(-.239,.049,.288)]:verts.append((x,-z,y))
mesh=bpy.data.meshes.new('SlopedKeyWell');mesh.from_pydata(verts,[],[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]);o=bpy.data.objects.new('SlopedKeyWell',mesh);bpy.context.collection.objects.link(o);remember(o,'case')
for x in [-.20,.20]:
 for z in [.15,.385]:cylinder('keyboard_foot',(x,.004,z),.012,.008,'dark',vertices=12)
for i,(label,x,z,w,d) in enumerate(keys()):
 y=.057+(.265-z)*.07;o=box('key_'+label,(x,y,z),(w,.012,d),'key',.0018);o['group']='keys';o.data.materials.append(mats['ink']);uv=o.data.uv_layers.active
 for poly in o.data.polygons:
  if poly.normal.z>.99:
   poly.material_index=1
   for k in poly.loop_indices:
    v=o.data.vertices[o.data.loops[k].vertex_index].co;s=v.x/w+.5;t=v.y/d+.5;uv.data[k].uv=((i%16+s)/16,1-(i//16+1-t)/8)
for i in range(9):cylinder('blue_media_button',(-.175+i*.023,.0555,.119),.0045,.008,'blue',vertices=12)
# The small printed brand plate stays a separate upward-facing surface.
bpy.ops.mesh.primitive_plane_add(size=1,location=(.172,-.145,.061));badge=bpy.context.object;badge.name='Keyboard_badge';badge.scale=(.056,.014,1);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);remember(badge,'keyboard_badge')
# Matching grey/beige desktop speakers.
for x in [-.316,.316]:
 box('speaker_body',(x,.081,-.13),(.080,.162,.112),bevel=.015)
 box('speaker_grille',(x,.098,-.070),(.060,.111,.008),'grille',.010)
 cylinder('speaker_knob',(x+.018,.023,-.066),.006,.009,axis='z',vertices=12)
 cylinder('speaker_foot',(x,.004,-.13),.030,.008,'dark')
# Rounded two-button period mouse.
bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=10,radius=1,location=(.327,-.30,.022));mouse=bpy.context.object;mouse.name='Wired_mouse';mouse.scale=(.033,.054,.022);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
for p in mouse.data.polygons:p.use_smooth=True
remember(mouse,'case',(.327,.022,.30),(.066,.044,.108));box('mouse_button_seam',(.327,.043,.275),(.0014,.001,.043),'dark')
cylinder('mouse_wheel',(.327,.045,.276),.004,.010,'dark',vertices=12)
# Floor-standing period tower, tucked between the existing desk legs.
box('tower_case',(-.25,-.489,-.13),(.18,.44,.36),bevel=.007)
for x in [-.305,-.195]:box('tower_foot',(x,-.715,-.13),(.025,.012,.22),'dark')
box('CD_ROM',(-.25,-.335,.054),(.143,.034,.009),'case',.002)
box('CD_tray_slot',(-.25,-.330,.060),(.125,.002,.002),'dark')
box('floppy_slot',(-.25,-.395,.060),(.080,.006,.003),'dark')
cylinder('tower_power',(-.25,-.448,.059),.009,.006,axis='z');cylinder('tower_LED',(-.23,-.451,.064),.002,.003,'led','z',8)
for i in range(6):box('tower_front_vent',(-.25,-.52-i*.014,.058),(.11,.003,.003),'dark')
def cable(name,points,r=.0024):
 curve=bpy.data.curves.new(name,'CURVE');curve.dimensions='3D';curve.resolution_u=8;curve.bevel_depth=r;curve.bevel_resolution=1;s=curve.splines.new('BEZIER');s.bezier_points.add(len(points)-1)
 for p,(x,y,z) in zip(s.bezier_points,points):p.co=(x,-z,y);p.handle_left_type='AUTO';p.handle_right_type='AUTO'
 o=bpy.data.objects.new(name,curve);bpy.context.collection.objects.link(o);bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');remember(bpy.context.object,'dark')
cable('keyboard_cable',[(-.15,.05,.114),(-.22,.008,.04),(-.28,.008,-.25),(-.28,.008,-.53),(-.28,-.04,-.56),(-.28,-.18,-.54),(-.25,-.48,-.305)])
cable('mouse_cable',[(.327,.02,.246),(.35,.008,.10),(.37,.008,-.22),(.37,.008,-.53),(.37,-.05,-.56),(.30,-.12,-.54),(-.20,-.46,-.31)])
cable('monitor_signal',[(0,.24,-.44),(0,.08,-.55),(0,-.07,-.56),(-.15,-.22,-.54),(-.25,-.48,-.31)],.003)
# Visible mains connection behind the desk: wall plate, two plugs and gravity-following slack.
box('duplex_wall_plate',(-.25,-.49,-.76),(.070,.112,.009),bevel=.004)
for dy in [-.025,.025]:
 for dx in [-.010,.010]:box('outlet_blade_slot',(-.25+dx,-.49+dy,-.753),(.003,.012,.002),'dark')
 box('mains_plug',(-.25,-.49+dy,-.737),(.031,.023,.032),'case',.003)
for dy in [-.047,.047]:cylinder('plate_screw',(-.25,-.49+dy,-.752),.0025,.003,'dark','z',8)
cable('tower_mains',[(-.25,-.51,-.31),(-.31,-.67,-.48),(-.31,-.67,-.66),(-.25,-.515,-.72)],.003)
cable('CRT_mains',[(.05,.20,-.44),(.06,.035,-.55),(.06,-.04,-.56),(-.08,-.33,-.65),(-.25,-.465,-.72)],.0028)
for x in [-.316,.316]:cable('speaker_wire',[(x,.07,-.184),(x,.008,-.24),(x,.008,-.53),(x,-.05,-.56),(-.25,-.45,-.31)],.0017)
# Join per-material families, retaining two key-cap surfaces for their printed legends.
groups={}
for o in objects:groups.setdefault(o['group'],[]).append(o)
for group,members in sorted(groups.items()):
 bpy.ops.object.select_all(action='DESELECT')
 for o in members:o.select_set(True)
 bpy.context.view_layer.objects.active=members[0]
 if len(members)>1:bpy.ops.object.join()
 o=bpy.context.object;o.name='Retro_'+group;bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
triangles=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type=='MESH');assert triangles<18000,triangles
blend=ROOT/'tools/blender/generated/retro_pc/retro_pc.blend';blend.parent.mkdir(parents=True,exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=str(blend))
path=OUT/'retro_pc.glb';bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_yup=True,export_materials='EXPORT',export_cameras=False,export_lights=False)
spec={'model':'res://assets/furniture/retro_pc/retro_pc.glb','size':[.77,1.24,1.20],'triangles':triangles,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'shot_boxes':shots}
manifest={'asset':'retro_pc','version':1,'generator':'tools/blender/gen_retro_pc.py','seed':28112026,'origin':'desktop plane at y=0; monitor faces +Z; tower extends .721m below desktop','variants':{'desk_set':spec},'geometry_source':'Original model made from user-supplied reference; no imported game models','screen_source':'User-supplied reference_photo.png sampled directly by UV coordinates; static CS screenshot, no live CS executable','reference_sha256':hashlib.sha256((OUT/'reference_photo.png').read_bytes()).hexdigest(),'keyboard_keys':len(keys()),'notes':'HP and Microsoft markings follow the supplied photo. Counter-Strike/Half-Life names and imagery remain their owners\' marks; wall posters use user-supplied original promotional artwork; see art_sources.json.'}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n');print('RETRO_PC_EXPORT',triangles,path.stat().st_size)
