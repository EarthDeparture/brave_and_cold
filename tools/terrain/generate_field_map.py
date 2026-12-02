"""Bake the player's survey artwork from the same north-up rasters as Terrain3D.

Run with tools/terrain/.venv/Scripts/python.exe tools/terrain/generate_field_map.py.
Roads, places, trails and notes are runtime overlays, never baked coordinates.
"""
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "brave-and-cold"
SOURCE = GAME / "data/maps/valley_b"
OUT = GAME / "assets/ui/map"
SEED = 27112026


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    meta = json.loads((SOURCE / "meta.json").read_text())
    n = int(meta["size_m"] / meta["res_m"])
    raw = np.fromfile(SOURCE / "height.r16", dtype="<u2").reshape(n, n)
    height = raw.astype(np.float32) / 65535 * (meta["z_max_m"] - meta["z_min_m"]) + meta["z_min_m"]
    gy, gx = np.gradient(height, meta["res_m"])
    shade = np.clip(0.94 + (gy - gx) * 0.22, 0.78, 1.08)
    canopy = np.asarray(Image.open(SOURCE / "canopy.png").convert("L"), np.float32) / 255
    water = np.asarray(Image.open(SOURCE / "water_mask.png").convert("L")) > 127
    paper, forest = np.array([218, 211, 186]), np.array([159, 172, 145])
    amount = np.clip(canopy * 1.7, 0, 0.65)[..., None]
    rgb = (paper * (1 - amount) + forest * amount) * shade[..., None]
    # Twenty-metre contour intervals, using absolute elevations from meta.json.
    bands = np.floor(height / 20).astype(np.int32)
    contour = np.zeros((n, n), dtype=np.uint8)
    contour[1:, :] |= (bands[1:, :] != bands[:-1, :])
    contour[:, 1:] |= (bands[:, 1:] != bands[:, :-1])
    alpha = np.asarray(Image.fromarray(contour * 255).filter(ImageFilter.GaussianBlur(0.65)), np.float32) / 255 * 0.35
    rgb = rgb * (1 - alpha[..., None]) + np.array([109, 106, 83]) * alpha[..., None]
    rgb[water] = [146, 174, 180]
    rng = np.random.default_rng(SEED)
    rgb += rng.normal(0, 0.8, (n, n, 1))
    OUT.mkdir(parents=True, exist_ok=True)
    image = OUT / "valley_survey.png"
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(image, optimize=True)
    size = float(meta["size_m"])
    manifest = {
        "schema": 1, "seed": SEED, "bounds": [-size / 2, -size / 2, size, size],
        "orientation": "Raster column +X, row +Z; north is -Z. Same origin as build_terrain.gd.",
        "contour_interval_m": 20, "attribution": meta["attribution"],
        "sources": {name: sha(SOURCE / name) for name in ["meta.json", "height.r16", "canopy.png", "water_mask.png"]},
        "generator": {"path": "tools/terrain/generate_field_map.py", "sha256": sha(Path(__file__))},
        "image_sha256": sha(image),
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    # Runtime metadata resides in data/, covered by the existing export filter.
    (GAME / "data/field_map.json").write_text(json.dumps({k: manifest[k] for k in ["bounds", "attribution", "contour_interval_m"]}, indent=2) + "\n")
    print("FIELD_MAP_BAKED", image)


if __name__ == "__main__":
    main()
