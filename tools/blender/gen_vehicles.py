"""
W19i vehicle kit: abandoned vehicles at TLD fidelity (chunky bevelled forms, baked painterly paint / rust / grime).
Original, generic designs (no make, badge or model likeness). Real metres, x forward, y left, z up (Blender), ground z 0.
Each vehicle: parts with bevel / boolean modifiers -> one joined body; Cycles bakes a procedural paint shader
(paint, chipped edges from pointiness, rust low and at the wheel arches, cavity grime from AO, streaks, CC0 Rust009)
into one 1024 albedo; glass and snow are their own slots. Godot generates LODs on import.
Run: blender -b --factory-startup -P tools/blender/gen_vehicles.py -- <repo_root> [names...]
"""
import sys, os, math, random
import bpy, bmesh
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0]) if argv else os.getcwd()
ONLY = argv[1:]
OUT = os.path.join(ROOT, "brave-and-cold", "assets", "vehicles")
RUST_TEX = os.path.join(ROOT, "tools", "textures_src", "cc0", "Rust009", "Rust009_1K-JPG_Color.jpg")
os.makedirs(OUT, exist_ok=True)
TEX = 1024

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

# ------------------------------------------------------------------ parts
PARTS = []

def _obj(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    return ob

def tag(ob, rgb, mask, slot="Body"):
    """Per-part base colour (alpha = paint mask: 1 paint, .5 chrome / trim, 0 rubber / dark) and material slot."""
    me = ob.data
    ca = me.color_attributes.get("base") or me.color_attributes.new("base", "FLOAT_COLOR", "POINT")
    for d in ca.data: d.color = (rgb[0], rgb[1], rgb[2], mask)
    ob["slot"] = slot
    PARTS.append(ob)
    return ob

def bevel(ob, w, seg=3, angle=None):
    m = ob.modifiers.new("bev", "BEVEL"); m.width = w; m.segments = seg; m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle or 35); m.harden_normals = False
    return ob

def box(name, x0, x1, y0, y1, z0, z1, rgb, mask, bev=0.0, seg=3, slot="Body"):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector(((x0 + x1) / 2 + v.co.x * (x1 - x0), (y0 + y1) / 2 + v.co.y * (y1 - y0), (z0 + z1) / 2 + v.co.z * (z1 - z0)))
    ob = _obj(name, bm)
    if bev > 0: bevel(ob, bev, seg)
    return tag(ob, rgb, mask, slot)

def hull(name, pts, rgb, mask, bev=0.0, seg=3, slot="Body"):
    bm = bmesh.new()
    vs = [bm.verts.new(Vector(p)) for p in pts]
    bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1), verts=bm.verts, edges=bm.edges)
    ob = _obj(name, bm)
    if bev > 0: bevel(ob, bev, seg)
    return tag(ob, rgb, mask, slot)

def cyl(name, c, r, depth, axis, rgb, mask, segs=24, bev=0.0, slot="Body", r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    rot = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[axis]
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ rot, verts=bm.verts)
    ob = _obj(name, bm)
    for p in ob.data.polygons: p.use_smooth = True
    if bev > 0: bevel(ob, bev, 2, 60)
    return tag(ob, rgb, mask, slot)

def quad(name, pts, rgb, mask, slot="Glass", thick=0.012):
    bm = bmesh.new(); vs = [bm.verts.new(Vector(p)) for p in pts]; f = bm.faces.new(vs)
    bm.normal_update()
    r = bmesh.ops.extrude_face_region(bm, geom=[f]); nv = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=-f.normal * thick, verts=nv)
    return tag(_obj(name, bm), rgb, mask, slot)

def cut(ob, cutter_objs):
    for c in cutter_objs:
        m = ob.modifiers.new("cut", "BOOLEAN"); m.operation = "DIFFERENCE"; m.object = c; m.solver = "EXACT"
    return ob

def cutter_cyl(c, r, depth, axis="y"):
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=r, radius2=r, depth=depth)
    rot = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[axis]
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ rot, verts=bm.verts)
    ob = _obj("cutter", bm); ob.hide_render = True; ob.display_type = "WIRE"
    return ob

def wheel(name, x, y, r, w, flat=False, rim_rgb=(0.32, 0.33, 0.33)):
    s = 1 if y > 0 else -1
    t = cyl(name + "_tyre", (x, y, r), r, w, "y", (0.035, 0.035, 0.04), 0.0, 28, 0.07)
    if flat:
        for v in t.data.vertices:
            if v.co.z < r * 0.45: v.co.z = r * 0.45 - (r * 0.45 - v.co.z) * 0.35
            if v.co.z < r * 0.5: v.co.y += s * 0.03 * (1 - v.co.z / (r * 0.5))
    cyl(name + "_rim", (x, y + s * 0.02, r), r * 0.56, w * 0.92, "y", rim_rgb, 0.5, 20)
    cyl(name + "_hub", (x, y + s * (w * 0.47 + 0.01), r), r * 0.2, 0.04, "y", (0.30, 0.30, 0.31), 0.5, 12)
    for k in range(5):   # lug nuts
        a = 2 * math.pi * k / 5
        cyl(name + "_lug%d" % k, (x + math.cos(a) * r * 0.32, y + s * (w * 0.47 + 0.012), r + math.sin(a) * r * 0.32), 0.022, 0.03, "y", (0.2, 0.2, 0.2), 0.5, 6)

# ------------------------------------------------------------------ snow (its own slot, soft rounded slabs)
def snow_slab(name, x0, x1, y0, y1, z, th, droop=0.6, seed=0):
    rng = random.Random(seed)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2; hx, hy = (x1 - x0) / 2, (y1 - y0) / 2
    for v in bm.verts:
        v.co = Vector((cx + v.co.x * 2 * hx, cy + v.co.y * 2 * hy, z + (v.co.z + 0.5) * th))
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=4, use_grid_fill=True)
    for v in bm.verts:
        u = min(1.0, abs(v.co.x - cx) / hx); w = min(1.0, abs(v.co.y - cy) / hy); e = max(u, w)
        if v.co.z > z + th * 0.5:   # crowned, lumpy, thinning to a rolled lip that hangs over the panel edge
            v.co.z = z + th * (0.45 + 0.55 * (1 - e ** 2.2)) * (0.8 + 0.4 * rng.random() ** 2)
        if e > 0.75: v.co.z -= th * droop * ((e - 0.75) / 0.25) ** 1.5 * 0.9
    ob = _obj(name, bm)
    for p in ob.data.polygons: p.use_smooth = True
    return tag(ob, (0.86, 0.89, 0.94), 0.0, "Snow")

def drift(name, length, width, height, seed, x0=0.0):
    """The bank it has sat in all winter: flattened mound, lifted on the windward side (+y), buries the tyre tops,
    rim feathered into the ground (same recipe as the P6 town wrecks)."""
    from mathutils import noise
    bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=12, radius=1.0)
    off = Vector((seed * 3.1, 1.7, 0.4))
    for v in bm.verts:
        d = v.co.copy(); z = max(d.z, -0.02)
        k = 1.0 + 0.10 * noise.noise(d * 2.6 + off) + 0.04 * noise.noise(d * 9.0 + off)
        wind = 1.0 + 0.35 * max(0.0, d.y)
        flat = z * (1.15 - 0.15 * z) if z > 0 else z
        skirt = 1.0 + 0.30 * (1.0 - max(0.0, z)) ** 3 * (1.0 + 0.4 * noise.noise(d * 4.0 + off))
        zz = flat * height * k * wind * (1.0 - 0.85 * (1.0 - max(0.0, z)) ** 4)
        v.co = Vector((x0 + d.x * length * 0.55 * k * skirt, d.y * width * 0.62 * k * (1.0 + 0.15 * max(0.0, d.y)) * skirt, zz))
    ob = _obj(name, bm)
    for p_ in ob.data.polygons: p_.use_smooth = True
    return tag(ob, (0.86, 0.89, 0.94), 0.0, "Snow")

