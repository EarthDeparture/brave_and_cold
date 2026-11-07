"""W9 crown sprays: painterly spruce boughs (dense thin needles, dark core -> lighter tips, soft snow clumps).
The F3 atlas painted each branchlet as a 42 px bar with stubby rectangles: at walking distance the boughs read as
fern / fishbone fronds. Same layout as F3 (2048x1024: green | snow-loaded; stem along x .035-.945, centre y .5;
cards sample v .27-.73) so no mesh or UV changes."""
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
from scipy.ndimage import gaussian_filter
S = 2048                      # paint at 2x, downsample to 1024 per cell
rng = random.Random(90717)

def stem_pt(t):
    return (S * (.035 + .91 * t), S * (.50 + .025 * math.sin(t * math.pi)))

def bough(seed):
    r = random.Random(seed)
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    core = Image.new('RGBA', (S, S), (0, 0, 0, 0)); dc = ImageDraw.Draw(core)
    pts = [stem_pt(i / 40) for i in range(41)]
    tips = []
    n = 34
    for j in range(n):
        t = .06 + j * (.88 / n) + r.uniform(-.006, .006)
        base = stem_pt(t)
        for side in (-1, 1):
            if r.random() < .06: continue                    # a missing branchlet: gaps read as real
            sweep = r.uniform(.55, .95)                       # forward-swept toward the tip
            ang = side * (math.pi / 2 - sweep * .75) * -1 + 0.0
            ang = -side * (math.pi / 2) + side * sweep * .9   # from perpendicular toward the stem direction (+x)
            ang = math.atan2(math.sin(ang), math.cos(ang))
            L = S * .17 * (1 - t * .62) * r.uniform(.80, 1.15)
            bend = r.uniform(-.25, .25)
            seg = []
            for k in range(13):
                u = k / 12
                a = ang + bend * u * u
                seg.append((base[0] + math.cos(a) * L * u, base[1] + math.sin(a) * L * u))
            dc.line(seg, fill=(28, 38, 30, 255), width=max(14, int(30 * (1 - t * .5))), joint='curve')   # solid needle mass along the branchlet
            tips.append((seg[-1], ang))
            # needles: thin, dense, radiating forward from the branchlet, longer mid-branch
            for k in range(1, 27):
                u = k / 27
                px = seg[0][0] + (seg[-1][0] - seg[0][0]) * u; py = seg[0][1] + (seg[-1][1] - seg[0][1]) * u
                a0 = ang + bend * u * u
                for s2 in (-1, 1, 0):
                    if s2 == 0 and r.random() < .5: continue
                    na = a0 + s2 * r.uniform(.45, 1.05) + r.uniform(-.12, .12)
                    nl = S * r.uniform(.014, .026) * (1.0 - .45 * u) * (1.15 if s2 == 0 else 1.0)
                    e = (px + math.cos(na) * nl, py + math.sin(na) * nl)
                    lt = .25 + .75 * u * r.uniform(.6, 1.0)     # interior dark, tips lighter
                    c = (int(30 + 42 * lt + r.randint(-4, 4)), int(46 + 52 * lt + r.randint(-4, 5)), int(38 + 34 * lt + r.randint(-4, 4)), 255)
                    d.line([(px, py), e], fill=c, width=r.choice((8, 9, 10, 11)))   # W10: >=2 texels at 1024 - sub-pixel needles sparkled up close (TLD boughs are painterly, not hair-fine)
    d.line(pts, fill=(78, 62, 46, 255), width=14, joint='curve')
    out = Image.alpha_composite(core, im)
    return out, tips

def snow_layer(spray, seed):
    r = random.Random(seed)
    a = np.asarray(spray.getchannel('A')).astype(np.float32) / 255.0
    lay = Image.new('RGBA', (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(lay)
    sh = Image.new('RGBA', (S, S), (0, 0, 0, 0)); ds = ImageDraw.Draw(sh)
    for i in range(300):
        t = r.random() ** 1.3                             # more snow toward the stem / inner bough
        x = S * (.06 + .86 * r.random())
        tt = (x / S - .035) / .91
        half = S * .17 * (1 - tt * .62) * .75
        y = S * .5 + r.uniform(-1, 1) * half * (.25 + .75 * t)
        rx = S * r.uniform(.012, .030); ry = rx * r.uniform(.35, .6)
        ds.ellipse((x - rx, y - ry + ry * .55, x + rx, y + ry + ry * .55), fill=(150, 165, 190, 255))   # shaded underside
        d.ellipse((x - rx, y - ry, x + rx, y + ry), fill=(226, 232, 240, 255))
    sh = sh.filter(ImageFilter.GaussianBlur(6)); lay = lay.filter(ImageFilter.GaussianBlur(5))
    # break the clumps with noise so they are not bubbles
    # smooth patch noise (raw effect_noise is per-texel: the snow read as salt-and-pepper)
    nz = gaussian_filter(np.random.default_rng(seed).random((S // 16, S // 16)).astype(np.float32), 1.6)
    nz = np.asarray(Image.fromarray(nz).resize((S, S), Image.Resampling.BICUBIC))
    nz = (nz - nz.min()) / max(nz.max() - nz.min(), 1e-4)
    for L in (sh, lay):
        la = np.asarray(L).astype(np.float32)
        la[..., 3] *= np.clip((nz - .32) * 3.0, 0, 1) * np.clip(a * 1.6, 0, 1)
        L.paste(Image.fromarray(la.astype(np.uint8)))
    return Image.alpha_composite(sh, lay)

def finish(img):
    a = np.asarray(img).astype(np.float32) / 255.0
    pm = a.copy(); pm[..., :3] *= pm[..., 3:4]
    small = pm.reshape(1024, 2, 1024, 2, 4).mean((1, 3))
    al = np.clip(small[..., 3], 0, 1)
    rgb = small[..., :3] / np.maximum(al[..., None], 1e-4)
    # push-pull: transparent texels take the blurred colour of the nearby needles (no dark / odd fringes in mips)
    acc = np.zeros_like(rgb); w = np.zeros_like(al)
    for rad in (2, 6, 16, 48):
        bl = lambda x: gaussian_filter(x.astype(np.float32), rad)
        wa = bl(al); ca = np.stack([bl(small[..., c]) for c in range(3)], -1)
        fill = ca / np.maximum(wa[..., None], 1e-4)
        take = (w < .5) & (wa > 1e-3)
        acc[take] = fill[take]; w[take] = 1.0
    rgb = np.where(al[..., None] > .02, rgb, acc)
    out = np.dstack([np.clip(rgb, 0, 1), al]) * 255.0
    return Image.fromarray(out.astype(np.uint8), 'RGBA')

green, _ = bough(1)
loaded_base, _ = bough(1)
loaded = Image.alpha_composite(loaded_base, snow_layer(loaded_base, 7))
loaded.putalpha(loaded_base.getchannel('A'))
atlas = Image.new('RGBA', (2048, 1024)); atlas.paste(finish(green), (0, 0)); atlas.paste(finish(loaded), (1024, 0))
atlas.save(sys.argv[1])
