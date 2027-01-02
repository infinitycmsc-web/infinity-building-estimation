# -*- coding: utf-8 -*-
"""Top steel over the columns, drawn: the 2.00 m band on both plates, its bar,
its direction, and a section through it. Every number comes from the designs.
"""
import json, math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Rectangle
from matplotlib.font_manager import FontProperties
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
DOCS = os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

import a25_design as A25
import b1_design as B1
from flat_slab import D_TOP
from basis import FCU, FY_PRINT

geo = D('plan_geometry.json')
cols_all = D('raft_columns.json')['columns']

_FP = None
for c in ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
          '/usr/local/lib/python3.10/dist-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans.ttf']:
    if os.path.exists(c):
        _FP = FontProperties(fname=c)
        break


def sh(t):
    if any('\u0600' <= ch <= '\u06ff' for ch in t):
        return get_display(arabic_reshaper.reshape(t))
    return t


def tx(fig, x, y, t, size, ha='right', color='#212121', weight='normal'):
    fig.text(x, y, sh(t), fontsize=size, ha=ha, va='baseline', color=color, fontweight=weight,
             family=(_FP.get_name() if _FP else 'sans-serif'))


def in_poly(x, y, p):
    n, inside = len(p), False
    j = n - 1
    for i in range(n):
        xi, yi = p[i]; xj, yj = p[j]
        if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi) + xi):
            inside = not inside
        j = i
    return inside


def bbox(p):
    xs = [q[0] for q in p]; ys = [q[1] for q in p]
    return min(xs), min(ys), max(xs), max(ys)


# ---- the left plate and its columns
left = None
for s in geo['slabs']:
    if s['layer'] == '0s20' and min(p[0] for p in s['pts']) < 45:
        left = s['pts']
lcols = [c for c in cols_all if in_poly(c['cx'], c['cy'], left)]
# ---- the right plate and its columns
rplate, rcols0, _voids = B1.load()
rcols = [dict(cx=c['cx'], cy=c['cy'], b=c.get('b', c.get('w', 0) * 1000.0),
              t=c.get('t', c.get('h', 0) * 1000.0), rot=c.get('rot', 0)) for c in rcols0]
_arows, ra, _agp = A25.design()
BAND = 2.00

fig = plt.figure(figsize=(15, 10.6), dpi=185)
tx(fig, 0.975, 0.968, 'المجموعة A وB  -  الحديد العلوي فوق الأعمدة  -  البلاطتان', 15.0, weight='bold')
tx(fig, 0.975, 0.938, 'هذه الورقة ترسم ما كان جدولاً فقط: شريط 2.00 م فوق كل عمود، وحده واتجاهه، وقطاع فيه.', 9.6,
   color='#37474f')

TOPA = A25.pick(ra['as_nc'])
panels = [('A25', left, lcols, TOPA, 'البلاطة اليسرى 0s20', [0.03, 0.10, 0.44, 0.76]),
          ('B1', rplate, rcols, B1.design()['top'], 'البلاطة اليمنى 0s20', [0.52, 0.10, 0.44, 0.76])]
