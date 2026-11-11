"""W18 outpost blockout render (concept only; not a game asset).
blender --background --factory-startup --python tools/outpost/blockout_w18.py -- OUT_DIR
"""
import bpy, bmesh, json, math, sys, random
import numpy as np
from mathutils import Vector, Matrix
ROOT = __file__.replace('\\','/').rsplit('/tools/',1)[0]
OUT = sys.argv[sys.argv.index('--')+1]
MAP = ROOT + '/brave-and-cold/data/maps/valley_b/'
h = np.fromfile(MAP+'height.r16', dtype='<u2').reshape(2048,2048).astype(np.float32)
H = 169 + h/65535*(497.1143798828125-169)
def load_png_gray(p):
    img = bpy.data.images.load(p); w,hh = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(hh,w,4)[::-1,:,0]
    return a
can = load_png_gray(MAP+'canopy.png')*40
wat = load_png_gray(MAP+'water_mask.png')>0.5
L = json.load(open(ROOT+'/tools/outpost/layout_w18.json'))
A = np.array(L['A'],float); B = np.array(L['B'],float); u = (B-A)/np.linalg.norm(B-A); e = np.array([u[1],-u[0]])
def g(x,z): return float(H[int(np.clip(z+1024,0,2047)), int(np.clip(x+1024,0,2047))])-169
def V(x,z,y=None): return Vector((x, -z, g(x,z) if y is None else y))
def W(s,d): q = A+u*s+e*d; return q[0],q[1]
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete()
def mat(name, col, rough=.8, emit=0.0):
    m = bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough
    if emit>0: b.inputs['Emission Color'].default_value=(*col,1); b.inputs['Emission Strength'].default_value=emit
    return m
M = {k:mat(k,c) for k,c in {'snow':(.82,.85,.9),'tree':(.06,.11,.08),'treesnow':(.75,.8,.85),'runway':(.55,.57,.6),'metal':(.32,.35,.38),'wood':(.30,.21,.13),'olive':(.25,.28,.18),'tent':(.62,.63,.55),'glass':(.25,.4,.5),'red':(.6,.08,.06),'dome':(.9,.9,.88),'fuel':(.42,.40,.26),'water':(.45,.55,.62),'track':(.6,.56,.5),'fence':(.2,.2,.2)}.items()}
M['light']=mat('light',(1,.2,.1),emit=8)
def obj_from_bm(bm,name,m):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); o.data.materials.append(m); return o
# terrain
X0,X1,Z0,Z1,S = -1010,-140,-1015,-440,4
bm=bmesh.new(); xs=list(range(X0,X1+1,S)); zs=list(range(Z0,Z1+1,S)); grid=[]
cleared=[]
RAD=np.array(L['radar']['pos'],float)
def sd(x,z):
    r=np.array([x,z])-A; return r@u, r@e
# strip graded to a straight profile; compound pad graded to one level
_ss=np.linspace(0,420,43); _sy=[g(*(A+u*t)) for t in _ss]; _ka,_kb=np.polyfit(_ss,_sy,1)
PAD_Y=float(np.median([g(*(A+u*s_+e*d_)) for s_ in range(110,370,10) for d_ in range(25,120,10)]))
def in_clear(x,z):
    s,d=sd(x,z)
    if -15<=s<=440 and -26<=d<=26: return True
    if 100<=s<=380 and 18<=d<=140: return True
    if np.hypot(x-RAD[0],z-RAD[1])<70: return True
    if np.hypot(x+580,z+700)<40: return True   # overlook post on the track down from the radar
    if -140<=x<=-60 and False: return True
    return False
def graded(x,z):
    s,d=sd(x,z); y=g(x,z)
    if -15<=s<=440 and -30<=d<=30:
        k=min(1.0,max(0.0,(30-abs(d))/6)); y=y*(1-k)+(_ka*min(max(s,0),420)+_kb)*k
    elif 100<=s<=380 and 18<=d<=140:
        y=min(y,PAD_Y+0.0) if y-PAD_Y<3 else y
    return y
for z in zs:
    row=[]
    for x in xs:
        row.append(bm.verts.new((x,-z,graded(x,z))))
    grid.append(row)
for i in range(len(zs)-1):
    for j in range(len(xs)-1):
        bm.faces.new((grid[i][j],grid[i][j+1],grid[i+1][j+1],grid[i+1][j]))
