"""Original procedural wood stoves for the fire standard (F5), vertex-coloured like the
building generators. Blender Z-up; the front (door) faces Blender -Y (= Godot +Z).
  box_stove.glb : small sheet-iron box stove for fishing huts, pipe to 2.40 m
  pot_belly.glb : cast-iron pot-belly stove for the general store, pipe to 2.90 m
Origin at floor level under the stove centre. Usage:
  blender --background --factory-startup --python gen_stoves.py -- <out_dir>
"""
import bpy, bmesh, math, os, random, sys

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0]) if argv else os.getcwd()
IRON = (0.045, 0.045, 0.05)
IRON_RUST = (0.11, 0.07, 0.05)
IRON_EDGE = (0.09, 0.09, 0.095)
DOOR = (0.02, 0.02, 0.022)
rng = random.Random(11)


def col(c, j=0.0):
    k = 1.0 + (rng.random() * 2 - 1) * j
    return (min(c[0] * k, 1), min(c[1] * k, 1), min(c[2] * k, 1), 1.0)


class Mesh:
    def __init__(self):
        self.bm = bmesh.new()
        self.layer = self.bm.loops.layers.color.new("Col")

    def poly(self, pts, c):
        vs = [self.bm.verts.new(p) for p in pts]
        try:
            f = self.bm.faces.new(vs)
        except ValueError:
            return
        for l in f.loops:
            l[self.layer] = c

    def box(self, cx, cy, cz, sx, sy, sz, c, j=0.05):
        x0, x1, y0, y1, z0, z1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2, cz - sz / 2, cz + sz / 2
        cc = col(c, j)
        self.poly([(x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0)], cc)
        self.poly([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], cc)
        self.poly([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], cc)
        self.poly([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], cc)
        self.poly([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], cc)
        self.poly([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], cc)

    def lathe(self, x, y, profile, c, sides=14, cap_top=True, cap_bottom=True):
        """profile: [(radius, z), ...] bottom to top."""
        cc = col(c, 0.04)
        rings = [[(x + math.cos(2 * math.pi * i / sides) * r, y + math.sin(2 * math.pi * i / sides) * r, z) for i in range(sides)] for r, z in profile]
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                i2 = (i + 1) % sides
                self.poly([a[i], a[i2], b[i2], b[i]], cc)
        if cap_bottom:
            self.poly(list(reversed(rings[0])), cc)
        if cap_top:
            self.poly(rings[-1], cc)

    def finish(self, name, smooth=False):
        if smooth:   # W3: weld the lathe rings and split only hard edges, so cast iron reads round, not 16-sided
            bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0005)
            hard = [e for e in self.bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(38)]
            bmesh.ops.split_edges(self.bm, edges=hard)
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        if mesh.color_attributes:
            mesh.color_attributes.active_color = mesh.color_attributes[0]
            mesh.color_attributes.render_color_index = 0
        for p in mesh.polygons:
            p.use_smooth = smooth
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def pipe(m, x, y, z0, z1, r=0.06):
    m.lathe(x, y, [(r, z0), (r, z1)], IRON, sides=10, cap_bottom=False)
    for z in (z0 + 0.35, z0 + 0.95, z1 - 0.3):  # crimped section joints
        if z < z1:
            m.lathe(x, y, [(r + 0.008, z), (r + 0.008, z + 0.03)], IRON_EDGE, sides=10)


def box_stove():
    m = Mesh()
    for lx in (-0.18, 0.18):              # legs
        for ly in (-0.14, 0.14):
            m.box(lx, ly, 0.06, 0.04, 0.04, 0.12, IRON)
    m.box(0, 0, 0.33, 0.46, 0.38, 0.42, IRON_RUST, j=0.08)        # firebox
    m.box(0, 0, 0.55, 0.50, 0.42, 0.03, IRON_EDGE)                # top plate (cooking surface)
    m.box(0, 0, 0.13, 0.48, 0.40, 0.025, IRON_EDGE)               # base rim
    m.box(0, -0.195, 0.31, 0.26, 0.012, 0.20, DOOR)               # door frame (ember window sits on it)
    m.box(0.15, -0.205, 0.31, 0.03, 0.02, 0.05, IRON_EDGE)        # latch
    m.lathe(0, 0.10, [(0.075, 0.565), (0.075, 0.62)], IRON_EDGE, sides=10)   # flue collar
    pipe(m, 0, 0.10, 0.62, 2.40)
    return m.finish("box_stove")


NICKEL = (0.24, 0.24, 0.23)   # worn nickel trim bands (TLD's pot-bellies carry bright trim)


def pot_belly():
    """W3: 40-sided cast body with a rounded belly, nickel bands, a domed top with a finial, framed fire door with
    a mica window (the ember quad sits on it), an ash door, three curved cabriole legs on a floor plate."""
    m = Mesh()
    for k in range(3):                    # cabriole legs: three tapering segments kicking outward
        a = math.pi / 2 + k * 2 * math.pi / 3
        cx, cy = math.cos(a), math.sin(a)
        for t, (r, z, w) in enumerate([(0.17, 0.12, 0.05), (0.20, 0.07, 0.045), (0.235, 0.025, 0.04)]):
            m.box(cx * r, cy * r, z, w, w, 0.055, IRON)
    belly = [(0.17, 0.13), (0.215, 0.16), (0.255, 0.21), (0.282, 0.27), (0.295, 0.34), (0.296, 0.42), (0.288, 0.50),
             (0.268, 0.57), (0.240, 0.63), (0.215, 0.68), (0.205, 0.72)]
    m.lathe(0, 0, belly, IRON, sides=40)
    for z in (0.20, 0.335, 0.555):                                                      # nickel bands
        lo = max((q for q in belly if q[1] <= z), key=lambda q: q[1]); hi = min((q for q in belly if q[1] >= z), key=lambda q: q[1])
        r = lo[0] + (hi[0] - lo[0]) * ((z - lo[1]) / max(hi[1] - lo[1], 1e-6)) + 0.002
        m.lathe(0, 0, [(r, z), (r + 0.005, z + 0.008), (r + 0.001, z + 0.018)], NICKEL, sides=40, cap_top=False, cap_bottom=False)
    m.lathe(0, 0, [(0.205, 0.72), (0.245, 0.725), (0.250, 0.745), (0.20, 0.765), (0.12, 0.78), (0.08, 0.79)], IRON_EDGE, sides=40)  # domed top
    m.lathe(0, 0, [(0.30, 0.10), (0.30, 0.115)], IRON_EDGE, sides=40)                  # floor plate
    m.box(0, -0.285, 0.40, 0.23, 0.03, 0.19, NICKEL)               # door frame
    m.box(0, -0.30, 0.40, 0.20, 0.02, 0.16, DOOR)                  # fire door (ember window sits on it)
    m.box(0.12, -0.32, 0.40, 0.02, 0.025, 0.06, NICKEL)            # latch handle
    m.box(0, -0.24, 0.17, 0.14, 0.03, 0.06, DOOR)                  # ash door
    m.lathe(0, 0, [(0.075, 0.79), (0.08, 0.80), (0.075, 0.84)], IRON_EDGE, sides=20)
    pipe(m, 0, 0, 0.84, 2.90)
    return m.finish("pot_belly", True)


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


if __name__ == "__main__":
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    os.makedirs(OUT, exist_ok=True)
    for build in (box_stove, pot_belly):
        o = build()
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        export(o, os.path.join(OUT, o.name + ".glb"))
        print("STOVE", o.name, "tris", tris)
