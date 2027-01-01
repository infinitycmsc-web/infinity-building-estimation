"""Raft reinforcement sheet: plan with the meshes and a bar schedule."""
import json, math
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle, FancyArrowPatch

D = json.load(open("/workspace/repo/docs/raft_columns.json"))
G = json.load(open("/workspace/repo/docs/raft_ddm.json"))
R = D["raft"]; cols = D["columns"]
x0, x1 = D["colMinX"], D["colMaxX"]; y0, y1 = D["colMinY"], D["colMaxY"]
W, L = x1 - x0, y1 - y0

fig = plt.figure(figsize=(7.2, 13.6), dpi=150)
fig.patch.set_facecolor("white")
ax = fig.add_axes([0.03, 0.375, 0.94, 0.56])
ax.set_xlim(x0 - 1.9, x1 + 1.9); ax.set_ylim(y0 - 1.9, y1 + 1.9)
ax.set_aspect("equal"); ax.axis("off")

ax.add_patch(Rectangle((x0, y0), W, L, facecolor="#f4f7fc", edgecolor="#123a8c", lw=2.0, zorder=1))
for c in cols:
    w = max(c["w"], 0.2); h = max(c["h"], 0.2)
    ax.add_patch(Rectangle((c["cx"] - w/2, c["cy"] - h/2), w, h, facecolor="#4d4d4d", edgecolor="black", lw=0.5, zorder=4))
    dl, dr, db, dt = c["cx"]-x0, x1-c["cx"], c["cy"]-y0, y1-c["cy"]
    m = min(dl, dr, db, dt)
    if m > 0.8:
        ax.text(c["cx"] + w/2 + 0.10, c["cy"] + h/2 + 0.10, c["mark"], fontsize=6.2, ha="left", va="bottom", zorder=5)
    else:
        if m == dl: lx, ly, ha, va = x0-0.35, c["cy"], "right", "center"
        elif m == dr: lx, ly, ha, va = x1+0.35, c["cy"], "left", "center"
        elif m == dt: lx, ly, ha, va = c["cx"], y1+0.30, "center", "bottom"
        else: lx, ly, ha, va = c["cx"], y0-0.30, "center", "top"
        ax.annotate(c["mark"], (c["cx"], c["cy"]), xytext=(lx, ly), fontsize=6.2, ha=ha, va=va, rotation=0,
                    zorder=5, annotation_clip=False, arrowprops=dict(arrowstyle="-", color="#888888", lw=0.5, shrinkA=0, shrinkB=2))

# the column strips: the bands that run between column lines in each direction
xl = G["panels"] and sorted({round(p["x"], 3) for p in G["panels"]})
# the two meshes drawn over the whole raft: bottom in green, top dashed red
for i in range(1, int(W / 1.3)):
    xx = x0 + i * 1.3
    ax.plot([xx, xx], [y0, y1], color="#0b6e0b", lw=0.35, alpha=0.35, zorder=2)
for j in range(1, int(L / 1.3)):
    yy = y0 + j * 1.3
    ax.plot([x0, x1], [yy, yy], color="#0b6e0b", lw=0.35, alpha=0.35, zorder=2)
for i in range(1, int(W / 1.3)):
    xx = x0 + i * 1.3 + 0.35
    ax.plot([xx, xx], [y0, y1], color="#c00000", lw=0.35, ls=(0, (4, 3)), alpha=0.45, zorder=3)
for j in range(1, int(L / 1.3)):
    yy = y0 + j * 1.3 + 0.35
    ax.plot([x0, x1], [yy, yy], color="#c00000", lw=0.35, ls=(0, (4, 3)), alpha=0.45, zorder=3)

