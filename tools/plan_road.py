"""
W25 S7: offline road planner -> brave-and-cold/data/maps/valley_b/road_route.json (RoadNet.plan loads it).

The old in-game planner ran A* on 8 m cells with a per-cell *terrain slope* cost (limit raised to 28 deg when stuck)
and Chaikin-smoothed the stair-stepped result: the road went straight up the 200 m hill at 30-59 % grade with
785 m of bends tighter than 25 m radius (Troy: "relatively impossible for a vehicle to drive on").

This plans like a road engineer: a heading-lattice A* (48 headings, 7.5 deg) whose moves are drivable arcs -
  straight 12 m | 7.5 / 15 / 22.5 deg over 12 m (R 92 / 46 / 31 m) | a HAIRPIN (180 deg landing, R 16 m, costly,
  judged on the grade between its ends: RoadNet.grade_terrain benches it level)
costed on the grade ALONG the road over ~10 m-smoothed ground (free to 6 %, rising to 10 %, steep to 12 %, refused
above G_MAX), sidehill benching, water (bridges only where forced), forest and turning. Search inside the refuge
boundary (|x|, |z| < 900).

Hybrid: the valley road the world was laid out on (hamlet, huts, store, the lookout join) is kept; only the climb
from where the old road leaves the valley floor near waypoint 2 to ~30 m past waypoint 3 is re-planned, joined
heading-continuously. Result (valley_b): the climb is a switchback road with 5 hairpins up the NW face, 5.7 km in all
(was 2.55); p90 grade 11.8 % (was 38 %); in game the bench evens the rest to <= 11 % where cut / fill stays <= 5 m.

Input: the old centreline, dumped by tests/visual/dump_road.gd (godot --headless ... -- with `road=grid`).
Run: python3 tools/plan_road.py <road_points.json> [g_max=0.13]   (numpy, PIL; ~40 min, ~3.5 GB)
"""
import heapq, json, math, sys, os
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "brave-and-cold")
MAP = os.path.join(ROOT, "data", "maps", "valley_b")
WAYPOINTS = [(-760, 420), (-420, 330), (-90, 205), (260, 40), (640, -240)]   # = RoadNet.WAYPOINTS
NH = 48                 # headings (7.5 deg: a 10 % traverse across a 55 % face needs a heading ~10 deg off the contour)
STEP = 12.0             # primitive length (m)
KEY = 3.0               # closed-set position resolution (m)
G_FREE, G_SOFT, G_HARD, G_MAX = 0.06, 0.10, 0.12, 0.14
HALF = 1024

meta = json.load(open(os.path.join(MAP, "meta.json")))
H = np.fromfile(os.path.join(MAP, "height.r16"), dtype="<u2").reshape(2048, 2048).astype(np.float32)
H = meta["z_min_m"] + H / 65535.0 * (meta["z_max_m"] - meta["z_min_m"])
# The DESIGN ground: the road is benched into the slope (RoadNet.grade_terrain: cut + fill to a smooth profile), so
# its grade follows the ground averaged over tens of metres, not the 1 m lidar - a 5 m river bank or a gully lip is
# cut through, not climbed. Box-blur BLUR m, 3 passes (~gaussian sigma BLUR / 2).
BLUR = 9
for _ in range(3):
    for ax in (0, 1):
        r = BLUR // 2
        c = np.cumsum(np.pad(H, [(r, r) if a == ax else (0, 0) for a in (0, 1)], mode="edge"), axis=ax, dtype=np.float64)
        c = np.concatenate([np.zeros_like(c.take([0], axis=ax)), c], axis=ax)
        H = ((c.take(range(BLUR, c.shape[ax]), axis=ax) - c.take(range(0, c.shape[ax] - BLUR), axis=ax)) / BLUR).astype(np.float32)
water = np.asarray(Image.open(os.path.join(MAP, "water_mask.png")).convert("L")) > 127
_ice = os.path.join(MAP, "ice_mask.png")
if os.path.exists(_ice):   # the frozen lake is flat and free to grade: it was crossed in a straight line
    water = water | (np.asarray(Image.open(_ice).convert("L")) > 127)
