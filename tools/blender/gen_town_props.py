"""
P6 town props (original geometry, vertex colours like the F1 understory bank): what an abandoned Gaspesie hamlet is
full of and ours had none of - snowed-in wrecks, power poles, split-rail fence, mailbox, heating-oil tank.
Real metres. Snow from up-facing normals with ragged noise edges; paint chipped toward rust at edges and low.
Run: blender.exe --background --factory-startup --python gen_town_props.py -- <out_dir>
"""
import sys, os, math, random
import bpy, bmesh
from mathutils import Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "."
os.makedirs(OUT, exist_ok=True)
SNOW = (0.80, 0.84, 0.90); SNOW_SHADE = (0.62, 0.68, 0.78)
RUST = (0.24, 0.11, 0.05); TIRE = (0.035, 0.035, 0.04); GLASS = (0.06, 0.08, 0.10); CHROME = (0.35, 0.36, 0.38)
WOOD = (0.26, 0.22, 0.17); WOOD_DARK = (0.14, 0.12, 0.10); STEEL = (0.30, 0.31, 0.30)

def mix(a, b, t):
    t = max(0.0, min(1.0, t)); return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

def snow_k(n, p, seed, edge=0.45, sharp=0.18):
    j = noise.noise(Vector((p.x * 2.3 + seed, p.y * 2.3, p.z * 2.3))) * 0.25
    return max(0.0, min(1.0, (n.z - edge + j) / sharp))

def clear():
    for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)

def box(bm, c, s, tag, bev=0.0):
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r["verts"]:
        v.co = Vector((c[0] + v.co.x * s[0], c[1] + v.co.y * s[1], c[2] + v.co.z * s[2]))
    for f in {f for v in r["verts"] for f in v.link_faces}: f[bm.faces.layers.int["tag"]] = tag
    if bev > 0:
        res = bmesh.ops.bevel(bm, geom=list({e for v in r["verts"] for e in v.link_edges}), offset=bev, segments=2, affect="EDGES")
        for f in res.get("faces", []): f[bm.faces.layers.int["tag"]] = tag   # bevel faces keep the part's colour
    return r

def cyl(bm, c, r, depth, axis, tag, segs=14):
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=depth)
    for v in res["verts"]:
        x, y, z = v.co
        if axis == "y": v.co = Vector((c[0] + x, c[1] + z, c[2] + y))
        elif axis == "x": v.co = Vector((c[0] + z, c[1] + x, c[2] + y))
        else: v.co = Vector((c[0] + x, c[1] + y, c[2] + z))
    for f in {f for v in res["verts"] for f in v.link_faces}: f[bm.faces.layers.int["tag"]] = tag
    return res

def finish(bm, name, colfn):
    bm.normal_update()
    tl = bm.faces.layers.int["tag"]
    col = bm.loops.layers.color.new("Color")
    for f in bm.faces:
        for lp in f.loops:
            c = colfn(lp.vert.co, lp.vert.normal if f.smooth else f.normal, f[tl])
            lp[col] = (c[0], c[1], c[2], 1.0)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.color_attributes.active_color = me.color_attributes[0]; me.color_attributes.render_color_index = 0
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False, export_vertex_color="ACTIVE")
    print("TOWN", name, len(me.polygons), "faces")
    return ob

def new_bm():
    bm = bmesh.new(); bm.faces.layers.int.new("tag"); return bm

# tags: 1 paint, 2 glass, 3 tire, 4 chrome, 5 rust/under, 6 wood, 7 steel, 8 snow drift
def prism(bm, prof, y0, y1, tag, bev=0.05):
    """Extrude a side-profile polygon (x, z) across the width y0..y1 and round its edges."""
    a = [bm.verts.new((x, y0, z)) for x, z in prof]
    b = [bm.verts.new((x, y1, z)) for x, z in prof]
    n = len(prof)
    faces = [bm.faces.new(a[::-1]), bm.faces.new(b)]
    for k in range(n):
        faces.append(bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])))
    tl = bm.faces.layers.int["tag"]
    for f in faces: f[tl] = tag
    if bev > 0:
        edges = list({e for f in faces for e in f.edges})
        res = bmesh.ops.bevel(bm, geom=edges, offset=bev, segments=3, affect="EDGES", clamp_overlap=True)
        for f in res.get("faces", []): f[tl] = tag
    return faces

