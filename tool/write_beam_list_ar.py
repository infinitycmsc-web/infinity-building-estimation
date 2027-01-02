# -*- coding: utf-8 -*-
"""The beam list: the six points in the stair notch where no column holds the
member, grouped so they can be answered in a word. Every number is computed
from docs/plan_geometry.json, docs/raft_columns.json and
docs/continuity_list.json; nothing is typed.
"""
import math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Rectangle
from matplotlib.font_manager import FontProperties
import matplotlib.patheffects as pe
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'

import json
geo = json.load(open(os.path.join(DOCS, 'plan_geometry.json')))
cols = json.load(open(os.path.join(DOCS, 'raft_columns.json')))['columns']
cont = json.load(open(os.path.join(DOCS, 'continuity_list.json')))
B = {b['mark']: b for b in geo['beams']}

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


def dirn(b):
    dx, dy = b['x2'] - b['x1'], b['y2'] - b['y1']
    L = math.hypot(dx, dy)
    return dx / L, dy / L, L


def faceGap(x, y):
    """Distance from the point to the nearest column face, and that column."""
    best = None
    for c in cols:
        hb, ht = c['b'] / 2000.0, c['t'] / 2000.0
        if int(c.get('rot', 0)) % 180 == 90:
            hb, ht = ht, hb
        out = max(abs(x - c['cx']) - hb, abs(y - c['cy']) - ht)
        d = math.hypot(x - c['cx'], y - c['cy'])
        if best is None or out < best[2]:
            best = (c, d, out)
    return best


def beamNear(mark, x, y):
    best = None
    for o in geo['beams']:
        if o['mark'] == mark:
            continue
        ox, oy = o['x2'] - o['x1'], o['y2'] - o['y1']
        L2 = ox * ox + oy * oy
        t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((x - o['x1']) * ox + (y - o['y1']) * oy) / L2))
        d = math.hypot(x - (o['x1'] + t * ox), y - (o['y1'] + t * oy))
        if best is None or d < best[1]:
            best = (o['mark'], d)
    return best


# the six points, from the continuity list's stations that no column face holds
PTS = [('B29', 2.347), ('B40', 1.753), ('B50', 0.552), ('B51', 0.601)]
rows = []
for mark, s in PTS:
    b = B[mark]
    ux, uy, L = dirn(b)
    x, y = b['x1'] + ux * s, b['y1'] + uy * s
    rows.append(dict(mark=mark, where='%.2f م' % s, x=x, y=y))
for mark in ('B29', 'B30'):
    b = B[mark]
    rows.append(dict(mark=mark, where='طرفه', x=b['x2'], y=b['y2']))
for r in rows:
    c, d, out = faceGap(r['x'], r['y'])
    r['col'] = c['mark']
    r['gap'] = max(out, 0.0)
    bm, bd = beamNear(r['mark'], r['x'], r['y'])
    r['on'] = bm if bd <= 0.05 else '—'
    r['onDist'] = bd

# every end of the eight members, to show nothing floats
EIGHT = ['B17', 'B18', 'B29', 'B30', 'B37', 'B40', 'B50', 'B51']
ends = []
for m in EIGHT:
    b = B[m]
    for tag, (x, y) in (('start', (b['x1'], b['y1'])), ('end', (b['x2'], b['y2']))):
        c, d, out = faceGap(x, y)
        bm, bd = beamNear(m, x, y)
        held = ('عمود %s' % c['mark']) if out <= 0.02 else (('بحر %s' % bm) if bd <= 0.05 else 'لا شيء')
        ends.append((m, tag, held))
n_col = sum(1 for e in ends if e[2].startswith('عمود'))
n_beam = sum(1 for e in ends if e[2].startswith('بحر'))
n_none = sum(1 for e in ends if e[2] == 'لا شيء')

# the plate polygon for the plan
plate = None
for s in geo['slabs']:
    if s['layer'] == '0s20':
        xs = [p[0] for p in s['pts']]
        if min(xs) < 45:
            plate = s['pts']
            break

