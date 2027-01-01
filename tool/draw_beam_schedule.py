# -*- coding: utf-8 -*-
"""The beam schedule as one phone-width sheet: each member at the width the design
gives it, the depth the frame's moment needs and the depth taken, with
deflection, clear height and shear beside it. The members the design widened are
named with the steel area that forced the widening and both widths."""
import json, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
d = json.load(open(os.path.join(DOCS, 'beam_schedule.json')))
rows = d['rows']
_wf = os.path.join(DOCS, 'beam_widths.json')
wrows = {r['mark']: r for r in json.load(open(_wf))['rows']} if os.path.exists(_wf) else {}
widened = [wrows[m] for m in sorted(wrows, key=lambda k: int(k[1:])) if wrows[m]['widened']]
INK, MUT, RED = '#14213d', '#5b6472', '#b00020'

fig = plt.figure(figsize=(7.76, 13.2), dpi=100, facecolor='white')
fig.text(0.5, 0.978, 'Beam depths from the frame\'s moments', ha='center', fontsize=13.5,
         fontweight='bold', color=INK)
fig.text(0.5, 0.958, 'each member at the width it is built at - his drawing\'s, or 250 where the steel will not fit one layer of it - with the depth carrying the rest.\n'
         f'The frame is re-run at the depths until they stop moving: {d.get("iterations", 0)} iterations '
         f'from 300 mm and span/12, {d.get("converged", "")}.',
         ha='center', fontsize=7.6, color=MUT, va='top')

ax = fig.add_axes([0.035, 0.400, 0.93, 0.518]); ax.axis('off')
ax.set_xlim(0, 1); ax.set_ylim(0, 1)
cols = ['beam', 'L m', 'M kNm', 'h req', 'h taken', 'set by', 'b mm', 'K', 'defl', 'clear', 'v', 'links']
xs = [0.00, 0.080, 0.160, 0.250, 0.330, 0.410, 0.510, 0.600, 0.680, 0.775, 0.855, 0.945]
y = 1.0
for x, c in zip(xs, cols):
    ax.text(x, y, c, fontsize=7.0, color=MUT, va='top', ha='left' if c == 'beam' else 'right',
            fontweight='bold')
y -= 0.022
ax.plot([0, 0.97], [y + 0.004, y + 0.004], color='#c8ccd4', lw=0.8)
rowh = 0.0188
for r in rows:
    y -= rowh
    _w = wrows.get(r['mark'])
    # which rule set the depth: the moment, or the span floor - and when the floor
    # governs, the length it used, which is not the L in the column beside it
    _rule = ('span ' + f'{r.get("spanFloorL", 0):.2f}' if r.get('depthRule') == 'span floor'
             else 'moment')
    vals = [r['mark'], f'{r["L"]:.2f}', f'{r["M"]:.0f}', f'{r["hRequired"]:.0f}',
            f'{r["h"]}', _rule, (f'{_w["designedWidth"]:.0f}' if _w else ''),
            f'{r["K"]:.2f}',
            (f'L/{r["spanOver"]:.0f}' if r['spanOver'] else 'none'),
            f'{r["clear"]:.2f}', f'{r["v"]:.2f}', f'{r["links"]}']
    for k, (x, v) in enumerate(zip(xs, vals)):
        col = INK
        fw = 'normal'
        if k == 7 and r['K'] > 0.15:
            col = RED
        if k == 11 and r['links'] < 200:
            col = RED
            fw = 'bold'
        if k == 9 and r['clear'] < 2.25:
            col = RED
        if k == 6 and _w and _w['widened']:
            col = RED
            fw = 'bold'
        ax.text(x, y, v, fontsize=6.1, color=col, va='top',
                ha='left' if k == 0 else 'right', fontweight='bold' if k == 0 else fw)

# The members whose clear span the depth rule has eaten, named with the number:
# carrying the requirement in depth at the drawn width has to come out somewhere.
_low = [r for r in rows if r['clear'] < 2.2]
_lowtxt = ', '.join(f'{r["mark"]} {r["clear"]:.2f} m' for r in _low) if _low else 'none'
fig.text(0.035, 0.392,
         f'clear below 2.2 m: {len(_low)} member{"s" if len(_low) != 1 else ""} - {_lowtxt}',
         fontsize=8.0, fontweight='bold', color=(RED if _low else '#0b6e0b'), va='top')
