"""
Wolf v3 clips, authored procedurally on the gen_wolf_rig armature (imported by gen_wolf_rig.py).

Method: every clip is a function of normalised time t -> a pose description:
  - "rot":  {bone: (rx, ry, rz) degrees} for spine / neck / head / jaw / ears / tail (and abduction on legs),
  - "root": (dy, dz, pitch, roll) whole-body translation (m) and rotation (deg) about the body centre,
  - "feet": {leg: (dy, dz, d_distal, d_paw)} foot targets relative to the rest foot + pastern/cannon and paw angle
            offsets (deg) -> solved per frame with analytic 2-bone IK in the sagittal plane, so stance feet stay
            PLANTED (no skating) whatever the body does,
  - or "fk": {bone: rx} for legs (death: no ground contact).
Bone convention (gen_wolf_rig.build_armature): local X is lateral on every bone, +rx swings a leg tip forward,
lifts a spine / neck / head / tail tip, and drops nothing; the jaw opens with -rx, ears fold back with -rx.
Gaits: walk = 4-beat lateral sequence (LH, LF, RH, RF), trot = diagonal pairs, gallop = rotary (LH, RH, RF, LF)
with spine flexion at hind touchdown and extension at fore reach; stalk = crouched slow walk, head low.
"""
import math
import bpy
from mathutils import Vector, Euler, Matrix

FPS = 30
LEGS = {
    # leg: (upper, lower, distal, paw, knee_sign)  knee_sign -1 = joint behind the line (elbow), +1 = in front (stifle)
    "FL": ("upperarm.L", "forearm.L", "wrist.L", "fpaw.L", -1),
    "FR": ("upperarm.R", "forearm.R", "wrist.R", "fpaw.R", -1),
    "HL": ("thigh.L", "shin.L", "hock.L", "hpaw.L", 1),
    "HR": ("thigh.R", "shin.R", "hock.R", "hpaw.R", 1),
}
LEG_BONES = [b for v in LEGS.values() for b in v[:4]]
BODY_C = Vector((0.0, 0.0, 0.6))   # body centre (pivot for root pitch / roll)
DEATH_PIVOT = Vector((-0.12, 0.0, 0.0))   # the flank it rolls over onto
DEATH_DX = 0.70                          # slide back so the carcass lies where the animal stood


def th(d):
    """Sagittal angle of a direction: 0 = straight down, +90 = forward (+Y), measured toward +Y."""
    return math.degrees(math.atan2(d.y, -d.z))


def yz(v):
    return Vector((0.0, v.y, v.z))


def ss(x, a=0.0, b=1.0):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def pulse(t, a, b):
    """0 -> 1 -> 0 bump over [a, b]."""
    if t <= a or t >= b: return 0.0
    return math.sin(math.pi * (t - a) / (b - a))


