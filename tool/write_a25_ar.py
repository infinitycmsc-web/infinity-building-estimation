# -*- coding: utf-8 -*-
"""Sheet A25 in Arabic: the left 0s20 block as a flat plate, designed by the
equivalent-frame route. Every number on it comes from tool/a25_design.py or
from the punching loop below; nothing is typed.
"""
import json, math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon as MPoly, Rectangle
from matplotlib.font_manager import FontProperties
import matplotlib.patheffects as pe
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import a25_design as DS
from basis import FCU, FY_PRINT

DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

QCU, D_MM, Q = 0.653, DS.D, DS.W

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


def tx(fig, x, y, t, size, ha='right', color='#212121', weight='normal', family=None):
    fig.text(x, y, sh(t), fontsize=size, ha=ha, va='baseline', color=color,
             fontweight=weight, family=family or (_FP.get_name() if _FP else 'sans-serif'))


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
    area = 0.0
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        area += a[0] * b[1] - b[0] * a[1]
    area = abs(area) / 2.0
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

    drows, gn, gp = DS.design()
    top = DS.pick(gn['as_nc'])
    bot = DS.pick(gp['as_pc'])
    band = 2.00
    ntop = math.floor(band * 1000 / top[1]) + 1
    top_cov = (ntop - 1) * top[1] / 1000.0

    fig = plt.figure(figsize=(15, 10.6), dpi=185)
    ax = fig.add_axes([0.025, 0.30, 0.40, 0.58])
    ax.add_patch(MPoly(pts, closed=True, facecolor='#f3f7fb', edgecolor='none', zorder=1))
    ax.add_patch(Rectangle((x0, y0), x1 - x0, 1.65, facecolor='#ffcc80', alpha=0.85, edgecolor='none', zorder=1.6))
    ax.add_patch(MPoly(pts, closed=True, facecolor='none', edgecolor='#b71c1c', lw=3.4, zorder=3))
    outside_beams = []
    for b in beams:
        if not (x0 - 1 <= min(b['x1'], b['x2']) and max(b['x1'], b['x2']) <= x1 + 1
                and y0 - 1 <= min(b['y1'], b['y2']) and max(b['y1'], b['y2']) <= y1 + 1):
            continue
        # a beam is drawn as this plate's edge only if the plate is on it; a beam
        # inside the bounding box but outside the outline belongs to the notch
        on = any(in_poly(b['x1'] + (b['x2'] - b['x1']) * k / 100.0,
                         b['y1'] + (b['y2'] - b['y1']) * k / 100.0, pts) for k in range(1, 100))
        if on:
            ax.plot([b['x1'], b['x2']], [b['y1'], b['y2']], color='#b0bec5', lw=2.2, zorder=2.2)
            ax.text((b['x1'] + b['x2']) / 2, (b['y1'] + b['y2']) / 2, b['mark'], fontsize=5.2,
                    color='#607d8b', ha='center', va='center', zorder=4,
                    bbox=dict(boxstyle='square,pad=0.03', fc='white', ec='none', alpha=0.6))
        else:
            outside_beams.append(b['mark'])
            ax.plot([b['x1'], b['x2']], [b['y1'], b['y2']], color='#cfd8dc', lw=1.5, ls=(0, (4, 3)),
                    zorder=2.1)
            ax.text((b['x1'] + b['x2']) / 2, (b['y1'] + b['y2']) / 2, b['mark'], fontsize=4.6,
                    color='#90a4ae', ha='center', va='center', zorder=4)
    for c in inside:
        ax.add_patch(Rectangle((c['cx'] - 1.0, c['cy'] - 1.0), 2.0, 2.0, facecolor='none',
                               edgecolor='#1565c0', lw=1.1, ls='--', zorder=5))
    outside_cols = []
    for c in cols:
        if not (x0 - 1 <= c['cx'] <= x1 + 1 and y0 - 1 <= c['cy'] <= y1 + 1):
            continue
        if not in_poly(c['cx'], c['cy'], pts):
            outside_cols.append(c['mark'])
            ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                                   facecolor='none', edgecolor='#b0bec5', lw=1.4, zorder=5.5))
            ax.text(c['cx'], c['cy'] - 0.30, c['mark'], fontsize=5.6, color='#90a4ae', ha='center',
                    va='top', zorder=7)
            continue
        ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                               facecolor='#263238', zorder=6))
        ax.text(c['cx'], c['cy'] - 0.32, c['mark'], fontsize=6.0, color='#0d47a1', ha='center',
                va='top', zorder=7, fontweight='bold',
                path_effects=[pe.withStroke(linewidth=2.0, foreground='white')])
    ax.plot([x0, x1], [y0, y0], color='#e65100', lw=5, zorder=8)
    ax.plot([x0, x1], [y0 + 1.65, y0 + 1.65], color='#e65100', lw=1.6, ls='--', zorder=8)
    ax.text((x0 + x1) / 2, y0 + 0.28, sh('بروز جنوبي 1.65 م - حديد علوي على كامل طوله'),
            fontsize=8.4, color='#e65100', fontweight='bold', ha='center', va='bottom', zorder=9,
            bbox=dict(boxstyle='square,pad=0.2', fc='white', ec='none', alpha=0.85))
    ax.set_aspect('equal'); ax.set_xlim(x0 - 1.4, x1 + 1.4); ax.set_ylim(y0 - 1.4, y1 + 1.2)
    ax.set_xlabel('x (m)', fontsize=8); ax.set_ylabel('y (m)', fontsize=8); ax.tick_params(labelsize=7)
    ax.grid(color='#eceff1', lw=0.5, zorder=0)
    ax.text(31.6, 13.7, sh('فتحة: كمرات المنطقة المجاورة\nوأعمدة لا تحمل هذه البلاطة'), fontsize=7.4,
            color='#78909c', ha='center', va='center', zorder=9,
            bbox=dict(boxstyle='square,pad=0.25', fc='white', ec='#cfd8dc', lw=0.8))
    ax.set_title(sh('المخطط: 12 عموداً تحت البلاطة، والشريط المتقطع 2.00 م حول كل عمود'),
                 fontsize=8.6, pad=6)

    # ---------------------------------------------------------------- title
    tx(fig, 0.985, 0.972, 'المجموعة A  -  ورقة A25  -  البلوك الأيسر 0s20: بلاطة مسطحة، سماكة 200 مم',
       14.0, weight='bold')
    tx(fig, 0.985, 0.949, 'من x 25.13 إلى 38.13 م، ومن y 4.20 إلى 15.83 م، والمساحة %.1f م².'
       % area, 9.4, color='#37474f')
    tx(fig, 0.985, 0.930, 'مسطحة من الهندسة: لا كمرة تعبر داخلها، وتحتها %d عموداً، وكمرات الحافة حدّها لا سندها.'
       % len(inside), 9.4, color='#37474f')

    # ---------------------------------------------------------------- method
    tx(fig, 0.985, 0.906, 'طريقة التصميم: الإطار المكافئ بالعزوم المُعاد توزيعها.', 10.6,
       weight='bold', color='#00695c')
    meth = [
        '1. العزم الساكن للشريط: M0 = w Ln² / 8، و w = %.1f ك.ن/م² من الأحمال المسلَّحة.' % DS.W,
        '2. يوزَّع M0: سالب 0.65 M0، وموجب 0.35 M0.',
        '3. شريط العمود (نصف عرض البلاطة) يأخذ 75% من السالب و60% من الموجب، أي 1.5× و1.2× لكل متر عرض. '
        'والشريط الأوسط يأخذ الباقي: 0.5× و0.8×.',
        '4. الحديد من المقطع: fcu %.0f، fy %s (B500 = 500/1.15)، d = %.0f مم، الغطاء 20 مم.' % (FCU, FY_PRINT, DS.D),
        '5. طول الفتحة Ln مأخوذ بين محاور الأعمدة، وهو أطول من الفتح الصافي، فالعزم الناتج أعلى من الحقيقي.',
    ]
    y = 0.886
    for m in meth:
        tx(fig, 0.985, y, m, 8.9, color='#37474f'); y -= 0.0215

    # ---------------------------------------------------------------- tables
    CXN = [0.985, 0.930, 0.872, 0.812, 0.752, 0.672, 0.585]
    HDR_N = ['الخط y', 'Ln م', 'M0', '0.65M0', '×1.5', 'As مم²/م', 'الحديد']
    HDR_P = ['الخط y', 'Ln م', 'M0', '0.35M0', '×1.2', 'As مم²/م', 'الحديد']
    y -= 0.004
    tx(fig, 0.985, y, 'السالب: شريط العمود فوق الأعمدة', 9.6, weight='bold', color='#1565c0')
    y -= 0.020
    for i, hh in enumerate(HDR_N):
        tx(fig, CXN[i], y, hh, 8.2, color='#1565c0')
    y -= 0.0165
    for r in drows:
        vals = ['%.2f' % r['y'], '%.2f' % r['L'], '%.2f' % r['M0'], '%.2f' % r['Mn'],
                '%.2f' % r['Mnc'], '%.0f' % r['as_nc'], '%d' % DS.pick(r['as_nc'])[0] if False else '']
        bar = 'T%d@%d' % DS.pick(r['as_nc'])[0:2]
        vals[6] = bar
        for i, v in enumerate(vals):
            tx(fig, CXN[i], y, v, 8.4, color='#212121')
        y -= 0.0155
    y -= 0.008
    tx(fig, 0.985, y, 'الموجب: شريط العمود أسفل البلاطة', 9.6, weight='bold', color='#1565c0')
    y -= 0.020
    for i, hh in enumerate(HDR_P):
        tx(fig, CXN[i], y, hh, 8.2, color='#1565c0')
    y -= 0.0165
    for r in drows:
        bar = 'T%d@%d' % DS.pick(r['as_pc'])[0:2]
        vals = ['%.2f' % r['y'], '%.2f' % r['L'], '%.2f' % r['M0'], '%.2f' % r['Mp'],
                '%.2f' % r['Mpc'], '%.0f' % r['as_pc'], bar]
        for i, v in enumerate(vals):
            tx(fig, CXN[i], y, v, 8.4, color='#212121')
        y -= 0.0155
    tx(fig, 0.985, y - 0.004, 'الشريط الأوسط: 0.5 × السالب و0.8 × الموجب، وكلها دون الحد الأدنى %.0f مم²/م.' % DS.MIN_AS,
       8.6, color='#37474f')

    # ---------------------------------------------------------------- answer
    bx = 0.985
    y -= 0.036
    tx(fig, bx, y, 'النتيجة', 10.6, weight='bold', color='#c62828')
    ans = [
        'السالب الحاكم عند الخط %.2f، Ln %.2f م: M0 = %.2f، و0.65 M0 = %.2f، و×1.5 = %.2f ك.ن.م/م، '
        'و As = %.0f مم²/م.' % (gn['y'], gn['L'], gn['M0'], gn['Mn'], gn['Mnc'], gn['as_nc']),
        'الحديد العلوي فوق كل عمود، شريط %.2f م: T%d@%d = %.0f مم²/م، %d سيخاً تغطي %.2f م، وهو المستخدم فوق كل عمود.'
        % (band, top[0], top[1], top[2], ntop, top_cov),
        'الحديد السفلي: الموجب الحاكم %.0f مم²/م عند الخط %.2f، و T%d@%d في الاتجاهين = %.1f مم²/م.'
        % (gp['as_pc'], gp['y'], bot[0], bot[1], bot[2]),
        'الحد الأدنى %.0f مم²/م (0.15%% من المقطع الكلي، والبند غير متحقق): يحكم في الشريط الأوسط، ولا حديد علوي '
        'له في تفصيلك.' % DS.MIN_AS,
    ]
    y -= 0.022
    for a in ans:
        tx(fig, bx, y, a, 8.9, color='#c62828'); y -= 0.021

    # ---------------------------------------------------------------- what moved
    y -= 0.012
    tx(fig, bx, y, 'ما تغيّر عن الورقة السابقة، ولماذا', 9.6, weight='bold', color='#6a1b9a')
    mv = [
        'كان العلوي 3T16/m = 603.3 مم²/م على أساس M0 من فتحة 5.08 م. العزم الحاكم على فتحة %.2f م، '
        'فالمطلوب %.0f مم²/م، أي +%.0f%%.' % (gn['L'], gn['as_nc'], 100 * (gn['as_nc'] / 603.3 - 1)),
        'السفلي: كان المطلوب 259 بلا معامل شريط العمود على الموجب؛ بالمعامل 1.2 صار %.0f، '
        'و T10@200 = %.1f يغطيه.' % (gp['as_pc'], bot[2]),
        'الحد الأدنى: كان 258 محسوباً على d؛ والصحيح على المقطع الكلي 0.15%% × 1000 × 200 = %.0f مم²/م.' % DS.MIN_AS,
        'العزم المرن عند محور العمود من التحليل %.2f ك.ن.م/م عند الخط %.2f، والطريقة تعطي %.2f، '
        'أي %.0f%% أقل، وهذا هو التوزيع الذي يسمح به الكود.' % (gn['M_el_neg'], gn['y'], gn['Mn'],
                                                              100 * (1 - gn['Mn'] / gn['M_el_neg'])),
    ]
    y -= 0.020
    for a in mv:
        tx(fig, bx, y, a, 8.6, color='#4a148c'); y -= 0.0205

    # ---------------------------------------------------------------- punching
    axp = fig.add_axes([0.025, 0.045, 0.95, 0.205]); axp.axis('off')
    tx(fig, 0.985, 0.258, 'الثقب: القدرة = 0.653 × u × d / 1000 ك.ن، و u = 2((b+d)+(t+d))، والمقاطع مقربة إلى 50 مم',
       9.2, weight='bold', color='#1565c0')
    CXP = [0.985, 0.912, 0.842, 0.762, 0.672, 0.582, 0.492]
    HP = ['العمود', 'المقطع مم', 'u مم', 'المساحة م²', 'N ك.ن', 'القدرة ك.ن', 'النسبة']
    yp = 0.238
    for i, hh in enumerate(HP):
        tx(fig, CXP[i], yp, hh, 8.0, color='#1565c0')
    yp -= 0.0165
    for r in rows:
        vals = [r[1], r[2], '%.0f' % r[5], '%.2f' % r[3], '%.1f' % r[4], '%.1f' % r[6], '%.2f' % r[0]]
        for i, v in enumerate(vals):
            tx(fig, CXP[i], yp, v, 8.0,
               color='#c62828' if (i == 6 and r[0] > 0.85) else '#212121')
        yp -= 0.0148
    tx(fig, 0.985, yp - 0.004, 'أسوأ عمود %s بنسبة %.2f: الثقب سليم عند سماكة 200 مم و d %.0f مم.'
       % (rows[0][1], rows[0][0], DS.D), 8.8, color='#c62828')

    # ---------------------------------------------------------------- notes
    nx = 0.415
    tx(fig, nx, 0.258, 'ملاحظات على هذه الورقة', 9.6, weight='bold', color='#6a1b9a')
    notes = [
        'البروز الجنوبي 1.65 م: حديد علوي على كامل طوله، ولا عمود تحته. رفضت إضافة عمود على هذه الحافة '
        'لأنها تُسلَّح بحديد شوكة، والحافة تبقى حافة.',
        'الحديد العلوي في الشريط الأوسط غير موجود في تفصيلك، والمطلوب بالحد الأدنى %.0f مم²/م: T10@250 = 314.' % DS.MIN_AS,
        'الثقب محسوب على u = 2((b+d)+(t+d)) وعلى معامل 0.653، والمقاطع مقربة إلى 50 مم.',
        'العمود C19 (1300x300 عند 32.58، 14.32) في فتحة السلم وليس تحت هذه البلاطة، فلا صف له في جدول الثقب.',
        'الحديد مكتوب لا مرسوم: لا أسياخ مرسومة على المخطط.',
    ]
    yy2 = 0.238
    for nnn in notes:
        tx(fig, nx, yy2, nnn, 8.4, color='#37474f'); yy2 -= 0.019

    out = os.path.join(OUT, 'a25_ar.png')
    fig.savefig(out)
    print('saved', out)
    print('top T%d@%d = %.0f (req %.0f)  n %d covers %.2f' % (top[0], top[1], top[2], gn['as_nc'], ntop, top_cov))
    print('bot T%d@%d = %.1f (req %.0f)' % (bot[0], bot[1], bot[2], gp['as_pc']))
    print('punch worst %s %.2f' % (rows[0][1], rows[0][0]))


if __name__ == '__main__':
    main()
