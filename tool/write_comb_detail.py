# -*- coding: utf-8 -*-
"""A25a: the comb steel at the free edge of the south cantilever, drawn.

He asked for it by name at 2:34: "تسليح مش عمود تسليح هنسلح حديد شوكة" - reinforcement,
not a column; the free edge is reinforced with comb steel. Then he scribbled over
Section B and sent four seconds: "رسمه الشوك دي رسمه الشوك" - this drawing is the comb
drawing; and when he was offered two readings, "زي منا رسمها" - as I drew it. His
scribble, read at 4x: a U-bar in section, opening to the right. One leg along the TOP
of the slab running back from the free face, down the free face through the full
depth, and a second leg running BACK along the BOTTOM, parallel to the top leg, out
past the column. Both legs end at the same point, at the back of the band.

Then he reviewed the sheet itself ("راجعها في التفاصيل الإنشائية") and wrote three
things on it: he wants the sheets printed in Arabic; he is not sure about the hook
anchorage; and the basis is not unified across the group - it has to be B500, 435.
The parent's decisions, held to: Arabic with English digits, and one basis for the
whole group, fy design 435 = 500/1.15.

THE REVIEW CHANGED A NUMBER, and this is why it is here:
  the old sheet printed z = 0.826d = 142 mm. That lever arm was not derived from the
  section - it was the number that made As come out at 377. Derived from the moment,
  K = M / (fcu b d^2) = 18.65e6 / (25 x 1000 x 172^2) = 0.0252, gives
  z = d (0.5 + sqrt(0.25 - K/0.9)) = 0.971d = 167 mm, and the usual 0.95d cap governs:
  z = 163 mm. At fy 435 that is As = M / (z fy) = 18.65e6 / (163 x 435) = 262 mm2/m,
  not 377. The provided 3T16/m = 603 still covers it, but the old As was 44 percent
  too high because the lever arm was too low.

Numbers, all from the plate on A25:
  slab 200 mm, cover 20, d = 200 - 20 - 16/2 = 172
  cantilever 1.65 m (free edge to the column centre) -> M = 13.7 x 1.65^2/2 = 18.65 kNm/m
  fy design 435 N/mm2 (500/1.15), z = 0.95 d = 163 mm -> As = 262 mm2/m
  provided 3T16/m = 603 mm2/m at 333 mm centres
  straight anchorage by bond, fbd = 0.30 sqrt(25) = 1.5 N/mm2: 16/4 x 435 / 1.5 = 1160 mm
  the U's legs run 2.65 m from the free face, 1.45 m past the column face, so the
  return laps 1.45 m over the support against 1.16 m required: the U anchors the bar,
  with 0.29 m to spare. What is NOT counted: the bend itself, and anything the bar
  does beyond the band.
"""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle
from matplotlib.font_manager import FontProperties

try:
    import arabic_reshaper
    from bidi.algorithm import get_display
    _AR = True
except Exception:
    _AR = False

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get('PLAN_OUT') or '/downloads'
LANG = os.environ.get('PLAN_LANG', 'ar')

T, D, L, Q = 200.0, 172.0, 1650.0, 13.7
FCU = 25.0
COVER = 20.0
M = Q * (L / 1000.0) ** 2 / 2                       # 18.65 kNm/m
FY = 500.0 / 1.15                                   # 435, B500
K = M * 1e6 / (FCU * 1000.0 * D ** 2)
Z_RAW = D * (0.5 + math.sqrt(0.25 - K / 0.9))       # the section's own lever arm
Z = min(Z_RAW, 0.95 * D)                            # the usual 0.95d cap
AS_REQ = M * 1e6 / (Z * FY)
AS_PROV = 3 * math.pi * 8.0 ** 2                    # 3T16 = 603
FBD = 0.30 * math.sqrt(FCU)
LB = 16.0 / 4 * FY / FBD
BAND, BAND_HALF = 2000.0, 1000.0
EDGE_LEN = 13000.0
SP = 333.0
NBARS = int(round((EDGE_LEN - 2 * 173.0) / SP)) + 1  # 39 bars at 333, 173 from each end
COL_X, COL_Y = 300.0, 900.0
COLV = COL_Y
RED, TEAL, PURP, BLUE, GREY = '#c62828', '#00695c', '#6a1b9a', '#1565c0', '#eceff1'

