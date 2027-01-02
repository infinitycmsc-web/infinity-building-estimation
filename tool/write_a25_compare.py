# -*- coding: utf-8 -*-
"""A25, the two moment routes side by side, so he picks one in a word.

His sheet printed 392 bottom and 603 top over the columns. The design behind it
sizes the strip by the elastic moment as the frame gives it; the printed bars
match neither that nor anything else in the file. The parent asked for both
routes computed, named on the sheet, and left to him:

  A  the elastic strip moment as it stands (what flat_slab.py computes)
  B  the same strip redistributed at 0.65 M0 negative / 0.35 M0 positive

Everything on this sheet is computed from w = 13.7 kN/m2, t 200, d 172,
fy 435 (B500), fcu 25, and the real column-line spacings out of his own plan.
Nothing here is drawn as a detail: it is a comparison, and the sheet says so.
"""
import json, math, os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties
import arabic_reshaper
from bidi.algorithm import get_display

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
sys.path.insert(0, os.path.join(ROOT, 'tool'))
from basis import FCU, FY, FY_PRINT

FS = json.load(open(os.path.join(DOCS, 'flat_slab.json')))
D_TOP, B, W = FS['dTop'], 1000.0, FS['W']
T = FS['T']
MIN_AS = 0.0015 * B * D_TOP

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


def asFor(M):
    k = M * 1e6 / (0.67 * FCU * B * D_TOP * D_TOP)
    if k >= 0.156:
        return None
    return 0.67 * FCU * B * D_TOP / FY * (1 - math.sqrt(1 - 2 * k))


def zFor(M):
    a = asFor(M) * FY / (0.67 * FCU * B)
    return D_TOP - a / 2


# ---------------------------------------------------------------- the numbers
lines = sorted(float(k) for k in FS['linesY'])
spac = [round(lines[i + 1] - lines[i], 2) for i in range(len(lines) - 1)]

Mneg_el = 44.2           # worst hogging, the two propped 5.08 m spans
Mpos_el = 41.3           # worst sagging, the 5.63 + 3.40 m line
LN_NEG, LN_POS = 5.08, 5.63
M0_neg = W * LN_NEG ** 2 / 8
M0_pos = W * LN_POS ** 2 / 8
Mneg_d = 0.65 * M0_neg
Mpos_d = 0.35 * M0_pos

V = {}
V['A'] = dict(Mneg=Mneg_el, Mcol=1.5 * Mneg_el, Mmid=0.5 * Mneg_el, Mpos=Mpos_el)
V['B'] = dict(Mneg=Mneg_d, Mcol=1.5 * Mneg_d, Mmid=0.5 * Mneg_d, Mpos=Mpos_d)
for k in V:
    V[k]['AsTop'] = asFor(V[k]['Mcol'])
    V[k]['AsMid'] = max(asFor(V[k]['Mmid']), MIN_AS)
    V[k]['AsBot'] = max(asFor(V[k]['Mpos']), MIN_AS)
    V[k]['zTop'] = zFor(V[k]['Mcol'])
    V[k]['zBot'] = zFor(V[k]['Mpos'])

# top steel is a band of T16 over the column; bottom is a mesh
BARS_TOP = [('3T16/m', 3 * 201.1), ('T16@333', 201.1 * 1000 / 333), ('T16@250', 201.1 * 1000 / 250),
            ('T16@200', 201.1 * 1000 / 200), ('T16@175', 201.1 * 1000 / 175)]
BARS_BOT = [('T10@200', 78.5 * 1000 / 200), ('T12@200', 113.1 * 1000 / 200),
            ('T12@175', 113.1 * 1000 / 175), ('T12@150', 113.1 * 1000 / 150)]
PRINTED_TOP, PRINTED_BOT = 3 * 201.1, 78.5 * 1000 / 200

FIG_W, FIG_H = 15.0, 10.4
fig = plt.figure(figsize=(FIG_W, FIG_H), dpi=185)


def tx(x, y, s, fs, color='black', ha='left', weight='normal', va='baseline'):
    fig.text(x, y, shaped(s), fontsize=fs, color=color, ha=ha, va=va, fontweight=weight,
             fontproperties=_FP if _FP is not None else None)


tx(0.03, 0.968, 'A25  -  حديد البلاطة المسطحة: طريقتان للعزم، والاختيار لك',
   13.0, weight='bold')
