"""
Infected v3 clips on the gen_infected_rig armature, authored like the R7 animals (wolf_anim.Rig: sagittal 2-bone leg IK
keeps planted boots planted; the lateral hold keeps them from sliding sideways when the body sways).

The two legs are wolf_anim legs "HL" / "HR" (thigh, shin, foot, toe; knee in front). Every other rotation goes
through R(): signs are measured on the rig (SIGN), not assumed, so +fwd always swings a bone's tip forward (+Y),
+lat swings a limb's tip toward the body's midline / a spine bone's tip to the body's left (-X), +down drops it.

Behaviour (TLD-weight civilians, PZ shamblers): weight on one leg, head lolling and tipped forward, arms hanging
heavy, half-raised toward prey when chasing; a dragged foot; a reaching two-hand grab with a lunge for the bite;
a stagger back when hit; a fall backward on death.
"""
import math
import bpy
from mathutils import Vector, Euler
import wolf_anim as A
from wolf_anim import ss, pulse, lerp, gait_foot

FPS = 30
A.LEGS = {"HL": ("thigh.L", "shin.L", "foot.L", "toe.L", 1), "HR": ("thigh.R", "shin.R", "foot.R", "toe.R", 1)}
A.LEG_BONES = [b for v in A.LEGS.values() for b in v[:4]]
A.BODY_C = Vector((0.0, 0.0, 1.0))
SIGN = {}   # bone -> {"fwd": s, "lat": s, "down": s}


def measure_signs(rig):
    pb = rig.pb
    for name in ("pelvis", "spine1", "spine2", "chest", "neck", "head", "jaw", "shoulder.L", "shoulder.R",
                 "upperarm.L", "upperarm.R", "forearm.L", "forearm.R", "hand.L", "hand.R"):
        rig.reset(); rig.upd()
        t0 = pb[name].tail.copy()
        k = -1.0 if name in rig.old_flip else 1.0
        pb[name].rotation_euler = (math.radians(10.0 * k), 0.0, 0.0); rig.upd()
        t1 = pb[name].tail.copy()
        rig.reset(); rig.upd()
        pb[name].rotation_euler = (0.0, 0.0, math.radians(10.0 * k)); rig.upd()
        t2 = pb[name].tail.copy()
        side = 1.0 if t0.x > 0.02 else (-1.0 if t0.x < -0.02 else 0.0)
        lat = (-(t2.x - t0.x) * side) if side != 0.0 else -(t2.x - t0.x)   # limbs: toward midline; centre: to -X
        SIGN[name] = {"fwd": 1.0 if t1.y > t0.y else -1.0, "down": 1.0 if t1.z < t0.z else -1.0,
                      "lat": 1.0 if lat > 0 else -1.0}
    rig.reset(); rig.upd()


def R(name, fwd=0.0, lat=0.0, down=None):
    s = SIGN[name]
    rx = (fwd * s["fwd"]) if down is None else (down * s["down"])
    return (rx, 0.0, lat * s["lat"])


def merge(*ds):
    out = {}
    for d in ds:
        out.update(d)
    return out


HANG = 27.0   # upper-arm adduction from the A-pose rest to hanging at the sides (parka bulk keeps a small gap)


def arms(l_fwd=0.0, r_fwd=0.0, l_el=10.0, r_el=10.0, l_lat=HANG, r_lat=HANG):
    return {"upperarm.L": R("upperarm.L", l_fwd, l_lat), "upperarm.R": R("upperarm.R", r_fwd, r_lat),
            "forearm.L": R("forearm.L", l_el), "forearm.R": R("forearm.R", r_el),
            "hand.L": R("hand.L", 8.0), "hand.R": R("hand.R", 8.0)}


def feet2(t, offs, S, H, beta, lift=None, drag=None):
    """Two-leg gait. lift / drag: per-leg lift multipliers and toe-drag (the bad leg scuffs, foot turned down)."""
    out = {}
    for leg in A.LEGS:
        f = gait_foot(t - offs[leg], S, H * (lift or {}).get(leg, 1.0), beta, True)
        dz = f[1]
        dp = f[3] + (drag or {}).get(leg, 0.0) * math.sin(math.pi * max(0.0, min(1.0, ((t - offs[leg]) % 1.0 - beta) / (1 - beta))))
        out[leg] = (f[0], dz, f[2] * 0.6, dp)
    return out