ter=obj_from_bm(bm,'terrain',M['snow'])
for p in ter.data.polygons: p.use_smooth=True
# water patches
bm=bmesh.new()
for z in range(Z0,Z1,8):
    for x in range(X0,X1,8):
        if wat[z+1024,x+1024]:
            y=g(x,z)+0.3; vs=[bm.verts.new((x+a,-(z+b),y)) for a,b in ((0,0),(8,0),(8,8),(0,8))]; bm.faces.new(vs)
obj_from_bm(bm,'water',M['water'])
# trees (cones) from canopy
rng=random.Random(4)
bm=bmesh.new(); bm2=bmesh.new()
for z in range(Z0,Z1,7):
    for x in range(X0,X1,7):
        c=can[z+1024,x+1024]
        if c<7 or wat[z+1024,x+1024]: continue
        xx=x+rng.uniform(-3,3); zz=z+rng.uniform(-3,3)
        if in_clear(xx,zz): continue
        if rng.random()>0.75: continue
        hgt=min(c,26)*rng.uniform(.8,1.1); r=hgt*0.2; base=g(xx,zz)
        ret=bmesh.ops.create_cone(bm,cap_ends=True,segments=6,radius1=r,radius2=0,depth=hgt)
        for v in ret['verts']: v.co+=Vector((xx,-zz,base+hgt/2))
        ret=bmesh.ops.create_cone(bm2,cap_ends=True,segments=6,radius1=r*.55,radius2=0,depth=hgt*.35)
        for v in ret['verts']: v.co+=Vector((xx,-zz,base+hgt*.82))
obj_from_bm(bm,'trees',M['tree']); obj_from_bm(bm2,'treesnow',M['treesnow'])
def box(cx,cz,w,d,hh,m,yaw,name,y0=None):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1)
    for v in bm.verts: v.co=Vector((v.co.x*w,v.co.y*d,v.co.z*hh+hh/2))
    o=obj_from_bm(bm,name,m); o.location=(cx,-cz,(graded(cx,cz) if y0 is None else y0)); o.rotation_euler=(0,0,yaw); return o
yaw=math.atan2(-u[1],u[0])   # Blender rotation for local +x along the strip
def item_box(it,m,hh=None,pad=0.0):
    s0,s1=it['s'];d0,d1=it['d']; cx,cz=W((s0+s1)/2,(d0+d1)/2)
    return box(cx,cz,(s1-s0),(d1-d0),hh or it['h'],m,yaw,it['id'])
items={it['id']:it for it in L['items']}
# strip + apron as thin slabs
for k,m in (('runway','runway'),('apron','track')):
    it=items[k]; s0,s1=it['s'];d0,d1=it['d']; cx,cz=W((s0+s1)/2,(d0+d1)/2)
    if k=='runway':
        bm=bmesh.new()
        for (sa,sb) in [(t,t+10) for t in range(0,420,10)]:
            vs=[bm.verts.new(Vector((*(A+u*s_+e*d_)*np.array([1,-1]),_ka*s_+_kb+.12))) for s_,d_ in ((sa,d0),(sb,d0),(sb,d1),(sa,d1))]
            bm.faces.new(vs)
        obj_from_bm(bm,'runway',M[m])
    else:
        box(cx,cz,s1-s0,d1-d0,.3,M[m],yaw,k,y0=PAD_Y-.18)
# hangar: half cylinder along d
it=items['hangar']; s0,s1=it['s'];d0,d1=it['d']; cx,cz=W((s0+s1)/2,(d0+d1)/2)
bm=bmesh.new(); ret=bmesh.ops.create_cone(bm,cap_ends=True,segments=24,radius1=(s1-s0)/2,radius2=(s1-s0)/2,depth=(d1-d0))
bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.x<-0.01],context='VERTS')
for v in bm.verts: v.co=Vector((v.co.y, v.co.z, v.co.x*9/((s1-s0)/2)))
o=obj_from_bm(bm,'hangar',M['metal']); o.location=(cx,-cz,graded(cx,cz)); o.rotation_euler=(0,0,yaw)
for k,m in (('hq','olive'),('garage','olive'),('gen','olive'),('bar1','wood'),('bar2','wood'),('mess','wood'),('gate','olive')):
    item_box(items[k],M[m])
for k in ('med1','med2','med3'):
    it=items[k]; s0,s1=it['s'];d0,d1=it['d']; cx,cz=W((s0+s1)/2,(d0+d1)/2)
    bm=bmesh.new(); ret=bmesh.ops.create_cone(bm,cap_ends=True,segments=3,radius1=(d1-d0)/2*1.15,radius2=(d1-d0)/2*1.15,depth=(s1-s0))
    for v in bm.verts: v.co=Vector((v.co.z, v.co.y, v.co.x*.55+it['h']*.35))
    o=obj_from_bm(bm,k,M['tent']); o.location=(cx,-cz,graded(cx,cz)); o.rotation_euler=(0,0,yaw)
    if k!='med3':
        c=box(cx,cz,3,3,.2,M['red'],yaw,k+'x',y0=graded(cx,cz)+it['h']*.98)