tx(0.03, 0.944, 'w = %.1f ك.ن/م²، البلاطة %.0f مم، d = %.0f مم، fy = %d ن/مم² (B500 = 500/1.15)، fcu = %.0f، الحد الأدنى %.0f مم²/م.'
   % (W, T, D_TOP, FY_PRINT, FCU, MIN_AS), 9.0, color='#37474f')
tx(0.03, 0.926, 'خطوط الأعمدة عند x = 25.30 / 28.30 / 32.10 / 35.20 / 38.00 م، والبحور بينها 3.00 / 3.80 / 3.10 / 2.80 م، وأطول بحر 5.63 م.',
   9.0, color='#37474f')
tx(0.03, 0.906, 'ورقة مقارنة، ليست تفصيلاً: لا حديد مرسوم عليها، ولا تُصدر بدلاً من A25 حتى تختار.',
   9.0, color='#c62828', weight='bold')

ROWS = [
    ('العزم السالب لكل متر عرض  (ك.ن.م/م)', '%.1f', 'Mneg'),
    ('شريط العمود = 1.5 × السالب  (ك.ن.م/م)', '%.1f', 'Mcol'),
    ('الحديد العلوي فوق العمود  (مم²/م)', '%.0f', 'AsTop'),
    ('الشريط الأوسط = 0.5 × السالب  (ك.ن.م/م)', '%.1f', 'Mmid'),
    ('الحديد العلوي بين الأعمدة  (مم²/م)', '%.0f', 'AsMid'),
    ('العزم الموجب لكل متر عرض  (ك.ن.م/م)', '%.1f', 'Mpos'),
    ('الحديد السفلي  (مم²/م)', '%.0f', 'AsBot'),
]
HEAD = {'A': 'الطريقة A  -  العزم المرن كما يعطيه التحليل، بلا إعادة توزيع',
        'B': 'الطريقة B  -  إعادة توزيع: 0.65 M0 سالب و 0.35 M0 موجب'}
SUB = {'A': 'سالب 44.2 وموجب 41.3 ك.ن.م/م، وهي العزوم التي يحسبها التحليل عند وجه العمود.',
       'B': 'M0 = w Ln²/8 = %.1f للبحر 5.08 م، و %.1f للبحر 5.63 م، ثم 0.65 و 0.35 منها.' % (M0_neg, M0_pos)}

for col, key in enumerate(('A', 'B')):
    xr = 0.468 + col * 0.505          # right edge of the label column
    xv = xr - 0.295                   # right edge of the value column
    tx(xr, 0.876, HEAD[key], 10.5, weight='bold', color='#00695c' if key == 'A' else '#6a1b9a', ha='right')
    tx(xr, 0.857, SUB[key], 8.2, color='#37474f', ha='right')
    y = 0.828
    for label, fmt, kk in ROWS:
        tx(xr, y, label, 8.8, ha='right')
        tx(xv, y, fmt % V[key][kk], 9.4, ha='right', weight='bold')
        y -= 0.031
    def pick(As, bars):
        # the smallest bar that covers it, not the first one in the list
        cand = [(a, n) for n, a in bars if a >= As - 1e-9]
        return min(cand)[1] if cand else '—'
    top_bar = pick(V[key]['AsTop'], BARS_TOP)
    bot_bar = pick(V[key]['AsBot'], BARS_BOT)
    y -= 0.004
    tx(xr, y, 'الحديد العلوي المقترح فوق العمود:', 8.8, ha='right')
    tx(xv, y, '%s = %.0f' % (top_bar, dict(BARS_TOP)[top_bar]), 9.4, ha='right', weight='bold')
    y -= 0.030
    tx(xr, y, 'الحديد السفلي المقترح:', 8.8, ha='right')
    tx(xv, y, '%s = %.0f' % (bot_bar, dict(BARS_BOT)[bot_bar]), 9.4, ha='right', weight='bold')
    y -= 0.028
    tx(xr, y, 'z المستخدم، علوي / سفلي  (مم):', 8.2, ha='right', color='#546e7a')
    tx(xv, y, '%.1f / %.1f' % (V[key]['zTop'], V[key]['zBot']), 8.6, ha='right', color='#546e7a')

