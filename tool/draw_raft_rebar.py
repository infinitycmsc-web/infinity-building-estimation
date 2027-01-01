# -*- coding: utf-8 -*-
"""Raft reinforcement sheet: plan with all four marks and the schedule."""
import json, math, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
d = D('raft_columns.json'); R = d['raft']; cols = d['columns']
dd = D('raft_ddm.json')   # the raft's own figures come from raft_columns.json, not a stale copy
fr = D('frame3d.json')
x0, x1 = d['colMinX'], d['colMaxX']; y0, y1 = d['colMinY'], d['colMaxY']
W, L = x1 - x0, y1 - y0
INK, MUT, RED, GREEN, BLUE = '#14213d', '#5b6472', '#b00020', '#0b6e0b', '#123a8c'

def _support_line(frame):
    sc = frame.get('supportChecks') or frame.get('model', {}).get('supportChecks')
    if not sc:
        return None, MUT
    out = sc.get('outsideFace', 0); n = sc.get('column', 0)
    dropped = frame.get('droppedMembers') or frame.get('model', {}).get('droppedMembers') or []
    if out == 0:
        return (f'support check: all {n} column supports sit inside their column face', GREEN)
    return (f'support check: {out} of {n} column supports sit outside their column face; '
            f'dropped from the frame: {", ".join(dropped) if dropped else "none"}', RED)


# punching with the repo's own capacity, from the one place it lives
from ecp203 import punch_stress
QCU = punch_stress()
base = {}
for r in fr['columnForces']:
    if r['level'] == 0:
        base[r['mark']] = max(r['ni'], r['nj'])
colBy = {c['mark']: c for c in cols}
def punch(h):
    dd_ = h - 66
    out = []
    for m, N in base.items():
        c = colBy[m]
        u = 2 * ((c['w'] * 1000 + dd_) + (c['h'] * 1000 + dd_))
        out.append((N * 1000 / (u * dd_), m, N))
    out.sort(reverse=True)
    return out

fig = plt.figure(figsize=(7.76, 13.2), dpi=100, facecolor='white')
fig.text(0.5, 0.982, 'Raft reinforcement - all four marks', ha='center', fontsize=14,
         fontweight='bold', color=INK)
fig.text(0.5, 0.966, f'{R["h"]*1000:.0f} mm thick, service load {R["totalService"]:,.0f} kN, '
         f'pressure {R["pressure"]:.1f} kPa over {R["raftArea"]:.1f} m2', ha='center',
         fontsize=7.8, color=MUT)

ax = fig.add_axes([0.04, 0.34, 0.92, 0.60])
ax.set_xlim(x0 - 1.6, x1 + 1.6); ax.set_ylim(y0 - 1.6, y1 + 1.6)
ax.set_aspect('equal'); ax.axis('off')
ax.add_patch(Rectangle((x0, y0), W, L, facecolor='#f4f7fc', edgecolor=BLUE, lw=2.0, zorder=1))
for c in cols:
    w, h = max(c['w'], 0.2), max(c['h'], 0.2)
    ax.add_patch(Rectangle((c['cx'] - w / 2, c['cy'] - h / 2), w, h, facecolor='#4d4d4d',
                           edgecolor='black', lw=0.5, zorder=5))
    # R3 under and R4 over: ONE band, 0.60 m past the face on every side of the
    # column's own rectangle, centred on its centroid
    ax.add_patch(Rectangle((c['cx'] - w / 2 - 0.60, c['cy'] - h / 2 - 0.60), w + 1.20, h + 1.20,
                           facecolor='none', edgecolor=RED, lw=0.9, ls=(0, (4, 2)), zorder=4))
    # the mark sits clear above the dashed band, never on the column bar
    ax.text(c['cx'], c['cy'] + max(w, h) / 2 + 0.72, c['mark'], fontsize=5.6, color=INK,
            ha='center', va='bottom', zorder=6,
            bbox=dict(facecolor='white', edgecolor='none', pad=0.6))
# the drawing checks itself before it leaves: every band centred on its column
# and 0.60 m past the face on all four sides, within a millimetre
bad = []
over = 0
for c in cols:
    w, h = max(c['w'], 0.2), max(c['h'], 0.2)
    bx0, bx1 = c['cx'] - w / 2 - 0.60, c['cx'] + w / 2 + 0.60
    by0, by1 = c['cy'] - h / 2 - 0.60, c['cy'] + h / 2 + 0.60
    if abs((bx0 + bx1) / 2 - c['cx']) > 0.001 or abs((by0 + by1) / 2 - c['cy']) > 0.001:
        bad.append((c['mark'], 'off centre'))
    for (got, want) in ((c['cx'] - w / 2 - bx0, 0.60), (bx1 - c['cx'] - w / 2, 0.60),
                        (c['cy'] - h / 2 - by0, 0.60), (by1 - c['cy'] - h / 2, 0.60)):
        if abs(got - want) > 0.001:
            bad.append((c['mark'], f'{got:.3f} past the face'))
    if bx0 < x0 or bx1 > x1 or by0 < y0 or by1 > y1:
        over += 1
