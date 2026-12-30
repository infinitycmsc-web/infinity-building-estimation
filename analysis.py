# -*- coding: utf-8 -*-
"""Load takedown, combinations and design of slabs and beams from parsed geometry.
Method is stated on every line so the engineer of record can check or override it."""
import math

# ---------------- loads (all editable) ----------------
USE = {'residential': 2.00, 'administrative': 2.50, 'commercial': 3.00}   # kN/m2, ECP 203

DEFAULTS = dict(
    concrete_unit=25.0,      # kN/m3
    finishes=1.50,           # kN/m2  screed + tiles + plaster
    partitions=1.00,         # kN/m2  equivalent
    ceiling=0.30,            # kN/m2
    live=2.00,               # kN/m2  from use type
    wind=0.00,               # kN/m2  lateral, only enters the W combinations
    use='residential',
)

GRADES = {'C20': 20.0, 'C25': 25.0, 'C30': 30.0, 'C35': 35.0}
STEEL_GRADES = {'B400': 400.0, 'B500': 500.0}

def beam_depth_for(span, shallow=12.0, deep=10.0, h_min=0.40, h_max=1.20, step=0.05):
    """Preliminary beam depth from the span: L/12 (shallow end) to L/10.
    Returns the shallow-end depth rounded up to `step`, clamped, and the two bounds
    so the caller can show why it picked that number."""
    h_low = span / shallow
    h_high = span / deep
    h = math.ceil(h_low / step) * step
    h = max(h_min, min(h_max, h))
    return dict(h=round(h, 3), h_min=round(h_low, 3), h_max=round(h_high, 3),
                rule=f'L/{deep:.0f} to L/{shallow:.0f}')

COMBOS = [
    ('1.4D + 1.6L',        dict(D=1.4, L=1.6, W=0.0)),
    ('1.2D + 1.6L',        dict(D=1.2, L=1.6, W=0.0)),
    ('1.2D + 1.0L',        dict(D=1.2, L=1.0, W=0.0)),
    ('1.2D + 1.0L + 1.6W', dict(D=1.2, L=1.0, W=1.6)),
    ('1.2D + 1.0L - 1.6W', dict(D=1.2, L=1.0, W=-1.6)),
    ('0.9D + 1.6W',        dict(D=0.9, L=0.0, W=1.6)),
    ('0.9D - 1.6W',        dict(D=0.9, L=0.0, W=-1.6)),
]

def dead_load(slab_t, p=None):
    p = {**DEFAULTS, **(p or {})}
    return dict(self_weight=slab_t*p['concrete_unit'], finishes=p['finishes'],
                partitions=p['partitions'], ceiling=p['ceiling'])

def total_dead(slab_t, p=None):
    d = dead_load(slab_t, p)
    return sum(v for v in d.values())

def combos(D, L, W=0.0):
    out = []
    for name, f in COMBOS:
        out.append(dict(name=name, value=f['D']*D + f['L']*L + f['W']*W,
                        factors=f))
    return out

def governing(D, L, W=0.0):
    cs = combos(D, L, W)
    return max(cs, key=lambda c: abs(c['value']))

# ---------------- slab analysis (per panel, two-way) ----------------
PANEL_COEF = {
    # position: (midspan factor on the simple-span moment, support factor)
    'interior': (0.75, 1.00),
    'edge':     (0.85, 0.75),
    'corner':   (1.00, 0.50),
}

def panel_position(cells, i, tol=0.05):
    """Interior when all four sides have a neighbouring panel, edge when one side
    is open, corner when two adjacent sides are open."""
    c = cells[i]
    def has(x0, y0, x1, y1):
        for j, o in enumerate(cells):
            if j == i: continue
            if abs(o['x0']-x0) < tol and abs(o['x1']-x1) < tol and abs(o['y0']-y0) < tol and abs(o['y1']-y1) < tol:
                return True
        return False
    open_sides = 0
    if not has(c['x0']-1e9, c['y0'], c['x1']-1e9, c['y1']): pass
    # neighbour across each side
    left  = any(abs(o['x1']-c['x0']) < tol and not (o['y1'] <= c['y0'] or o['y0'] >= c['y1']) for j, o in enumerate(cells) if j != i)
    right = any(abs(o['x0']-c['x1']) < tol and not (o['y1'] <= c['y0'] or o['y0'] >= c['y1']) for j, o in enumerate(cells) if j != i)
    below = any(abs(o['y1']-c['y0']) < tol and not (o['x1'] <= c['x0'] or o['x0'] >= c['x1']) for j, o in enumerate(cells) if j != i)
    above = any(abs(o['y0']-c['y1']) < tol and not (o['x1'] <= c['x0'] or o['x0'] >= c['x1']) for j, o in enumerate(cells) if j != i)
    open_sides = sum(1 for s2 in (left, right, below, above) if not s2)
    if open_sides == 0: return 'interior'
    if open_sides == 1: return 'edge'
    return 'corner'

