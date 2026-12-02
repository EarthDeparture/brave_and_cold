"""Approved reusable utility tables. Blender 5.2, original project-authored.
blender -b --factory-startup -t 4 --python tools/blender/gen_utility_table.py
"""
import sys,json,math,hashlib
from pathlib import Path
import bpy
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/art'))
from utility_table_spec import VARIANTS,parts
OUT=ROOT/'brave-and-cold/assets/furniture/utility_table';OUT.mkdir(parents=True,exist_ok=True)
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def material(kind):
    mat=bpy.data.materials.new('TableWood' if kind=='wood' else 'TableSteel');mat.use_nodes=True
    nodes=mat.node_tree.nodes;bsdf=nodes.get('Principled BSDF');bsdf.inputs['Roughness'].default_value=.88;bsdf.inputs['Metallic'].default_value=0 if kind=='wood' else .05
    image=nodes.new('ShaderNodeTexImage');image.image=bpy.data.images.load(str(OUT/('table_wood.png' if kind=='wood' else 'table_steel.png')),check_existing=True)
    mat.node_tree.links.new(image.outputs['Color'],bsdf.inputs['Base Color']);return mat
mats={kind:material(kind) for kind in ['wood','steel']}
variants={}
for name,size in VARIANTS.items():
    for obj in list(bpy.context.scene.objects):bpy.data.objects.remove(obj,do_unlink=True)
    specs=parts(size);objects=[]
    for i,part in enumerate(specs):
        x,y,z=part['center'];w,h,d=part['size']
        if part['shape']=='bolt':
            bpy.ops.mesh.primitive_cylinder_add(vertices=8,radius=w/2,depth=d,location=(x,-z,y),rotation=(math.pi/2,0,0))
        else:
            bpy.ops.mesh.primitive_cube_add(size=1,location=(x,-z,y));bpy.context.object.scale=(w,d,h)
        obj=bpy.context.object;obj.name=part['name']+'_'+str(i)
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        obj.data.materials.append(mats[part['material']])
        if part['material']=='wood':
            uv=obj.data.uv_layers.active
            for loop in obj.data.loops:
                v=obj.data.vertices[loop.vertex_index].co;uv.data[loop.index].uv=(v.x/size[0]+.5,-v.y/size[2]+.5)
            bevel=obj.modifiers.new('Soft worn tabletop edges','BEVEL');bevel.width=.008;bevel.segments=1
            bpy.ops.object.modifier_apply(modifier=bevel.name)
        objects.append(obj)
    # Two surfaces per asset; reusable instances share these meshes/materials in Godot.
    for kind in ['wood','steel']:
        bpy.ops.object.select_all(action='DESELECT');group=[o for o,p in zip(objects,specs) if p['material']==kind]
        for obj in group:obj.select_set(True)
        bpy.context.view_layer.objects.active=group[0];bpy.ops.object.join();bpy.context.object.name='TableWood' if kind=='wood' else 'TableSteel'
    triangles=sum(sum(len(poly.vertices)-2 for poly in o.data.polygons) for o in bpy.context.scene.objects if o.type=='MESH')
    assert triangles<=650,(name,triangles)
    path=OUT/('utility_table_'+name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_yup=True,export_materials='EXPORT',export_normals=True,export_texcoords=True,export_cameras=False,export_lights=False)
    variants[name]={'model':'res://assets/furniture/utility_table/'+path.name,'size':list(size),'triangles':triangles,'sha256':sha(path),'shot_boxes':[{'center':p['center'],'size':p['size']} for p in specs]}
    print('UTILITY_TABLE_EXPORT',name,triangles,path.stat().st_size)
manifest={'asset':'utility_table','license':'original project-authored','seed':20261129,'generator':'tools/blender/gen_utility_table.py','geometry_spec':'tools/art/utility_table_spec.py','texture_generator':'tools/art/gen_utility_table_textures.py','reference':'docs/concepts/barracks-card-table-approved.png','brief':'Approved wood-top olive steel four-leg utility table, shallow apron, low end braces, restrained wear. No solid side panels or closed storage.','budget_triangles':650,'variants':variants,'sources':{str(p.relative_to(ROOT)).replace('\\','/'):sha(p) for p in [Path(__file__),ROOT/'tools/art/utility_table_spec.py',ROOT/'tools/art/gen_utility_table_textures.py',OUT/'table_wood.png',OUT/'table_steel.png']}}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