def panel(bm, prof, y, tag, inward):
    """A thin window / trim panel just proud of a side (y) or the front (inward = None)."""
    vs = [bm.verts.new((x, y, z)) for x, z in prof]
    f = bm.faces.new(vs if inward > 0 else vs[::-1]); f[bm.faces.layers.int["tag"]] = tag

def drift(bm, length, width, height, seed, x0=0.0):
    """The snow it has sat in all winter: a dense, flattened mound with a windward lift (+y) and a lee scoop,
    burying the tyres to the hubs. Smooth-shaded (the 24x10 sphere read as a faceted ring)."""
    r = bmesh.ops.create_uvsphere(bm, u_segments=56, v_segments=18, radius=1.0)
    off = Vector((seed * 3.1, 1.7, 0.4))
    for v in r["verts"]:
        d = v.co.copy(); z = max(d.z, -0.02)
        k = 1.0 + 0.10 * noise.noise(d * 2.6 + off) + 0.04 * noise.noise(d * 9.0 + off)
        wind = 1.0 + 0.35 * max(0.0, d.y)                     # banked up against the windward side
        flat = z * (1.15 - 0.15 * z) if z > 0 else z           # rounded bank that runs out into the ground
        # W13: feather the rim out into the ground - the equator ring stood as a rounded pillow lip
        skirt = 1.0 + 0.30 * (1.0 - max(0.0, z)) ** 3 * (1.0 + 0.4 * noise.noise(d * 4.0 + off))
        zz = flat * height * k * wind * (1.0 - 0.85 * (1.0 - max(0.0, z)) ** 4)
        v.co = Vector((x0 + d.x * length * 0.55 * k * skirt, d.y * width * 0.62 * k * (1.0 + 0.15 * max(0.0, d.y)) * skirt, zz))
    for f in {f for v in r["verts"] for f in v.link_faces}:
        f[bm.faces.layers.int["tag"]] = 8; f.smooth = True