# ---------------------------------------------------------------- clips
def c_idle(t):
    w = 2 * math.pi * t
    sway = math.sin(w)
    loll = math.sin(w * 2 + 0.7)
    return {"root": (0.0, -0.015 + 0.006 * math.sin(w * 2), 2.0, 2.5 * sway),
            "rot": merge({"spine1": R("spine1", 4.0, 2.0 * sway), "spine2": R("spine2", 5.0), "chest": R("chest", 4.0),
                          "neck": R("neck", 18.0 + 4.0 * loll, -6.0 * sway), "head": R("head", 6.0 + 5.0 * loll, 8.0 * math.sin(w + 1.2)),
                          "jaw": R("jaw", down=8.0 + 4.0 * max(0.0, math.sin(w * 3)))},
                         arms(4.0 + 3.0 * sway, 4.0 - 3.0 * sway, 12.0, 16.0)),
            "feet": {"HL": (0.04, 0.0, 0.0, 0.0), "HR": (-0.05, 0.0, 0.0, 0.0)}}


WALK_S, WALK_N, WALK_B = 0.58, 36, 0.62
CHASE_S, CHASE_N, CHASE_B = 0.80, 24, 0.50   # (0.90 over-reached the legs by 4.6 cm)
SPRINT_S, SPRINT_N, SPRINT_B = 0.82, 16, 0.42   # W21 runner: longer reach, faster cadence, short ground contact


def c_shamble(t):
    """Slow walk: the right leg drags (low lift, toe scuffing), the body dips onto the good leg, arms swing dead."""
    w = 2 * math.pi * t
    offs = {"HL": 0.0, "HR": 0.47}
    return {"root": (0.0, -0.03 - 0.022 * math.cos(2 * w) - 0.012 * math.cos(w), 5.0 + 1.5 * math.sin(2 * w), 5.0 * math.sin(w)),
            "rot": merge({"spine1": R("spine1", 4.0, 4.0 * math.sin(w)), "spine2": R("spine2", 4.0, -3.0 * math.sin(w)),
                          "chest": R("chest", 3.0, 0.0), "neck": R("neck", 22.0, -5.0 * math.sin(w)),
                          "head": R("head", 4.0 + 4.0 * math.sin(2 * w + 1.0), 7.0 * math.sin(w + 0.6)),
                          "jaw": R("jaw", down=14.0)},
                         arms(-14.0 * math.sin(w) + 6.0, 14.0 * math.sin(w) + 10.0, 14.0, 20.0)),
            "feet": feet2(t, offs, WALK_S, 0.09, WALK_B, lift={"HR": 0.45}, drag={"HR": 25.0})}


def c_chase(t):
    """Lurching run at prey: leaning hard, arms half up and forward, clawing; heavy uneven footfalls."""
    w = 2 * math.pi * t
    offs = {"HL": 0.0, "HR": 0.5}
    claw = math.sin(w)
    return {"root": (0.0, -0.06 - 0.03 * math.cos(2 * w), 14.0 + 2.0 * math.sin(2 * w), 4.0 * math.sin(w)),
            "rot": merge({"spine1": R("spine1", 5.0, 3.0 * math.sin(w)), "spine2": R("spine2", 6.0), "chest": R("chest", 4.0),
                          "neck": R("neck", 6.0), "head": R("head", -10.0 + 3.0 * math.sin(2 * w)),
                          "jaw": R("jaw", down=26.0 + 6.0 * math.sin(2 * w))},
                         arms(55.0 + 14.0 * claw, 60.0 - 14.0 * claw, 30.0 - 10.0 * claw, 26.0 + 10.0 * claw, 18.0, 18.0)),
            "feet": feet2(t, offs, CHASE_S, 0.13, CHASE_B, lift={"HR": 0.7})}


