import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""Raft reinforcement by the Direct Design Method for a flat plate, named as such.

The raft is treated as a flat plate on columns - the standard Egyptian practice for
a raft of this size - and the panel moments come from DDM: M0 = w L2 Ln^2 / 8 per
panel, 65 per cent negative over the column line and 35 per cent positive in the
span, each split 75 per cent to the column strip and 25 per cent to the middle
strip. It is NOT an elastic-support (Winkler) analysis: that needs a subgrade
modulus nobody has measured and a plate solver, and a number from a coarse one
would look like soil-structure interaction without being it.
"""
import json, math
import numpy as np

D = json.load(open(os.path.join(DOCS, "raft_columns.json")))
R = D["raft"]
cols = D["columns"]
x0, x1 = D["colMinX"], D["colMaxX"]
y0, y1 = D["colMinY"], D["colMaxY"]
w = R["pressure"]          # kN/m2
h = R["h"]                 # m
d = R["punchD"]            # m
import os as _os, sys as _sys
_sys.path.insert(0, _os.path.dirname(_os.path.abspath(__file__)))
from basis import FCU as fcu, FY as fy   # one basis for the whole group: B500, 500/1.15
cover = 0.05

def runs(coords, tol=0.9):
    out = []
    for c in sorted(coords):
        if not out or c - out[-1][-1] > tol:
            out.append([c])
        else:
            out[-1].append(c)
    return [sum(g) / len(g) for g in out]

xl = runs([c["cx"] for c in cols]); yl = runs([c["cy"] for c in cols])
print("x lines", [round(v,2) for v in xl])
print("y lines", [round(v,2) for v in yl])

# clear spans between column lines (column size taken off each end)
def size_at(cx, cy):
    for c in cols:
        if abs(c["cx"]-cx) < 1e-6 and abs(c["cy"]-cy) < 1e-6:
            return max(c["w"], c["h"])
    return 0.5

panels = []
for i in range(len(xl)-1):
    for j in range(len(yl)-1):
        Lx = xl[i+1]-xl[i]; Ly = yl[j+1]-yl[j]
        Lnx = Lx - size_at(xl[i], (yl[j]+yl[j+1])/2)/2 - size_at(xl[i+1], (yl[j]+yl[j+1])/2)/2
        Lny = Ly - size_at((xl[i]+xl[i+1])/2, yl[j])/2 - size_at((xl[i]+xl[i+1])/2, yl[j+1])/2
        Lnx, Lny = max(Lnx, 0.5), max(Lny, 0.5)
        # the panel moment uses the longer clear span; the short direction takes
        # the same total moment over its own width (DDM, two-way)
        M0x = w * Ly * Lnx**2 / 8
        M0y = w * Lx * Lny**2 / 8
        panels.append({"i": i, "j": j, "x": (xl[i]+xl[i+1])/2, "y": (yl[j]+yl[j+1])/2,
                       "Lx": Lx, "Ly": Ly, "Lnx": Lnx, "Lny": Lny,
                       "M0x": M0x, "M0y": M0y})

AS_MIN = 0.0015 * 1000 * h * 1000  # 0.15% of the gross section, per metre

def steel(M, d_m):
    """As per metre for a moment in kNm/m, z = 0.9 d, fy 435 (B500), and never less
    than the 0.15 per cent minimum - the rule, the clause is not verified."""
    z = 0.9 * d_m
    a = M * 1e6 / (0.87 * fy * z * 1000) if M > 0 else 0.0
    return max(a, AS_MIN)

# per metre: the panel moment is a total across the transverse width
M0x_max = max(p["M0x"] / p["Ly"] for p in panels)
M0y_max = max(p["M0y"] / p["Lx"] for p in panels)
neg_x = 0.65 * M0x_max; pos_x = 0.35 * M0x_max
neg_y = 0.65 * M0y_max; pos_y = 0.35 * M0y_max
col_neg_x, mid_neg_x = 0.75*neg_x, 0.25*neg_x
col_pos_x, mid_pos_x = 0.60*pos_x, 0.40*pos_x
col_neg_y, mid_neg_y = 0.75*neg_y, 0.25*neg_y
col_pos_y, mid_pos_y = 0.60*pos_y, 0.40*pos_y

out = {"panels": panels, "w": w, "h": h, "d": d,
       "M0xMax": M0x_max, "M0yMax": M0y_max,
       "negX": neg_x, "posX": pos_x, "negY": neg_y, "posY": pos_y,
       "groups": [
         {"mark": "R1", "use": "bottom mesh, both ways", "M": mid_pos_x, "M2": mid_pos_y,
          "As": max(steel(mid_pos_x, d), steel(mid_pos_y, d))},
         {"mark": "R2", "use": "top mesh, both ways", "M": mid_neg_x, "M2": mid_neg_y,
          "As": max(steel(mid_neg_x, d), steel(mid_neg_y, d))},
         {"mark": "R3", "use": "additional bottom, column strip", "M": col_pos_x, "M2": col_pos_y,
          "As": max(steel(col_pos_x, d), steel(col_pos_y, d))},
         {"mark": "R4", "use": "additional top, column strip over columns", "M": col_neg_x, "M2": col_neg_y,
          "As": max(steel(col_neg_x, d), steel(col_neg_y, d))},
       ]}
json.dump(out, open(os.path.join(DOCS, "raft_ddm.json"), "w"), indent=1)
print("panels %d" % len(panels))
print("M0x max %.1f kNm/m, M0y max %.1f kNm/m" % (M0x_max, M0y_max))
print("neg x %.1f pos x %.1f | neg y %.1f pos y %.1f kNm/m" % (neg_x, pos_x, neg_y, pos_y))
for g in out["groups"]:
    print("  %s %-42s M %6.1f  As %5.0f mm2/m" % (g["mark"], g["use"], g["M"], g["As"]))
