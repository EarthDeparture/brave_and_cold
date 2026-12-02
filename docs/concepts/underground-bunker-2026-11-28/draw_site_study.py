"""Render a planning map from repository terrain data; does not modify runtime assets."""
import json
from pathlib import Path
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LightSource, LinearSegmentedColormap
from matplotlib.patches import Polygon, Circle
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = Path(__file__).parent
SOURCE = ROOT / "brave-and-cold/data/maps/valley_b"
meta = json.loads((SOURCE / "meta.json").read_text())
h = np.fromfile(SOURCE / "height.r16", dtype="<u2").reshape(2048, 2048).astype(float)
h = h / 65535 * (meta["z_max_m"] - meta["z_min_m"]) + meta["z_min_m"]
water = np.asarray(Image.open(SOURCE / "water_mask.png").convert("L")) > 127
cmap = LinearSegmentedColormap.from_list("winter", ["#dbe4e5", "#c4d1cf", "#98aaa8", "#7d9094"])
rgb = LightSource(azdeg=315, altdeg=48).shade(h, cmap=cmap, vert_exag=.55, blend_mode="soft")
rgb[water] = [.43, .60, .67, 1]
fig, ax = plt.subplots(figsize=(12, 11), layout="constrained")
fig.patch.set_facecolor("#f0f2ed")
ax.imshow(rgb, extent=(-1024, 1024, 1024, -1024), interpolation="bilinear")
coords = np.arange(-1024, 1024, 4)
ax.contour(coords, coords, h[::4, ::4], levels=np.arange(180, 500, 20), colors="#536a6e", linewidths=.4, alpha=.38)
road = np.asarray(json.loads((SOURCE / "road_route.json").read_text())["points"])
ax.plot(road[:, 0], road[:, 1], color="#f7f3e2", lw=3.6)
ax.plot(road[:, 0], road[:, 1], color="#725c47", lw=1.3, label="Existing main road")
site = json.loads((ROOT / "brave-and-cold/data/outpost_site.json").read_text())
a = np.asarray(site["A"]); u = np.asarray(site["u"]); e = np.asarray([u[1], -u[0]])
for rect in site["clear_rects"]:
    s0, s1 = rect["s"]; d0, d1 = rect["d"]
    poly = np.array([a + u*s + e*d for s, d in [(s0,d0),(s1,d0),(s1,d1),(s0,d1)]])
    ax.add_patch(Polygon(poly, facecolor="#616c61", edgecolor="#364a42", alpha=.45))
ax.text(-825, -905, "Existing military\nairfield / outpost", fontsize=9, color="#253a35", ha="center",
        bbox=dict(facecolor="#f0f2ed", alpha=.88, edgecolor="none", pad=4))
existing = [("Northern fishing huts", -620, -220, -145, 20),
            ("Southern fishing huts", -470, 60, -170, -25),
            ("Hillside Medical", -188.67, -200.67, 30, 15),
            ("Hamlet", -666.8, 194.3, -70, 55)]
for label, x, z, dx, dz in existing:
    ax.scatter(x, z, marker="s", s=30, color="#3e5c65", edgecolor="white", zorder=7)
    ax.annotate(label, (x,z), (x+dx,z+dz), fontsize=9, color="#263c46",
                arrowprops=dict(arrowstyle="-", color="#3e5c65", lw=.8),
                bbox=dict(facecolor="#f0f2ed", alpha=.9, edgecolor="none", pad=3))
options = [("A", "LAKE RIDGE — recommended", -450, -380, "#b77723", 100, -15),
           ("B", "NORTH SADDLE", -520, -620, "#5a718c", 135, -50),
           ("C", "SOUTH RIDGE", 200, 250, "#806086", 80, 0)]
for letter, label, x, z, color, dx, dz in options:
    ax.add_patch(Circle((x,z), 36, facecolor=color, edgecolor="white", lw=1.7, zorder=8))
    ax.text(x,z,letter,fontsize=15,weight="bold",color="white",ha="center",va="center",zorder=9)
    ax.annotate(label, (x+35,z), (x+dx,z+dz), fontsize=10, weight="bold", color=color,
                arrowprops=dict(arrowstyle="-", color=color),
                bbox=dict(facecolor="#f7f7f0",alpha=.94,edgecolor="none",pad=4),zorder=8)
ax.annotate("N", (-920,-900), (-920,-770), ha="center", fontsize=14, weight="bold", color="#30464c",
            arrowprops=dict(arrowstyle="-|>", lw=2, color="#30464c"))
ax.plot([-930,-730],[550,550], color="#30464c", lw=4)
ax.text(-830,535,"200 m",ha="center",fontsize=10,color="#30464c")
ax.set_xlim(-1000,560); ax.set_ylim(630,-1000);ax.set_aspect("equal")
ax.set_title("UNDERGROUND BUNKER — SITE STUDY\nProvisional entrances on the current terrain; no POI has been placed",loc="left",fontsize=16,color="#263c46",pad=15)
ax.set_xlabel("World X (metres)");ax.set_ylabel("World Z (north is negative)")
ax.grid(alpha=.12);ax.tick_params(labelsize=8)
ax.text(.5,-.085,"Terrain: NRCan HRDEM / Open Government Licence – Canada. Markers are planning annotations, not discoveries on the player map.",transform=ax.transAxes,ha="center",fontsize=8,color="#536a6e")
fig.savefig(OUT / "bunker-site-study.png",dpi=160,facecolor=fig.get_facecolor(),bbox_inches="tight",pad_inches=.16)
print(OUT / "bunker-site-study.png")
