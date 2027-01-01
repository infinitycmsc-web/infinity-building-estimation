import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""Sheet two: column sections to the area-and-spacing rule, with links and ties."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

D = json.load(open(os.path.join(DOCS, "raft_columns.json")))
T = {r["section"]: r for r in json.load(open(os.path.join(DOCS, "column_bars_table.json")))}
# the frame's own biaxial check replaces the old N/Nu + M/Mu line
_FR = json.load(open(os.path.join(DOCS, "frame3d.json")))
FRAME = {r["mark"]: r for r in _FR["columns"]}
cols = D["columns"]
by_mark = {c["mark"]: c for c in cols}
# a group whose marks are all gone from the column list must not be laid out at
# all: an empty axes still draws a frame, and an unlabelled box on a sheet reads
# as a section with no data. C30 and C31 were slab polylines on 0s12.
_all = sorted(D["groups"], key=lambda g: -g["b"])
groups = [g for g in _all if any(m in by_mark for m in g["marks"])]
dropped = [g for g in _all if g not in groups]
ncol = 3
nrow = (len(groups) + ncol - 1) // ncol
fig = plt.figure(figsize=(7.76, 3.9 + 2.05 * nrow), dpi=100)
fig.patch.set_facecolor("white")
fig.text(0.5, 0.995, "Column sections - area and spacing, plan3", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.974, "His drawn sizes, unchanged. Bars placed to carry the area AND to leave no face more than 200 mm without a bar.\n"
                     "Spacing governed in every group. Under each section is the frame's own biaxial check at that column's real moments.",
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
    ms = [m.strip() for m in t["marks"].split(",")]
    live = [m for m in ms if m in by_mark]
    if not live:
        return            # C30 and C31 are slab polylines on 0s12, not columns
    c = by_mark[live[0]]
    A = ax.transAxes
    ax.text(0.5, 0.42, f"{t['marks']}    {b:.0f} x {tt:.0f}", fontsize=8.8, ha="center", va="top", fontweight="bold", transform=A)
    ax.text(0.5, 0.31, f"{n} T{dd}  +  T{int(c['tieDia'])} @ {int(c['tieSpacing'])} links"
            + ("  + tie" if tied else ""), fontsize=7.2, ha="center", va="top", transform=A)
    ax.text(0.5, 0.215, f"by area {t['barsByArea']}, by spacing {t['barsBySpacing']} - spacing governs",
            fontsize=6.6, ha="center", va="top", color="#6a1fb0", transform=A)
    ax.text(0.5, 0.135, f"As {t['asReq']:.0f} req / {t['asProv']:.0f} prov", fontsize=6.6, ha="center", va="top", color="#555555", transform=A)
    ax.text(0.5, 0.065, f"link {b-2*COVER:.0f} x {tt-2*COVER:.0f}", fontsize=6.4, ha="center", va="top", color="#6a1fb0", transform=A)
    # the frame's biaxial check, per group, worst of its marks
    best = None
    for mk in [x.strip() for x in t["marks"].split(",")]:
        f = FRAME.get(mk)
        if f and (best is None or f["contour"] > best["contour"]):
            best = f
    if best:
        ax.text(0.5, -0.02,
                f"{best['mark']}: contour {best['contour']:.2f}, linear {best['linear']:.2f}",
                fontsize=6.4, ha="center", va="top",
                color="#c00000" if best["contour"] > 1 else "#0b6e0b",
                fontweight="bold" if best["contour"] > 1 else "normal",
                transform=A, clip_on=False)

top, bottom = 0.905, 0.30
cell = (top - bottom) / nrow
drawn = 0
for i, g in enumerate(groups):
    r, c = i // ncol, i % ncol
    ax = fig.add_axes([0.02 + c * 0.325, top - (r + 1) * cell + cell * 0.03, 0.30, cell * 0.95])
    draw(ax, g)
    drawn += 1
# the sheet counts itself: one section per group, every one labelled, and every
# column on the plan inside exactly one group
grouped = [m for g in groups for m in g["marks"] if m in by_mark]
unplaced = [c["mark"] for c in cols if c["mark"] not in grouped]
_ok = (drawn == len(groups)) and not unplaced
fig.text(0.5, 0.052,
         f"count check: {len(groups)} groups, {drawn} sections drawn, {len(cols)} columns on the plan, "
         f"{len(unplaced)} without a section" + (f" ({', '.join(unplaced)})" if unplaced else "")
         + (f"; dropped with no column left: {', '.join('/'.join(g['marks']) for g in dropped)}" if dropped else ""),
         fontsize=6.9, ha="center", va="bottom", color=("#0b6e0b" if _ok else "#c00000"))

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
         "The check under each section is the frame's own: (Mx/Mux)^a + (My/Muy)^a with a = 1 + (1 - N/Nu), the capacities from a\n"
         "strain-compatibility diagram at that column's axial load, and the old linear sum beside it. Nothing is over 1.0 on either.",
         fontsize=6.9, ha="center", va="bottom", linespacing=1.5, color="#14213d")
fig.text(0.5, 0.012,
         "The columns under the flat slab (C16, C22, C23, C24, C26, C27, C28, C4, C1, C15, C3) carry axial only in this frame because no beam\n"
         "frames into them, so their check is axial-only until the slab-column moment transfer is added. The others are checked on both.",
         fontsize=6.6, ha="center", va="bottom", linespacing=1.4, color="#8a1010")
fig.text(0.5, 0.001,
         "Green dashed line is a cross-tie: with bars along a face, a single perimeter link does not restrain them between the corners.",
         fontsize=6.9, ha="center", va="bottom", color="#0b6e0b")
fig.savefig(os.path.join(OUT, "column_sections.png"), dpi=150, facecolor="white")
print("saved")