# ------------------------------------------------------------------ bake
def bake_shader(img, seed, rust_bias=0.0):
    mat = bpy.data.materials.new("BakeBody"); mat.use_nodes = True
    nt = mat.node_tree; N = nt.nodes; L = nt.links
    for n in list(N): N.remove(n)
    out = N.new("ShaderNodeOutputMaterial"); em = N.new("ShaderNodeEmission"); L.new(em.outputs[0], out.inputs[0])
    attr = N.new("ShaderNodeAttribute"); attr.attribute_name = "base"
    geo = N.new("ShaderNodeNewGeometry"); ao = N.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 0.35; ao.samples = 16
    tc = N.new("ShaderNodeTexCoord")
    def noise(scale, detail=4.0, rough=0.6, vec=None, mult=None):
        n = N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        if vec is not None: L.new(vec, n.inputs["Vector"])
        else: L.new(tc.outputs["Object"], n.inputs["Vector"])
        return n.outputs["Fac"]
    def math_(op, a, b=None, clamp=False):
        m = N.new("ShaderNodeMath"); m.operation = op; m.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if v is None: continue
            if isinstance(v, (int, float)): m.inputs[i].default_value = v
            else: L.new(v, m.inputs[i])
        return m.outputs[0]
    def mixc(fac, a, b):
        m = N.new("ShaderNodeMix"); m.data_type = "RGBA"
        if isinstance(fac, (int, float)): m.inputs["Factor"].default_value = fac
        else: L.new(fac, m.inputs["Factor"])
        for sock, v in (("A", a), ("B", b)):
            if isinstance(v, tuple): m.inputs[sock].default_value = v
            else: L.new(v, m.inputs[sock])
        return m.outputs["Result"]
    rimg = bpy.data.images.load(RUST_TEX)
    rt = N.new("ShaderNodeTexImage"); rt.image = rimg; rt.projection = "BOX"; rt.projection_blend = 0.3
    mp = N.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (0.7, 0.7, 0.7); L.new(tc.outputs["Object"], mp.inputs["Vector"]); L.new(mp.outputs[0], rt.inputs["Vector"])
    sep = N.new("ShaderNodeSeparateXYZ"); L.new(tc.outputs["Object"], sep.inputs[0])
    paint_mask = math_("GREATER_THAN", attr.outputs["Alpha"], 0.75)
    chrome_mask = math_("MULTIPLY", math_("GREATER_THAN", attr.outputs["Alpha"], 0.25), math_("LESS_THAN", attr.outputs["Alpha"], 0.75))
    # chipped paint on edges: the Bevel node's rounded normal against the true one (pointiness needs dense meshes)
    bv = N.new("ShaderNodeBevel"); bv.inputs["Radius"].default_value = 0.035; bv.samples = 8
    ed = N.new("ShaderNodeVectorMath"); ed.operation = "DOT_PRODUCT"; L.new(bv.outputs[0], ed.inputs[0]); L.new(geo.outputs["Normal"], ed.inputs[1])
    edge = math_("MULTIPLY", math_("SUBTRACT", 0.985, ed.outputs["Value"]), 30.0, True)
    chip = math_("MULTIPLY", edge, math_("MULTIPLY", math_("SUBTRACT", noise(9.0, 6), 0.42), 5.0, True), True)
    # rust creeping up from the sills and wheel arches, blotchy
    low = math_("SUBTRACT", 1.0, math_("MULTIPLY", math_("SUBTRACT", sep.outputs["Z"], 0.3), 4.0, True), True)   # sills / arches only
    blot = math_("MULTIPLY", math_("SUBTRACT", noise(0.9, 4, 0.55), 0.48 - rust_bias), 5.0, True)
    rust = math_("MAXIMUM", chip, math_("MULTIPLY", low, blot))
    rust = math_("MINIMUM", math_("ADD", rust, math_("MULTIPLY", math_("SUBTRACT", noise(0.6, 3, 0.5), 0.66 - rust_bias), 3.0, True)), 1.0)
    rust = math_("MULTIPLY", rust, paint_mask)
    # paint: base x broad fading, a little sun bleach on top faces
    fade = math_("ADD", 0.86, math_("MULTIPLY", noise(1.6, 3), 0.24))
    paint = N.new("ShaderNodeMix"); paint.data_type = "RGBA"; paint.blend_type = "MULTIPLY"; paint.inputs["Factor"].default_value = 1.0
    L.new(attr.outputs["Color"], paint.inputs["A"]); L.new(fade, paint.inputs["B"])
    col = mixc(rust, paint.outputs["Result"], rt.outputs["Color"])
    # vertical grime streaks under windows / panel edges
    sv = N.new("ShaderNodeMapping"); sv.inputs["Scale"].default_value = (6.0, 6.0, 0.4); L.new(tc.outputs["Object"], sv.inputs["Vector"])
    streak = math_("MULTIPLY", math_("SUBTRACT", noise(3.0, 2, 0.5, sv.outputs[0]), 0.55), 1.6, True)
    col = mixc(math_("MULTIPLY", streak, math_("MULTIPLY", paint_mask, 0.35)), col, (0.12, 0.09, 0.06, 1))
    # cavity grime from AO (everything), chrome dulled
    dirt = math_("ADD", 0.45, math_("MULTIPLY", ao.outputs["AO"], 0.55))
    dm = N.new("ShaderNodeMix"); dm.data_type = "RGBA"; dm.blend_type = "MULTIPLY"; dm.inputs["Factor"].default_value = 1.0
    L.new(col, dm.inputs["A"]); L.new(dirt, dm.inputs["B"])
    col = mixc(math_("MULTIPLY", chrome_mask, 0.4), dm.outputs["Result"], (0.18, 0.17, 0.16, 1))
    # road grime kicked up on the lower 40 cm
    kick = math_("MULTIPLY", math_("SUBTRACT", 1.0, math_("MULTIPLY", math_("SUBTRACT", sep.outputs["Z"], 0.25), 3.0, True), True), 0.45)
    col = mixc(kick, col, (0.07, 0.06, 0.05, 1))
    L.new(col, em.inputs["Color"])
    ti = N.new("ShaderNodeTexImage"); ti.image = img; N.active = ti
    return mat