tx(0.03, 0.505, 'ما طُبع على A25 يوم 2:36، مقابل الطريقتين:', 10.5, weight='bold', color='#c62828')
tx(0.03, 0.484, 'السفلي المطبوع T10@200 = %.0f مم²/م، والمطلوب %.0f في A و %.0f في B: ناقص %.0f في A، وزائد %.0f في B.'
   % (PRINTED_BOT, V['A']['AsBot'], V['B']['AsBot'], V['A']['AsBot'] - PRINTED_BOT, PRINTED_BOT - V['B']['AsBot']),
   8.8, color='#c62828')
tx(0.03, 0.464, 'العلوي المطبوع 3T16/m = %.1f مم²/م، والمطلوب %.1f في A و %.1f في B: ناقص %.0f في A، وناقص %.1f في B.'
   % (PRINTED_TOP, V['A']['AsTop'], V['B']['AsTop'], V['A']['AsTop'] - PRINTED_TOP, V['B']['AsTop'] - PRINTED_TOP),
   8.8, color='#c62828')
tx(0.03, 0.444, 'لكن لا شيء في الملف يحسب B: التشابه في المقدار، وليس في الحساب. والمطبوع يقع على B بفرق %.1f مم²/م، ولا يقع على A إطلاقاً.'
   % (V['B']['AsTop'] - PRINTED_TOP), 8.4, color='#37474f')

tx(0.03, 0.412, 'شريط الحديد العلوي على كل خط عمود، مأخوذ من مسافات مخططه، وعدد الحديد عليه:', 10.0,
   weight='bold', color='#1565c0')
hdr = [('x (م)', 0.10), ('البحر يسار / يمين (م)', 0.24), ('عرض شريط L2/2 (م)', 0.40),
       ('عدد في L2/2', 0.53), ('عدد في شريطه 2.0 م', 0.70)]
y = 0.388
for h, xr in hdr:
    tx(xr, y, h, 8.2, ha='right', color='#1565c0', weight='bold')
for i, x in enumerate(lines):
    y -= 0.024
    left = spac[i - 1] if i > 0 else None
    right = spac[i] if i < len(spac) else None
    L2 = min([v for v in (left, right) if v is not None])
    band = L2 / 2
    tx(0.10, y, '%.2f' % x, 8.6, ha='right')
    tx(0.24, y, '%s / %s' % ('—' if left is None else '%.2f' % left,
                             '—' if right is None else '%.2f' % right), 8.6, ha='right')
    tx(0.40, y, '%.2f' % band, 8.6, ha='right')
    tx(0.53, y, '%d' % (int(band / 0.200) + 1), 8.6, ha='right')
    tx(0.70, y, '%d' % (int(2.0 / 0.200) + 1), 8.6, ha='right')
tx(0.03, y - 0.028, 'شريطه 2.0 م، وهو أعرض من L2/2 على الخطوط الخمسة (1.40 إلى 1.55 م)، فبقاؤه كما رسمه آمن في العرض، و11 حديدة كل 200 مم هي التي تملؤه.',
   8.2, color='#37474f')
tx(0.03, y - 0.046, 'ولو كان العرض L2/2 لكان العدد 8 و 8 و 8 و 7 و 7 على الترتيب.', 8.2, color='#37474f')

notes = [
    '1. الطريقة B تحتاج بند الكود: 0.65 سالب و 0.35 موجب للبحر الداخلي. لم أتحقق من نص البند في الكود، والورقة تسمّي الطريقة ولا تنسبها إلى بند.',
    '2. الحد الأدنى 0.15 في المئة = %.0f مم²/م يحكم في B على الشريط الأوسط وعلى السفلي، ولا يحكم في A على أي منهما.' % MIN_AS,
    '3. تغيير fy لا يغيّر العزوم: كل الأرقام على 435 (B500)، وهو الأساس الموحّد للمجموعة.',
    '4. شريط العمود 1.5 × العزم لا يعتمد على L2: 0.75 من عزم اللوحة على نصف عرضها = 1.5 مهما كان L2.',
    '5. ما لم يُحسب: الاتجاه الآخر عند y = 5.6 و y = 10.9 أخف بكثير (9.5 و 16.8 ك.ن.م/م) ولا يحكم.',
]
y = y - 0.078
for n in notes:
    tx(0.03, y, n, 8.2, color='#37474f')
    y -= 0.020

out = os.path.join(OUT, 'a25_compare_ar.png')
fig.savefig(out)
print('saved', out)
for k in ('A', 'B'):
    print(k, {kk: (round(v, 1) if isinstance(v, float) else v) for kk, v in V[k].items()})
