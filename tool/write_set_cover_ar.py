# -*- coding: utf-8 -*-
"""The set cover in Arabic, with the numbering the set will carry.

He asked for the design in Arabic; the covers were still English. This draws the
cover with the same treatment as A25a: Arabic labels, Latin digits, formulas and
bar designations Latin because reshaping a formula reverses it.

Numbering, and why: the plate sheet he was sent at 2:36 is A25 and its comb detail
is A25a, so no panel may carry those numbers. The panel list also carried one
outline twice - 0s14 panels at (26.677, 19.815)-(31.67, 22.82) appear as two
entries with the same four corners in reverse order - so that is one panel, not two.

  A0        cover
  A1..A23   23 real panels, one sheet each, in the same order as before the merge
  A24       the 0s14 outline that is 3.51 x 0.00 m: a line, not a panel
  A25       the left 0s20 flat plate (already delivered)
  A25a      the comb at the south free edge (already delivered)

Set B: B0 cover, B1 the right 0s20 flat plate.
"""
import json, math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle
from matplotlib.font_manager import FontProperties
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

_FP = None
for c in ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
          '/usr/local/lib/python3.10/dist-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans.ttf']:
    if os.path.exists(c):
        _FP = FontProperties(fname=c)
        break


def shaped(t):
    if _FP is not None and any('\u0600' <= ch <= '\u06ff' for ch in t):
        return get_display(arabic_reshaper.reshape(t))
    return t


def tx(fig, x, y, s, fs, color='black', ha='left', weight='normal', va='baseline'):
    fig.text(x, y, shaped(s), fontsize=fs, color=color, ha=ha, va=va, fontweight=weight,
             fontproperties=_FP if _FP is not None else None)


def panel_rows():
    """The panel list, with the duplicate outline merged and the numbering applied."""
    geo = D('plan_geometry.json')
    des = D('slab_design.json')
    panels = [s for s in geo['slabs'] if s['layer'] in ('0s12', '0s14')]
    panels.sort(key=lambda s: (-round(max(p[1] for p in s['pts']), 1), min(p[0] for p in s['pts'])))
    rows, seen = [], {}
    for s in panels:
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        w, h = max(xs) - min(xs), max(ys) - min(ys)
        key = (round(min(xs), 2), round(min(ys), 2), round(w, 2), round(h, 2))
        if key in seen:                       # the same rectangle drawn twice
            seen[key]['dupes'].append(s['layer'])
            continue
        r = None
        if w >= 0.05 and h >= 0.05:
            for q in des['panels']:
                if (abs(q['Lx'] - w) < 0.03 and abs(q['Ly'] - h) < 0.03) or \
                   (abs(q['Lx'] - h) < 0.03 and abs(q['Ly'] - w) < 0.03):
                    r = q; break
        rec = dict(layer=s['layer'], w=w, h=h, r=r, dupes=[])
        seen[key] = rec
        rows.append(rec)
    # the outline that is a line goes last, so the panels run A1..A23 in reading
    # order and the oddity is the last sheet of the set, not one in the middle
    rows = [r for r in rows if r['r']] + [r for r in rows if not r['r']]
    for i, rec in enumerate(rows):
        rec['no'] = 'A%d' % (i + 1)
    return rows


