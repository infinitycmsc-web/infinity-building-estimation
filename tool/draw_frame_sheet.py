# -*- coding: utf-8 -*-
"""The frame as one phone-width sheet: the model, one frame line with its beam
moments, the worst five columns and the worst five beams."""
import json, math, os
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle, Circle

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
frame = D('frame3d.json')
cols = D('raft_columns.json')['columns']
geo = D('plan_geometry.json')
beams = geo['beams']
colByMark = {c['mark']: c for c in cols}
beamByMark = {b['mark']: b for b in beams}
design = {r['mark']: r for r in D('loads_design.json')}
H = frame['model']['height']
LEVELS = frame['model']['storeys']

INK = '#14213d'; MUT = '#5b6472'; RED = '#b00020'; BLUE = '#123a8c'; GREEN = '#0b6e0b'
fig = plt.figure(figsize=(7.76, 15.2), dpi=100, facecolor='white')
fig.text(0.5, 0.988, 'The frame, plan3', ha='center', fontsize=15, fontweight='bold', color=INK)
fig.text(0.5, 0.974, f'{len(frame["columns"])} columns, {len(D("plan_geometry.json")["beams"])} beam members, 10 storeys at 2.80 m. Gravity only, 1.4G + 1.6Q.',
         ha='center', fontsize=8.2, color=MUT)

# ---------------------------------------------------------------- plan
ax = fig.add_axes([0.05, 0.690, 0.90, 0.245])
ax.set_aspect('equal'); ax.axis('off')
# the south band with no beam in it
ax.add_patch(Rectangle((5.55, 25.15), 5.97, 13.0, facecolor='#fde8e8', edgecolor='none', zorder=0))
for b in beams:
    ax.plot([b['y1'], b['y2']], [b['x1'], b['x2']], color='#4b5563', lw=1.9, zorder=2)
for c in cols:
    ax.add_patch(Rectangle((c['cy'] - c['h'] / 2, c['cx'] - c['w'] / 2), c['h'], c['w'],
                           facecolor=BLUE, edgecolor='none', zorder=3))
for m in ('C22', 'C23', 'C24'):
    c = colByMark[m]
    ax.add_patch(Circle((c['cy'], c['cx']), 0.95, facecolor='none', edgecolor=RED, lw=1.4, zorder=4))
ax.text(6.9, 24.55, 'C22, C23, C24: no beam reaches them', fontsize=7.2, color=RED,
        ha='center', va='bottom')
ax.text(9.9, 31.4, 'this band has no beam:\nthe slab spans 5.6 m to B19', fontsize=7.2,
        color=RED, ha='center', va='center')

ax.set_xlim(2.0, 30.6); ax.set_ylim(23.6, 39.4)

# ------------------------------------------------------- one frame line
ax = fig.add_axes([0.05, 0.497, 0.90, 0.150])
ax.set_aspect('equal'); ax.axis('off')
line = ['C21', 'C26', 'C3', 'C10', 'C8', 'C2']
ys = [colByMark[m]['cy'] for m in line]
LO, HI = 4, 6          # the three floors drawn
for m in line:
    c = colByMark[m]
    ax.add_patch(Rectangle((c['cy'] - c['h'] / 2, 5 * H - 2.4), c['h'], 4.8,
                           facecolor='#dfe6f5', edgecolor=BLUE, lw=0.9, zorder=2))
seg = [r for r in frame['beams'] if r['level'] == 5 and
       abs(r['x1'] - 25.28) < 0.3 and abs(r['x2'] - 25.28) < 0.3]
