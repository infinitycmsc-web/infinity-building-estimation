"""Sheet one: the raft plan and a section through it."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, FancyArrowPatch

D = json.load(open("/workspace/repo/docs/raft_columns.json"))
R = D["raft"]
cols = D["columns"]
x0, x1 = D["colMinX"], D["colMaxX"]
y0, y1 = D["colMinY"], D["colMaxY"]

fig = plt.figure(figsize=(7.2, 12.0), dpi=150)
fig.patch.set_facecolor("white")
ax = fig.add_axes([0.03, 0.30, 0.94, 0.62])
ax.set_xlim(x0 - 1.6, x1 + 1.6); ax.set_ylim(y0 - 1.4, y1 + 1.4)
ax.set_aspect("equal"); ax.axis("off")

# the raft
ax.add_patch(Rectangle((x0, y0), x1 - x0, y1 - y0, facecolor="#eef3fa", edgecolor="#123a8c", lw=2.0, zorder=1))
# columns
for c in cols:
    ax.add_patch(Rectangle((c["cx"] - c["w"] / 2, c["cy"] - c["h"] / 2), max(c["w"], 0.2), max(c["h"], 0.2),
                           facecolor="#4d4d4d", edgecolor="black", lw=0.5, zorder=3))
    if c["cx"] > x1 - 0.9:
        ax.text(c["cx"] - max(c["w"], 0.2) / 2 - 0.15, c["cy"], c["mark"], fontsize=6.2, ha="right", va="center", color="#222222", zorder=4)
    else:
        ax.text(c["cx"], c["cy"] + max(c["h"], 0.2) / 2 + 0.20, c["mark"], fontsize=6.2, ha="center", va="bottom", color="#222222", zorder=4)

# overall dimensions
ax.annotate("", (x0, y0 - 0.9), (x1, y0 - 0.9), arrowprops=dict(arrowstyle="<->", color="black", lw=0.9))
ax.text((x0 + x1) / 2, y0 - 1.15, f"{x1-x0:.2f} m", fontsize=9, ha="center", va="top")
ax.annotate("", (x1 + 0.8, y0), (x1 + 0.8, y1), arrowprops=dict(arrowstyle="<->", color="black", lw=0.9))
ax.text(x1 + 1.0, (y0 + y1) / 2, f"{y1-y0:.2f} m", fontsize=9, ha="left", va="center", rotation=90)

# edge pressures at the two governing corners
ax.add_patch(plt.Circle((x1, y0), 0.55, facecolor="#c00000", edgecolor="white", lw=1.0, zorder=6))
ax.text(x1, y0, "1", color="white", fontsize=9, fontweight="bold", ha="center", va="center", zorder=7)
ax.add_patch(plt.Circle((x0, y1), 0.55, facecolor="#0b6e0b", edgecolor="white", lw=1.0, zorder=6))
ax.text(x0, y1, "2", color="white", fontsize=9, fontweight="bold", ha="center", va="center", zorder=7)
ax.annotate(f"1  {R['pMax']:.1f} kPa\nsouth-east corner", (x1, y0), xytext=(x1 - 4.2, y0 - 1.9),
            fontsize=8.6, color="#c00000", ha="center", va="top",
            bbox=dict(boxstyle="round,pad=0.25", fc="white", ec="#c00000", lw=0.8),
            arrowprops=dict(arrowstyle="-", color="#c00000", lw=0.8), zorder=8)
ax.annotate(f"2  {R['pMin']:.1f} kPa\nnorth-west corner", (x0, y1), xytext=(x0 + 2.9, y1 - 1.5),
            fontsize=8.6, color="#0b6e0b", ha="center", va="top",
            bbox=dict(boxstyle="round,pad=0.25", fc="white", ec="#0b6e0b", lw=0.8),
            arrowprops=dict(arrowstyle="-", color="#0b6e0b", lw=0.8), zorder=8)

# steel direction, both ways
ax.annotate("", (x0 + 2.0, y1 - 2.6), (x0 + 5.0, y1 - 2.6), arrowprops=dict(arrowstyle="->", color="#8a2be2", lw=2.2))
ax.annotate("", (x0 + 5.0, y1 - 2.6), (x0 + 5.0, y1 - 5.2), arrowprops=dict(arrowstyle="->", color="#8a2be2", lw=2.2))
ax.text(x0 + 5.4, y1 - 4.2, "bottom steel both ways\n2,232 mm2/m each direction\n(strip method, rigid raft)", fontsize=8.2, color="#6a1fb0", va="center", ha="left")

fig.text(0.5, 0.985, "Raft plan - plan3, 10 floors, 156.9 kPa", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.958, f"{len(cols)} columns on the raft, his positions and his sections. Raft outline = the column extents, {x1-x0:.2f} x {y1-y0:.2f} m = {R['raftArea']:.1f} m2.",
         fontsize=8.6, ha="center", va="top")

# --- section
axs = fig.add_axes([0.06, 0.055, 0.88, 0.20])
axs.set_xlim(0, 10); axs.set_ylim(0, 3.0); axs.axis("off")
h, cover, d = R["h"], 0.05, R["punchD"]
axs.add_patch(Rectangle((0.4, 0.6), 9.2, 1.4, facecolor="#dfe6f2", edgecolor="#123a8c", lw=1.6))
axs.plot([0.4, 9.6], [0.6 + cover / h * 1.4] * 2, color="#8a2be2", lw=1.2)
axs.text(9.5, 0.6 + cover / h * 1.4 + 0.08, "bottom bars, 50 mm cover", fontsize=7.6, color="#6a1fb0", ha="right")
# column stub
axs.add_patch(Rectangle((4.55, 2.0), 0.9, 0.75, facecolor="#4d4d4d", edgecolor="black", lw=0.6))
axs.text(5.0, 2.85, "column C31 1150 x 1100", fontsize=7.6, ha="left")
# punching perimeter at d/2 from the face
axs.plot([4.55 - 0.6, 5.45 + 0.6, 5.45 + 0.6, 4.55 - 0.6, 4.55 - 0.6], [2.0, 2.0, 0.6, 0.6, 2.0],
         ls=(0, (3, 2)), color="#c00000", lw=1.1)
axs.text(6.7, 1.85, "punching perimeter at d/2\nfrom the column face", fontsize=7.4, color="#c00000", va="center", ha="left")
axs.annotate("", (0.4, 0.25), (0.4, 0.6), arrowprops=dict(arrowstyle="<->", color="black", lw=0.8))
axs.annotate("", (0.4, 0.6), (0.4, 2.0), arrowprops=dict(arrowstyle="<->", color="black", lw=0.8))
axs.text(0.55, 0.42, "blinding", fontsize=7.2, va="center")
axs.text(0.55, 1.3, f"h = {h*1000:.0f} mm,  d = {d*1000:.0f} mm", fontsize=8.4, va="center")
fig.text(0.06, 0.012,
         "Thickness is governed by punching at C31: 2,664 kN factored against\n"
         "2,704 kN capacity at d = 600 mm.\n"
         "Open question, not an assumption: groundwater and basement?\n"
         "It decides the waterproofing and the cover to the ground.",
         fontsize=7.8, ha="left", va="bottom", linespacing=1.5, color="#333333")

fig.savefig("/downloads/raft_plan.png", dpi=150, facecolor="white")
print("saved")
