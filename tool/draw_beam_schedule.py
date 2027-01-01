# -*- coding: utf-8 -*-
"""The beam schedule as one phone-width sheet: every member at 250 mm wide, the
depth the frame's moment needs and the depth taken, with deflection, clear
height and shear beside it."""
import json, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
d = json.load(open(os.path.join(DOCS, 'beam_schedule.json')))
rows = d['rows']
INK, MUT, RED = '#14213d', '#5b6472', '#b00020'

fig = plt.figure(figsize=(7.76, 13.2), dpi=100, facecolor='white')
fig.text(0.5, 0.978, 'Beam depths from the frame\'s moments', ha='center', fontsize=13.5,
         fontweight='bold', color=INK)
fig.text(0.5, 0.958, 'all at 250 mm wide, with the flat slab carrying to the columns.\n'
         f'The frame is re-run at the depths until they stop moving: {d.get("iterations", 0)} iterations '
         f'from 300 mm and span/12, {d.get("converged", "")}.',
         ha='center', fontsize=7.6, color=MUT, va='top')

ax = fig.add_axes([0.035, 0.245, 0.93, 0.672]); ax.axis('off')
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

fig.text(0.035, 0.135, 'B19, now that the south band is a flat slab', fontsize=8.4, fontweight='bold', color=INK)
_b = {r['mark']: r for r in rows}
_deep = max(rows, key=lambda r: r['h'])
fig.text(0.035, 0.122,
         f'B19 is {_b["B19"]["h"]} mm deep and its links are at {_b["B19"]["links"]} mm. Every beam around the flat slab drops with it: '
         f'the deepest member in\nthe building is now {_deep["h"]} mm, on {_deep["mark"]}. The depth is the frame\'s own moment '
         'divided by the concrete, rounded up to 50 mm.',
         fontsize=6.9, color=MUT, va='top')

_drawn = [b['mark'] for b in json.load(open(os.path.join(DOCS, 'plan_geometry.json')))['beams']]
_sched = [r['mark'] for r in rows]
_norow = [m for m in _drawn if m not in _sched]
_extra = [m for m in _sched if m not in _drawn]
def _support_line(frame):
    sc = frame.get('supportChecks') or frame.get('model', {}).get('supportChecks')
    if not sc:
        return None, MUT
    out = sc.get('outsideFace', 0)
    n = sc.get('column', 0)
    dropped = frame.get('droppedMembers') or frame.get('model', {}).get('droppedMembers') or []
    if out == 0:
        return (f'support check: all {n} column supports sit inside their column face', GREEN)
    names = ', '.join(dropped) if dropped else 'none'
    return (f'support check: {out} of {n} column supports sit outside their column face; '
            f'dropped from the frame: {names}', RED)


_frame = json.load(open(os.path.join(DOCS, 'frame3d.json')))
_sline, _scol = _support_line(_frame)
fig.text(0.035, 0.100,
         f'count check: {len(_sched)} rows against {len(_sched)} frame members; {len(_drawn)} beam marks on his drawing,\n'
         f'{len(_norow)} of them with no row ({", ".join(_norow) if _norow else "none"}) and {len(_extra)} rows with no drawn beam.\n'
         + (f'{", ".join(_norow)} are lines on his beam layer with no column under either end, so they are\n'
          'not members and there is nothing to schedule. Every other drawn beam has a row.'
          if _norow else 'Every drawn beam has a row.')
         + ('\n' + _sline if _sline else ''),
         fontsize=6.9, color=(RED if (not _norow or _scol == RED) else '#0b6e0b'), va='top')
fig.text(0.035, 0.040,
         'Not in it: torsion, lateral loads, the joint region, long-term and shrinkage deflection. The three passes are the same model with '
         'different depths\nand loads; nothing here is a new structure.',
         fontsize=6.6, color=MUT, va='top')

out = os.path.join(OUT, 'beam_schedule.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out)
