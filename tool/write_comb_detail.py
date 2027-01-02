# -*- coding: utf-8 -*-
"""A25a: the comb steel at the free edge of the south cantilever, drawn.

He asked for it by name at 2:34: "تسليح مش عمود تسليح هنسلح حديد شوكة" - reinforcement,
not a column; the free edge is reinforced with comb steel. At 2:38 he sent four
seconds of his own hand over Section B: "رسمه الشوك دي رسمه الشوك" - this drawing is
the comb drawing. What he drew is one continuous bar, from over the column, along the
cantilever, down at the free edge and hooked back. So the sheet is ONE section now,
cut through the whole cantilever from the hogging band behind the column line to the
free edge, and the bar is one line on it. Nothing from the old Section B is dropped:
the 2.0 m hogging band over the column is drawn in the same section, because that is
where the bar earns its keep.

Numbers, all from the plate on A25:
  slab 200 mm, d 172, factored load 13.7 kN/m2
  cantilever 1.65 m -> M = w L^2 / 2 = 13.7 x 1.65^2 / 2 = 18.6 kNm/m
  fy design 348 N/mm2 (400/1.15), z = 0.826 d = 142 mm
  As = M / (z fy) = 18.6e6 / (142 x 348) = 377 mm2/m
  provided: his 3T16/m = 603 mm2/m at 333 mm centres, so the band steel carries it
  straight anchorage by bond, fbd = 0.30 sqrt(25) = 1.5 N/mm2: 16/4 x 348 / 1.5 = 928 mm
  the edge is free, so 928 mm has nowhere to go: the bars turn down the full depth
  and hook back. The hook's capacity is NOT verified here.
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
COLV, COLB = 300.0, 900.0          # C23, 300 x 900: 300 across this section
RED, TEAL, PURP, BLUE, GREY = '#c62828', '#00695c', '#6a1b9a', '#1565c0', '#eceff1'

fig = plt.figure(figsize=(15, 10.6), dpi=185)
fig.text(0.03, 0.960, 'SET A  -  SHEET A25a  -  COMB STEEL AT THE FREE EDGE OF THE SOUTH CANTILEVER',
         fontsize=12.5, fontweight='bold')
fig.text(0.03, 0.932, 'Cantilever 1.65 m, slab 200 mm, d 172. M = 13.7 x 1.65^2/2 = %.1f kNm/m. '
         'fy design %.0f N/mm2 (400/1.15), z = 0.826d = %.0f mm, As = M/(z fy) = %.0f mm2/m; '
         'provided 3T16/m = %.0f mm2/m.' % (M, FY, Z, AS_REQ, AS_PROV), fontsize=8.4)

# ================= the one section: band -> column -> cantilever -> free edge
AXB = [0.02, 0.435, 0.96, 0.455]
ax = fig.add_axes(AXB)
# the scale the section really is, computed from the axes it is drawn in, at A3
_sp_x, _sp_y = 4400.0, 1400.0
_in_per_mm = min(AXB[2] * 15.0 / _sp_x, AXB[3] * 10.6 / _sp_y)
SEC_SCALE = 1.0 / (_in_per_mm * 25.4 * (420.0 / (15.0 * 25.4)))
ax.set_title('SECTION - the whole cantilever, from the hogging band behind the column line '
             'to the free edge. One bar. Scale 1:%.0f at A3' % SEC_SCALE, fontsize=9, loc='left')
XL, XC = 0.0, L                 # free edge, column centre
X0 = XC - BAND_HALF             # back of the hogging band: where the bar starts
XB = XC + BAND_HALF + 300.0     # how far the slab is drawn back past the column
CB = -420.0                     # the column is drawn 420 below the soffit, then broken

ax.add_patch(Rectangle((XL, 0), XB, T, facecolor=GREY, edgecolor='black', lw=1.5))
ax.add_patch(Rectangle((X0, 0), BAND, T, facecolor='#e3f2fd', edgecolor='none'))
ax.plot([X0, X0], [0, 470], color=BLUE, lw=0.9, ls=(0, (6, 4)))
ax.plot([X0 + BAND, X0 + BAND], [0, 470], color=BLUE, lw=0.9, ls=(0, (6, 4)))
ax.annotate('', xy=(X0, 430), xytext=(X0 + BAND, 430),
            arrowprops=dict(arrowstyle='<->', color=BLUE, lw=1.3))
ax.text(X0 + BAND / 2, 470, 'hogging band 2.0 m\n(1.0 m each side of the column centre)',
        fontsize=7.6, color=BLUE, ha='center', va='bottom')
ax.add_patch(Rectangle((XC - COLV / 2, CB), COLV, -CB, facecolor='#90a4ae',
                       edgecolor='black', lw=1.2))
ax.plot([XC - COLV / 2 - 90, XC + COLV / 2 + 90], [CB + 40, CB - 40], color='black', lw=0.9)
ax.plot([XC - COLV / 2 - 90, XC + COLV / 2 + 90], [CB - 40, CB + 40], color='black', lw=0.9)
ax.text(XC + COLV / 2 + 120, -240, 'C23 300 x 900\n(300 across this section)', fontsize=7.4,
        ha='left', va='center')

# the bottom mesh, under everything
ax.plot([XL, XB], [30, 30], color=BLUE, lw=1.6)
ax.annotate('bottom mesh T10 @ 200', xy=(2450, 30), xytext=(2450, -170), fontsize=7.6,
            color=BLUE, ha='center', va='top',
            arrowprops=dict(arrowstyle='->', color=BLUE, lw=1.0))

# the bar: ONE line. over the column, along the cantilever, down the face, hooked back
bx, ty, by = 30.0, D, 30.0
path_x = [X0, bx + 20, bx, bx, bx + 20, bx + 200]
path_y = [ty, ty, ty - 20, by + 20, by, by]
ax.plot(path_x, path_y, color=RED, lw=2.6, solid_capstyle='butt', solid_joinstyle='round')
ax.annotate('T16 @ 333 c/c  -  3T16/m = %.0f mm2/m, ONE continuous bar' % AS_PROV,
            xy=(1000, ty), xytext=(760, 330), fontsize=8.4, color=RED, fontweight='bold',
            arrowprops=dict(arrowstyle='->', color=RED, lw=1.1))
ax.text(760, 265, 'starts over the column, at the back of the band; %d bars along the 13.00 m edge' % NBARS,
        fontsize=7.6, color=RED)

# dimensions: the two lengths that matter, plus the turn-down and the hook
ax.annotate('', xy=(XL, -640), xytext=(XC, -640),
            arrowprops=dict(arrowstyle='<->', color=TEAL, lw=1.5))
ax.plot([XL, XL], [-260, -660], color=TEAL, lw=0.7)
ax.plot([XC, XC], [CB, -660], color=TEAL, lw=0.7)
ax.text((XL + XC) / 2, -690, 'cantilever 1.65 m', fontsize=9, color=TEAL, ha='center', va='top')
ax.annotate('', xy=(-150, 0), xytext=(-150, T),
            arrowprops=dict(arrowstyle='<->', color=TEAL, lw=1.3))
ax.plot([0, -165], [0, 0], color=TEAL, lw=0.7)
ax.plot([0, -165], [T, T], color=TEAL, lw=0.7)
ax.text(-200, T / 2, 'turn-down 200 mm (full slab depth)', fontsize=7.8, color=TEAL,
        rotation=90, ha='center', va='center')
ax.annotate('', xy=(bx, -110), xytext=(bx + 200, -110),
            arrowprops=dict(arrowstyle='<->', color=TEAL, lw=1.3))
ax.plot([bx, bx], [by, -125], color=TEAL, lw=0.7)
ax.plot([bx + 200, bx + 200], [by, -125], color=TEAL, lw=0.7)
ax.text(bx + 100, -145, 'hook 200 mm back', fontsize=7.8, color=TEAL, ha='center', va='top')
ax.text(90, 345, 'FREE EDGE', fontsize=9.4, color='#b71c1c', fontweight='bold', ha='left', va='bottom')
ax.text(90, 305, 'no beam behind it', fontsize=8.0, color='#b71c1c', ha='left', va='top')
ax.annotate('', xy=(10, 215), xytext=(80, 295),
            arrowprops=dict(arrowstyle='->', color='#b71c1c', lw=1.1))
# the slab does not stop here
ax.plot([XB, XB - 60, XB - 60, XB], [T, T, 0, 0], color='black', lw=0.9)
ax.text(XB + 60, T / 2, 'slab\ncontinues', fontsize=7.2, va='center')
ax.set_xlim(-900, 3500); ax.set_ylim(-780, 620); ax.set_aspect('equal'); ax.axis('off')

# ================= plan of the edge: the comb (unchanged)
ax3 = fig.add_axes([0.04, 0.075, 0.92, 0.335])
ax3.set_title('PLAN OF THE SOUTH EDGE - the comb: T16 at 333 mm along the full 13.0 m', fontsize=9, loc='left')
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
ax3.text(6500, 700, 'T16 @ 333 mm, %d bars along the edge, turning down at the free face' % (n - 1),
         fontsize=9, color=RED, ha='center', fontweight='bold',
         bbox=dict(facecolor='#fff3e0', edgecolor='none', pad=2.0))
ax3.annotate('', xy=(0, -180), xytext=(13000, -180), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(6500, -330, '13.00 m', fontsize=8.4, ha='center')
ax3.annotate('', xy=(13600, 0), xytext=(13600, 1650), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(13750, 800, '1.65 m', fontsize=8.4, rotation=90, va='center')
ax3.set_xlim(-600, 14500); ax3.set_ylim(-600, 2100); ax3.set_aspect('equal'); ax3.axis('off')

fig.text(0.03, 0.030, 'There is no beam on the south edge: his drawing carries none and the plan on A25 says so. The anchorage is therefore the',
         fontsize=7.8, color=PURP)
fig.text(0.03, 0.014, 'turn-down and the hook, not a lap into a beam. Straight anchorage by bond would be %.0f mm at fbd = 0.30 sqrt(25); a free edge has not got it.' % LB,
         fontsize=7.8, color=PURP)
fig.text(0.62, 0.030, 'Bar cut length, bend radii and the hook anchorage are not detailed on this sheet.\n'
         'The top steel carries no schedule mark: the bar schedule holds the mesh only.',
         fontsize=7.4, color=PURP, va='top')
out = os.path.join(OUT, 'comb_detail.png')
fig.savefig(out)
print('saved', out, 'M %.1f kNm/m, As req %.0f, bars %d, section 1:%.0f at A3'
      % (M, AS_REQ, NBARS, SEC_SCALE))