# ATC: base + glass cab + roof
it=items['atc']; s0,s1=it['s'];d0,d1=it['d']; cx,cz=W((s0+s1)/2,(d0+d1)/2); y=graded(cx,cz)
box(cx,cz,5,5,8,M['wood'],yaw,'atc_base',y0=y); box(cx,cz,6.5,6.5,2.6,M['glass'],yaw,'atc_cab',y0=y+8); box(cx,cz,7.4,7.4,.4,M['metal'],yaw,'atc_roof',y0=y+10.6)
# fuel tanks
it=items['fuel']; s0,s1=it['s'];d0,d1=it['d']
for kk,dd in enumerate((d0+5,d0+12,d0+19)):
    cx,cz=W((s0+s1)/2,dd); bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=16,radius1=1.6,radius2=1.6,depth=12)
    o=obj_from_bm(bm,'tank%d'%kk,M['fuel']); o.location=(cx,-cz,graded(cx,cz)+1.8); o.rotation_euler=(0,math.pi/2,yaw)
# helipad
it=items['helipad']; cx,cz=W(sum(it['s'])/2,sum(it['d'])/2); bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=32,radius1=12,radius2=12,depth=.3)
o=obj_from_bm(bm,'helipad',M['runway']); o.location=(cx,-cz,graded(cx,cz)+.05)
# fence posts
fence=[(108,22),(376,22),(376,90),(330,136),(108,136),(108,22)]
bm=bmesh.new()
for (sa,da),(sb,db) in zip(fence[:-1],fence[1:]):
    n=int(math.hypot(sb-sa,db-da)/3)
    for k in range(n):
        x,z=W(sa+(sb-sa)*k/n,da+(db-da)*k/n); ret=bmesh.ops.create_cube(bm,size=1)
        for v in ret['verts']: v.co=Vector((v.co.x*.12+x,v.co.y*.12-z,v.co.z*2.4+1.2+g(x,z)))
    for t in (.9,2.2):
        x0,z0=W(sa,da);x1,z1=W(sb,db); ln=math.hypot(x1-x0,z1-z0); ret=bmesh.ops.create_cube(bm,size=1)
        mid=Vector(((x0+x1)/2,-(z0+z1)/2,(g(x0,z0)+g(x1,z1))/2+t)); ang=math.atan2(-(z1-z0),x1-x0)
        for v in ret['verts']:
            p=Vector((v.co.x*ln,v.co.y*.05,v.co.z*.05)); p.rotate(Matrix.Rotation(ang,3,'Z')); v.co=p+mid
obj_from_bm(bm,'fence',M['fence'])
# wreck: fuselage + wing, nose down
it=items['wreck']; cx,cz=W(sum(it['s'])/2,sum(it['d'])/2); y=graded(cx,cz)
bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=10,radius1=1.1,radius2=.5,depth=13)
o=obj_from_bm(bm,'wreck_fus',M['red']); o.location=(cx,-cz,y+1.2); o.rotation_euler=(math.radians(80),0,yaw+.6)
box(cx,cz,3,15,.3,M['red'],yaw+.6+math.pi/2,'wreck_wing',y0=y+1.6)
# vehicles
for k in ('grader','convoy'):
    item_box(items[k],M['olive'],hh=3)
# tracks
def ribbon(pts,w,m,name,dy=.25):
    bm=bmesh.new(); prev=None
    for a,b in zip(pts[:-1],pts[1:]):
        n=max(1,int(math.hypot(b[0]-a[0],b[1]-a[1])/4))
        for k in range(n):
            x0=a[0]+(b[0]-a[0])*k/n; z0=a[1]+(b[1]-a[1])*k/n; x1=a[0]+(b[0]-a[0])*(k+1)/n; z1=a[1]+(b[1]-a[1])*(k+1)/n
            dx,dz=x1-x0,z1-z0; l=math.hypot(dx,dz); nx,nz=-dz/l*w/2,dx/l*w/2
            vs=[bm.verts.new((x0+nx,-(z0+nz),g(x0+nx,z0+nz)+dy)),bm.verts.new((x0-nx,-(z0-nz),g(x0-nx,z0-nz)+dy)),bm.verts.new((x1-nx,-(z1-nz),g(x1-nx,z1-nz)+dy)),bm.verts.new((x1+nx,-(z1+nz),g(x1+nx,z1+nz)+dy))]
            bm.faces.new(vs)
    return obj_from_bm(bm,name,m)