XL, XC = 0.0, L
COLF, COLB = XC - COLV / 2, XC + COLV / 2
X0, X1 = XC - BAND_HALF, XC + BAND_HALF
XB = X1 + 300.0
PAST = X1 - COLF
BY, MESH = 44.0, 25.0

EN = dict(
    title='SET A  -  SHEET A25a  -  COMB STEEL (U-BARS) AT THE FREE EDGE OF THE SOUTH CANTILEVER',
    basis1='Cantilever 1.65 m, slab 200 mm, cover 20 mm, d 172. M = 13.7 x 1.65^2/2 = %.1f kNm/m.' % M,
    basis2='', basis2lat='fy design %.0f N/mm2 (B500 = 500/1.15)   |   z = 0.95d = %.0f mm (K gives %.3fd, the cap governs)   |   '
           'As = M/(z fy) = %.0f mm2/m   |   provided 3T16/m = %.0f mm2/m' % (FY, Z, Z_RAW / D, AS_REQ, AS_PROV),
    sec='SECTION - the whole cantilever, from the back of the hogging band to the free edge. '
        'The comb is a U-bar. Scale 1:%.0f at A3',
    free='FREE EDGE', no_beam='no beam behind it',
    band='hogging band 2.0 m  (1.0 m each side of the column centre)',
    top_leg='top leg 2.65 m  (from the free face to the back of the band)',
    bot_leg='bottom leg 2.65 m  (runs back over the support)',
    past='%.2f m past the column face' % (PAST / 1000.0),
    cant='cantilever 1.65 m  (free edge to the column centre)',
    turndown='turn-down 200 mm,\nthrough the full slab depth',
    mesh='bottom mesh T10 @ 200',
    col='(900 across this section)', col_lat='C23 900 x 300',
    bar1='T16 @ 333 c/c  -  3T16/m = %.0f mm2/m' % AS_PROV,
    bar2='ONE U-bar, one mark, %d bars over 13.00 m' % NBARS,
    bar3='39 bars at 333, 173 mm from each end',
    bar_note='the top leg and the bottom leg are the same\nbar: down the free face, then back over\nthe support',
    cont='slab\ncontinues',
    plan='PLAN OF THE SOUTH EDGE - the comb: U-bars at 333 mm along the full 13.0 m',
    plan_col='column line at the back of the cantilever (hogging)',
    plan_note='U-bars at 333 mm, %d along the edge: both legs run back past the column line' % NBARS,
    f1='There is no beam on the south edge: his drawing carries none and the plan on A25 says so. The U-bar is anchored by its own',
    f2='return: both legs run %.2f m from the free face, %.2f m past the column face, against %.0f mm of straight anchorage for a T16.' % (X1 / 1000.0, PAST / 1000.0, LB),
    f3='l_b = (16/4) x %.0f / %.1f = %.0f mm at fbd = 0.30 sqrt(25) = 1.5 N/mm2 (the bond rule is not verified against a clause);\n'
       'available %.0f mm, margin %.0f mm.' % (FY, FBD, LB, PAST, PAST - LB),
    f4='What is left, and not counted: the bend itself, and anything the bar does beyond the band.\n'
       'Bar cut length and bend radii are not detailed here. The top steel carries no mark in the\n'
       'bar schedule, which holds the mesh only. The top steel over the column is his detail,\n'
       'not a design: the hogging moment at the column line is not designed in the app.',
)

