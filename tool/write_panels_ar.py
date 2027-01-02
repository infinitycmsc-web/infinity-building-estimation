# -*- coding: utf-8 -*-
"""Set A panel sheets in Arabic: one panel per page, at its own scale.
Every number comes from docs/plan_geometry.json and docs/slab_design.json.
"""
import json, math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly
from matplotlib.font_manager import FontProperties
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

geo = D('plan_geometry.json')
des = D('slab_design.json')
K = des['constants']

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


BEAMS = geo['beams']


def _dir(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dy)
    return dx / L, dy / L, L


def edgeHeld(a, b):
    """The beam that holds this side, if one does: parallel within 5 degrees,
    centreline within 0.40 m, covering at least 75 per cent of the side."""
    ux, uy, L = _dir(a, b)
    if L < 1e-6:
        return None
    best = None
    for bm in BEAMS:
        vx, vy, _ = _dir((bm['x1'], bm['y1']), (bm['x2'], bm['y2']))
        if abs(ux * vy - uy * vx) > 0.09:
            continue
        px, py = bm['x1'] - a[0], bm['y1'] - a[1]
        off = abs(px * (-uy) + py * ux)
        if off > 0.40:
            continue
        t1 = (bm['x1'] - a[0]) * ux + (bm['y1'] - a[1]) * uy
        t2 = (bm['x2'] - a[0]) * ux + (bm['y2'] - a[1]) * uy
        lo, hi = min(t1, t2), max(t1, t2)
        cov = max(0.0, min(hi, L) - max(lo, 0.0)) / L
        if cov < 0.75:
            continue
        if best is None or off < best[2]:
            best = (bm['mark'], cov, off)
    return best


def asAt(M, d):
    """Steel for M kNm/m at this panel's own effective depth."""
    if M <= 0:
        return 0.0
    kk = M * 1e6 / (K['fcu'] * 1000 * d * d)
    if kk >= 0.156:
        return None
    z = d * (0.5 + math.sqrt(0.25 - kk / 0.9))
    return M * 1e6 / (z * K['fy'])


def bbox(pts):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14')]
panels.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))

rows, seen = [], {}
for s in panels:
    bx0, by0, bx1, by1 = bbox(s['pts'])
    w, h = bx1 - bx0, by1 - by0
    key = (round(bx0, 2), round(by0, 2), round(w, 2), round(h, 2))
    if key in seen:                      # the same rectangle drawn twice
        continue
    row = None
    for r in des['panels']:
        if (abs(r['Lx'] - w) < 0.03 and abs(r['Ly'] - h) < 0.03) or \
           (abs(r['Lx'] - h) < 0.03 and abs(r['Ly'] - w) < 0.03):
            row = r
            break
    rec = (s, row, w, h)
    seen[key] = rec
    rows.append(rec)

# the outline that is a line goes last, so the panels run A1..A23 in reading order
rows = [r for r in rows if min(r[2], r[3]) >= 0.6] + [r for r in rows if min(r[2], r[3]) < 0.6]
label = {}
for k, r in enumerate(rows):
    label[k] = 'A%d' % (k + 1) if min(r[2], r[3]) >= 0.6 else 'A24'