class Rig:
    def __init__(self, ao):
        self.ao = ao
        self.pb = ao.pose.bones
        bones = ao.data.bones
        self.rest = {}
        for name in LEG_BONES:
            b = bones[name]
            h, t = b.head_local.copy(), b.tail_local.copy()
            self.rest[name] = (h, t, (yz(t) - yz(h)).length, th(t - h))
        self.foot_rest = {leg: self.rest[v[3]][0].copy() for leg, v in LEGS.items()}   # paw bone head = foot joint
        FOOT_REST.clear()
        FOOT_REST.update(self.foot_rest)   # the turn clips sweep each foot round the pivot from its own rest spot
        # The clips were authored by eye when align_roll left some bones (every tail bone, some necks, the deer
        # shin) with local X = -world X. The rig now forces X = +world X (the IK needs it), so authored rotations on
        # those bones are mirrored back here (a 180 deg roll flips the sign of rx and rz) - clips look as authored.
        self.old_flip = set()
        for b in bones:
            d = (b.tail_local - b.head_local).normalized()
            ref = Vector((0, 1, 0)) if abs(d.z) > 0.7 else Vector((0, 0, 1))
            z = (ref - d * ref.dot(d)).normalized()
            if d.cross(z).x < 0.0:
                self.old_flip.add(b.name)
        self.root_h0 = bones["root"].head_local.copy()
        # which way a +rz (as a clip authors it) swings each spine / neck / tail bone, measured, not assumed: the
        # old-roll mirroring makes it differ per bone and per animal. +1 = its tip goes to the animal's left (-X).
        BEND_SIGN.clear()
        for name in ("spine1", "spine2", "chest", "neck1", "neck2", "head", "tail1", "tail2", "tail3"):
            if name not in self.pb:
                continue
            self.reset(); self.upd()
            x0 = self.pb[name].tail.x
            k = -1.0 if name in self.old_flip else 1.0
            self.pb[name].rotation_euler = (0.0, 0.0, math.radians(10.0 * k))
            self.upd()
            BEND_SIGN[name] = 1.0 if self.pb[name].tail.x < x0 else -1.0
        self.reset(); self.upd()

    def reset(self):
        for p in self.pb:
            p.rotation_euler = (0, 0, 0)
            p.location = (0, 0, 0)
            p.scale = (1, 1, 1)

    def upd(self):
        bpy.context.view_layer.update()

    def cur_th(self, name):
        p = self.pb[name]
        return th(p.tail - p.head)

    def set_root(self, dy=0.0, dz=0.0, pitch=0.0, roll=0.0, yaw=0.0, dx=0.0):
        R = Euler((math.radians(pitch), math.radians(roll), math.radians(yaw)), "XYZ").to_matrix()
        c = BODY_C - self.root_h0
        loc = c - R @ c + Vector((dx, dy, dz))
        self.pb["root"].rotation_euler = (math.radians(pitch), math.radians(roll), math.radians(yaw))
        self.pb["root"].location = loc

    def pose(self, d):
        """Apply one pose description; returns the worst IK reach error (m) for diagnostics."""
        self.reset()
        self.set_root(*d.get("root", ()))
        for name, r in d.get("rot", {}).items():
            k = -1.0 if name in self.old_flip else 1.0
            self.pb[name].rotation_euler = (math.radians(r[0] * k), math.radians(r[1]), math.radians(r[2] * k))
        if "fk" in d:
            for name, rx in d["fk"].items():
                e = self.pb[name].rotation_euler
                k = -1.0 if name in self.old_flip else 1.0
                self.pb[name].rotation_euler = (math.radians(rx * k), e[1], e[2])
            return 0.0
        feet = d.get("feet", {})
        # targets in armature space. A foot entry may carry a 5th value, dx (m, + = right). The paw's side position is
        # held too: a spine bend / body roll carries the shoulders and hips sideways, and a leg left hanging in its
        # plane would drag a planted paw with them (a lateral skate). So the sagittal IK is solved for the foot swung
        # into the leg plane about the hip / shoulder (fore-aft axis), then the whole leg swings out by that angle and
        # lands on (x, y, z). Legs whose upper bone the clip rotates itself (growl splay) are left to the clip.
        self.upd()
        self.clamp = {}
        tgt = {}
        abd = {}
        rot = d.get("rot", {})
        self.want_foot = {}
        for leg, (up, lo, ds, pw, ks) in LEGS.items():
            fe = feet.get(leg, (0.0, 0.0, 0.0, 0.0))
            fdy, fdz, dd, dp = fe[:4]
            fdx = fe[4] if len(fe) > 4 else 0.0
            foot = self.foot_rest[leg] + Vector((fdx, fdy, fdz))
            self.want_foot[leg] = foot.copy()
            if up not in rot:
                H = self.pb[up].head
                f0 = Vector((H.x + self.foot_rest[leg].x - self.rest[up][0].x, foot.y, foot.z))
                phi = math.atan2(foot.x - H.x, H.z - foot.z) - math.atan2(f0.x - H.x, H.z - f0.z)
                r = math.hypot(foot.x - H.x, H.z - foot.z)
                a = math.atan2(foot.x - H.x, H.z - foot.z) - phi
                foot = Vector((H.x + r * math.sin(a), foot.y, H.z - r * math.cos(a)))
                abd[leg] = phi
            ld = self.rest[ds][2]
            reach = self.rest[up][2] + self.rest[lo][2] - 0.004 + (SCAP_MAX if leg[0] == "F" else 0.0)
            Hh = yz(self.pb[up].head)
            # a lifted paw whose pastern / cannon fold would put the wrist / hock out of the leg's reach (a long deer
            # cannon folded under a high step, a hind stretched in the lunge): change the fold - least change first,
            # less or more - until the joint is reachable, so the paw stays on its path; else take the nearest
            best = None
            for k in ((1.0,) if fdz < 0.003 else (1.0, 0.8, 1.25, 0.6, 1.5, 0.4, 1.75, 0.2, 2.0, 0.0)):
                thd = self.rest[ds][3] + dd * k
                r = math.radians(thd)
                joint = foot - Vector((0.0, math.sin(r), -math.cos(r))) * ld
                over = (yz(joint) - Hh).length - reach
                if best is None or over < best[0]:
                    best = (over, joint, thd)
                if over <= 0.0:
                    best = (over, joint, thd)
                    break
            joint, thd = best[1], best[2]
            tgt[leg] = (joint, thd, self.rest[pw][3] + dp)
        self.upd()
        err = 0.0
        sol = {}
        for leg, (up, lo, ds, pw, ks) in LEGS.items():          # scapula: fore legs slide toward an out-of-reach paw
            if leg[0] != "F":
                continue
            H = yz(self.pb[up].head)
            J = yz(tgt[leg][0])
            L1, L2 = self.rest[up][2], self.rest[lo][2]
            over = (J - H).length - (L1 + L2 - 0.004)
            if over > 0.0:
                delta = (J - H).normalized() * min(SCAP_MAX, over)
                pb = self.pb[up]
                basis = (pb.parent.matrix.to_3x3() @ pb.parent.bone.matrix_local.to_3x3().inverted() @ pb.bone.matrix_local.to_3x3())
                basis.normalize()
                pb.location = basis.inverted() @ delta
        self.upd()
        for leg, (up, lo, ds, pw, ks) in LEGS.items():          # level 1: upper bone (2-bone IK)
            H = yz(self.pb[up].head)
            J = yz(tgt[leg][0])
            L1, L2 = self.rest[up][2], self.rest[lo][2]
            v = J - H
            dist = v.length
            dmax, dmin = L1 + L2 - 1e-4, abs(L1 - L2) + 1e-4
            self.clamp[leg] = (round(dist, 3), round(dmin, 3), round(dmax, 3))
            err = max(err, dist - dmax)
            dist = max(dmin, min(dmax, dist))
            a = math.degrees(math.acos(max(-1.0, min(1.0, (L1 * L1 + dist * dist - L2 * L2) / (2 * L1 * dist)))))
            th_up = th(v) + ks * a
            ru = math.radians(th_up)
            K = H + Vector((0.0, math.sin(ru), -math.cos(ru))) * L1
            sol[leg] = (th_up, th(J - K))
            self.pb[up].rotation_euler[0] += math.radians(th_up - self.cur_th(up))
        for level in (1, 2, 3):                                  # lower, distal, paw: aim at absolute angles
            self.upd()
            for leg, (up, lo, ds, pw, ks) in LEGS.items():
                name = (lo, ds, pw)[level - 1]
                want = (sol[leg][1], tgt[leg][1], tgt[leg][2])[level - 1]
                self.pb[name].rotation_euler[0] += math.radians(want - self.cur_th(name))
        if abd:
            self.upd()
            for leg, phi in abd.items():
                pb = self.pb[LEGS[leg][0]]
                H = pb.head.copy()
                for it in range(2):   # swing out, then one correction for what the leg-plane approximation missed
                    pb.matrix = Matrix.Translation(H) @ Matrix.Rotation(-phi, 4, "Y") @ Matrix.Translation(-H) @ pb.matrix
                    self.upd()
                    got, want = self.pb[LEGS[leg][3]].head, self.want_foot[leg]
                    phi = math.atan2(want.x - H.x, H.z - want.z) - math.atan2(got.x - H.x, H.z - got.z)
                    if abs(phi) < 1e-4:
                        break
        return err

    def key(self, frame):
        for p in self.pb:
            p.keyframe_insert("rotation_euler", frame=frame, group=p.name)
        self.pb["root"].keyframe_insert("location", frame=frame, group="root")
        for leg, v in LEGS.items():   # scapula slide on the upper arms (zero unless a paw was out of reach)
            if leg[0] == "F":
                self.pb[v[0]].keyframe_insert("location", frame=frame, group=v[0])