def build_and_bake(name, seed, rust_bias=0.0):
    bpy.context.view_layer.update()
    # apply modifiers, split by slot, join each slot
    groups = {}
    for ob in list(PARTS):
        groups.setdefault(ob["slot"], []).append(ob)   # modifiers are applied by evaluating each part below
    dg = bpy.context.evaluated_depsgraph_get()
    finals = {}
    for slot, obs in groups.items():
        bm = bmesh.new()
        for ob in obs:
            ev = ob.evaluated_get(dg); me = bpy.data.meshes.new_from_object(ev)
            me.transform(ob.matrix_world)
            tmp = bmesh.new(); tmp.from_mesh(me)
            ca = tmp.verts.layers.float_color.get("base")
            col = ob.data.color_attributes["base"].data[0].color
            if ca is None: ca = tmp.verts.layers.float_color.new("base")
            if ca is None or not ob.get("percolor"):   # per-vertex schemes (lofts) keep theirs
                for v in tmp.verts: v[ca] = col
            tmp.to_mesh(me); tmp.free()
            bm.from_mesh(me); bpy.data.meshes.remove(me)
        me = bpy.data.meshes.new(name + "_" + slot); bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(name + "_" + slot, me); bpy.context.collection.objects.link(o); finals[slot] = o
    for ob in list(bpy.data.objects):
        if ob not in finals.values(): bpy.data.objects.remove(ob, do_unlink=True)
    body = finals["Body"]
    for p in body.data.polygons: p.use_smooth = True
    body.data.set_sharp_from_angle(angle=math.radians(40)) if hasattr(body.data, "set_sharp_from_angle") else None
    # UVs + bake
    bpy.ops.object.select_all(action="DESELECT"); body.select_set(True); bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(name + "_alb", TEX, TEX)
    body.data.materials.clear(); body.data.materials.append(bake_shader(img, seed, rust_bias))
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 16; sc.cycles.device = "CPU"
    sc.render.bake.margin = 6
    bpy.ops.object.bake(type="EMIT")
    gen = os.path.join(ROOT, "tools", "blender", "generated", "vehicles"); os.makedirs(gen, exist_ok=True)
    path = os.path.join(gen, name + "_alb.png"); img.filepath_raw = path; img.file_format = "PNG"; img.save()   # the GLB embeds it
    # final materials (Godot sets its own; these carry the texture and slot names)
    mb = bpy.data.materials.new(name + "_body"); mb.use_nodes = True
    bs = mb.node_tree.nodes["Principled BSDF"]; t = mb.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
    mb.node_tree.links.new(t.outputs[0], bs.inputs["Base Color"]); bs.inputs["Roughness"].default_value = 0.72
    body.data.materials.clear(); body.data.materials.append(mb)
    for slot, o in finals.items():
        if slot == "Body": continue
        m = bpy.data.materials.new(slot); m.use_nodes = True
        bs2 = m.node_tree.nodes["Principled BSDF"]
        c = o.data.color_attributes["base"].data[0].color if o.data.color_attributes else (0.5, 0.5, 0.5, 1)
        bs2.inputs["Base Color"].default_value = (c[0], c[1], c[2], 1); bs2.inputs["Roughness"].default_value = 0.08 if slot == "Glass" else 0.95
        o.data.materials.append(m)
        for p in o.data.polygons: p.use_smooth = slot == "Snow"
    for o in finals.values():
        while o.data.color_attributes: o.data.color_attributes.remove(o.data.color_attributes[0])
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=False, export_image_format="AUTO")
    tris = sum(len(p.vertices) - 2 for o in finals.values() for p in o.data.polygons)
    print("VEHICLE", name, tris, "tris", {k: len(v.data.polygons) for k, v in finals.items()})

