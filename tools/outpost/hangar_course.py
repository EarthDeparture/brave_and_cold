"""Original Northwind boarding trainer. Coordinates are metres in the hangar's local frame."""
from math import atan2, cos, hypot, pi, radians, sin


def sign(b, x, y, z, width, height, tile, normal=(0, 0, 1)):
    tx, tz = normal[2], -normal[0]
    points = [[x + tx * u * width, y + v * height, z + tz * u * width]
              for u, v in ((-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5))]
    u, v = (tile % 4) / 4, (3 - tile // 4) / 4
    gutter = 3 / 1024
    uv = [(u + a, v + c) for a, c in ((gutter, gutter), (.25 - gutter, gutter),
          (.25 - gutter, .25 - gutter), (gutter, .25 - gutter))]
    b.face("HangarPrint", points, uv, normal)


def add_boarding_course(b, floor):
    # Low mock bulkheads sit independently of the hangar shell. Heights match the visible panels.
    blockers = []

    def box(x, y, z, sx, sy, sz, material, row="conc"):
        b.box([x, floor + y, z], [sx, sy, sz], row, mat=material, bottom=True)

    def block(x, z, sx, sz, bottom, top, material, row="conc", walk=True):
        box(x, (bottom + top) / 2, z, sx, top - bottom, sz, material, row)
        blockers.append([x - sx / 2, floor + bottom, z - sz / 2, sx, top - bottom, sz, walk])

    def rail(x, z0, z1, y0, y1):
        length = hypot(z1 - z0, y1 - y0)
        pitch = -atan2(y1 - y0, z1 - z0)
        for height, thick in ((.5, .043), (1.05, .065)):
            b.rbox([x, floor + (y0 + y1) / 2 + height, (z0 + z1) / 2],
                   [.065, thick, length], "Yellow", pitch=pitch)
        for t in (0, .5):   # adjoining segments share end posts
            y, z = y0 + (y1 - y0) * t, z0 + (z1 - z0) * t
            box(x, y + .51, z, .075, 1.04, .08, "Steel")
            box(x, y + .025, z, .17, .035, .18, "Dark")

    def tread(points, repeat):
        b.face("HangarDeck", points, [(p[0] * repeat, p[2] * repeat) for p in points], (0, 1, 0))

    def handwheel(x, y, z, radius):
        rings = [(radius, x - .015), (radius - .023, x - .015),
                 (radius - .023, x + .015), (radius, x + .015)]
        for i in range(16):
            a, c = i * pi / 8, (i + 1) * pi / 8
            for j in range(4):
                r0, x0 = rings[j]
                r1, x1 = rings[(j + 1) % 4]
                v = [[xx, floor + y + r * cos(t), z + r * sin(t)]
                     for r, xx, t in ((r0, x0, a), (r0, x0, c), (r1, x1, c), (r1, x1, a))]
                n = (-1, 0, 0) if j == 0 else (1, 0, 0) if j == 2 else (
                    0, cos((a + c) / 2) * (j - 2), sin((a + c) / 2) * (j - 2))
                b.face("Red", v, hint=n)
        box(x, y, z, .023, radius * 1.8, .021, "Red")
        box(x, y, z, .023, .021, radius * 1.8, "Red")
        b.cyl([x - .025, floor + y, z], [x + .17, floor + y, z], .035, 10, "conc", mat="Steel")

    # Briefing station and the crew's paper trail, on the entrant's left.
    b.desk([-5.8, floor, 10.1], [3.0, .94, 1.35], "Olive", top="Wood")
    box(-5.8, .945, 10.10, 1.75, .014, .87, "Felt")
    y = floor + .955
    b.face("Map", [[-6.51, y, 10.46], [-5.27, y, 10.46], [-5.27, y, 9.74],
                   [-6.51, y, 9.74]], [(0, 0), (1, 0), (1, 1), (0, 1)], (0, 1, 0))
    b.rbox([-4.73, floor + .967, 10.34], [.30, .025, .41], "PaperB", yaw=radians(12))
    b.rbox([-4.74, floor + .985, 10.34], [.235, .006, .335], "Paper", yaw=radians(12))
    box(-4.75, .994, 10.18, .12, .014, .035, "Steel")
    b.cyl([-6.97, floor + .94, 10.45], [-6.97, floor + 1.06, 10.45], .051, 12, "conc", mat="White")
    box(-6.91, 1.005, 10.45, .065, .03, .027, "White")
    for x in (-6.7, -5.25):
        # Chairs turned toward the aisle and tucked inside their collision footprints.
        for xx in (x - .16, x + .16):
            for zz in (9.13, 9.47):
                box(xx, .22, zz, .032, .44, .032, "Steel")
            box(xx, .65, 9.13, .032, .52, .032, "Steel")
        block(x, 9.30, .43, .45, .42, .49, "Olive")
        box(x, .82, 9.13, .42, .21, .045, "Olive")
    block(-7.76, 9.92, .78, .57, 0, 1.02, "Olive")
    for y in (.2, .49, .79):
        box(-7.76, y, 10.213, .21, .048, .025, "Dark")
    for x in (-7.45, -4.15):
        box(x, 1.03, 8.10, .065, 2.06, .09, "Steel")
        block(x, 8.10, .22, .52, 0, .10, "Steel")
    box(-5.8, 1.55, 8.10, 3.35, 1.06, .095, "Wood")
    sign(b, -5.18, floor + 1.55, 8.151, 1.95, .96, 0)
    b.face("Map", [[-7.38, floor + 1.08, 8.152], [-6.27, floor + 1.08, 8.152],
                   [-6.27, floor + 2.02, 8.152], [-7.38, floor + 2.02, 8.152]],
           [(0, 0), (1, 0), (1, 1), (0, 1)], (0, 0, 1))
    sign(b, -7.76, floor + .91, 10.208, .43, .15, 15)
    b.meta["reads"].append({"id": "boarding_brief", "name": "Read the boarding drill sheet",
                            "pos": [-5.65, floor + 1.0, 10.25]})

    # The ramp and deck share exact vertices and the same height profile as the walk surface.
    deck_x0, deck_x1 = 3.10, 5.10
    profile = ((1.95, 0), (5.15, 1.20), (7.00, 1.20), (10.25, 0))
    for (z0, y0), (z1, y1) in zip(profile, profile[1:]):
        for x0, x1 in ((deck_x0, deck_x0 + .08), (deck_x0 + .08, deck_x1 - .08),
                       (deck_x1 - .08, deck_x1)):
            points = [[x0, floor + y1, z1], [x1, floor + y1, z1],
                      [x1, floor + y0, z0], [x0, floor + y0, z0]]
            if x1 - x0 > .1:
                tread(points, 3.0)
            else:
                b.face("Dark", points, hint=(0, 1, 0))
        count = max(1, round((z1 - z0) / .34))
        for i in range(1, count):
            t = i / count
            box(4.10, y0 + (y1 - y0) * t + .003, z0 + (z1 - z0) * t, 1.83, .008, .024, "Steel")
        for x in (deck_x0, deck_x1):
            rail(x, z0, z1, y0, y1)
            # Closed stringers and swept collision keep the flank inaccessible from ground level.
            points = [[x, floor, z0], [x, floor, z1]]
            if y1 > 0: points.append([x, floor + y1, z1])
            if y0 > 0: points.append([x, floor + y0, z0])
            outward = -1 if x == deck_x0 else 1
            b.wall(points, "olive", mat="TrimIn", hint=(outward, 0, 0))
        for x in (deck_x0, deck_x1):
            blockers.append([x - .052, floor, z0, .104, 1.2, z1 - z0, True])
    for x in (deck_x0, deck_x1):
        box(x, .51, 10.25, .075, 1.04, .08, "Steel")
    for x in (3.25, 4.95):
        box(x, .60, 6.25, .10, 1.2, .11, "Dark")
    box(4.10, 1.05, 6.25, 1.9, .13, .13, "Dark")
    # Standalone drill controls are attached to a rail post and the return aisle.
    box(5.08, 1.79, 6.55, .13, 1.18, .13, "Steel")
    box(5.04, 2.18, 6.55, .22, .24, .34, "Dark")
    sign(b, 4.926, floor + 2.18, 6.55, .32, .23, 8, (-1, 0, 0))

    west, east, rear, front = 1.85, 8.0, -13.35, 5.15
    skin = "TrimIn"

    def panel(z, x0, x1, bottom, top, walk=True):
        block((x0 + x1) / 2, z, x1 - x0, .12, bottom, top, skin, "ply", walk)
        if bottom == 0:
            # Kick plate, studs and bolted corner trim read as a portable framed set.
            box((x0 + x1) / 2, .19, z, x1 - x0, .38, .147, "Olive")
            for i in range(max(1, round((x1 - x0) / .86)) + 1):
                x = x0 + .025 + (x1 - x0 - .05) * i / max(1, round((x1 - x0) / .86))
                box(x, top / 2, z, .05, top, .17, "CabSill")

    def bulkhead(z, left, right, threshold, height):
        panel(z, west, left, 0, height)
        panel(z, right, east, 0, height)
        header = threshold + 2.05
        panel(z, left, right, header, height, False)
        for x in (left - .035, right + .035):
            box(x, (threshold + header) / 2, z, .07, header - threshold, .22, "Steel")
            for y in (threshold + .18, threshold + 1.05, header - .19):
                box(x, y, z + .12, .045, .07, .035, "Dark")
        box((left + right) / 2, header - .02, z, right - left, .06, .22, "Steel")
        for x, tilt in ((left + .094, -35), (right - .094, 35)):
            b.rbox([x, floor + header - .075, z], [.26, .075, .215], "Steel", roll=radians(tilt))
        for x in (left + .17, right - .17):
            box(x, header + .075, z + .09, .24, .065, .04, "Yellow")

    bulkhead(front, 3.04, 5.16, 1.20, 3.68)
    # The first hatch leaves a full metre beyond the descending ramp's rails for a lateral turn.
    for z, left, right in ((.85, 6.20, 7.86), (-3.30, 2.54, 4.36), (-8.00, 6.13, 7.82)):
        bulkhead(z, left, right, 0, 2.64)
    panel(rear, west, east, 0, 2.64)
    for x, spans in ((west, ((rear, -12.77), (-11.05, front))), (east, ((rear, front),))):
        for z0, z1 in spans:
            block(x, (z0 + z1) / 2, .14, z1 - z0, 0, 2.64, skin, "ply")
            box(x, .185, (z0 + z1) / 2, .165, .37, z1 - z0, "Olive")
            box(x, 2.62, (z0 + z1) / 2, .19, .085, z1 - z0 + .02, "Steel")
            for i in range(round(z1 - z0) + 1):
                z = z0 + (z1 - z0) * i / max(1, round(z1 - z0))
                box(x, 1.30, z, .205, 2.60, .062, "CabSill")
                if x == west and z > 2.3:
                    box(x - .25, .063, z, .50, .125, .14, "Olive")
    block(west, -11.91, .14, 1.72, 2.05, 2.64, skin, "ply", False)
    for z in (-12.79, -11.03):
        box(west, 1.03, z, .23, 2.06, .073, "Steel")
    box(west, 2.065, -11.91, .24, .06, 1.72, "Steel")
    sign(b, 6.45, floor + 2.62, front + .096, 1.42, .64, 1)
    sign(b, 3.91, floor + 3.47, front + .098, 1.32, .43, 9)
    sign(b, west + .116, floor + 2.36, -11.91, 1.26, .43, 10, (1, 0, 0))

    # Partial covered compartments give the drop from the open deck a distinct, low interior silhouette.
    for z0, z1 in ((-7.94, -6.2), (-13.30, -11.36)):
        length = z1 - z0
        block((west + east) / 2, (z0 + z1) / 2, east - west, length, 2.64, 2.72, "TrimIn", "galv", False)
        for z in (z0 + .04, (z0 + z1) / 2, z1 - .04):
            box((west + east) / 2, 2.62, z, east - west, .06, .075, "CabSill")

    # Layout cues from crew spaces, a machinery lane, and a radio/bridge mock-up.
    block(2.65, -.72, 1.21, .69, 0, .82, "Wood")
    box(2.65, .85, -.72, 1.28, .05, .75, "Olive")
    block(2.32, -6.61, .68, 2.02, 0, .44, "Steel")
    for y in (.49, 1.38):
        box(2.34, y, -6.61, .67, .16, 1.98, "Felt")
        box(2.32, y - .115, -6.61, .72, .055, 2.08, "Steel")
        box(2.34, y + .095, -5.86, .54, .07, .30, "PaperB")
    for z in (-7.61, -5.60):
        box(2.64, .73, z, .042, 1.48, .049, "Steel")
    block(7.55, -5.63, .74, 1.12, 0, 1.04, "Olive")
    box(7.18, 1.68, -5.62, .09, 1.22, 1.18, "Olive")
    sign(b, 7.128, floor + 2.13, -5.62, .63, .22, 14, (-1, 0, 0))
    for z in (-6.0, -5.25):
        handwheel(7.02, 1.43, z, .136)
        b.cyl([7.44, floor + .40, z], [7.44, floor + 2.48, z], .075, 8, "conc", mat="Steel")
        for y in (.97, 1.9):
            b.cyl([7.44, floor + y, z], [7.44, floor + y + .07, z], .106, 10, "conc", mat="Dark")
    b.cyl([7.44, floor + 2.48, -6.07], [7.44, floor + 2.48, -5.18], .075, 8, "conc", mat="Steel")
    block(5.72, -12.81, 2.21, .82, 0, .83, "Olive")
    b.rbox([5.72, floor + .935, -12.92], [2.19, .15, .56], "Dark", pitch=radians(-17))
    box(5.72, .884, -12.49, 2.24, .054, .14, "CabSill")
    for i in range(9):
        x = 4.83 + .22 * i
        box(x, 1.062, -12.73, .056, .04, .063, "Steel" if i % 3 else "Yellow")
    for x in (5.07, 5.72, 6.37):
        box(x, 1.51, -13.26, .58, .46, .11, "CabSill")
        box(x, 1.52, -13.194, .51, .38, .028, "Dark")
        sign(b, x, floor + 1.52, -13.179, .48, .35, 11)
    for z0, z1 in ((-13.30, -8.10), (-7.9, -3.39), (-3.22, .76)):
        y = floor + .005
        tread([[west + .08, y, z0], [east - .08, y, z0],
               [east - .08, y, z1], [west + .08, y, z1]], 2.45)

    # Painted floor lines announce the return aisle and keep the route readable without HUD arrows.
    for start in (-10.8, -8.4, -6.0, -3.6, -1.2, 1.2, 3.6):
        x0, x1, y = .95, 1.03, floor + .007
        b.face("Yellow", [[x0, y, start], [x1, y, start], [x1, y, start + 1.1],
                          [x0, y, start + 1.1]], hint=(0, 1, 0))
    for x, z in ((6.71, .62), (3.28, -3.55), (6.70, -8.24)):
        box(x, .009, z, .68, .012, .075, "Yellow")
    for tile, x, z in ((2, 2.50, 5.05), (3, 5.76, .95), (4, 4.82, -3.20),
                       (5, 2.28, -3.40), (6, 5.62, -7.90), (7, 3.15, -13.25)):
        normal = (0, 0, -1) if tile in (2, 5) else (0, 0, 1)
        sign(b, x, floor + 1.90, z, .57, .53, tile, normal)

    # Actual lamps are mounted to built frames, sparse and local to the trainer.
    lights = [[-5.7, floor + 3.15, 8.35], [5.45, floor + 3.52, 5.48],
              [4.95, floor + 2.53, -2.99], [4.3, floor + 2.53, -7.77],
              [5.0, floor + 2.53, -12.98]]
    for x, y, z in lights:
        box(x, y - floor, z, .75, .14, .21, "Dark")
        box(x, y - floor - .071, z, .66, .032, .13, "White")
        if z > 8:
            for xx in (x - .28, x + .28):
                box(xx, 2.56, 8.18, .045, 1.16, .06, "Steel")
                box(xx, 3.14, 8.26, .052, .068, .31, "Steel")
        else:
            box(x, y - floor, z - .125, .27, .08, .29, "Steel")

    sign(b, 1.758, floor + 1.91, -10.67, .64, .42, 12, (-1, 0, 0))
    box(1.75, 1.49, -10.705, .18, .24, .27, "Dark")
    sign(b, 1.656, floor + 1.49, -10.705, .24, .21, 13, (-1, 0, 0))
    b.meta["boarding"] = {
        "blockers": blockers,
        "deck": [deck_x0, deck_x1, [[z, floor + h] for z, h in profile]],
        "lights": lights,
        "start": [4.78, floor + 2.14, 6.55],
        "finish": [1.57, floor + 1.49, -10.70],
        "targets": [[2.32, floor, 2.50, -21], [7.53, floor, .23, 0],
                    [5.62, floor, -2.80, 24], [3.55, floor, -6.79, 0],
                    [7.29, floor, -10.02, 0], [3.15, floor, -12.95, 11]],
    }
