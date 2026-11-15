"""W19r: fill the transparent texels of the impostor atlases with the nearest opaque colour (push-pull), so mips
and bilinear filtering never pull the clear colour into the tree edges. Alpha is kept as baked."""
import numpy as np
from PIL import Image
from pathlib import Path
D = Path(__file__).resolve().parents[2] / 'brave-and-cold/assets/environment_detail/impostors'

def fill(rgb, a):
    known = a > 0
    out = rgb.copy()
    cur_rgb, cur_w = rgb * known[..., None], known.astype(np.float32)
    levels = []
    while min(cur_w.shape) > 1:
        levels.append((cur_rgb, cur_w))
        h, w = cur_w.shape
        h2, w2 = h // 2, w // 2
        r = cur_rgb[:h2 * 2, :w2 * 2].reshape(h2, 2, w2, 2, 3).sum((1, 3))
        ww = cur_w[:h2 * 2, :w2 * 2].reshape(h2, 2, w2, 2).sum((1, 3))
        cur_rgb, cur_w = r, ww
    # pull back down: every level takes the coarser average where it has no data
    est = cur_rgb / np.maximum(cur_w, 1e-6)[..., None]
    for r, ww in reversed(levels):
        h, w = ww.shape
        up = np.repeat(np.repeat(est, 2, 0), 2, 1)
        up = np.pad(up, ((0, max(0, h - up.shape[0])), (0, max(0, w - up.shape[1])), (0, 0)), mode='edge')[:h, :w]
        mine = r / np.maximum(ww, 1e-6)[..., None]
        est = np.where((ww > 0)[..., None], mine, up)
    return np.where(known[..., None], rgb, est)

for name in ('albedo', 'normal'):
    im = np.asarray(Image.open(D / 'raw' / f'impostor_{name}_raw.png').convert('RGBA')).astype(np.float32)
    rgb, a = im[..., :3], im[..., 3]
    out = fill(rgb, a)
    res = np.dstack([np.clip(out, 0, 255), a]).astype(np.uint8)
    Image.fromarray(res, 'RGBA').save(D / f'impostor_{name}.png')
    print('wrote', name, res.shape)