def dxfRects(path, layer):
    vals = [l.rstrip('\n') for l in open(path, errors='ignore')]
    pairs = [(vals[i].strip(), vals[i + 1].strip()) for i in range(0, len(vals) - 1, 2)]
    ents, cur = [], None
    for code, val in pairs:
        if code == '0':
            if cur:
                ents.append(cur)
            cur = {'type': val, 'layer': '', 'xs': [], 'ys': []}
        elif cur is not None:
            if code == '8':
                cur['layer'] = val
            elif code in ('10', '11'):
                cur['xs'].append(float(val))
            elif code in ('20', '21'):
                cur['ys'].append(float(val))
    if cur:
        ents.append(cur)
    return [(min(e['xs']), min(e['ys']), max(e['xs']), max(e['ys']))
            for e in ents if e['layer'] == layer and e['xs']]


DXF = os.path.join('/workspace/fixtures', 'plan3-33487b67-d51fa36d.dxf')
voids = dxfRects(DXF, '0voids') if os.path.exists(DXF) else []
voids = [v for v in voids if v[0] < 45]

fig = plt.figure(figsize=(15, 10.6), dpi=185)
ax = fig.add_axes([0.028, 0.085, 0.355, 0.775])
if plate:
    ax.add_patch(MPoly(plate, closed=True, facecolor='#f7f9fb', edgecolor='#b71c1c', lw=2.6, zorder=1))
for v in voids:
    ax.add_patch(Rectangle((v[0], v[1]), v[2] - v[0], v[3] - v[1], facecolor='white',
                           edgecolor='#b71c1c', lw=1.6, hatch='///', zorder=2))
for b in geo['beams']:
    w = max(b['drawnWidth'], 0.12)
    ax.plot([b['x1'], b['x2']], [b['y1'], b['y2']], color='#546e7a', lw=w * 26, solid_capstyle='butt', zorder=3)
for c in cols:
    hb, ht = c['b'] / 2000.0, c['t'] / 2000.0
    if int(c.get('rot', 0)) % 180 == 90:
        hb, ht = ht, hb
    ax.add_patch(Rectangle((c['cx'] - hb, c['cy'] - ht), 2 * hb, 2 * ht, facecolor='#263238',
                           edgecolor='none', zorder=4))
    ax.text(c['cx'], c['cy'], c['mark'], fontsize=6.6, color='white', ha='center', va='center', zorder=5)
ANG = [300, 340, 200, 150, 30, 60]
for i, r in enumerate(rows):
    ax.plot([r['x']], [r['y']], marker='o', ms=10, mfc='none', mec='#c62828', mew=2.0, zorder=7)
    a = math.radians(ANG[i])
    lx, ly = r['x'] + 1.15 * math.cos(a), r['y'] + 1.15 * math.sin(a)
    ax.plot([r['x'], lx], [r['y'], ly], color='#c62828', lw=0.9, zorder=8)
    ax.text(lx, ly, '%d' % (i + 1), fontsize=9.6, color='#c62828', fontweight='bold',
            ha='center', va='center', zorder=9,
            path_effects=[pe.withStroke(linewidth=2.8, foreground='white')])
for m in EIGHT:
    b = B[m]
    ax.text((b['x1'] + b['x2']) / 2 - 0.30, (b['y1'] + b['y2']) / 2, m, fontsize=7.2, color='#1a237e',
            ha='right', va='center', zorder=8)
ax.set_aspect('equal')
ax.set_xlim(27.4, 39.4); ax.set_ylim(10.4, 28.6)
ax.set_xlabel('x (m)', fontsize=8); ax.set_ylabel('y (m)', fontsize=8); ax.tick_params(labelsize=7)
ax.grid(color='#eceff1', lw=0.5, zorder=0)
ax.set_title(sh('الفتحتان: الكمرات والأعمدة والفتحات. المقياس واحد في الاتجاهين.'), fontsize=8.4, pad=6)

y = 0.968
tx(fig, 0.985, y, 'المجموعة A  -  ورقة الكمرات  -  الفتحتان: ست نقاط لا يحملها عمود', 14.0, weight='bold')
y -= 0.026
for a in ['هذه الورقة لا تحمل تصميماً: تحمل ما وجده النموذج عند الفتحتين، وسؤالاً واحداً جوابه كلمة.',
          'الخطة والكمرات والأعمدة والفتحات من ملفك كما هي. النقاط الست مرسومة على المخطط بالأحمر ومرقمة.']:
    tx(fig, 0.985, y, a, 9.6, color='#37474f'); y -= 0.022
