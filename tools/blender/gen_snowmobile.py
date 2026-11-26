"""
W20e: a modern mountain snowmobile at TLD fidelity. Original generic design (no make, badge, model or graphic likeness):
angular cowl and side panels, tinted shield, riser bars with hand guards, long tunnel, exposed lugged track on red
rails, A-arm front end with coil-overs, plastic skis with loop handles. Reuses the W19i kit (gen_vehicles.py) helpers
and bake, with plastic scuffs instead of rust. Slots: Body (baked), Glass (shield), Bars (steers), Lamp (emissive).
Blender: x forward, y left, z up, ground z 0. Run:
blender -b --factory-startup -P tools/blender/gen_snowmobile.py -- <repo_root>
"""
import sys, os, math, importlib.util
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("gen_vehicles", os.path.join(HERE, "gen_vehicles.py"))
gv = importlib.util.module_from_spec(spec); spec.loader.exec_module(gv)

# plastics do not rust: the bake's "rust" image becomes a pale scuff (chips read as worn, whitened plastic edges)
scuff = os.path.join(gv.ROOT, "tools", "blender", "generated", "vehicles", "scuff_grey.png")
os.makedirs(os.path.dirname(scuff), exist_ok=True)
im = bpy.data.images.new("scuff", 8, 8); im.pixels = [0.42, 0.41, 0.40, 1.0] * 64; im.filepath_raw = scuff; im.file_format = "PNG"; im.save()
gv.RUST_TEX = scuff

box, hull, cyl, strut, quad, tag = gv.box, gv.hull, gv.cyl, gv.strut, gv.quad, gv.tag
RED = (0.42, 0.07, 0.05)       # faded cowl red
BLK = (0.035, 0.036, 0.04)     # black plastic
GRY = (0.20, 0.205, 0.21)      # grey trim plastic
STL = (0.33, 0.34, 0.35)       # steel / alloy
RUB = (0.025, 0.025, 0.025)    # track rubber

def mirror(fn):
    for s in (1, -1): fn(s)