canopy = np.asarray(Image.open(os.path.join(MAP, "canopy.png")).convert("L")).astype(np.float32) / 255.0


def hgt(x, z):
    px = min(max(x + HALF, 0.0), 2046.0); pz = min(max(z + HALF, 0.0), 2046.0)
    x0 = int(px); z0 = int(pz); fx = px - x0; fz = pz - z0
    r0 = H[z0, x0] * (1 - fx) + H[z0, x0 + 1] * fx
    r1 = H[z0 + 1, x0] * (1 - fx) + H[z0 + 1, x0 + 1] * fx
    return r0 * (1 - fz) + r1 * fz


def wet(x, z):
    return water[int(min(max(z + HALF, 0), 2047)), int(min(max(x + HALF, 0), 2047))]


def can(x, z):
    return canopy[int(min(max(z + HALF, 0), 2047)), int(min(max(x + HALF, 0), 2047))]


# motion primitives per heading: (turn, end dx, dz, new heading, [sample points], kind)
#   turns of 0 / 1 / 2 / 3 headings over 12 m (straight, R 92, R 46, R 31 m) and a HAIRPIN: a 180 deg landing of
#   radius 16 m (RoadNet.grade_terrain benches it flat), judged on the grade between its ends only
HP_R = 16.0
PRIMS = []
for h in range(NH):
    a0 = h * 2 * math.pi / NH
    row = []
    for turn in (0, -1, 1, -2, 2, -3, 3):
        da = turn * 2 * math.pi / NH
        pts = []
        n = 4
        x = z = 0.0
        for k in range(1, n + 1):
            a = a0 + da * (k - 0.5) / n
            x += math.cos(a) * STEP / n; z += math.sin(a) * STEP / n
            pts.append((x, z))
        row.append((turn, x, z, (h + turn) % NH, pts, "arc"))
    for side in (-1, 1):
        # centre HP_R to the side; sweep 180 deg
        cxo, czo = -math.sin(a0) * HP_R * side, math.cos(a0) * HP_R * side
        pts = []
        for k in range(1, 13):
            t = math.pi * k / 12
            ang = a0 - side * math.pi / 2 + side * t
            pts.append((cxo + math.cos(ang) * HP_R, czo + math.sin(ang) * HP_R))
        ex, ez = pts[-1]
        row.append((side * 99, ex, ez, (h + NH // 2) % NH, pts, "hairpin"))
    PRIMS.append(row)

AVOID = {}   # (x // 8, z // 8) -> [(x, z)]: kept road the re-planned stretch must not cross or crowd (14 m)
AVOID_R = 14.0


def crowded(x, z):
    for ox in (-2, -1, 0, 1, 2):
        for oz in (-2, -1, 0, 1, 2):
            for (ax, az) in AVOID.get((int(x // 8) + ox, int(z // 8) + oz), ()):
                if (ax - x) ** 2 + (az - z) ** 2 < AVOID_R * AVOID_R:
                    return True
    return False


BOX = [0.0, 0.0, 990.0]   # search box (centre x, z, half size); the climb is held near its hill
TURN_COST = {0: 0.0, 1: 1.0, -1: 1.0, 2: 2.5, -2: 2.5, 3: 6.0, -3: 6.0, 99: 140.0, -99: 140.0}


def edge_cost(x, z, y0, prim):
    turn, dx, dz, nh, pts, kind = prim
    L = STEP if kind == "arc" else math.pi * HP_R
    cost = L
    px, pz, py = x, z, y0
    a = math.atan2(dz, dx)
    sx, sz = -math.sin(a), math.cos(a)
    ey = hgt(x + dx, z + dz)
    g = abs(ey - y0) / L             # grade over the whole move (a hairpin: end to end along its 50 m arc)
    if abs(x + dx - BOX[0]) > BOX[2] or abs(z + dz - BOX[1]) > BOX[2]:
        return None, None
    # a hairpin is built on a landing: its 12 m arc may run steeper for a moment (cost below), never a straight
    if g > G_MAX:
        return None, None
    for (ox, oz) in pts:
        qx, qz = x + ox, z + oz
        if abs(qx) > 990 or abs(qz) > 990:
            return None, None
        if AVOID and crowded(qx, qz):
            return None, None
        qy = hgt(qx, qz)
        seg = math.hypot(qx - px, qz - pz)
        if g > G_FREE:
            cost += seg * (min(g, G_SOFT) - G_FREE) * 6.0    # 10 % is a normal climbing grade (x40 sent it on 2 km detours)
        if g > G_SOFT:
            cost += seg * (g - G_SOFT) * 400.0
        if g > G_HARD:
            cost += seg * 6.0
        # side slope: cut / fill across a 7 m formation
        side = abs(hgt(qx + sx * 4, qz + sz * 4) - hgt(qx - sx * 4, qz - sz * 4)) / 8.0
        if side > 0.35 and kind == "arc":   # sidehill bench: normal on a mountain road, costly on a cliff
            cost += seg * (side - 0.35) * 4.0
        if wet(qx, qz):
            cost += seg * 25.0
        cost += seg * can(qx, qz) * 0.25
        px, pz, py = qx, qz, qy
    return cost + TURN_COST[turn], ey


def astar(x, z, hs, gx, gz, wgt=1.25, gmax=None):
    """Heading-lattice A* from (x, z) leaving with any of the headings `hs` to within 8 m of (gx, gz).
    Returns (centreline samples, end state)."""
    global G_MAX
    keep = G_MAX
    if gmax is not None: G_MAX = gmax
    sy = hgt(x, z)
    def key(x_, z_, h_): return (int(round(x_ / KEY)), int(round(z_ / KEY)), h_)
    openq = [(0.0, 0.0, x, z, hh, sy, None) for hh in hs]
    best = {key(x, z, hh): 0.0 for hh in hs}
    parent = {}
    nodes = 0
    found = None
    while openq:
        f, g, cx, cz, ch, cy, par = heapq.heappop(openq)
        k = key(cx, cz, ch)
        if k in parent:
            continue
        parent[k] = par
        nodes += 1
        if math.hypot(gx - cx, gz - cz) < 12.0:
            found = (k, cx, cz, ch); break
        for prim in PRIMS[ch]:
            c, ny = edge_cost(cx, cz, cy, prim)
            if c is None:
                continue
            nx, nz, nh = cx + prim[1], cz + prim[2], prim[3]
            nk = key(nx, nz, nh)
            ng = g + c
            if nk in parent or ng >= best.get(nk, 1e18):
                continue
            best[nk] = ng
            heapq.heappush(openq, (ng + wgt * math.hypot(gx - nx, gz - nz), ng, nx, nz, nh, ny, (k, cx, cz, prim)))
    G_MAX = keep
    if found is None:
        return None, None, nodes
    chain = []
    k = found[0]
    while parent[k] is not None:
        pk, px, pz, prim = parent[k]
        chain.append((px, pz, prim)); k = pk
    chain.reverse()
    out = [(x, z)]
    for (px, pz, prim) in chain:
        for (ox, oz) in prim[4]:
            out.append((px + ox, pz + oz))
    return out, (found[1], found[2], found[3]), nodes


def heading_of(dx, dz):
    return int(round(math.atan2(dz, dx) / (2 * math.pi / NH))) % NH


def smooth_resample(P, passes=6):
    P = np.array(P, dtype=float)
    for _ in range(passes):
        Q = P.copy(); Q[1:-1] = 0.25 * P[:-2] + 0.5 * P[1:-1] + 0.25 * P[2:]; P = Q
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    s = np.arange(0, d[-1], 2.5)
    return np.c_[np.interp(s, d, P[:, 0]), np.interp(s, d, P[:, 1])], d[-1]


def refine(i0, i1, gmax=None, half=260.0):
    """Re-plan route samples i0..i1 of the current road_route.json in place (a steep stretch the hybrid pass kept),
    joined heading-continuously at both ends."""
    doc = json.load(open(os.path.join(MAP, "road_route.json")))
    old = np.array(doc["points"])
    sx, sz = old[i0]; t = old[i0 + 1] - old[i0 - 1]
    gx, gz = old[i1]
    BOX[0], BOX[1] = (sx + gx) / 2, (sz + gz) / 2; BOX[2] = half
    for (ax, az) in list(old[:max(i0 - 8, 0)]) + list(old[i1 + 8:]):
        AVOID.setdefault((int(ax // 8), int(az // 8)), []).append((float(ax), float(az)))
    h0 = heading_of(t[0], t[1])
    seg, end, nodes = astar(sx, sz, [(h0 - 1) % NH, h0, (h0 + 1) % NH], gx, gz, gmax=gmax)
    if seg is None:
        print("NO PATH refine, nodes", nodes); sys.exit(1)
    print("refine %d-%d: %d nodes, %d samples" % (i0, i1, nodes, len(seg)))
    P = list(map(tuple, old[:i0])) + seg + list(map(tuple, old[i1 + 1:]))
    R, L = smooth_resample(P, 8)
    doc["points"] = [[round(float(p[0]), 2), round(float(p[1]), 2)] for p in R]
    doc["note"] += "; refined %d-%d" % (i0, i1)
    json.dump(doc, open(os.path.join(MAP, "road_route.json"), "w"))
    print("ROUTE points", len(R), "length", round(float(L)))


if __name__ == "__main__":
    if sys.argv[1] == "refine":   # python3 tools/plan_road.py refine <i0> <i1> [g_max]
        refine(int(sys.argv[2]), int(sys.argv[3]), float(sys.argv[4]) if len(sys.argv) > 4 else None); sys.exit(0)
    # Hybrid (keeps the valley road the world was laid out on): the old centreline (dump_road.gd) is kept on the flat
    # valley segments, the climb between waypoints 2 and 3 is re-planned on the lattice, joined heading-continuously.
    old = np.array(json.load(open(sys.argv[1])))
    gmax = float(sys.argv[2]) if len(sys.argv) > 2 else None
    idx = [int(np.argmin(np.linalg.norm(old - np.array(w), axis=1))) for w in WAYPOINTS]
    a, b = idx[2], idx[3]
    # keep the valley road until the climb starts (old road first rises 3 m above waypoint 2's ground), rejoin ~30 m
    # after waypoint 3
    y2 = hgt(*old[a])
    a0 = a
    while a0 < b and hgt(*old[a0]) < y2 + 3.0: a0 += 1
    a0 = max(a0 - 10, 1); b0 = min(b + 12, len(old) - 2)
    sx, sz = old[a0]; t = old[a0 + 1] - old[a0 - 1]
    cx, cz = old[a0:b0 + 1].mean(axis=0)
    BOX[0], BOX[1] = 0.0, 0.0; BOX[2] = 900.0   # inside the refuge boundary
    h0 = heading_of(t[0], t[1])
    gx, gz = old[b0]
    seg, end, nodes = astar(sx, sz, [(h0 - 1) % NH, h0, (h0 + 1) % NH], gx, gz, gmax=gmax)
    if seg is None:
        print("NO PATH climb, nodes", nodes); sys.exit(1)
    print("climb: %d nodes, %d samples" % (nodes, len(seg)))
    P = list(map(tuple, old[:a0])) + seg + list(map(tuple, old[b0 + 1:]))
    R, L = smooth_resample(P, 8)
    json.dump({"note": "W25 S7 tools/plan_road.py - drivable centreline (world x, z), 2.5 m; valley kept, climb re-planned",
               "waypoints": WAYPOINTS, "points": [[round(float(p[0]), 2), round(float(p[1]), 2)] for p in R]},
              open(os.path.join(MAP, "road_route.json"), "w"))
    print("ROUTE points", len(R), "length", round(float(L)))
