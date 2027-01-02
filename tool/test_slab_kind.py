# -*- coding: utf-8 -*-
"""The classifier's must-pass tests. Fails loudly if a later change breaks them.

He settled the classification at 2:32 from his own drawing, so these three verdicts
are not opinions to be revisited by a refactor:

  the left block's 0s20 region   FLAT   117.3 m2, edge beams all round, a 1.65 m
                                        cantilever on its south side, 12 columns
                                        under it. Bounded by beams is NOT solid.
  the right block's 0s20 plate   FLAT   297 m2, three edge beams added on its
                                        supported sides, 29 columns under it.
  every 0s12 / 0s14 panel        SOLID  he draws them between his beams and that
                                        is what they are.

A rule whose only guardian is a comment will not survive the next edit.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import slab_kind as K

def run():
    geo = K.D('plan_geometry.json')
    beams, cols, slabs = geo['beams'], geo['columns'], geo['slabs']
    bad = []
    flat, solid = 0, 0
    for s in slabs:
        if s['layer'] not in ('0s12', '0s14', '0s20'):
            continue
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        if max(xs) - min(xs) < 0.05 or max(ys) - min(ys) < 0.05:
            continue
        kind, why, _ = K.classify(s['pts'], beams, cols)
        if s['layer'] == '0s20':
            if kind != 'flat':
                bad.append(f'0s20 region at x {min(xs):.2f}-{max(xs):.2f} came out {kind.upper()}, must be FLAT')
            else:
                flat += 1
        else:
            if kind != 'solid':
                bad.append(f'{s["layer"]} panel at x {min(xs):.2f}-{max(xs):.2f} came out {kind.upper()}, must be SOLID')
            else:
                solid += 1
    if flat != 2:
        bad.append(f'{flat} flat regions, expected 2')
    if solid != 24:
        bad.append(f'{solid} solid panels, expected 24')
    return bad, flat, solid

if __name__ == '__main__':
    bad, flat, solid = run()
    print(f'flat {flat} (expected 2), solid {solid} (expected 24)')
    if bad:
        for b in bad:
            print('FAIL:', b)
        sys.exit(1)
    print('PASS: the three must-pass verdicts hold')