def vehicle(name, seed, paint, kind):
    rng = random.Random(seed); bm = new_bm()
    W = 0.92
    if kind == "pickup":
        prof = [(-0.62, 0.42), (2.62, 0.42), (2.66, 0.78), (2.50, 1.05), (1.10, 1.14), (0.62, 1.82), (-0.38, 1.86),
                (-0.62, 1.78)]
        glass = [[(1.02, 1.20), (0.62, 1.74), (0.10, 1.76), (0.10, 1.20)], [(0.02, 1.20), (0.02, 1.76), (-0.36, 1.78), (-0.46, 1.22)]]
        wheels = (1.72, -1.68)
    else:
        prof = [(-2.30, 0.40), (2.28, 0.40), (2.32, 0.72), (2.10, 0.90), (1.00, 0.98), (0.45, 1.48), (-0.85, 1.50),
                (-1.55, 1.02), (-2.28, 0.96)]
        glass = [[(0.92, 1.02), (0.45, 1.42), (-0.15, 1.44), (-0.15, 1.02)], [(-0.25, 1.02), (-0.25, 1.44), (-0.82, 1.44), (-1.40, 1.02)]]
        wheels = (1.42, -1.45)
    prism(bm, prof, -W, W, 1, 0.07)
    # W8d: a real body, not an extruded profile - tumblehome (greenhouse leans in), plan taper at the nose and
    # tail, smooth-shaded panels over the bevels (flat facets read as a block)
    belt = 1.08 if kind == "pickup" else 0.98
    roof = max(z for _, z in prof); xmax = max(x for x, _ in prof); xmin = min(x for x, _ in prof)
    for v in list(bm.verts):
        x, y, z = v.co
        k = 1.0
        if z > belt: k *= 1.0 - 0.15 * min(1.0, (z - belt) / max(roof - belt, 0.01))
        e = max((x - (xmax - 0.55)) / 0.55, ((xmin + 0.45) - x) / 0.45, 0.0)
        k *= 1.0 - 0.07 * min(1.0, e) ** 1.6
        k *= 1.0 + 0.025 * math.sin(math.pi * max(0.0, min(1.0, (z - 0.42) / (belt - 0.42))))   # door-panel swell
        v.co.y = y * k
    for f in list(bm.faces): f.smooth = True
    for g in glass:
        gz = sum(z for _, z in g) / len(g)
        gk = 1.0 - 0.15 * min(1.0, max(0.0, gz - belt) / max(roof - belt, 0.01))
        for sy in (-1, 1):
            vs = []
            for gx_, gz_ in g:
                kk = 1.0 - 0.15 * min(1.0, max(0.0, gz_ - belt) / max(roof - belt, 0.01))
                vs.append(bm.verts.new((gx_, sy * (W * kk + 0.012), gz_)))
            f = bm.faces.new(vs if sy > 0 else vs[::-1]); f[bm.faces.layers.int["tag"]] = 2
    if kind == "pickup":
        # an open bed: floor, two side walls, front wall, tailgate (the old flat top read as a sedan trunk)
        prism(bm, [(-2.62, 0.42), (-0.66, 0.42), (-0.66, 0.80), (-2.62, 0.80)], -W, W, 1, 0.04)
        prism(bm, [(-2.55, 0.80), (-0.70, 0.80), (-0.70, 0.86), (-2.55, 0.86)], -W + 0.08, W - 0.08, 5, 0.0)
        for sy in (-1, 1):
            box(bm, (-1.64, sy * (W - 0.05), 0.82), (1.96, 0.10, 0.80), 1)
        box(bm, (-2.60, 0, 1.01), (0.07, 2 * W, 0.42), 1)          # tailgate
        box(bm, (-0.68, 0, 1.01), (0.07, 2 * W, 0.42), 1)          # bed front wall
    for sx in (-1, 1):
        for x in wheels:
            c = cyl(bm, (x, sx * (W - 0.06), 0.36), 0.38, 0.26, "y", 3, 20)
            for f in {f for v in c["verts"] for f in v.link_faces}: f.smooth = True
            rim = cyl(bm, (x, sx * (W - 0.05), 0.36), 0.20, 0.27, "y", 4, 16)   # steel rim / hubcap in the tyre
            for f in {f for v in rim["verts"] for f in v.link_faces}: f.smooth = True
            # wheel well: a dark arch just proud of the body side, so the tyre sits in an opening
            arch = [(x + 0.50 * math.cos(a), 0.36 + 0.50 * math.sin(a)) for a in [math.pi * k / 10 for k in range(11)]]
            panel(bm, arch, sx * (W + 0.004), 10, sx)   # W8d: shaded paint, not black (it read as a black smile on the drift)
    # seats and headrests behind the glass (empty dark glass read as a solid block)
    gx = glass[0][2][0]
    box(bm, (gx - 0.30, 0, 1.02), (0.12, 2 * W - 0.30, 0.55), 5)
    box(bm, (gx - 0.30, 0, 1.36), (0.10, 2 * W - 0.70, 0.16), 5)
    xf = max(x for x, _ in prof); xr = min(x for x, _ in prof) if kind != "pickup" else -2.66
    box(bm, (xf + 0.05, 0, 0.55), (0.12, 2 * W - 0.02, 0.16), 4, 0.04)      # front bumper (chrome)
    box(bm, (xr - 0.05, 0, 0.55), (0.12, 2 * W - 0.02, 0.16), 4, 0.04)      # rear bumper
    for sy in (-1, 1):
        cyl(bm, (xf + 0.02, sy * (W - 0.22), 0.86), 0.09, 0.05, "x", 4, 10)  # headlights
        box(bm, (xr - 0.01, sy * (W - 0.15), 0.90), (0.04, 0.20, 0.12), 9)    # tail lights
        box(bm, (glass[0][0][0] - 0.05, sy * (W + 0.10), 1.30), (0.06, 0.16, 0.12), 4, 0.02)   # mirrors
        panel(bm, [(glass[0][0][0] - 0.04, 0.55), (glass[0][0][0] - 0.02, 1.15), (glass[0][0][0] - 0.06, 1.15), (glass[0][0][0] - 0.08, 0.55)], sy * (W + 0.006), 5, sy)   # door seam
    # a winter of snow: the drift it sits in, lifted on the windward side, and a thick roof / hood load
    drift(bm, 7.4 if kind == "pickup" else 6.6, 4.2, 0.88 + 0.06 * rng.random(), seed)   # W12: deep enough to bury the tyre tops (black arcs read as a smile on the drift)
    # roof / hood / bed loads: flat slabs on each horizontal run of the profile, rounded edges drooping over
    loads = [(glass[0][1][0] + 0.04, glass[1][2][0] - 0.02, max(z for _, z in prof))]
    loads.append((1.10, xf - 0.10, 1.10 if kind == "pickup" else 0.95))
    if kind == "pickup": loads.append((-2.55, -0.72, 0.86))
    else: loads.append((xr + 0.10, -1.60, 0.98))
    for x0, x1, z in loads:   # a settled slab, flat on top with a soft rounded edge (spheres read as domes)
        cx = (x0 + x1) * 0.5; hx = abs(x1 - x0)
        th = 0.12 + 0.05 * rng.random()
        # W8d: as wide as the (tumblehomed / tapered) panel under it, crowned and smooth - wider flat boards
        # overhung the narrowed roof like lids
        zk = 1.0 - 0.15 * min(1.0, max(0.0, z - belt) / max(roof - belt, 0.01))
        hw = W * zk - 0.03
        before = set(bm.faces)
        r = box(bm, (cx, 0, z + th * 0.5 - 0.01), (hx * 0.98, 2 * hw, th), 8)
        edges = list({e for v in r["verts"] for e in v.link_edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=5, use_grid_fill=True)
        verts = {v for f in bm.faces if f not in before for v in f.verts}
        top = z + th - 0.011
        for v in verts:
            u = min(1.0, abs(v.co.y) / hw); w_ = min(1.0, abs(2.0 * (v.co.x - cx) / (hx * 0.98)))
            edge = max(u, w_)
            if v.co.z > z + th * 0.5:   # crown the top, roll the rim down onto the panel
                v.co.z = top + th * 0.45 * (1.0 - edge ** 2.5) - th * 0.55 * max(0.0, edge - 0.82) / 0.18
            v.co.x += (rng.random() - 0.5) * 0.01
        for f in {f for v in verts for f in v.link_faces}:
            f.smooth = True; f[bm.faces.layers.int["tag"]] = 8
    def colfn(p, n, tag):
        if tag == 8: return mix(SNOW_SHADE, SNOW, 0.55 + 0.45 * max(0.0, n.z))
        if tag == 9: base = (0.35, 0.05, 0.04)
        elif tag == 10: return tuple(c * 0.42 for c in mix(paint, RUST, 0.35))
        elif tag == 2: base = GLASS
        elif tag == 3: base = TIRE
        elif tag == 4: base = CHROME
        elif tag == 5: base = mix(RUST, TIRE, 0.5)
        else:
            chip = max(0.0, noise.noise(p * 1.9 + Vector((seed, 0, 0)))) * 0.9 + (0.35 if p.z < 0.6 else 0.0)
            base = mix(paint, RUST, chip * 0.7)
        s = snow_k(n, p, seed, 0.55, 0.22)
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), s)
    return finish(bm, name, colfn)