def c_sprint(t):
    """W21 runner (2 %): a headlong sprint - pitched forward, long reaching strides, arms pumping and clawing ahead in
    turn, jaw wide. (First pass sat the hips 9 cm low: a crouched shuffle with the arms held out level.)"""
    w = 2 * math.pi * t
    offs = {"HL": 0.0, "HR": 0.5}
    claw = math.sin(w)
    return {"root": (0.0, -0.055 - 0.03 * math.cos(2 * w), 20.0 + 3.0 * math.sin(2 * w), 7.0 * math.sin(w)),
            "rot": merge({"spine1": R("spine1", 4.0, 5.0 * math.sin(w)), "spine2": R("spine2", 5.0, -4.0 * math.sin(w)),
                          "chest": R("chest", 3.0), "neck": R("neck", -2.0), "head": R("head", -14.0 + 4.0 * math.sin(2 * w)),
                          "jaw": R("jaw", down=30.0 + 6.0 * math.sin(2 * w))},
                         arms(40.0 + 38.0 * claw, 44.0 - 38.0 * claw, 55.0 - 20.0 * claw, 50.0 + 20.0 * claw, 20.0, 20.0)),
            "feet": feet2(t, offs, SPRINT_S, 0.22, SPRINT_B)}


ATTACK_D = 0.0    # lunge stays in place: the zombie node does not move during the windup (a carry would snap back)


def c_attack(t):
    """Reach with both hands, lunge in and bite, recover. Hit frame ~ t 0.45."""
    reach = ss(t, 0.0, 0.32) * (1 - ss(t, 0.7, 1.0))
    bite = pulse(t, 0.32, 0.62)
    fwd = ss(t, 0.25, 0.5)
    lean = 10.0 * reach + 14.0 * bite
    step = ATTACK_D * fwd
    return {"root": (step, -0.05 * reach - 0.04 * bite, lean, 0.0),
            "rot": merge({"spine1": R("spine1", 4.0 * reach), "spine2": R("spine2", 6.0 * reach + 6.0 * bite),
                          "chest": R("chest", 4.0 * bite), "neck": R("neck", 10.0 + 14.0 * bite),
                          "head": R("head", -14.0 * reach + 10.0 * bite), "jaw": R("jaw", down=10.0 + 32.0 * pulse(t, 0.28, 0.55))},
                         arms(75.0 * reach - 10.0 * bite, 80.0 * reach - 10.0 * bite, 15.0 + 35.0 * bite, 12.0 + 38.0 * bite,
                              HANG - 18.0 * reach - 12.0 * bite, HANG - 18.0 * reach - 12.0 * bite)),
            "feet": {"HL": (step + 0.12 * pulse(t, 0.2, 0.5), 0.07 * pulse(t, 0.2, 0.42), 0.0, 0.0),
                     "HR": (step - 0.02, 0.0, 0.0, 0.0)}}


def c_hit(t):
    k = pulse(t, 0.0, 1.0) * (1 - 0.3 * t)
    return {"root": (-0.10 * k, -0.03 * k, -9.0 * k, 5.0 * k),
            "rot": merge({"spine2": R("spine2", -8.0 * k, 6.0 * k), "neck": R("neck", 10.0 - 22.0 * k),
                          "head": R("head", -14.0 * k, -10.0 * k), "jaw": R("jaw", down=12.0 + 10.0 * k)},
                         arms(10.0 * k, 25.0 * k, 20.0, 30.0 * k + 10.0, HANG - 15.0 * k, HANG - 22.0 * k)),
            "feet": {"HL": (-0.12 * ss(t, 0.1, 0.5), 0.06 * pulse(t, 0.1, 0.5), 0.0, 0.0), "HR": (0.0, 0.0, 0.0, 0.0)}}


def c_bash(t):
    """Hammering at a door: both fists, alternating, leaning in."""
    w = 2 * math.pi * t
    l = max(0.0, math.sin(w))
    r = max(0.0, math.sin(w + math.pi))
    return {"root": (0.03, -0.03, 8.0 + 3.0 * (l + r), 0.0),
            "rot": merge({"spine2": R("spine2", 5.0 * (l + r)), "neck": R("neck", 12.0), "head": R("head", -6.0),
                          "jaw": R("jaw", down=18.0)},
                         arms(85.0 - 45.0 * l, 85.0 - 45.0 * r, 40.0 + 35.0 * (1 - l), 40.0 + 35.0 * (1 - r), 10.0, 10.0)),
            "feet": {"HL": (0.08, 0.0, 0.0, 0.0), "HR": (-0.06, 0.0, 0.0, 0.0)}}


DEATH_PIVOT = Vector((0.0, -0.20, 0.0))   # falls backward over the heels