# ---------------------------------------------------------------- gait helpers
def gait_foot(phase, S, H, beta, hind, lift_bias=0.0, c=0.0):
    """Foot target for one leg at gait phase in [0, 1). Stance first (touchdown at phase 0, foot forward)."""
    phase %= 1.0
    if phase < beta:
        s = phase / beta
        dy = c + S * 0.5 - S * s
        dd = lerp(6.0, -24.0, ss(s, 0.35, 1.0))                  # pastern / cannon rolls over the planted paw
        return (dy, 0.0, dd, 0.0)
    s = (phase - beta) / (1.0 - beta)
    dy = c - S * 0.5 + S * ss(s, 0.05, 0.95)
    dz = H * math.sin(math.pi * s) ** 0.8 + lift_bias * math.sin(math.pi * s)
    if hind:
        dd = lerp(-24.0, 6.0, ss(s, 0.3, 1.0)) - 22.0 * math.sin(math.pi * s)
        dp = -30.0 * math.sin(math.pi * s)
    else:
        dd = lerp(-24.0, 6.0, ss(s, 0.45, 1.0)) - 70.0 * math.sin(math.pi * min(1.0, s * 1.15))   # carpus folds
        dp = -40.0 * math.sin(math.pi * s)
    return (dy, dz, dd, dp)


