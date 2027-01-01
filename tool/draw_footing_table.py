import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""Footing area as a function of allowable bearing, one phone-width sheet."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

D = json.load(open(os.path.join(DOCS, "footing_table.json")))
QS = [str(int(q)) for q in D["qValues"]]
cols = D["columns"]
perQ = {int(p["q"]): p for p in D["perQ"]}

rows = len(cols)
fig_h = 3.45 + 0.225 * rows
fig = plt.figure(figsize=(7.2, fig_h), dpi=150)
ax = fig.add_axes([0, 0, 1, 1]); ax.set_xlim(0, 1); ax.set_ylim(0, 1); ax.axis("off")

top = 1 - 0.16 / fig_h
ax.text(0.5, top, "Footings: area against allowable bearing", fontsize=15, fontweight="bold", ha="center", va="top")
ax.text(0.5, top - 0.20 / fig_h,
        "31 columns, plan3, 10 floors.\n"
        "N is the SERVICE axial: the design axial / 1.5, from the governing plate load\n"
        "x tributary area x 10 floors + column self weight. Not from the frame -\n"
        "the frame will move every one of these numbers.\n"
        "Square footing, side to the nearest 50 mm, and never smaller than the\n"
        "column's long side + 0.60 m.",
        fontsize=7.8, ha="center", va="top", linespacing=1.5)

ytop = top - 1.12 / fig_h
colx = [0.045, 0.30, 0.41, 0.52, 0.63, 0.74, 0.86]
hdr = ["column", "N kN", "100 kPa", "150 kPa", "200 kPa", "250 kPa", "300 kPa"]
for x, h in zip(colx, hdr):
    ax.text(x, ytop, h, fontsize=8.6, fontweight="bold", ha="left" if x < 0.1 else "center", va="center")
ax.plot([0.04, 0.97], [ytop - 0.018, ytop - 0.018], color="black", lw=0.9)

rowh = 0.215 / fig_h
for i, c in enumerate(cols):
    y = ytop - 0.030 - i * rowh
    if i % 2 == 0:
        ax.add_patch(plt.Rectangle((0.04, y - rowh * 0.46), 0.93, rowh * 0.92, facecolor="#f5f5f5", edgecolor="none", zorder=0))
    ax.text(colx[0], y, f"{c['mark']}  {c['section']}", fontsize=8.2, ha="left", va="center")
    ax.text(colx[1], y, f"{c['nService']:.0f}", fontsize=8.2, ha="center", va="center")
    for j, q in enumerate(QS):
        ax.text(colx[2 + j], y, f"{c['sides'][q]*1000:.0f}", fontsize=8.2, ha="center", va="center")

y = ytop - 0.030 - rows * rowh - 0.035
ax.plot([0.04, 0.97], [y + 0.014, y + 0.014], color="black", lw=0.9)
ax.text(colx[0], y, "concrete, m3", fontsize=8.2, fontweight="bold", ha="left", va="center")
for j, q in enumerate(QS):
    ax.text(colx[2 + j], y, f"{perQ[int(q)]['concreteM3']:.1f}", fontsize=8.2, ha="center", va="center")
y -= rowh
ax.text(colx[0], y, "footing steel, t", fontsize=8.2, fontweight="bold", ha="left", va="center")
for j, q in enumerate(QS):
    ax.text(colx[2 + j], y, f"{perQ[int(q)]['steelKg']/1000:.2f}", fontsize=8.2, ha="center", va="center")
y -= rowh
ax.text(colx[0], y, "overlapping footings", fontsize=8.2, fontweight="bold", ha="left", va="center")
for j, q in enumerate(QS):
    n = len(perQ[int(q)]["overlapPairs"])
    ax.text(colx[2 + j], y, str(n), fontsize=8.2, ha="center", va="center",
            color="#c00000" if n else "black", fontweight="bold" if n else "normal")

pairs = perQ[int(D["qValues"][0])]["overlapPairs"]
y -= 0.115 / fig_h
ax.text(0.5, y, ("Overlapping at every bearing value: " + ", ".join(pairs) + "\nthose columns are too close together for isolated footings.")
        if pairs else "No two footings overlap at any bearing value on this table.",
        fontsize=8.2, ha="center", va="top", color="#c00000" if pairs else "black", linespacing=1.5)
y -= 0.34 / fig_h
ax.text(0.5, y,
        "Footing steel is the minimum 0.15 % of the footing section in each direction at 7850 kg/m3 -\n"
        "a rule, clause not verified; the bars are not designed here. Thickness is the app's punching\n"
        "depth for that column at that bearing value. No recommended value is printed: the choice of\n"
        "allowable bearing is his, and this table only shows what each choice costs.",
        fontsize=7.4, ha="center", va="top", linespacing=1.55, color="#333333")

fig.savefig(os.path.join(OUT, "footing_table.png"), dpi=150, facecolor="white")
print("saved", round(fig_h, 2))
