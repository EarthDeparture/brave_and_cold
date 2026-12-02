"""One original reusable industrial fixture. Blender 5.2; mount origin at ceiling/wall plane, Y up in GLB."""
from pathlib import Path
import bpy, math, json, hashlib
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'brave-and-cold/assets/furniture/bulkhead_strip';OUT.mkdir(parents=True,exist_ok=True)
for o in list(bpy.data.objects):bpy.data.objects.remove(o,do_unlink=True)
def material(name,color,metal=0,emission=False):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1);p.inputs['Roughness'].default_value=.84;p.inputs['Metallic'].default_value=metal
 if name in ['PaintedHousing','GuardSteel']:
  tex=m.node_tree.nodes.new('ShaderNodeTexImage');tex.image=bpy.data.images.load(str(ROOT/'brave-and-cold/assets/furniture/utility_table/table_steel.png'),check_existing=True)
  m.node_tree.links.new(tex.outputs['Color'],p.inputs['Base Color'])
 if emission:p.inputs['Emission Color'].default_value=(.82,.77,.59,1);p.inputs['Emission Strength'].default_value=.65
 return m
mats={'housing':material('PaintedHousing',(.25,.31,.27),.12),'steel':material('GuardSteel',(.35,.39,.35),.25),'seal':material('Seal',(.065,.08,.075)),'lens':material('FrostedLens',(.78,.76,.63),emission=True)}
parts=[]
def box(name,c,s,mat,bevel=0):
 x,y,z=c;w,h,d=s;bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-z,y));o=bpy.context.object;o.name=name;o.scale=(w,d,h);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(mats[mat])
 if bevel:
  mod=o.modifiers.new('Restrained worn edge','BEVEL');mod.width=bevel;mod.segments=1;bpy.ops.object.modifier_apply(modifier=mod.name)
 parts.append({'object':o,'material':mat,'center':c,'size':s})
box('cast_housing',(0,-.040,0),(1.20,.065,.22),'housing',.007)
for x in [-.585,.585]:box('end_cap',(x,-.057,0),(.06,.09,.24),'housing',.005)
for x in [-.39,.39]:box('mounting_foot',(x,-.008,0),(.12,.016,.18),'steel')
box('continuous_gasket',(0,-.077,0),(1.09,.014,.184),'seal')
box('frosted_diffuser',(0,-.101,0),(1.07,.035,.164),'lens',.004)
for z in [-.108,.108]:box('long_guard_rail',(0,-.139,z),(1.15,.014,.014),'steel',.003)
for x in [-.43,0,.43]:box('guard_crossbar',(x,-.139,0),(.014,.014,.23),'steel',.003)
for x in [-.56,.56]:
 for z in [-.084,.084]:box('fastener',(x,-.105,z),(.017,.009,.017),'steel',.003)
for x in [-.48,-.24,0,.24,.48]:box('lens_prism',(x,-.120,0),(.009,.003,.15),'lens')
shots=[{'center':p['center'],'size':p['size']} for p in parts]
for mat in mats:
 group=[p['object'] for p in parts if p['material']==mat]
 bpy.ops.object.select_all(action='DESELECT')
 for o in group:o.select_set(True)
 bpy.context.view_layer.objects.active=group[0];bpy.ops.object.join();bpy.context.object.name=mats[mat].name
 # Stable mount origin makes instancing and rotations agree with manifest boxes.
 bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
tris=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type=='MESH')
assert tris<=1600,tris
blend=ROOT/'tools/blender/generated/bulkhead_strip/bulkhead_strip.blend';blend.parent.mkdir(parents=True,exist_ok=True);bpy.ops.wm.save_as_mainfile(filepath=str(blend))
path=OUT/'bulkhead_strip.glb'
bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_yup=True,export_materials='EXPORT',export_normals=True,export_texcoords=True,export_cameras=False,export_lights=False)
manifest={'asset':'bulkhead_strip','version':1,'license':'original project-authored geometry; existing project-owned utility-table steel texture','generator':'tools/blender/gen_bunker_bulkhead_light.py','seed':28112026,'origin':'mounting plane centre; extends downward in local Y','size':[1.20,.146,.24],'triangles':tris,'surfaces':4,'model':'res://assets/furniture/bulkhead_strip/bulkhead_strip.glb','shot_boxes':shots,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'source_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'brief':'Sealed olive cast-steel industrial strip; gasket, frosted warm-white diffuser, protective guard, end caps and mounting feet. Reusable on ceilings or walls. No paid generation.'}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('BULKHEAD_STRIP',tris,path.stat().st_size)
