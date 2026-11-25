"""Wardrobe: every garment / hair item an NPC definition can name. Each item is a function (spec, **params) that adds
volumes and the fabrics it paints with. To add a garment: write one function here, register it in ITEMS, use it from
a definition. Coordinates are the base body's (see npc_core): keep new volumes on the same anatomy landmarks:
  shoulder joint (+-0.26, 0, 1.42), elbow (+-0.30, -0.012, 1.12), wrist (+-0.285, 0.006, 0.84), hip (+-0.10, 0, 0.92),
  knee z 0.48, ankle z 0.09, neck z 1.49-1.56, eyes z 1.694, brow 1.712, mouth 1.618, chin 1.585, crown 1.806.
Part rules (enforced by npc_core): sleeve / cuff / mitt volumes go in part='arm'; hair / hats / brows / beard tags are
head-rigid (RIGID) and automatically a separate mesh; 'pants' / 'felt' tags automatically the pants mesh.
"""
import numpy as np
import npc_core as C


def _col(v, d):
    return tuple(v) if v is not None else d


# ------------------------------------------------------------------ torso garments
def _torso(s, chest, belly, hip, hem_z, hem, tag, shoulder=0.085, back=0.13):
    s.E((0, 0.004, 1.27), (chest[0], chest[1], 0.17), tag)
    s.E((0, 0.008, 1.10), (belly[0], belly[1], 0.16), tag)
    s.E((0, 0.0, 0.96), (hip[0], hip[1], 0.12), tag)
    s.E((0, -0.022, 1.36), (chest[0] * 0.98, back, 0.09), tag)
    s.E((0.19, -0.004, 1.372), (shoulder, 0.095, 0.06), tag, mirror=True)
    if hem_z < 0.9:
        mid = (0.96 + hem_z) / 2
        s.E((0, 0.0, mid), (hem[0], hem[1], (0.96 - hem_z) / 2 + 0.02), tag)
        s.E((0, 0.0, hem_z + 0.025), (hem[0] + 0.006, hem[1] + 0.006, 0.04), tag)
    s.hem = hem_z


def _sleeves(s, r_up, r_lo, cuff_r, tag='sleeve', cuff_tag='cuff', cuff_z=0.865):
    s.chain([(0.235, 0.0, 1.395), (0.30, -0.012, 1.12)], (r_up, r_up * 0.95), tag, n=7, mirror=True, part='arm')
    s.chain([(0.30, -0.012, 1.12), (0.287, 0.006, cuff_z + 0.02)], (r_up * 0.95, r_lo), tag, n=7, mirror=True,
            part='arm')
    s.E((0.287, 0.006, cuff_z), (cuff_r, cuff_r, 0.024), cuff_tag, mirror=True, part='arm')


def parka(s, colour=(0.34, 0.13, 0.12), length=0.70, quilt=0.082, cuff=(0.12, 0.11, 0.11), placket=(0.10, 0.08, 0.08),
          pockets='welt', collar='stand', hood='fur', fur=(0.52, 0.45, 0.36)):
    """Long quilted down parka (TLD expedition parka silhouette)."""
    for t in ('coat', 'sleeve'):
        s.add_fabric(t, colour, 'quilt', period=quilt)
    s.add_fabric('hood', [c * 0.95 for c in colour], 'quilt', period=quilt)
    s.add_fabric('cuff', cuff, 'knit', rib=80)
    s.add_fabric('placket', placket)
    s.add_fabric('pocket', [c * 0.8 for c in colour])
    _torso(s, (0.195, 0.15), (0.19, 0.148), (0.20, 0.155), length, (0.205, 0.158), 'coat')
    _sleeves(s, 0.07, 0.062, 0.05)
    s.E((0, 0.152, 1.08), (0.016, 0.012, 0.32), 'placket')   # stops under the scarf (it poked through as dots)
    if pockets == 'welt':
        s.E((0.115, 0.15, 0.975), (0.065, 0.01, 0.012), 'pocket', mirror=True, rot=(0, 0, 8))
    if collar == 'stand':
        s.E((0, 0.0, 1.505), (0.098, 0.094, 0.055), 'coat')
    if hood:
        s.E((0, -0.095, 1.50), (0.15, 0.07, 0.075), 'hood', rot=(-12, 0, 0))
        if hood == 'fur':
            s.add_fabric('fur', fur, 'fur')
            s.chain([(-0.135, -0.02, 1.53), (-0.11, -0.11, 1.585), (0, -0.155, 1.60), (0.11, -0.11, 1.585),
                     (0.135, -0.02, 1.53)], (0.03, 0.03), 'fur', n=12)


