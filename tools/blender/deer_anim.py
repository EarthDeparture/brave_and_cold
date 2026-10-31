"""
Deer v3 clips (authored by wolf_anim.author on the shared 30-bone layout; leg IK keeps planted hooves planted).
TLD deer behaviour: grazes nose-down with the forelegs a little spread, lifts its head to look round while chewing;
on alarm it freezes head-high, ears forward, tail half up, and stamps a forefoot; it bolts in long bounding strides
with the tail raised as a white flag. Ears: +rx lifts them, rz swings them forward / back.
"""
import math
from wolf_anim import gait_feet, merge, pulse, ss, lerp, WALK_OFF, TROT_OFF, FPS, turn_clip, turn_rate

BOUND_OFF = {"HL": 0.0, "HR": 0.06, "FL": 0.42, "FR": 0.50}   # transverse bound: hinds nearly together, long flight


def ears(rx, rz=0.0):
    return {"ear.L": (rx, 0, rz), "ear.R": (rx, 0, -rz)}


def c_idle(t):
    w = 2 * math.pi * t
    look = 18.0 * math.sin(w) * ss(abs(math.sin(w)), 0.3, 0.9)
    return {"root": (0.0, 0.003 * math.sin(3 * w), 0.0, 0.0),
            "rot": merge({"chest": (0.6 * math.sin(3 * w), 0, 0), "neck1": (2.0 * math.sin(w + 1.0), 0, look * 0.3),
                          "neck2": (0, 0, look * 0.5), "jaw": (-3.0 * max(0.0, math.sin(w * 8)), 0, 0),
                          "tail1": (-5.0 + 25.0 * pulse(t, 0.62, 0.68), 0, 0)},
                         {"ear.L": (12.0 * pulse(t, 0.2, 0.26), 0, 0), "ear.R": (12.0 * pulse(t, 0.45, 0.5), 0, 0)}),
            "feet": {}}


def c_graze(t):
    """Nose down at the snow, chewing; a look-up halfway through."""
    w = 2 * math.pi * t
    up = ss(t, 0.48, 0.58) * (1 - ss(t, 0.78, 0.9))
    dn = 1.0 - up
    chew = math.sin(w * 10) * 4.0
    return {"root": (-0.03 * dn, -0.05 * dn, -6.0 * dn, 0.0),
            "rot": merge({"neck1": (-88.0 * dn + 4.0 * up, 0, 4.0 * math.sin(w * 2) * dn), "neck2": (-30.0 * dn, 0, 0),
                          "head": (28.0 * dn, 0, 0), "jaw": (-4.0 + min(0.0, chew), 0, 0), "tail1": (-6.0, 0, 3.0 * math.sin(w * 3))},
                         ears(-8.0 * dn + 10.0 * up, 8.0 * up)),
            "feet": {"FL": (0.10 * dn, 0.0, 0.0, 0.0), "FR": (0.07 * dn, 0.0, 0.0, 0.0)}}


def c_alert(t):
    """Frozen head-high, ears forward, tail half up; a forefoot stamp."""
    stamp = pulse(t, 0.45, 0.62)
    return {"root": (-0.01, 0.01, 1.5, 0.0),
            "rot": merge({"neck1": (14.0, 0, 0), "neck2": (6.0, 0, 0), "head": (-10.0, 0, 0), "tail1": (30.0, 0, 0),
                          "tail2": (10.0, 0, 0)}, ears(18.0, 22.0)),
            "feet": {"FL": (0.03 * stamp, 0.09 * stamp, -20.0 * stamp, -15.0 * stamp)}}


def c_walk(t):
    w = 2 * math.pi * t
    return {"root": (0.0, -0.01 * math.cos(2 * w) - 0.05, 0.5 * math.sin(2 * w), 1.2 * math.sin(w)),
            "rot": merge({"neck1": (-6.0 + 3.0 * math.sin(2 * w + 0.6), 0, 0), "head": (3.0, 0, 0),
                          "tail1": (-4.0, 0, 6.0 * math.sin(w))}, ears(4.0)),
            "feet": gait_feet(t, WALK_OFF, 0.42, 0.10, 0.64)}


