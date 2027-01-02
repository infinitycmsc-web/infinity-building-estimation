# -*- coding: utf-8 -*-
"""A25a: the comb steel at the free edge of the south cantilever, drawn.

He asked for it by name at 2:34: "تسليح مش عمود تسليح هنسلح حديد شوكة" - reinforcement,
not a column; the free edge is reinforced with comb steel. So this sheet draws what
the A25 sentence only described: the section at the free edge, the section at the
first column line where the hogging moment is, and the plan of the edge showing the
bars as the comb along its length.

Numbers, all from the plate on A25:
  slab 200 mm, d 172, factored load 13.7 kN/m2
  cantilever 1.65 m -> M = w L^2 / 2 = 13.7 x 1.65^2 / 2 = 18.7 kNm/m
  As required at fy 400, z = 0.95 d = 163 mm: 18.7e6 / (0.87 x 400 x 163) = 330 mm2/m
  provided: his 3T16/m = 603 mm2/m, so the band steel carries the cantilever.
  straight anchorage by bond, fbd = 0.30 sqrt(25) = 1.5 N/mm2: 16/4 x (400/1.15)/1.5 = 928 mm
  the edge beam is 250 wide, so 928 mm cannot be had straight in it: the slab bars
  must lap the edge beam's top bars, and that lap is NOT detailed here.
"""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, FancyArrowPatch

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

fig = plt.figure(figsize=(15, 10.2), dpi=185)
fig.text(0.03, 0.955, 'SET A  -  SHEET A25a  -  COMB STEEL AT THE FREE EDGE OF THE SOUTH CANTILEVER',
         fontsize=12.5, fontweight='bold')
fig.text(0.03, 0.925, 'Cantilever 1.65 m, slab 200 mm, d 172. M = 13.7 x 1.65^2/2 = %.1f kNm/m. '
         'fy design %.0f N/mm2 (400/1.15), z = 0.826d = %.0f mm, As = M/(z fy) = %.0f mm2/m; '
         'provided 3T16/m = %.0f mm2/m.' % (M, FY, Z, AS_REQ, AS_PROV), fontsize=8.4)

# ---------------- section at the free edge
ax1 = fig.add_axes([0.03, 0.58, 0.46, 0.30])
ax1.set_title('SECTION A - free edge, scale 1:20', fontsize=9, loc='left')
ax1.add_patch(Rectangle((0, 0), 1650, T, facecolor='#eceff1', edgecolor='black', lw=1.4))
for k in range(3):
    ax1.plot([-260, 1500], [D - 8 * k, D - 8 * k], color='#c62828', lw=2.2)
# the turn-down and the hook at the free face; there is no beam behind it
ax1.plot([0, -60, -60, -200], [D, D - 60, -140, -140], color='#c62828', lw=2.4)
ax1.annotate('', xy=(-10, -140), xytext=(-10, D), arrowprops=dict(arrowstyle='<->', color='#00695c', lw=1.6))
ax1.text(30, -170, 'turn-down 200 mm (full slab depth), hook 200 mm back', fontsize=7.4, color='#00695c')
ax1.text(-1450, 230, 'FREE EDGE - no beam behind it', fontsize=8.6, color='#b71c1c', fontweight='bold', ha='left')
ax1.text(-1450, -430, 'The 928 mm straight anchorage has nowhere to go at a free edge,\n'
                      'so the bars turn down and hook. A hook anchorage is not\n'
                      'verified here against any code clause.', fontsize=7.2, color='#6a1b9a', ha='left', va='top')
ax1.text(700, D + 40, 'T16 @ 333 (3T16/m)', fontsize=8, color='#c62828', fontweight='bold')
ax1.set_xlim(-1500, 1800); ax1.set_ylim(-560, 340); ax1.set_aspect('equal'); ax1.axis('off')

# ---------------- section at the first column line
ax2 = fig.add_axes([0.51, 0.58, 0.46, 0.30])
ax2.set_title('SECTION B - at the first column line, hogging zone, scale 1:20', fontsize=9, loc='left')
ax2.add_patch(Rectangle((0, 0), 2400, T, facecolor='#eceff1', edgecolor='black', lw=1.4))
ax2.add_patch(Rectangle((900, -600), 300, 800, facecolor='#90a4ae', edgecolor='black', lw=1.2))
ax2.plot([0, 2000], [D, D], color='#c62828', lw=2.6)
ax2.plot([0, 2000], [20, 20], color='#1565c0', lw=2.0)
ax2.text(1050, D + 45, 'top: 3T16/m over the column, 2.0 m band', fontsize=7.8, color='#c62828', fontweight='bold')
ax2.text(120, 60, 'bottom mesh T10@200', fontsize=7.4, color='#1565c0')
ax2.text(950, -700, 'C column', fontsize=7.6, ha='center')
ax2.annotate('', xy=(0, D + 40), xytext=(900, D + 40), arrowprops=dict(arrowstyle='<->', color='#00695c', lw=1.4))
ax2.text(0, D + 110, 'the same bars run back over the support: this is the hogging zone', fontsize=7.4, color='#00695c')
ax2.set_xlim(-200, 2500); ax2.set_ylim(-900, 560); ax2.set_aspect('equal'); ax2.axis('off')

# ---------------- plan of the edge: the comb
ax3 = fig.add_axes([0.04, 0.07, 0.92, 0.42])
ax3.set_title('PLAN OF THE SOUTH EDGE - the comb: T16 at 333 mm along the full 13.0 m', fontsize=9, loc='left')
ax3.add_patch(Rectangle((0, 0), 13000, 1650, facecolor='#fff3e0', edgecolor='#e65100', lw=2.6))
n = int(13000 / 333) + 1
for k in range(n):
    x = 160 + k * 333
    if x > 12850:
        break
    ax3.plot([x, x], [80, 1500], color='#c62828', lw=1.5)
ax3.plot([0, 13000], [1650, 1650], color='#e65100', lw=2.0, ls='--')
ax3.text(6500, 1700, 'column line at the back of the cantilever (hogging)', fontsize=8, color='#e65100', ha='center')
ax3.text(6500, 700, 'T16 @ 333 mm, %d bars along the edge, turning down at the free face' % (n - 1),
         fontsize=9, color='#c62828', ha='center', fontweight='bold')
ax3.annotate('', xy=(0, -180), xytext=(13000, -180), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(6500, -330, '13.00 m', fontsize=8.4, ha='center')
ax3.annotate('', xy=(13600, 0), xytext=(13600, 1650), arrowprops=dict(arrowstyle='<->', color='black', lw=1.2))
ax3.text(13750, 800, '1.65 m', fontsize=8.4, rotation=90, va='center')
ax3.set_xlim(-600, 14500); ax3.set_ylim(-600, 2100); ax3.set_aspect('equal'); ax3.axis('off')

fig.text(0.03, 0.028, 'There is no beam on the south edge: his drawing carries none and the plan on A25 says so. The anchorage is therefore the',
         fontsize=7.8, color='#6a1b9a')
fig.text(0.03, 0.012, 'turn-down and the hook, not a lap into a beam. Straight anchorage by bond would be %.0f mm at fbd = 0.30 sqrt(25); a free edge has not got it.' % LB,
         fontsize=7.8, color='#6a1b9a')
out = os.path.join(OUT, 'comb_detail.png')
fig.savefig(out)
print('saved', out, 'M %.1f kNm/m, As req %.0f, bars %d' % (M, AS_REQ, n - 1))