SCALE = 1.0 / 90.0        # metres of drawing per kN.m
for r in sorted(seg, key=lambda r: r['name']):
    L = r['L']; q = (r['vi'] + r['vj']) / L
    xs, ms = [], []
    n = 30
    for i in range(n + 1):
        t = L * i / n
        xs.append(t); ms.append(-(r['mi'] + r['vi'] * t - q * t * t / 2))
    base = r['y1']
    ax.plot([base, r['y2']], [5 * H, 5 * H], color=INK, lw=2.0, zorder=3)
    ax.plot([base + t for t in xs], [5 * H + M * SCALE for M in ms], color=RED, lw=1.4, zorder=4)
    ax.plot([base, r['y2']], [5 * H, 5 * H], color=RED, lw=0.4, zorder=3)
    lab = []
    if abs(ms[0]) > 24:
        lab.append((base, ms[0], f'{abs(ms[0]):.0f}'))
    if abs(ms[-1]) > 24:
        lab.append((r['y2'], ms[-1], f'{abs(ms[-1]):.0f}'))
    k = max(range(len(ms)), key=lambda i: ms[i])
    if ms[k] < -14:
        lab.append((base + xs[k], ms[k], f'{abs(ms[k]):.0f}'))
    placed = []
    for (px, M, txt) in sorted(lab, key=lambda t: -abs(t[1])):
        if any(abs(px - q) < 1.1 for q in placed):
            continue
        placed.append(px)
        ax.text(px, 5 * H + M * SCALE + (0.22 if M > 0 else -0.22), txt, fontsize=6.6,
                color=RED, ha='center', va='bottom' if M > 0 else 'top')
fig.text(0.5, 0.665, 'one frame line (x = 25.28) - the beam moments at floor 5',
         fontsize=8.4, ha='center', color=INK, fontweight='bold')
fig.text(0.5, 0.487, 'kN.m, hogging up, sagging down. The same joint moment is what the columns '
         'at that joint carry.', fontsize=6.8, ha='center', color=MUT)
ax.set_xlim(min(ys) - 1.4, max(ys) + 1.4)
ax.set_ylim(5 * H - 2.3, 5 * H + 2.3)

# ------------------------------------------------------- worst columns
ax = fig.add_axes([0.06, 0.335, 0.90, 0.135]); ax.axis('off')
rows = sorted(frame['columns'], key=lambda r: -r['contour'])[:5]
ax.text(0, 1.0, 'The five worst columns, at the frame\'s own moments', fontsize=8.6,
        fontweight='bold', color=INK, va='top')
hdr = ['column', 'section', 'N kN', 'Mx', 'My', 'Mux', 'Muy', 'contour', 'linear']
xw = [0.00, 0.14, 0.34, 0.45, 0.55, 0.65, 0.75, 0.86, 0.95]
for x, h in zip(xw, hdr):
    ax.text(x, 0.82, h, fontsize=7.0, color=MUT, va='top',
            ha='right' if h not in ('column',) else 'left')
for i, r in enumerate(rows):
    y = 0.66 - i * 0.145
    vals = [r['mark'], r['section'], f"{r['N']:.0f}", f"{r['Mx']:.0f}", f"{r['My']:.0f}",
            f"{r['Mux']:.0f}", f"{r['Muy']:.0f}", f"{r['contour']:.2f}", f"{r['linear']:.2f}"]
    for k, (x, v) in enumerate(zip(xw, vals)):
        ax.text(x, y, v, fontsize=7.6, color=INK, va='top',
                ha='right' if k else 'left', fontweight='bold' if k in (0, 7) else 'normal')
ax.text(0, -0.02, 'contour = (Mx/Mux)^a + (My/Muy)^a, a = 1 + (1 - N/Nu); linear is the old '
        'N/Nu + Mx/Mux + My/Muy.', fontsize=6.4, color=MUT, va='top')

# --------------------------------------------------------- worst beams
ax = fig.add_axes([0.06, 0.175, 0.90, 0.135]); ax.axis('off')
worst = {}
for r in frame['beams']:
    M = max(abs(r['mi']), abs(r['mj']))
    if M > worst.get(r['mark'], (0,))[0]:
        worst[r['mark']] = (M, r['level'])
