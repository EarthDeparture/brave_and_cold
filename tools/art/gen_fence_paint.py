"""Original modest 256 px paint modulation for the procedural military fence.
Run from the repository root with tools/terrain/.venv/Scripts/python.exe.
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
SEED = 20261128
OUTPUT = Path(__file__).resolve().parents[2] / "brave-and-cold/assets/outpost/fence/welded_olive_paint.png"
def main():
    rng = np.random.default_rng(SEED)
    coarse = Image.fromarray(rng.integers(0, 256, (32, 32), dtype=np.uint8)).resize((256, 256), Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(1.5))
    noise = np.asarray(coarse, dtype=float) / 255
    rgb = np.zeros((256, 256, 3), dtype=float)
    rgb[:] = [.91, .93, .88]
    rgb += (noise[:, :, None] - .5) * .12
    chips = np.asarray(Image.fromarray(rng.integers(0, 256, (64, 64), dtype=np.uint8)).resize((256, 256), Image.Resampling.BICUBIC)) > 227
    rgb[chips] = [.68, .61, .47]
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.uint8(np.clip(rgb, 0, 1) * 255)).save(OUTPUT)
if __name__ == "__main__":
    main()
