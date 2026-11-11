"""W18/O4b: the HQ wall/table map: a printed survey sheet of the real valley (hillshade from height.r16, lidar canopy,
water), the outpost, lookout, town, hamlet and radar marked in grease pencil. 1024^2. Run: python3 tools/outpost/gen_hq_map.py"""
from pathlib import Path
import numpy as np, json
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = Path(__file__).resolve().parents[2]; M = R / 'brave-and-cold/data/maps/valley_b'
H = np.fromfile(M / 'height.r16', dtype='<u2').reshape(2048, 2048).astype(np.float32) / 65535 * 328
C = np.asarray(Image.open(M / 'canopy.png').convert('L'), np.float32) / 255
Wm = np.asarray(Image.open(M / 'water_mask.png').convert('L')) > 127
h = np.asarray(Image.fromarray(H).resize((1024, 1024), Image.BILINEAR), np.float32)
gy, gx = np.gradient(h); shade = np.clip(0.75 + (-gx * 0.7 + gy * 0.7) * 0.06, 0.35, 1.15)
can = np.asarray(Image.fromarray((C * 255).astype(np.uint8)).resize((1024, 1024)), np.float32) / 255
wat = np.asarray(Image.fromarray(Wm.astype(np.uint8) * 255).resize((1024, 1024)), np.float32) / 255
paper = np.array([0.86, 0.84, 0.76]); green = np.array([0.62, 0.70, 0.58]); blue = np.array([0.52, 0.64, 0.72])
a = paper[None, None, :] * (1 - 0.5 * np.clip(can * 1.4, 0, 1))[..., None] + green[None, None, :] * 0.5 * np.clip(can * 1.4, 0, 1)[..., None]
a *= shade[..., None]; a = a * (1 - wat[..., None]) + blue[None, None, :] * wat[..., None]
img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(img)
for lv in range(10, 330, 20):   # contour-ish lines: printed
    m = (h > lv).astype(np.uint8) * 255; e = Image.fromarray(m).filter(ImageFilter.FIND_EDGES)
    img.paste((120, 100, 80), mask=e.point(lambda v: 90 if v > 0 else 0))
for gx_ in range(0, 1024, 128): d.line((gx_, 0, gx_, 1024), fill=(150, 140, 120), width=1); d.line((0, gx_, 1024, gx_), fill=(150, 140, 120), width=1)
S = json.loads((R / 'brave-and-cold/data/outpost_site.json').read_text())
def px(x, z): return ((x + 1024) / 2, (z + 1024) / 2)
f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf', 22)
fs = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf', 30)
A = np.array(S['A']); u = np.array(S['u']); e_ = np.array([u[1], -u[0]])
p0, p1 = px(*(A)), px(*(A + u * 420)); d.line((p0, p1), fill=(40, 40, 40), width=6)
for t in S['tracks']:
    d.line([px(*q) for q in t['points']], fill=(90, 60, 40), width=2)
red = (150, 30, 25)
for (x, z), lab in [((-760, -760), 'CAMP NORTHWIND'), ((528, -764), 'LOOKOUT 07'), ((573, -224), 'NORTH RIDGE'), ((-690, 190), 'HAMLET'), (tuple(S['radar']['pos']), 'RADAR')]:
    cx, cy = px(x, z); d.ellipse((cx - 16, cy - 16, cx + 16, cy + 16), outline=red, width=4); d.text((cx + 22, cy - 14), lab, font=f, fill=red)
lx, ly = px(528, -764); ox, oy = px(-700, -700); d.line((lx, ly, ox, oy), fill=red, width=2)
d.text((560, 940), 'EVAC ROUTE?  NO REPLY SINCE THU', font=f, fill=red)
d.text((30, 20), 'VALLEY B  1:25 000  SHEET 4', font=fs, fill=(40, 40, 36))
img = img.filter(ImageFilter.GaussianBlur(0.6))
img.save(R / 'brave-and-cold/assets/outpost/hq_map.png'); print('ok')