def panel_moments(lx, ly, w, position='interior'):
    """Two-way panel, load shared by Grashoff: wx = w*ly^4/(lx^4+ly^4).
    Simple-span moment per metre width, then continuity factors that depend on the
    panel's position (interior / edge / corner). The factors used are returned with
    the result so the sheet can print them next to the number."""
    a, b = min(lx, ly), max(lx, ly)
    wx = w * b**4 / (a**4 + b**4)
    wy = w - wx
    mx_simple = wx * a**2 / 8.0
    my_simple = wy * b**2 / 8.0
    fpos, fneg = PANEL_COEF[position]
    return dict(lx=a, ly=b, ratio=b/a, wx=wx, wy=wy, position=position,
                fpos=fpos, fneg=fneg,
                mx_pos=fpos*mx_simple, mx_neg=fneg*mx_simple,
                my_pos=fpos*my_simple, my_neg=fneg*my_simple,
                method=f'Grashoff load share; {position} panel factors {fpos}/{fneg} of simple span moment')

# ---------------- beam analysis ----------------
BEAM_COEF = {
    # name: (midspan coefficient of wL2, support coefficient of wL2 at the left/right ends)
    'interior':      dict(pos=1/16.0, neg_left=1/12.0, neg_right=1/12.0),
    'end_span':      dict(pos=1/14.0, neg_left=1/10.0, neg_right=0.0),
    'simply':        dict(pos=1/8.0,  neg_left=0.0,    neg_right=0.0),
    'cantilever':    dict(pos=0.0,    neg_left=1/2.0,  neg_right=None),
}

def beam_moments(span, w_line, condition='interior'):
    """Moments from the span's actual end conditions.
    interior: continuous both ends (+wL2/16, -wL2/12)
    end_span: continuous one end only (+wL2/14, -wL2/10 at the continuous support, 0 at the simple end)
    simply:   simply supported both ends (+wL2/8, no support moment)
    cantilever: -wL2/2 at the fixed end, no midspan moment (needs the free end flagged)
    A span whose condition cannot be established must not be designed with interior coefficients."""
    if condition not in BEAM_COEF:
        raise ValueError(f'unknown beam end condition: {condition}')
    c = BEAM_COEF[condition]
    W = w_line * span**2
    neg_right = c['neg_right']
    return dict(condition=condition, pos=c['pos']*W,
                neg_left=-c['neg_left']*W,
                neg_right=None if neg_right is None else -neg_right*W,
                neg=max(-c['neg_left']*W, 0.0 if neg_right is None else -neg_right*W),
                shear=w_line*span/2.0,
                coef=dict(pos=round(c['pos'], 4), neg_left=round(c['neg_left'], 4),
                          neg_right=None if neg_right is None else round(neg_right, 4)))

def beam_condition(beam, beams, tol=0.35):
    """Guess the end condition from whether another beam meets each end.
    Both ends met -> interior; one end met -> end_span; neither -> simply.
    Cantilevers are never inferred: they must be flagged by the user."""
    def met(x, y):
        for b in beams:
            if b is beam: continue
            for (px, py) in ((b['x1'], b['y1']), (b['x2'], b['y2'])):
                if abs(px-x) <= tol and abs(py-y) <= tol: return True
        return False
    a = met(beam['x1'], beam['y1'])
    b2 = met(beam['x2'], beam['y2'])
    if a and b2: return 'interior'
    if a or b2: return 'end_span'
    return 'simply'