def cover(setname):
    rows = panel_rows()
    npan = sum(1 for r in rows if r['r'])
    nline = sum(1 for r in rows if not r['r'])
    fig = plt.figure(figsize=(15.0, 10.4), dpi=185)
    if setname == 'A':
        tx(fig, 0.97, 0.955, 'المجموعة A  -  البلوك الأيسر  -  بلاطات صلبة على كمرات', 17.0,
           ha='right', weight='bold')
        tx(fig, 0.97, 0.918, 'غلاف المجموعة A. يتبع هذا الغلاف %d ورقة مرقمة: %d لوحة، و%d خط ليس لوحة، '
           'ثم ورقة البلاطة المسطحة A25 وتفصيل الشوكة A25a.' % (len(rows) + 2, npan, nline),
           10.2, ha='right', color='#37474f')
        tx(fig, 0.97, 0.896, 'غطاء البلاطة 20 مم، fy 435 ن/مم² (B500 = 500/1.15)، fcu 25  -  أساس واحد للمجموعة كلها.',
           10.2, ha='right', color='#00695c')
        hdr = ['الورقة', 'الطبقة', 'العرض م', 'الطول م', 'السماكة مم', 'العلامة',
               'الحديد', 'As المطلوب', 'As الموجود', 'الذي يحكم']
        colx = [0.955, 0.895, 0.835, 0.780, 0.725, 0.665, 0.600, 0.520, 0.450, 0.380]
        y = 0.868
        for h, x in zip(hdr, colx):
            tx(fig, x, y, h, 9.4, ha='right', color='#1565c0', weight='bold')
        y -= 0.008
        fig.add_artist(plt.Line2D([0.03, 0.97], [y, y], color='#1565c0', lw=1.2))
        y -= 0.021
        for rec in rows:
            r = rec['r']
            vals = [rec['no'], rec['layer'], '%.2f' % rec['w'], '%.2f' % rec['h'],
                    ('%.0f' % (r['t'] * 1000)) if r else '—',
                    r['mark'] if r else 'خط',
                    ('T10@%.0f' % r['s']) if r else 'لا لوحة',
                    ('%.0f' % r['Asr']) if r else '—',
                    ('%.0f' % r['Asp']) if r else '—',
                    {'moment': 'عزم', 'minimum': 'الحد الأدنى'}.get(r['governs'], r['governs']) if r else 'بلا تصميم']
            for v, x in zip(vals, colx):
                tx(fig, x, y, v, 9.4, ha='right',
                   color='#c62828' if (not r and v not in ('—',)) else 'black')
            y -= 0.0225
        notes = [
            'اللوحة A8 كانت مرسومة مرتين في ملفه: نفس الأركان الأربعة بترتيب معاكس، فدُمجت في ورقة واحدة.',
            'الخط 0s14 بطول 3.51 × 0.00 م ليس لوحة: يحمل ورقة تقول ذلك، ويحتفظ برقمه حتى لا يسقط رقم من المجموعة.',
            'الغطاء 20 مم، والحد الأدنى للحديد 0.15 في المئة. الحديد كله T10@200 في الاتجاهين.',
            'الحديد العلوي فوق الأعمدة ليس في هذا التصميم: المجموعة شبكة سفلية، والورقة تقول ذلك.',
            'ورقة البلاطة المسطحة A25 وتفصيل الشوكة A25a ورقتان منفصلتان، ورقمهما لا يتكرر مع أي لوحة.',
            'كمرات البلوك الأيسر ورقة منفصلة، ولم تُرسم بعد: مخططه يسمّي أعمدة غير موجودة عند 13 نقطة.',
        ]
        y -= 0.012
        for n in notes:
            tx(fig, 0.97, y, n, 9.6, ha='right', color='#37474f')
            y -= 0.0215
    else:
        tx(fig, 0.97, 0.955, 'المجموعة B  -  البلوك الأيمن  -  بلاطة مسطحة', 17.0, ha='right', weight='bold')
        tx(fig, 0.97, 0.918, 'غلاف المجموعة B. يتبع هذا الغلاف ورقة واحدة مرقمة: B1، البلاطة المسطحة 0s20.', 10.2,
           ha='right', color='#37474f')
        tx(fig, 0.97, 0.896, 'fy 435 ن/مم² (B500 = 500/1.15)، fcu 25  -  أساس واحد للمجموعة كلها.',
           10.2, ha='right', color='#00695c')
        notes = [
            'البلاطة: صندوق 13.00 × 24.15 م، والمساحة الفعلية 297 م².',
            'السماكة 200 مم، والعمق الفعال d = 172 مم، والشبكة السفلية والعلوية مصممتان على 435.',
            'الاختراق: أسوأ عمود C58، الحمل 176 ك.ن مقابل قدرة 257 ك.ن، والنسبة 0.68 عند سماكة 200 مم.',
            'ورقة B1 موقوفة: الحديد العلوي المطبوع عليها 3T16/m = 603 مم²/م أقل من المطلوب 955 مم²/م،',
            'وتُصحَّح مع A25 بعد اختياره لطريقة العزم. لا تُصدر هذه المجموعة قبل ذلك.',
            'الحديد العلوي فوق الأعمدة لم يُرسم بعد على أي ورقة.',
        ]
        y = 0.840
        for n in notes:
            tx(fig, 0.97, y, n, 10.2, ha='right', color='#37474f')
            y -= 0.028
    out = os.path.join(OUT, 'set_%s_cover_ar.png' % setname)
    fig.savefig(out)
    print('saved', out, 'rows', len(rows) if setname == 'A' else 1)
    return rows


if __name__ == '__main__':
    rows = cover('A')
    for r in rows:
        print(r['no'], r['layer'], '%.2f x %.2f' % (r['w'], r['h']), r['r']['mark'] if r['r'] else 'LINE',
              'dupes=%s' % r['dupes'] if r['dupes'] else '')
    cover('B')
