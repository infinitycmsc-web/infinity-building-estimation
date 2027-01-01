# -*- coding: utf-8 -*-
"""The beam schedule as one phone-width sheet: every member at 250 mm wide, the
depth the frame's moment needs and the depth taken, with deflection, clear
height and shear beside it."""
import json, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
d = json.load(open(os.path.join(ROOT, 'docs', 'beam_schedule.json')))
rows = d['rows']
INK, MUT, RED = '#14213d', '#5b6472', '#b00020'

fig = plt.figure(figsize=(7.76, 13.2), dpi=100, facecolor='white')
fig.text(0.5, 0.982, 'Beam depths from the frame\'s moments', ha='center', fontsize=14.5,
         fontweight='bold', color=INK)
fig.text(0.5, 0.966, 'all at 250 mm wide. Two passes of the frame: the depths came from the first, '
         'the moments here from the second.', ha='center', fontsize=7.6, color=MUT)

ax = fig.add_axes([0.035, 0.245, 0.93, 0.700]); ax.axis('off')
ax.set_xlim(0, 1); ax.set_ylim(0, 1)
cols = ['beam', 'L m', 'M kNm', 'h req', 'h taken', 'K', 'defl', 'clear m', 'v', 'links']
xs = [0.00, 0.10, 0.20, 0.33, 0.44, 0.55, 0.65, 0.77, 0.87, 0.97]
y = 1.0
for x, c in zip(xs, cols):
    ax.text(x, y, c, fontsize=7.0, color=MUT, va='top', ha='left' if c == 'beam' else 'right',
            fontweight='bold')
y -= 0.022
ax.plot([0, 0.97], [y + 0.004, y + 0.004], color='#c8ccd4', lw=0.8)
rowh = 0.0188
for r in rows:
    y -= rowh
    vals = [r['mark'], f'{r["L"]:.2f}', f'{r["M"]:.0f}', f'{r["hRequired"]:.0f}',
            f'{r["h"]}', f'{r["K"]:.2f}',
            (f'L/{r["spanOver"]:.0f}' if r['spanOver'] else 'none'),
            f'{r["clear"]:.2f}', f'{r["v"]:.2f}', f'{r["links"]}']
    for k, (x, v) in enumerate(zip(xs, vals)):
        col = INK
        fw = 'normal'
        if k == 5 and r['K'] > 0.15:
            col = RED
        if k == 9 and r['links'] < 200:
            col = RED
            fw = 'bold'
        if k == 7 and r['clear'] < 2.25:
            col = RED
        ax.text(x, y, v, fontsize=6.6, color=col, va='top',
                ha='left' if k == 0 else 'right', fontweight='bold' if k == 0 else fw)

fig.text(0.035, 0.225, 'How each number is made', fontsize=8.4, fontweight='bold', color=INK)
fig.text(0.035, 0.212,
         'h req: the effective depth a singly reinforced 250 mm section needs for M, K = M/(0.67 fcu b d^2) = 0.156, plus 58 mm of cover,\n'
         'link and half a bar. h taken: h req rounded up to 50 mm, but never less than 300 mm and never less than span/12.\n'
         'defl: midspan deflection at service load and EI = 0.5 x gross, from the frame\'s own service end moments, as L/n.\n'
         'clear: 2.80 m floor to floor less the depth. v = V/(b d), concrete alone carries 0.16 sqrt(fcu) = 0.80 N/mm2; above that the\n'
         'links are two legs of T8 and the spacing is what the excess needs, never more than 200 mm.',
         fontsize=6.9, color=MUT, va='top')

fig.text(0.035, 0.135, 'B19 and the south band, three ways', fontsize=8.4, fontweight='bold', color=INK)
fig.text(0.035, 0.122,
         'as drawn - the frame gives B19 69 kN/m, M 96.6 kNm, so 450 mm deep and links at 175 mm, the only member that needs closer than 200.\n'
         'with a beam in the band - B19 falls to 20 kN/m and 300 mm, but the new beam spans 12.9 m at 50 kN/m and would need about 1,100 mm.\n'
         'if the 200 mm slab he has drawn there spans the band one way - B19 takes 39 kN/m, needs about 350 mm, and the slab is L/d 32.',
         fontsize=6.9, color=MUT, va='top')

fig.text(0.035, 0.055,
         'Not in it: torsion, lateral loads, the joint region, long-term and shrinkage deflection. The three passes are the same model with '
         'different depths\nand loads; nothing here is a new structure.',
         fontsize=6.6, color=MUT, va='top')

out = '/downloads/beam_schedule.png'
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out)