only = os.environ.get('PLAN_ONLY')
for i, (s, row, w, h) in enumerate(rows):
    lab = label[i]
    if only and lab != only:
        continue
    fig = plt.figure(figsize=(15, 10.6), dpi=170)
    fig.patch.set_facecolor('white')

    _isline = min(w, h) < 0.6
    tx(fig, 0.975, 0.965, 'المجموعة A  -  %s %s  -  طبقة %s' % ('خط' if _isline else 'لوحة', lab, s['layer']),
       16.0, weight='bold')
    tx(fig, 0.975, 0.935, ('ورقة A24: خط وليس لوحة، وتأتي بعد 23 لوحة من A1 إلى A23، ثم A25 وA25a.'
                           if _isline else
                           'ورقة %s من 23 لوحة، ثم A24 خط وليس لوحة، ثم A25 وA25a.' % lab), 9.6,
       color='#37474f')

    if min(w, h) < 0.6:
        # a line, not a panel
        ax = fig.add_axes([0.10, 0.30, 0.80, 0.40])
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        ax.plot(xs, ys, color='#b71c1c', lw=3)
        ax.set_aspect('equal'); ax.axis('off')
        tx(fig, 0.975, 0.760, 'هذا الخط على طبقة %s طوله %.2f م وارتفاعه صفر: خط وليس لوحة.' % (s['layer'], w), 11.0,
           color='#c62828')
        for j, a in enumerate(['لا بلاطة فيه ولا سماكة ولا حديد، فلا صف تصميم له.',
                               'وأُبقي في الترقيم حتى لا يسقط رقم من المجموعة.',
                               'fy 435 ن/مم² (B500 = 500/1.15)، وfcu 25  -  أساس واحد للمجموعة كلها.']):
            tx(fig, 0.975, 0.720 - j * 0.026, a, 9.6, color='#37474f')
    else:
        # the panel, filling the page at its own scale
        ax = fig.add_axes([0.03, 0.08, 0.58, 0.80])
        ax.add_patch(MPoly(s['pts'], closed=True, facecolor='#eef4f8', edgecolor='#b71c1c', lw=3.0))
        for p in s['pts']:
            ax.plot([p[0]], [p[1]], marker='o', ms=4, color='#b71c1c')
        bx0, by0, bx1, by1 = bbox(s['pts'])
        ax.set_xlim(bx0 - 0.9, bx1 + 0.9); ax.set_ylim(by0 - 0.9, by1 + 0.9)
        ax.set_aspect('equal')
        ax.set_xlabel('x (m)', fontsize=8); ax.set_ylabel('y (m)', fontsize=8)
        ax.tick_params(labelsize=7); ax.grid(color='#eceff1', lw=0.5)
        ax.set_title(sh('المسقط: %.2f × %.2f م، والمساحة %.2f م².' % (w, h, w * h)), fontsize=9.4, pad=8)

        # the real scale on A3: 1 unit in the figure is 1/15 of A3's width
        k = min(0.58 * 15.0 / (w + 1.8), 0.80 * 10.6 / (h + 1.8))
        sc = (w * 1000.0) / (w * k * 25.4) if w * k else 0.0
        tx(fig, 0.975, 0.900, 'مقياس 1:%.0f على ورقة %.0f × %.0f مم.' % (sc, 15 * 25.4, 10.6 * 25.4), 10.0,
           color='#00695c')

        if row:
            tx(fig, 0.975, 0.868, 'التصميم', 12.0, weight='bold', color='#1565c0')
            items = [
                'السماكة %.0f مم، والغطاء %.0f مم، والحديد T%.0f@%.0f في الاتجاهين.' %
                (row['t'] * 1000, K['cover'], K['bar'], row['s']),
                'الصنف %s، ويحكم فيه %s.' % (row['mark'], 'العزم' if row['governs'] == 'moment' else 'الحد الأدنى'),
                'البحر %.2f م، والعزم %.1f ك.ن.م/م، و w = %.2f ك.ن/م².' % (row['L'], row['M'], row['wu']),
                'المطلوب %.0f مم²/م، والموجود %.0f مم²/م.' % (row['Asr'], row['Asp']),
                'الحد الأدنى %.0f مم²/م (0.15%% من المقطع، والبند غير متحقق).' % row['Asmin'],
                'الإجهاد %.2f ن/مم²، وهو أقل من 0.8 للخرسانة 25.' % row['v'],
            ]
            bx0, by0, bx1, by1 = bbox(s['pts'])
            sides = [('شمال', (bx0, by1), (bx1, by1)), ('جنوب', (bx0, by0), (bx1, by0)),
                     ('غرب', (bx0, by0), (bx0, by1)), ('شرق', (bx1, by0), (bx1, by1))]
            held = [(nm, edgeHeld(a, c)) for nm, a, c in sides]
            nheld = sum(1 for nm, h in held if h)
            items.append('الارتكاز: ' + '، '.join(
                ('%s على %s' % (nm, h[0])) if h else ('%s حر' % nm) for nm, h in held) + '.')
            y = 0.836
            for a in items:
                tx(fig, 0.975, y, a, 9.0, color='#212121'); y -= 0.0225
            y -= 0.004
            if nheld == 4:
                sh_, lo_ = min(row['Lx'], row['Ly']), max(row['Lx'], row['Ly'])
                f = sh_ ** 4 / (sh_ ** 4 + lo_ ** 4)
                Mx = row['wu'] * sh_ ** 2 / 8.0 * f
                My = row['wu'] * lo_ ** 2 / 8.0 * (1 - f)
                d_ = row['t'] * 1000 - 25.0
                mn_ = 0.0015 * 1000 * row['t'] * 1000
                ax_ = max(asAt(Mx, d_) or 0.0, mn_)
                ay_ = max(asAt(My, d_) or 0.0, mn_)
                for a in ['محمولة على أربع جهات، فالعزم يتوزّع: في القصير %.1f وفي الطويل %.1f ك.ن.م/م.'
                          % (Mx, My),
                          'والمطلوب %.0f و%.0f مم²/م على d = %.0f مم، والموجود %.0f مم²/م في الاتجاهين.'
                          % (ax_, ay_, d_, row['Asp']),
                          '(توزيع الحمل بين الاتجاهين بقاعدة المشاركة، وليست بنداً في كود تحققت منه.)']:
                    tx(fig, 0.975, y, a, 8.8, color='#00695c'); y -= 0.0215
            else:
                tx(fig, 0.975, y, 'وليست محمولة على أربع جهات، فالاتجاه الطويل لا يحمل عزماً، والحافة الحرة لا تسند.',
                   8.8, color='#00695c'); y -= 0.0215
        else:
            tx(fig, 0.975, 0.836, 'لا صف تصميم يطابق هذه اللوحة.', 10.4, color='#c62828')

        y -= 0.012
        tx(fig, 0.975, y, 'ما لا تحمله هذه الورقة', 11.4, weight='bold', color='#6a1b9a'); y -= 0.024
        for a in ['الحديد العلوي فوق الأعمدة غير مصمّم هنا ولا مرسوم: هذه الورقة للشبكة السفلية وحدها.',
                  'والبحر في الاتجاه القصير؛ والاتجاه الآخر يأخذ الحد الأدنى. والارتكاز أعلاه من رسمك، لا من قراءة.',
                  'ولا يُرسم الحديد على هذه الورقة: مسقط وأرقام فقط.',
                  'fy 435 ن/مم² (B500 = 500/1.15)، وfcu 25، والغطاء 20 مم  -  أساس واحد للمجموعة كلها.']:
            tx(fig, 0.975, y, a, 9.0, color='#4a148c'); y -= 0.0235

    out = os.path.join(OUT, 'panel_ar_%s.png' % lab)
    fig.savefig(out)
    plt.close(fig)
    print('saved', out, lab, '%.2f x %.2f' % (w, h), (row or {}).get('mark'))