for tag, plate, cols, top, name, box in panels:
    ax = fig.add_axes(box)
    ax.add_patch(MPoly(plate, closed=True, facecolor='#f7f9fb', edgecolor='#b71c1c', lw=2.4, zorder=1))
    for c in cols:
        hb, ht = c['b'] / 2000.0, c['t'] / 2000.0
        if int(c.get('rot', 0)) % 180 == 90:
            hb, ht = ht, hb
        ax.add_patch(Rectangle((c['cx'] - BAND / 2, c['cy'] - BAND / 2), BAND, BAND,
                               facecolor='none', edgecolor='#1565c0', lw=1.1, ls=(0, (4, 2)), zorder=3))
        ax.add_patch(Rectangle((c['cx'] - hb, c['cy'] - ht), 2 * hb, 2 * ht, facecolor='#263238',
                               edgecolor='none', zorder=4))
        # the bars, drawn as the two directions they run in
        for sgn in (-1, 1):
            ax.plot([c['cx'] - BAND / 2, c['cx'] + BAND / 2],
                    [c['cy'] + sgn * 0.30, c['cy'] + sgn * 0.30], color='#c62828', lw=1.0, zorder=5)
            ax.plot([c['cx'] + sgn * 0.30, c['cx'] + sgn * 0.30],
                    [c['cy'] - BAND / 2, c['cy'] + BAND / 2], color='#c62828', lw=1.0, zorder=5)
    bx0, by0, bx1, by1 = bbox(plate)
    ax.set_xlim(bx0 - 1.0, bx1 + 1.0); ax.set_ylim(by0 - 1.0, by1 + 1.0)
    ax.set_aspect('equal'); ax.tick_params(labelsize=6.5)
    ax.set_xlabel('x (m)', fontsize=7.5); ax.set_ylabel('y (m)', fontsize=7.5)
    ax.grid(color='#eceff1', lw=0.5, zorder=0)
    ax.set_title(sh('%s  -  %d عموداً، ولكل عمود شريط 2.00 × 2.00 م' % (name, len(cols))), fontsize=9.0, pad=6)
    tx(fig, box[0] + box[2] - 0.005, 0.885,
       '%s: الحديد العلوي T%d@%d = %.0f مم²/م، شريط %.2f م في الاتجاهين فوق كل عمود.'
       % (tag, top[0], top[1], top[2], BAND), 9.2, color='#c62828')

# ---- the section through a band
ax2 = fig.add_axes([0.06, 0.665, 0.40, 0.10])
T = A25.T
ax2.add_patch(Rectangle((0, 0), BAND, T, facecolor='#eceff1', edgecolor='#263238', lw=1.4))
ax2.plot([0, BAND], [T - 0.020, T - 0.020], color='#c62828', lw=1.6)
for x in [0.10 + i * 0.15 for i in range(13)]:
    if x < BAND - 0.05:
        ax2.plot([x], [T - 0.020], marker='o', ms=3.4, color='#c62828')
ax2.set_xlim(-0.35, BAND + 0.35); ax2.set_ylim(-0.12, T + 0.10)
ax2.set_aspect('equal'); ax2.axis('off')
ax2.set_title(sh('قطاع في الشريط: سماكة %.0f مم، والغطاء 20، والحديد العلوي على %.0f مم من الوجه العلوي.'
                 % (T * 1000, 20)), fontsize=8.4, pad=4)
ax2.annotate('', xy=(0, -0.06), xytext=(BAND, -0.06), arrowprops=dict(arrowstyle='<->', color='#1565c0', lw=1.0))
tx(fig, 0.06 + 0.40 * 0.5, 0.648, '2.00 م عرض الشريط', 8.6, ha='center', color='#1565c0')

y = 0.600
tx(fig, 0.975, y, 'ما تقوله هذه الورقة وما لا تقوله', 10.6, weight='bold', color='#6a1b9a'); y -= 0.023
for a in ['الشريط 2.00 × 2.00 م فوق كل عمود، والحديد العلوي فيه في الاتجاهين، وهو الحديد الذي يحمل العزم السالب فوق العمود.',
          'A25: T%d@%d = %.0f مم²/م. B1: T%d@%d = %.0f مم²/م. وكلاهما من تصميم الورقة نفسها، لا رقم مكتوب هنا.'
          % (TOPA[0], TOPA[1], TOPA[2], B1.design()['top'][0], B1.design()['top'][1], B1.design()['top'][2]),
          'ولا يُرسم طول التمديد ولا شكل النهاية: الورقة ترسم موضع الشريط وعرضه واتجاهه فقط.',
          'والحديد العلوي فوق البروز الجنوبي على A25a، وليس هنا.',
          'fy %s (B500 = 500/1.15)، وfcu %.0f  -  أساس واحد للمجموعتين.' % (FY_PRINT, FCU)]:
    tx(fig, 0.975, y, a, 9.2, color='#37474f'); y -= 0.0225

out = os.path.join(OUT, 'top_steel_ar.png')
fig.savefig(out)
print('saved', out, 'left cols', len(lcols), 'right cols', len(rcols), 'A25 top', TOPA,
      'B1 top', B1.design()['top'])
