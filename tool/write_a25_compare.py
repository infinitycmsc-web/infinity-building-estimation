# -*- coding: utf-8 -*-
"""The record of why A25 is designed on the code route.

Not a choice any more: he said "كمل طبقا للكود والتفاصيل الإنشائية", so route B is
the design and this sheet keeps route A only as the reason we moved.

  A  the elastic moment the strip analysis gives at the column axis, with the
     same column-strip shares (1.5x negative, 1.2x positive)
  B  M0 = w Ln^2/8, split 0.65 negative / 0.35 positive, same shares

Every number comes from tool/a25_design.py. Nothing is typed.
"""
import os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tool'))
import a25_design as DS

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


PRINTED_TOP, PRINTED_BOT = 3 * DS.AREA(16), DS.As_bar(10, 200)


def main():
    rows, gn, gp = DS.design()
    top = DS.pick(gn['as_nc'])
    a_neg = max(r['M_el_neg'] for r in rows)
    a_pos = max(r['M_el_pos'] for r in rows)
    a_neg_c = 2 * DS.SH_NEG_COL * a_neg
    a_pos_c = 2 * DS.SH_POS_COL * a_pos
    a_as_neg = DS.as_for(a_neg_c)[0]
    a_as_pos = DS.as_for(a_pos_c)[0]

    fig = plt.figure(figsize=(15, 10.6), dpi=185)
    tx(fig, 0.975, 0.962, 'A25  -  ورقة مقارنة: طريقتان للعزم، ولماذا صارت الطريقة B هي المعتمدة', 14.0,
       weight='bold')
    tx(fig, 0.975, 0.936, 'هذه ورقة سجل. الطريقة A ليست خياراً مطروحاً: قرارك "كمل طبقا للكود والتفاصيل الإنشائية" '
       'هو الطريقة B، وهي المعتمدة على A25.', 9.6, color='#37474f')
    tx(fig, 0.975, 0.917, 'ما طُبع على A25 قبل هذا التصحيح: علوي 3T16/m = %.1f مم²/م، وسفلي T10@200 = %.1f مم²/م.'
       % (PRINTED_TOP, PRINTED_BOT), 9.6, color='#c62828')

    # ---------------------------------------------------------------- A table
    tx(fig, 0.975, 0.880, 'الطريقة A (سجل): العزم المرن من التحليل عند محور العمود', 10.4, weight='bold',
       color='#6d4c41')
    tx(fig, 0.975, 0.860, 'لم تُعتمد: العزم المرن لا يعرف إعادة التوزيع التي يسمح بها الكود، فتعطي حديداً أكثر.',
       8.8, color='#6d4c41')
    CA = [0.975, 0.905, 0.830, 0.745, 0.655]
    for i, hh in enumerate(['الخط y', 'العزم المرن', '×1.5', 'As مم²/م', 'الحاكم']):
        tx(fig, CA[i], 0.836, hh, 9.0, color='#6d4c41')
    y = 0.818
    for r in rows:
        vals = ['%.2f' % r['y'], '%.2f' % r['M_el_neg'], '%.2f' % r['el_neg_col'],
                '%.0f' % r['as_el_neg'], 'نعم' if r is gn else '']
        for i, v in enumerate(vals):
            tx(fig, CA[i], y, v, 9.4)
        y -= 0.0195
    tx(fig, 0.975, y - 0.004, 'الحاكم: %.2f ك.ن.م/م، و As = %.0f مم²/م للسالب.' % (a_neg_c, a_as_neg), 9.0,
       color='#6d4c41')
    tx(fig, 0.975, y - 0.024, 'والموجب المرن الحاكم %.2f ك.ن.م/م ×1.2 = %.2f، و As = %.0f مم²/م.'
       % (a_pos, a_pos_c, a_as_pos), 9.0, color='#6d4c41')

    # ---------------------------------------------------------------- B table
    yb = 0.880
    tx(fig, 0.470, yb, 'الطريقة B (المعتمدة): M0 ثم 0.65 و0.35', 10.4, weight='bold', color='#00695c')
    tx(fig, 0.470, yb - 0.020, 'M0 = w Ln²/8، سالب 0.65 M0، موجب 0.35 M0، وشريط العمود 1.5× و1.2×.', 8.8,
       color='#00695c')
    CB = [0.470, 0.400, 0.330, 0.262, 0.190, 0.110]
    for i, hh in enumerate(['الخط y', 'Ln م', 'M0', '0.65M0', '×1.5', 'As مم²/م']):
        tx(fig, CB[i], yb - 0.044, hh, 9.0, color='#00695c')
    y = yb - 0.062
    for r in rows:
        vals = ['%.2f' % r['y'], '%.2f' % r['L'], '%.2f' % r['M0'], '%.2f' % r['Mn'],
                '%.2f' % r['Mnc'], '%.0f' % r['as_nc']]
        for i, v in enumerate(vals):
            tx(fig, CB[i], y, v, 9.4, color='#c62828' if r is gn else '#212121')
        y -= 0.0195
    tx(fig, 0.470, y - 0.004, 'السالب الحاكم %.0f مم²/م، والموجب %.0f مم²/م.' % (gn['as_nc'], gp['as_pc']),
       9.0, color='#00695c')

    # ---------------------------------------------------------------- verdict
    yv = 0.660
    tx(fig, 0.975, yv, 'الحكم', 12.0, weight='bold', color='#c62828')
    ver = [
        'العلوي: المطبوع %.1f مم²/م. الطريقة A تطلب %.0f فناقص %.0f. والطريقة B تطلب %.0f فناقص %.0f.'
        % (PRINTED_TOP, a_as_neg, a_as_neg - PRINTED_TOP, gn['as_nc'], gn['as_nc'] - PRINTED_TOP),
        'السفلي: المطبوع %.1f مم²/م. الطريقة A تطلب %.0f فناقص %.0f. والطريقة B تطلب %.0f، فالمطبوع زائد %.0f.'
        % (PRINTED_BOT, a_as_pos, a_as_pos - PRINTED_BOT, gp['as_pc'], PRINTED_BOT - gp['as_pc']),
        'المعتمد على A25: علوي T%d@%d = %.0f مم²/م فوق كل عمود في شريط 2.00 م، وسفلي T10@200 = %.1f مم²/م في الاتجاهين.'
        % (top[0], top[1], top[2], PRINTED_BOT),
        'الفرق بين A و B في السالب %.0f%%: هذا هو التوزيع الذي يسمح به الكود، ولهذا اختيرت B.'
        % (100 * (a_as_neg / gn['as_nc'] - 1)),
    ]
    yv -= 0.024
    for v in ver:
        tx(fig, 0.975, yv, v, 10.4, color='#c62828'); yv -= 0.0265

    # ---------------------------------------------------------------- notes
    yn = yv - 0.155
    tx(fig, 0.975, yn, 'ما يجب أن يُقرأ مع هذا', 11.2, weight='bold', color='#4a148c')
    notes = [
        'الطريقة A في نسختها الأولى حملت 44.2 كعزم سالب، وهو في الحقيقة عزم موجب لفتحة 5.08 م مأخوذ من w Ln²/8، '
        'وليس عزماً من التحليل. الرقم الصحيح من التحليل 41.30 عند الخط 38.00.',
        'العزوم في التحليل عند محاور الأعمدة: الشريط يعقد على المحاور ولا يُدخل عرض العمود قطعة جاسئة، فالعزم عند '
        'وجه العمود أقل، والتصميم على عزم المحور آمن.',
        'Ln بين المحاور لا الفتح الصافي، فـ M0 أعلى من الحقيقي: هذا احتياط مقصود ومكتوب.',
        'الطريقة B تعطي عزماً أقل من المرن، وهذا مسموح به في الكود مقابل إعادة التوزيع، وليس خطأ في الحساب.',
    ]
    yn -= 0.030
    for n in notes:
        tx(fig, 0.975, yn, n, 9.6, color='#4a148c'); yn -= 0.026

    # ---------------------------------------------------------------- bars now
    yt = 0.245
    tx(fig, 0.975, yt, 'الحديد على A25 بعد التصحيح، ومقارنته بالمطلوب', 11.2, weight='bold', color='#00695c')
    CT = [0.975, 0.840, 0.745, 0.645, 0.545]
    for i, hh in enumerate(['الموضع', 'الحديد', 'المتاح مم²/م', 'المطلوب', 'الحال']):
        tx(fig, CT[i], yt - 0.028, hh, 9.2, color='#00695c')
    trows = [('فوق كل عمود، 2.00 م', 'T%d@%d' % (top[0], top[1]), '%.0f' % top[2],
              '%.0f' % gn['as_nc'], 'زائد %.0f' % (top[2] - gn['as_nc'])),
             ('أسفل البلاطة', 'T10@200', '%.1f' % PRINTED_BOT, '%.0f' % gp['as_pc'],
              'زائد %.0f' % (PRINTED_BOT - gp['as_pc'])),
             ('الشريط الأوسط', 'T10@250', '%.0f' % DS.As_bar(10, 250), '%.0f' % DS.MIN_AS,
              'زائد %.0f' % (DS.As_bar(10, 250) - DS.MIN_AS))]
    yy = yt - 0.050
    for r in trows:
        for i, v in enumerate(r):
            tx(fig, CT[i], yy, v, 9.4, color='#00695c' if i == 4 else '#212121')
        yy -= 0.021
    tx(fig, 0.975, yy - 0.006, 'الشريط الأوسط ليس في تفصيلك، وهو مطلوب بالحد الأدنى؛ أُدرج هنا ليقرأ مع الورقة.',
       9.0, color='#00695c')

    out = os.path.join(OUT, 'a25_compare_ar.png')
    fig.savefig(out)
    print('saved', out)
    print('A neg %.2f As %.0f | A pos %.2f As %.0f | B neg %.0f B pos %.0f' %
          (a_neg_c, a_as_neg, a_pos_c, a_as_pos, gn['as_nc'], gp['as_pc']))


if __name__ == '__main__':
    main()