SCAP_MAX = 0.07   # how far the shoulder blade may slide (m): real canines get ~5-8 cm of reach from it
FORE_C = 0.0   # fore stance centre shift (m, + forward); set per animal: a negative value keeps the touchdown in reach


def gait_feet(t, offs, S, H, beta, Sh=None):
    # Every planted foot slides back at body speed, so all four legs MUST share one stride length or a pair skates.
    # (Sh used to give the hinds a shorter stride: they skated ~4 cm a step in the gallop / bound.) Sh is ignored;
    # the fore stance is shifted back by FORE_C instead, so the forward reach stays inside the leg length.
    return {leg: gait_foot(t - offs[leg], S, H, beta, leg[0] == "H", c=(FORE_C if leg[0] == "F" else 0.0)) for leg in LEGS}


WALK_OFF = {"HL": 0.0, "FL": 0.25, "HR": 0.5, "FR": 0.75}     # touchdown times: lateral sequence LH, LF, RH, RF
TROT_OFF = {"FL": 0.0, "HR": 0.0, "FR": 0.5, "HL": 0.5}
GALLOP_OFF = {"HL": 0.0, "HR": 0.1, "FR": 0.4, "FL": 0.5}  # touchdown times: rotary gallop


def ears(rx, rz=0.0):
    return {"ear.L": (rx, 0, rz), "ear.R": (rx, 0, -rz)}


def merge(*ds):
    out = {}
    for d in ds: out.update(d)
    return out


# ---------------------------------------------------------------- clips: name -> (frames, loop, fn(t))
def c_idle(t):
    w = 2 * math.pi * t
    look = 14.0 * math.sin(w) * ss(abs(math.sin(w)), 0.2, 0.9)
    flick = pulse(t, 0.30, 0.36) * -25.0
    return {"root": (0.0, 0.004 * math.sin(3 * w), 0.0, 0.0),
            "rot": merge({"chest": (0.8 * math.sin(3 * w), 0, 0), "spine2": (0.5 * math.sin(3 * w + 0.6), 0, 0),
                          "neck1": (-6.0 + 2.0 * math.sin(w + 1.0), 0, look * 0.4), "neck2": (2.0, 0, look * 0.6),
                          "head": (4.0, 0, 0), "jaw": (-7.0 - 1.5 * math.sin(6 * w), 0, 0), "tail1": (-6.0, 0, 5.0 * math.sin(w)), "tail2": (-4.0, 0, 4.0 * math.sin(w - 0.7))},
                         {"ear.L": (flick, 0, 0), "ear.R": (0, 0, 0)}),
            "feet": {}}