AR = dict(
    title='المجموعة A  -  لوحة A25a  -  تسليح الشوكة (حديد U) عند الحد الحر للبروز الجنوبي',
    basis1='البروز 1.65 م، البلاطة 200 مم، الغطاء 20 مم، العمق الفعال d = 172 مم، العزم M = %.1f ك.ن.م/م.' % M,
    basis2='إجهاد التصميم %.0f ن/مم² (B500)، و z = 0.95d = %.0f مم، والمطلوب %.0f مم²/م، والموجود %.0f مم²/م.' % (FY, Z, AS_REQ, AS_PROV),
    basis2lat='fy = %.0f N/mm2 (B500 = 500/1.15)   |   z = 0.95d = %.0f mm (K gives %.3fd, the cap governs)   |   '
              'As = M/(z fy) = %.0f mm2/m   |   provided 3T16/m = %.0f mm2/m' % (FY, Z, Z_RAW / D, AS_REQ, AS_PROV),
    sec='قطاع - البروز كله، من ظهر شريط العزم السالب إلى الحد الحر. الشوكة حديدة U واحدة. مقياس 1:%.0f على A3',
    free='الحد الحر', no_beam='لا توجد كمرة خلفه',
    band='شريط التربيطة (العزم السالب) 2.0 م  (1.0 م على كل جانب من محور العمود)',
    top_leg='الرجل العلوية 2.65 م  (من الحد الحر إلى ظهر الشريط)',
    bot_leg='الرجل السفلية 2.65 م  (ترجع فوق العمود)',
    past='%.2f م بعد وجه العمود' % (PAST / 1000.0),
    cant='البروز 1.65 م  (من الحد الحر إلى محور العمود)',
    turndown='نزول 200 مم\nبعمق البلاطة كله',
    mesh='شبكة سفلية T10 @ 200',
    col='(900 في هذا القطاع)', col_lat='C23 900 × 300',
    bar1='T16 @ 333 c/c  -  3T16/m = %.0f mm2/m' % AS_PROV,
    bar2='حديدة U واحدة، علامة واحدة، %d حديدة على 13.00 م' % NBARS,
    bar3='39 حديدة كل 333 مم، 173 مم من كل طرف',
    bar_note='الرجل العلوية والرجل السفلية هما نفس الحديدة:\nنزول عند الحد الحر ثم رجوع فوق العمود',
    cont='البلاطة\nمستمرة',
    plan='مخطط الحد الجنوبي - الشوكة: حديد U كل 333 مم على طول 13.0 م',
    plan_col='خط العمود عند ظهر البروز (عزم سالب)',
    plan_note='حديد U كل 333 مم، %d حديدة، والرجلان ترجعان بعد خط العمود' % NBARS,
    f1='لا توجد كمرة على الحد الجنوبي: رسمه لا يحمل كمرة ومخطط A25 يقول ذلك. الحديدة U مثبتة برجلها الراجعة:',
    f2='الرجلان 2.65 م من الحد الحر، أي %.2f م بعد وجه العمود، مقابل %.0f مم تثبيت مطلوب لـ T16، والمتاح %.0f مم أي فرق %.0f مم.'
       % (PAST / 1000.0, LB, PAST, PAST - LB),
    f3='l_b = (16/4) x %.0f / %.1f = %.0f mm at fbd = 0.30 sqrt(25) = 1.5 N/mm2\n'
       '(the bond rule is not verified against a clause).' % (FY, FBD, LB),
    f4='ما لم يُحسب: الكرسي نفسه، وما تفعله الحديدة بعد الشريط. طول القص وأنصاف الأقطار غير مفصلة هنا.\n'
       'الحديد العلوي بلا علامة في جدول التسليح، والجدول يحتوي الشبكة فقط. والحديد العلوي فوق العمود\n'
       'تفصيل من صاحب المشروع وليس تصميماً: عزم السالب عند خط العمود لم يُصمَّم في التطبيق.',
)
S = AR if LANG == 'ar' else EN

_FP = None
if LANG == 'ar':
    _cands = ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
              '/usr/local/lib/python3.10/dist-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans.ttf']
    for c in _cands:
        if os.path.exists(c):
            _FP = FontProperties(fname=c)
            break
    assert _FP is not None and _AR, 'Arabic needs DejaVu Sans and arabic_reshaper + python-bidi'


def tx(fig_or_ax, x, y, s, fs, color='black', **kw):
    """Draw a string. In Arabic it is reshaped and reordered; digits stay Latin."""
    if LANG == 'ar' and any('\u0600' <= ch <= '\u06ff' for ch in s):
        s = get_display(arabic_reshaper.reshape(s))
        kw.setdefault('fontproperties', _FP)
    fig_or_ax.text(x, y, s, fontsize=fs, color=color, **kw)


