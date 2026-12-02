"""Audit the entire icon catalogue and write review sheets at UI thumbnail sizes."""
import hashlib
import json
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "brave-and-cold"
ASSETS = GAME / "assets/ui/gear"
OUT = GAME / "shots/icon-review"


def main():
    source = (GAME / "systems/inventory.gd").read_text(encoding="utf-8")
    block = source.split("const ITEMS := ", 1)[1].split("\n}", 1)[0] + "\n}"
    items = json.loads(re.sub(r",(\s*[}\]])", r"\1", block))
    manifest = json.loads((ASSETS / "manifest.json").read_text())
    assert set(items) == set(manifest["items"]), "Catalogue and manifest differ"
    images = {}
    for item, record in manifest["items"].items():
        path = ASSETS / record["file"]
        assert hashlib.sha256(path.read_bytes()).hexdigest() == record["sha256"], item
        im = Image.open(path)
        assert im.mode == "RGBA" and list(im.size) == record["size"], item
        bounds = im.getchannel("A").getbbox()
        assert bounds and bounds[0] > 0 and bounds[1] > 0 and bounds[2] < im.width and bounds[3] < im.height, (item, bounds)
        assert max(bounds[2] - bounds[0], bounds[3] - bounds[1]) >= min(im.size) * 0.38, (item, "too small")
        images[item] = im
    for a, b in [("gas_can", "gas_can_empty"), ("clean_water", "empty_bottle"),
                 ("venison_raw", "venison_cooked"), ("venison_cooked", "venison_dried")]:
        assert manifest["items"][a]["sha256"] != manifest["items"][b]["sha256"], (a, b)
    font = ImageFont.truetype(str(GAME / "assets/fonts/Barlow_Semi_Condensed/BarlowSemiCondensed-Regular.ttf"), 16)
    OUT.mkdir(parents=True, exist_ok=True)
    ids = list(items)
    for page, start in enumerate(range(0, len(ids), 36), 1):
        sheet = Image.new("RGB", (1320, 1080), (22, 29, 32))
        draw = ImageDraw.Draw(sheet)
        for i, item in enumerate(ids[start:start + 36]):
            x, y = i % 6 * 220, i // 6 * 180
            for size, dx, dy in [(98, 7, 5), (35, 155, 57)]:
                thumb = images[item].copy()
                thumb.thumbnail((size, size), Image.Resampling.LANCZOS)
                sheet.paste(thumb, (x + dx + (size - thumb.width) // 2, y + dy + (size - thumb.height) // 2), thumb)
            draw.text((x + 7, y + 115), items[item]["name"], font=font, fill=(231, 228, 215))
            draw.text((x + 7, y + 139), item, font=font, fill=(143, 159, 162))
        sheet.save(OUT / f"catalogue-{page}.png")
    print(f"PASS: {len(items)} icons, hashes, sizes, transparency, framing and state variants")


if __name__ == "__main__":
    main()