def build():
    # ---- skis: plastic plank, upturned tip, keel, red loop handle
    def ski(s):
        y = 0.50 * s
        box("ski%d" % s, 0.22, 1.50, y - 0.095, y + 0.095, 0.02, 0.06, BLK, 0.0, 0.014)
        box("skirib%d" % s, 0.40, 1.42, y - 0.02, y + 0.02, 0.06, 0.10, BLK, 0.0, 0.01)
        hull("skitip%d" % s, [(1.48, y - 0.08, 0.02), (1.48, y + 0.08, 0.02), (1.48, y - 0.08, 0.055), (1.48, y + 0.08, 0.055),
                              (1.78, y - 0.065, 0.26), (1.78, y + 0.065, 0.26), (1.74, y - 0.065, 0.29), (1.74, y + 0.065, 0.29)], BLK, 0.0, 0.01)
        box("keel%d" % s, 0.30, 1.40, y - 0.012, y + 0.012, 0.0, 0.025, STL, 0.5)
        for a, b in [((1.30, y, 0.06), (1.52, y, 0.40)), ((1.52, y, 0.40), (1.80, y, 0.33)), ((1.80, y, 0.33), (1.72, y, 0.25))]:
            strut("loop%d" % s, a, b, 0.024, RED, 1.0, 8)
        box("spindle%d" % s, 0.97, 1.08, y - 0.04, y + 0.04, 0.05, 0.36, BLK, 0.0, 0.012)
        # A-arms and coil-over
        for p0, p1 in [((1.02, 0.46 * s, 0.36), (0.88, 0.16 * s, 0.44)), ((1.02, 0.46 * s, 0.36), (1.22, 0.16 * s, 0.40)),
                       ((1.02, 0.46 * s, 0.16), (0.88, 0.16 * s, 0.28)), ((1.02, 0.46 * s, 0.16), (1.22, 0.16 * s, 0.26))]:
            strut("arm%d" % s, p0, p1, 0.014, BLK, 0.0, 8)
        strut("shock%d" % s, (1.0, 0.42 * s, 0.30), (0.86, 0.20 * s, 0.74), 0.024, STL, 0.5, 10)
        strut("spring%d" % s, (0.98, 0.39 * s, 0.36), (0.89, 0.24 * s, 0.62), 0.040, (0.06, 0.10, 0.30), 1.0, 12)
    mirror(ski)
    # ---- belly pan / bulkhead under the cowl
    hull("belly", [(0.48, 0.30, 0.30), (0.48, -0.30, 0.30), (1.32, 0.26, 0.32), (1.32, -0.26, 0.32),
                   (1.46, 0.18, 0.46), (1.46, -0.18, 0.46), (0.48, 0.34, 0.55), (0.48, -0.34, 0.55), (1.30, 0.30, 0.55), (1.30, -0.30, 0.55)], BLK, 0.0, 0.02)
    # ---- cowl: angular, pointed nose, faceted shoulders (painted)
    hull("cowl", [(1.66, 0.10, 0.60), (1.66, -0.10, 0.60), (1.60, 0.0, 0.48), (1.52, 0.20, 0.88), (1.52, -0.20, 0.88),
                  (1.20, 0.33, 1.04), (1.20, -0.33, 1.04), (0.86, 0.30, 1.10), (0.86, -0.30, 1.10), (0.62, 0.40, 1.00), (0.62, -0.40, 1.00),
                  (0.58, 0.42, 0.56), (0.58, -0.42, 0.56), (1.34, 0.33, 0.52), (1.34, -0.33, 0.52)], RED, 1.0, 0.03, 3)
    # centre spine ridge (the angular "V" of modern hoods)
    hull("spine", [(1.50, 0.06, 0.90), (1.50, -0.06, 0.90), (1.18, 0.10, 1.08), (1.18, -0.10, 1.08), (1.50, 0.0, 0.94), (1.18, 0.0, 1.12)], RED, 1.0, 0.01)
    strut("bumper", (1.70, 0.24, 0.46), (1.70, -0.24, 0.46), 0.016, STL, 0.5, 8)
    for s_ in (1, -1):
        strut("bumpside%d" % s_, (1.70, 0.24 * s_, 0.46), (1.52, 0.30 * s_, 0.40), 0.016, STL, 0.5, 8)
    # headlight band: a dark recess across the nose with two lenses (Lamp slot)
    hull("lampband", [(1.46, 0.23, 0.70), (1.46, -0.23, 0.70), (1.58, 0.14, 0.64), (1.58, -0.14, 0.64),
                      (1.44, 0.24, 0.80), (1.44, -0.24, 0.80), (1.55, 0.15, 0.76), (1.55, -0.15, 0.76)], BLK, 0.0, 0.008)
    for s in (1, -1):
        quad("lamp%d" % s, [(1.565, 0.035 * s, 0.665), (1.48, 0.20 * s, 0.705), (1.47, 0.20 * s, 0.77), (1.555, 0.035 * s, 0.745)][::s], (0.9, 0.88, 0.8), 0.0, "Lamp", 0.006)
    # side panels (black) with a grey trim insert and a red accent flash - generic graphic, no lettering
    def side(s):
        hull("panel%d" % s, [(0.46, 0.41 * s, 0.40), (1.18, 0.37 * s, 0.40), (1.30, 0.345 * s, 0.56), (0.46, 0.43 * s, 0.86),
                             (0.95, 0.42 * s, 0.86), (0.46, 0.36 * s, 0.40), (1.18, 0.31 * s, 0.40), (0.95, 0.36 * s, 0.86)], BLK, 0.0, 0.015)
        hull("trim%d" % s, [(0.56, 0.437 * s, 0.50), (0.98, 0.418 * s, 0.50), (0.56, 0.437 * s, 0.74), (0.86, 0.428 * s, 0.74),
                            (0.56, 0.425 * s, 0.50), (0.98, 0.406 * s, 0.50), (0.56, 0.425 * s, 0.74), (0.86, 0.416 * s, 0.74)], GRY, 0.0, 0.006)
        hull("flash%d" % s, [(0.50, 0.445 * s, 0.78), (0.70, 0.440 * s, 0.84), (1.02, 0.426 * s, 0.56), (0.92, 0.430 * s, 0.52),
                             (0.50, 0.432 * s, 0.78), (0.70, 0.428 * s, 0.84), (1.02, 0.414 * s, 0.56), (0.92, 0.418 * s, 0.52)], RED, 1.0, 0.004)
        for k in range(3):   # side vents: dark slots in the panel
            x = 0.62 + k * 0.10
            box("vent%d%d" % (s, k), x, x + 0.06, 0.428 * s - 0.008, 0.428 * s + 0.008, 0.80 - k * 0.04, 0.95 - k * 0.05, (0.01, 0.01, 0.012), 0.0)
    mirror(side)
    # W25 S10: a utility touring shield (the rider looks over its top edge, it takes the wind off the chest):
    # three facets wrapping back at the sides, raked steeply, on a black mounting rim
    SH = [(0.93, 0.30, 0.99), (1.03, 0.16, 1.01), (1.03, -0.16, 1.01), (0.93, -0.30, 0.99)]
    ST = [(0.66, 0.27, 1.45), (0.77, 0.14, 1.49), (0.77, -0.14, 1.49), (0.66, -0.27, 1.45)]
    for i in range(3):
        quad("shield%d" % i, [SH[i], SH[i + 1], ST[i + 1], ST[i]], (0.05, 0.06, 0.07), 0.0, "Glass", 0.006)
    for i in range(3):
        strut("shieldrim%d" % i, SH[i], SH[i + 1], 0.012, BLK, 0.0, 6)
    # gauge pod on the bar riser: a black cowl, a pale dial facing the rider, a red needle, two idiot lamps
    hull("pod", [(0.72, 0.10, 1.02), (0.72, -0.10, 1.02), (0.86, 0.12, 1.00), (0.86, -0.12, 1.00),
                 (0.70, 0.09, 1.12), (0.70, -0.09, 1.12), (0.82, 0.11, 1.16), (0.82, -0.11, 1.16)], BLK, 0.0, 0.01)
    quad("dial", [(0.705, 0.065, 1.055), (0.705, -0.065, 1.055), (0.745, -0.065, 1.13), (0.745, 0.065, 1.13)][::-1], (0.62, 0.62, 0.58), 0.0, "Body", 0.003)
    box("needle", 0.712, 0.722, -0.004, 0.004, 1.08, 1.12, (0.55, 0.05, 0.03), 1.0)
    for s_ in (1, -1):
        box("idiot%d" % s_, 0.70, 0.71, 0.08 * s_ - 0.008, 0.08 * s_ + 0.008, 1.06, 1.075, (0.15, 0.28, 0.08) if s_ > 0 else (0.35, 0.18, 0.02), 1.0)
    # hood vents: two black louvred inserts either side of the spine
    for s_ in (1, -1):
        hull("hoodvent%d" % s_, [(1.30, 0.10 * s_, 1.035), (1.30, 0.24 * s_, 1.005), (1.04, 0.12 * s_, 1.085), (1.04, 0.27 * s_, 1.06),
                                 (1.30, 0.10 * s_, 1.045), (1.30, 0.24 * s_, 1.015), (1.04, 0.12 * s_, 1.095), (1.04, 0.27 * s_, 1.07)], (0.012, 0.012, 0.014), 0.0)
        for k in range(4):
            x = 1.08 + k * 0.055
            box("louvre%d%d" % (s_, k), x, x + 0.012, (0.115 if s_ > 0 else -0.255), (0.255 if s_ > 0 else -0.115), 1.04 + (1.30 - x) * 0.12, 1.052 + (1.30 - x) * 0.12, BLK, 0.0)
    # ---- bars (steer as one part): riser, bar, grips, hand guards, throttle block
    strut("riser", (0.62, 0.0, 0.96), (0.50, 0.0, 1.20), 0.022, BLK, 0.0, 10).__setitem__("slot", "Bars")
    for o in [strut("bar", (0.50, -0.44, 1.22), (0.50, 0.44, 1.22), 0.014, STL, 0.5, 10)]: o["slot"] = "Bars"
    for s in (1, -1):
        g = cyl("grip%d" % s, (0.50, 0.38 * s, 1.22), 0.019, 0.13, "y", RUB, 0.0, 12); g["slot"] = "Bars"
        hg = hull("guard%d" % s, [(0.56, 0.30 * s, 1.18), (0.56, 0.46 * s, 1.20), (0.62, 0.44 * s, 1.27), (0.60, 0.32 * s, 1.27),
                                  (0.54, 0.30 * s, 1.20), (0.54, 0.46 * s, 1.22), (0.58, 0.44 * s, 1.29), (0.58, 0.32 * s, 1.29)], BLK, 0.0, 0.006)
        hg["slot"] = "Bars"
    tb = box("throttle", 0.47, 0.53, -0.32, -0.27, 1.20, 1.25, BLK, 0.0, 0.006); tb["slot"] = "Bars"
    # thumb throttle paddle (right), brake lever + master cylinder (left), crossbar pad, kill switch
    th = box("thumbpaddle", 0.42, 0.47, -0.31, -0.29, 1.215, 1.235, BLK, 0.0, 0.004); th["slot"] = "Bars"
    bl = strut("brakelever", (0.53, 0.29, 1.23), (0.55, 0.43, 1.24), 0.008, STL, 0.5, 6); bl["slot"] = "Bars"
    mc = box("mastercyl", 0.47, 0.53, 0.26, 0.31, 1.22, 1.27, BLK, 0.0, 0.006); mc["slot"] = "Bars"
    bp = box("barpad", 0.47, 0.53, -0.12, 0.12, 1.20, 1.255, (0.05, 0.05, 0.055), 0.0, 0.015); bp["slot"] = "Bars"
    ks = box("killsw", 0.48, 0.51, 0.17, 0.20, 1.235, 1.27, (0.40, 0.04, 0.03), 1.0, 0.004); ks["slot"] = "Bars"
    # ---- seat (two-tone), tunnel, running boards, rear bumper, flap
    hull("seat", [(-0.80, 0.19, 0.62), (-0.80, -0.19, 0.62), (0.40, 0.22, 0.66), (0.40, -0.22, 0.66),
                  (-0.78, 0.17, 0.84), (-0.78, -0.17, 0.84), (0.20, 0.20, 0.90), (0.20, -0.20, 0.90), (0.46, 0.14, 0.86), (0.46, -0.14, 0.86)], BLK, 0.0, 0.05, 4)
    box("seatside", -0.6, 0.35, -0.225, 0.225, 0.60, 0.70, GRY, 0.0, 0.02)
    box("tunnel", -2.15, 0.45, -0.24, 0.24, 0.38, 0.62, BLK, 0.0, 0.012)
    box("tunnelstripe", -2.10, 0.20, -0.243, 0.243, 0.52, 0.56, RED, 1.0, 0.004)
    for s in (1, -1):
        box("board%d" % s, -0.70, 0.40, 0.24 * s if s > 0 else -0.42, 0.42 if s > 0 else -0.24, 0.36, 0.385, STL, 0.5, 0.004)
        for k in range(5):   # board cleats
            x = -0.62 + k * 0.24
            box("cleat%d%d" % (s, k), x, x + 0.03, 0.26 * s if s > 0 else -0.41, 0.41 if s > 0 else -0.26, 0.385, 0.40, STL, 0.5)
        strut("bump%d" % s, (-2.15, 0.22 * s, 0.56), (-2.40, 0.18 * s, 0.46), 0.016, STL, 0.5, 8)
    strut("bumpx", (-2.40, -0.18, 0.46), (-2.40, 0.18, 0.46), 0.016, STL, 0.5, 8)
    box("flap", -2.22, -2.19, -0.22, 0.22, 0.18, 0.48, RUB, 0.0)
    box("taillamp", -2.17, -2.14, -0.08, 0.08, 0.57, 0.60, (0.35, 0.02, 0.02), 1.0)
    # ---- track: belt around the rails, lugs top and bottom, red rails, idlers, rear coil
    box("belt", -1.95, 0.38, -0.19, 0.19, 0.05, 0.34, (0.05, 0.05, 0.052), 0.0, 0.02)
    for k in range(26):
        x = -1.92 + k * 0.088
        box("lugb%d" % k, x, x + 0.035, -0.19, 0.19, -0.01, 0.05, (0.07, 0.07, 0.07), 0.0)
        box("lugt%d" % k, x, x + 0.035, -0.19, 0.19, 0.34, 0.37, (0.07, 0.07, 0.07), 0.0)
    for s in (1, -1):
        box("rail%d" % s, -1.85, 0.25, 0.10 * s - 0.018, 0.10 * s + 0.018, 0.10, 0.20, RED, 1.0, 0.008)
        cyl("idler%d" % s, (-1.85, 0.14 * s, 0.12), 0.085, 0.05, "y", GRY, 0.0, 16)
        cyl("bogie%d" % s, (-0.70, 0.14 * s, 0.11), 0.06, 0.04, "y", GRY, 0.0, 14)
        strut("rcoil%d" % s, (-1.20, 0.10 * s, 0.18), (-0.80, 0.10 * s, 0.34), 0.03, STL, 0.5, 10)
        for a, b in [((-1.80, 0.205 * s, 0.13), (-0.15, 0.205 * s, 0.13)), ((-1.45, 0.205 * s, 0.13), (-1.05, 0.205 * s, 0.32)),
                     ((-0.55, 0.205 * s, 0.13), (-0.25, 0.205 * s, 0.33)), ((-0.15, 0.205 * s, 0.13), (0.25, 0.205 * s, 0.24))]:
            strut("skid%d" % s, a, b, 0.022, RED, 1.0, 8)
    cyl("driveshaft", (0.30, 0.0, 0.22), 0.11, 0.42, "y", BLK, 0.0, 16)
    gv.build_and_bake("snowmobile", 77, -0.4)

if __name__ == "__main__":
    gv.reset(); gv.PARTS.clear()
    # build_and_bake must not wipe the scuff image we just saved; it reloads gv.RUST_TEX by path
    build()
