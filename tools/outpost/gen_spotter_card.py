"""W18 O6: the spotter's card taped to the lookout window that faces the red light (256x176, own RNG)."""
import random, math
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
from PIL import Image, ImageDraw, ImageFilter
R = random.Random(7071)
W, H = 512, 352
im = Image.new("RGBA", (W, H), (214, 204, 180, 255))
d = ImageDraw.Draw(im)
# paper grain + a faint stain
for _ in range(9000):
    x, y = R.randrange(W), R.randrange(H); v = R.randint(-10, 6)
    c = im.getpixel((x, y)); im.putpixel((x, y), (c[0]+v, c[1]+v, c[2]+v, 255))
for y in range(64, H - 20, 26):   # faded blue rules
    d.line([(18, y), (W - 18, y)], fill=(150, 160, 178, 255), width=1)
d.line([(46, 10), (46, H - 10)], fill=(190, 120, 120, 255), width=1)   # margin
def scrawl(x0, y0, x1, rows, seed):
    r = random.Random(seed)
    for row in range(rows):
        y = y0 + row * 26
        x = x0 + r.randint(0, 6)
        end = x1 - r.randint(0, 120 if row == rows - 1 else 30)
        while x < end:
            wlen = r.randint(14, 52)
            pts = []
            for i in range(wlen // 3):
                pts.append((x + i * 3, y - 4 + 5 * math.sin(i * 1.7 + r.random()) * r.uniform(.5, 1)))
            d.line(pts, fill=(58, 58, 64, 255), width=2)
            x += wlen + r.randint(7, 12)
scrawl(56, 52, 300, 3, 1)
scrawl(56, 130, W - 30, 7, 2)
# little sketch top-right: the far ridge, a mast, the red light circled
rx, ry = 330, 22
ridge = [(rx, ry + 70), (rx + 40, ry + 44), (rx + 70, ry + 52), (rx + 110, ry + 30), (rx + 150, ry + 48), (rx + 162, ry + 70)]
d.line(ridge, fill=(60, 60, 66, 255), width=2)
d.line([(rx + 110, ry + 30), (rx + 110, ry + 4)], fill=(60, 60, 66, 255), width=2)
d.ellipse([rx + 104, ry - 3, rx + 116, ry + 9], fill=(168, 38, 30, 255))
d.ellipse([rx + 94, ry - 13, rx + 126, ry + 19], outline=(168, 38, 30, 255), width=2)
im = im.filter(ImageFilter.GaussianBlur(0.6))
d = ImageDraw.Draw(im)
for (x, y, a) in [(10, -6, -18), (W - 90, -6, 14)]:   # tape strips
    t = Image.new("RGBA", (90, 34), (226, 220, 196, 150))
    t = t.rotate(a, expand=True)
    im.alpha_composite(t, (max(0, x), 0))
im.convert("RGB").resize((256, 176), Image.LANCZOS).save(ROOT / "brave-and-cold/assets/outpost/spotter_card.png")
print("ok")
