# -*- coding: utf-8 -*-
"""Build a structural model from a real office DXF: axes, columns, slabs, beams, voids, walls."""
import re, sys
sys.path.insert(0, '/workspace/dxf')
import dxf as D

def _thk(layer, prefix):
    m = re.search(prefix + r'(\d{2})', layer, re.I)
    return int(m.group(1))/100.0 if m else None

def build(path):
    units, ents, _ = D.parse(path)
    lines, polys = [], []
    for e in ents:
        t = e.get('type'); lay = (e.get(8) or [''])[0]
        if t == 'LINE':
            lines.append(dict(layer=lay, x1=D.num(e,10), y1=D.num(e,20), x2=D.num(e,11), y2=D.num(e,21)))
        elif t == 'LWPOLYLINE':
            xs = [float(v) for v in e.get(10, [])]; ys = [float(v) for v in e.get(20, [])]
            if len(xs) < 2: continue
            polys.append(dict(layer=lay, pts=list(zip(xs, ys)),
                              closed=bool(int(float((e.get(70) or ['0'])[0])) & 1)))
    # ---- columns: any polyline on a column layer; size and rotation from its box ----
    cols, seen = [], set()
    for p in polys:
        if not re.search(r'col|عمود', p['layer'], re.I): continue
        xs = [q[0] for q in p['pts']]; ys = [q[1] for q in p['pts']]
        cx, cy = (min(xs)+max(xs))/2, (min(ys)+max(ys))/2
        w, h = max(xs)-min(xs), max(ys)-min(ys)
        key = (round(cx, 2), round(cy, 2))
        if key in seen: continue
        seen.add(key)
        cols.append(dict(x=round(cx,3), y=round(cy,3), w=round(w,3), h=round(h,3),
                         rot=90 if h > w*1.2 else 0))
    # keep the first block if the plan is drawn twice
    cut = None
    if len(cols) > 2:
        xs_ = sorted(c['x'] for c in cols)
        gap = 0.0
        for i in range(1, len(xs_)):
            if xs_[i]-xs_[i-1] > gap: gap, cut = xs_[i]-xs_[i-1], (xs_[i]+xs_[i-1])/2
        if gap < 5: cut = None
        if cut is not None:
            n_before = len(cols)
            cols = [c for c in cols if c['x'] < cut]
            blocks = [len(cols), n_before - len(cols)]
    # ---- axes from long lines, then snapped to the column coordinates ----
    x_span = max(c['x'] for c in cols) - min(c['x'] for c in cols)
    y_span = max(c['y'] for c in cols) - min(c['y'] for c in cols)
    def axes_of(horiz):
        vals = []
        min_len = (0.75*x_span) if horiz else (0.75*y_span)
        for l in lines:
            dx, dy = abs(l['x2']-l['x1']), abs(l['y2']-l['y1'])
            if horiz and dy < 0.02 and dx > min_len: vals.append((l['y1']+l['y2'])/2)
            if not horiz and dx < 0.02 and dy > min_len: vals.append((l['x1']+l['x2'])/2)
        out = []
        for v in sorted(vals):
            if not out or v-out[-1] > 0.25: out.append(round(v,3))
        return out
    ax_x, ax_y = axes_of(False), axes_of(True)
    if len(ax_x) < 2: ax_x = sorted({round(c['x'],2) for c in cols})
    if len(ax_y) < 2: ax_y = sorted({round(c['y'],2) for c in cols})
    # ---- slabs / voids by layer ----
    def panels(pred):
        out = []
        for p in polys:
            if not pred(p['layer']) or not p['closed']: continue
            xs = [q[0] for q in p['pts']]; ys = [q[1] for q in p['pts']]
            # shoelace
            a = 0.0
            for i in range(len(p['pts'])):
                x1, y1 = p['pts'][i]; x2, y2 = p['pts'][(i+1) % len(p['pts'])]
                a += x1*y2 - x2*y1
            out.append(dict(layer=p['layer'], area=abs(a)/2, t=_thk(p['layer'], 's'),
                            pts=p['pts'], x0=min(xs), x1=max(xs), y0=min(ys), y1=max(ys)))
        return out
    def in_block(d):
        if cut is None: return True
        x0 = d.get('x0', d.get('x1', 0)); x1 = d.get('x1', x0)
        return (x0+x1)/2 < cut
    all_slab_polys = [p for p in polys
                      if re.search(r'(?:^|[^a-z])s\d{2}', p['layer'], re.I)
                      and (cut is None or sum(q[0] for q in p['pts'])/len(p['pts']) < cut)]
    slabs = [s2 for s2 in panels(lambda L: re.search(r'(?:^|[^a-z])s\d{2}', L, re.I) is not None) if in_block(s2)]
    voids = [v for v in panels(lambda L: 'void' in L.lower() or 'فتح' in L) if in_block(v)]
    # ---- beams ----
    beams = []
    for l in lines:
        m = re.search(r'b(\d{2})', l['layer'], re.I)
        if not m: continue
        beams.append(dict(layer=l['layer'], w=int(m.group(1))/100.0,
                          x1=l['x1'], y1=l['y1'], x2=l['x2'], y2=l['y2'],
                          length=((l['x2']-l['x1'])**2 + (l['y2']-l['y1'])**2)**0.5))
    walls = [l for l in lines if re.search(r'wall|حائط', l['layer'], re.I)]
    if cut is not None:
        beams = [b for b in beams if (b['x1']+b['x2'])/2 < cut]
        walls = [w for w in walls if (w['x1']+w['x2'])/2 < cut]
    # perimeter: the 0s20 outline is drawn open in his file, so close it
    perimeter = None
    for p in all_slab_polys:
        if 's20' in p['layer'].lower():
            pts = list(p['pts'])
            if pts and (abs(pts[0][0]-pts[-1][0]) > 1e-6 or abs(pts[0][1]-pts[-1][1]) > 1e-6):
                pts = pts + [pts[0]]
            perimeter = dict(layer=p['layer'], pts=pts, closed_by_engine=not p['closed'],
                             n=len(pts))
            break
    return dict(units=units, blocks=locals().get('blocks'), perimeter=perimeter, columns=cols, axes_x=ax_x, axes_y=ax_y,
                slabs=slabs, voids=voids, beams=beams, walls=walls, entities=len(ents))

if __name__ == '__main__':
    m = build('/downloads/plan3-33487b67-d51fa36d.dxf')
    from collections import Counter
    print('columns', len(m['columns']))
    print('column sizes', Counter((c['w'], c['h']) for c in m['columns']).most_common())
    print('axes x', m['axes_x'])
    print('axes y', m['axes_y'])
    print('slabs', len(m['slabs']), 'by layer', Counter(s['layer'] for s in m['slabs']))
    print('slab area', round(sum(s['area'] for s in m['slabs']),1))
    print('voids', len(m['voids']), round(sum(v['area'] for v in m['voids']),1))
    print('beams', len(m['beams']), 'by layer', Counter(b['layer'] for b in m['beams']))
    print('beam length', round(sum(b['length'] for b in m['beams']),1))
    print('walls', len(m['walls']))