def c_sniff(t):
    w = 2 * math.pi * t
    sn = math.sin(w * 10) * 2.5 * ss(t, 0.15, 0.3) * (1 - ss(t, 0.8, 0.95))
    dn = ss(t, 0.0, 0.2) * (1 - ss(t, 0.85, 1.0))
    return {"root": (-0.03 * dn, -0.05 * dn, -7.0 * dn, 0.0),
            "rot": merge({"neck1": (-48.0 * dn, 0, 6.0 * math.sin(w * 2) * dn), "neck2": (-26.0 * dn + sn, 0, 0),
                          "head": (-6.0 * dn + sn, 0, 0), "tail1": (-4.0, 0, 6.0 * math.sin(w * 2))}, ears(8.0 * dn)),
            "feet": {}}


def c_walk(t):
    w = 2 * math.pi * t
    return {"root": (0.0, -0.018 - 0.008 * math.cos(2 * w), 0.6 * math.sin(2 * w), 1.5 * math.sin(w)),
            "rot": merge({"spine1": (0, 0, 2.0 * math.sin(w)), "spine2": (0, 0, -2.0 * math.sin(w)),
                          "neck1": (-10.0 + 2.5 * math.sin(2 * w + 0.8), 0, 0), "head": (6.0, 0, 0), "jaw": (-7.0, 0, 0),
                          "tail1": (-8.0, 0, 7.0 * math.sin(w)), "tail2": (-4.0, 0, 6.0 * math.sin(w - 0.8)),
                          "tail3": (0, 0, 5.0 * math.sin(w - 1.6))}, ears(4.0)),
            "feet": gait_feet(t, WALK_OFF, 0.42, 0.075, 0.62)}


def c_stalk(t):
    w = 2 * math.pi * t
    return {"root": (0.0, -0.10 - 0.004 * math.cos(2 * w), -3.0, 1.0 * math.sin(w)),
            "rot": merge({"neck1": (-26.0, 0, 0), "neck2": (-6.0, 0, 0), "head": (20.0, 0, 0), "jaw": (-3.0, 0, 0),
                          "tail1": (-22.0, 0, 3.0 * math.sin(w)), "tail2": (-6.0, 0, 0)}, ears(14.0)),
            "feet": gait_feet(t, WALK_OFF, 0.30, 0.055, 0.76)}


def c_trot(t):
    w = 2 * math.pi * t
    return {"root": (0.0, 0.012 * math.cos(2 * w) - 0.035, 0.0, 2.0 * math.sin(w)),
            "rot": merge({"neck1": (-14.0 + 1.5 * math.sin(2 * w), 0, 0), "head": (10.0, 0, 0), "jaw": (-10.0, 0, 0),
                          "spine1": (0, 0, 2.5 * math.sin(w)), "spine2": (0, 0, -2.5 * math.sin(w)),
                          "tail1": (4.0, 0, 6.0 * math.sin(w)), "tail2": (-4.0, 0, 5.0 * math.sin(w - 0.8))}, ears(-6.0)),
            "feet": gait_feet(t, TROT_OFF, 0.56, 0.095, 0.46)}


def c_gallop(t):
    w = 2 * math.pi * t
    flex = math.cos(w)            # +1 gathered (hind touchdown, phase 0), -1 extended (fore reach)
    return {"root": (0.0, -0.07 + 0.035 * math.sin(w - 0.6), 2.0 * math.sin(w + 0.4), 0.0),
            "rot": merge({"spine1": (-3.0 * flex, 0, 0), "spine2": (-2.5 * flex, 0, 0), "chest": (-1.0 * flex, 0, 0),
                          "neck1": (-12.0 + 5.0 * flex, 0, 0), "neck2": (-4.0, 0, 0), "head": (10.0 - 3.0 * flex, 0, 0),
                          "jaw": (-8.0, 0, 0),
                          "tail1": (22.0 + 6.0 * flex, 0, 0), "tail2": (-6.0 + 5.0 * flex, 0, 0), "tail3": (-4.0, 0, 0)},
                         ears(-35.0)),
            "feet": gait_feet(t, GALLOP_OFF, 0.56, 0.12, 0.24, Sh=0.52)}