def power_pole(name, seed):
    rng = random.Random(seed); bm = new_bm()
    cyl(bm, (0, 0, 5.5), 0.14, 11.0, "z", 6, 10)
    box(bm, (0, 0, 10.4), (0.12, 2.4, 0.12), 6)                          # crossarm
    for y in (-1.05, 0.0, 1.05):
        cyl(bm, (0, y, 10.58), 0.05, 0.22, "z", 7, 8)                     # insulators
    box(bm, (0.16, 0, 8.6), (0.32, 0.36, 0.55), 7)                       # transformer can on one in three
    def colfn(p, n, tag):
        base = mix(WOOD, WOOD_DARK, 0.4 + 0.4 * noise.noise(p * 1.3 + Vector((seed, 2, 1))))
        if tag == 7: base = STEEL
        if p.z < 0.6: base = mix(base, WOOD_DARK, 0.6)                    # wet butt
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), snow_k(n, p, seed, 0.6, 0.2))
    return finish(bm, name, colfn)

def fence(name, seed, length=6.0):
    rng = random.Random(seed); bm = new_bm()
    n_post = int(length / 2.0) + 1
    for i in range(n_post):
        x = -length / 2 + i * 2.0
        cyl(bm, (x, 0, 0.55), 0.07, 1.2 + rng.uniform(-0.06, 0.06), "z", 6, 7)
    for h in (0.45, 0.85):
        for i in range(n_post - 1):
            x0 = -length / 2 + i * 2.0
            sag = rng.uniform(-0.04, 0.02)
            box(bm, (x0 + 1.0, rng.uniform(-0.03, 0.03), h + sag), (2.15, 0.09, 0.10), 6)
    def colfn(p, n, tag):
        base = mix(WOOD, (0.38, 0.36, 0.33), 0.5 + 0.4 * noise.noise(p * 2.0 + Vector((seed, 0, 0))))   # silvered rails
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), snow_k(n, p, seed, 0.45, 0.15))
    return finish(bm, name, colfn)

