"""
Bear v3 clips (wolf_anim.author on the shared 30-bone layout, 2-bone leg IK).
Clip names match the wolf's so Wolf.gd's rigged path drives the bear unchanged:
idle, sniff, walk (heavy 4-beat, head low and swinging), trot, gallop (the charge: rotary bound, back rolling),
growl (huffing, jaw popping, head swaying), lunge (maul: rear a little and drive both forepaws forward),
feed, hit, death, plus stand (rears up on the hind legs to look) and roar (head up, jaw wide).
Ear note: +rx lifts, -rx flattens.
"""
import math
from wolf_anim import gait_feet, merge, pulse, ss, WALK_OFF, TROT_OFF, FPS, turn_clip, turn_rate

GALLOP_OFF = {"HL": 0.0, "HR": 0.08, "FL": 0.45, "FR": 0.55}


def ears(rx):
    return {"ear.L": (rx, 0, 0), "ear.R": (rx, 0, 0)}


def c_idle(t):
    w = 2 * math.pi * t
    look = 12.0 * math.sin(w)
    return {"root": (0.0, 0.006 * math.sin(2 * w), 0.0, 0.8 * math.sin(w)),
            "rot": merge({"chest": (1.0 * math.sin(2 * w), 0, 0), "neck1": (-6.0, 0, look * 0.5), "neck2": (0, 0, look * 0.5),
                          "jaw": (-6.0 - 2.0 * math.sin(4 * w), 0, 0)}, ears(0.0)),
            "feet": {}}


def c_sniff(t):
    w = 2 * math.pi * t
    dn = ss(t, 0.0, 0.2) * (1 - ss(t, 0.8, 1.0))
    sn = math.sin(w * 12) * 2.0 * dn
    return {"root": (0.0, -0.03 * dn, -3.0 * dn, 0.0),
            "rot": merge({"neck1": (-28.0 * dn, 0, 10.0 * math.sin(w * 2) * dn), "head": (10.0 * dn + sn, 0, 0), "jaw": (-3.0, 0, 0)}, ears(5.0 * dn)),
            "feet": {}}


def c_walk(t):
    w = 2 * math.pi * t
    return {"root": (0.0, -0.02 * math.cos(2 * w) - 0.03, 0.8 * math.sin(2 * w), 3.0 * math.sin(w)),   # heavy side roll
            "rot": merge({"spine1": (0, 0, 3.0 * math.sin(w)), "spine2": (0, 0, -3.0 * math.sin(w)),
                          "neck1": (-10.0 + 2.0 * math.sin(2 * w), 0, 6.0 * math.sin(w)), "head": (6.0, 0, 0), "jaw": (-6.0, 0, 0)}, ears(0.0)),
            "feet": gait_feet(t, WALK_OFF, 0.50, 0.12, 0.66)}


def c_trot(t):
    w = 2 * math.pi * t
    return {"root": (0.0, 0.015 * math.cos(2 * w) - 0.05, 0.0, 2.5 * math.sin(w)),
            "rot": merge({"neck1": (-8.0, 0, 4.0 * math.sin(w)), "head": (4.0, 0, 0), "jaw": (-8.0, 0, 0)}, ears(-5.0)),
            "feet": gait_feet(t, TROT_OFF, 0.66, 0.15, 0.48)}


GALLOP_S = 0.60   # stance stride (m): 0.70 needed the full 7 cm scapula slide both ways - the back skin creased