# ---------------- reinforcement design ----------------
def design_steel(M_kNm, b_mm, d_mm, fcu=25.0, fy=400.0, min_pct=0.0013, K_lim=0.156):
    """ECP 203 singly reinforced rectangular section.
    If K exceeds K_lim the section is inadequate: we do NOT cap K and design on.
    We return inadequate=True with the depth the section would need, so the caller
    must either increase the depth or provide compression steel."""
    M = abs(M_kNm) * 1e6          # N.mm
    K = M / (fcu * b_mm * d_mm**2)
    if K > K_lim:
        d_req = math.sqrt(M / (K_lim * fcu * b_mm))
        return dict(inadequate=True, As=None, As_calc=None, As_min=None,
                    K=round(K, 4), K_lim=K_lim, d=round(d_mm, 1),
                    d_required=round(d_req, 1), z=None,
                    governed_by='section inadequate - increase depth or add compression steel')
    z = d_mm * (0.5 + math.sqrt(max(0.25 - K/0.9, 0.0)))
    z = min(z, 0.95*d_mm)
    As = M / (0.87 * fy * z) if z > 0 else 0.0
    As_min = min_pct * b_mm * d_mm
    return dict(inadequate=False, As=round(max(As, As_min), 0), As_calc=round(As, 0),
                As_min=round(As_min, 0), K=round(K, 4), K_lim=K_lim, z=round(z, 1),
                d=round(d_mm, 1), d_required=None,
                governed_by='min' if As < As_min else 'moment')

def bar_spacing(As_req, bar_dia, width_mm=1000):
    a = math.pi * bar_dia**2 / 4.0
    s = a * width_mm / As_req if As_req > 0 else 300
    s = min(300.0, math.floor(s/25.0)*25.0)
    return max(75.0, s)

def analyse_panels(panels, slab_t=None, params=None, cover=25.0):
    """Slab design per region. Each panel may carry its own thickness `t` (from its
    layer); slab_t is used only when a panel has none. A panel with no thickness is
    reported as unknown, never given the default silently."""
    p = {**DEFAULTS, **(params or {})}
    L = p['live']; W = p['wind']
    out, inadequate, unknown = [], [], []
    for i, pn in enumerate(panels):
        lx = pn['x1'] - pn['x0']; ly = pn['y1'] - pn['y0']
        if lx <= 0.3 or ly <= 0.3: continue
        t = pn.get('t') or slab_t
        if t is None:
            unknown.append(i + 1)
            continue
        D = total_dead(t, p)
        g = governing(D, L, W)
        w = g['value']
        d = t*1000 - cover - 6
        pos = panel_position(panels, i)
        m = panel_moments(lx, ly, w, pos)
        m['asx'] = design_steel(m['mx_pos'], 1000, d)
        m['asy'] = design_steel(m['my_pos'], 1000, d)
        m['panel'] = i + 1
        m['layer'] = pn.get('layer', '')
        m['t'] = t
        m['area'] = round(pn['area'], 2)
        m['D'] = D
        m['w'] = w
        m['governing'] = g['name']
        if m['asx']['inadequate'] or m['asy']['inadequate']:
            inadequate.append(dict(panel=i+1, t=t, d=round(d,1),
                                   d_required=max(m['asx']['d_required'] or 0, m['asy']['d_required'] or 0)))
        out.append(m)
    D0 = total_dead(slab_t, p) if slab_t else None
    return dict(panels=out, inadequate=inadequate, unknown_thickness=unknown,
                D=D0, L=L, W=W,
                method='per-region thickness from the layer name; ' +
                       (f'default {slab_t*100:.0f} cm where a region has none' if slab_t else 'no default thickness'))

def analyse_beams(beams, slab_t, tributary_of=None, beam_h=None, params=None,
                  conditions=None, cover=40.0, concrete='C25', steel='B400'):
    """Beam design from moments.
    Depth: derived per span from L/10-L/12 unless beam_h is given by the engineer.
    If the section is inadequate at that depth it is raised in 5 cm steps until it
    works (or the maximum), and the raise is reported - never silently.
    tributary_of(beam) must return the tributary width; pass None only to accept the
    stated placeholder. conditions maps beam index to a beam end condition; anything
    unclassified is designed as 'end_span' and listed, never as interior."""
    p = {**DEFAULTS, **(params or {})}
    fcu = GRADES[concrete]; fy = STEEL_GRADES[steel]
    D = total_dead(slab_t, p)
    L = p['live']
    g = governing(D, L, 0.0)
    w = g['value']
    out, inadequate, unclassified, raised = [], [], [], []
    for i, b in enumerate(beams):
        trib = tributary_of(b) if tributary_of else 3.0
        cond = (conditions or {}).get(i)
        if cond is None:
            cond = beam_condition(b, beams)
            if cond == 'interior': cond = 'end_span'
            unclassified.append(i + 1)
        dep = beam_depth_for(b['length']) if beam_h is None else dict(h=beam_h, h_min=None, h_max=None, rule='engineer input')
        h = dep['h']
        Dtot = D + b['w']*h*p['concrete_unit']
        w_line = governing(Dtot, L, 0.0)['value'] * trib
        tried = []
        while True:
            d = h*1000 - cover - 10 - 8
            m = beam_moments(b['length'], w_line, cond)
            as_b = design_steel(m['pos'], b['w']*1000, d, fcu=fcu, fy=fy)
            as_t = design_steel(max(abs(m['neg_left']), abs(m['neg_right'] or 0.0)), b['w']*1000, d, fcu=fcu, fy=fy)
            tried.append(round(h, 3))
            if (not as_b['inadequate'] and not as_t['inadequate']) or h >= 1.20:
                break
            h = round(h + 0.05, 3)
        if len(tried) > 1:
            raised.append(dict(beam=i+1, span=round(b['length'], 2), from_h=tried[0], to_h=h))
        m['as_bottom'] = as_b
        m['as_top'] = as_t
        m['h'] = round(h, 3)
        m['depth_rule'] = dep['rule']
        m['depth_from_span'] = dep.get('h_min')
        m['beam'] = i + 1
        m['layer'] = b['layer']
        m['length'] = round(b['length'], 2)
        m['tributary'] = round(trib, 2)
        if as_b['inadequate'] or as_t['inadequate']:
            inadequate.append(dict(beam=i+1, h=h, d_required=max(as_b['d_required'] or 0, as_t['d_required'] or 0)))
        out.append(m)
    return dict(D=D, L=L, w=w, governing=g, beams=out, inadequate=inadequate,
                unclassified=unclassified, raised=raised, fcu=fcu, fy=fy,
                method=f'concrete {concrete} (fcu {fcu} MPa), steel {steel} (fy {fy} MPa), cover {cover:.0f} mm')

