"""Sheet two: column sections to the area-and-spacing rule, with links and ties."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

D = json.load(open("/workspace/repo/docs/raft_columns.json"))
T = {r["section"]: r for r in json.load(open("/workspace/repo/docs/column_bars_table.json"))}
cols = D["columns"]
by_mark = {c["mark"]: c for c in cols}
groups = sorted(D["groups"], key=lambda g: -g["b"])
ncol = 3
nrow = (len(groups) + ncol - 1) // ncol
fig = plt.figure(figsize=(7.2, 3.5 + 2.05 * nrow), dpi=150)
fig.patch.set_facecolor("white")
fig.text(0.5, 0.995, "Column sections - area and spacing, plan3", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.974, "His drawn sizes, unchanged. Bars placed to carry the area AND to leave no face more than 200 mm without a bar.\n"
                     "Spacing governed in every group - the area requirement was never the binding one.",
         fontsize=7.4, ha="center", va="top", linespacing=1.5)

COVER, TIE = 40.0, 10.0

def draw(ax, g):
    sec = g["section"]; t = T.get(sec)
    b, tt = g["b"], g["t"]
    if not t: return
    n, dd = t["final"], t["dia"]
    ax.set_xlim(-b * 0.10, b * 1.10); ax.set_ylim(-tt * 1.55, tt * 1.30)
    ax.set_aspect("equal"); ax.axis("off")
    ax.add_patch(Rectangle((0, 0), b, tt, facecolor="#eef3fa", edgecolor="#123a8c", lw=1.5, zorder=2))
    ax.add_patch(Rectangle((COVER, COVER), b - 2*COVER, tt - 2*COVER, facecolor="none",
                           edgecolor="#8a2be2", lw=1.0, ls=(0, (3, 2)), zorder=3))
    r = dd / 2
    inset = COVER + TIE + r
    per_face = max(0, (n - 4) // 2)
    xs = [inset, b - inset]
    span = b - 2 * inset
    for i in range(per_face):
        xs.append(inset + span * (i + 1) / (per_face + 1))
    for x in xs:
        ax.add_patch(Circle((x, inset), r, facecolor="#123a8c", edgecolor="none", zorder=4))
        ax.add_patch(Circle((x, tt - inset), r, facecolor="#123a8c", edgecolor="none", zorder=4))
    # a cross-tie across the middle of the long faces when bars sit along them
    tied = per_face >= 1 and b >= 700
    if tied:
        ax.plot([b / 2, b / 2], [inset, tt - inset], color="#0b6e0b", lw=1.0, ls=(0, (1, 2)), zorder=5)
        ax.plot([inset, b - inset], [tt / 2, tt / 2], color="#0b6e0b", lw=1.0, ls=(0, (1, 2)), zorder=5)
    c = by_mark[t["marks"].split(",")[0].strip()]
    A = ax.transAxes
    ax.text(0.5, 0.42, f"{t['marks']}    {b:.0f} x {tt:.0f}", fontsize=8.8, ha="center", va="top", fontweight="bold", transform=A)
    ax.text(0.5, 0.31, f"{n} T{dd}  +  T{int(c['tieDia'])} @ {int(c['tieSpacing'])} links"
            + ("  + tie" if tied else ""), fontsize=7.2, ha="center", va="top", transform=A)
    ax.text(0.5, 0.215, f"by area {t['barsByArea']}, by spacing {t['barsBySpacing']} - spacing governs",
            fontsize=6.6, ha="center", va="top", color="#6a1fb0", transform=A)
    ax.text(0.5, 0.135, f"As {t['asReq']:.0f} req / {t['asProv']:.0f} prov", fontsize=6.6, ha="center", va="top", color="#555555", transform=A)
    ax.text(0.5, 0.065, f"link {b-2*COVER:.0f} x {tt-2*COVER:.0f}", fontsize=6.4, ha="center", va="top", color="#6a1fb0", transform=A)
    if t["util"] > 1.0:
        ax.text(0.5, -0.02, f"{t['utilMark']} {t['util']:.2f} over 1.0 - moment term",
                fontsize=6.6, ha="center", va="top", color="#c00000", fontweight="bold", transform=A, clip_on=False)

top, bottom = 0.905, 0.30
cell = (top - bottom) / nrow
for i, g in enumerate(groups):
    r, c = i // ncol, i % ncol
    ax = fig.add_axes([0.02 + c * 0.325, top - (r + 1) * cell + cell * 0.03, 0.30, cell * 0.95])
    draw(ax, g)

axl = fig.add_axes([0.24, 0.075, 0.52, 0.17])
x0, x1 = D["colMinX"], D["colMaxX"]; y0, y1 = D["colMinY"], D["colMaxY"]
axl.set_xlim(x0 - 1.0, x1 + 1.0); axl.set_ylim(y0 - 1.3, y1 + 1.3)
axl.set_aspect("equal"); axl.axis("off")
axl.add_patch(Rectangle((x0, y0), x1 - x0, y1 - y0, facecolor="none", edgecolor="#999999", lw=1.0))
for c in cols:
    axl.add_patch(Rectangle((c["cx"] - max(c["w"], 0.2)/2, c["cy"] - max(c["h"], 0.2)/2),
                            max(c["w"], 0.2), max(c["h"], 0.2), facecolor="#4d4d4d", edgecolor="none"))
    axl.text(c["cx"] + 0.25, c["cy"], c["mark"], fontsize=4.6, va="center", color="#333333")
axl.text((x0 + x1)/2, y1 + 0.6, "where each mark is in the building", fontsize=7.6, ha="center", va="bottom", fontweight="bold")

fig.text(0.5, 0.030,
         "C1 1.60 and C25 1.51 are still over 1.0 on the combined axial-plus-moment check. The excess is the moment term and\n"
         "extra bars barely move it: these are depth-short for the beam moment framing in, and the frame settles them, not a hand size.",
         fontsize=6.9, ha="center", va="bottom", linespacing=1.5, color="#8a1010")
fig.text(0.5, 0.008,
         "Green dashed line is a cross-tie: with bars along a face, a single perimeter link does not restrain them between the corners.",
         fontsize=6.9, ha="center", va="bottom", color="#0b6e0b")
fig.savefig("/downloads/column_sections.png", dpi=150, facecolor="white")
print("saved")
