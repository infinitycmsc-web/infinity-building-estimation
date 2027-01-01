import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""One phone-width sheet carrying the four questions about plan3."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Rectangle, FancyArrowPatch, Circle

G = json.load(open(os.path.join(DOCS, "plan_geometry.json")))
beams = {b["mark"]: b for b in G["beams"]}
slabs = G["slabs"]; cols = G["columns"]

X0, X1, Y0, Y1 = 24.9, 38.5, 5.1, 28.7
fig = plt.figure(figsize=(7.2, 12.5), dpi=150)
fig.patch.set_facecolor("white")
ax = fig.add_axes([0.015, 0.02, 0.97, 0.90])
ax.set_xlim(X0, X1); ax.set_ylim(Y0, Y1); ax.set_aspect("equal"); ax.axis("off")

for s in slabs:
    if len(s["pts"]) >= 3:
        ax.add_patch(Polygon(s["pts"], closed=True, facecolor="#f4f4f4", edgecolor="#cfcfcf", lw=0.6, zorder=1))
for b in G["beams"]:
    ax.plot([b["x1"], b["x2"]], [b["y1"], b["y2"]], color="#9d9d9d", lw=1.5, solid_capstyle="round", zorder=2)
for c in cols:
    ax.add_patch(Rectangle((c["cx"] - c["w"] / 2, c["cy"] - c["h"] / 2), max(c["w"], 0.16), max(c["h"], 0.16),
                           facecolor="#4d4d4d", edgecolor="black", lw=0.4, zorder=3))

FREE = [
    (1, "B3 end",    (31.171, 15.821), (1, 0),  (28.9, 14.15), "left"),
    (2, "B9 start",  (33.475, 17.935), (-1, 0), (35.2, 16.55), "right"),
    (3, "B10 start", (33.475, 15.829), (-1, 0), (35.0, 14.95), "right"),
    (4, "B38 end",   (31.171, 17.517), (1, 0),  (29.2, 16.95), "left"),
    (5, "B39 start", (31.171, 18.411), (-1, 0), (29.2, 19.45), "left"),
    (6, "B39 end",   (33.475, 18.411), (1, 0),  (35.2, 19.85), "right"),
]
for n, name, (x, y), (dx, dy), (lx, ly), side in FREE:
    ax.add_patch(FancyArrowPatch((x + dx * 0.34, y + dy * 0.34), (x + dx * 1.30, y + dy * 1.30),
                                 arrowstyle="-|>", mutation_scale=14, color="#d81b1b", lw=1.8, zorder=6))
    ax.add_patch(Circle((x, y), 0.28, facecolor="#d81b1b", edgecolor="white", lw=1.2, zorder=7))
    ax.text(x, y, str(n), color="white", fontsize=10, fontweight="bold", ha="center", va="center", zorder=8)
    ax.annotate(f"{n}  {name}\nends on the stair wall", (x, y), xytext=(lx, ly), fontsize=9.2, color="#a01010",
                ha="left" if side == "right" else "right", va="center", zorder=8,
                bbox=dict(boxstyle="round,pad=0.26", fc="white", ec="#d81b1b", lw=0.8, alpha=0.97),
                arrowprops=dict(arrowstyle="-", color="#d81b1b", lw=0.7, shrinkA=2, shrinkB=6))

# the stair well the six ends stop on
ax.add_patch(Rectangle((31.171, 15.821), 2.304, 2.590, facecolor="none", edgecolor="#8a2be2", lw=1.8, ls=(0, (4, 2)), zorder=5))
ax.text(32.323, 17.12, "stair well\n2.304 x 2.590", fontsize=8.0, color="#6a1fb0", ha="center", va="center", zorder=9,
        bbox=dict(boxstyle="round,pad=0.18", fc="white", ec="#8a2be2", lw=0.7, alpha=0.97))
for mk, dy in (("B30", -0.30), ("B35", 0.34)):
    b = beams[mk]
    ax.plot([b["x1"], b["x2"]], [b["y1"], b["y2"]], color="#0b6e0b", lw=4.6, solid_capstyle="butt", zorder=4)
    ax.text(b["x1"] + 0.12, b["y1"] + dy, mk, fontsize=10, fontweight="bold", color="#0b6e0b",
            ha="left", va="top" if dy < 0 else "bottom", zorder=8)
xm = 36.9
ax.plot([xm, xm], [22.823, 23.824], color="#0b6e0b", lw=1.1, ls=(0, (3, 2)), zorder=5)
for yy in (22.823, 23.824):
    ax.plot([xm - 0.22, xm + 0.22], [yy, yy], color="#0b6e0b", lw=1.1, zorder=5)
ax.text(xm - 0.20, (22.823 + 23.824) / 2, "1.001 m", fontsize=10, fontweight="bold", color="#0b6e0b",
        ha="right", va="center", zorder=8,
        bbox=dict(boxstyle="round,pad=0.2", fc="white", ec="none", alpha=0.95))

for mk, note, (lx, ly), ha in (("B40", "cantilever? simple?", (28.75, 12.35), "right"),
                               ("B51", "continuous, 0.90 m", (33.0, 27.55), "right")):
    b = beams[mk]
    ax.plot([b["x1"], b["x2"]], [b["y1"], b["y2"]], color="#123a8c", lw=4.6, solid_capstyle="butt", zorder=4)
    ax.annotate(f"{mk}  {note}", ((b["x1"] + b["x2"]) / 2, (b["y1"] + b["y2"]) / 2), xytext=(lx, ly),
                fontsize=9.2, color="#123a8c", ha=ha, va="center", zorder=8,
                bbox=dict(boxstyle="round,pad=0.26", fc="white", ec="#123a8c", lw=0.8, alpha=0.97),
                arrowprops=dict(arrowstyle="-", color="#123a8c", lw=0.7, shrinkA=2, shrinkB=4))

fig.text(0.5, 0.985, "plan3 - three questions, on the sheet's own marks", fontsize=14, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.958,
         "red 1-6: a beam end that stops on the stair well wall - no cantilever anywhere in his plan\n"
         "green: B30 and B35, parallel, 1.001 m apart in the same bay\n"
         "blue: B40 and B51, the other two rulings",
         fontsize=9.0, ha="center", va="top", linespacing=1.55)
fig.text(0.5, 0.008, f"plan3.dxf | {len(cols)} columns | {len(G['beams'])} beam members | marks as delivered, B2..B51 | metres",
         fontsize=8.0, ha="center", color="#555555")
fig.savefig(os.path.join(OUT, "plan3_questions.png"), dpi=150, facecolor="white")
print("saved")