def c_gallop(t):
    """The charge: a rolling bound, back flexing, head low and forward, mouth open, ears back."""
    w = 2 * math.pi * t
    flex = math.cos(w)
    # the back rounds hard as the hinds reach under (shares the reach with the hips - a thigh swinging 60 deg alone
    # folded the flank skin into a crease), but extends only a little: more lifts the shoulders out of the fores' reach
    def sp(gather, extend):
        return (gather if flex > 0.0 else extend) * flex
    return {"root": (0.0, -0.08 + 0.06 * math.sin(w - 0.5), 4.0 * math.sin(w + 0.4), 0.0),
            "rot": merge({"spine1": (-sp(11.0, 5.0), 0, 0), "spine2": (-sp(8.0, 4.0), 0, 0), "chest": (-sp(3.0, 2.0), 0, 0),
                          "neck1": (-6.0 + 4.0 * flex, 0, 0), "head": (4.0, 0, 0), "jaw": (-18.0, 0, 0)}, ears(-30.0)),
            "feet": gait_feet(t, GALLOP_OFF, GALLOP_S, 0.18, 0.30)}


def c_growl(t):
    """Huffing / jaw popping, head low and swaying - the guard / warn stance."""
    w = 2 * math.pi * t
    pop = max(0.0, math.sin(w * 3)) ** 3
    return {"root": (-0.03, -0.06, -4.0, 1.5 * math.sin(w)),
            "rot": merge({"neck1": (-14.0, 0, 10.0 * math.sin(w)), "neck2": (-4.0, 0, 0), "head": (10.0, 0, 0),
                          "jaw": (-8.0 - 22.0 * pop, 0, 0)}, ears(-40.0)),
            "feet": {"FL": (0.06, 0.0, 0.0, 0.0), "FR": (0.06, 0.0, 0.0, 0.0)}}


def c_lunge(t):
    """Maul: drops onto the forehand, then rears a little and drives both paws forward, jaw wide."""
    crouch = ss(t, 0.0, 0.25) * (1 - ss(t, 0.25, 0.4))
    rear = pulse(t, 0.25, 0.75)
    fwd = ss(t, 0.25, 0.5)                    # ends forward: the game moves the bear by LUNGE_D at the end
    step = ss(t, 0.5, 0.8)                    # the hind feet step up under it (they were dragged before)
    lift = pulse(t, 0.5, 0.8)
    sp = 0.04 * (1 - ss(t, 0.75, 1.0))
    fore = (LUNGE_D * fwd, 0.28 * rear, -30.0 * rear, -30.0 * rear)
    return {"root": (-0.05 * crouch + LUNGE_D * fwd, -0.06 * crouch + 0.10 * rear, -5.0 * crouch + 14.0 * rear, 0.0),
            "rot": merge({"neck1": (-10.0 * crouch - 10.0 * rear, 0, 0), "head": (10.0 * rear, 0, 0),
                          "jaw": (-40.0 * pulse(t, 0.2, 0.85), 0, 0)}, ears(-45.0)),
            "feet": {"FL": fore, "FR": (fore[0] + sp, fore[1], fore[2], fore[3]),
                     "HL": (LUNGE_D * step, 0.10 * lift, -20.0 * lift, -20.0 * lift),
                     "HR": (LUNGE_D * ss(t, 0.58, 0.88), 0.10 * pulse(t, 0.58, 0.88), -20.0 * pulse(t, 0.58, 0.88), -20.0 * pulse(t, 0.58, 0.88))}}


LUNGE_D = 0.35


def c_stand(t):
    """Rears up on the hind legs to look / smell, then drops back down."""
    up = ss(t, 0.1, 0.4) * (1 - ss(t, 0.7, 0.95))
    w = 2 * math.pi * t
    return {"root": (-0.22 * up, 0.40 * up, 62.0 * up, 0.0),
            # back rounded, not sway-backed: spine flexed forward a little as it rears
            "rot": merge({"spine1": (-9.0 * up, 0, 0), "spine2": (-7.0 * up, 0, 0), "neck1": (-34.0 * up, 0, 8.0 * math.sin(w * 2) * up), "head": (-10.0 * up, 0, 0), "jaw": (-6.0, 0, 0)}, ears(10.0 * up)),
            "fk_feet": True,
            "feet": {"FL": (0.20 * up, 0.75 * up, -60.0 * up, -40.0 * up), "FR": (0.22 * up, 0.75 * up, -60.0 * up, -40.0 * up),
                     "HL": (0.10 * up, 0.0, 10.0 * up, 0.0), "HR": (0.13 * up, 0.0, 10.0 * up, 0.0)}}