# ------------------------------------------------------------------ vehicles
def pickup(name="pickup", paint=(0.13, 0.2, 0.27), seed=5, flat=True, rust=0.0, snow=True):
    """Generic 1970s full-size pickup, fleetside bed. Front at +x."""
    PARTS.clear()
    R = 0.40; xf, xr = 1.72, -1.58; TY = 0.82
    dark = (0.02, 0.02, 0.022); chrome = (0.17, 0.17, 0.18)   # linear (the bake writes sRGB)
    box("frame", -2.5, 2.45, -0.46, 0.46, 0.34, 0.52, dark, 0.0)
    cutters = [cutter_cyl((xf, s * 0.9, R), R + 0.09, 0.8) for s in (1, -1)] + [cutter_cyl((xr, s * 0.9, R), R + 0.09, 0.8) for s in (1, -1)]
    for s in (1, -1):
        f = box("fender%d" % s, 1.02, 2.55, s * 0.6 if s > 0 else -0.99, 0.99 if s > 0 else -0.6, 0.44, 1.0, paint, 1.0, 0.11, 3)
        cut(f, cutters[:2])
    box("hood", 1.0, 2.52, -0.68, 0.68, 0.74, 1.05, paint, 1.0, 0.06, 3)
    box("grille_bg", 2.47, 2.6, -0.66, 0.66, 0.52, 0.98, dark, 0.0, 0.02, 2)
    for k in range(5): box("grille_bar%d" % k, 2.58, 2.62, -0.64, 0.64, 0.58 + k * 0.085, 0.6 + k * 0.085, chrome, 0.5, 0.008, 2)
    for s in (1, -1):
        cyl("hl_bezel%d" % s, (2.585, s * 0.8, 0.84), 0.12, 0.06, "x", chrome, 0.5, 20, 0.01)
        cyl("hl%d" % s, (2.62, s * 0.8, 0.84), 0.095, 0.02, "x", (0.55, 0.57, 0.52), 0.5, 20, slot="Glass")
    box("bumper_f", 2.6, 2.78, -1.0, 1.0, 0.38, 0.58, chrome, 0.5, 0.05, 3)
    cab = box("cab", -0.16, 1.06, -0.98, 0.98, 0.44, 1.1, paint, 1.0, 0.06, 3)
    cut(cab, cutters[:2])
    gh = hull("greenhouse", [(-0.16, -0.97, 1.08), (-0.16, 0.97, 1.08), (1.04, -0.97, 1.08), (1.04, 0.97, 1.08),
                              (-0.1, -0.84, 1.8), (-0.1, 0.84, 1.8), (0.5, -0.84, 1.8), (0.5, 0.84, 1.8)], paint, 1.0, 0.045, 3)
    # glass: windshield, side windows (driver's smashed out), rear window, a few cm proud of the frame faces
    def lerp(a, b, t): return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
    wb = [(1.045, -0.86, 1.13), (1.045, 0.86, 1.13)]; wt = [(0.515, -0.74, 1.75), (0.515, 0.74, 1.75)]
    n = Vector((0.8, 0, 0.6)).normalized() * 0.006
    quad("windshield", [tuple(Vector(p) + n) for p in (wb[0], wb[1], wt[1], wt[0])], (0.10, 0.13, 0.15), 0.0)
    for s in (1, -1):
        if s < 0 and flat: continue   # broken out
        yy = s * 0.995; yt = s * 0.855
        quad("side%d" % s, [(0.9, yy, 1.14), (0.05, yy, 1.14), (0.0, yt, 1.72), (0.42, yt, 1.72)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
    quad("rear_win", [(-0.175, 0.7, 1.2), (-0.175, -0.7, 1.2), (-0.115, -0.66, 1.68), (-0.115, 0.66, 1.68)], (0.10, 0.13, 0.15), 0.0)
    # cab interior (seen through the glass and the broken window): bench seat, dash, wheel
    vinyl = (0.06, 0.035, 0.022)
    box("seat", 0.02, 0.4, -0.86, 0.86, 0.62, 0.9, vinyl, 0.0, 0.05, 2)
    box("seat_back", -0.08, 0.08, -0.86, 0.86, 0.88, 1.42, vinyl, 0.0, 0.05, 2)
    box("dash", 0.82, 1.0, -0.9, 0.9, 0.98, 1.16, dark, 0.0, 0.03, 2)
    cyl("wheel_rim", (0.74, 0.42, 1.24), 0.19, 0.035, "x", dark, 0.0, 18)
    cyl("column", (0.82, 0.42, 1.15), 0.035, 0.22, "x", dark, 0.0, 8)
    # bed (fleetside), walls cut for the rear wheels, tailgate, rear bumper, tail lights
    box("bed_floor", -2.6, -0.24, -0.92, 0.92, 0.56, 0.66, paint, 1.0, 0.02)
    for s in (1, -1):
        w = box("bed_side%d" % s, -2.6, -0.24, s * 0.92 if s > 0 else -0.99, 0.99 if s > 0 else -0.92, 0.5, 1.08, paint, 1.0, 0.03, 2)
        cut(w, cutters[2:])
        box("bed_rail%d" % s, -2.6, -0.24, s * 0.9 if s > 0 else -1.0, 1.0 if s > 0 else -0.9, 1.06, 1.1, paint, 1.0, 0.015, 2)
    box("bed_front", -0.3, -0.2, -0.95, 0.95, 0.6, 1.08, paint, 1.0, 0.02)
    box("tailgate", -2.66, -2.58, -0.95, 0.95, 0.58, 1.06, paint, 1.0, 0.025)
    box("bumper_r", -2.82, -2.64, -0.98, 0.98, 0.4, 0.56, chrome, 0.5, 0.04)
    for s in (1, -1): box("tail%d" % s, -2.67, -2.64, s * 0.86 - 0.06, s * 0.86 + 0.06, 0.82, 1.0, (0.4, 0.04, 0.03), 0.5, 0.01)
    # details: mirrors, handles, wipers, step plates, cab marker lights
    for s in (1, -1):
        box("mirror_arm%d" % s, 0.92, 0.96, s * 1.0, s * 1.12, 1.2, 1.24, chrome, 0.5)
        box("mirror%d" % s, 0.9, 0.98, s * 1.1 - 0.06, s * 1.1 + 0.06, 1.18, 1.4, dark, 0.0, 0.015, 2)
        box("handle%d" % s, 0.1, 0.26, s * 0.985 - 0.012, s * 0.985 + 0.012, 1.0, 1.04, chrome, 0.5)
    for s in (1, -1):   # door shut lines and rubber window seals, a hair proud of the panels
        y = s * 0.99
        for (x0, x1, z0, z1) in ((1.0, 1.02, 0.5, 1.1), (-0.12, -0.1, 0.5, 1.1), (-0.12, 1.02, 0.5, 0.52)):
            box("seam%d_%d" % (s, int(x0 * 100)), x0, x1, y - 0.006, y + 0.006, z0, z1, dark, 0.0)
    for k in (-0.3, 0.3): box("wiper%d" % k, 1.03, 1.06, k - 0.28, k + 0.28, 1.14, 1.16, dark, 0.0)
    for s in (1, -1):
        for x in (xf, xr): wheel("w%d_%d" % (s, int(x * 10)), x, s * TY, R, 0.27, flat=flat and s < 0 and x < 0)
    # snow load: roof, hood, bed, cab sill drifts
    if not snow:   # indoors (the motor pool): no loads, no drift
        build_and_bake(name, seed, rust); return
    snow_slab("snow_roof", -0.06, 0.46, -0.78, 0.78, 1.79, 0.11, 0.9, seed)
    snow_slab("snow_hood", 1.2, 2.4, -0.6, 0.6, 1.04, 0.07, 0.9, seed + 1)
    snow_slab("snow_bed", -2.52, -0.34, -0.88, 0.88, 0.66, 0.36, 0.3, seed + 2)
    for s in (1, -1): snow_slab("snow_fend%d" % s, 1.3, 2.4, s * 0.62 if s > 0 else -0.97, 0.97 if s > 0 else -0.62, 0.99, 0.06, 0.8, seed + 3 + s)
    drift("drift", 7.0, 4.0, 0.5, seed, -0.2)
    build_and_bake(name, seed, rust)

def sedan(name="sedan", paint=(0.2, 0.04, 0.03), seed=9, rust=0.0):
    """Generic early-80s four-door sedan, long hood, notch trunk. Front at +x."""
    PARTS.clear()
    R = 0.34; xf, xr = 1.45, -1.48; TY = 0.76
    dark = (0.02, 0.02, 0.022); chrome = (0.17, 0.17, 0.18)
    cutters = [cutter_cyl((x, s * 0.9, R), R + 0.08, 0.6) for x in (xf, xr) for s in (1, -1)]
    lower = box("lower", -2.35, 2.32, -0.9, 0.9, 0.3, 0.92, paint, 1.0, 0.09, 3)
    cut(lower, cutters)
    box("hood_crown", 0.95, 2.2, -0.82, 0.82, 0.88, 0.96, paint, 1.0, 0.04, 2)
    hull("greenhouse", [(-1.32, -0.89, 0.9), (-1.32, 0.89, 0.9), (0.98, -0.89, 0.9), (0.98, 0.89, 0.9),
                        (-0.92, -0.76, 1.4), (-0.92, 0.76, 1.4), (0.34, -0.76, 1.4), (0.34, 0.76, 1.4)], paint, 1.0, 0.04, 3)
    n = Vector((0.62, 0, 0.78)).normalized() * 0.006
    quad("windshield", [tuple(Vector(p) + n) for p in ((0.97, -0.8, 0.94), (0.97, 0.8, 0.94), (0.37, 0.7, 1.37), (0.37, -0.7, 1.37))], (0.10, 0.13, 0.15), 0.0)
    nb = Vector((-0.78, 0, 0.62)).normalized() * 0.006
    quad("rear_win", [tuple(Vector(p) + nb) for p in ((-1.31, 0.8, 0.94), (-1.31, -0.8, 0.94), (-0.95, -0.7, 1.37), (-0.95, 0.7, 1.37))], (0.10, 0.13, 0.15), 0.0)
    for s in (1, -1):
        yy = s * 0.905; yt = s * 0.775
        quad("side_f%d" % s, [(0.86, yy, 0.95), (-0.22, yy, 0.95), (-0.22, yt, 1.36), (0.32, yt, 1.36)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
        if s > 0 or seed % 2:
            quad("side_r%d" % s, [(-0.3, yy, 0.95), (-1.2, yy, 0.95), (-0.88, yt, 1.36), (-0.3, yt, 1.36)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
        for x in (0.92, -0.26, -1.3):
            box("seam%d_%d" % (s, int(x * 100)), x - 0.01, x + 0.01, s * 0.905 - 0.006, s * 0.905 + 0.006, 0.38, 0.92, dark, 0.0)
        box("handle_f%d" % s, 0.6, 0.72, s * 0.91 - 0.01, s * 0.91 + 0.01, 0.8, 0.83, chrome, 0.5)
        box("handle_r%d" % s, -0.55, -0.43, s * 0.91 - 0.01, s * 0.91 + 0.01, 0.8, 0.83, chrome, 0.5)
        box("trim%d" % s, -2.2, 2.2, s * 0.905 - 0.008, s * 0.905 + 0.008, 0.62, 0.65, chrome, 0.5)
        box("mirror%d" % s, 0.82, 0.92, s * 0.98 - 0.05, s * 0.98 + 0.05, 1.0, 1.08, dark, 0.0, 0.01)
        box("hl%d" % s, 2.3, 2.36, s * 0.65 - 0.18, s * 0.65 + 0.18, 0.68, 0.8, (0.5, 0.5, 0.45), 0.5, 0.01, slot="Glass")
        box("tl%d" % s, -2.38, -2.33, s * 0.65 - 0.2, s * 0.65 + 0.2, 0.68, 0.82, (0.35, 0.03, 0.02), 0.5, 0.01)
    box("grille", 2.28, 2.36, -0.42, 0.42, 0.62, 0.82, dark, 0.0, 0.01)
    for k in range(4): box("gbar%d" % k, 2.34, 2.37, -0.4, 0.4, 0.65 + k * 0.05, 0.665 + k * 0.05, chrome, 0.5)
    box("bumper_f", 2.3, 2.46, -0.92, 0.92, 0.36, 0.52, chrome, 0.5, 0.04)
    box("bumper_r", -2.48, -2.32, -0.92, 0.92, 0.36, 0.52, chrome, 0.5, 0.04)
    vinyl = (0.05, 0.03, 0.02)
    for x in (0.0, -0.95):
        box("seat%d" % int(x * 10), x - 0.2, x + 0.25, -0.8, 0.8, 0.5, 0.75, vinyl, 0.0, 0.05, 2)
        box("seatb%d" % int(x * 10), x - 0.3, x - 0.18, -0.8, 0.8, 0.72, 1.2, vinyl, 0.0, 0.05, 2)
    box("dash", 0.72, 0.9, -0.85, 0.85, 0.8, 0.98, dark, 0.0, 0.03, 2)
    cyl("swheel", (0.62, 0.4, 1.06), 0.18, 0.03, "x", dark, 0.0, 18)
    for s in (1, -1):
        for x in (xf, xr): wheel("w%d_%d" % (s, int(x * 10)), x, s * TY, R, 0.22, flat=(s > 0 and x > 0))
    snow_slab("snow_roof", -0.88, 0.3, -0.72, 0.72, 1.39, 0.11, 0.9, seed)
    snow_slab("snow_hood", 1.0, 2.2, -0.8, 0.8, 0.95, 0.08, 0.9, seed + 1)
    snow_slab("snow_trunk", -2.25, -1.38, -0.82, 0.82, 0.91, 0.09, 0.9, seed + 2)
    drift("drift", 6.4, 3.8, 0.42, seed)
    build_and_bake(name, seed, rust)

def deuce(name="deuce", seed=21, ambulance=False, rust=0.05):
    """Generic army 6x6 cargo truck (2.5 t class, no make's likeness): flat fenders, upright grille, canvas soft
    top cab and a canvas-covered cargo bed - or the box-bodied field ambulance on the same chassis."""
    PARTS.clear()
    R = 0.55; TY = 0.98
    od = (0.1, 0.11, 0.065); dark = (0.02, 0.02, 0.022); canvas = (0.14, 0.135, 0.09)   # in-game the first values read near-black
    axles = (2.2, -1.3, -2.6)
    cutters = [cutter_cyl((x, s * 1.0, R), R + 0.1, 0.9) for x in axles for s in (1, -1)]
    box("frame", -3.4, 3.0, -0.48, 0.48, 0.62, 0.88, dark, 0.0)
    for s in (1, -1):   # flat-topped front fenders over the wheels
        yo, yi = (1.22, 0.66) if s > 0 else (-0.66, -1.22)
        f = box("fender%d" % s, 1.45, 3.0, min(yo, yi), max(yo, yi), 0.95, 1.12, od, 1.0, 0.03, 2)
        sk = box("skirt%d" % s, 1.45, 1.55, min(yo, yi), max(yo, yi), 0.62, 1.1, od, 1.0, 0.02, 2)
        cyl("hl%d" % s, (2.96, s * 0.95, 1.24), 0.11, 0.12, "x", od, 1.0, 16)
        cyl("hlg%d" % s, (3.025, s * 0.95, 1.24), 0.085, 0.02, "x", (0.5, 0.5, 0.45), 0.5, 16, slot="Glass")
    box("hood", 1.42, 2.98, -0.64, 0.64, 1.0, 1.6, od, 1.0, 0.05, 3)
    box("grille", 2.97, 3.04, -0.62, 0.62, 0.92, 1.56, od, 1.0, 0.02)
    for k in range(9): box("gslot%d" % k, 3.035, 3.05, -0.56 + k * 0.14, -0.5 + k * 0.14, 0.98, 1.5, dark, 0.0)
    box("bumper", 3.02, 3.25, -1.18, 1.18, 0.74, 0.96, od, 1.0, 0.02)
    for s in (1, -1): box("hook%d" % s, 3.2, 3.32, s * 0.55 - 0.04, s * 0.55 + 0.04, 0.82, 0.9, dark, 0.0)
    cab = box("cab", 0.3, 1.45, -1.05, 1.05, 0.9, 1.78, od, 1.0, 0.04, 2)
    cut(cab, cutters[:2])
    box("ws_frame_l", 1.38, 1.46, -1.05, -0.98, 1.78, 2.36, od, 1.0); box("ws_frame_r", 1.38, 1.46, 0.98, 1.05, 1.78, 2.36, od, 1.0)
    box("ws_frame_m", 1.38, 1.46, -0.03, 0.03, 1.78, 2.36, od, 1.0); box("ws_frame_t", 1.38, 1.46, -1.05, 1.05, 2.3, 2.38, od, 1.0)
    for s in (1, -1): quad("ws%d" % s, [(1.465, s * 0.05, 1.8), (1.465, s * 0.97, 1.8), (1.465, s * 0.97, 2.28), (1.465, s * 0.05, 2.28)][::(1 if s < 0 else -1)], (0.10, 0.13, 0.15), 0.0)
    box("softtop", 0.25, 1.4, -1.07, 1.07, 2.32, 2.44, canvas, 0.0, 0.06, 3)
    box("softback", 0.22, 0.32, -1.07, 1.07, 1.75, 2.44, canvas, 0.0, 0.03, 2)
    for s in (1, -1):
        box("door_canvas%d" % s, 0.4, 1.3, s * 1.06 - 0.01, s * 1.06 + 0.01, 1.78, 2.3, canvas, 0.0)
        box("mirror%d" % s, 1.4, 1.46, s * 1.25 - 0.08, s * 1.25 + 0.08, 1.85, 2.15, dark, 0.0, 0.01)
        box("marm%d" % s, 1.41, 1.44, s * 1.05, s * 1.2, 2.0, 2.03, dark, 0.0)
    vinyl = (0.04, 0.045, 0.03)
    box("seat", 0.35, 0.8, -0.95, 0.95, 1.0, 1.25, vinyl, 0.0, 0.04)
    box("seatb", 0.3, 0.42, -0.95, 0.95, 1.2, 1.7, vinyl, 0.0, 0.04)
    cyl("swheel", (1.15, 0.5, 1.68), 0.22, 0.03, "x", dark, 0.0, 18)
    if not ambulance:
        box("bed", -3.4, 0.15, -1.22, 1.22, 1.0, 1.18, od, 1.0, 0.02)
        for s in (1, -1):
            w = box("bed_side%d" % s, -3.4, 0.15, s * 1.16 - 0.06, s * 1.16 + 0.06, 1.18, 1.68, od, 1.0, 0.02)
        box("tailgate", -3.46, -3.36, -1.2, 1.2, 1.12, 1.66, od, 1.0, 0.02)
        cov = box("canvas", -3.42, 0.12, -1.24, 1.24, 1.66, 2.82, canvas, 0.0, 0.42, 4)
        snow_slab("snow_cover", -3.25, -0.05, -0.95, 0.95, 2.8, 0.14, 0.9, seed + 2)
    else:
        body = box("ambox", -3.45, 0.18, -1.25, 1.25, 1.02, 2.95, (0.3, 0.31, 0.28), 1.0, 0.06, 3)
        for s in (1, -1):
            yy = s * 1.262
            box("cross_v%d" % s, -1.85, -1.55, yy - 0.006, yy + 0.006, 1.65, 2.55, (0.33, 0.015, 0.01), 0.9)
            box("cross_h%d" % s, -2.15, -1.25, yy - 0.006, yy + 0.006, 1.95, 2.25, (0.33, 0.015, 0.01), 0.9)
            quad("amwin%d" % s, [(-0.4, yy, 2.2), (-0.9, yy, 2.2), (-0.9, yy, 2.55), (-0.4, yy, 2.55)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
        box("cross_rv", -3.47, -3.455, -0.15, 0.15, 1.7, 2.5, (0.33, 0.015, 0.01), 0.9)
        box("cross_rh", -3.47, -3.455, -0.45, 0.45, 1.95, 2.25, (0.33, 0.015, 0.01), 0.9)
        box("rdoor_seam", -3.47, -3.455, -0.01, 0.01, 1.1, 2.85, dark, 0.0)
        box("rstep", -3.7, -3.45, -0.6, 0.6, 0.85, 0.92, dark, 0.0)
        snow_slab("snow_box", -3.3, 0.05, -1.12, 1.12, 2.95, 0.13, 0.9, seed + 2)
    box("spare_mount", -0.05, 0.22, 0.75, 1.15, 1.2, 1.9, dark, 0.0)
    cyl("spare", (0.05, 0.95, 1.55), R * 0.95, 0.32, "x", (0.035, 0.035, 0.04), 0.0, 24, 0.06)
    for x in (-0.6, -0.95): box("jerry%d" % int(x * 10), x - 0.16, x + 0.16, -1.42, -1.27, 1.2, 1.66, od, 1.0, 0.02)
    for s in (1, -1):
        for i, x in enumerate(axles): wheel("w%d_%d" % (s, i), x, s * TY, R, 0.36, flat=(s < 0 and i == 2), rim_rgb=od)
    snow_slab("snow_hood", 1.5, 2.9, -0.6, 0.6, 1.6, 0.1, 0.9, seed)
    snow_slab("snow_top", 0.3, 1.36, -1.0, 1.0, 2.44, 0.12, 0.9, seed + 1)
    for s in (1, -1): snow_slab("snow_fend%d" % s, 1.6, 2.95, s * 0.7 if s > 0 else -1.2, 1.2 if s > 0 else -0.7, 1.12, 0.08, 0.9, seed + 3 + s)
    drift("drift", 8.6, 4.6, 0.62, seed, -0.2)
    build_and_bake(name, seed, rust)

VEHICLES = {"pickup": lambda: pickup(), "sedan": lambda: sedan(), "deuce": lambda: deuce(),
            "ambulance": lambda: deuce("ambulance", 23, True, 0.02)}

# ------------------------------------------------------------------ W19j helpers: lofts, struts, transforms, painted schemes
def loft(name, sections, rgbfn, segs=20, bev=0.0, slot="Body"):
    """Fuselage-style loft: sections (x, half_width, z_bottom, z_top, squareness) -> rounded-rect rings
    (superellipse), ends capped. rgbfn(co) -> (rgb, mask) paints the scheme per vertex (stripes, tail colour)."""
    bm = bmesh.new(); rings = []
    for (x, hw, zb, zt, sq) in sections:
        cz, hz = (zb + zt) / 2, (zt - zb) / 2; ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs; c, s_ = math.cos(a), math.sin(a)
            e = 2.0 / sq
            yy = hw * math.copysign(abs(c) ** e, c); zz = hz * math.copysign(abs(s_) ** e, s_)
            ring.append(bm.verts.new((x, yy, cz + zz)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(segs):
            a, b2 = rings[i], rings[i + 1]
            bm.faces.new((a[k], a[(k + 1) % segs], b2[(k + 1) % segs], b2[k]))
    bm.faces.new(rings[0][::-1]); bm.faces.new(rings[-1])
    bm.normal_update()
    ob = _obj(name, bm)
    for p in ob.data.polygons: p.use_smooth = True
    if bev > 0: bevel(ob, bev, 2)
    ca = ob.data.color_attributes.new("base", "FLOAT_COLOR", "POINT")
    for v, d in zip(ob.data.vertices, ca.data):
        rgb, m = rgbfn(v.co); d.color = (rgb[0], rgb[1], rgb[2], m)
    ob["slot"] = slot; ob["percolor"] = True
    PARTS.append(ob)
    return ob

def strut(name, p0, p1, r, rgb, mask, segs=8):
    p0, p1 = Vector(p0), Vector(p1); d = p1 - p0
    ob = cyl(name, (0, 0, 0), r, d.length, "z", rgb, mask, segs)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    ob.matrix_world = Matrix.Translation((p0 + p1) / 2) @ q.to_matrix().to_4x4()
    return ob

def turn(obs, pivot, axis, ang):
    """Rotate parts about a pivot (bent / broken pieces)."""
    bpy.context.view_layer.update()
    M = Matrix.Translation(Vector(pivot)) @ Matrix.Rotation(ang, 4, axis) @ Matrix.Translation(-Vector(pivot))
    for o in obs: o.matrix_world = M @ o.matrix_world

def text_part(name, txt, loc, rot, size, rgb, mask, depth=0.004):
    """Painted lettering (registration) as a thin mesh just proud of a panel."""
    cu = bpy.data.curves.new(name, "FONT"); cu.body = txt; cu.size = size; cu.extrude = depth; cu.align_x = "CENTER"
    ob = bpy.data.objects.new(name, cu); bpy.context.collection.objects.link(ob)
    ob.location = loc; ob.rotation_euler = rot
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    m2 = bpy.data.objects.new(name + "_m", me); bpy.context.collection.objects.link(m2); m2.matrix_world = ob.matrix_world.copy()
    bpy.data.objects.remove(ob, do_unlink=True)
    return tag(m2, rgb, mask)

def _sec_at(sections, x):
    """Interpolated loft section at x."""
    for a, b in zip(sections, sections[1:]):
        if a[0] <= x <= b[0]:
            t = (x - a[0]) / (b[0] - a[0]); return tuple(a[i] + (b[i] - a[i]) * t for i in range(5))
    return sections[0] if x < sections[0][0] else sections[-1]

def _side_y(sec, z):
    x, hw, zb, zt, sq = sec; cz, hz = (zb + zt) / 2, (zt - zb) / 2
    u = min(1.0, abs(z - cz) / hz)
    return hw * max(0.0, 1.0 - u ** sq) ** (1.0 / sq)

def band(name, sections, x0, x1, z0, z1, side, rgb, mask, n=24, proud=0.006):
    """A painted band hugging a loft's side (cheat line): exact edges, not vertex-colour blur."""
    bm = bmesh.new(); rows = []
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n; sec = _sec_at(sections, x)
        rows.append([bm.verts.new((x, side * (_side_y(sec, z) + proud), z)) for z in (z0, (z0 + z1) / 2, z1)])
    for i in range(n):
        for j in range(2):
            q = (rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])
            bm.faces.new(q if side < 0 else q[::-1])
    ob = _obj(name, bm)
    for p in ob.data.polygons: p.use_smooth = True
    return tag(ob, rgb, mask)

def bushplane(name="bushplane", seed=31, rust=0.0):
    """Generic single-engine high-wing bush plane (no type's likeness), C-GNWD of the traffic log: down on its belly,
    nose crumpled into the drift, gear torn off one side, left wing broken outboard of the strut and folded up,
    prop blades bent back, cabin door hanging open. White with a faded red cheat line, red tail and wing tips."""
    PARTS.clear()
    white = (0.42, 0.42, 0.40); red = (0.30, 0.03, 0.025); dark = (0.02, 0.02, 0.022); alu = (0.22, 0.22, 0.22)
    def scheme(co):
        x, y, z = co
        if x < -3.22: return red, 1.0                                  # red tail cone (sharp: rings at -3.25 / -3.2)
        if x > 2.27: return (0.30, 0.30, 0.29), 1.0                    # bare-ish cowling
        return white, 1.0
    secs = [(-5.3, 0.06, 0.62, 0.9, 2.0), (-4.6, 0.18, 0.5, 1.0, 2.2), (-3.25, 0.355, 0.325, 1.115, 2.4), (-3.2, 0.36, 0.32, 1.12, 2.4),
            (-1.6, 0.58, 0.14, 1.36, 2.8), (-0.1, 0.68, 0.04, 1.56, 3.2), (1.5, 0.68, 0.04, 1.52, 3.2),
            (2.25, 0.64, 0.1, 1.24, 3.0), (2.3, 0.637, 0.106, 1.233, 2.95), (2.8, 0.6, 0.18, 1.14, 2.4), (3.5, 0.56, 0.26, 1.06, 2.1), (3.85, 0.42, 0.36, 0.96, 2.0)]
    fus = loft("fuselage", secs, scheme, 32, 0.0)
    for s in (1, -1): band("cheat%d" % s, secs, -3.1, 3.3, 0.6, 0.76, s, red, 1.0)
    # crumple the nose: the cowling shoved back and down, panels buckled
    rng = random.Random(seed)
    for v in fus.data.vertices:
        if v.co.x > 2.9:
            k = (v.co.x - 2.9) / 0.95
            v.co.x -= 0.25 * k; v.co.z -= 0.12 * k + rng.uniform(0, 0.05) * k; v.co.y += rng.uniform(-0.05, 0.05) * k
    # cabin glazing: windshield on the slope, two side windows a side (left front one gone), skylight
    n = Vector((0.55, 0, 0.84)).normalized() * 0.01
    quad("windshield", [tuple(Vector(p) + n) for p in ((2.2, -0.58, 1.27), (2.2, 0.58, 1.27), (1.55, 0.62, 1.5), (1.55, -0.62, 1.5))], (0.10, 0.13, 0.15), 0.0)
    for s in (1, -1):
        y = s * 0.695
        for (x0, x1) in ((0.95, 1.5), (0.1, 0.8)):
            if s > 0 and x0 > 0.9: continue   # door window smashed
            quad("win%d_%d" % (s, int(x0 * 10)), [(x1, y, 0.86), (x0, y, 0.86), (x0, y, 1.32), (x1, y, 1.32)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
    # cabin door (left), hinged at its front edge, hanging open
    door = box("door", 0.9, 1.55, 0.0, 0.04, 0.32, 1.38, white, 1.0, 0.02, 2)
    door.location = (0, 0.70, 0)
    turn([door], (1.55, 0.72, 0.8), "Z", math.radians(62))
    # wings: high, on the cabin roof; struts to the lower fuselage
    span = 7.4; chord = 1.75; wz = 1.58
    def wing(name_, y0, y1, tip_red=False):
        ob = box(name_, -0.05, chord - 0.05, min(y0, y1), max(y0, y1), wz, wz + 0.17, white, 1.0, 0.06, 3)
        return ob
    rw_in = wing("wing_r", -0.6, -span, False)
    box("wingtip_r", -0.05, chord - 0.05, -span - 0.05, -span + 0.55, wz - 0.005, wz + 0.175, red, 1.0, 0.06, 3)
    lw_in = wing("wing_l_in", 0.6, 3.2, False)
    lw_out = wing("wing_l_out", 3.25, span, False)
    lt = box("wingtip_l", -0.05, chord - 0.05, span - 0.55, span + 0.05, wz - 0.005, wz + 0.175, red, 1.0, 0.06, 3)
    box("wingroot", -0.05, chord - 0.05, -0.62, 0.62, wz - 0.02, wz + 0.15, white, 1.0, 0.04, 2)
    turn([lw_out, lt], (0.85, 3.22, wz + 0.17), "X", math.radians(-18))   # snapped outboard of the strut, folded up
    for s in (1, -1):
        strut("strut_f%d" % s, (0.3, s * 0.6, 0.3), (0.25, s * 3.0, wz), 0.045, alu, 0.5)
        strut("strut_r%d" % s, (0.9, s * 0.6, 0.3), (1.25, s * 3.0, wz), 0.04, alu, 0.5)
    # tail: fin + rudder, tailplane, tailwheel
    hull("fin", [(-5.35, -0.04, 0.85), (-5.35, 0.04, 0.85), (-4.2, -0.04, 0.95), (-4.2, 0.04, 0.95),
                 (-5.45, -0.035, 2.25), (-5.45, 0.035, 2.25), (-4.95, -0.035, 2.25), (-4.95, 0.035, 2.25)], red, 1.0, 0.02, 2)
    box("tailplane", -5.3, -4.4, -1.85, 1.85, 0.86, 0.93, red, 1.0, 0.03, 2)
    strut("tailwheel_leg", (-4.9, 0, 0.55), (-5.1, 0, 0.18), 0.03, alu, 0.5)
    cyl("tailwheel", (-5.12, 0, 0.13), 0.12, 0.07, "y", (0.035, 0.035, 0.04), 0.0, 16)
    # engine: spinner, three blades bent back (one buried), exhaust stack
    cyl("spinner", (3.82, 0, 0.62), 0.16, 0.22, "x", alu, 0.5, 16, r2=0.04)
    for k, (ang, bend) in enumerate(((math.radians(90), 0.7), (math.radians(210), 0.35), (math.radians(330), 0.95))):
        bl = box("blade%d" % k, 3.88, 3.94, -0.07, 0.07, 0.62, 1.62, (0.04, 0.04, 0.04), 0.0, 0.01, 2)
        turn([bl], (3.9, 0, 0.62), "X", ang - math.pi / 2)
        turn([bl], (3.9, 0, 0.62), Vector((0, -math.sin(ang), math.cos(ang))).cross(Vector((1, 0, 0))).normalized(), -bend * 0.6)
    cyl("exhaust", (2.9, -0.6, 0.45), 0.05, 0.4, "x", (0.12, 0.06, 0.03), 0.5, 8)
    # main gear: right leg + wheel still on, left one torn off and lying beside
    strut("gear_r", (1.6, -0.5, 0.15), (1.75, -1.25, -0.25), 0.05, alu, 0.5)
    cyl("wheel_r", (1.75, -1.32, -0.12), 0.34, 0.2, "y", (0.035, 0.035, 0.04), 0.0, 20, 0.04)
    wl = cyl("wheel_l", (2.9, 2.2, 0.12), 0.34, 0.2, "z", (0.035, 0.035, 0.04), 0.0, 20, 0.04)
    strut("gear_l", (2.4, 1.9, 0.08), (3.1, 2.3, 0.1), 0.05, alu, 0.5)
    # registration on both sides of the aft fuselage, wrapped onto the hull (flat text cut into the curve)
    for s in (1, -1):
        t = text_part("reg%d" % s, "C-GNWD", (-2.35, s * 0.6, 0.88), (math.radians(90), 0, 0 if s < 0 else math.pi), 0.34, (0.03, 0.03, 0.03), 0.95, 0.0)
        t.data.transform(t.matrix_world); t.matrix_world = Matrix.Identity(4)
        for v in t.data.vertices:
            v.co.y = s * (_side_y(_sec_at(secs, v.co.x), v.co.z) + 0.007)
    # the whole aircraft: nose down, rolled onto the broken wing's side, sunk
    bpy.context.view_layer.update()
    allp = [p for p in PARTS]
    for o in allp:
        o.matrix_world = Matrix.Translation((0, 0, 0.04)) @ Matrix.Rotation(math.radians(-7), 4, "Y") @ Matrix.Rotation(math.radians(5), 4, "X") @ o.matrix_world
    # snow: wings, fuselage top, tailplane, a pile shoved up at the nose, the drift
    snow_slab("snow_wing_r", 0.0, 1.62, -span + 0.2, -0.7, wz + 0.11, 0.13, 0.9, seed)
    snow_slab("snow_wing_l", 0.0, 1.62, 0.7, 3.1, wz + 0.2, 0.12, 0.9, seed + 1)
    snow_slab("snow_tail", -5.2, -4.5, -1.7, 1.7, 0.86, 0.08, 0.9, seed + 2)
    snow_slab("snow_cabin", -1.5, -0.2, -0.4, 0.4, 1.38, 0.1, 0.9, seed + 3)
    drift("drift", 11.0, 6.0, 0.32, seed, -0.4)   # 0.55 buried it to the windows
    drift("nose_pile", 2.4, 2.6, 0.6, seed + 7, 3.6)
    build_and_bake(name, seed, rust)

def grader(name="grader", seed=41, rust=0.15):
    """Generic road grader (no make's likeness): rear engine and tandem drive, cab over the tandem, long arched
    frame to a single front axle, the moldboard on its circle under the frame, cast at an angle and frozen in."""
    PARTS.clear()
    yel = (0.42, 0.26, 0.02); dark = (0.02, 0.02, 0.022); steel = (0.12, 0.12, 0.12)
    box("engine", -4.2, -2.3, -1.0, 1.0, 0.9, 2.0, yel, 1.0, 0.06, 3)
    for k in range(6): box("louvre%d" % k, -4.0 + k * 0.28, -3.9 + k * 0.28, -1.005, 1.005, 1.25, 1.75, dark, 0.0)
    box("rad", -4.32, -4.18, -0.9, 0.9, 0.95, 1.9, dark, 0.0, 0.02)
    cyl("stack", (-3.0, 0.6, 2.35), 0.07, 0.7, "z", (0.05, 0.04, 0.03), 0.5, 10)
    box("cab_base", -2.4, -0.9, -1.05, 1.05, 1.15, 1.75, yel, 1.0, 0.05, 2)
    hull("cab", [(-2.35, -1.0, 1.75), (-2.35, 1.0, 1.75), (-0.95, -1.0, 1.75), (-0.95, 1.0, 1.75),
                 (-2.3, -0.95, 3.0), (-2.3, 0.95, 3.0), (-1.05, -0.95, 3.0), (-1.05, 0.95, 3.0)], yel, 1.0, 0.04, 2)
    box("cab_roof", -2.5, -0.85, -1.12, 1.12, 3.0, 3.1, yel, 1.0, 0.04, 2)
    for s in (1, -1):   # glass all round between the pillars
        quad("cw%d" % s, [(-1.1, s * 1.005, 1.85), (-2.25, s * 1.005, 1.85), (-2.22, s * 0.955, 2.9), (-1.12, s * 0.955, 2.9)][::(1 if s > 0 else -1)], (0.10, 0.13, 0.15), 0.0)
    quad("cwf", [(-0.94, -0.95, 1.85), (-0.94, 0.95, 1.85), (-1.04, 0.9, 2.9), (-1.04, -0.9, 2.9)][::-1], (0.10, 0.13, 0.15), 0.0)
    # arched main frame to the front axle
    hull("frame", [(-1.0, -0.28, 1.25), (-1.0, 0.28, 1.25), (-1.0, -0.28, 1.7), (-1.0, 0.28, 1.7),
                   (2.6, -0.22, 1.35), (2.6, 0.22, 1.35), (2.6, -0.22, 1.72), (2.6, 0.22, 1.72)], yel, 1.0, 0.04, 2)
    hull("frame_nose", [(2.6, -0.22, 1.35), (2.6, 0.22, 1.35), (2.6, -0.22, 1.72), (2.6, 0.22, 1.72),
                        (3.9, -0.2, 0.75), (3.9, 0.2, 0.75), (3.9, -0.2, 1.05), (3.9, 0.2, 1.05)], yel, 1.0, 0.04, 2)
    box("front_axle", 3.75, 4.05, -1.0, 1.0, 0.5, 0.72, yel, 1.0, 0.03)
    box("counterweight", 4.0, 4.4, -0.7, 0.7, 0.55, 1.0, yel, 1.0, 0.04)
    # circle, drawbar and the moldboard, angled
    for k in range(16):   # the circle: a toothed ring, not a disc
        a = 2 * math.pi * k / 16
        seg = box("circle%d" % k, -0.17, 0.17, -0.06, 0.06, 0.91, 0.99, steel, 0.5)
        seg.matrix_world = Matrix.Translation((0.9 + math.cos(a) * 0.82, math.sin(a) * 0.82, 0)) @ Matrix.Rotation(a + math.pi / 2, 4, "Z")
    strut("drawbar_l", (3.8, 0.15, 0.85), (1.3, 0.75, 0.95), 0.06, yel, 1.0)
    strut("drawbar_r", (3.8, -0.15, 0.85), (1.3, -0.75, 0.95), 0.06, yel, 1.0)
    bmm = bmesh.new(); prof = [(0.66 - 0.32 * math.cos(t), 0.12 + 0.62 * (1 - math.sin(t)) * 0 + 0.62 * t / (math.pi / 2)) for t in [math.pi / 2 * i / 8 for i in range(9)]]
    # curved moldboard: a quarter arc (concave forward) extruded across the width, 3 cm plate
    rowsA = [[bmm.verts.new((x, y, z)) for (x, z) in prof] for y in (-1.9, 1.9)]
    rowsB = [[bmm.verts.new((x + 0.03, y, z)) for (x, z) in prof] for y in (-1.9, 1.9)]
    for R_ in (rowsA, rowsB):
        for i in range(8): bmm.faces.new((R_[0][i], R_[0][i + 1], R_[1][i + 1], R_[1][i]))
    for i in range(8):
        for j in (0, 1): bmm.faces.new((rowsA[j][i], rowsA[j][i + 1], rowsB[j][i + 1], rowsB[j][i]))
    bmesh.ops.recalc_face_normals(bmm, faces=bmm.faces)
    mb = tag(_obj("moldboard", bmm), yel, 1.0)
    edge = box("cutting_edge", 0.58, 0.7, -1.95, 1.95, 0.06, 0.14, steel, 0.5, 0.01)
    turn([mb, edge], (0.66, 0, 0.45), "Z", math.radians(28))
    for s in (1, -1):
        strut("lift%d" % s, (0.9, s * 0.5, 1.7), (0.8, s * 0.95, 0.85), 0.05, steel, 0.5)
        box("lamp%d" % s, -0.95, -0.85, s * 0.85 - 0.08, s * 0.85 + 0.08, 3.0, 3.12, dark, 0.0)
    box("ripper", -4.45, -4.25, -0.8, 0.8, 0.55, 0.9, yel, 1.0, 0.03)
    for y in (-0.5, 0.0, 0.5): box("tooth%d" % int(y * 10), -4.45, -4.35, y - 0.05, y + 0.05, 0.1, 0.6, steel, 0.5)
    for s in (1, -1):
        wheel("wf%d" % s, 3.9, s * 1.05, 0.6, 0.4, rim_rgb=yel)
        for i, x in enumerate((-1.9, -3.25)): wheel("wr%d_%d" % (s, i), x, s * 1.1, 0.65, 0.45, flat=(s > 0 and i == 1), rim_rgb=yel)
        box("tandem%d" % s, -3.5, -1.65, s * 0.86 - 0.1, s * 0.86 + 0.1, 0.45, 0.85, yel, 1.0, 0.04)
    snow_slab("snow_roof", -2.45, -0.9, -1.07, 1.07, 3.1, 0.14, 0.9, seed)
    snow_slab("snow_engine", -4.15, -2.35, -0.95, 0.95, 2.0, 0.12, 0.9, seed + 1)
    snow_slab("snow_frame", -0.9, 2.5, -0.27, 0.27, 1.72, 0.08, 1.0, seed + 2)
    drift("drift", 10.0, 4.4, 0.32, seed, -0.2)   # shallow: the moldboard must still read
    build_and_bake(name, seed, rust)

VEHICLES["bushplane"] = lambda: bushplane()
VEHICLES["grader"] = lambda: grader()
VEHICLES["pickup_shop"] = lambda: pickup("pickup_shop", (0.1, 0.11, 0.065), 7, False, 0.0, False)

if __name__ == "__main__":
    for nm, fn in VEHICLES.items():
        if ONLY and nm not in ONLY: continue
        reset(); PARTS.clear(); fn()
