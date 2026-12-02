import bpy, math, os
from mathutils import Vector

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../assets/furniture/bunker_galley.glb"))
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)

def material(name, color, metallic=0.0, roughness=.78):
    m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF'); bs.inputs['Base Color'].default_value=(*color,1)
    bs.inputs['Metallic'].default_value=metallic; bs.inputs['Roughness'].default_value=roughness
    return m

olive=material('Aged olive enamel',(.16,.20,.18),.42,.68)
steel=material('Brushed stainless',(.38,.43,.42),.72,.43)
dark=material('Dark steel and rubber',(.07,.09,.085),.35,.76)
ceramic=material('Worn pale ceramic',(.56,.55,.48),.08,.74)
brass=material('Dull brass fittings',(.40,.31,.16),.66,.49)

def cube(name, loc, dims, mat, bevel=.025):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o=bpy.context.object; o.name=name
    o.dimensions=dims; bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); o.data.materials.append(mat)
    if bevel:
        mod=o.modifiers.new('Soft worn edges','BEVEL'); mod.width=bevel; mod.segments=2
        mod2=o.modifiers.new('Weighted corner normals','WEIGHTED_NORMAL'); mod2.keep_sharp=True
        bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier=mod.name); bpy.ops.object.modifier_apply(modifier=mod2.name)
    return o

def cyl(name, loc, radius, depth, mat, axis='Z', vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc); o=bpy.context.object; o.name=name
    if axis=='Y': o.rotation_euler[0]=math.pi/2
    elif axis=='X': o.rotation_euler[1]=math.pi/2
    o.data.materials.append(mat); bevel=o.modifiers.new('Rounded edges','BEVEL'); bevel.width=.008; bevel.segments=2
    bpy.context.view_layer.objects.active=o; bpy.ops.object.modifier_apply(modifier=bevel.name)
    return o

def torus(name, loc, major, minor, mat, rot=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=24, minor_segments=8, location=loc)
    o=bpy.context.object; o.name=name; o.data.materials.append(mat)
    if rot: o.rotation_euler=rot
    return o

# A narrow institutional galley fits against the B2 west wall. Blender Z is up,
# Y maps to the game's bunker-local Z axis, and the working face points +X.
objects=[]
objects.append(cube('Recessed plinth', (0,0,.10),(.80,2.28,.20),dark,.035))
objects.append(cube('Olive enamel cabinet carcass',(0,0,.52),(.82,2.34,.72),olive,.035))
objects.append(cube('Continuous stainless worktop',(0,0,.91),(.92,2.43,.095),steel,.035))
objects.append(cube('Rear upstand',(-.39,0,1.02),(.10,2.39,.16),steel,.018))
# Three individually framed, inset doors with simple pull handles. Front is +X.
for i,y in enumerate([-.76,0,.76]):
    objects.append(cube('Inset cabinet door %d'%i,(.426,y,.51),(.035,.68,.61),olive,.028))
    objects.append(cube('Door inset panel %d'%i,(.447,y,.51),(.012,.53,.45),olive,.018))
    cyl('Cabinet pull %d'%i,(.474,y,.59),.018,.12,brass,'Y',12)
    cyl('Pull mount %d'%i,(.463,y-.09,.59),.012,.035,dark,'X',12)
    cyl('Pull mount %d b'%i,(.463,y+.09,.59),.012,.035,dark,'X',12)
# A pressed steel sink and rim at the rear half of the counter, with drain and
# a practical high-neck cold-water tap. No simulated water or extra lighting.
objects.append(cube('Sink rim',(0,.62,.967),(.63,.76,.025),steel,.025))
objects.append(cube('Sink basin',(0,.62,.979),(.49,.61,.018),dark,.018))
objects.append(cube('Basin bottom',(0,.62,.93),(.40,.50,.025),steel,.02))
torus('Drain ring',(0,.62,.948),.045,.009,steel)
cyl('Drain hole',(0,.62,.947),.030,.009,dark,'Z',20)
# Faucet pipes, elbow, and two separate shutoff handles.
cyl('Faucet riser',(.29,.62,1.11),.022,.28,steel,'Z',16)
cyl('Faucet neck',(.29,.50,1.245),.022,.25,steel,'Y',16)
cyl('Faucet outlet',(.29,.39,1.21),.018,.08,steel,'Z',16)
for y in [.42,.82]:
    cyl('Tap stem',(.30,y,1.06),.014,.11,brass,'Z',12)
    cube('Tap handle',(.30,y,1.125),(.07,.12,.025),brass,.012)
# Draining board, a raised side lip, and a simple wall shelf for cups / tins.
objects.append(cube('Drain board',(0,-.56,.967),(.54,.54,.025),steel,.02))
for i in range(7):
    cube('Drain groove %d'%i,(.08+i*.055,-.56,.982),(.012,.39,.008),dark,.003)
objects.append(cube('Shelf brackets',(-.33,0,1.47),(.07,1.75,.08),dark,.018))
objects.append(cube('Wall shelf',(0,0,1.54),(.47,1.95,.075),olive,.025))
objects.append(cube('Shelf front rail',(.22,0,1.61),(.025,1.92,.09),steel,.012))
for y in [-.86,.86]:
    cube('Shelf upright',(-.25,y,1.31),(.05,.06,.43),dark,.012)
# Minimal, fixed storage vessels read as kitchen equipment but keep the cooktop
# and sink unobstructed for player interaction.
for y,z in [(-.78,1.68),(-.35,1.68),(.94,1.68)]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=.095, depth=.20, location=(-.03,y,z))
    o=bpy.context.object; o.name='Enamel ration canister'; o.data.materials.append(ceramic); objects.append(o)
    torus('Canister lid',(-.03,y,z+.105),.084,.012,steel)

# Merge static pieces by material to keep the GLB compact and draw-call count low.
for mat in [olive,steel,dark,ceramic,brass]:
    batch=[o for o in bpy.context.scene.objects if o.type=='MESH' and any(slot.material==mat for slot in o.material_slots)]
    bpy.ops.object.select_all(action='DESELECT')
    for o in batch: o.select_set(True)
    if batch:
        bpy.context.view_layer.objects.active=batch[0]
        if len(batch)>1: bpy.ops.object.join()
        bpy.context.object.name='Galley_'+mat.name.replace(' ','_')

os.makedirs(os.path.dirname(OUT),exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_apply=True, export_yup=True, export_materials='EXPORT', export_cameras=False, export_lights=False)
print('EXPORTED',OUT,os.path.getsize(OUT))