ribbon([p for p in L['track_hamlet'] if p[1]<-440],5,M['track'],'track_h')
ribbon(L['track_radar'],4,M['track'],'track_r')
bx=L['bridge']; box(bx[0][0],(bx[0][1]+bx[1][1])/2,5,abs(bx[1][1]-bx[0][1]),1.2,M['wood'],0,'bridge',y0=g(bx[0][0],bx[0][1])+.3)
# radar station
rx,rz=L['radar']['pos']; ry=g(rx,rz)
box(rx,rz,8,8,6,M['olive'],0,'radar_base',y0=ry)
bpy.ops.mesh.primitive_uv_sphere_add(radius=6,location=(rx,-rz,ry+10)); o=bpy.context.object; o.data.materials.append(M['dome'])
bpy.ops.mesh.primitive_cylinder_add(radius=.35,depth=40,location=(rx+18,-rz,ry+20)); bpy.context.object.data.materials.append(M['metal'])
bpy.ops.mesh.primitive_uv_sphere_add(radius=.6,location=(rx+18,-rz,ry+40.5)); bpy.context.object.data.materials.append(M['light'])
box(rx-12,rz+6,6,4,3,M['wood'],0,'radar_hut',y0=g(rx-12,rz+6))
# light + world
bpy.ops.object.light_add(type='SUN',location=(0,0,500)); sun=bpy.context.object; sun.data.energy=3.2; sun.rotation_euler=(math.radians(55),0,math.radians(-140)); sun.data.angle=math.radians(3)
w=bpy.data.worlds.new('w'); bpy.context.scene.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs['Color'].default_value=(.55,.62,.72,1); w.node_tree.nodes['Background'].inputs['Strength'].default_value=0.9
sc=bpy.context.scene; sc.render.resolution_x=1600; sc.render.resolution_y=900
try: sc.render.engine='BLENDER_EEVEE_NEXT'
except: sc.render.engine='BLENDER_EEVEE'
sc.view_settings.view_transform='AgX' if 'AgX' in [x.identifier for x in sc.view_settings.bl_rna.properties['view_transform'].enum_items] else 'Filmic'
def cam(name,eye,target,lens=35):
    c=bpy.data.cameras.new(name); c.lens=lens; c.clip_end=5000; o=bpy.data.objects.new(name,c); bpy.context.collection.objects.link(o)
    o.location=eye; d=(Vector(target)-Vector(eye)); o.rotation_euler=d.to_track_quat('-Z','Y').to_euler(); return o
cx,cz=W(260,70); tgt=(cx,-cz,graded(cx,cz))
views={
 'w18_blockout_overlook': cam('c1',(-580,700,g(-580,-700)+1.7),(cx-30,-cz-10,graded(cx,cz)+2),40),
 'w18_blockout_aerial': cam('c2',(-560,560,320),(cx-40,-cz,graded(cx,cz)),30),
 'w18_blockout_ground': cam('c3',(W(430,-8)[0],-W(430,-8)[1],g(*W(430,-8))+1.7),(W(250,60)[0],-W(250,60)[1],g(*W(250,60))+3),28),
}
from bpy_extras.object_utils import world_to_camera_view
lab={}
for it in L['items']:
    s0,s1=it['s'];d0,d1=it['d']; x,z=W((s0+s1)/2,(d0+d1)/2); lab[it['id']]=(it['label'] or it['id'], Vector((x,-z,graded(x,z)+it['h']+3)))
lab['radar']=('Ridge radar + 40 m mast',Vector((RAD[0],-RAD[1],g(*RAD)+22)))
lab['bridge']=('Bailey bridge',Vector((L['bridge'][0][0],-(L['bridge'][0][1]+L['bridge'][1][1])/2,g(L['bridge'][0][0],L['bridge'][0][1])+3)))
proj={}
for name,c in views.items():
    sc.camera=c; sc.render.filepath=OUT+'/'+name+'.png'; bpy.ops.render.render(write_still=True); print('RENDER',name)
    pp={}
    for k,(t,v) in lab.items():
        co=world_to_camera_view(sc,c,v)
        if 0<co.x<1 and 0<co.y<1 and co.z>0: pp[k]=(t,co.x*1600,(1-co.y)*900,co.z)
    proj[name]=pp
json.dump(proj,open(OUT+'/w18_blockout_labels.json','w'))
