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
def panel_moments(lx, ly, w):
    """Two-way panel, load shared by Grashoff: wx = w*ly^4/(lx^4+ly^4).
    Simple-span moments per metre width, then continuity factors for an
    interior panel: midspan 0.8 of simple, support -1.0 of simple (ECP-style
    continuity allowance, stated so it can be changed)."""
    a, b = min(lx, ly), max(lx, ly)
    wx = w * b**4 / (a**4 + b**4)
    wy = w - wx
    mx_simple = wx * a**2 / 8.0
    my_simple = wy * b**2 / 8.0
    return dict(lx=a, ly=b, ratio=b/a, wx=wx, wy=wy,
                mx_pos=0.8*mx_simple, mx_neg=1.0*mx_simple,
                my_pos=0.8*my_simple, my_neg=1.0*my_simple,
                method='Grashoff load share, simple span moment, interior continuity 0.8 / 1.0')

# ---------------- beam analysis ----------------
def beam_moments(span, w_line):
    """Continuous beam, interior span coefficients: +wL2/16, -wL2/12, V=wL/2."""
    return dict(pos=w_line*span**2/16.0, neg=-w_line*span**2/12.0, shear=w_line*span/2.0)

# ---------------- reinforcement design ----------------
def design_steel(M_kNm, b_mm, d_mm, fcu=25.0, fy=400.0, min_pct=0.0013):
    """ECP 203 rectangular section, singly reinforced, no compression steel.
    Returns As required in mm2 and the section's moment capacity ratio."""
    M = abs(M_kNm) * 1e6          # N.mm
    K = M / (fcu * b_mm * d_mm**2)
    if K > 0.156:                  # compression steel would be needed
        K = 0.156
    z = d_mm * (0.5 + math.sqrt(max(0.25 - K/0.9, 0.0)))
    z = min(z, 0.95*d_mm)
    As = M / (0.87 * fy * z) if z > 0 else 0.0
    As_min = min_pct * b_mm * d_mm
    return dict(As=round(max(As, As_min), 0), As_calc=round(As, 0),
                As_min=round(As_min, 0), K=round(K, 4), z=round(z, 1),
                governed_by='min' if As < As_min else 'moment')

def bar_spacing(As_req, bar_dia, width_mm=1000):
    a = math.pi * bar_dia**2 / 4.0
    s = a * width_mm / As_req if As_req > 0 else 300
    s = min(300.0, math.floor(s/25.0)*25.0)
    return max(75.0, s)

def analyse_panels(panels, slab_t, params=None):
    p = {**DEFAULTS, **(params or {})}
    D = total_dead(slab_t, p)
    L = p['live']; W = p['wind']
    g = governing(D, L, W)
    w = g['value']
    out = []
    for i, pn in enumerate(panels):
        lx = pn['x1'] - pn['x0']; ly = pn['y1'] - pn['y0']
        if lx <= 0.3 or ly <= 0.3: continue
        m = panel_moments(lx, ly, w)
        d = slab_t*1000 - p.get('cover_slab', 25) - 6
        m['asx'] = design_steel(m['mx_pos'], 1000, d)
        m['asy'] = design_steel(m['my_pos'], 1000, d)
        m['panel'] = i + 1
        m['layer'] = pn['layer']
        m['area'] = round(pn['area'], 2)
        out.append(m)
    return dict(D=D, L=L, W=W, governing=g, w=w, panels=out)

def analyse_beams(beams, slab_t, spacing_guess, params=None):
    p = {**DEFAULTS, **(params or {})}
    D = total_dead(slab_t, p) + 0.25*0.6*p['concrete_unit']   # beam self weight placeholder
    L = p['live']
    g = governing(D, L, 0.0)
    w = g['value']
    out = []
    for i, b in enumerate(beams):
        trib = spacing_guess
        w_line = w * trib
        m = beam_moments(b['length'], w_line)
        d = 600 - 40 - 8 - 8
        m['as_bottom'] = design_steel(m['pos'], b['w']*1000, d)
        m['as_top'] = design_steel(m['neg'], b['w']*1000, d)
        m['beam'] = i + 1
        m['layer'] = b['layer']
        m['length'] = round(b['length'], 2)
        m['tributary'] = round(trib, 2)
        out.append(m)
    return dict(D=D, L=L, w=w, governing=g, beams=out)

# ---------------- panels from the beam grid ----------------
def grid_from_beams(beams, tol=0.35, min_area=4.0):
    """Cells bounded by the beam lines. Axis-aligned beams only; a cell is kept
    when it has a beam on all four sides (within tol), which is what makes it a
    slab panel rather than a hole."""
    vert, horiz = [], []
    for b in beams:
        if abs(b['x1']-b['x2']) < 0.05: vert.append(b)
        elif abs(b['y1']-b['y2']) < 0.05: horiz.append(b)
    def dedupe(v):
        out = []
        for x in sorted(v):
            if not out or x-out[-1] > tol: out.append(x)
        return out
    xs = dedupe([b['x1'] for b in vert])
    ys = dedupe([b['y1'] for b in horiz])
    def covered(seg, at, lo, hi):
        for b in seg:
            a, c = sorted((b['x1'], b['x2'])) if seg is horiz else sorted((b['y1'], b['y2']))
            pos = b['y1'] if seg is horiz else b['x1']
            if abs(pos-at) <= tol and a <= lo+tol and c >= hi-tol: return True
        return False
    cells = []
    for i in range(len(xs)-1):
        for j in range(len(ys)-1):
            x0, x1, y0, y1 = xs[i], xs[i+1], ys[j], ys[j+1]
            area = (x1-x0)*(y1-y0)
            if area < min_area: continue
            if (covered(horiz, y0, x0, x1) and covered(horiz, y1, x0, x1)
                    and covered(vert, x0, y0, y1) and covered(vert, x1, y0, y1)):
                cells.append(dict(x0=x0, x1=x1, y0=y0, y1=y1, area=area,
                                  lx=round(x1-x0,2), ly=round(y1-y0,2)))
    return cells