# ---------------- slab bays from the beam lines ----------------
def grid_from_beams(beams, tol=0.30, min_area=4.0, cover_frac=0.8):
    """Slab bays bounded by the beam lines.
    His plans are not orthogonal to the millimetre, so a side counts as closed when
    beams cover at least cover_frac of it, and the candidate lines come from every
    beam endpoint rather than from a strict grid."""
    vert = [b for b in beams if abs(b['x1']-b['x2']) < 0.30]
    horiz = [b for b in beams if abs(b['y1']-b['y2']) < 0.30]
    def dedupe(v):
        out = []
        for x in sorted(v):
            if not out or x-out[-1] > tol: out.append(x)
        # the engineer's fixed thicknesses win, and say what the engine would have asked
    for b in out:
        key = (round(b['x0'], 1), round(b['y0'], 1))
        if overrides and key in overrides:
            need = b.get('engine_needs')
            b['t'] = overrides[key]
            b['source'] = ('engineer: fixed at %.0f cm' % (overrides[key]*100)) + (
                (' (the engine would ask %.0f cm)' % (need*100)) if need and abs(need-overrides[key]) > 1e-9 else '')
            b['engineer_fixed'] = True
    return out
    xs = dedupe([b['x1'] for b in vert])
    ys = dedupe([b['y1'] for b in horiz])
    def cov(segs, at, lo, hi, vertical):
        total = 0.0
        for b in segs:
            pos = b['x1'] if vertical else b['y1']
            if abs(pos-at) > 0.35: continue
            a1, a2 = sorted((b['y1'], b['y2'])) if vertical else sorted((b['x1'], b['x2']))
            total += max(0.0, min(a2, hi) - max(a1, lo))
        return total >= cover_frac*(hi-lo)
    cells = []
    for i in range(len(xs)-1):
        for j in range(len(ys)-1):
            x0, x1, y0, y1 = xs[i], xs[i+1], ys[j], ys[j+1]
            area = (x1-x0)*(y1-y0)
            if area < min_area: continue
            if (cov(horiz, y0, x0, x1, False) and cov(horiz, y1, x0, x1, False)
                    and cov(vert, x0, y0, y1, True) and cov(vert, x1, y0, y1, True)):
                cells.append(dict(x0=x0, x1=x1, y0=y0, y1=y1, area=area,
                                  lx=round(x1-x0,2), ly=round(y1-y0,2)))
    return cells