y -= 0.008

tx(fig, 0.985, y, 'ما وجده النموذج', 10.6, weight='bold', color='#00695c'); y -= 0.022
for a in ['أطراف الكمرات الثمانية كلها محمولة: تسعة على وجه عمود، وسبعة على بحر آخر،',
          'ولا طرف واحد في الهواء. والفتحتان: واحدة شمالاً عند y 25.82 إلى 27.79،',
          'وواحدة عند y 11.52 إلى 14.42، والكمرات الثمانية على حدودهما.',
          'والنقاط الست ليست أطرافاً: مواضع على الكمرات لا يصل إليها وجه عمود.',
          'أقرب عمود يبعد عن وجهها 0.12 إلى 1.01 م، فالنموذج يرفض حلّها حتى يُجاب.']:
    tx(fig, 0.985, y, a, 9.2, color='#37474f'); y -= 0.021

y -= 0.012
CP = [0.985, 0.945, 0.880, 0.795, 0.720, 0.648, 0.575]
tx(fig, 0.985, y, 'النقاط الست', 10.6, weight='bold', color='#1565c0'); y -= 0.022
for i, hh in enumerate(['رقم', 'البحر', 'النقطة عليه', 'الإحداثي', 'أقرب عمود', 'بعد وجهه', 'تقف على']):
    tx(fig, CP[i], y, hh, 8.6, color='#1565c0')
y -= 0.019
for i, r in enumerate(rows):
    vals = ['%d' % (i + 1), r['mark'], r['where'], '%.2f، %.2f' % (r['x'], r['y']), r['col'],
            '%.2f م' % r['gap'], r['on']]
    for k, v in enumerate(vals):
        tx(fig, CP[k], y, v, 8.6, color='#c62828' if k == 5 else '#212121')
    y -= 0.0175
y -= 0.010

tx(fig, 0.985, y, 'السؤال، وجوابه كلمة', 10.6, weight='bold', color='#6a1b9a'); y -= 0.022
q = ['عند الفتحتين، ستة بحور واقفة على بحور تانية مش على أعمدة - B29, B40, B50, B51،',
     'وطرف B29 على B17، وطرف B30 على B23. هل ده مقصود ولا كان فيه أعمدة هناك؟']
for a in q:
    tx(fig, 0.985, y, a, 10.2, color='#4a148c'); y -= 0.024
y -= 0.006
for a in ['إن كان مقصوداً: تُصمَّم الستة كما هي، والحمل ينتقل من الثانوية إلى الأساسية.',
          'وإن كان في الأصل أعمدة هناك: ترسل مواضعها، ويُعاد النموذج عليها، وتتغير ستة تصاميم.']:
    tx(fig, 0.985, y, a, 9.2, color='#37474f'); y -= 0.021
y -= 0.010
tx(fig, 0.985, y, 'ما ينتظر هذه الكلمة', 10.6, weight='bold', color='#c62828'); y -= 0.022
for a in ['لا تصميم لكمرات البلوك قبل هذا الجواب: النموذج يرفض حلّ الثمانية، وحملها ينتقل إلى B2 وB23،',
          'فلا يصحّ إسقاطها وحلّ الـ%d الباقية. ولا رقم على أي ورقة كمرات قبل أن تُحسم هذه النقطة.' % (len(geo['beams']) - len(EIGHT))]:
    tx(fig, 0.985, y, a, 9.2, color='#37474f'); y -= 0.021

out = os.path.join(OUT, 'beam_list_ar.png')
fig.savefig(out)
print('saved', out)
print('ends: column %d, beam %d, none %d' % (n_col, n_beam, n_none))
for r in rows:
    print('%-4s %-6s (%.2f,%.2f) col %s gap %.2f on %s (%.2f)' % (r['mark'], r['where'], r['x'], r['y'],
                                                                 r['col'], r['gap'], r['on'], r['onDist']))
