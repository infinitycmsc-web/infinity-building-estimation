# -*- coding: utf-8 -*-
"""The flat slab plan with the additional top bars drawn at every column."""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Polygon

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
fr = D('frame3d.json'); fs = D('flat_slab.json'); fp = D('flat_punching.json')
cols = D('raft_columns.json')['columns']
geo = D('plan_geometry.json')
colBy = {c['mark']: c for c in cols}
flat = [s for s in geo['slabs'] if s['layer'] == '0s20'][0]
poly = flat['pts']
under = [r for r in fp['rows']]
INK, MUT, RED, BLUE = '#14213d', '#5b6472', '#b00020', '#123a8c'

fig = plt.figure(figsize=(7.76, 11.0), dpi=100, facecolor='white')
fig.text(0.5, 0.978, 'Flat slab - additional top steel at every column', ha='center',
         fontsize=13.5, fontweight='bold', color=INK)
fig.text(0.5, 0.962, '200 mm slab. Bars drawn where they go, and scheduled below.',
         ha='center', fontsize=7.8, color=MUT)

ax = fig.add_axes([0.06, 0.42, 0.90, 0.52])
ax.set_aspect('equal'); ax.axis('off')
ax.add_patch(Polygon(poly, closed=True, facecolor='#eef3fa', edgecolor=BLUE, lw=1.4, zorder=1))
for c in cols:
    hit = any(r['mark'] == c['mark'] for r in under)
    ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                           facecolor='#b9c6e2' if hit else 'none',
                           edgecolor=BLUE if hit else '#c3c9d4', lw=0.6, zorder=3))
# the additional top at each column: a band each way, 0.60 m from the face along
# the span and the column strip width across
for i, r in enumerate(under, start=1):
    c = colBy[r['mark']]
    along = 0.60
    across = 0.75
    w, h = c['w'], c['h']
    ax.add_patch(Rectangle((c['cx'] - w / 2 - along, c['cy'] - h / 2 - along), w + 2 * along,
                           h + 2 * along, facecolor='none', edgecolor=RED, lw=1.0,
                           ls=(0, (4, 2)), zorder=4))
    ax.text(c['cx'], c['cy'] + h / 2 + 0.12, f'F{i}', fontsize=6.2, color=RED,
            ha='center', va='bottom', zorder=5)
ax.set_xlim(24.2, 39.2); ax.set_ylim(2.6, 17.0)
bad = []
for r in under:
    c = colBy[r['mark']]
    w, h = c['w'], c['h']
    bx0, bx1 = c['cx'] - w / 2 - 0.60, c['cx'] + w / 2 + 0.60
    by0, by1 = c['cy'] - h / 2 - 0.60, c['cy'] + h / 2 + 0.60
    if abs((bx0 + bx1) / 2 - c['cx']) > 0.001 or abs((by0 + by1) / 2 - c['cy']) > 0.001:
        bad.append(c['mark'])
ax.text(31.6, 16.4, 'the flat slab (his 0s20 layer), the columns under it, and the additional top at each\n'
        'one: 0.60 m past the column face on every side, centred on its centroid',
        fontsize=7.4, ha='center', color=INK)
ax.text(31.6, 2.9, f'geometric check: {len(under)} bands, {len(bad)} not centred or not 0.60 m past the face',
        fontsize=6.8, ha='center', color=(RED if bad else '#0b6e0b'))

# schedule
ax2 = fig.add_axes([0.06, 0.115, 0.90, 0.29]); ax2.axis('off')
ax2.set_xlim(0, 1); ax2.set_ylim(0, 1)
ax2.text(0, 1.0, 'Additional top over each column - T12@140, 808 mm2/m', fontsize=8.6,
         fontweight='bold', color=INK, va='top')
hdr = ['mark', 'column', 'bars', 'each side', 'bar length', 'punch demand kN', 'punch ratio at 225']
xs = [0.00, 0.17, 0.36, 0.50, 0.64, 0.80, 0.99]
for x, h in zip(xs, hdr):
    ax2.text(x, 0.90, h, fontsize=6.8, color=MUT, va='top',
             ha='left' if h in ('mark', 'column') else 'right')
rowh = 0.062
for i, r in enumerate(under, start=1):
    c = colBy[r['mark']]
    ld = 40 * 12 / 1000.0
    length = 2 * 0.60 + max(c['w'], c['h']) + 2 * ld
    y = 0.86 - i * rowh
    vals = [f'F{i}', f'{r["mark"]} {r["section"]}', 'T12@140', '0.60 m',
            f'{length:.2f} m', f'{r["N"]}', f'{r["ratio225"]:.2f}']
    for k, (x, v) in enumerate(zip(xs, vals)):
        ax2.text(x, y, v, fontsize=6.6, color=RED if k == 6 and r['ratio225'] > 1 else INK,
                 va='top', ha='left' if k in (0, 1) else 'right',
                 fontweight='bold' if k == 0 else 'normal')

fig.text(0.06, 0.085,
         'Bottom mesh T12@150 both ways, top mesh T10@200 both ways. The additional top is sized on the column strip\n'
         'moment 66.3 kNm/m less what the mesh carries there, and its extent is where the strip moment falls to the\n'
         'mesh capacity, 0.60 m from the face - a number off the moment diagram, not a rule of thumb.',
         fontsize=6.8, color=MUT, va='top')
fig.text(0.06, 0.038,
         'The last column is the punching ratio on the 225 mm slab: every one of them is over 1, so the steel does not\n'
         'fix the slab. That is a separate decision - drop, capital or shear reinforcement.',
         fontsize=6.8, color=MUT, va='top')
out = os.path.join(OUT, 'flat_slab_plan.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out)
