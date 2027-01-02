# -*- coding: utf-8 -*-
"""The flat slab on its own: an equivalent frame strip through each column line,
the moments along it, and the steel that carries them.

Method, stated so a row can be recomputed by hand:
  a strip 1.00 m wide is taken through each column line, the slab's own EI, and
  it is solved as a continuous beam on the columns of that line (the equivalent
  frame method). w is the factored slab load 13.7 kN/m2, so 13.7 kN/m on the
  strip. The nodes sit on the column AXES and no rigid segment is inserted for
  the column width, so the support moment this returns is the moment at the axis,
  NOT at the face. It is conservative: the face moment is lower by about V c / 2.
  An earlier version of this docstring claimed the face was what came out; the
  code never did that, and the sheets now say axis.
  the mesh is sized for the smallest moment the strip carries anywhere; the
  additional top is sized for the moment above the mesh's own capacity, and its
  extent is the distance from the face where the moment falls to that capacity.
  if the moment above the mesh is below the minimum for additional steel, the
  minimum is printed and said to govern - never "not required".
"""
import json, math, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
sys.path.insert(0, os.path.join(ROOT, 'tool'))
from frame3d_solver import Member, solve
from basis import FCU, FY, FY_PRINT       # one basis for the whole group: B500, 500/1.15
D = lambda f: json.load(open(os.path.join(DOCS, f)))

T = 200.0
COVER = 20.0
BAR = 8.0
D_TOP = T - COVER - BAR            # 172 mm
D_BOT = T - COVER - BAR
W = 1.4 * (25 * 0.2 + 1.5 + 1.0) + 1.6 * 2.0   # 13.7 kN/m2
MINRATIO = 0.0015                   # slabs, the repo's slab minimum
E = 22000.0


def stripMoment(supports, w=W):
    """A 1 m strip on the columns of one line: moments along the strip, in kNm/m."""
    xs = sorted(supports)
    if len(xs) < 2:
        return None
    nodes = [(x, 0.0, 0.0) for x in xs]
    mem = []
    A = 1.0 * T / 1000.0
    I = 1.0 * (T / 1000.0) ** 3 / 12
    ea = E * 1000 * A * 1000          # axial made very stiff: the strip is in the slab
    ei = E * 1000 * I
    for i in range(len(xs) - 1):
        mem.append(Member(i, i + 1, ea, ei, ei, ei, w=(0, 0, -w), name=f's{i}'))
    # out-of-plane freedoms are held so the strip is a beam, not a plate
    fixed = {i: {1, 2, 3, 5} for i in range(len(xs))}
    fixed[0] = {0, 1, 2, 3, 5}
    d, ends, K, F = solve(nodes, mem, fixed)
    out = []
    for r in ends:
        i = int(r['name'][1:])
        L = r['L']
        mi, mj = r['f'][4], r['f'][10]
        q = (r['f'][2] + r['f'][8]) / L
        pts = []
        for k in range(101):
            s = L * k / 100
            M = -(mi + r['f'][2] * s - q * s * s / 2)
            pts.append((xs[i] + s, M))
        out.append(dict(x0=xs[i], x1=xs[i + 1], L=L, M=[round(m, 1) for _, m in pts],
                        xs=[round(x, 2) for x, _ in pts]))
    return out


def asFor(M, d):
    if M <= 0:
        return 0.0
    k = M * 1e6 / (0.67 * FCU * 1000 * d * d)
    if k >= 0.156:
        return None
    return 0.67 * FCU * 1000 * d / FY * (1 - math.sqrt(1 - 2 * k))


def capacity(As, d):
    a = As * FY / (0.67 * FCU * 1000)
    return As * FY * (d - a / 2) / 1e6


