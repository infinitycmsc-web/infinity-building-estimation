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

def analyse_panels(panels, slab_t, params=None, cover=25.0):
    p = {**DEFAULTS, **(params or {})}
    D = total_dead(slab_t, p)
    L = p['live']; W = p['wind']
    g = governing(D, L, W)
    w = g['value']
    d = slab_t*1000 - cover - 6
    out, inadequate = [], []
    for i, pn in enumerate(panels):
        lx = pn['x1'] - pn['x0']; ly = pn['y1'] - pn['y0']
        if lx <= 0.3 or ly <= 0.3: continue
        pos = panel_position(panels, i)
        m = panel_moments(lx, ly, w, pos)
        m['asx'] = design_steel(m['mx_pos'], 1000, d)
        m['asy'] = design_steel(m['my_pos'], 1000, d)
        m['panel'] = i + 1
        m['layer'] = pn.get('layer', '')
        m['area'] = round(pn['area'], 2)
        if m['asx']['inadequate'] or m['asy']['inadequate']:
            inadequate.append(dict(panel=i+1, d=round(d,1),
                                   d_required=max(m['asx']['d_required'] or 0, m['asy']['d_required'] or 0)))
        out.append(m)
    return dict(D=D, L=L, W=W, governing=g, w=w, panels=out, inadequate=inadequate,
                method=f'slab {slab_t*100:.0f} cm, d={d:.0f} mm, cover {cover:.0f} mm')

def analyse_beams(beams, slab_t, tributary_of=None, beam_h=0.60, params=None,
                  conditions=None, cover=40.0):
    """Beam design from moments. tributary_of(beam) must return the tributary width;
    pass None only when you accept a stated placeholder. conditions maps beam index
    to 'interior'/'end_span'/'simply'/'cantilever'; anything unclassified is designed
    as 'end_span' and labelled, never as interior."""
    p = {**DEFAULTS, **(params or {})}
    D = total_dead(slab_t, p) + 0.25*beam_h*p['concrete_unit']
    L = p['live']
    g = governing(D, L, 0.0)
    w = g['value']
    out, inadequate, unclassified = [], [], []
    d = beam_h*1000 - cover - 10 - 8
    for i, b in enumerate(beams):
        trib = tributary_of(b) if tributary_of else 3.0
        cond = (conditions or {}).get(i)
        if cond is None:
            cond = beam_condition(b, beams)
            if cond == 'interior': cond = 'end_span'
            unclassified.append(i + 1)
        m = beam_moments(b['length'], w*trib, cond)
        m['as_bottom'] = design_steel(m['pos'], b['w']*1000, d)
        m['as_top'] = design_steel(max(abs(m['neg_left']), abs(m['neg_right'] or 0.0)), b['w']*1000, d)
        m['beam'] = i + 1
        m['layer'] = b['layer']
        m['length'] = round(b['length'], 2)
        m['tributary'] = round(trib, 2)
        if m['as_bottom']['inadequate'] or m['as_top']['inadequate']:
            inadequate.append(dict(beam=i+1, d=round(d,1), d_required=beam_h*1000))
        out.append(m)
    return dict(D=D, L=L, w=w, governing=g, beams=out, inadequate=inadequate,
                unclassified=unclassified, beam_h=beam_h,
                method=f'beam {beam_h*100:.0f} cm deep, d={d:.0f} mm, cover {cover:.0f} mm')
