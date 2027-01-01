# -*- coding: utf-8 -*-
"""Beam reinforcement: the case drawing with its letters, a type table, and the
member schedule. Letters follow his detailing guide (case 5-6 continuous,
case 3-9 simple), so the curtailment points are the code's, not mine."""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
rb = D('beam_rebar.json')
sch = {r['mark']: r for r in D('beam_schedule.json')['rows']}
geo = D('plan_geometry.json')
beamByMark = {b['mark']: b for b in geo['beams']}
INK, MUT, RED, GREEN, BLUE = '#14213d', '#5b6472', '#b00020', '#0b6e0b', '#123a8c'

fig = plt.figure(figsize=(7.76, 13.6), dpi=100, facecolor='white')
fig.text(0.5, 0.986, 'Beam reinforcement - bars, links, curtailment', ha='center',
         fontsize=14, fontweight='bold', color=INK)
_wr = {r['mark']: r for r in D('beam_widths.json')['rows']}
_wide = sorted((m for m, r in _wr.items() if r['designedWidth'] > r['drawnWidth']), key=lambda k: int(k[1:]))
fig.text(0.5, 0.972,
         f'from the frame\'s moments at the final depths: {len(_wide)} members at 250 mm, the rest at the width his drawing gives them',
         ha='center', fontsize=7.8, color=MUT)

# ---------------------------------------------------------------- case drawing
ax = fig.add_axes([0.05, 0.735, 0.90, 0.225]); ax.axis('off')
ax.set_xlim(0, 10); ax.set_ylim(0, 4.2)
L = 6.0
x0 = 0.9
# supports
for xs in (x0, x0 + L):
    ax.add_patch(Rectangle((xs - 0.22, 1.55), 0.44, 1.3, facecolor='#d8dce3', edgecolor=INK, lw=0.8))
# beam
ax.add_patch(Rectangle((x0 - 0.22, 2.05), L + 0.44, 0.62, facecolor='#eef3fa', edgecolor=BLUE, lw=1.2))
# top bars, curtailed at d from each face
d = 0.85
ax.plot([x0 - 0.10, x0 + d], [2.55, 2.55], color=RED, lw=2.2)
ax.plot([x0 + L - d, x0 + L + 0.10], [2.55, 2.55], color=RED, lw=2.2)
ax.plot([x0 - 0.10, x0 - 0.10], [2.55, 2.20], color=RED, lw=2.2)
ax.plot([x0 + L + 0.10, x0 + L + 0.10], [2.55, 2.20], color=RED, lw=2.2)
# bottom bars full length
ax.plot([x0 - 0.10, x0 + L + 0.10], [2.17, 2.17], color=GREEN, lw=2.2)
ax.plot([x0 - 0.10, x0 - 0.10], [2.17, 2.40], color=GREEN, lw=2.2)
ax.plot([x0 + L + 0.10, x0 + L + 0.10], [2.17, 2.40], color=GREEN, lw=2.2)
# links
n = int(L / 0.28)
for i in range(n + 1):
    x = x0 + 0.05 + i * (L - 0.10) / n
    ax.plot([x, x], [2.10, 2.60], color='#8a8f98', lw=0.7)
# letters
ax.annotate('', xy=(x0, 1.42), xytext=(x0 + d, 1.42),
            arrowprops=dict(arrowstyle='<->', color=MUT, lw=0.8))
ax.text(x0 + d / 2 + 0.35, 1.50, 'd = Min 0.10 Ln', fontsize=7.2, ha='left', color=MUT)
ax.annotate('', xy=(x0, 1.05), xytext=(x0 + L, 1.05),
            arrowprops=dict(arrowstyle='<->', color=MUT, lw=0.8))
ax.text(x0 + L / 2, 0.92, 'Ln', fontsize=7.4, ha='center', color=MUT)
ax.text(x0 + 0.15, 2.72, 'top bars, hogging over the support', fontsize=7.0, color=RED)
ax.text(x0 + L * 0.28, 1.93, 'bottom bars, full length', fontsize=7.0, color=GREEN)
ax.text(x0 + L * 0.02, 1.72, 'links: first at 50 mm from the face, then the spacing in the schedule',
        fontsize=6.8, color=MUT)
ax.text(0.1, 3.85, 'the case drawing', fontsize=9, fontweight='bold', color=INK)
ax.text(0.1, 3.55, 'Letters are his detailing guide: case 5-6, continuous beam, adjacent spans within 20 per cent.\n'
        'd = Min 0.10 Ln for the top bars each side of the support; e = bigger of 12 dia or 25 cm for the\n'
        'bottom bars into the support. The section is beside it.',
        fontsize=6.9, color=MUT, va='top')