def mailbox(name, seed):
    bm = new_bm()
    cyl(bm, (0, 0, 0.55), 0.05, 1.1, "z", 6, 6)
    box(bm, (0, 0, 1.18), (0.50, 0.22, 0.24), 1, 0.06)
    def colfn(p, n, tag):
        base = (0.12, 0.17, 0.14) if tag == 1 else WOOD
        base = mix(base, RUST, max(0.0, noise.noise(p * 6.0)) * 0.6)
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), snow_k(n, p, seed, 0.5, 0.15))
    return finish(bm, name, colfn)

def oil_tank(name, seed):
    bm = new_bm()
    cyl(bm, (0, 0, 0.95), 0.62, 1.7, "x", 7, 18)
    for x in (-0.6, 0.6):
        box(bm, (x, 0, 0.30), (0.10, 0.9, 0.60), 6)
    def colfn(p, n, tag):
        base = (0.42, 0.40, 0.33) if tag == 7 else WOOD_DARK
        base = mix(base, RUST, max(0.0, noise.noise(p * 2.5 + Vector((4, 1, 0)))) * 0.8 + (0.3 if p.z < 0.6 else 0))
        return mix(base, mix(SNOW_SHADE, SNOW, max(0.0, n.z)), snow_k(n, p, seed, 0.45, 0.2))
    return finish(bm, name, colfn)

clear()
vehicle("wreck_pickup", 5, (0.30, 0.38, 0.46), "pickup")      # faded blue (0.22 read near-black in game: linear vertex colour)
vehicle("wreck_sedan", 9, (0.38, 0.12, 0.09), "sedan")        # faded red
power_pole("power_pole", 3)
fence("fence_rail", 4)
mailbox("mailbox", 6)
oil_tank("oil_tank", 7)