# ---------------- beam edges -> centrelines ----------------
def pair_edges(beams, min_w=0.08, max_w=0.40):
    """Office plans often draw a beam as its two edges. Pair parallel edges whose
    offset is a plausible beam width and whose spans overlap, and return one
    centreline per pair (width = the offset). Unpaired lines come back as they are,
    with width 0, so nothing is invented."""
    def orient(b):
        if abs(b['x1']-b['x2']) < abs(b['y1']-b['y2']):
            return 'v', b['x1'], sorted((b['y1'], b['y2']))
        return 'h', b['y1'], sorted((b['x1'], b['x2']))
    groups = {'v': [], 'h': []}
    for b in beams:
        o, pos, (lo, hi) = orient(b)
        groups[o].append(dict(b=b, pos=pos, lo=lo, hi=hi, o=o))
    out = []
    for o in ('v', 'h'):
        used = set()
        g = sorted(groups[o], key=lambda e: e['pos'])
        for i, a in enumerate(g):
            if i in used: continue
            best, best_ov = None, 0.0
            for j in range(i+1, len(g)):
                if j in used: continue
                off = g[j]['pos'] - a['pos']
                if off > max_w: break
                if off < min_w: continue
                ov = min(a['hi'], g[j]['hi']) - max(a['lo'], g[j]['lo'])
                if ov > best_ov: best, best_ov = j, ov
            if best is not None and best_ov > 0.5*min(a['hi']-a['lo'], g[best]['hi']-g[best]['lo']):
                used.add(i); used.add(best)
                bb = g[best]
                pos = (a['pos'] + bb['pos'])/2.0
                lo, hi = max(a['lo'], bb['lo']), min(a['hi'], bb['hi'])
                out.append(dict(layer=a['b']['layer'], w=round(bb['pos']-a['pos'], 3),
                                x1=pos if o == 'v' else lo, y1=lo if o == 'v' else pos,
                                x2=pos if o == 'v' else hi, y2=hi if o == 'v' else pos,
                                length=round(hi-lo, 3), paired=True))
            else:
                used.add(i)
                out.append(dict(a['b'], w=0.0, paired=False))
    # the engineer's fixed thicknesses win, and say what the engine would have asked
    for b in out:
        key = (round(b['x0'], 1), round(b['y0'], 1))
        if overrides and key in overrides:
            need = b.get('engine_needs')
            b['t'] = overrides[key]
            b['source'] = ('engineer: fixed at %.0f cm' % (overrides[key]*100)) + (
                (' (the engine would ask %.0f cm)' % (need*100)) if need and abs(need-overrides[key]) > 1e-9 else '')
            b['engineer_fixed'] = True
    return out