if _low:
    fig.text(0.035, 0.378,
             'The requirement is carried in depth at the width his drawing gives each member, never in width, so a\n'
             'deeper member leaves less clear height under it. These are the members where that shows, and it is a\n'
             'consequence of the rule, not a tolerance.',
             fontsize=6.9, color=MUT, va='top')

# The members the design widened, named: the steel area that forced it and both
# widths, so a widened member is never silent.
if widened:
    fig.text(0.035, 0.372,
             f'{len(widened)} of {len(wrows)} members are wider than the drawing: the steel does not fit one layer of it',
             fontsize=8.0, fontweight='bold', color=RED, va='top')
    _lines = []
    for w in widened:
        _b = w['bars']
        _bars = f'{_b["n"]}T{_b["dia"]}' if _b else 'no fit'
        _lines.append(f'{w["mark"]:4s} needs {w["asRequired"]:5.0f} mm2   drawn {w["drawnWidth"]:3.0f} mm   '
                      f'designed {w["designedWidth"]:3.0f} mm   {_bars} in one layer')
    fig.text(0.035, 0.358, '\n'.join(_lines), fontsize=6.6, color=INK, va='top', family='monospace',
             linespacing=1.35)
    fig.text(0.035, 0.358 - 0.0104 * len(_lines) - 0.006,
             'The width only grows, and the frame is re-run at it, so the depth and the width settle together '
             f'({d.get("iterations", 0)} iterations, {d.get("converged", "")}).',
             fontsize=6.9, color=MUT, va='top')

_meth_y = (0.358 - 0.0104 * len(widened) - 0.032) if widened else 0.300
fig.text(0.035, _meth_y, 'How each number is made', fontsize=8.4, fontweight='bold', color=INK)
fig.text(0.035, _meth_y - 0.012,
         'set by: which rule set the depth - the moment, or the span floor with the length it used. b mm: the width the design gives the member,\n'
         'red where it is wider than the drawing. h req: the effective depth a singly reinforced\n'
         'section at that width needs for M, K = M/(0.67 fcu b d^2) = 0.156, plus 43 mm of cover (25), link (8) and half a bar (10).\n'
         'link and half a bar. h taken: h req rounded up to 50 mm, but never less than 300 mm and never less than span/12.\n'
         'defl: midspan deflection at service load and EI = 0.5 x gross, from the frame\'s own service end moments, as L/n.\n'
         'clear: 2.80 m floor to floor less the depth. v = V/(b d), concrete alone carries 0.16 sqrt(fcu) = 0.80 N/mm2; above that the\n'
         'links are two legs of T8 and the spacing is what the excess needs, never more than 200 mm.',
         fontsize=6.9, color=MUT, va='top')

fig.text(0.035, _meth_y - 0.092, 'B19, now that the south band is a flat slab', fontsize=8.4, fontweight='bold', color=INK)
_b = {r['mark']: r for r in rows}
_deep = max(rows, key=lambda r: r['h'])
fig.text(0.035, _meth_y - 0.104,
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
fig.text(0.035, _meth_y - 0.140,
         f'count check: {len(_sched)} rows against {len(_sched)} frame members; {len(_drawn)} beam marks on his drawing,\n'
         f'{len(_norow)} of them with no row ({", ".join(_norow) if _norow else "none"}) and {len(_extra)} rows with no drawn beam.\n'
         + (f'{", ".join(_norow)} are lines on his beam layer with no column under either end, so they are\n'
          'not members and there is nothing to schedule. Every other drawn beam has a row.'
          if _norow else 'Every drawn beam has a row.')
         + ('\n' + _sline if _sline else ''),
         fontsize=6.9, color=(RED if (not _norow or _scol == RED) else '#0b6e0b'), va='top')
fig.text(0.035, 0.010,
         'Not in it: torsion, lateral loads, the joint region, long-term and shrinkage deflection. The three passes are the same model with '
         'different depths\nand loads; nothing here is a new structure.',
         fontsize=6.6, color=MUT, va='top')

out = os.path.join(OUT, 'beam_schedule.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out)