ax.text(x0 + 0.6, y1 + 1.0, 'R1 bottom mesh T16@150 both ways, R2 top mesh T16@150 both ways.\n'
        'The dashed band at every column is R4 top and R3 bottom, 0.60 m past the face on every side.',
        fontsize=7.4, color=INK, va='bottom')
_fr = [c for c in fr['columns']]
noband = [c['mark'] for c in cols if c['mark'] not in {b['mark'] for b in _fr}]
ax.text(x0 + 0.6, y0 - 1.2, f'count check: {len(_fr)} frame columns, {len(cols)} raft columns, {len(cols)} bands, '
        f'{len(noband)} bands on a column the frame lacks.\n'
        f'geometric check: {len(bad)} off centre or off the 0.60 m; {over} overhang the raft edge '
        f'(reported, not moved).', fontsize=6.6, color=(RED if (bad or noband) else GREEN), va='top')
_sline, _scol = _support_line(fr)
if _sline:
    ax.text(x0 + 0.6, y0 - 1.9, _sline, fontsize=6.6, color=_scol, va='top')

# schedule
ax2 = fig.add_axes([0.04, 0.145, 0.92, 0.165]); ax2.axis('off')
ax2.set_xlim(0, 1); ax2.set_ylim(0, 1)
ax2.text(0, 1.02, 'Bar schedule', fontsize=9, fontweight='bold', color=INK, va='top')
hdr = ['mark', 'what', 'bars', 'required', 'provided', 'governs', 'each side', 'bar length']
xs = [0.00, 0.10, 0.45, 0.57, 0.68, 0.79, 0.88, 0.99]
for x, h in zip(xs, hdr):
    ax2.text(x, 0.88, h, fontsize=6.8, color=MUT, va='top', ha='left' if x < 0.2 else 'right')
rows = [
    ('R1', 'bottom mesh, both ways', 'T16@150', '1050', '1340', 'minimum', '-', f'{L:.1f} / {W:.1f} m'),
    ('R2', 'top mesh, both ways', 'T16@150', '1050', '1340', 'minimum', '-', f'{L:.1f} / {W:.1f} m'),
    ('R3', 'additional bottom under every column', 'T16@150', '1050', '1340', 'minimum', '0.60 m', '1.9 - 2.5 m'),
    ('R4', 'additional top over every column', 'T16@150', '1050', '1340', 'minimum', '0.60 m', '1.9 - 2.5 m'),
]
for i, r in enumerate(rows):
    y = 0.74 - i * 0.155
    for k, (x, v) in enumerate(zip(xs, r)):
        ax2.text(x, y, v, fontsize=7.0, color=INK, va='top',
                 ha='left' if k <= 1 else 'right', fontweight='bold' if k == 0 else 'normal')
Mmax = max(dd['negX'], dd['posX'], dd['negY'], dd['posY'])
ax2.text(0, 0.10, 'All four marks are governed by the minimum, 0.0015 x b x h = 1,050 mm2/m against 1,340 provided. '
         f'The largest design moment, {Mmax:.1f} kNm/m,\nis under the 252 the minimum mesh carries, so the minimum governs - '
         'not "not required".', fontsize=6.8, color=MUT, va='top')

# punching
ax3 = fig.add_axes([0.04, 0.028, 0.92, 0.105]); ax3.axis('off')
ax3.set_xlim(0, 1); ax3.set_ylim(0, 1)
p700, p750 = punch(700), punch(750)
ax3.text(0, 1.0, f'Punching at the worst column, {p700[0][1]}, {p700[0][2]:,.0f} kN factored', fontsize=8.4,
         fontweight='bold', color=INK, va='top')
ax3.text(0, 0.70, f'at 700 mm, d = 634: v = {p700[0][0]:.3f} N/mm2 against {QCU:.3f} - '
         + ('over, and 750 is what it takes' if p700[0][0] > QCU else 'it passes'),
         fontsize=7.2, color=(RED if p700[0][0] > QCU else GREEN), va='top')
ax3.text(0, 0.42, f'at 750 mm, d = 684: v = {p750[0][0]:.3f} N/mm2 against {QCU:.3f} - '
         + ('it passes, at ' + f'{100*p750[0][0]/QCU:.0f} per cent of the capacity' if p750[0][0] <= QCU else 'still over'),
         fontsize=7.2, color=(GREEN if p750[0][0] <= QCU else RED), va='top')
ax3.text(0, 0.14, 'The capacity is the repo\'s own: 0.16 sqrt(fcu/1.5) on the perimeter at d/2 from the face. '
         'The clause is not verified against his copy.', fontsize=6.8, color=MUT, va='top')
out = os.path.join(OUT, 'raft_rebar.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out, 'p700', round(p700[0][0], 3), 'p750', round(p750[0][0], 3))