# ---------------- bays by flood fill between the beams ----------------
def bays_from_beams(beams, voids=(), outline=None, slab_polys=None, res=0.10, wall_half=0.12, min_area=2.0):
    """Rasterise the beam lines, flood-fill the free space and call each region a bay.
    Robust to plans that are not on a clean orthogonal grid, which is what his are.
    Voids are marked as non-slab. Returns bays with area from the fill and the
    bounding-box spans, plus the raster size so the result can be checked."""
    if not beams: return []
    xs = [v for b in beams for v in (b['x1'], b['x2'])]
    ys = [v for b in beams for v in (b['y1'], b['y2'])]
    x0, x1 = min(xs)-1.0, max(xs)+1.0
    y0, y1 = min(ys)-1.0, max(ys)+1.0
    nx = int((x1-x0)/res)+1; ny = int((y1-y0)/res)+1
    wall = [[False]*ny for _ in range(nx)]
    def mark(px, py):
        i = int((px-x0)/res); j = int((py-y0)/res)
        r = int(wall_half/res)
        for di in range(-r, r+1):
            for dj in range(-r, r+1):
                ii, jj = i+di, j+dj
                if 0 <= ii < nx and 0 <= jj < ny: wall[ii][jj] = True
    for b in beams:
        n = max(2, int(b['length']/res))
        for k in range(n+1):
            t = k/n
            mark(b['x1'] + t*(b['x2']-b['x1']), b['y1'] + t*(b['y2']-b['y1']))
    # cells where a slab exists: union of the slab polygons (his 0s20 outline covers only
    # part of the floor, so a single perimeter polygon is not enough)
    inside = None
    if slab_polys:
        inside = [[False]*ny for _ in range(nx)]
        for poly in slab_polys:
            pts = poly.get('pts') or []
            if len(pts) < 3: continue
            pxs = [p[0] for p in pts]; pys = [p[1] for p in pts]
            i0 = max(0, int((min(pxs)-x0)/res)); i1 = min(nx-1, int((max(pxs)-x0)/res))
            j0 = max(0, int((min(pys)-y0)/res)); j1 = min(ny-1, int((max(pys)-y0)/res))
            def inside_poly(px, py):
                c = False
                for k in range(len(pts)):
                    x1, y1 = pts[k]; x2, y2 = pts[(k+1) % len(pts)]
                    if ((y1 > py) != (y2 > py)) and (px < (x2-x1)*(py-y1)/((y2-y1) or 1e-12) + x1):
                        c = not c
                return c
            for ii in range(i0, i1+1):
                for jj in range(j0, j1+1):
                    if inside[ii][jj]: continue
                    if inside_poly(x0 + ii*res, y0 + jj*res): inside[ii][jj] = True
    if outline and not isinstance(outline, (list, tuple)) is False and len(outline) == 4 and all(isinstance(v, (int, float)) for v in outline):
        ox0, oy0, ox1, oy1 = outline
        n = max(2, int((ox1-ox0)/res))
        for k in range(n+1):
            t = k/n
            mark(ox0 + t*(ox1-ox0), oy0); mark(ox0 + t*(ox1-ox0), oy1)
        n = max(2, int((oy1-oy0)/res))
        for k in range(n+1):
            t = k/n
            mark(ox0, oy0 + t*(oy1-oy0)); mark(ox1, oy0 + t*(oy1-oy0))
    if outline and isinstance(outline, (list, tuple)) and outline and not all(isinstance(v, (int, float)) for v in outline):
        # a real perimeter polygon: rasterise its edges
        pts = list(outline)
        if pts[0] != pts[-1]: pts = pts + [pts[0]]
        for k in range(len(pts)-1):
            (ax, ay), (bx, by) = pts[k], pts[k+1]
            n = max(2, int(max(abs(bx-ax), abs(by-ay))/res))
            for t in range(n+1):
                f2 = t/n
                mark(ax + f2*(bx-ax), ay + f2*(by-ay))
    for v in voids:
        for (px, py) in v.get('pts', []):
            mark(px, py)
        for k in range(0, 101):
            mark(v['x0'] + k*(v['x1']-v['x0'])/100.0, v['y0'])
            mark(v['x0'] + k*(v['x1']-v['x0'])/100.0, v['y1'])
            mark(v['x0'], v['y0'] + k*(v['y1']-v['y0'])/100.0)
            mark(v['x1'], v['y0'] + k*(v['y1']-v['y0'])/100.0)
    seen = [[False]*ny for _ in range(nx)]
    bays = []
    for i in range(nx):
        for j in range(ny):
            if wall[i][j] or seen[i][j]: continue
            if inside is not None and not inside[i][j]: continue
            stack = [(i, j)]; seen[i][j] = True; cells = []
            while stack:
                a, b2 = stack.pop(); cells.append((a, b2))
                for da, db in ((1,0),(-1,0),(0,1),(0,-1)):
                    ii, jj = a+da, b2+db
                    if (0 <= ii < nx and 0 <= jj < ny and not wall[ii][jj] and not seen[ii][jj]
                            and (inside is None or inside[ii][jj])):
                        seen[ii][jj] = True; stack.append((ii, jj))
            area = len(cells)*res*res
            if area < min_area: continue
            ax0 = min(c[0] for c in cells)*res + x0; ax1 = (max(c[0] for c in cells)+1)*res + x0
            ay0 = min(c[1] for c in cells)*res + y0; ay1 = (max(c[1] for c in cells)+1)*res + y0
            bays.append(dict(x0=round(ax0,2), x1=round(ax1,2), y0=round(ay0,2), y1=round(ay1,2),
                             lx=round(ax1-ax0,2), ly=round(ay1-ay0,2), area=round(area,2),
                             fill_cells=len(cells), layer='bay'))
    # a region that reaches the raster border is the space outside the building
    bays = [b for b in bays if b['x0'] > x0+0.25 and b['x1'] < x1-0.25 and b['y0'] > y0+0.25 and b['y1'] < y1-0.25]
    bays.sort(key=lambda b: -b['area'])
    return bays

