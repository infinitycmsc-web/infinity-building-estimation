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

So the comb is U-bars, not a bar with a 200 mm hook. The hook was the wrong detail:
his bottom leg is as long as the top leg and runs back over the support, and that
return is what anchors the top bar. This sheet is one section, cut from the back of
the band to the free edge, with the U drawn as one bar.

Numbers, all from the plate on A25:
  slab 200 mm, d 172, factored load 13.7 kN/m2
  cantilever 1.65 m -> M = w L^2 / 2 = 13.7 x 1.65^2 / 2 = 18.6 kNm/m
  fy design 348 N/mm2 (400/1.15), z = 0.826 d = 142 mm
  As = M / (z fy) = 18.6e6 / (142 x 348) = 377 mm2/m
  provided: his 3T16/m = 603 mm2/m at 333 mm centres, so the band steel carries it
  straight anchorage by bond, fbd = 0.30 sqrt(25) = 1.5 N/mm2: 16/4 x 348 / 1.5 = 928 mm
  the U's legs run 2.65 m from the free face, 1.45 m past the column face, so the
  return laps 1.45 m over the support against 0.93 m required: the U anchors the bar.
  What is NOT counted: the bend itself, and anything the bar does beyond the band.
"""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.environ.get('PLAN_OUT') or '/downloads'

T, D, L, Q = 200.0, 172.0, 1650.0, 13.7
M = Q * (L / 1000.0) ** 2 / 2
FY = 400.0 / 1.15
Z = 0.826 * D                      # the lever arm the 377 below implies
AS_REQ = M * 1e6 / (Z * FY)        # As = M / (z fy), the form the header prints
AS_PROV = 603.0
FBD = 0.30 * math.sqrt(25)
LB = 16.0 / 4 * FY / FBD
BAND, BAND_HALF = 2000.0, 1000.0   # Ahmed's band: 2.0 m total, 1.0 m each side
EDGE_LEN = 13000.0                 # the south edge on A25
SP = 333.0
NBARS = int(EDGE_LEN / SP)         # 39 bars at 333 c/c
COL_X, COL_Y = 300.0, 900.0        # C23 900 x 300: 900 across this section (y)
COLV = COL_Y                       # the width this section cuts
RED, TEAL, PURP, BLUE, GREY = '#c62828', '#00695c', '#6a1b9a', '#1565c0', '#eceff1'

XL, XC = 0.0, L                    # free edge, column centre
COLF, COLB = XC - COLV / 2, XC + COLV / 2     # the two faces of the column
X0 = XC - BAND_HALF                # near edge of the band
X1 = XC + BAND_HALF                # back of the band: where both legs end
XB = X1 + 300.0                    # how far the slab is drawn back
PAST = X1 - COLF                   # how far the return laps past the column face
BY = 44.0                          # bottom leg: on top of the bottom mesh, not through it
MESH = 30.0

fig = plt.figure(figsize=(15, 10.6), dpi=185)
fig.text(0.03, 0.960, 'SET A  -  SHEET A25a  -  COMB STEEL (U-BARS) AT THE FREE EDGE OF THE SOUTH CANTILEVER',
         fontsize=12.5, fontweight='bold')
fig.text(0.03, 0.932, 'Cantilever 1.65 m, slab 200 mm, d 172. M = 13.7 x 1.65^2/2 = %.1f kNm/m. '
         'fy design %.0f N/mm2 (400/1.15), z = 0.826d = %.0f mm, As = M/(z fy) = %.0f mm2/m; '
         'provided 3T16/m = %.0f mm2/m.' % (M, FY, Z, AS_REQ, AS_PROV), fontsize=8.4)

# ================= the one section: back of the band -> column -> cantilever -> free edge
AXB = [0.02, 0.435, 0.96, 0.455]
ax = fig.add_axes(AXB)
_sp_x, _sp_y = 4400.0, 1320.0
_in_per_mm = min(AXB[2] * 15.0 / _sp_x, AXB[3] * 10.6 / _sp_y)
SEC_SCALE = 1.0 / (_in_per_mm * 25.4 * (420.0 / (15.0 * 25.4)))
ax.set_title('SECTION - the whole cantilever, from the back of the hogging band to the free edge. '
             'The comb is a U-bar. Scale 1:%.0f at A3' % SEC_SCALE, fontsize=9, loc='left')

ax.add_patch(Rectangle((XL, 0), XB, T, facecolor=GREY, edgecolor='black', lw=1.5))
ax.add_patch(Rectangle((X0, 0), BAND, T, facecolor='#e3f2fd', edgecolor='none'))
for xb in (X0, X1):
    ax.plot([xb, xb], [0, 500], color=BLUE, lw=0.9, ls=(0, (6, 4)))

# the column, 900 across this section, broken off below the soffit
CB = -200.0
ax.add_patch(Rectangle((COLF, CB), COLV, -CB, facecolor='#90a4ae', edgecolor='black', lw=1.2))
ax.plot([COLF - 70, COLB + 70], [CB + 35, CB - 35], color='black', lw=0.9)
ax.plot([COLF - 70, COLB + 70], [CB - 35, CB + 35], color='black', lw=0.9)
ax.text(COLB + 90, -95, 'C23 900 x 300\n(900 across this section)', fontsize=7.4,
        ha='left', va='center')
ax.plot([XC, XC], [CB - 45, -500], color=TEAL, lw=0.7, ls=(0, (2, 3)))

# the bottom mesh, under everything
ax.plot([XL, XB], [MESH, MESH], color=BLUE, lw=1.2, ls=(0, (5, 3)))
ax.annotate('bottom mesh T10 @ 200', xy=(820, MESH), xytext=(180, -110), fontsize=7.6,
            color=BLUE, ha='left', va='top',
            arrowprops=dict(arrowstyle='->', color=BLUE, lw=1.0))

# the bar: ONE U. top leg back from the free face, down the face, bottom leg back
bx = 30.0
path_x = [X1, bx + 20, bx, bx, bx + 20, X1]
path_y = [D, D, D - 20, BY + 20, BY, BY]
ax.plot(path_x, path_y, color=RED, lw=2.6, solid_capstyle='butt', solid_joinstyle='round')
for xe in (X1,):
    ax.plot([xe, xe], [BY - 14, D + 14], color=RED, lw=1.6)
ax.text(2720, 770, 'T16 @ 333 c/c  -  3T16/m = %.0f mm2/m\nONE U-bar, one mark, %d bars over 13.00 m' % (AS_PROV, NBARS),
        fontsize=8.2, color=RED, fontweight='bold', va='top', ha='left', linespacing=1.6)
ax.annotate('', xy=(2668, 55), xytext=(2656, 640),
            arrowprops=dict(arrowstyle='->', color=RED, lw=1.1))
ax.text(2720, 620, 'the top leg and the bottom leg are the same\nbar: down the free face, then back over\nthe support',
        fontsize=7.4, color=RED, va='top', ha='left')

# dimensions
def dim(x1, x2, y, label, above=True, color=TEAL, fs=8.6, ext=None):
    ax.annotate('', xy=(x1, y), xytext=(x2, y), arrowprops=dict(arrowstyle='<->', color=color, lw=1.4))
    ax.text((x1 + x2) / 2, y + (34 if above else -34), label, fontsize=fs, color=color,
            ha='center', va='bottom' if above else 'top')

dim(XL, X1, 330, 'top leg 2.65 m  (from the free face to the back of the band)')
ax.plot([XL, XL], [T, 300], color=TEAL, lw=0.7)
dim(X0, X1, 470, 'hogging band 2.0 m  (1.0 m each side of the column centre)', color=BLUE, fs=7.8)
ax.plot([X1, X1], [T, 440], color=BLUE, lw=0.7)

dim(XL, X1, -330, 'bottom leg 2.65 m  (runs back over the support)', above=False)
dim(COLF, X1, -470, '%.2f m past the column face' % (PAST / 1000.0), above=False, fs=8.2)
ax.plot([COLF, COLF], [CB - 45, -490], color=TEAL, lw=0.7)
ax.plot([X1, X1], [BY, -490], color=TEAL, lw=0.7)
dim(XL, XC, -600, 'cantilever 1.65 m  (free edge to the column centre)', above=False, fs=9)
ax.plot([XL, XL], [0, -620], color=TEAL, lw=0.7)

# turn-down through the full depth, at the free face
ax.annotate('', xy=(-150, 0), xytext=(-150, T),
            arrowprops=dict(arrowstyle='<->', color=TEAL, lw=1.3))
ax.plot([0, -165], [0, 0], color=TEAL, lw=0.7)
ax.plot([0, -165], [T, T], color=TEAL, lw=0.7)
ax.text(-470, -80, 'turn-down 200 mm,\nthrough the full slab depth', fontsize=7.8, color=TEAL,
        ha='left', va='top', linespacing=1.4)

ax.text(-880, 600, 'FREE EDGE', fontsize=9.4, color='#b71c1c', fontweight='bold', ha='left', va='bottom')
ax.text(-880, 560, 'no beam behind it', fontsize=8.0, color='#b71c1c', ha='left', va='top')
ax.annotate('', xy=(6, 218), xytext=(-150, 545),
            arrowprops=dict(arrowstyle='->', color='#b71c1c', lw=1.1))
# the slab does not stop here
ax.plot([XB, XB - 60, XB - 60, XB], [T, T, 0, 0], color='black', lw=0.9)
ax.text(XB + 60, T / 2, 'slab\ncontinues', fontsize=7.2, va='center')
ax.set_xlim(-900, 3500); ax.set_ylim(-720, 800); ax.set_aspect('equal'); ax.axis('off')

# ================= plan of the edge: the comb (unchanged, now U-bars)
ax3 = fig.add_axes([0.04, 0.075, 0.92, 0.335])
ax3.set_title('PLAN OF THE SOUTH EDGE - the comb: U-bars at 333 mm along the full 13.0 m', fontsize=9, loc='left')
ax3.add_patch(Rectangle((0, 0), 13000, 1650, facecolor='#fff3e0', edgecolor='#e65100', lw=2.6))
n = int(13000 / 333) + 1
for k in range(n):
    x = 160 + k * 333
    if x > 12850:
        break
    ax3.plot([x, x], [80, 1500], color=RED, lw=1.5)
ax3.plot([0, 13000], [1650, 1650], color='#e65100', lw=2.0, ls='--')
ax3.text(6500, 1700, 'column line at the back of the cantilever (hogging)', fontsize=8, color='#e65100', ha='center',
         bbox=dict(facecolor='white', edgecolor='none', pad=1.2))
ax3.text(6500, 700, 'U-bars at 333 mm, %d along the edge: both legs run back past the column line' % (n - 1),
         fontsize=9, color=RED, ha='center', fontweight='bold',
         bbox=dict(facecolor='#fff3e0', edgecolor='none', pad=2.0))
ax3.annotate('', xy=(0, -180), xytext=(13000, -180), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(6500, -330, '13.00 m', fontsize=8.4, ha='center')
ax3.annotate('', xy=(13600, 0), xytext=(13600, 1650), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(13750, 800, '1.65 m', fontsize=8.4, rotation=90, va='center')
ax3.set_xlim(-600, 14500); ax3.set_ylim(-600, 2100); ax3.set_aspect('equal'); ax3.axis('off')

fig.text(0.03, 0.030, 'There is no beam on the south edge: his drawing carries none and the plan on A25 says so. The U-bar is anchored by its own',
         fontsize=7.8, color=PURP)
fig.text(0.03, 0.014, 'return: both legs run %.2f m from the free face, %.2f m past the column face, against %.0f mm of straight anchorage for a T16 at fbd = 0.30 sqrt(25) = 1.5.'
         % (X1 / 1000.0, PAST / 1000.0, LB), fontsize=7.8, color=PURP)
fig.text(0.62, 0.030, 'What is left, and not counted: the bend itself, and anything the bar does beyond the band.\n'
         'Bar cut length and bend radii are not detailed here. The top steel carries no mark in the\n'
         'bar schedule, which holds the mesh only.', fontsize=7.4, color=PURP, va='top')
out = os.path.join(OUT, 'comb_detail.png')
fig.savefig(out)
print('saved', out, 'M %.1f kNm/m, As req %.0f, bars %d, section 1:%.0f at A3, past face %.0f, lb %.0f'
      % (M, AS_REQ, NBARS, SEC_SCALE, PAST, LB))