def c_trot(t):
    w = 2 * math.pi * t
    return {"root": (0.0, 0.014 * math.cos(2 * w) - 0.05, 0.0, 1.5 * math.sin(w)),
            "rot": merge({"neck1": (4.0, 0, 0), "head": (-4.0, 0, 0), "tail1": (25.0, 0, 0)}, ears(10.0, 10.0)),
            "feet": gait_feet(t, TROT_OFF, 0.60, 0.14, 0.45)}


def c_bound(t):
    """Flight: long bounding gallop, spine flexing, tail up as a white flag, ears back."""
    w = 2 * math.pi * t
    flex = math.cos(w)
    return {"root": (0.0, -0.08 + 0.07 * math.sin(w - 0.5), 3.0 * math.sin(w + 0.4), 0.0),
            "rot": merge({"spine1": (-4.0 * flex, 0, 0), "spine2": (-3.0 * flex, 0, 0),
                          "neck1": (-8.0 + 6.0 * flex, 0, 0), "head": (-2.0 * flex, 0, 0),
                          "tail1": (75.0, 0, 0), "tail2": (25.0, 0, 0), "tail3": (10.0, 0, 0)}, ears(-15.0, -25.0)),
            "feet": gait_feet(t, BOUND_OFF, 0.62, 0.20, 0.22, Sh=0.60)}


def c_hit(t):
    k = pulse(t, 0.0, 1.0) * (1 - 0.3 * t)
    return {"root": (-0.05 * k, -0.04 * k, -3.0 * k, 6.0 * k),
            "rot": merge({"neck1": (10.0 * k, 0, 0), "neck2": (0, 0, 20.0 * k), "head": (-8.0 * k, 0, 0),
                          "spine2": (0, 0, -5.0 * k), "tail1": (60.0 * k, 0, 0)}, ears(-30.0 * k)),
            "feet": {}}


def c_death(t):
    f = ss(t, 0.0, 0.75)
    g_ = ss(t, 0.0, 0.35)
    return {"root": (),
            "rot": merge({"neck1": (-30.0 * f, 0, 25.0 * f), "neck2": (-20.0 * f, 0, 15.0 * f), "head": (10.0 * f, 0, 0),
                          "jaw": (-6.0 * f, 0, 0), "tail1": (-10.0 * f, 0, 0)}, ears(-35.0 * f)),
            "roll": -88.0 * ss(t, 0.15, 0.85),
            # TLD refs: a dead deer lies on its side with the legs out straight and stiff
            "fk": {"upperarm.L": 28.0 * f, "forearm.L": 6.0 * f, "wrist.L": -4.0 * f, "upperarm.R": 18.0 * f,
                   "forearm.R": 4.0 * f, "wrist.R": -3.0 * f, "thigh.L": -22.0 * f, "shin.L": 10.0 * f, "hock.L": -8.0 * f,
                   "thigh.R": -12.0 * f, "shin.R": 6.0 * f, "hock.R": -5.0 * f}}


CLIPS = {
    "idle": (90, True, c_idle),
    "turn_l": (28, True, turn_clip(1, 28)),
    "turn_r": (28, True, turn_clip(-1, 28)),
    "graze": (150, True, c_graze),
    "alert": (60, True, c_alert),
    "walk": (32, True, c_walk),
    "trot": (18, True, c_trot),
    "bound": (16, True, c_bound),
    "hit": (12, False, c_hit),
    "death": (45, False, c_death),
}
CLIP_SPEED = {"walk": 0.42 / (0.64 * 32 / FPS), "trot": 0.60 / (0.45 * 18 / FPS), "bound": 0.62 / (0.22 * 16 / FPS), "turn": turn_rate(28)}
