# -*- coding: utf-8 -*-
"""Punching at the flat slab columns, and what each fix buys.

Capacity uses the repo's own form: q = 0.16 sqrt(fcu/1.5) = 0.653 N/mm2 on the
perimeter at d/2 from the column face.

THE DEMAND IS ONE FLOOR, NOT THE FLOORS ABOVE. Punching at a slab-column joint is
the load that slab transfers into the column. The axial a column accumulates
over the storeys above it passes down the column, not through this slab, and it
is a column or footing question. This file used to multiply the per-floor load
by FLOORS_ABOVE = 1                # one floor: the slab transfers its own load, not the storeys above, which made every ratio about ten times too big and produced
"every column fails at 200 mm, worst 5.52" - a number that was wrong and was
reported before it was caught. The per-floor value is now used as it is.
"""
import json, math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
from ecp203 import FCU, GAMMA_C as GAMMA, punch_stress
QCU = punch_stress(FCU, GAMMA)               # 0.653 N/mm2, from tool/ecp203.py
FLOORS_ABOVE = 1                # one floor: the slab transfers its own load, not the storeys above
F2F = 2.80
COVER, BAR = 20.0, 8.0


def perim(b, t, d):
    return 2 * ((b + d) + (t + d))            # mm, at d/2 from the face


def cap(b, t, d):
    return QCU * perim(b, t, d) * d / 1000.0  # kN


def dFor(b, t, N):
    lo, hi = 20.0, 1200.0
    for _ in range(80):
        mid = (lo + hi) / 2
        if cap(b, t, mid) < N:
            lo = mid
        else:
            hi = mid
    return hi


def main():
    fr = D('frame3d.json')
    cols = D('raft_columns.json')['columns']
    colBy = {c['mark']: c for c in cols}
    flat = fr['floor']['colFactored']
    rows = []
    for m, perFloor in sorted(flat.items(), key=lambda kv: -kv[1]):
        if perFloor < 1:
            continue
        N = perFloor                 # one floor's load, see the note at the top
        c = colBy[m]
        b, t = c['w'] * 1000, c['h'] * 1000
        d225 = 225 - COVER - BAR
        rows.append(dict(mark=m, section=c['section'], perFloor=round(perFloor, 1),
                         N=round(N), d225=d225, cap225=round(cap(b, t, d225)),
                         ratio225=round(N / cap(b, t, d225), 2),
                         dNeeded=round(dFor(b, t, N)),
                         # options
                         drop200=dict(h=225 + 200, d=225 + 200 - COVER - BAR),
                         drop275=dict(h=500, d=500 - COVER - BAR),
                         capital=dict(plus=600, b=b + 1200, t=t + 1200),
                         shear=round(max(N - cap(b, t, d225), 0), 0)))
    for r in rows:
        b = colBy[r['mark']]['w'] * 1000
        t = colBy[r['mark']]['h'] * 1000
        r['drop200']['cap'] = round(cap(b, t, r['drop200']['d']))
        r['drop275']['cap'] = round(cap(b, t, r['drop275']['d']))
        r['capital']['cap'] = round(cap(r['capital']['b'], r['capital']['t'], r['d225']))
        r['drop200']['ratio'] = round(r['N'] / r['drop200']['cap'], 2)
        r['drop275']['ratio'] = round(r['N'] / r['drop275']['cap'], 2)
        r['capital']['ratio'] = round(r['N'] / r['capital']['cap'], 2)
        r['clear200'] = round(F2F - r['drop200']['h'] / 1000, 2)
        r['clear275'] = round(F2F - r['drop275']['h'] / 1000, 2)
    json.dump(dict(qcu=round(QCU, 3), floorsAbove=FLOORS_ABOVE, rows=rows),
              open(os.path.join(DOCS, 'flat_punching.json'), 'w'), indent=1)
    print(f'q_cu {QCU:.3f} N/mm2, {FLOORS_ABOVE} floors above the first floor slab')
    print(f'{"col":5s} {"section":10s} {"N kN":>6s} {"d225":>5s} {"cap":>5s} {"ratio":>5s} '
          f'{"d need":>6s} {"drop200":>8s} {"drop500":>8s} {"capital+600":>11s}')
    for r in rows:
        print(f'{r["mark"]:5s} {r["section"]:10s} {r["N"]:6d} {r["d225"]:5.0f} {r["cap225"]:5.0f} '
              f'{r["ratio225"]:5.2f} {r["dNeeded"]:6.0f} {r["drop200"]["cap"]:8.0f} '
              f'{r["drop275"]["cap"]:8.0f} {r["capital"]["cap"]:11.0f}')
    w = rows[0]
    print('\nworst column', w['mark'], w['section'])
    print('  as 225: cap %d kN vs %d kN demand = %.2f' % (w['cap225'], w['N'], w['ratio225']))
    print('  drop 200 (h 425, clear %.2f m): cap %d, ratio %.2f' % (w['clear200'], w['drop200']['cap'], w['drop200']['ratio']))
    print('  drop to h 500 (clear %.2f m): cap %d, ratio %.2f' % (w['clear275'], w['drop275']['cap'], w['drop275']['ratio']))
    print('  capital +600 each side (h 225): cap %d, ratio %.2f' % (w['capital']['cap'], w['capital']['ratio']))
    print('  shear reinforcement must carry %.0f kN of the %.0f' % (w['shear'], w['N']))


if __name__ == '__main__':
    main()