def c_growl(t):
    w = 2 * math.pi * t
    tr = math.sin(w * 9) * 0.6
    fy = 0.07
    return {"root": (-0.045, -0.06 + 0.002 * math.sin(w * 9), -5.0, 0.0),
            "rot": merge({"neck1": (-16.0 + tr, 0, 0), "neck2": (-6.0, 0, 0), "head": (14.0 + tr, 0, 0),
                          "jaw": (-14.0 - 3.0 * math.sin(w * 2), 0, 0),
                          "upperarm.L": (0, 0, -9.0), "upperarm.R": (0, 0, 9.0),
                          "tail1": (-18.0, 0, 0), "tail2": (-8.0, 0, 0)}, ears(-60.0, 10.0)),
            "feet": {"FL": (fy, 0.0, 0.0, 0.0), "FR": (fy, 0.0, 0.0, 0.0)}}


def c_bark(t):
    b = pulse(t, 0.08, 0.45)
    return {"root": (0.02 * b, -0.02 * b, -2.0 * b, 0.0),
            "rot": merge({"neck1": (-10.0 + 6.0 * b, 0, 0), "head": (6.0 + 6.0 * b, 0, 0), "jaw": (-26.0 * b, 0, 0),
                          "tail1": (-4.0 + 10.0 * b, 0, 0)}, ears(8.0 - 20.0 * b)),
            "feet": {}}


def c_howl(t):
    up = ss(t, 0.05, 0.3) * (1 - ss(t, 0.82, 1.0))
    mouth = ss(t, 0.18, 0.35) * (1 - ss(t, 0.75, 0.9))
    vib = math.sin(t * 2 * math.pi * 5) * 1.2 * mouth
    return {"root": (-0.03 * up, -0.03 * up, 5.0 * up, 0.0),
            "rot": merge({"chest": (4.0 * up, 0, 0), "neck1": (34.0 * up, 0, 0), "neck2": (24.0 * up, 0, 0),
                          "head": (26.0 * up + vib, 0, 0), "jaw": (-22.0 * mouth, 0, 0),
                          "tail1": (-14.0 * up, 0, 0)}, ears(-28.0 * up)),
            "feet": {}}


def c_lunge(t):
    crouch = ss(t, 0.0, 0.28) * (1 - ss(t, 0.28, 0.42))
    air = pulse(t, 0.3, 0.72)
    land = pulse(t, 0.62, 0.95)
    fwd = ss(t, 0.28, 0.6)                   # ends forward: the game moves the wolf by LUNGE_D at the end
    root = (-0.07 * crouch + LUNGE_D * fwd, -0.10 * crouch + 0.16 * air - 0.05 * land, -7.0 * crouch + 0.5 * air - 5.0 * land, 0.0)
    fore = (LUNGE_D * fwd, 0.14 * air, -55.0 * air, -25.0 * air)
    hind = (LUNGE_D * fwd - 0.30 * air, 0.16 * air, -35.0 * air, -25.0 * air)
    sp = 0.03 * (1 - ss(t, 0.75, 1.0))     # stagger between the paws fades out: the end pose is the rest pose
    return {"root": root,
            "rot": merge({"neck1": (-10.0 * crouch - 4.0 * air, 0, 0), "head": (10.0 * crouch + 6.0 * air, 0, 0),
                          "jaw": (-32.0 * pulse(t, 0.3, 0.8), 0, 0), "spine1": (-8.0 * crouch - 2.0 * air, 0, 0),
                          "spine2": (-1.0 * air, 0, 0), "tail1": (14.0 * air, 0, 0)}, ears(-45.0 * max(crouch, air))),
            "feet": {"FL": fore, "FR": (fore[0] + sp, fore[1], fore[2], fore[3]), "HL": hind,
                     "HR": (hind[0] - sp, hind[1], hind[2], hind[3])}}


LUNGE_D = 0.55