def mackinaw(s, colour=(0.40, 0.095, 0.075), dark=(0.065, 0.055, 0.055), check=0.072, length=0.80,
             collar=(0.23, 0.16, 0.10), cuff=(0.20, 0.15, 0.10)):
    """Hip-length buffalo-check wool jacket with a corduroy collar and pocket flaps."""
    for t in ('coat', 'sleeve', 'pocket'):
        s.add_fabric(t, colour, 'plaid', dark=dark, period=check)
    s.add_fabric('collar', collar, 'corduroy')
    s.add_fabric('cuff', cuff, 'corduroy')
    _torso(s, (0.188, 0.142), (0.18, 0.138), (0.19, 0.145), length, (0.195, 0.15), 'coat')
    _sleeves(s, 0.063, 0.056, 0.05)
    s.E((0.09, 0.143, 1.30), (0.05, 0.01, 0.016), 'collar', mirror=True)
    s.E((0.12, 0.145, 0.97), (0.065, 0.011, 0.018), 'collar', mirror=True)
    s.E((0, -0.012, 1.50), (0.10, 0.094, 0.042), 'collar')
    s.E((0.07, 0.07, 1.475), (0.04, 0.05, 0.02), 'collar', rot=(0, 0, 35), mirror=True)


def sweater(s, colour=(0.20, 0.25, 0.20), neck='roll'):
    """Heavy wool sweater, ribbed waistband and cuffs, roll neck."""
    for t in ('sweater', 'sleeve', 'collar_knit', 'cuff'):
        s.add_fabric(t, [c * (0.95 if t != 'sweater' else 1.0) for c in colour], 'knit', rib=120 if t == 'sweater' else 90)
    _torso(s, (0.182, 0.138), (0.178, 0.14), (0.18, 0.14), 0.92, None, 'sweater', shoulder=0.075, back=0.12)
    s.E((0, 0.0, 0.905), (0.185, 0.143, 0.03), 'cuff')
    _sleeves(s, 0.056, 0.05, 0.045)
    if neck == 'roll':
        s.E((0, -0.004, 1.515), (0.075, 0.074, 0.05), 'collar_knit')


def apron(s, colour=(0.42, 0.35, 0.25), strap=(0.25, 0.19, 0.12)):
    """Canvas shop apron: bib, skirt panel to the knee (a grid of flat cells: straight edges, not an oval hide),
    front pocket, neck strap, waist tie."""
    s.add_fabric('apron', colour, 'canvas')
    s.add_fabric('apron_pocket', [c * 0.86 for c in colour], 'canvas')
    s.add_fabric('strap', strap, 'canvas')
    for zz in np.arange(1.19, 1.36, 0.035):
        for xx in np.arange(-0.09, 0.091, 0.045):
            s.E((xx, 0.147, zz), (0.034, 0.012, 0.028), 'apron')
    for zz in np.arange(0.56, 1.06, 0.04):
        w = 0.14 + 0.02 * (1.06 - zz)
        for xx in np.linspace(-w, w, 8):
            yy = 0.152 - 0.012 * (abs(xx) / w) ** 2 + 0.02 * max(0, 0.95 - zz)
            s.E((xx, yy, zz), (0.032, 0.012, 0.032), 'apron')
    s.E((0, 0.168, 0.93), (0.10, 0.006, 0.06), 'apron_pocket')
    s.chain([(0.10, 0.14, 1.355), (0.085, 0.07, 1.47), (0.04, -0.035, 1.52)], (0.011, 0.011), 'strap', n=6, mirror=True)
    s.ring((0, 0.0, 1.02), 0.188, 0.148, 0.011, 'strap', n=18)


