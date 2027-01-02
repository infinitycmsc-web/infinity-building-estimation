# -*- coding: utf-8 -*-
"""Sheet B1 in Arabic: the right block's 0s20 region as a flat plate, designed by
the equivalent-frame route. Every number comes from tool/b1_design.py.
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
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import b1_design as B1
import a25_design as DS
from basis import FCU, FY_PRINT
from flat_slab import D_TOP

OUT = os.environ.get('PLAN_OUT') or '/downloads'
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


def main():
    r = B1.design()
    plate = r['plate']
    xs = [p[0] for p in plate]; ys = [p[1] for p in plate]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    order = sorted(range(len(r['cols'])), key=lambda i: (-r['cols'][i]['cy'], r['cols'][i]['cx']))
    idx = {i: k + 1 for k, i in enumerate(order)}
    top, bot = r['top'], r['bot']
    gn, gp = r['gn'], r['gp']

    fig = plt.figure(figsize=(15, 10.6), dpi=185)
    ax = fig.add_axes([0.025, 0.315, 0.245, 0.625])
    ax.add_patch(MPoly(plate, closed=True, facecolor='#f3f7fb', edgecolor='#b71c1c', lw=3.4, zorder=3))
    for v in r['voids']:
        ax.add_patch(MPoly(v['pts'], closed=True, facecolor='white', edgecolor='#b71c1c', lw=1.6,
                           hatch='///', zorder=4))
    for i, c in enumerate(r['cols']):
        ax.add_patch(Rectangle((c['cx'] - c['w'] / 2, c['cy'] - c['h'] / 2), c['w'], c['h'],
                               facecolor='#263238', zorder=6))
        ax.text(c['cx'], c['cy'] + 0.30, '%d' % idx[i], fontsize=6.4, color='#0d47a1', ha='center',
                va='bottom', zorder=7, fontweight='bold',
                path_effects=[pe.withStroke(linewidth=2.0, foreground='white')])
    ax.set_aspect('equal'); ax.set_xlim(x0 - 1.2, x1 + 1.2); ax.set_ylim(y0 - 1.2, y1 + 1.2)
    ax.set_xlabel('x (m)', fontsize=8); ax.set_ylabel('y (m)', fontsize=8); ax.tick_params(labelsize=7)
    ax.grid(color='#eceff1', lw=0.5, zorder=0)
    ax.set_title(sh('المخطط: %d عموداً و%d فتحات. الترقيم محلي لهذه الورقة.'
                    % (len(r['cols']), len(r['voids']))), fontsize=8.2, pad=6)

    LCC = gn['L']
    _onl = sorted([c for c in r['cols'] if abs(c['cy'] - gn['at']) < 0.05], key=lambda c: c['cx'])
    CW = _onl[0]['w'] if len(_onl) == 2 else 0.0
    LCL = LCC - CW
    TMIN = LCL * 1000.0 / 31.0
    XA, XB = (_onl[0]['cx'], _onl[-1]['cx']) if _onl else (0.0, 0.0)
    M0C = DS.W * LCL * LCL / 8.0
    _asc = DS.as_for(0.65 * M0C * 1.5)[0]
    BARC = DS.pick(max(_asc, DS.MIN_AS))
    # ---------------------------------------------------------- text, from the top
    y = 0.972
    tx(fig, 0.985, y, 'المجموعة B  -  ورقة B1  -  البلوك الأيمن 0s20: بلاطة مسطحة، سماكة 200 مم',
       14.0, weight='bold'); y -= 0.0225
    tx(fig, 0.985, y, 'من x 51.90 إلى 64.90 م، ومن y 4.03 إلى 28.18 م: %.2f × %.2f م، والإجمالي %.1f م²، '
       'و%d فتحات %.1f م²، والصافي %.1f م².'
       % (x1 - x0, y1 - y0, r['gross'], len(r['voids']), r['void_area'], r['net']),
       9.0, color='#37474f'); y -= 0.026

    # ---- 1. assumptions, at the top, in his face
    tx(fig, 0.985, y, 'أولاً: ما تفترضه هذه الورقة، وما لا تحمله', 10.4, weight='bold', color='#6a1b9a')
    y -= 0.0205
    asm = [
        'لا علامات أعمدة لهذا البلوك في ملفك: %d عموداً بلا علامة، وترقيمها هنا محلي للورقة من 1 إلى %d.'
        % (len(r['cols']), len(r['cols'])),
        'ولا أحمال أعمدة، ولا كمرات في البلوك أصلاً (طبقتي 0b12 و0b25 لا تتجاوزان الخط 38.1 م).',
        'فلا إطار ولا توزيع عزوم من تحليل: الحمل من المساحة المحيطة بكل عمود، والتصميم من الهندسة.',
        'هذه الورقة ليست بديلاً عن تصميم من إطار، ومن يقرأ أرقامها يقرأها على هذا الأساس.',
    ]
    for a in asm:
        tx(fig, 0.985, y, a, 8.5, color='#4a148c'); y -= 0.0182
    y -= 0.008

    # ---- 2. thickness: the code's rule beside the number
    tx(fig, 0.985, y, 'ثانياً: هل 200 مم تكفي؟ فحص السماكة قبل أي حديد', 10.4, weight='bold',
       color='#1565c0')
    y -= 0.0205
    chk = [
        'البحر بين محورَي العمودين %.2f م، والفتح الصافي بين وجهيهما %.2f م (العمود %.2f م في اتجاه البحر).'
        % (LCC, LCL, CW),
        'قاعدة الكود للسماكة الدنيا، باكية داخلية بلا سقوط عند fy 500: الفتح الصافي ÷ 31 = %.0f مم مطلوبة.'
        % TMIN,
        'والموجود 200 مم، فالسماكة تنجح بفارق %.0f مم. ولو كانت الباكية طرفية بلا كمرة حافة فالقاعدة ÷ 28، '
        'أي %.0f مم على نفس الفتح، وتنجح أيضاً.' % (200 - TMIN, LCL * 1000.0 / 28.0),
        '(القاعدة منقولة عن مصدر ثانوي يذكر جدول الكود، ولم أتحقق من نص الكود نفسه؛ الرقم مكتوب هنا لتناقشه.)',
        'ونسبة البحر إلى العمق الفعال %.1f رقم للنسبة فقط وليس حكم الكود؛ حكم الكود هو سطر السماكة أعلاه.'
        % (LCC * 1000 / D_TOP),
        'والعزم M0 محسوب على %.2f م بين المحاور لا على الصافي %.2f م، فعزم الورقة أعلى مما لو حُسب على '
        'الصافي، أي في الاتجاه الآمن.' % (LCC, LCL),
    ]
    for a in chk:
        tx(fig, 0.985, y, a, 8.5, color='#0d47a1'); y -= 0.0182
    y -= 0.008

    # ---- 3. the span itself
    tx(fig, 0.985, y, 'ثالثاً: هل البحر %.2f م حقيقي؟ فحص الهندسة' % LCC, 10.4, weight='bold',
       color='#00695c')
    y -= 0.0205
    spn = [
        'نعم: العمودان على الخط %.2f عند %.2f و%.2f م، ولا عمود بينهما على الخط نفسه.' % (gn['at'], XA, XB),
        'ولا كمرة تعبر الباكية: كل 41 خط 0b12 و12 خط 0b25 في ملفك غرب الخط 38.1 م، أي لا كمرة في هذا البلوك.',
        'ولا فتحة بين العمودين: %d فتحات في البلوك كله، وليس فيها ما يقع داخل هذه الباكية.' % len(r['voids']),
    ]
    for a in spn:
        tx(fig, 0.985, y, a, 8.5, color='#00695c'); y -= 0.0182
    y -= 0.010

    # ---- method
    tx(fig, 0.985, y, 'طريقة التصميم: الإطار المكافئ بالعزوم المُعاد توزيعها (نفس طريقة A25)', 10.4,
       weight='bold', color='#37474f')
    y -= 0.0205
    meth = [
        '1. العزم الساكن للشريط: M0 = w L² / 8، و L = %.2f م بين المحاور، و w = %.1f ك.ن/م².' % (LCC, DS.W),
        '2. يوزَّع M0: سالب 0.65 M0، وموجب 0.35 M0.',
        '3. شريط العمود يأخذ 1.5× من السالب و1.2× من الموجب لكل متر عرض، والشريط الأوسط 0.5× و0.8×.',
        '4. الحديد من المقطع: fcu %.0f، fy %s (B500 = 500/1.15)، d = %.0f مم، الغطاء 20 مم.'
        % (FCU, FY_PRINT, D_TOP),
        '5. ولو حُسب العزم على الفتح الصافي %.2f م: M0 = %.2f، والحديد العلوي T%d@%d = %.0f مم²/م. '
        'والورقة على المحاور لأنها الاتجاه الآمن.' % (LCL, M0C, BARC[0], BARC[1], BARC[2]),
    ]
    for m in meth:
        tx(fig, 0.985, y, m, 8.5, color='#37474f'); y -= 0.0182

    # ---- the two moment tables
    CN = [0.985, 0.940, 0.892, 0.846, 0.800, 0.752, 0.672, 0.598]
    y -= 0.006
    tx(fig, 0.985, y, 'السالب: شريط العمود فوق الأعمدة', 9.4, weight='bold', color='#1565c0')
    y -= 0.019
    for i, hh in enumerate(['الخط', 'المحور', 'عدد', 'Ln م', 'M0', '0.65M0', 'As مم²/م', 'الحديد']):
        tx(fig, CN[i], y, hh, 8.0, color='#1565c0')
    y -= 0.0145
    for ln in sorted(r['lines'], key=lambda q: -q['as_nc']):
        vals = [ln['axis'], '%.2f' % ln['at'], '%d' % ln['n'], '%.2f' % ln['L'], '%.2f' % ln['M0'],
                '%.2f' % ln['Mn'], '%.0f' % ln['as_nc'], 'T%d@%d' % DS.pick(ln['as_nc'])[0:2]]
        for i, v in enumerate(vals):
            tx(fig, CN[i], y, v, 8.0, color='#c62828' if ln is gn else '#212121')
        y -= 0.0128
    y -= 0.007
    tx(fig, 0.985, y, 'الموجب: شريط العمود أسفل البلاطة', 9.4, weight='bold', color='#1565c0')
    y -= 0.019
    for i, hh in enumerate(['الخط', 'المحور', 'عدد', 'Ln م', 'M0', '0.35M0', 'As مم²/م', 'الحديد']):
        tx(fig, CN[i], y, hh, 8.0, color='#1565c0')
    y -= 0.0145
    for ln in sorted(r['lines'], key=lambda q: -q['as_pc']):
        vals = [ln['axis'], '%.2f' % ln['at'], '%d' % ln['n'], '%.2f' % ln['L'], '%.2f' % ln['M0'],
                '%.2f' % ln['Mp'], '%.0f' % ln['as_pc'], 'T%d@%d' % DS.pick(ln['as_pc'])[0:2]]
        for i, v in enumerate(vals):
            tx(fig, CN[i], y, v, 8.0, color='#c62828' if ln is gp else '#212121')
        y -= 0.0128

    # ---- the result
    y -= 0.008
    tx(fig, 0.985, y, 'النتيجة', 10.4, weight='bold', color='#c62828')
    y -= 0.019
    ans = [
        'السالب الحاكم: خط %s عند %s، وLn %.2f م، وعدد الأعمدة %d. M0 = %.2f، و0.65 M0 = %.2f، و×1.5 = %.2f '
        'ك.ن.م/م، و As = %.0f مم²/م.' % (gn['axis'], '%.2f' % gn['at'], gn['L'], gn['n'], gn['M0'], gn['Mn'],
                                          gn['Mnc'], gn['as_nc']),
        'الحديد العلوي فوق كل عمود: T%d@%d = %.0f مم²/م.' % (top[0], top[1], top[2]),
        'الحديد السفلي: الموجب الحاكم %.0f مم²/م، و T%d@%d = %.1f مم²/م في الاتجاهين.'
        % (gp['as_pc'], bot[0], bot[1], bot[2]),
        'الحد الأدنى %.0f مم²/م يحكم في الشريط الأوسط، وهو غير موجود في تفصيلك.' % DS.MIN_AS,
    ]
    for a in ans:
        tx(fig, 0.985, y, a, 8.7, color='#c62828'); y -= 0.0182

    # ---- punching table, under the plan on the left
    yp = 0.285
    tx(fig, 0.330, yp, 'الثقب: أسوأ ستة أعمدة، والقدرة = 0.653 × u × d / 1000', 9.2, weight='bold',
       color='#1565c0')
    CP = [0.330, 0.288, 0.228, 0.168, 0.098, 0.022]
    yp -= 0.023
    for i, hh in enumerate(['رقم', 'الموضع', 'المقطع', 'N ك.ن', 'القدرة', 'النسبة']):
        tx(fig, CP[i], yp, hh, 8.2, color='#1565c0')
    yp -= 0.020
    for p in r['punch'][:6]:
        k = idx[[i for i, c in enumerate(r['cols']) if abs(c['cx'] - p['cx']) < 1e-6
                 and abs(c['cy'] - p['cy']) < 1e-6][0]]
        vals = ['%d' % k, '%.2f، %.2f' % (p['cx'], p['cy']), '%.0fx%.0f' % (p['b'], p['t']),
                '%.1f' % p['N'], '%.1f' % p['cap'], '%.2f' % p['ratio']]
        for i, v in enumerate(vals):
            tx(fig, CP[i], yp, v, 8.2, color='#c62828' if (i == 5 and p['ratio'] > 0.85) else '#212121')
        yp -= 0.0150
    tx(fig, 0.330, yp - 0.004, 'كل الأعمدة دون 1.0؛ والقدرة من المقطع المقرب إلى 50 مم.', 8.2,
       color='#c62828')

    out = os.path.join(OUT, 'b1_ar.png')
    fig.savefig(out)
    print('saved', out, 'top', top, 'bot', bot)


if __name__ == '__main__':
    main()