# section
ax.add_patch(Rectangle((8.4, 2.05), 0.9, 0.62, facecolor='#eef3fa', edgecolor=BLUE, lw=1.0))
ax.add_patch(Rectangle((8.5, 2.10), 0.70, 0.52, facecolor='none', edgecolor='#8a2be2', lw=0.8, ls=(0, (3, 2))))
for x in (8.62, 8.88, 9.08):
    ax.plot([x], [2.58], marker='o', ms=3.2, color=RED)
for x in (8.62, 8.88, 9.08):
    ax.plot([x], [2.14], marker='o', ms=3.2, color=GREEN)
ax.text(8.85, 1.92, 'section', fontsize=6.6, ha='center', color=MUT)

# ---------------------------------------------------------------- type table
ax2 = fig.add_axes([0.05, 0.505, 0.90, 0.205]); ax2.axis('off')
ax2.set_xlim(0, 1); ax2.set_ylim(0, 1)

hdr = ['type', 'h mm', 'top left', 'top right', 'bottom', 'links', 'd each side', 'members']
xs = [0.00, 0.10, 0.22, 0.36, 0.50, 0.62, 0.76, 0.99]
for x, h in zip(xs, hdr):
    ax2.text(x, 0.86, h, fontsize=6.8, color=MUT, va='top', ha='left' if x < 0.15 else 'right')
from collections import Counter, defaultdict
groups = defaultdict(list)
for r in rb:
    groups[(r['h'], r['topI'], r['topJ'], r['bot'], r['links'])].append(r['mark'])
types = sorted(groups.items(), key=lambda kv: (-kv[0][0], -len(kv[1])))
ax2.text(0, 1.0, f'Beam types - the twelve most common of {len(types)}; every member is in the schedule below',
         fontsize=9, fontweight='bold', color=INK, va='top')
for i, ((h, ti, tj, bo, lk), marks) in enumerate(types[:12]):
    y = 0.72 - i * 0.062
    Lm = max(sch[m]['L'] for m in marks)
    dd = 0.10 * Lm
    vals = [f'T{i+1}', f'{h}', ti, tj, bo, f'T8@{lk}', f'{dd:.2f} m', ', '.join(marks)]
    for k, (x, v) in enumerate(zip(xs, vals)):
        ax2.text(x, y, v, fontsize=6.3, color=INK, va='top',
                 ha='left' if k in (0, 7) else 'right', fontweight='bold' if k == 0 else 'normal')

# ---------------------------------------------------------------- schedule
ax3 = fig.add_axes([0.05, 0.055, 0.90, 0.425]); ax3.axis('off')
ax3.set_xlim(0, 1); ax3.set_ylim(0, 1)
ax3.text(0, 1.0, 'Members', fontsize=9, fontweight='bold', color=INK, va='top')
hdr = ['beam', 'L m', 'h mm', 'M- kNm', 'M+ kNm', 'top left', 'top right', 'bottom',
       'links', 'd m', 'e m']
xs = [0.00, 0.07, 0.15, 0.25, 0.35, 0.46, 0.57, 0.67, 0.78, 0.87, 0.96]
for x, h in zip(xs, hdr):
    ax3.text(x, 0.955, h, fontsize=6.4, color=MUT, va='top', ha='left' if x < 0.06 else 'right')
rowh = 0.0188
def _dia(label):
    """The bar diameter a row prints, whether it says "2T25" or names its layers
    as "2 x 1T25 (2 layers)"."""
    digits = ''
    for ch in label.split('T')[1]:
        if ch.isdigit():
            digits += ch
        else:
            break
    return int(digits)


for i, r in enumerate(sorted(rb, key=lambda r: int(r['mark'][1:]))):
    y = 0.925 - i * rowh
    Lm = r['L']
    e = max(12 * max(_dia(r['topI']), _dia(r['bot'])) / 1000, 0.25)
    vals = [r['mark'], f'{Lm:.2f}', f'{r["h"]}', f'{max(r["hi"], r["hj"]):.0f}',
            f'{r["sag"]:.0f}', r['topI'], r['topJ'], r['bot'], f'T8@{r["links"]}',
            f'{0.10*Lm:.2f}', f'{e:.2f}']
    for k, (x, v) in enumerate(zip(xs, vals)):
        ax3.text(x, y, v, fontsize=5.9, color=INK, va='top',
                 ha='left' if k == 0 else 'right', fontweight='bold' if k == 0 else 'normal')
fig.text(0.05, 0.036,
         'M- hogging at the support, M+ sagging in the span, both from the frame at the depth shown. Bars are the lightest arrangement that carries the steel\n'
         'inside the width the member is built at; a row marked (2L) needs a second layer at that width. d is the top bar extent each side of the support,\n'
         'e the bottom bar anchorage. The links carry what the concrete cannot.',
         fontsize=6.6, color=MUT, va='top')
out = os.path.join(OUT, 'beam_rebar.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out, 'types', len(types))
