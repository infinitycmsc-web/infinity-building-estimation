# -*- coding: utf-8 -*-
"""The raft's column loads, taken from the frame's own service base reactions.

Before this, the raft file carried a tributary approximation scaled to a total
that was computed twice and disagreed with itself (34,507.5 kN in one field and
35,916 kN in another). The frame already gives every column's service base
reaction, so the raft takes those instead, and the pressure follows from the
sum. C30 and C31 are dropped: they are slab polylines on 0s12, not columns.
"""
import json, math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
PHANTOM = {'C30', 'C31'}

d = D('raft_columns.json')
svc = D('frame3d_service.json')
R = d['raft']
base = svc['baseReactions']
shaft = svc['model']['shaft']
shaftN = sum(r['f'][0] for r in [] ) if False else None
# the shaft's own service base reaction: total applied less the column bases
shaftN = svc['equilibrium']['applied'] - sum(base.values())

cols = [c for c in d['columns'] if c['mark'] not in PHANTOM]
missing = [c['mark'] for c in cols if c['mark'] not in base]
assert not missing, missing
for c in cols:
    c['nService'] = round(base[c['mark']], 1)

P = sum(c['nService'] for c in cols) + shaftN
area = R['raftArea']
press = P / area

# load centroid, with the shaft as one more point load
pts = [(c['cx'], c['cy'], c['nService']) for c in cols] + [(shaft['x'], shaft['y'], shaftN)]
lcx = sum(x * n for x, y, n in pts) / P
lcy = sum(y * n for x, y, n in pts) / P
ex, ey = lcx - R['areaCx'], lcy - R['areaCy']
kernX, kernY = R['kernX'], R['kernY']
pMax = press * (1 + abs(ex) / kernX + abs(ey) / kernY)
pMin = press * (1 - abs(ex) / kernX - abs(ey) / kernY)

worst = max(cols, key=lambda c: c['nService'])
b, t = worst['w'] * 1000, worst['h'] * 1000
from ecp203 import FCU, GAMMA_C as GAMMA, punch_stress
QCU = punch_stress(FCU, GAMMA)
dd = R['h'] * 1000 - 66            # cover 50 plus a T16 bar
capW = QCU * 2 * ((b + dd) + (t + dd)) * dd / 1000.0
fact = {r['mark']: max(r['ni'], r['nj']) for r in D('frame3d.json')['columnForces'] if r['level'] == 0}

R.update(dict(loadCx=lcx, loadCy=lcy, eccX=ex, eccY=ey, totalService=round(P, 1),
              pressure=round(press, 2), pMax=round(pMax, 2), pMin=round(pMin, 2),
              utilisation=round(press * (1 + abs(ex) / kernX + abs(ey) / kernY) / R['qAllow'], 4),
              shaftService=round(shaftN, 1),
              worstColumn=dict(mark=worst['mark'], section=worst['section'],
                               serviceScaled=worst['nService'],
                               factored=round(fact[worst['mark']], 1)),
              punchCap=round(capW, 1),
              punchRatio=round(fact[worst['mark']] / capW, 3),
              source='frame service base reactions, frame3d_service.json'))
for k in ('scale', 'tribSum', 'slabLivePerFloor', 'beamSWPerFloor', 'colSWPerFloor', 'floorService'):
    R.pop(k, None)
d['columns'] = cols
json.dump(d, open(os.path.join(DOCS, 'raft_columns.json'), 'w'), indent=1)
print(f'{len(cols)} columns, service total {P:.1f} kN over {area:.1f} m2')
print(f'pressure {press:.2f} kPa, pMax {pMax:.1f} pMin {pMin:.1f} against {R["qAllow"]} allowed')
print(f'worst {worst["mark"]} {worst["section"]} {worst["nService"]:.0f} kN service, '
      f'{fact[worst["mark"]]:.0f} factored against a punching cap of {capW:.0f} kN at d {dd:.0f} mm '
      f'= {fact[worst["mark"]]/capW:.3f}')
print('top:', [(c['mark'], round(c['nService'])) for c in sorted(cols, key=lambda c: -c['nService'])[:6]])