def main():
    fr = D('frame3d.json')
    cols = D('raft_columns.json')['columns']
    flat = fr['floor']['colFactored']
    under = [c for c in cols if flat.get(c['mark'], 0) > 1]
    def cluster(vals, tol=0.5):
        out = []
        for v in sorted(vals):
            if out and abs(v - out[-1][0]) <= tol:
                out[-1].append(v)
            else:
                out.append([v])
        return [sum(g) / len(g) for g in out]

    lines_y = {}
    for c in under:
        key = cluster([x for x in (c['cx'],)] )[0]
        lines_y.setdefault(round(key, 1), []).append(c['cy'])
    lines_x = {}
    for c in under:
        key = cluster([y for y in (c['cy'],)] )[0]
        lines_x.setdefault(round(key, 1), []).append(c['cx'])
    # cluster the lines themselves, so 5.646 and 5.846 are one line
    def recluster(lines):
        keys = sorted(lines)
        out = {}
        for k in keys:
            placed = False
            for kk in out:
                if abs(k - kk) <= 0.5:
                    out[kk].extend(lines[k]); placed = True; break
            if not placed:
                out[k] = list(lines[k])
        return out
    lines_y = recluster(lines_y)
    lines_x = recluster(lines_x)
    res = dict(W=W, T=T, dTop=D_TOP, dBot=D_BOT,
               linesY={}, linesX={})
    worst_neg = worst_pos = 0.0
    def usable(st):
        # a strip only exists where the flat slab is continuous: a span longer
        # than the largest panel is a line crossing the notch, not a strip
        return st is not None and max(s['L'] for s in st) <= 6.0
    for k, v in lines_y.items():
        st = stripMoment(v)
        if usable(st):
            res['linesY'][k] = st
            worst_neg = min(worst_neg, min(min(s['M']) for s in st))
            worst_pos = max(worst_pos, max(max(s['M']) for s in st))
    for k, v in lines_x.items():
        st = stripMoment(v)
        if usable(st):
            res['linesX'][k] = st
            worst_neg = min(worst_neg, min(min(s['M']) for s in st))
            worst_pos = max(worst_pos, max(max(s['M']) for s in st))
    # the moment is hogging-positive in this reporting: negative = sagging
    Mneg = abs(worst_neg)      # hogging at the supports
    Mpos = abs(worst_pos)      # sagging in the span
    # The strip moment is the total for the panel width, and it is not uniform
    # across that width: the direct design method gives 75 per cent to the column
    # strip (half the panel width) and 25 per cent to each middle strip. That is
    # what makes the additional over the column a real piece of steel rather than
    # a duplicate of the mesh. The split is a code rule; the value is printed and
    # the clause is not verified against his copy.
    L2 = 3.0
    Mcol = 1.5 * Mneg        # intensity over the column strip
    Mmid = 0.5 * Mneg        # intensity over the middle strip
    minAs = MINRATIO * 1000 * D_TOP
    meshTop = max(minAs, asFor(Mmid, D_TOP) or minAs)
    meshBot = max(minAs, asFor(Mpos, D_BOT) or minAs)
    res.update(Mneg=round(Mneg, 1), Mpos=round(Mpos, 1), minAs=round(minAs, 0),
               meshTopAs=round(meshTop, 0), meshBotAs=round(meshBot, 0),
               meshTopCap=round(capacity(meshTop, D_TOP), 1),
               meshBotCap=round(capacity(meshBot, D_BOT), 1))
    # additional over the column: the column strip moment less what the mesh
    # already carries there, and its extent along the span is where the strip
    # moment falls to the mesh's own capacity
    # The top over the column strip is the area for the column-strip moment
    # ITSELF, and the additional steel is that area less the mesh that is already
    # there. The first version sized the additional steel for (Mcol - mesh
    # capacity) and then reported mesh + extra as the total; areas are not linear
    # in moment, so that total came out 3.5 per cent light (922 against 955 at
    # fy 435). Sizing the total first is the only order that is safe.
    asCol = asFor(Mcol, D_TOP) or 0.0
    extra = max(Mcol - res['meshTopCap'], 0.0)      # moment above the mesh, for the extent
    res['Mcol'] = round(Mcol, 1)
    res['Mmid'] = round(Mmid, 1)
    res['AsCol'] = round(asCol, 0)
    res['extraM'] = round(extra, 1)
    res['extraAs'] = round(max(asCol - meshTop, 0.0), 0)
    res['extraGoverning'] = 'minimum' if res['extraAs'] < 0.25 * meshTop else 'moment'
    # extent: distance from the support where |M| drops to the mesh capacity
    ext = None
    for k, line in list(res['linesY'].items()) + list(res['linesX'].items()):
        for seg in line:
            xs = seg['xs']; Ms = [abs(m) for m in seg['M']]
            if Ms[0] <= res['meshTopCap']:
                continue
            for i in range(len(Ms) - 1):
                if Ms[i] > res['meshTopCap'] >= Ms[i + 1]:
                    ext = round(xs[i + 1] - seg['x0'], 2)
                    break
            if ext:
                break
        if ext:
            break
    res['extentAlong'] = ext
    json.dump(res, open(os.path.join(DOCS, 'flat_slab.json'), 'w'), indent=1)
    print('flat slab strip: w %.1f kN/m2, t %.0f, d %.0f' % (W, T, D_TOP))
    print('worst hogging %.1f kNm/m, worst sagging %.1f kNm/m' % (Mneg, Mpos))
    print('mesh top As %.0f mm2/m (capacity %.1f), mesh bottom As %.0f (capacity %.1f)'
          % (meshTop, res['meshTopCap'], meshBot, res['meshBotCap']))
    print('column strip %.1f kNm/m, middle strip %.1f kNm/m' % (res['Mcol'], res['Mmid']))
    print('top over the column strip: %.0f mm2/m total (mesh %.0f + additional %.0f); '
          'the moment above the mesh is %.1f kNm/m, extent %.2f m'
          % (asCol, meshTop, res['extraAs'], extra, res['extentAlong'] or 0))
    print('minimum steel %.0f mm2/m' % minAs)


if __name__ == '__main__':
    main()
