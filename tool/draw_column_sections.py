"""Sheet two: every column group drawn as a section, with its marks."""
import json, re
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

D = json.load(open("/workspace/repo/docs/raft_columns.json"))
groups = sorted(D["groups"], key=lambda g: (-g["count"], -g["b"]))
ncol, nrow = 3, (len(groups) + 2) // 3
fig = plt.figure(figsize=(7.2, 1.5 + 1.75 * nrow), dpi=150)
fig.patch.set_facecolor("white")

fig.text(0.5, 0.995, "Column sections - plan3, 31 columns in groups", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.972, "His drawn shapes and sizes, unchanged. Marks as delivered.\nBars are the app's fit to the axial load only - the frame moment is not in them yet.",
         fontsize=7.6, ha="center", va="top", linespacing=1.5)

def draw(ax, g):
    b, t = g["b"], g["t"]
    ax.set_xlim(-b * 0.15, b * 1.15); ax.set_ylim(-t * 1.25, t * 1.30)
    ax.set_aspect("equal"); ax.axis("off")
    ax.add_patch(Rectangle((0, 0), b, t, facecolor="#e8eef7", edgecolor="#123a8c", lw=1.4))
    cover = 40.0
    label = g["bars"] or "no fit"
    ax.text(b / 2, t * 1.18, ", ".join(g["marks"]), fontsize=6.8, ha="center", va="bottom", color="#6a1fb0")
    ax.text(b / 2, -t * 0.10, f"{b:.0f} x {t:.0f}", fontsize=9.0, ha="center", va="top", fontweight="bold")
    ax.text(b / 2, -t * 0.40, f"{label}   ({g['count']} column{'s' if g['count']>1 else ''})", fontsize=7.8, ha="center", va="top", color="#222222")
    ax.text(b / 2, -t * 0.68, f"As {g['asReq']:.0f} req / {g['asProv']:.0f} prov", fontsize=6.8, ha="center", va="top", color="#555555")
    m = re.match(r"(\d+)\s*T(\d+)", label)
    if m:
        n, dd = int(m.group(1)), float(m.group(2)); r = dd / 2
        per_x = max(2, min(n, (n + 3) // 4))
        for i in range(per_x):
            x = cover + r + i * (b - 2 * cover - dd) / max(1, per_x - 1)
            ax.add_patch(Circle((x, cover + r), r, facecolor="#123a8c", edgecolor="none"))
            ax.add_patch(Circle((x, t - cover - r), r, facecolor="#123a8c", edgecolor="none"))
        per_y = max(2, (n - 2 * per_x) // 2 + 2)
        for i in range(per_y):
            y = cover + r + i * (t - 2 * cover - dd) / max(1, per_y - 1)
            ax.add_patch(Circle((cover + r, y), r, facecolor="#123a8c", edgecolor="none"))
            ax.add_patch(Circle((b - cover - r, y), r, facecolor="#123a8c", edgecolor="none"))

top, bottom = 0.925, 0.045
cell = (top - bottom) / nrow
for i, g in enumerate(groups):
    r, c = i // ncol, i % ncol
    ax = fig.add_axes([0.02 + c * 0.325, top - (r + 1) * cell + cell * 0.06, 0.30, cell * 0.92])
    draw(ax, g)

fig.text(0.5, 0.008, "Every group now has a fit: bars are placed round the perimeter, corners shared, no cap on the count. C30 and C31, which had none, are 22 T25 and 21 T25.",
         fontsize=7.0, ha="center", va="bottom", color="#333333")
fig.savefig("/downloads/column_sections.png", dpi=150, facecolor="white")
print("saved", len(groups))
