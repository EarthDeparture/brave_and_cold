"""Validate exported ground GLBs and their catalogue/provenance without Blender."""
import hashlib
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "brave-and-cold"


def main():
    folder = GAME / "assets/items/ground"
    manifest = json.loads((folder / "manifest.json").read_text())
    runtime = json.loads((GAME / "data/ground_items.json").read_text())
    assert manifest["items"].keys() == runtime.keys()
    total_triangles = 0
    for item, record in manifest["items"].items():
        if record.get("presentation") == "firearm": continue
        path = GAME / record["scene"].removeprefix("res://")
        blob = path.read_bytes()
        assert hashlib.sha256(blob).hexdigest() == record["sha256"], item
        magic, version, length = struct.unpack_from("<III", blob)
        assert magic == 0x46546C67 and version == 2 and length == len(blob), item
        chunk_length, chunk_type = struct.unpack_from("<II", blob, 12)
        assert chunk_type == 0x4E4F534A, item
        gltf = json.loads(blob[20:20 + chunk_length])
        assert len(gltf["meshes"]) == 1 and len(gltf["meshes"][0]["primitives"]) == 1, item
        primitive = gltf["meshes"][0]["primitives"][0]
        assert "COLOR_0" in primitive["attributes"], item
        assert "COLOR_1" not in primitive["attributes"], item
        triangles = gltf["accessors"][primitive["indices"]]["count"] // 3
        assert triangles <= 2250, (item, triangles)
        assert not any(gltf.get(k) for k in ["animations", "skins", "cameras", "images"]), item
        assert record["height"] > 0 and record["radius"] > 0, item
        for source in record["sources"]:
            assert hashlib.sha256((ROOT / source["path"]).read_bytes()).hexdigest() == source["sha256"], item
        total_triangles += triangles
    for path, digest in manifest["scripts"].items():
        assert hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == digest, path
    print(f"PASS {len(runtime)} ground records; single-surface GLBs, vertex colours, triangle caps, source hashes; {total_triangles} triangles across the entire exported library")


if __name__ == "__main__": main()