FIG_W, FIG_H = 15.0, 11.0
fig = plt.figure(figsize=(FIG_W, FIG_H), dpi=185)
tx(fig, 0.03, 0.970, S['title'], 12.0, fontweight='bold')
tx(fig, 0.03, 0.949, S['basis1'], 8.4)
tx(fig, 0.03, 0.936, S['basis2'], 8.4, color='#37474f')
tx(fig, 0.03, 0.923, S['basis2lat'], 8.2, color='#37474f')

# ================= the one section
AXB = [0.02, 0.400, 0.96, 0.47]
ax = fig.add_axes(AXB)
_sp_x, _sp_y = 4400.0, 1320.0
_in_per_mm = min(AXB[2] * FIG_W / _sp_x, AXB[3] * FIG_H / _sp_y)
SEC_SCALE = 1.0 / (_in_per_mm * 25.4 * (420.0 / (FIG_W * 25.4)))
def shaped(t):
    return get_display(arabic_reshaper.reshape(t)) if (LANG == 'ar' and _AR and any('\u0600' <= ch <= '\u06ff' for ch in t)) else t

ax.set_title(shaped(S['sec'] % SEC_SCALE), fontproperties=_FP if LANG == 'ar' else None,
             fontsize=9, loc='left')

ax.add_patch(Rectangle((XL, 0), XB, T, facecolor=GREY, edgecolor='black', lw=1.5))
ax.add_patch(Rectangle((X0, 0), BAND, T, facecolor='#e3f2fd', edgecolor='none'))
for xb in (X0, X1):
    ax.plot([xb, xb], [0, 500], color=BLUE, lw=0.9, ls=(0, (6, 4)))

CB = -200.0
ax.add_patch(Rectangle((COLF, CB), COLV, -CB, facecolor='#90a4ae', edgecolor='black', lw=1.2))
ax.plot([COLF - 70, COLB + 70], [CB + 35, CB - 35], color='black', lw=0.9)
ax.plot([COLF - 70, COLB + 70], [CB - 35, CB + 35], color='black', lw=0.9)
tx(ax, COLB + 90, -75, S['col_lat'], 7.4, ha='left', va='center')
tx(ax, COLB + 90, -125, S['col'], 7.4, ha='left', va='center')
ax.plot([XC, XC], [CB - 45, -500], color=TEAL, lw=0.7, ls=(0, (2, 3)))

ax.plot([XL, XB], [MESH, MESH], color=BLUE, lw=1.2, ls=(0, (5, 3)))
ax.annotate('', xy=(820, MESH), xytext=(330, -110),
            arrowprops=dict(arrowstyle='->', color=BLUE, lw=1.0))
tx(ax, 320, -120, S['mesh'], 7.6, color=BLUE, ha='left', va='top')

bx = 30.0
path_x = [X1, bx + 20, bx, bx, bx + 20, X1]
path_y = [D, D, D - 20, BY + 20, BY, BY]
ax.plot(path_x, path_y, color=RED, lw=2.6, solid_capstyle='butt', solid_joinstyle='round')
ax.plot([X1, X1], [BY - 14, D + 14], color=RED, lw=1.6)
ax.annotate('', xy=(2668, 55), xytext=(2656, 640),
            arrowprops=dict(arrowstyle='->', color=RED, lw=1.1))
tx(ax, 2720, 770, S['bar1'], 8.2, color=RED, fontweight='bold', va='top', ha='left', linespacing=1.5)
tx(ax, 2720, 712, S['bar2'], 8.2, color=RED, fontweight='bold', va='top', ha='left', linespacing=1.5)
tx(ax, 2720, 654, S['bar3'], 7.6, color=RED, va='top', ha='left', linespacing=1.5)
tx(ax, 2720, 600, S['bar_note'], 7.4, color=RED, va='top', ha='left', linespacing=1.4)


def dim(x1, x2, y, label, above=True, color=TEAL, fs=8.6):
    ax.annotate('', xy=(x1, y), xytext=(x2, y), arrowprops=dict(arrowstyle='<->', color=color, lw=1.4))
    tx(ax, (x1 + x2) / 2, y + (34 if above else -34), label, fs, color=color,
       ha='center', va='bottom' if above else 'top')