# ------------------------------------------------------------------ neck / head wear
def scarf(s, colour=(0.47, 0.38, 0.22), stripe=None, wraps=2, tail=True, z=1.548):
    s.add_fabric('scarf', colour, 'knit', rib=70, **({'stripe': stripe} if stripe else {}))
    s.ring((0, 0.008, z), 0.088, 0.092, 0.032 if wraps > 1 else 0.026, 'scarf', n=14, z_back=0.012)
    if wraps > 1:
        s.ring((0, 0.012, z - 0.036), 0.104, 0.106, 0.03, 'scarf', n=14, z_back=-0.008)
    if tail:
        s.chain([(0.055, 0.112, 1.50), (0.07, 0.165, 1.36), (0.075, 0.172, 1.25)], (0.03, 0.026), 'scarf', n=7,
                flat=0.45)


def toque(s, colour=(0.22, 0.27, 0.33), stripe=(0.58, 0.55, 0.50), pompom=(0.58, 0.55, 0.50), ear_cover=True):
    band = {'stripe': stripe, 'band': (1.735, 1.752)} if stripe else {}
    s.add_fabric('toque', colour, 'knit', rib=70, **band)    # (band on both: it crosses the tag boundary)
    s.add_fabric('toque_cuff', [c * 0.96 for c in colour], 'knit', rib=70, **band)
    s.E((0, -0.012, 1.762), (0.097, 0.11, 0.078), 'toque', rot=(8, 0, 0))
    s.E((0, -0.006, 1.723), (0.104, 0.116, 0.03), 'toque_cuff', rot=(10, 0, 0))
    if pompom:
        s.add_fabric('pom', pompom, 'fur')
        s.E((0, -0.03, 1.848), (0.032, 0.032, 0.03), 'pom')
    if ear_cover:
        s.E((0.093, -0.012, 1.672), (0.024, 0.045, 0.04), 'toque_cuff', mirror=True)


def trapper_hat(s, colour=(0.14, 0.12, 0.10), fur=(0.30, 0.25, 0.20)):
    s.add_fabric('hat', colour)
    for t in ('brim', 'flap'):
        s.add_fabric(t, fur, 'fur')
    s.E((0, -0.01, 1.768), (0.099, 0.112, 0.07), 'hat', rot=(5, 0, 0))
    s.E((0, 0.074, 1.748), (0.088, 0.03, 0.034), 'brim', rot=(-25, 0, 0))
    s.E((0.096, -0.008, 1.645), (0.02, 0.048, 0.08), 'flap', mirror=True, rot=(8, 0, 0))
    s.E((0, -0.105, 1.69), (0.085, 0.022, 0.05), 'flap')


# ------------------------------------------------------------------ hair
HAIRLINES = {   # front, temple, side, back (z of the hairline round the head)
    'full': (1.752, 1.728, 1.665, 1.585),
    'receding': (1.765, 1.73, 1.66, 1.585),
    'tucked': (1.735, 1.705, 1.66, 1.585),       # under a toque: nape + temples only
    'short_under_hat': (1.75, 1.72, 1.665, 1.60),
}