top = sorted(worst.items(), key=lambda kv: -kv[1][0])[:5]
ax.text(0, 1.0, 'The five worst beams, at the frame\'s own moments', fontsize=8.6,
        fontweight='bold', color=INK, va='top')
hdr = ['beam', 'w x h drawn', 'M kNm', 'K', 'h needed mm', 'V kN']
xw = [0.00, 0.14, 0.42, 0.55, 0.72, 0.92]
for x, h in zip(xw, hdr):
    ax.text(x, 0.80, h, fontsize=7.0, color=MUT, va='top', ha='right' if h != 'beam' else 'left')
for i, (m, (M, lv)) in enumerate(top):
    b = beamByMark[m]
    hd = design[m]['hGiven']
    w = b['drawnWidth']
    K = M * 1e6 / (0.67 * 25 * w * 1000 * (hd * 1000 - 58) ** 2)
    need = math.sqrt(M * 1e6 / (0.156 * 0.67 * 25 * w * 1000)) + 58
    V = max(abs(r['vi']) for r in frame['beams'] if r['mark'] == m)
    y = 0.63 - i * 0.145
    vals = [m, f'{w*1000:.0f} x {hd*1000:.0f}', f'{M:.0f}', f'{K:.2f}', f'{need:.0f}', f'{V:.0f}']
    for k, (x, v) in enumerate(zip(xw, vals)):
        col = RED if k in (3, 4) else INK
        ax.text(x, y, v, fontsize=7.6, color=col, va='top',
                ha='right' if k else 'left', fontweight='bold' if k == 0 else 'normal')
ax.text(0, -0.02, 'K = M / (0.67 fcu b d^2) with d = h - 58 mm; the singly-reinforced limit is '
        '0.156, so anything above it needs a deeper or wider section.', fontsize=6.4,
        color=MUT, va='top')

# --------------------------------------------------------------- footer
fig.text(0.06, 0.135, 'What is not in this frame', fontsize=8.6, fontweight='bold', color=INK)
fig.text(0.06, 0.122,
         'No wind and no seismic: the moments are gravity only. Members run centre to centre, so the\n'
         'joint region is not modelled. No cracking or long-term stiffness. The stair shaft is one\n'
         'vertical element with the four walls\' combined section, not four walls.',
         fontsize=7.0, color=MUT, va='top')
fig.text(0.06, 0.075,
         'The check behind it', fontsize=8.6, fontweight='bold', color=INK)
_sc = frame.get('supportChecks') or frame.get('model', {}).get('supportChecks')
if _sc:
    _col = _sc['column']
    _out = _sc['outsideFace']
    _drop = frame.get('droppedMembers') or frame.get('model', {}).get('droppedMembers') or []
    _worst = max(_sc['list'], key=lambda c: c['outsideFace']) if _sc['list'] else None
    _line = (f'Every one of the {_col} column supports sits inside its column face - '
             f'none was moved onto a column it does not touch' if _out == 0 else
             f'{_out} of {_col} column supports sit outside their column face: '
             + ', '.join(f'{c["mark"]} at {c["station"]:.2f} m {c["outsideFace"]:.2f} m out'
                         for c in _sc['list'] if not c['inside']))
    fig.text(0.06, 0.088, _line, fontsize=7.0, color=(GREEN if _out == 0 else RED), va='top')

fig.text(0.06, 0.062,
         f'Applied {frame["equilibrium"]["applied"]:,.1f} kN factored, reactions '
         f'{frame["equilibrium"]["reactions"]:,.1f} kN, out of balance '
         f'{frame["equilibrium"]["outOfBalance"]:.4f} kN. The solver was checked against nine\n'
         'closed-form answers before it touched the building: wL2/8, wL2/12, wL2/2, wL4/8EI, a portal\n'
         'frame\'s rotation and both column moments, a lateral PL3/3EI and PL/EA.',
         fontsize=7.0, color=MUT, va='top')

out = os.path.join(OUT, 'frame_sheet.png')
fig.savefig(out, dpi=100, facecolor='white')
print('saved', out)
