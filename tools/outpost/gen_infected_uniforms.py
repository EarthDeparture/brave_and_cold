"""W18/O5: soldier + medic wardrobes for the infected v3 bodies, as texture variants of the 4 existing UV layouts
(no new meshes: the outfit is a material swap at spawn). The two dominant cloth hue clusters of each base texture
are recoloured keeping their luminance (stripes, folds, grime, blood survive):
  soldier: faded four-tone woodland jacket and trousers
  medic:   grey-white smock, woodland trousers
Skin (low saturation) and blood (red, small) are left alone.  Run: python3 tools/outpost/gen_infected_uniforms.py"""
from pathlib import Path
import numpy as np
import json,struct
from PIL import Image, ImageFilter, ImageDraw
R = Path(__file__).resolve().parents[2]; D = R / 'brave-and-cold/assets/infected/v3'
def rgb2hsv(a):
    mx = a.max(-1); mn = a.min(-1); d = mx - mn + 1e-6
    h = np.where(mx == a[..., 0], (a[..., 1] - a[..., 2]) / d % 6, np.where(mx == a[..., 1], (a[..., 2] - a[..., 0]) / d + 2, (a[..., 0] - a[..., 1]) / d + 4)) * 60
    return h % 360, (mx - mn) / (mx + 1e-6), mx
rng = np.random.default_rng(5)
def blobs(n, scale, seed):
    r = np.random.default_rng(seed); g = r.normal(0, 1, (n // scale + 2, n // scale + 2)).astype(np.float32)
    im = Image.fromarray(((g - g.min()) / np.ptp(g) * 255).astype(np.uint8)).resize((n + 2 * scale, n + 2 * scale), Image.BICUBIC)
    return np.asarray(im, np.float32)[scale:scale + n, scale:scale + n] / 255
def trouser_mask(variant,n):
    # UV islands from the actual skinned mesh include low-saturation trousers
    # that a hue-only recolour misses. Anatomical bounds exclude hands/boots.
    blob=(D/f'infected_v3_{variant}.glb').read_bytes()
    size=struct.unpack_from('<I',blob,12)[0];doc=json.loads(blob[20:20+size]);binary=20+size+8
    def accessor(index):
        a=doc['accessors'][index];v=doc['bufferViews'][a['bufferView']]
        width={'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']];dtype={5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]
        return np.frombuffer(blob,dtype=dtype,count=a['count']*width,offset=binary+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,width)
    image=Image.new('L',(n,n));draw=ImageDraw.Draw(image)
    for mesh in doc['meshes']:
        for prim in mesh['primitives']:
            pos=accessor(prim['attributes']['POSITION']);uv=accessor(prim['attributes']['TEXCOORD_0'])
            for triangle in accessor(prim['indices']).reshape(-1,3):
                center=pos[triangle].mean(axis=0)
                if .28<center[1]<.90 and abs(center[0])<.34:
                    draw.polygon([tuple(p) for p in uv[triangle]*n],fill=255)
    return np.asarray(image,np.float32)/255

for i in range(4):
    src = np.asarray(Image.open(D / f'infected_v3_{i}_wolf_diffuse.png').convert('RGBA'), np.float32) / 255
    a = src[..., :3]; alpha = src[..., 3]
    h, s, v = rgb2hsv(a)
    cloth = (s > 0.18) & (v > 0.12) & (alpha > 0.5)
    blood = (((h < 15) | (h > 345)) & (s > 0.55))
    cloth &= ~blood
    hist, edges = np.histogram(h[cloth], bins=36, range=(0, 360))
    order = np.argsort(hist)[::-1]
    c1 = edges[order[0]] + 5
    c2 = next((edges[k] + 5 for k in order[1:] if min(abs(edges[k] + 5 - c1), 360 - abs(edges[k] + 5 - c1)) > 40 and hist[k] > hist[order[0]] * 0.15), None)
    def near(c): return cloth & (np.minimum(np.abs(h - c), 360 - np.abs(h - c)) < 28) if c is not None else np.zeros_like(cloth)
    m1 = near(c1).astype(np.float32); m2 = np.maximum(near(c2).astype(np.float32),trouser_mask(i,a.shape[0]) * (~blood))
    # soften the masks at cluster edges
    m1 = np.asarray(Image.fromarray((m1 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    m2 = np.asarray(Image.fromarray((m2 * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    lum = (0.3 * a[..., 0] + 0.59 * a[..., 1] + 0.11 * a[..., 2])[..., None]
    rel = lum / (np.median(lum[m1 > 0.5]) + 1e-4) if (m1 > 0.5).any() else lum * 2
    n = a.shape[0]
    camo = blobs(n, 40, 11 + i); camo2 = blobs(n, 18, 21 + i)
    pal = np.array([[0.28, 0.34, 0.20], [0.14, 0.19, 0.12], [0.45, 0.40, 0.25], [0.07, 0.09, 0.065]])   # faded olive / brown / khaki
    field = camo * .7 + camo2 * .3
    idx = np.digitize(field, np.quantile(field,[.22,.5,.78]))
    jacket = pal[idx] * np.clip(rel, 0.45, 1.15)
    trousers2 = pal[np.roll(idx,67,axis=1)] * .8 * np.clip(lum / (np.median(lum[m2 > 0.5]) + 1e-4) if (m2 > 0.5).any() else rel, 0.45, 1.3)
    for name, top in (('soldier', jacket), ('medic', np.array([0.52, 0.52, 0.49])[None, None, :] * np.clip(rel, 0.5, 1.12) * (0.85 + 0.3 * blobs(a.shape[0], 30, 77))[..., None])):
        out = a * (1 - m1[..., None]) + top * m1[..., None]
        out = out * (1 - m2[..., None]) + trousers2 * m2[..., None]
        img = np.dstack([np.clip(out, 0, 1), alpha])
        Image.fromarray((img * 255).astype(np.uint8), 'RGBA').save(D / f'infected_v3_{i}_{name}.png')
    print(i, 'clusters', round(c1), c2 and round(c2), 'cloth px', int(m1.sum()), int(m2.sum()))

# Original seamless-ish shared field textile for lootable garments and rendered icons.
field = blobs(512,36,581) * .72 + blobs(512,17,582) * .28
palette=np.array([[.28,.34,.20],[.14,.19,.12],[.45,.40,.25],[.07,.09,.065]])
index=np.digitize(field,np.quantile(field,[.22,.5,.78]))
Image.fromarray(np.uint8(palette[index]*255),'RGB').save(D/'field_camouflage.png')