def hair(s, style='full', colour=(0.10, 0.07, 0.05), thick=0.0095, grey=None, grey_k=0.4, knot=False):
    s.add_fabric('hair', colour, 'hair', **({'grey': grey, 'grey_k': grey_k} if grey else {}))
    f, t, sd, b = HAIRLINES[style]
    if style == 'tucked':
        tk = lambda p: 0.007 + (0.006 if abs(C.th(p)) > 2.0 else 0.0)
    else:
        tk = lambda p: thick
    C.head_shell(s, C.hair_region(front=f, temple=t, side=sd, back=b), tk, 'hair')
    if knot:
        s.E((0, -0.105, 1.625), (0.04, 0.03, 0.045), 'hair')


def beard(s, style='full', colour=(0.30, 0.265, 0.23), thick=0.0105, grey=None, grey_k=0.32):
    s.add_fabric('beard', colour, 'hair', **({'grey': grey, 'grey_k': grey_k} if grey else {}))
    if style == 'full':
        C.beard_balls(s, top_cheek=1.655, thick=thick)
    elif style == 'moustache':
        C.beard_balls(s, thick=thick, moustache_only=True, step=0.0045)


def brows(s, colour=(0.12, 0.085, 0.06), bushy=1.2, lift=0.0):
    s.add_fabric('brow', colour, 'hair')
    C.brows(s, lift=lift, bushy=bushy)


# ------------------------------------------------------------------ legs / feet / hands
def pants(s, colour=(0.15, 0.16, 0.18), push=0.008, fabric='denim', knee_bulk=False):
    s.add_fabric('pants', colour, fabric, knees=True)
    s.shell(C.TRS, push, 'pants')
    if knee_bulk:
        s.E((0.10, -0.005, 0.505), (0.083, 0.085, 0.06), 'pants', mirror=True)


def felt_cuffs(s, colour=(0.43, 0.40, 0.36), big=True):
    s.add_fabric('felt', colour, 'fur' if big else 'plain')
    if big:
        s.E((0.10, 0.004, 0.215), (0.084, 0.092, 0.042), 'felt', mirror=True)
    else:
        s.E((0.10, 0.004, 0.20), (0.074, 0.08, 0.028), 'felt', mirror=True)


def mitts(s, colour=(0.21, 0.20, 0.20)):
    s.add_fabric('mitt', colour, 'knit', rib=60)
    s.E((0.29, 0.012, 0.77), (0.04, 0.03, 0.075), 'mitt', mirror=True, part='arm')
    s.chain([(0.254, 0.012, 0.81), (0.238, 0.032, 0.755)], (0.016, 0.014), 'mitt', n=3, mirror=True, part='arm')
    s.E((0.288, 0.006, 0.842), (0.045, 0.04, 0.028), 'mitt', mirror=True, part='arm')
    s.mitts = True


def gloves(s, colour=(0.36, 0.27, 0.18)):
    s.gloves = tuple(colour)


ITEMS = {f.__name__: f for f in [parka, mackinaw, sweater, apron, scarf, toque, trapper_hat, hair, beard, brows,
                                 pants, felt_cuffs, mitts, gloves]}


def make(defn):
    """A definition dict (defs/<id>.json) -> a Spec ready for npc_core.build."""
    s = C.Spec(defn['id'])
    s.girth = float(defn.get('body', {}).get('girth', 1.0))
    s.tris = int(defn.get('tris', 10500))
    s.frost = float(defn.get('frost', 0.10))
    s.skin = dict(s.skin, **defn.get('skin', {}))
    s.eyes = defn.get('eyes', {})
    s.face = defn.get('face', {})
    if defn.get('export_dir'):
        s.export_dir = str(C.R / defn['export_dir'])
    for item in defn['outfit']:
        kw = {k: (tuple(v) if isinstance(v, list) else v) for k, v in item.items() if k != 'item'}
        ITEMS[item['item']](s, **kw)
    if not any(p.part == 'pants' for p in s.prims):
        raise ValueError(defn['id'] + ': every NPC needs pants (the fitted body under them is not exported)')
    if not any(p.part == 'body' for p in s.prims):
        raise ValueError(defn['id'] + ': every NPC needs a torso garment')
    return s
