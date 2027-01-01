# -*- coding: utf-8 -*-
"""Slab reinforcement sheet: the one-way panels on 0s12 and 0s14."""
import json, math, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
sd = D('slab_design.json'); cols = D('raft_columns.json')['columns']
geo = D('plan_geometry.json')
INK, MUT, RED, BLUE, GREEN = '#14213d', '#5b6472', '#b00020', '#123a8c', '#0b6e0b'
FILL = {'S1': '#dce6f7', 'S2': '#eef2e6'}

fig = plt.figure(figsize=(7.76, 13.2), dpi=100, facecolor='white')
fig.text(0.5, 0.978, 'Slab reinforcement - the one-way panels', ha='center', fontsize=13.5,
         fontweight='bold', color=INK)
fig.text(0.5, 0.962, 'every panel between four beams, bars on the short span, distribution steel the other way',
         ha='center', fontsize=7.6, color=MUT)

ax = fig.add_axes([0.06, 0.36, 0.88, 0.585])
ax.set_aspect('equal'); ax.axis('off')
for p in sd['panels']:
    ax.add_patch(Rectangle((p['x'], p['y']), p['Lx'], p['Ly'],
                           facecolor=FILL.get(p['mark'], '#f0f0f0'), edgecolor=BLUE, lw=0.7, zorder=1))
    if p['Lx'] * p['Ly'] > 1.2:
        ax.text(p['x'] + p['Lx'] / 2, p['y'] + p['Ly'] / 2, p['mark'], fontsize=6.0,
                color=INK, ha='center', va='center', zorder=4)
from matplotlib.patches import Polygon
for s_ in geo['slabs']:
    if s_['layer'] == '0s20':
        ax.add_patch(Polygon(s_['pts'], closed=True, facecolor='#fdf3e3', edgecolor='#c98b12',
                             lw=0.8, ls=(0, (5, 2)), zorder=2))
        P = s_['pts']; A = cx = cy = 0.0
        for i in range(len(P)):
            x1, y1 = P[i]; x2, y2 = P[(i + 1) % len(P)]
            f = x1 * y2 - x2 * y1
            A += f; cx += (x1 + x2) * f; cy += (y1 + y2) * f
        A *= 0.5
        if abs(A) > 1e-9:
            ax.text(cx / (6 * A), cy / (6 * A), 'flat slab\n200 mm\nsee its own sheet',
                    fontsize=5.8, color='#8a5b00', ha='center', va='center', zorder=6)
    if s_['layer'] == '0voids':
        px = [q[0] for q in s_['pts']]; py = [q[1] for q in s_['pts']]
        if max(px) < 45 and max(px) - min(px) > 1.5 and max(py) - min(py) > 1.5:
            ax.add_patch(Polygon(s_['pts'], closed=True, facecolor='white', edgecolor='#9aa3b2',
                                 lw=0.6, zorder=3))
            ax.text((min(px) + max(px)) / 2, (min(py) + max(py)) / 2, 'void', fontsize=5.6,
                    color='#9aa3b2', ha='center', va='center', zorder=6)
for c in cols:
    ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                           facecolor='#4d4d4d', edgecolor='black', lw=0.4, zorder=5))
xs = [p['x'] for p in sd['panels']] + [p['x'] + p['Lx'] for p in sd['panels']]
ys = [p['y'] for p in sd['panels']] + [p['y'] + p['Ly'] for p in sd['panels']]
for s_ in geo['slabs']:
    if s_['layer'] == '0s20':
        xs += [q[0] for q in s_['pts']]; ys += [q[1] for q in s_['pts']]
ax.set_xlim(min(xs) - 0.8, max(xs) + 0.8); ax.set_ylim(min(ys) - 0.8, max(ys) + 1.6)
ax.text((min(xs) + max(xs)) / 2, max(ys) + 1.1,
        'S1 the 140 mm panels, S2 the 120 mm panels; the dark rectangles are the columns.',
        fontsize=7.2, ha='center', color=INK)

ax2 = fig.add_axes([0.06, 0.245, 0.88, 0.105]); ax2.axis('off')
ax2.set_xlim(0, 1); ax2.set_ylim(0, 1)
ax2.text(0, 1.0, 'Bar schedule - T10 both ways in every panel', fontsize=9, fontweight='bold',
         color=INK, va='top')
hdr = ['mark', 'panels', 'h mm', 'longest span', 'worst M kNm/m', 'As req', 'main bars',
       'dist. bars', 'As prov', 'governs']
xs2 = [0.00, 0.09, 0.17, 0.28, 0.44, 0.56, 0.68, 0.79, 0.88, 0.99]
for x, h in zip(xs2, hdr):
    ax2.text(x, 0.88, h, fontsize=6.6, color=MUT, va='top',
             ha='left' if h in ('mark', 'panels') else 'right')
for i, t in enumerate(sd['types']):
    y = 0.70 - i * 0.20
    vals = [t['mark'], f'{t["n"]}', f'{t["t"]*1000:.0f}', f'{t["maxL"]:.2f} m',
            f'{t["maxM"]:.1f}', f'{t["Asreq"]:.0f}', f'T10@{t["spacing"]}', 'T10@200',
            f'{t["Asprov"]:.0f}', t['governs']]
    for k, (x, v) in enumerate(zip(xs2, vals)):
        ax2.text(x, y, v, fontsize=6.8, color=INK, va='top',
                 ha='left' if k in (0, 1) else 'right', fontweight='bold' if k == 0 else 'normal')

c = sd['constants']
fig.text(0.06, 0.205,
         f'Loads are the frame\'s own: 24t + {c["fin"]:.2f} finishes + {c["part"]:.2f} partitions, live {c["live"]:.2f}, '
         f'{c["gg"]:.1f}G + {c["gq"]:.1f}Q.\n'
         f'M = w L^2 / 8 on the short span, L taken centre to centre of the bounding beams. '
         f'As = M / (0.87 fy d) with fy {c["fy"]:.0f} and d = h - {c["cover"]:.0f} - {c["bar"]:.0f}.\n'
         f'Minimum 0.15 per cent of the section. Shear at the beam face is under '
         f'{max(p["v"] for p in sd["panels"]):.2f} N/mm2 against {c["vc"]:.2f}.',
         fontsize=6.8, color=MUT, va='top')
fig.text(0.06, 0.115,
         'Not on this sheet: the 200 mm flat slab, which has its own sheet, and the punching at the flat slab\n'
         'columns, which no amount of slab steel fixes - at 225 mm every one of them is over 1. That is a\n'
         'decision for him: a drop, a capital, or shear reinforcement.',
         fontsize=6.8, color=MUT, va='top')
_marks = {t['mark'] for t in sd['types']}
_nosched = [p['mark'] for p in sd['panels'] if p['mark'] not in _marks]
fig.text(0.06, 0.088,
         f'count check: {len(sd["panels"])} panels drawn, {len(sd["panels"]) - len(_nosched)} with a schedule row, '
         f'{len(_nosched)} without one' + (f' ({", ".join(_nosched)})' if _nosched else ''),
         fontsize=6.9, color=(RED if _nosched else '#0b6e0b'), va='top')
fig.text(0.06, 0.048,
         f'{sum(p["area"] for p in sd["panels"]):.1f} m2 of one-way slab in {len(sd["panels"])} panels. '
         'The span is centre to centre, so it is longer than the clear span by half a beam width at each end.',
         fontsize=6.8, color=MUT, va='top')
out = os.path.join(OUT, 'slab_rebar.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out, len(sd['panels']), 'panels')