def c_death(t):
    f = ss(t, 0.0, 0.8)
    g = ss(t, 0.0, 0.35)
    return {"fall": 84.0 * ss(t, 0.08, 0.78),
            "rot": merge({"spine1": R("spine1", 10.0 * g), "spine2": R("spine2", 8.0 * g), "neck": R("neck", -30.0 * f, 14.0 * f),
                          "head": R("head", -20.0 * f, 10.0 * f), "jaw": R("jaw", down=22.0 * f)},
                         arms(40.0 * g - 20.0 * f, 10.0 * g + 10.0 * f, 30.0 * f, 50.0 * f, HANG - 50.0 * f, HANG - 20.0 * f)),
            "fk": {"thigh.L": 35.0 * g, "shin.L": -50.0 * g, "thigh.R": 10.0 * g, "shin.R": -20.0 * g,
                   "foot.L": 10.0 * f, "foot.R": 20.0 * f}}


FACE_PIVOT = Vector((0.0, 0.24, 0.0))   # face-down: tips forward over the toes


# lying / getting up: the hips are placed explicitly ("hip": (pitch, y, z), pitch < 0 = tipped forward), the
# legs are FK; the body lies across the node origin so the rise ends standing where the node is (no pop to idle)
RISE = [   # t, hip (pitch, y, z), thighs L/R, shins L/R, feet L/R, arms (lfwd, rfwd, lel, rel, llat, rlat), neck, spine2
    (0.00, (-88.0, 0.02, 0.15), (0.0, 0.0), (0.0, 0.0), (-45.0, -45.0), (-30.0, 140.0, 60.0, 20.0, HANG - 5.0, HANG - 35.0), -35.0, 4.0),
    (0.38, (-78.0, 0.02, 0.50), (88.0, 92.0), (-92.0, -95.0), (-40.0, -40.0), (78.0, 82.0, 8.0, 10.0, HANG - 8.0, HANG - 8.0), -25.0, 6.0),
    (0.70, (-28.0, 0.04, 0.52), (28.0, 100.0), (-100.0, -75.0), (-30.0, 10.0), (20.0, 55.0, 25.0, 60.0, HANG, HANG - 10.0), 10.0, 10.0),
    (1.00, (0.0, 0.0, 0.95), (0.0, 0.0), (0.0, 0.0), (0.0, 0.0), (4.0, 4.0, 12.0, 16.0, HANG, HANG), 18.0, 5.0),
]


def _rise_pose(u):
    k = 0
    while k < len(RISE) - 2 and u > RISE[k + 1][0]:
        k += 1
    a, b = RISE[k], RISE[k + 1]
    f = ss((u - a[0]) / (b[0] - a[0]))
    L = lambda x, y: x + (y - x) * f
    hip = tuple(L(a[1][i], b[1][i]) for i in range(3))
    th = (L(a[2][0], b[2][0]), L(a[2][1], b[2][1]))
    sh = (L(a[3][0], b[3][0]), L(a[3][1], b[3][1]))
    ft = (L(a[4][0], b[4][0]), L(a[4][1], b[4][1]))
    ar = tuple(L(a[5][i], b[5][i]) for i in range(6))
    return {"hip": hip,
            "rot": merge({"spine2": R("spine2", L(a[7], b[7])), "neck": R("neck", L(a[6], b[6]), 15.0 * (1 - u)),
                          "head": R("head", -10.0 * (1 - u)), "jaw": R("jaw", down=14.0)}, arms(*ar)),
            "fk": {"thigh.L": th[0], "thigh.R": th[1], "shin.L": sh[0], "shin.R": sh[1], "foot.L": ft[0], "foot.R": ft[1]}}