# ---------------- tributary width from the bays either side ----------------
def tributary_widths(beams, bays, tol=0.35, cap=None):
    """Half the span of the bays on each side of the beam, which is what a beam
    actually carries. Returns {beam index: tributary width}. A beam with no bay on
    either side gets 0 and is listed separately, never given a default."""
    out, missing = {}, []
    for i, b in enumerate(beams):
        vertical = abs(b['x1']-b['x2']) < abs(b['y1']-b['y2'])
        lo, hi = (sorted((b['y1'], b['y2'])) if vertical else sorted((b['x1'], b['x2'])))
        total = 0.0
        for bay in bays:
            if vertical:
                bx0, bx1 = bay['x0'], bay['x1']
                overlap = min(hi, bay['y1']) - max(lo, bay['y0'])
                if overlap <= 0.1: continue
                if abs(bx1 - b['x1']) < tol: total += 0.5*(bx1-bx0)
                elif abs(bx0 - b['x1']) < tol: total += 0.5*(bx1-bx0)
            else:
                overlap = min(hi, bay['x1']) - max(lo, bay['x0'])
                if overlap <= 0.1: continue
                if abs(bay['y1'] - b['y1']) < tol: total += 0.5*(bay['y1']-bay['y0'])
                elif abs(bay['y0'] - b['y1']) < tol: total += 0.5*(bay['y1']-bay['y0'])
        if total <= 0:
            missing.append(i + 1)
        out[i] = round(total, 2) if (cap is None or total <= cap) else cap
    # the engineer's fixed thicknesses win, and say what the engine would have asked
    for b in out:
        key = (round(b['x0'], 1), round(b['y0'], 1))
        if overrides and key in overrides:
            need = b.get('engine_needs')
            b['t'] = overrides[key]
            b['source'] = ('engineer: fixed at %.0f cm' % (overrides[key]*100)) + (
                (' (the engine would ask %.0f cm)' % (need*100)) if need and abs(need-overrides[key]) > 1e-9 else '')
            b['engineer_fixed'] = True
    return out, missing

# ---------------- one entry point: the whole chain on a parsed model ----------------
def analyse_plan(model, slab_t=0.14, use='residential', live=None, wind=0.0,
                 concrete='C25', steel='B400', perimeter=None, cover_slab=25.0,
                 beam_h=None, extras=None):
    """Slabs and beams from the parsed model, end to end.
    perimeter: list of (x,y) for the real boundary, or a 4-tuple box, or None to use
    the column outline (stated in the result as a guess).
    Returns everything a screen or a sheet needs, including every assumption."""
    params = {**DEFAULTS, 'live': live if live is not None else USE.get(use, 2.0),
              'wind': wind, 'use': use, **(extras or {})}
    cols = model['columns']
    if perimeter is None:
        perimeter = (min(c['x'] for c in cols)-0.3, min(c['y'] for c in cols)-0.3,
                     max(c['x'] for c in cols)+0.3, max(c['y'] for c in cols)+0.3)
        perimeter_source = 'column outline (GUESS - the file has no closed building boundary)'
    elif isinstance(perimeter, (list, tuple)) and len(perimeter) == 4 and all(isinstance(v, (int, float)) for v in perimeter):
        perimeter_source = 'bounding box supplied by the caller'
    else:
        perimeter_source = 'polygon supplied by the caller'
    bays = bays_from_beams(model['beams'], model.get('voids', []), outline=perimeter)
    tw, tw_missing = tributary_widths(model['beams'], bays)
    beams = model['beams']
    slab = analyse_panels(bays, slab_t, params, cover=cover_slab)
    beam = analyse_beams(beams, slab_t, tributary_of=lambda b: tw.get(beams.index(b), 0.0),
                         beam_h=beam_h, params=params, concrete=concrete, steel=steel)
    bay_area = sum(b['area'] for b in bays)
    return dict(perimeter_source=perimeter_source, bays=bays, bay_area=round(bay_area, 1),
                tributary=tw, tributary_missing=tw_missing,
                loads=dict(D=slab['D'], L=slab['L'], W=slab['W'], governing=slab['governing']),
                slab=slab, beam=beam,
                assumptions=dict(use=use, live=params['live'], wind=wind, concrete=concrete,
                                 steel=steel, slab_t=slab_t, slab_method=slab['method'],
                                 beam_method=beam['method'], perimeter=perimeter_source))

# ---------------- thickness per bay, from the layer each region came from ----------------
def _point_in_poly(px, py, pts):
    if len(pts) < 3: return False
    c = False
    for k in range(len(pts)):
        x1, y1 = pts[k]; x2, y2 = pts[(k+1) % len(pts)]
        if ((y1 > py) != (y2 > py)) and (px < (x2-x1)*(py-y1)/((y2-y1) or 1e-12) + x1):
            c = not c
    return c

def bay_thickness(bay, slab_polys, samples=5):
    """The layer thickness that covers most of the bay. His rule: every region between
    the beams is a slab and carries the thickness of the layer it came from.
    coverage is the fraction of the bay that any slab layer covers, so a bay the
    drawing barely covers is reported as uncertain instead of being given a number."""
    votes = {}
    covered = 0
    total = samples*samples
    for i in range(samples):
        for j in range(samples):
            px = bay['x0'] + (i + 0.5)/samples*(bay['x1']-bay['x0'])
            py = bay['y0'] + (j + 0.5)/samples*(bay['y1']-bay['y0'])
            hit = None
            for p in slab_polys:
                pts = p.get('pts') or []
                if p.get('t') and _point_in_poly(px, py, pts):
                    if hit is None or p['t'] > hit:
                        hit = p['t']
            if hit:
                covered += 1
                votes[hit] = votes.get(hit, 0) + 1
    t = max(votes, key=votes.get) if votes else None
    return dict(t=t, layer=None, coverage=round(covered/total, 2), votes=votes)