def c_feed(t):
    tear = pulse(t, 0.35, 0.55)
    chew = math.sin(t * 2 * math.pi * 4) * (1 - tear)
    return {"root": (-0.035 * tear, -0.04, -5.0, 2.0 * tear),
            "rot": merge({"neck1": (-46.0 + 14.0 * tear, 0, 0), "neck2": (-18.0, 0, 18.0 * tear),
                          "head": (10.0 + 10.0 * tear, 0, 0), "jaw": (-6.0 - 6.0 * max(0.0, chew) - 10.0 * tear, 0, 0),
                          "tail1": (-12.0, 0, 0)}, ears(-15.0)),
            "feet": {"FL": (0.08, 0.0, 0.0, 0.0), "FR": (0.06, 0.0, 0.0, 0.0)}}


def c_hit(t):
    k = pulse(t, 0.0, 1.0) * (1 - 0.3 * t)
    return {"root": (-0.06 * k, -0.03 * k, -4.0 * k, 7.0 * k),
            "rot": merge({"neck1": (-6.0 * k, 0, 0), "neck2": (0, 0, 22.0 * k), "head": (10.0 * k, 0, 0),
                          "jaw": (-14.0 * k, 0, 0), "spine2": (0, 0, -6.0 * k), "tail1": (-15.0 * k, 0, 0)}, ears(-50.0 * k)),
            "feet": {}}


def c_death(t):
    f = ss(t, 0.0, 0.75)
    g = ss(t, 0.0, 0.35)
    # collapse onto the right side about a pivot at the right flank, settle
    return {"root": (),
            "rot": merge({"neck1": (-20.0 * f, 0, 14.0 * f), "neck2": (-8.0 * f, 0, 10.0 * f), "head": (6.0 * f, 0, 0),
                          "jaw": (-12.0 * f, 0, 0), "tail1": (-10.0 * f, 0, 18.0 * f), "tail2": (0, 0, 10.0 * f)},
                         ears(-30.0 * f)),
            "roll": -88.0 * ss(t, 0.15, 0.85),
            "fk": {"upperarm.L": 25.0 * g, "forearm.L": -20.0 * g, "wrist.L": -25.0 * f, "upperarm.R": 10.0 * g,
                   "forearm.R": -10.0 * g, "wrist.R": -20.0 * f, "thigh.L": 18.0 * g, "shin.L": -16.0 * g, "hock.L": 15.0 * f,
                   "thigh.R": 8.0 * g, "shin.R": -10.0 * g, "hock.R": 10.0 * f}}


BEND_SIGN = {}        # bone -> +1 / -1, filled by Rig(): sign of a +rz that bends it to the animal's left
FOOT_REST = {}        # leg -> rest paw position (armature space), filled by Rig()
TURN_STEP_ANG = 0.40  # body yaw (rad) under one planted foot: the per-step sweep is the same at any playback speed
TURN_BETA = 0.62      # stance share: >= 2 feet always down while it shuffles round


def turn_rate(frames):
    """Yaw rate (rad/s) a turn clip of this length is authored for at 1x: Godot plays it at |yaw rate| / this."""
    return TURN_STEP_ANG / (TURN_BETA * frames / FPS)


def turn_clip(sgn, frames, lift=0.06, look=16.0, bend=5.0):
    """Turning on the spot, sgn +1 = left (CCW from above), -1 = right. The animal pivots about its own origin (the
    Godot node turns about it): each planted paw stays fixed in the world, so in the body frame it travels along an
    arc round the pivot (front paws drift outward-opposite to the turn, hind paws the other way - the hinds cross
    under, the fores lead), then swings back in a low, quick step. Head and neck lead into the turn, spine curves."""
    def fn(t):
        w = 2 * math.pi * t
        feet = {}
        for leg, p0 in FOOT_REST.items():
            ph = (t - WALK_OFF[leg]) % 1.0
            if ph < TURN_BETA:
                u = ph / TURN_BETA
                lz = 0.0
                dd = dp = 0.0
            else:
                s = (ph - TURN_BETA) / (1.0 - TURN_BETA)
                u = 1.0 - ss(s, 0.05, 0.95)
                k = math.sin(math.pi * s)
                lz = lift * k ** 0.8
                dd = -(22.0 if leg[0] == "H" else 45.0) * k
                dp = -(25.0 if leg[0] == "H" else 30.0) * k
            a = -sgn * TURN_STEP_ANG * (u - 0.5)     # body-frame angle of a world-fixed point as the body yaws
            ca, sa = math.cos(a), math.sin(a)
            x = p0.x * ca - p0.y * sa                 # Blender +Z-up rotation by a (CCW for a > 0)
            y = p0.x * sa + p0.y * ca
            feet[leg] = (y - p0.y, lz, dd, dp, x - p0.x)
        def lf(b, deg):   # deg to the left of the turn direction (C-curve: head and tail both into the turn)
            return deg * sgn * BEND_SIGN.get(b, 1.0)
        return {"root": (0.0, -0.012 - 0.004 * math.cos(4 * w), 0.0, 0.0),
                "rot": merge({"spine1": (0, 0, lf("spine1", bend)), "spine2": (0, 0, lf("spine2", bend)),
                              "chest": (0, 0, lf("chest", 0.5 * bend)), "neck1": (-6.0, 0, lf("neck1", look * 0.45)),
                              "neck2": (0, 0, lf("neck2", look * 0.55)), "head": (4.0, 0, 0),
                              "tail1": (-6.0, 0, lf("tail1", 4.0))}, ears(4.0)),
                "feet": feet}
    return fn