# W21 P4: getting up from FACE UP (the backward death / a knockdown onto the back): sit up on the hands, draw the
# knees in, lurch forward onto one knee, then the RISE tail - ending standing where it lay. pitch > 0 = tipped back.
RISE_BACK = [   # same columns as RISE
    (0.00, (86.0, 0.00, 0.14), (18.0, 8.0), (-25.0, -12.0), (10.0, 20.0), (-10.0, -15.0, 20.0, 30.0, HANG + 25.0, HANG + 30.0), -10.0, 0.0),
    (0.30, (38.0, 0.00, 0.20), (84.0, 70.0), (-105.0, -80.0), (-10.0, 0.0), (-45.0, -40.0, 15.0, 15.0, HANG + 5.0, HANG + 5.0), 25.0, 14.0),
    (0.55, (-32.0, 0.06, 0.42), (112.0, 32.0), (-100.0, -112.0), (-20.0, -35.0), (55.0, 50.0, 20.0, 25.0, HANG - 5.0, HANG - 5.0), 5.0, 12.0),
    (0.78, (-28.0, 0.04, 0.52), (28.0, 100.0), (-100.0, -75.0), (-30.0, 10.0), (20.0, 55.0, 25.0, 60.0, HANG, HANG - 10.0), 10.0, 10.0),
    (1.00, (0.0, 0.0, 0.95), (0.0, 0.0), (0.0, 0.0), (0.0, 0.0), (4.0, 4.0, 12.0, 16.0, HANG, HANG), 18.0, 5.0),
]


def _table_pose(tab, u):
    k = 0
    while k < len(tab) - 2 and u > tab[k + 1][0]:
        k += 1
    a, b = tab[k], tab[k + 1]
    f = ss((u - a[0]) / (b[0] - a[0]))
    L = lambda x, y: x + (y - x) * f
    return {"hip": tuple(L(a[1][i], b[1][i]) for i in range(3)),
            "rot": merge({"spine2": R("spine2", L(a[7], b[7])), "neck": R("neck", L(a[6], b[6]), 10.0 * (1 - u)),
                          "head": R("head", -8.0 * (1 - u)), "jaw": R("jaw", down=16.0)}, arms(*tuple(L(a[5][i], b[5][i]) for i in range(6)))),
            "fk": {"thigh.L": L(a[2][0], b[2][0]), "thigh.R": L(a[2][1], b[2][1]), "shin.L": L(a[3][0], b[3][0]),
                   "shin.R": L(a[3][1], b[3][1]), "foot.L": L(a[4][0], b[4][0]), "foot.R": L(a[4][1], b[4][1])}}


def c_rise_back(t):
    """Getting up from face up (2.0 s)."""
    return _table_pose(RISE_BACK, t)


def c_dormant(t):
    """A sleeper: face down in the snow, one arm under the chest, the other flung out; a slow shudder now and then."""
    d = _rise_pose(0.0)
    tw = pulse(t, 0.55, 0.62) * math.sin(2 * math.pi * t * 18) * 3.0
    d["rot"]["spine2"] = R("spine2", 4.0 + tw)
    return d


def c_rise(t):
    """Getting up from face down (1.8 s): onto hands and knees, one foot under, stand - ending where it lay."""
    return _rise_pose(t)


def hip_root(rig, d):
    """Root placed so the hip joint lands on (y, z) with the body pitched forward by the given angle."""
    pitch, hy, hz = d["hip"]
    ang = math.radians(pitch)   # pitch < 0: the top of the body tips forward (face toward the ground)
    R3 = Euler((ang, 0.0, 0.0), "XYZ").to_matrix()
    hip0 = Vector((0.0, 0.0, 0.95)) - rig.root_h0
    loc = Vector((0.0, hy, hz)) - rig.root_h0 - R3 @ hip0
    rig.pb["root"].rotation_euler = (ang, 0.0, 0.0)
    rig.pb["root"].location = loc


A.TURN_STEP_ANG = 0.60   # a biped turns in bigger bites per step than the quadrupeds (feet sit close to the pivot)
TURN_N = 36


def _turn(sgn):
    base = A.turn_clip(sgn, TURN_N, lift=0.07, look=20.0, bend=3.0)
    def fn(t):
        d = base(t)
        rot = {k: v for k, v in d["rot"].items() if k in SIGN}   # (the quadruped rig's neck1 / neck2 / tail / ears)
        rot["neck"] = R("neck", 18.0, 10.0 * sgn)
        rot["head"] = R("head", 4.0, 8.0 * sgn)
        rot["jaw"] = R("jaw", down=12.0)
        rot.update(arms(6.0, 6.0, 14.0, 18.0))
        d["rot"] = rot
        return d
    return fn


CRAWL_N, CRAWL_D = 48, 0.30   # one arm-over-arm cycle pulls the body this far