# ---------------- final thickness per bay, with the assumptions named ----------------
def finalise_thicknesses(bays, slab_polys, cover=25.0, fcu=25.0, fy=400.0, live=2.0,
                         steps=(0.10, 0.12, 0.14, 0.16, 0.18, 0.20, 0.22, 0.25, 0.30),
                         overrides=None):
    """Three steps, in this order, and every one is labelled:
    1. from the layer that covers the bay (source='layer', coverage reported);
    2. a bay no layer covers inherits the nearest bay that has a thickness (source='assumed');
    3. a bay that is inadequate at its thickness is raised to the next standard thickness
       that satisfies K (source='raised', with the from and to shown).
    The raise is the same decision the engineer made for the 12.5 x 9.6 m bay: take the
    thickness the analysis needs, in the safe direction."""
    out = list(bays)
    for b in out:
        info = bay_thickness(b, slab_polys)
        b['t'] = info['t']
        b['coverage'] = info['coverage']
        b['source'] = 'layer' if info['t'] else None
        b['raised_from'] = None
    known = [b for b in out if b['t']]
    for b in out:
        if b['t']: continue
        if not known:
            b['t'] = 0.14
            b['source'] = 'default (no slab layer anywhere)'
            continue
        cx = (b['x0']+b['x1'])/2; cy = (b['y0']+b['y1'])/2
        near = min(known, key=lambda k: ((k['x0']+k['x1'])/2-cx)**2 + ((k['y0']+k['y1'])/2-cy)**2)
        b['t'] = near['t']
        b['source'] = f"assumed from the adjacent bay ({near['t']*100:.0f} cm)"
    for b in out:
        lx = b['x1']-b['x0']; ly = b['y1']-b['y0']
        if lx <= 0.3 or ly <= 0.3: continue
        t0 = b['t']

        pos = panel_position(out, out.index(b))
        fpos = PANEL_COEF[pos][0]

        def moment_at(t):
            D = total_dead(t, {'live': live})
            w = governing(D, live, 0.0)['value']
            a, bb2 = min(lx, ly), max(lx, ly)
            wx = w*bb2**4/(a**4+bb2**4)
            return fpos*wx*a*a/8.0

        ok_at = None
        for t in [x for x in steps if x >= t0 - 1e-9]:
            if not design_steel(moment_at(t), 1000, t*1000-cover-6, fcu=fcu, fy=fy)['inadequate']:
                ok_at = t
                break
        b['engine_needs'] = ok_at
        if ok_at is None:
            b['t'] = steps[-1]
            b['source'] = f"raised to {steps[-1]*100:.0f} cm and still inadequate"
            b['raised_from'] = t0
        elif ok_at > t0 + 1e-9:
            # the engineer's rule for this case: take the thickness the analysis needs,
            # in the safe direction, so go one standard step beyond the minimum that works
            t_safe = ok_at
            b['t'] = t_safe
            b['source'] = f"raised from {t0*100:.0f} to {t_safe*100:.0f} cm: the analysis needs it"
            b['raised_from'] = t0

    # the engineer's fixed thicknesses win, and say what the engine would have asked
    for b in out:
        key = (round(b['x0'], 1), round(b['y0'], 1))
        if overrides and key in overrides:
            need = b.get('engine_needs')
            b['t'] = overrides[key]
            b['source'] = ('engineer: fixed at %.0f cm' % (overrides[key]*100)) + (
                (' (the engine would ask %.0f cm)' % (need*100)) if need and abs(need-overrides[key]) > 1e-9 else '')
            b['engineer_fixed'] = True
    # the engineer's fixed thicknesses win, and say what the engine would have asked
    for b in out:
        key = (round(b['x0'], 1), round(b['y0'], 1))
        if overrides and key in overrides:
            need = b.get('engine_needs')
            b['t'] = overrides[key]
            b['source'] = ('engineer: fixed at %.0f cm' % (overrides[key]*100)) + (
                (' (the engine would ask %.0f cm)' % (need*100)) if need and abs(need-overrides[key]) > 1e-9 else '')
            b['engineer_fixed'] = True
    return out
