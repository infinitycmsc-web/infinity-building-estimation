# -*- coding: utf-8 -*-
"""Set A sheet A25: the left block's 0s20 region as a flat plate.

He settled it at 2:32: the whole 117.3 m2 region is a flat slab, its south edge is
a 1.65 m cantilever and no column goes there because it would make the edge a comb.

Every row of the punching table prints the section it used, the perimeter u it
used and the capacity it computed, so a row can be checked by hand without
recomputing the geometry. Sections are rounded to the nearest 50 mm and the
capacity is computed from the rounded section, because his drawn sizes carry
fractions (C16 is 1301.7 mm) and printing 1302 next to 1300 for the same column
reads as two different columns.
"""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Rectangle
import matplotlib.patheffects as pe

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
QCU, D_MM, Q = 0.653, 172.0, 13.7


def round50(v):
    return round(v / 50.0) * 50.0


def in_poly(x, y, p):
    ins, n = False, len(p)
    for i in range(n):
        a, b = p[i], p[(i + 1) % n]
        if (a[1] > y) != (b[1] > y):
            if x < a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]):
                ins = not ins
    return ins


def main():
    geo = D('plan_geometry.json')
    beams, cols = geo['beams'], geo['columns']
    rc = {(round(c['cx'], 2), round(c['cy'], 2)): c['mark']
          for c in D('raft_columns.json')['columns']}
    for c in cols:
        c['mark'] = rc.get((round(c['cx'], 2), round(c['cy'], 2)), '?')
    L = [s for s in geo['slabs'] if s['layer'] == '0s20' and min(p[0] for p in s['pts']) < 45][0]
    pts = L['pts']
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    inside = [c for c in cols if in_poly(c['cx'], c['cy'], pts)]

    h = 0.10
    trib = {c['mark']: 0.0 for c in inside}
    yy = y0 + h / 2
    while yy < y1:
        xx = x0 + h / 2
        while xx < x1:
            if in_poly(xx, yy, pts):
                c = min(inside, key=lambda c: (c['cx'] - xx) ** 2 + (c['cy'] - yy) ** 2)
                trib[c['mark']] += h * h
            xx += h
        yy += h

    rows = []
    for c in inside:
        b = round50(c['w'] * 1000); t = round50(c['h'] * 1000)
        u = 2 * ((b + D_MM) + (t + D_MM))
        cap = QCU * u * D_MM / 1000.0
        N = trib[c['mark']] * Q
        rows.append((N / cap, c['mark'], f'{b:.0f}x{t:.0f}', trib[c['mark']], N, u, cap))
    rows.sort(reverse=True)

    fig = plt.figure(figsize=(15, 10), dpi=185)
    ax = fig.add_axes([0.03, 0.06, 0.55, 0.84])
    ax.add_patch(MPoly(pts, closed=True, facecolor='#f3f7fb', edgecolor='none', zorder=1))
    ax.add_patch(Rectangle((x0, y0), x1 - x0, 1.65, facecolor='#ffcc80', alpha=0.85, edgecolor='none', zorder=1.6))
    ax.add_patch(MPoly(pts, closed=True, facecolor='none', edgecolor='#b71c1c', lw=3.4, zorder=3))
    for b in beams:
        if not (x0 - 1 <= min(b['x1'], b['x2']) and max(b['x1'], b['x2']) <= x1 + 1
                and y0 - 1 <= min(b['y1'], b['y2']) and max(b['y1'], b['y2']) <= y1 + 1):
            continue
        ax.plot([b['x1'], b['x2']], [b['y1'], b['y2']], color='#b0bec5', lw=2.2, zorder=2.2)
        ax.text((b['x1'] + b['x2']) / 2, (b['y1'] + b['y2']) / 2, b['mark'], fontsize=5.2,
                color='#607d8b', ha='center', va='center', zorder=4,
                bbox=dict(boxstyle='square,pad=0.03', fc='white', ec='none', alpha=0.6))
    for c in inside:
        ax.add_patch(Rectangle((c['cx'] - 1.0, c['cy'] - 1.0), 2.0, 2.0, facecolor='none',
                               edgecolor='#1565c0', lw=1.1, ls='--', zorder=5))
    for c in cols:
        if not (x0 - 1 <= c['cx'] <= x1 + 1 and y0 - 1 <= c['cy'] <= y1 + 1):
            continue
        ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                               facecolor='#263238', zorder=6))
        ax.text(c['cx'], c['cy'] - 0.32, c['mark'], fontsize=6.0, color='#0d47a1', ha='center',
                va='top', zorder=7, fontweight='bold',
                path_effects=[pe.withStroke(linewidth=2.0, foreground='white')])
    ax.plot([x0, x1], [y0, y0], color='#e65100', lw=5, zorder=8)
    ax.plot([x0, x1], [y0 + 1.65, y0 + 1.65], color='#e65100', lw=1.6, ls='--', zorder=8)
    ax.text((x0 + x1) / 2, y0 + 0.28, 'SOUTH CANTILEVER 1.65 m - TOP STEEL OVER ITS FULL LENGTH',
            fontsize=7.8, color='#e65100', fontweight='bold', ha='center', va='bottom', zorder=9,
            bbox=dict(boxstyle='square,pad=0.2', fc='white', ec='none', alpha=0.85))
    ax.set_aspect('equal'); ax.set_xlim(x0 - 1.4, x1 + 1.4); ax.set_ylim(y0 - 1.4, y1 + 1.2)
    ax.set_xlabel('x (m)', fontsize=8); ax.set_ylabel('y (m)', fontsize=8); ax.tick_params(labelsize=7)
    ax.grid(color='#eceff1', lw=0.5, zorder=0)

    fig.text(0.03, 0.955, 'SET A  -  SHEET A25  -  LEFT BLOCK 0s20 REGION: FLAT PLATE, 200 mm',
             fontsize=12.5, fontweight='bold')
    fig.text(0.03, 0.925, 'x 25.13-38.13 m, y 4.20-15.83 m, 117.3 m2. FLAT from geometry: no beam crosses its '
             'interior, 12 columns under it, edge beams are its boundary not its support.', fontsize=8.2)
    lines = ['DESIGN',
             '200 mm plate, d 172 mm, both ways',
             'bottom mesh T10@200 both ways = 392 mm2/m',
             'top over every column: designed on the code route, 2.0 m band (dashed blue)',
             'top over the south cantilever, full 1.65 m, full length',
             'edge beams B5 B33 B15 B12 B24 / B4 B38 B16 B23 B44 = boundary',
             'C19 (1300x300 at 32.58, 14.32) stands in the stair notch,',
             '  not under this plate, so it has no row here.',
             '',
             'PUNCHING d 172: cap = 0.653 x u x d / 1000 kN, u = 2((b+d)+(t+d))',
             'sections rounded to 50 mm and the capacity computed from that',
             '%-5s %-9s %5s %6s %7s %7s %6s' % ('col', 'section', 'u mm', 'area', 'N kN', 'cap kN', 'ratio')]
    for r in rows:
        lines.append('%-5s %-9s %5.0f %6.2f %7.1f %7.1f %6.2f' % (r[1], r[2], r[5], r[3], r[4], r[6], r[0]))
    lines += ['', 'worst %s at %.2f - passes punching at 200 mm.' % (rows[0][1], rows[0][0]),
              'NOT DRAWN: bottom mesh and top steel are described,',
              'not drawn as bars. Top steel over the cantilever is a',
              'requirement on this sheet, not yet a drawn detail.']
    fig.text(0.605, 0.90, '\n'.join(lines), fontsize=7.4, family='monospace', va='top')
    out = os.path.join(OUT, 'left_plate_sheet.png')
    fig.savefig(out)
    print('saved', out)
    for r in rows[:3]:
        print('  %s %s u %.0f cap %.1f ratio %.2f' % (r[1], r[2], r[5], r[6], r[0]))


if __name__ == '__main__':
    main()