def c_crawl(t):
    """Legless crawler: face down, dragging itself by the arms, head up toward its prey."""
    w = 2 * math.pi * t
    l = math.sin(w)
    r = math.sin(w + math.pi)
    d = _rise_pose(0.0)
    d["hip"] = (-84.0, 0.02, 0.16 + 0.015 * max(l, r))
    d["rot"] = merge({"spine1": R("spine1", 0.0, 4.0 * l), "spine2": R("spine2", -6.0, 3.0 * l), "chest": R("chest", -4.0),
                      "neck": R("neck", -58.0, 6.0 * l), "head": R("head", -22.0), "jaw": R("jaw", down=20.0 + 6.0 * l)},
                     arms(120.0 + 45.0 * l, 120.0 + 45.0 * r, 30.0 - 25.0 * l, 30.0 - 25.0 * r, HANG - 10.0, HANG - 10.0))
    d["fk"] = {"thigh.L": 0.0, "thigh.R": 0.0, "shin.L": 0.0, "shin.R": 0.0, "foot.L": -45.0, "foot.R": -45.0}
    d["post"] = lambda rig: crawl_hands(rig, t)
    return d


# crawl hands: FK arm swings slid the palms over the snow while the body dragged forward at a constant 0.19 m/s.
# Now each hand is planted for CRAWL_B of the cycle (its rig-space Y falls back at exactly the body's travel, so in
# the world it stays put) and swung forward, lifted, for the rest; a numeric 3-angle arm solve reaches it.
CRAWL_B = 0.55
CRAWL_REACH = (0.30, 0.95, 0.055)   # |x|, front y, wrist height of a planted hand (rig space, body at the origin)
CRAWL_LIFT = 0.10
_crawl_prev = {}


def crawl_hand_target(t, side):
    p = (t + (0.0 if side == "L" else 0.5)) % 1.0
    x, yf, z = CRAWL_REACH
    if p < CRAWL_B:
        y = yf - CRAWL_D * p
        dz = 0.0
    else:
        u = (p - CRAWL_B) / (1.0 - CRAWL_B)
        y = yf - CRAWL_D * CRAWL_B * (1.0 - ss(u))
        dz = CRAWL_LIFT * math.sin(math.pi * u)
    return Vector(((1.0 if side == "L" else -1.0) * x, y, z + dz))


def _setrot(rig, name, r):
    k = -1.0 if name in rig.old_flip else 1.0
    rig.pb[name].rotation_euler = (math.radians(r[0] * k), math.radians(r[1]), math.radians(r[2] * k))


def crawl_hands(rig, t):
    for side in ("L", "R"):
        planted = (t + (0.0 if side == "L" else 0.5)) % 1.0 < CRAWL_B
        e, he = arm_reach(rig, side, crawl_hand_target(t, side),
                          Vector((0.0, 0.10, -0.035)) if planted else Vector((0.0, 0.07, -0.07)), _crawl_prev)
        CRAWL_ERR[0] = max(CRAWL_ERR[0], e)
        CRAWL_HERR[0] = max(CRAWL_HERR[0], he)
    rig.upd()


def arm_reach(rig, side, tgt, hand_dir, prev):
    """Numeric 3-angle arm solve: wrist (forearm tail) onto tgt (rig space), then the hand pointed along hand_dir.
    prev carries the last solution per side (frame-to-frame continuity, no flips). Returns (wrist err, hand err)."""
    mw = rig.pb["root"].id_data.matrix_world
    ua, fa = "upperarm." + side, "forearm." + side
    x = list(prev.get(side, (60.0, HANG - 10.0, 40.0)))

    def err(v):
        _setrot(rig, ua, R(ua, v[0], v[1]))
        _setrot(rig, fa, R(fa, v[2]))
        rig.upd()
        w = mw @ rig.pb[fa].tail
        return (w - tgt).length + 0.002 * max(0.0, abs(v[1]) - 45.0)
    e = err(x)
    step = 16.0
    while step > 0.2:
        moved = False
        for i in range(3):
            for sg in (1.0, -1.0):
                y = list(x)
                y[i] += sg * step
                if i == 2:
                    y[2] = max(0.0, min(140.0, y[2]))
                ey = err(y)
                if ey < e - 1e-6:
                    x, e, moved = y, ey, True
        if not moved:
            step *= 0.5
    err(x)
    prev[side] = tuple(x)
    # hand: e.g. flat on the snow pointing ahead when planted, fingers hooked down while it swings forward
    # (a fixed +fwd angle pointed the fingers at the sky with the forearm lying flat)
    hn = "hand." + side
    wr = mw @ rig.pb[fa].tail
    ht = wr + hand_dir.normalized() * rig.pb[hn].length
    best = None
    for ang in range(-120, 121, 4):
        for lat in (-20.0, 0.0, 20.0):
            _setrot(rig, hn, R(hn, float(ang), lat))
            rig.upd()
            e2 = ((mw @ rig.pb[hn].tail) - ht).length
            if best is None or e2 < best[0]:
                best = (e2, ang, lat)
    _setrot(rig, hn, R(hn, float(best[1]), best[2]))
    rig.upd()
    return e, best[0]