def c_roar(t):
    r = ss(t, 0.1, 0.3) * (1 - ss(t, 0.75, 0.95))
    trem = math.sin(t * 2 * math.pi * 7) * 1.5 * r
    return {"root": (-0.04 * r, -0.03 * r, -3.0 * r, 0.0),
            "rot": merge({"neck1": (6.0 * r, 0, 0), "neck2": (8.0 * r, 0, 0), "head": (-6.0 * r + trem, 0, 0),
                          "jaw": (-45.0 * r, 0, 0)}, ears(-45.0 * r)),
            "feet": {"FL": (0.05 * r, 0.0, 0.0, 0.0), "FR": (0.05 * r, 0.0, 0.0, 0.0)}}


def c_feed(t):
    tear = pulse(t, 0.35, 0.55)
    chew = math.sin(t * 2 * math.pi * 3) * (1 - tear)
    return {"root": (-0.03, -0.05, -5.0, 2.0 * tear),
            "rot": merge({"neck1": (-34.0 + 10.0 * tear, 0, 0), "neck2": (-12.0, 0, 14.0 * tear),
                          "head": (14.0 + 8.0 * tear, 0, 0), "jaw": (-6.0 - 8.0 * max(0.0, chew) - 14.0 * tear, 0, 0)}, ears(-10.0)),
            "feet": {"FL": (0.10, 0.0, 0.0, 0.0), "FR": (0.07, 0.0, 0.0, 0.0)}}


def c_hit(t):
    k = pulse(t, 0.0, 1.0) * (1 - 0.3 * t)
    return {"root": (-0.06 * k, -0.04 * k, -3.0 * k, 6.0 * k),
            "rot": merge({"neck1": (-4.0 * k, 0, 0), "neck2": (0, 0, 18.0 * k), "head": (8.0 * k, 0, 0),
                          "jaw": (-25.0 * k, 0, 0)}, ears(-40.0 * k)),
            "feet": {}}


def c_death(t):
    f = ss(t, 0.0, 0.75)
    return {"root": (),
            "rot": merge({"neck1": (-14.0 * f, 0, 10.0 * f), "neck2": (-8.0 * f, 0, 8.0 * f), "head": (8.0 * f, 0, 0),
                          "jaw": (-30.0 * f, 0, 0)}, ears(-30.0 * f)),
            "roll": -88.0 * ss(t, 0.15, 0.85),
            "fk": {"upperarm.L": 30.0 * f, "forearm.L": 6.0 * f, "wrist.L": -10.0 * f, "upperarm.R": 20.0 * f,
                   "forearm.R": 4.0 * f, "wrist.R": -6.0 * f, "thigh.L": -25.0 * f, "shin.L": 12.0 * f, "hock.L": -10.0 * f,
                   "thigh.R": -14.0 * f, "shin.R": 8.0 * f, "hock.R": -6.0 * f}}


CLIPS = {
    "idle": (90, True, c_idle),
    "turn_l": (32, True, turn_clip(1, 32)),
    "turn_r": (32, True, turn_clip(-1, 32)),
    "sniff": (60, True, c_sniff),
    "walk": (36, True, c_walk),
    "trot": (20, True, c_trot),
    "gallop": (16, True, c_gallop),
    "growl": (45, True, c_growl),
    "lunge": (28, False, c_lunge),
    "stand": (90, False, c_stand),
    "roar": (60, False, c_roar),
    "feed": (75, True, c_feed),
    "hit": (14, False, c_hit),
    "death": (50, False, c_death),
}
CLIP_SPEED = {"walk": 0.50 / (0.66 * 36 / FPS), "trot": 0.66 / (0.48 * 20 / FPS), "gallop": GALLOP_S / (0.30 * 16 / FPS), "turn": turn_rate(32)}