dim(XL, X1, 330, S['top_leg'])
ax.plot([XL, XL], [T, 300], color=TEAL, lw=0.7)
dim(X0, X1, 470, S['band'], color=BLUE, fs=7.8)
ax.plot([X1, X1], [T, 440], color=BLUE, lw=0.7)
dim(XL, X1, -330, S['bot_leg'], above=False)
dim(COLF, X1, -470, S['past'], above=False, fs=8.2)
ax.plot([COLF, COLF], [CB - 45, -490], color=TEAL, lw=0.7)
ax.plot([X1, X1], [BY, -490], color=TEAL, lw=0.7)
dim(XL, XC, -600, S['cant'], above=False, fs=9)
ax.plot([XL, XL], [0, -620], color=TEAL, lw=0.7)

ax.annotate('', xy=(-150, 0), xytext=(-150, T),
            arrowprops=dict(arrowstyle='<->', color=TEAL, lw=1.3))
ax.plot([0, -165], [0, 0], color=TEAL, lw=0.7)
ax.plot([0, -165], [T, T], color=TEAL, lw=0.7)
tx(ax, -470, -80, S['turndown'], 7.8, color=TEAL, ha='left', va='top', linespacing=1.4)

tx(ax, -880, 600, S['free'], 9.4, color='#b71c1c', fontweight='bold', ha='left', va='bottom')
tx(ax, -880, 560, S['no_beam'], 8.0, color='#b71c1c', ha='left', va='top')
ax.annotate('', xy=(6, 218), xytext=(-150, 545),
            arrowprops=dict(arrowstyle='->', color='#b71c1c', lw=1.1))
ax.plot([XB, XB - 60, XB - 60, XB], [T, T, 0, 0], color='black', lw=0.9)
tx(ax, XB + 60, T / 2, S['cont'], 7.2, va='center')
ax.set_xlim(-900, 3500); ax.set_ylim(-720, 800); ax.set_aspect('equal'); ax.axis('off')

# ================= plan of the edge: the comb
ax3 = fig.add_axes([0.04, 0.115, 0.92, 0.245])
ax3.set_title(shaped(S['plan']), fontproperties=_FP if LANG == 'ar' else None, fontsize=9, loc='left')
ax3.add_patch(Rectangle((0, 0), 13000, 1650, facecolor='#fff3e0', edgecolor='#e65100', lw=2.6))
for k in range(NBARS):
    x = 173 + k * 333
    ax3.plot([x, x], [80, 1500], color=RED, lw=1.5)
ax3.plot([0, 13000], [1650, 1650], color='#e65100', lw=2.0, ls='--')
tx(ax3, 6500, 1700, S['plan_col'], 8, color='#e65100', ha='center',
   bbox=dict(facecolor='white', edgecolor='none', pad=1.2))
tx(ax3, 6500, 700, S['plan_note'], 9, color=RED, ha='center', fontweight='bold',
   bbox=dict(facecolor='#fff3e0', edgecolor='none', pad=2.0))
ax3.annotate('', xy=(0, -180), xytext=(13000, -180), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
tx(ax3, 6500, -330, '13.00 m', 8.4, ha='center')
ax3.annotate('', xy=(13600, 0), xytext=(13600, 1650), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
tx(ax3, 13750, 800, '1.65 m', 8.4, rotation=90, va='center')
ax3.set_xlim(-600, 14500); ax3.set_ylim(-600, 2100); ax3.set_aspect('equal'); ax3.axis('off')

tx(fig, 0.03, 0.050, S['f1'], 7.8, color=PURP)
tx(fig, 0.03, 0.036, S['f2'], 7.8, color=PURP, va='top')
tx(fig, 0.03, 0.020, S['f3'], 7.0, color=PURP, va='top')
tx(fig, 0.54, 0.050, S['f4'], 7.0, color=PURP, va='top')
out = os.path.join(OUT, 'comb_detail_ar.png' if LANG == 'ar' else 'comb_detail.png')
fig.savefig(out)
print('saved', out, '| M %.2f kNm/m, K %.4f, z %.1f (raw %.1f), As %.0f at fy %.0f, prov %.0f, lb %.0f, past %.0f, bars %d'
      % (M, K, Z, Z_RAW, AS_REQ, FY, AS_PROV, LB, PAST, NBARS))