CRAWL_ERR = [0.0]
CRAWL_HERR = [0.0]


FEED_N = 72


def c_feed(t):
    """Kneeling over a kill (PZ eaters): hunched on its knees, both hands pulling at the body in front, the head
    dipping in to tear, jaw working; a jerk back as a mouthful comes away. Loops."""
    w = 2 * math.pi * t
    dip = 0.5 - 0.5 * math.cos(2 * w)                 # two bites per loop
    tear = pulse(t, 0.38, 0.48) + pulse(t, 0.88, 0.98)  # the jerk back
    l = math.sin(w)
    r = math.sin(w + 2.2)
    d = {"hip": (-60.0, 0.0, 0.44),
         "rot": merge({"spine1": R("spine1", 6.0 + 4.0 * dip, 3.0 * l), "spine2": R("spine2", 8.0 + 6.0 * dip),
                       "chest": R("chest", 4.0 * dip - 6.0 * tear),
                       "neck": R("neck", -22.0 + 38.0 * dip - 22.0 * tear, 8.0 * l), "head": R("head", 18.0 * dip - 14.0 * tear),
                       "jaw": R("jaw", down=8.0 + 16.0 * abs(math.sin(3 * w)))},
                      arms(70.0 + 18.0 * l, 64.0 + 18.0 * r, 40.0 - 20.0 * l, 46.0 - 20.0 * r, HANG - 14.0, HANG - 16.0)),
         "fk": {"thigh.L": 58.0, "thigh.R": 50.0, "shin.L": -100.0, "shin.R": -96.0, "foot.L": -35.0, "foot.R": -30.0}}
    d["rot"]["spine1"] = R("spine1", 6.0 + 16.0 * dip - 8.0 * tear, 3.0 * l)   # the dip is in the back, not the hips
    d["rot"]["spine2"] = R("spine2", 8.0 + 18.0 * dip - 8.0 * tear)

    def post(rig):
        for side, ph in (("L", l), ("R", r)):
            sx = 1.0 if side == "L" else -1.0
            tg = Vector((sx * (0.15 + 0.03 * ph), 0.62 + 0.05 * ph - 0.10 * tear, FEED_BODY_Z + 0.03 * max(0.0, ph) + 0.14 * tear))
            e, he = arm_reach(rig, side, tg, Vector((-sx * 0.3, 0.6, -0.8)), _feed_prev)
            FEED_ERR[0] = max(FEED_ERR[0], e)
        rig.upd()
    d["post"] = post
    return d


FEED_BODY_Z = 0.16   # top of the kill lying in front of the knees (hands grip here, never sink into the snow)
FEED_ERR = [0.0]
_feed_prev = {}


CLIPS = {
    "idle": (72, True, c_idle),
    "shamble": (WALK_N, True, c_shamble),
    "chase": (CHASE_N, True, c_chase),
    "sprint": (SPRINT_N, True, c_sprint),
    "attack": (30, False, c_attack),
    "hit": (16, False, c_hit),
    "bash": (24, True, c_bash),
    "death": (48, False, c_death),
    "dormant": (120, True, c_dormant),
    "rise": (54, False, c_rise),
    "rise_back": (60, False, c_rise_back),
    "turn_l": (TURN_N, True, _turn(1)),
    "turn_r": (TURN_N, True, _turn(-1)),
    "crawl": (CRAWL_N, True, c_crawl),
    "feed": (FEED_N, True, c_feed),
}
CLIP_SPEED = {"shamble": WALK_S / (WALK_B * WALK_N / FPS), "chase": CHASE_S / (CHASE_B * CHASE_N / FPS),
              "sprint": SPRINT_S / (SPRINT_B * SPRINT_N / FPS),
              "turn": A.turn_rate(TURN_N), "crawl": CRAWL_D / (CRAWL_N / FPS)}


