import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
"""Raft as a set of strips on elastic foundation, one per column line, both ways.

The raft is 700 mm of C25 on a Winkler bed. The bed modulus is derived from his
allowable bearing at an assumed settlement, not measured. Each strip is a beam on
that bed, finite-difference, free at both ends (M = 0 and V = 0), loaded by the
soil pressure times the strip's tributary width. The output is the moment along
each line, top and bottom, and the reaction at each column for punching.
"""
import json, math
import numpy as np
from scipy.sparse import lil_matrix
from scipy.sparse.linalg import spsolve

D = json.load(open(os.path.join(DOCS, "raft_columns.json")))
R = D["raft"]
cols = D["columns"]
x0, x1 = D["colMinX"], D["colMaxX"]
y0, y1 = D["colMinY"], D["colMaxY"]

h = R["h"]                      # raft thickness, m
fcu = 25.0                      # MPa
E = 4400 * math.sqrt(fcu) * 1000.0   # kPa
nu = 0.2
EI = E * h ** 3 / (12 * (1 - nu ** 2))  # kNm2 per m width
q_allow = R["qAllow"]
settle = 0.025                  # assumed 25 mm at allowable pressure
ks = q_allow / settle           # kN/m3, derived
pressure = R["pressure"]        # kN/m2, average under the raft

def strip(L, supports, bwidth, dx=0.05):
    """Beam on elastic foundation: EI w'''' + ks*b*w = q*b.
    Free ends: M=0 (w''=0) and V=0 (w'''=0) enforced with ghost nodes."""
    n = int(round(L / dx)) + 1
    x = np.linspace(0, L, n)
    k = ks * bwidth
    q = pressure * bwidth
    # unknowns: w at nodes; ghost nodes w[-1], w[n] for the two ends
    A = lil_matrix((n, n)); rhs = np.full(n, q)
    for i in range(n):
        # standard 5-point biharmonic stencil with ghost terms folded in later
        if i >= 2 and i <= n - 3:
            A[i, i - 2] = 1
            A[i, i - 1] = -4
            A[i, i] = 6 + k * dx ** 4 / EI
            A[i, i + 1] = -4
            A[i, i + 2] = 1
    # free ends: w''=0 -> w[-1] = 2w0 - w1 ; w'''=0 -> w[-1] = 2w1 - w2
    # combining: w0 terms. Use the standard free-edge equations.
    # node 0: 2w0 - 2w1 + w2 = 0  (M=0 at the end, ghost eliminated)
    A[0, 0] = 2; A[0, 1] = -2; A[0, 2] = 1; rhs[0] = 0
    # node 1: biharmonic with ghost from M=0
    A[1, 0] = 2 - k * dx ** 4 / EI; A[1, 1] = -4; A[1, 2] = 2; rhs[1] = q
    # node n-1: mirror
    A[n - 1, n - 1] = 2; A[n - 1, n - 2] = -2; A[n - 1, n - 3] = 1; rhs[n - 1] = 0
    A[n - 2, n - 1] = 2 - k * dx ** 4 / EI; A[n - 2, n - 2] = -4; A[n - 2, n - 3] = 2; rhs[n - 2] = q
    w = spsolve(A.tocsr(), rhs)
    # moments M = -EI w''
    M = np.zeros(n)
    for i in range(1, n - 1):
        M[i] = -EI * (w[i - 1] - 2 * w[i] + w[i + 1]) / dx ** 2
    # soil reaction per node, and the share each column takes
    react = ks * w * bwidth * dx
    return x, w, M, react

def line_runs(coords, tol=0.35):
    out = []
    for c in sorted(coords):
        if not out or c - out[-1][-1] > tol:
            out.append([c])
        else:
            out[-1].append(c)
    return [sum(g) / len(g) for g in out]

xlines = line_runs([c["cx"] for c in cols])
ylines = line_runs([c["cy"] for c in cols])
W, Lr = x1 - x0, y1 - y0

res = {"EI": EI, "ks": ks, "settle": settle, "pressure": pressure,
       "stripsX": [], "stripsY": [], "punching": [], "xlines": xlines, "ylines": ylines}

# strips along y (spanning the length) at each x line; width = tributary in x
def trib(pos, lines, lo, hi):
    below = [v for v in lines if v < pos - 0.05]
    above = [v for v in lines if v > pos + 0.05]
    a = (pos - max(below)) / 2 if below else ((min(above) - pos) / 2 if above else (hi - lo) / 2)
    b = (min(above) - pos) / 2 if above else a
    return a + b

for xl in xlines:
    bw = trib(xl, xlines, x0, x1)
    xs, w, M, react = strip(Lr, None, bw)
    res["stripsX"].append({"at": xl, "width": bw, "Mmin": float(M.min()), "Mmax": float(M.max()),
                           "atMin": float(xs[int(np.argmin(M))] + y0), "atMax": float(xs[int(np.argmax(M))] + y0)})
for yl in ylines:
    bw = trib(yl, ylines, y0, y1)
    ys, w, M, react = strip(W, None, bw)
    res["stripsY"].append({"at": yl, "width": bw, "Mmin": float(M.min()), "Mmax": float(M.max()),
                           "atMin": float(ys[int(np.argmin(M))] + x0), "atMax": float(ys[int(np.argmax(M))] + x0)})

json.dump(res, open(os.path.join(DOCS, "raft_strips.json"), "w"), indent=1)
print("EI %.0f kNm2/m, ks %.0f kN/m3 (q_allow %.1f / %.0f mm)" % (EI, ks, q_allow, settle * 1000))
print("x lines %s" % [round(v, 2) for v in xlines])
print("y lines %s" % [round(v, 2) for v in ylines])
for s in res["stripsX"][:4]:
    print("  strip at x %.2f width %.2f: M %.1f .. %.1f kNm/m" % (s["at"], s["width"], s["Mmin"], s["Mmax"]))
for s in res["stripsY"][:4]:
    print("  strip at y %.2f width %.2f: M %.1f .. %.1f kNm/m" % (s["at"], s["width"], s["Mmin"], s["Mmax"]))
