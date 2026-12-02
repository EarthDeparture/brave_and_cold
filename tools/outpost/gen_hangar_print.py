"""Build the Northwind hangar's original stencil and drill-diagram atlas using Pillow."""
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

GAME = Path(__file__).resolve().parents[2] / "brave-and-cold"
FONT = GAME / "assets/fonts/Barlow_Semi_Condensed/BarlowSemiCondensed-SemiBold.ttf"
SIZE = 256


def panel(background, frame):
    im = Image.new("RGB", (SIZE, SIZE), background)
    draw = ImageDraw.Draw(im)
    draw.rounded_rectangle((7, 7, 248, 248), radius=8, outline=frame, width=3)
    for x in (17, 239):
        for y in (17, 239):
            draw.ellipse((x - 3, y - 3, x + 3, y + 3), fill=frame)
    return im, draw


def line(draw, y, string, size, color):
    draw.text((128, y), string, font=ImageFont.truetype(str(FONT), size), fill=color, anchor="mm")


def label(header, main, footer, base=(40, 45, 39), ink=(228, 216, 183)):
    im, draw = panel(base, ink)
    line(draw, 42, header, 23, ink)
    draw.line((29, 64, 227, 64), fill=ink, width=2)
    line(draw, 118, main, 45 if len(main) <= 8 else 32, ink)
    if footer:
        line(draw, 197, footer, 24, ink)
    return im


def briefing():
    im, draw = panel((56, 64, 53), (176, 182, 155))
    chalk = (210, 213, 183)
    ochre = (229, 179, 84)
    line(draw, 32, "CAMP NORTHWIND", 26, chalk)
    line(draw, 57, "BOARDING DRILL  •  BAY 1", 20, chalk)
    draw.rectangle((89, 81, 170, 220), outline=chalk, width=2)
    for y, a, b in ((106, 148, 170), (139, 89, 112), (171, 146, 170), (201, 89, 110)):
        draw.line((a, y, b, y), fill=chalk, width=2)
    route = [(124, 82), (124, 98), (153, 118), (153, 131), (113, 150), (113, 162),
             (151, 181), (151, 199), (94, 206), (55, 206)]
    draw.line(route, fill=ochre, width=4, joint="curve")
    draw.polygon(((53, 206), (65, 199), (65, 213)), fill=ochre)
    for i, (x, y) in enumerate(((123, 101), (156, 119), (140, 135),
                                 (113, 159), (153, 183), (122, 210)), 1):
        draw.ellipse((x - 8, y - 8, x + 8, y + 8), fill=ochre)
        draw.text((x, y), str(i), font=ImageFont.truetype(str(FONT), 12), fill=(50, 52, 45), anchor="mm")
    line(draw, 236, "RETURN VIA WEST AISLE", 17, chalk)
    return im


def instrument():
    im, draw = panel((31, 42, 34), (103, 125, 89))
    for k in range(24, 234, 21):
        draw.line((24, k, 232, k), fill=(61, 77, 56))
        draw.line((k, 24, k, 232), fill=(61, 77, 56))
    for radius in (32, 63, 92):
        draw.ellipse((128 - radius, 128 - radius, 128 + radius, 128 + radius),
                     outline=(125, 156, 101), width=2)
    return im


def deck_textures():
    """One seamless tile of worn steel tread plate, sampled in metre-scaled UVs."""
    rng = Random(370)
    height = Image.new("L", (SIZE, SIZE), 8)
    draw = ImageDraw.Draw(height)
    albedo = Image.new("RGB", (SIZE, SIZE))
    for row in range(-1, 9):
        for col in range(-1, 9):
            x, y = col * 32 + 16, row * 32 + 16
            flip = (-1) ** (row + col)
            draw.polygon([(x - 11, y - 11 * flip), (x - 5, y - 12 * flip),
                          (x + 11, y + 8 * flip), (x + 11, y + 11 * flip),
                          (x + 5, y + 12 * flip), (x - 11, y - 8 * flip)], fill=78)
    height = height.filter(ImageFilter.GaussianBlur(1.6))
    normal = Image.new("RGB", height.size)
    for y in range(SIZE):
        for x in range(SIZE):
            raised = height.getpixel((x, y))
            value = rng.randrange(-5, 6) + int(raised * 0.21)
            albedo.putpixel((x, y), (65 + value, 71 + value, 69 + value))
            dx = height.getpixel(((x - 1) % SIZE, y)) - height.getpixel(((x + 1) % SIZE, y))
            dy = height.getpixel((x, (y + 1) % SIZE)) - height.getpixel((x, (y - 1) % SIZE))
            normal.putpixel((x, y), (128 + dx, 128 + dy, 246))
    albedo.save(GAME / "assets/outpost/hangar_deck_alb.png", optimize=True)
    normal.save(GAME / "assets/outpost/hangar_deck_nrm.png", optimize=True)


def main():
    yellow = (217, 168, 65)
    black = (47, 42, 32)
    stations = ("ENTRY", "HATCH", "MESS", "BERTH", "PLANT", "BRIDGE")
    panels = [briefing(), label("BAY 1", "BOARDING", "TRAINING MOCK-UP")]
    panels += [label("STATION", f"{i:02d}", name, yellow, black)
               for i, name in enumerate(stations, 1)]
    panels += [label("DRILL TIMER", "START", "BOARDING"),
               label("ACCESS", "UPPER DECK", "ENTRY", yellow, black),
               label("WEST AISLE", "EXIT  <", "RETURN TO BRIEF"),
               instrument(),
               label("BAY 1", "FINISH", "WEST AISLE"),
               label("DRILL TIMER", "STOP", "BOARDING"),
               label("FUEL TRANSFER", "P-07", "MOCK ISOLATION"),
               label("DUTY OFFICER", "DRILL BAY", "ASSEMBLY POINT")]
    atlas = Image.new("RGB", (4 * SIZE, 4 * SIZE), (48, 49, 41))
    for i, im in enumerate(panels):
        atlas.paste(im, (i % 4 * SIZE, i // 4 * SIZE))
    rng = Random(721)
    pixels = atlas.load()
    for y in range(atlas.height):
        for x in range(atlas.width):
            shift = rng.randrange(-6, 7)
            pixels[x, y] = tuple(max(0, min(255, value + shift)) for value in pixels[x, y])
    atlas.save(GAME / "assets/outpost/hangar_print.png", optimize=True)
    deck_textures()


if __name__ == "__main__":
    main()