c_turn = turn_clip(1, 24)   # (kept for importers)


CLIPS = {
    # name: (frames, loop, fn)
    "idle": (90, True, c_idle),
    "turn_l": (24, True, turn_clip(1, 24)),
    "turn_r": (24, True, turn_clip(-1, 24)),
    "sniff": (60, True, c_sniff),
    "walk": (24, True, c_walk),
    "stalk": (48, True, c_stalk),
    "trot": (16, True, c_trot),
    "gallop": (12, True, c_gallop),
    "growl": (30, True, c_growl),
    "bark": (20, False, c_bark),
    "howl": (90, False, c_howl),
    "lunge": (24, False, c_lunge),
    "feed": (60, True, c_feed),
    "hit": (12, False, c_hit),
    "death": (40, False, c_death),
}
# body speed (m/s) each locomotion clip is authored for, at 1x playback (stride / stance time) -> Godot scales by speed
CLIP_SPEED = {"walk": 0.42 / (0.62 * 24 / FPS), "stalk": 0.30 / (0.76 * 48 / FPS), "trot": 0.56 / (0.46 * 16 / FPS),
              "gallop": 0.56 / (0.24 * 12 / FPS), "turn": turn_rate(24)}


def death_root(rig, d, t):
    """Death needs a roll about the right flank on the ground instead of the body centre."""
    roll = d.get("roll", 0.0)
    R = Euler((0.0, math.radians(roll), 0.0), "XYZ").to_matrix()
    piv = DEATH_PIVOT
    c = piv - rig.root_h0
    lift = 0.0
    loc = c - R @ c
    # settle: body centre ends ~0.13 above ground (half the chest width)
    loc.z += lift
    loc.x += DEATH_DX * (roll / -88.0)   # keep the carcass where the wolf stood
    rig.pb["root"].rotation_euler = (0.0, math.radians(roll), 0.0)
    rig.pb["root"].location = loc


def author(ao):
    # The clips are authored in 30 fps frames (CLIP_SPEED, turn_rate and the game's speed scaling all assume it).
    # A factory-startup scene is 24 fps and the glTF export converts frames to seconds with it: every clip used to
    # play 25 % slow in game, so a planted paw slid at ~20 % of the body's speed. Pin it.
    scn = bpy.context.scene
    scn.render.fps = FPS
    scn.render.fps_base = 1.0
    rig = Rig(ao)
    ao.animation_data_create()
    report = {}
    for name, (n, loop, fn) in CLIPS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        ao.animation_data.action = act
        worst = 0.0
        for f in range(n + 1):
            t = f / n
            if not loop and f == n: t = 1.0
            d = fn(t % 1.0 if loop else t)
            worst = max(worst, rig.pose(d))
            if "roll" in d:
                death_root(rig, d, t)
            rig.key(f)
        act.use_frame_range = True
        act.frame_start = 0
        act.frame_end = n
        act.use_cyclic = loop
        report[name] = round(worst, 3)
    ao.animation_data.action = None
    rig.reset()
    return report
