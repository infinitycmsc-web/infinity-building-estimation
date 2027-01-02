# -*- coding: utf-8 -*-
"""Decide whether a slab region is FLAT or SOLID, from geometry and nothing else.

Ahmed, 2:29 AM: the app has to read a slab that comes into it and work out whether
it is flat or solid, then run that path. This is that rule.

  FLAT   no beam crosses the region's interior and columns stand under it: the
         load goes to the columns, and the design is a plate design - bottom and
         top mesh, column strips, punching at every column.
  SOLID  beams cross the region's interior: it spans onto them, one way where the
         aspect ratio is 1.5 or more, and each strip takes its own path.
  STRIPS a region with both - part of it crossed by beams, part not - is split
         along the beam lines and each piece is classified again.

THE RULE NEVER READS THE LAYER NAME. His 0s20 layer is the flat layer, and the
left block's flat part is drawn on it: 117.3 m2, bounded by beams on every side,
no beam and no column inside it. It is a solid slab on beams. A classifier that
went by the layer would call it flat and design it with a plate design that has no
support under it. The layer name is a label he typed, not a structural fact.

That region is the first test case: it must come out SOLID, and the plate on the
same layer must come out FLAT.
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
D = lambda f: json.load(open(os.path.join(DOCS, f)))

TOL_IN = 0.25       # a beam this far inside the edge is on the edge, not crossing
ASPECT_ONE_WAY = 1.5


def in_poly(x, y, pts):
    ins, n = False, len(pts)
    for i in range(n):
        x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                ins = not ins
    return ins


def dist_seg(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    t = 0.0 if l2 < 1e-12 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / l2))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def edge_distance(x, y, pts):
    return min(dist_seg(x, y, pts[i][0], pts[i][1], pts[(i + 1) % len(pts)][0], pts[(i + 1) % len(pts)][1])
               for i in range(len(pts)))


def classify(pts, beams, columns):
    """('flat'|'solid', the reason, the numbers the decision used)."""
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    # A beam is judged along its whole length, not by its midpoint: a beam that
    # runs along a panel's edge has its midpoint on the edge and would otherwise
    # count as neither bounding nor crossing, which is how panels sitting on beams
    # came out "unsupported".
    crossing, edge = [], 0
    for b in beams:
        L = math.hypot(b['x2'] - b['x1'], b['y2'] - b['y1'])
        n = max(2, int(L / 0.10))
        through, on = False, False
        for k in range(n + 1):
            t = k / n
            x = b['x1'] + t * (b['x2'] - b['x1'])
            y = b['y1'] + t * (b['y2'] - b['y1'])
            if in_poly(x, y, pts):
                if edge_distance(x, y, pts) > TOL_IN:
                    through = True
                    break
                on = True
        if through:
            crossing.append(b['mark'])
        elif on:
            edge += 1
    # A column standing on the region's edge is part of the edge, not a support
    # under the middle of it. Only columns more than 0.6 m inside count: without
    # this, the left block's flat part looked like a plate because its twelve
    # perimeter columns are 0.15 m inside its own outline.
    inside_cols = [(c.get('mark') or f'col {i+1}')
                   for i, c in enumerate(columns)
                   if in_poly(c['cx'], c['cy'], pts) and edge_distance(c['cx'], c['cy'], pts) > 0.6]
    aspect = (max(w, h) / min(w, h)) if min(w, h) > 0.05 else 0.0
    facts = dict(w=round(w, 2), h=round(h, 2), aspect=round(aspect, 2),
                 beams_crossing=len(crossing), beams_on_edge=edge,
                 columns_inside=len(inside_cols))
    if crossing:
        return 'solid', (f'{len(crossing)} beam(s) cross its interior '
                         f'({", ".join(crossing[:4])}{"..." if len(crossing) > 4 else ""}), so it spans onto them; '
                         f'aspect {aspect:.2f} -> {"one-way" if aspect >= ASPECT_ONE_WAY else "two-way spans"}'), facts
    # A plate needs a column grid under it: one column under a panel is a panel
    # with a column at it, not a two-way element. Four is the fewest that can work
    # in two directions, and his left region has exactly four.
    if len(inside_cols) >= 4:
        return 'flat', (f'no beam crosses it, {len(inside_cols)} column(s) stand under it '
                        f'({", ".join(inside_cols[:4])}{"..." if len(inside_cols) > 4 else ""}): a plate on columns'), facts
    if edge:
        return 'solid', (f'no beam crosses it and no column stands under its middle, but {edge} beam(s) '
                         f'bound it on its sides: it spans onto them'), facts
    return 'unsupported', 'no beam crosses it, none bounds it and no column stands under it: nothing carries this region', facts


def main():
    geo = D('plan_geometry.json')
    beams, cols, slabs = geo['beams'], geo['columns'], geo['slabs']
    print(f'{"layer":6s} {"x range":>16s} {"y range":>14s} {"verdict":11s} why')
    for s in slabs:
        if s['layer'] not in ('0s12', '0s14', '0s20'):
            continue
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        if max(xs) - min(xs) < 0.05 or max(ys) - min(ys) < 0.05:
            continue
        kind, why, facts = classify(s['pts'], beams, cols)
        print(f'{s["layer"]:6s} {min(xs):7.2f}-{max(xs):7.2f} {min(ys):6.2f}-{max(ys):6.2f} '
              f'{kind:11s} {why}')
    print('\nthe two on the flat layer, which is the trap:')
    for s in slabs:
        if s['layer'] != '0s20':
            continue
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        kind, why, facts = classify(s['pts'], beams, cols)
        print(f'  0s20 at x {min(xs):.2f}-{max(xs):.2f}: {kind.upper()} - {why}')


if __name__ == '__main__':
    main()
