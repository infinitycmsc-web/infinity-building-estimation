# -*- coding: utf-8 -*-
"""The one-way slabs on 0s12 and 0s14, and their bars.

Every panel is the rectangle between four beams. The short side is the span and
the long side carries the distribution steel - one-way on the short span, which
is what a 120 or 140 mm slab between beams 2 to 4 m apart does. The span is
taken centre to centre of the bounding beams, so it is on the long side of the
truth by half a beam width at each end. Loads are the frame's own constants:
24t + 1.50 finishes + 1.00 partitions, live 2.00, 1.4G + 1.6Q.
"""
import json, math, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
CONC, FIN, PART, LIVE = 24.0, 1.50, 1.00, 2.00
GG, GQ = 1.4, 1.6
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from basis import FCU, FY, FY_PRINT      # one basis for the whole group: B500, 500/1.15
COVER, BAR = 20.0, 10.0
VC = 0.16 * math.sqrt(FCU)

def pick(As):
    """T10 at the widest spacing that still carries As, 200 mm at most."""
    for s in range(200, 49, -25):
        a = 78.5 * 1000.0 / s
        if a >= As:
            return s, a
    return 50, 78.5 * 1000.0 / 50

geo = D('plan_geometry.json')
FLAT = [s['pts'] for s in geo['slabs'] if s['layer'] == '0s20']

def inPoly(x, y, poly):
    inside = False
    for i in range(len(poly)):
        x1, y1 = poly[i]; x2, y2 = poly[(i + 1) % len(poly)]
        if (y1 > y) != (y2 > y):
            if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                inside = not inside
    return inside

panels = []
for s in geo['slabs']:
    if s['layer'] not in ('0s12', '0s14'):
        continue
    xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
    Lx, Ly = max(xs) - min(xs), max(ys) - min(ys)
    if Lx < 0.6 or Ly < 0.6:
        continue
    if any(inPoly((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, p) for p in FLAT):
        continue                      # that area is the 0s20 flat slab, on its own sheet
    t = s['thickness']
    L = min(Lx, Ly)
    dead = CONC * t + FIN + PART
    wu = GG * dead + GQ * LIVE
    M = wu * L ** 2 / 8.0
    d = t * 1000 - COVER - BAR
    As = M * 1e6 / (0.87 * FY * d)
    Asmin = 0.0015 * 1000 * t * 1000
    Asr = max(As, Asmin)
    sp, Asp = pick(Asr)
    v = wu * L / 2 / (1000 * d) * 1000     # N/mm2 on a 1 m strip, d mm
    panels.append(dict(x=min(xs), y=min(ys), Lx=Lx, Ly=Ly, t=t, L=L, wu=wu, M=M,
                       As=As, Asmin=Asmin, Asr=Asr, s=sp, Asp=Asp, v=v,
                       governs=('moment' if As > Asmin else 'minimum'), area=Lx * Ly))

types = {}
for p in panels:
    types.setdefault((p['t'], p['s']), []).append(p)
order = sorted(types, key=lambda k: (-k[0], k[1]))
marks = {k: f'S{i+1}' for i, k in enumerate(order)}
for k, ps in types.items():
    for p in ps:
        p['mark'] = marks[k]

out = dict(constants=dict(conc=CONC, fin=FIN, part=PART, live=LIVE, gg=GG, gq=GQ, fy=FY, fcu=FCU,
                          cover=COVER, bar=BAR, vc=round(VC, 3)),
           types=[dict(mark=marks[k], t=k[0], spacing=k[1], n=len(types[k]),
                       maxL=max(p['L'] for p in types[k]),
                       maxM=max(p['M'] for p in types[k]),
                       Asreq=max(p['Asr'] for p in types[k]),
                       Asprov=types[k][0]['Asp'],
                       governs=max(p['governs'] for p in types[k]))
                  for k in order],
           panels=[{k: (round(v, 3) if isinstance(v, float) else v) for k, v in p.items()} for p in panels])
json.dump(out, open(os.path.join(DOCS, 'slab_design.json'), 'w'), indent=1)
print(f'{len(panels)} panels, {len(types)} types')
for k in order:
    ps = types[k]
    print(f'  {marks[k]}  {k[0]*1000:.0f} mm  T10@{k[1]}  {len(ps)} panels  '
          f'L up to {max(p["L"] for p in ps):.2f} m  M up to {max(p["M"] for p in ps):.1f} kNm/m  '
          f'As {max(p["Asr"] for p in ps):.0f} req / {ps[0]["Asp"]:.0f} prov  '
          f'{max(p["governs"] for p in ps)}  v {max(p["v"] for p in ps):.2f} vs {VC:.2f}')
print('area', round(sum(p['area'] for p in panels), 1), 'm2')
