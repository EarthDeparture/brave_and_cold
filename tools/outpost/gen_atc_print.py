"""Draw the Northwind tower's original 512 px instrument and paperwork atlas."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def build_atlas():
    atlas = Image.new("RGB", (512, 512), "#777a70")
    draw = ImageDraw.Draw(atlas)
    caption = ImageFont.load_default(16)
    small = ImageFont.load_default(11)
    paper = "#c0b8a0"
    ink = "#30362e"

    for x, title in ((0, "LOCAL / AIR"), (256, "GROUND / APRON")):
        draw.rectangle((x, 0, x + 255, 255), fill="#9b9d90")
        draw.rectangle((x + 7, 7, x + 248, 248), outline="#555d51", width=2)
        draw.text((x + 18, 14), title, font=caption, fill=ink)
        draw.rectangle((x + 18, 42, x + 161, 85), fill="#252c25", outline=ink)
        draw.text((x + 26, 55), "COM 1      COM 2", font=small, fill="#949887")
        draw.text((x + 179, 52), "RX  TX", font=small, fill=ink)
        keys = ("TWR", "GND", "RESCUE", "OPS", "VHF", "UHF", "GUARD", "AUX",
                "MON", "TEST", "RING", "CLR")
        for i, key in enumerate(keys):
            left = x + 18 + (i % 4) * 55
            top = 103 + (i // 4) * 30
            draw.rounded_rectangle((left, top, left + 47, top + 22), 3, fill="#4c5349")
            draw.line((left + 3, top + 2, left + 43, top + 2), fill="#767c6c", width=2)
            draw.text((left + 4, top + 4), key, font=small, fill="#dedbcb")
        draw.text((x + 19, 208), "SELECT CHANNEL", font=small, fill=ink)

    draw.rectangle((0, 256, 255, 511), fill=paper)
    draw.text((15, 273), "NORTHWIND  /  TRAFFIC LOG", font=caption, fill=ink)
    for y in range(310, 492, 24):
        draw.line((14, y, 243, y), fill="#8e8a77", width=1)
    draw.line((67, 309, 67, 491), fill="#9d675d")
    for row, note in enumerate(("1520    MEDEVAC 1 INBOUND", "1541    ON GROUND",
                                "1735    MEDEVAC 1 INBOUND", "1802    LAST LIGHT")):
        draw.text((18, 314 + row * 24), note, font=small, fill=ink)

    draw.rectangle((256, 256, 511, 511), fill="#a5a384")
    for i, text in enumerate(("C-GNWD     35    DEP", "MEDEVAC 1  17    ARR", "OPS        CHECK")):
        y = 271 + i * 70
        draw.rectangle((267, y, 500, y + 55), fill=("#cbc39d", "#b7bdac", "#c9aa8b")[i], outline=ink)
        draw.text((279, y + 13), text, font=caption, fill=ink)
        draw.line((279, y + 41, 490, y + 41), fill="#8b8571")
    return atlas


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[2]
    build_atlas().save(root / "brave-and-cold/assets/outpost/atc_print.png")
