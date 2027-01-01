import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""The raft at his bearing capacity: one phone-width sheet, arithmetic shown."""
import json
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

R = json.load(open(os.path.join(DOCS, "raft.json")))
fig = plt.figure(figsize=(7.2, 12.4), dpi=150)
ax = fig.add_axes([0, 0, 1, 1]); ax.set_xlim(0, 1); ax.set_ylim(0, 1); ax.axis("off")

y = 0.985
ax.text(0.5, y, "Raft at 156.9 kPa (1.6 kg/cm2)", fontsize=16, fontweight="bold", ha="center", va="top")
y -= 0.030
ax.text(0.5, y, "plan3, 10 floors, 31 columns. Everything below is service load unless it says factored.",
        fontsize=8.4, ha="center", va="top", color="#444444")

def head(txt, yy):
    ax.text(0.055, yy, txt, fontsize=10.5, fontweight="bold", ha="left", va="top", color="#0b2f6b")
    ax.plot([0.055, 0.945], [yy - 0.016, yy - 0.016], color="#0b2f6b", lw=0.8)
    return yy - 0.032

def line(lbl, val, yy, bold=False, color="black"):
    ax.text(0.07, yy, lbl, fontsize=8.6, ha="left", va="top", fontweight="bold" if bold else "normal", color=color)
    ax.text(0.93, yy, val, fontsize=8.6, ha="right", va="top", fontweight="bold" if bold else "normal", color=color)
    return yy - 0.0195

y = head("1  What the raft carries", y - 0.020)
y = line("slab and live: 255.47 m2 x (7.80 dead + 2.00 live)", f"{R['slabLivePerFloor']:.0f} kN per floor", y)
y = line("beam self weight", f"{R['beamSWPerFloor']:.0f} kN per floor", y)
y = line("column self weight", f"{R['colSWPerFloor']:.0f} kN per floor", y)
y = line("one floor", f"{R['floorService']:.0f} kN", y, bold=True)
y = line(f"ten floors (x {R['floors']})", f"{R['totalService']:.0f} kN", y, bold=True)
y -= 0.008
ax.text(0.07, y, "Not in it: partitions (the 2.80 of the 7.80 dead is finishes and partitions), wall loads\n"
                 "(his plan has two 2.59 m wall lines at the stair well - under 1 per cent), soil overburden,\n"
                 "and any frame moment. Plate-only, without beam and column self weight, is 2,899 kN a floor.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")
y -= 0.050

y = head("2  Bearing: does a raft fit", y)
y = line(f"raft = the column extents, {R['raftW']:.2f} x {R['raftL']:.2f} m", f"{R['raftArea']:.1f} m2", y)
y = line("average pressure = total / area", f"{R['pressure']:.1f} kPa", y)
y = line(f"allowable, his number", f"{R['qAllow']:.1f} kPa", y)
y = line("utilisation of the allowable", f"{R['pressure']/R['qAllow']*100:.0f} %", y, bold=True, color="#0b6e0b")
y -= 0.006
ax.text(0.07, y, f"Isolated footings would need {R['totalService']/R['qAllow']:.1f} m2 of the {R['footprint']:.1f} m2 footprint\n"
                 f"({R['totalService']/R['qAllow']/R['footprint']*100:.0f} %) and would merge into each other. The raft is the plan.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")
y -= 0.048

y = head("3  Is the pressure uniform enough to treat it as rigid", y)
y = line(f"centre of load {R['loadCx']:.2f}, {R['loadCy']:.2f} against centre of area {R['areaCx']:.2f}, {R['areaCy']:.2f}",
         f"ecc {R['eccX']:+.2f}, {R['eccY']:+.2f} m", y)
y = line("kern of the raft", f"{R['kernX']:.2f}, {R['kernY']:.2f} m", y)
y = line("edge pressures, linear distribution", f"{R['pMax']:.1f} .. {R['pMin']:.1f} kPa", y, bold=True)
y -= 0.006
ax.text(0.07, y, f"The load centre sits inside the kern, so the whole raft stays in compression. The worst edge is\n"
                 f"{R['pMax']:.1f} kPa against {R['qAllow']:.1f} allowed - {R['pMax']/R['qAllow']*100:.0f} % - while the average is only "
                 f"{R['pressure']/R['qAllow']*100:.0f} %. The edge is what governs, not the average.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")
y -= 0.046

y = head("4  Thickness: what governs", y)
y = line(f"punching at the worst column C31, {R['worstColumn']['section']}", f"{R['worstColumn']['factored']:.0f} kN factored", y)
y = line("  its service load, tributary x 2.15 to carry the whole floor", f"{R['worstColumn']['serviceScaled']:.0f} kN", y)
y = line("  punching capacity 0.16 sqrt(fcu/1.5) x perimeter x d", f"{R['punchCap']:.0f} kN", y)
y = line("  depth that passes", f"d = {R['punchD']*1000:.0f} mm", y)
y = line("thickness, d + 50 cover", f"h = {R['h']*1000:.0f} mm", y, bold=True)
y = line(f"edge cantilever past the columns {R['edgeMin']:.2f} m gives", f"{R['mEdge']:.1f} kNm/m - not governing", y)
y -= 0.006
ax.text(0.07, y, "Punching governs the thickness. The edge cantilever is 150 mm, so the edge moment is nothing.\n"
                 "No thickness is recommended here beyond this one: it is the depth that satisfies punching at C31.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")
y -= 0.042

y = head("5  Steel, and the method it comes from", y)
y = line(f"strip method, the widest bay {R['bigSpan']:.2f} m, uniform pressure", f"M = {R['mStrip']:.1f} kNm/m", y)
y = line("  at d above, z = 0.9 d", f"As = {R['asStrip']:.0f} mm2/m", y, bold=True)
y -= 0.006
ax.text(0.07, y, "This is a strip on a rigid raft, not a soil-structure interaction. A soil-spring analysis is\n"
                 "not what this is and I have not done one: it needs a subgrade modulus he has not given and a\n"
                 "mesh, and a number from a coarse version of it would look like interaction and would not be.\n"
                 "Bars are not chosen here.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")
y -= 0.050

y = head("6  What he can check against his own drawing", y)
y = line("raft area against the footprint", f"{R['raftArea']:.1f} of {R['footprint']:.1f} m2", y)
y = line("projection needed beyond the columns", f"none: {R['edgeMin']:.2f} m already there", y)
y = line("area the bearing alone needs", f"{R['totalService']/R['qAllow']:.1f} m2", y)
y -= 0.006
ax.text(0.07, y, "The raft needs no projection: at 298.4 m2 it already exceeds the 228.9 m2 the bearing alone\n"
                 "asks for, and the edge pressure check above is what decides the rest.",
        fontsize=7.8, ha="left", va="top", linespacing=1.5, color="#333333")

fig.savefig(os.path.join(OUT, "raft_sheet.png"), dpi=150, facecolor="white")
print("saved")