# bar direction arrows
ax.annotate("", (x0 + 1.1, y0 + 3.2), (x0 + 4.3, y0 + 3.2), arrowprops=dict(arrowstyle="->", color="#0b6e0b", lw=2.4))
ax.text(x0 + 0.55, y0 + 3.7, "R1 bottom mesh, both ways\nT16 @ 150 (1340 mm2/m)", fontsize=8.0, color="#0b6e0b", va="bottom")
ax.annotate("", (x0 + 1.1, y0 + 1.7), (x0 + 4.3, y0 + 1.7), arrowprops=dict(arrowstyle="->", color="#c00000", lw=2.4))
ax.annotate("", (x0 + 4.3, y0 + 1.7), (x0 + 4.3, y0 + 0.2), arrowprops=dict(arrowstyle="->", color="#c00000", lw=2.4))
ax.text(x0 + 0.55, y0 + 1.2, "R2 top mesh, both ways\nT16 @ 150 (1340 mm2/m)", fontsize=8.0, color="#c00000", va="top")

fig.text(0.5, 0.985, "Raft reinforcement - plan3, 10 floors, 156.9 kPa", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.960, f"700 mm raft, C25, 50 mm cover, on {R['qAllow']:.1f} kPa. Moments by the Direct Design Method for a flat plate\n"
                     f"on columns - not an elastic-support analysis, see the note at the foot of the sheet.",
         fontsize=8.2, ha="center", va="top", linespacing=1.5)

# --- schedule
axs = fig.add_axes([0.02, 0.17, 0.96, 0.18]); axs.set_xlim(0, 1); axs.set_ylim(0, 1); axs.axis("off")
hdr = ["mark", "where", "bar", "spacing", "As mm2/m", "length", "count"]
xs = [0.02, 0.09, 0.36, 0.48, 0.58, 0.72, 0.88]
axs.text(0.0, 1.02, "Bar schedule", fontsize=11, fontweight="bold", va="bottom", color="#0b2f6b")
for x, hd in zip(xs, hdr):
    axs.text(x, 0.92, hd, fontsize=8.4, fontweight="bold", va="center")
axs.plot([0, 1], [0.86, 0.86], color="black", lw=0.8)
rows = [
    ("R1", "bottom mesh, both ways", "T16", "150", "1340", f"{L:.2f} / {W:.2f} m", f"{int(L/0.15)+1} / {int(W/0.15)+1}"),
    ("R2", "top mesh, both ways", "T16", "150", "1340", f"{L:.2f} / {W:.2f} m", f"{int(L/0.15)+1} / {int(W/0.15)+1}"),
    ("R3", "additional bottom, column strip", "not required", "-", "M 26.8 < 252", "-", "-"),
    ("R4", "additional top, column strip", "not required", "-", "M 62.1 < 252", "-", "-"),
]
y = 0.76
for r in rows:
    for x, v in zip(xs, r):
        axs.text(x, y, v, fontsize=7.8, va="center", color="#c00000" if v == "not required" else "black")
    y -= 0.19
axs.text(0.0, -0.02,
         "R3 and R4 are not required by the moments: the panel moments give 26.8 and 62.1 kNm/m\n"
         "where T16 @ 150 at d = 600 already carries 252 kNm/m. Extra over the columns for punching\n"
         "integrity is a decision, not a calculation, and it is his. Thickness is governed by punching\n"
         "at C31 (2,664 kN factored against 2,704 capacity at d = 600), not by flexure.",
         fontsize=7.4, va="top", linespacing=1.5, color="#333333")

fig.text(0.03, 0.012,
         "Method, named: Direct Design Method for a flat plate - M0 = w L2 Ln^2 / 8 per panel,\n"
         "65 % negative and 35 % positive, 75 / 25 split between column and middle strip.\n"
         "An elastic-support (Winkler) raft analysis has not been done: it needs a subgrade\n"
         "modulus nobody has measured, and a derived one would look like a soil property it is not.",
         fontsize=7.2, va="bottom", linespacing=1.55, color="#8a1010")
fig.savefig("/downloads/raft_rebar.png", dpi=150, facecolor="white")
print("saved")
