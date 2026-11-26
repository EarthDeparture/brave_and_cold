"""
W25 S10: snow caps for the building models that only paint their roofs white (hut, store shell, outhouse,
woodshed, fire lookout). TLD buildings all carry a thick, soft cap that rolls over the eaves. Generic: the model's top surfaces
are found by casting down on a 0.08 m grid (BVH); every upward-facing hit (roof planes, chimney and porch tops) gets
snow, thinner on steep pitches, rounded toward its edges; one ring of samples beyond each edge becomes the drooping
lip. Cells across a height jump (roof -> chimney, roof -> eave below) are left open. Vertex colour R = 0 on the lip
ring (Godot hangs icicles there), 1 elsewhere. Same axes as the source GLB (Godot: drop it on the model's node).
Run: blender -b --factory-startup -P tools/blender/gen_roof_snow.py -- <repo_root>
Out: brave-and-cold/assets/models/buildings/snow/<name>_snow.glb
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(argv[0]) if argv else os.getcwd()
SRC = os.path.join(ROOT, "brave-and-cold", "assets", "models", "buildings")
OUT = os.path.join(SRC, "snow")
os.makedirs(OUT, exist_ok=True)
SOURCES = {"hut": "assets/models/buildings/hut.glb", "store_shell": "assets/route_detail/store_shell.glb",
           "outhouse": "assets/models/buildings/outhouse.glb", "woodshed": "assets/models/buildings/woodshed.glb",
           "fire_lookout": "assets/models/buildings/fire_lookout.glb"}
NAMES = argv[1].split(",") if len(argv) > 1 else list(SOURCES.keys())
STEP = 0.08
T0 = 0.26          # cap thickness on a gentle roof (m)
MIN_UP = 0.42      # face normal z below this holds no snow (walls, steep trim)
JUMP = 0.22        # neighbour height step that breaks the surface (m)
DROOP = 0.13
ROOF_ONLY_TOP = {"fire_lookout": 2.2}


def noise(x, y):
    return 0.5 * math.sin(x * 1.37 + 0.4) * math.sin(y * 1.91 - 0.3) + 0.3 * math.sin(x * 3.1 + y * 2.3) + 0.2 * math.sin(x * 5.7 - y * 4.9)


def build(name):
    for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "brave-and-cold", SOURCES[name]))
    deps = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in bpy.context.scene.objects:
        if o.type != "MESH": continue
        me = o.evaluated_get(deps).to_mesh()
        tmp = bmesh.new(); tmp.from_mesh(me); tmp.transform(o.matrix_world)
        m2 = bpy.data.meshes.new("t"); tmp.to_mesh(m2); bm.from_mesh(m2); tmp.free()
    bm.normal_update()
    bvh = BVHTree.FromBMesh(bm)
    xs = [v.co.x for v in bm.verts]; ys = [v.co.y for v in bm.verts]; zs = [v.co.z for v in bm.verts]
    x0, x1, y0, y1, ztop = min(xs) - 0.3, max(xs) + 0.3, min(ys) - 0.3, max(ys) + 0.3, max(zs) + 1.0
    zmin_roof = min(zs) + 1.6   # nothing below ~head height is a roof (porch floors, steps, sills)
    if name in ROOF_ONLY_TOP: zmin_roof = max(zs) - ROOF_ONLY_TOP[name]   # a deck you walk on is not a roof
    nx = int((x1 - x0) / STEP) + 1; ny = int((y1 - y0) / STEP) + 1
    H = [[None] * ny for _ in range(nx)]; N = [[0.0] * ny for _ in range(nx)]
    for i in range(nx):
        for j in range(ny):
            x = x0 + i * STEP; y = y0 + j * STEP
            hit = bvh.ray_cast(Vector((x, y, ztop)), Vector((0, 0, -1)), 50.0)
            if hit[0] is None: continue
            p, n = hit[0], hit[1]
            if n.z < 0: n = -n
            if p.z < zmin_roof or n.z < MIN_UP: continue
            H[i][j] = p.z; N[i][j] = n.z
    # distance (cells) to the nearest non-roof sample, 8-neighbour chamfer, two passes
    INF = 999.0
    D = [[(INF if H[i][j] is not None else 0.0) for j in range(ny)] for i in range(nx)]
    for _ in range(2):
        for i in range(nx):
            for j in range(ny):
                if D[i][j] == 0.0: continue
                for di, dj, c in ((-1, 0, 1), (0, -1, 1), (-1, -1, 1.414), (-1, 1, 1.414)):
                    a, b = i + di, j + dj
                    if 0 <= a < nx and 0 <= b < ny and (H[a][b] is None or abs(H[a][b] - H[i][j]) < JUMP): D[i][j] = min(D[i][j], D[a][b] + c)
        for i in range(nx - 1, -1, -1):
            for j in range(ny - 1, -1, -1):
                if D[i][j] == 0.0: continue
                for di, dj, c in ((1, 0, 1), (0, 1, 1), (1, 1, 1.414), (1, -1, 1.414)):
                    a, b = i + di, j + dj
                    if 0 <= a < nx and 0 <= b < ny and (H[a][b] is None or abs(H[a][b] - H[i][j]) < JUMP): D[i][j] = min(D[i][j], D[a][b] + c)
    # surface heights (snow top) and the lip ring
    S = [[None] * ny for _ in range(nx)]; LIP = [[False] * ny for _ in range(nx)]
    for i in range(nx):
        for j in range(ny):
            if H[i][j] is None: continue
            d = D[i][j] * STEP
            slope_k = max(0.0, min(1.0, (N[i][j] - MIN_UP) / 0.40))
            t = T0 * (0.35 + 0.65 * slope_k) * (1.0 + 0.15 * noise(x0 + i * STEP, y0 + j * STEP))
            t *= math.sqrt(max(0.0, min(1.0, d / 0.40)))
            S[i][j] = H[i][j] + t / max(N[i][j], 0.5)
    for i in range(nx):
        for j in range(ny):
            if H[i][j] is not None: continue
            best = None
            for di in (-1, 0, 1):
                for dj in (-1, 0, 1):
                    a, b = i + di, j + dj
                    if 0 <= a < nx and 0 <= b < ny and H[a][b] is not None:
                        if best is None or H[a][b] > best: best = H[a][b]
            if best is not None:
                S[i][j] = best - DROOP; LIP[i][j] = True
    out = bmesh.new()
    col = out.loops.layers.color.new("Col")
    V = {}
    def vert(i, j):
        if (i, j) not in V: V[(i, j)] = out.verts.new((x0 + i * STEP, y0 + j * STEP, S[i][j]))
        return V[(i, j)]
    faces = 0
    for i in range(nx - 1):
        for j in range(ny - 1):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if any(S[a][b] is None for a, b in q): continue
            hs = [S[a][b] for a, b in q]
            if max(hs) - min(hs) > JUMP + 0.05 and not all(LIP[a][b] for a, b in q):
                if sum(1 for a, b in q if LIP[a][b]) == 0: continue
                # a lip cell may hang below its roof edge, never bridge to a different roof level
                roofh = [S[a][b] for a, b in q if not LIP[a][b]]
                if max(roofh) - min(roofh) > JUMP: continue
            if all(LIP[a][b] for a, b in q): continue
            f = out.faces.new([vert(a, b) for a, b in q])
            for lp, (a, b) in zip(f.loops, q):
                k = 0.0 if LIP[a][b] else 1.0
                lp[col] = (k, k, k, 1.0)
            faces += 1
    bmesh.ops.remove_doubles(out, verts=out.verts, dist=0.001)
    out.normal_update()
    for f in out.faces:
        if f.normal.z < 0: f.normal_flip()
    me = bpy.data.meshes.new(name + "_snow"); out.to_mesh(me); out.free()
    for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name + "_snow", me); bpy.context.collection.objects.link(ob)
    for o in list(bpy.context.scene.objects):
        if o != ob: bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, name + "_snow.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_animations=False)
    print("ROOF_SNOW", name, faces, "faces", path)


for nm in NAMES:
    build(nm)