def fall_root(rig, d):
    ang = math.radians(d["fall"])
    R3 = Euler((ang, 0.0, 0.0), "XYZ").to_matrix()
    c = d.get("pivot", DEATH_PIVOT) - rig.root_h0
    loc = c - R3 @ c
    loc.z += 0.13 * ss(abs(d["fall"]), 60.0, 84.0)   # lands on the parka's bulk, not inside the snow
    rig.pb["root"].rotation_euler = (ang, 0.0, 0.0)
    rig.pb["root"].location = loc


def author(ao):
    scn = bpy.context.scene
    scn.render.fps = FPS
    scn.render.fps_base = 1.0
    rig = A.Rig(ao)
    measure_signs(rig)
    print("INF3 signs", {k: (v["fwd"], v["lat"], v["down"]) for k, v in SIGN.items()})
    ao.animation_data_create()
    rep = {}
    for name, (n, loop, fn) in CLIPS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        ao.animation_data.action = act
        worst = 0.0
        for f in range(n + 1):
            t = f / n
            d = fn(t % 1.0 if (loop and f < n) else (0.0 if loop else 1.0) if f == n else t)
            if d.get("root"):   # clips write pitch as forward lean (+); Blender +X rotation tips the top backward
                r = list(d["root"]) + [0.0] * (4 - len(d["root"]))
                d = dict(d)
                d["root"] = (r[0], r[1], -r[2], r[3])
            if "hip" in d:
                d = dict(d)
                d.setdefault("root", ())
                worst = max(worst, rig.pose(d))
                hip_root(rig, d)
            elif "fall" in d:
                d = dict(d)
                d.setdefault("root", ())
                worst = max(worst, rig.pose(d))
                fall_root(rig, d)
            else:
                worst = max(worst, rig.pose(d))
            if "post" in d:
                rig.upd()
                d["post"](rig)
            rig.key(f)
        act.use_frame_range = True
        act.frame_start = 0
        act.frame_end = n
        act.use_cyclic = loop
        rep[name] = round(worst, 3)
    # crawl check: a planted hand's world Y (rig Y + body travel) must hold still
    ao.animation_data.action = bpy.data.actions["crawl"]
    scn = bpy.context.scene
    v = CLIP_SPEED["crawl"]
    slide = 0.0
    for side in ("L", "R"):
        ph0 = 0.0 if side == "L" else 0.5
        ys = []
        for f in range(CRAWL_N):
            t = f / CRAWL_N
            if (t + ph0) % 1.0 < CRAWL_B - 0.02:
                scn.frame_set(f)
                ys.append(ao.matrix_world @ ao.pose.bones["forearm." + side].tail)
                ys[-1] = ys[-1].y + v * f / FPS
            else:
                if len(ys) > 1:
                    slide = max(slide, max(ys) - min(ys))
                ys = []
        if len(ys) > 1:
            slide = max(slide, max(ys) - min(ys))
    print("INF3 crawl hand slide %.3f m (solve err %.3f m, hand err %.3f m)" % (slide, CRAWL_ERR[0], CRAWL_HERR[0]))
    rep["crawl_slide"] = round(slide, 3)
    ao.animation_data.action = bpy.data.actions["feed"]
    lo = []
    for f in (0, 18, 36, 54):
        scn.frame_set(f)
        pbs = ao.pose.bones
        lo.append(tuple(round((ao.matrix_world @ pbs[b].head).z, 3) for b in ("shin.L", "shin.R", "toe.L", "toe.R"))
                  + (round((ao.matrix_world @ pbs["hand.L"].tail).z, 3), round((ao.matrix_world @ pbs["hand.L"].tail).y, 3)))
    print("INF3 feed knees/toes/handz/handy", lo, "reach err %.3f" % FEED_ERR[0])
    ao.animation_data.action = None
    rig.reset()
    return rep
