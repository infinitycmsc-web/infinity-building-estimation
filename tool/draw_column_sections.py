"""Sheet two: every column group drawn as a real section - bars on each face,
links, and a location plan so each mark can be found in the building."""
import json, re
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

D = json.load(open("/workspace/repo/docs/raft_columns.json"))
groups = sorted(D["groups"], key=lambda g: (-g["count"], -g["b"]))
cols = D["columns"]
by_mark = {c["mark"]: c for c in cols}
ncol, nrow = 3, (len(groups) + 2) // 3
fig = plt.figure(figsize=(7.2, 3.4 + 1.95 * nrow), dpi=150)
fig.patch.set_facecolor("white")

fig.text(0.5, 0.995, "Column sections - plan3, 31 columns in 15 groups", fontsize=15, fontweight="bold", ha="center", va="top")
fig.text(0.5, 0.972, "His drawn sizes, unchanged. Corner bars and bars along each face, links drawn, link size and spacing on the row.\n"
                     "Bars are the axial-only fit; the frame moment is not in them yet, so they are not final.",
         fontsize=7.4, ha="center", va="top", linespacing=1.5)

COVER, TIE = 40.0, 10.0

def draw(ax, g):
    b, t = g["b"], g["t"]
    m = re.match(r"(\d+)\s*T(\d+)", g["bars"] or "")
    n, dd = (int(m.group(1)), float(m.group(2))) if m else (0, 16.0)
    ax.set_xlim(-b * 0.10, b * 1.10); ax.set_ylim(-t * 1.55, t * 1.22)
    ax.set_aspect("equal"); ax.axis("off")
    ax.add_patch(Rectangle((0, 0), b, t, facecolor="#eef3fa", edgecolor="#123a8c", lw=1.5, zorder=2))
    # links
    ax.add_patch(Rectangle((COVER, COVER), b - 2*COVER, t - 2*COVER, facecolor="none",
                           edgecolor="#8a2be2", lw=1.0, ls=(0, (3, 2)), zorder=3))
    # bars: corners plus an even distribution along the two long faces
    r = dd / 2
    inset = COVER + TIE + r
    xs = [inset, b - inset]
    span = b - 2 * inset
    n_face = max(0, (n - 4) // 2)
    for i in range(n_face):
        xs.append(inset + span * (i + 1) / (n_face + 1))
    for x in xs:
        ax.add_patch(Circle((x, inset), r, facecolor="#123a8c", edgecolor="none", zorder=4))
        ax.add_patch(Circle((x, t - inset), r, facecolor="#123a8c", edgecolor="none", zorder=4))
    ax.text(b / 2, t * 1.06, ", ".join(g["marks"]), fontsize=6.6, ha="center", va="bottom", color="#6a1fb0")
    ax.text(b / 2, -t * 0.14, f"{b:.0f} x {t:.0f}", fontsize=9.0, ha="center", va="top", fontweight="bold")
    tie = by_mark[g["marks"][0]]
    ax.text(b / 2, -t * 0.42, f"{g['bars']}  +  T{int(tie['tieDia'])} @ {int(tie['tieSpacing'])} links",
            fontsize=7.6, ha="center", va="top")
    ax.text(b / 2, -t * 0.66, f"link {b-2*COVER:.0f} x {t-2*COVER:.0f}, cover {COVER:.0f}",
            fontsize=6.8, ha="center", va="top", color="#6a1fb0")
    ax.text(b / 2, -t * 0.90, f"As {g['asReq']:.0f} req / {g['asProv']:.0f} prov mm2",
            fontsize=6.8, ha="center", va="top", color="#555555")

top, bottom = 0.905, 0.275
cell = (top - bottom) / nrow
for i, g in enumerate(groups):
    r, c = i // ncol, i % ncol
    ax = fig.add_axes([0.02 + c * 0.325, top - (r + 1) * cell + cell * 0.04, 0.30, cell * 0.94])
    draw(ax, g)

# --- location plan
axl = fig.add_axes([0.22, 0.065, 0.56, 0.185])
x0, x1 = D["colMinX"], D["colMaxX"]; y0, y1 = D["colMinY"], D["colMaxY"]
axl.set_xlim(x0 - 1.0, x1 + 1.0); axl.set_ylim(y0 - 1.3, y1 + 1.3)
axl.set_aspect("equal"); axl.axis("off")
axl.add_patch(Rectangle((x0, y0), x1 - x0, y1 - y0, facecolor="none", edgecolor="#999999", lw=1.0))
for c in cols:
    axl.add_patch(Rectangle((c["cx"] - max(c["w"], 0.2)/2, c["cy"] - max(c["h"], 0.2)/2),
                            max(c["w"], 0.2), max(c["h"], 0.2), facecolor="#4d4d4d", edgecolor="none"))
    axl.text(c["cx"] + 0.25, c["cy"], c["mark"], fontsize=4.6, va="center", color="#333333")
axl.text((x0 + x1)/2, y1 + 0.55, "where each mark is in the building", fontsize=8.0, ha="center", va="bottom", fontweight="bold")

fig.text(0.5, 0.010, "Three columns exceed 1.0 on the combined axial-plus-moment check: C1 1.65, C25 1.56, C21 1.42.\n"
                     "In all three the excess is the moment term, not the axial - and the moment is a joint estimate until the frame runs.",
         fontsize=6.8, ha="center", va="bottom", linespacing=1.5, color="#8a1010")
fig.savefig("/downloads/column_sections.png", dpi=150, facecolor="white")
print("saved")
