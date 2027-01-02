# -*- coding: utf-8 -*-
"""Gravity space frame for plan3, from the geometry the reader already settled.

Nothing here invents a member: the columns, beams, widths, depths and support
points all come from docs/plan_geometry.json, docs/raft_columns.json,
docs/continuity_list.json and docs/loads_design.json. What this file adds is the
structural model on top of them, and every modelling choice is listed in CHOICES
so it can be printed beside the numbers it produces.

Run:  python3 tool/frame3d.py            (writes docs/frame3d.json + a summary)
"""
import json, math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

# ---------------------------------------------------------------- frame cache
# The chain solves the same frame more than once: the depth and width loop ends by
# solving the frame at the depths it settled on, and analyse_plan then runs the
# frame again at those same depths for the final and the service pass. A solve
# takes about seven seconds, so an identical solve is skipped: the answer is keyed
# by the exact bytes of every input it reads, so a cache hit is the same answer,
# not an approximation of it.
import hashlib
import shutil

_FRAME_OUT = os.environ.get('FRAME_OUT', 'frame3d.json')
_CACHE = os.path.join(DOCS, '.frame_cache')
_INPUTS = ('plan_geometry.json', 'beam_depths.json', 'raft_columns.json',
           'loads_design.json', 'column_bars_table.json', 'continuity_list.json')


def _storeys_from_inputs():
    """The floor count is an input, never a constant.

    raft_columns.json carries the floors the caller designed for; FRAME_STOREYS
    overrides it for a sensitivity run. This was the literal 10, so every plan
    that reached the chain was designed as a ten-storey building whatever the
    drawing and the app said.
    """
    env = os.environ.get('FRAME_STOREYS')
    if env:
        return max(1, int(float(env)))
    try:
        r = json.load(open(os.path.join(DOCS, 'raft_columns.json')))
        n = int(float((r.get('raft') or {}).get('floors') or 0))
        if n >= 1:
            return n
    except Exception:
        pass
    raise SystemExit('frame3d: raft_columns.json carries no floor count - set '
                     'raft.floors or FRAME_STOREYS; refusing to guess a building height')


STOREYS = _storeys_from_inputs()


def _frame_key():
    h = hashlib.sha256()
    for name in _INPUTS:
        path = os.path.join(DOCS, name)
        h.update(name.encode())
        h.update(b'\0')
        h.update(open(path, 'rb').read() if os.path.exists(path) else b'-')
        h.update(b'\0')
    # the widths the frame actually reads, not the file that carries them: the
    # width table gains columns as the run goes on, and hashing its bytes would
    # miss a hit every time for a change that does not touch the frame
    widths = os.path.join(DOCS, 'beam_widths.json')
    if os.path.exists(widths):
        try:
            rows = json.load(open(widths))['rows']
            h.update(b'widths=' + json.dumps(sorted((r['mark'], r['designedWidth'])
                                                    for r in rows)).encode())
        except Exception:
            h.update(b'widths=?')
    h.update(b'service=' + os.environ.get('FRAME_SERVICE', '').encode())
    # every input the answer depends on belongs in the key: the storey count was
    # left out, so a four-storey run would have been answered from a ten-storey
    # solve and printed as if it were new
    h.update(b'storeys=' + str(STOREYS).encode())
    return h.hexdigest()[:32]


_KEY = _frame_key()
_CACHED = os.path.join(_CACHE, _KEY + '.json')
if os.path.exists(_CACHED):
    shutil.copy2(_CACHED, os.path.join(DOCS, _FRAME_OUT))
    print(f'frame3d: reused the solve for these inputs ({_KEY[:8]}) -> {_FRAME_OUT}')
    sys.exit(0)

CHOICES = dict(
    storeys=STOREYS,
    storeyHeight=2.80,          # m, floor to floor; his file carries no levels
    concreteUnit=25.0,          # kN/m3
    fcu=25.0, fy=350.0,         # N/mm2 design values used throughout the repo
    E=22000.0,                  # N/mm2, 4400 sqrt(fcu) as the repo uses
    slabFinishes=1.50, slabPartitions=1.00, live=2.00,
    gammaG=1.4, gammaQ=1.6,     # 1.4G + 1.6Q, the governing gravity case here
    baseFixed=True,             # columns fixed at foundation level
)

# ------------------------------------------------------------------ geometry
cols = D('raft_columns.json')['columns']
# The column list is whatever the reader gated: a column-shaped closed polyline on
# the slab layer is not a column there, and nothing here keys on a mark name.
geo = D('plan_geometry.json')

# The width each member is built at comes from the width loop when it has run
# (beam_widths.json, written by beam_schedule.py inside its own fixed point), and
# from the drawing before that. A widened member is heavier, so this is what makes
# the frame in the loop the frame at the widths the loop is testing.
_wf = os.path.join(DOCS, 'beam_widths.json')
if os.path.exists(_wf):
    _w = {r['mark']: r['designedWidth'] for r in json.load(open(_wf))['rows']}
    for _b in geo['beams']:
        if _b['mark'] in _w:
            _b['designedWidth'] = _w[_b['mark']] / 1000.0
beams = geo['beams']
slabs = geo['slabs']
cont = D('continuity_list.json')
design = {r['mark']: r for r in D('loads_design.json')}
# a depth override lets the same model be re-run after the schedule changes the
# depths, which is the only honest way to answer "did the moments move"
_OVR = os.path.join(DOCS, 'beam_depths.json')
if os.path.exists(_OVR):
    for _k, _v in json.load(open(_OVR)).items():
        if _k in design:
            design[_k]['hGiven'] = _v

colByMark = {c['mark']: c for c in cols}
beamByMark = {b['mark']: b for b in beams}

def beamDir(b):
    dx, dy = b['x2'] - b['x1'], b['y2'] - b['y1']
    L = math.hypot(dx, dy)
    return dx / L, dy / L, L

def distPointSeg(px, py, x1, y1, x2, y2):
    dx, dy = x2 - x1, y2 - y1
    L2 = dx * dx + dy * dy
    t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / L2))
    qx, qy = x1 + t * dx, y1 + t * dy
    return math.hypot(px - qx, py - qy), t

# ---------------------------------------------------- supports, from the list
# A support point is where the continuity list says a member is held: at its own
# end, or at a station along it. Its coordinates come from the member's own
# geometry, and the thing holding it decides what the node is.
supportRows = {}
for r in cont:
    supportRows.setdefault(r['member'], []).append(r)
for m in supportRows:
    supportRows[m].sort(key=lambda r: r['station'])

# the beam that holds a beam-supported end: nearest other centreline
def supportingBeam(mark, px, py):
    best, bd, bt = None, 1e9, 0.0
    for b in beams:
        if b['mark'] == mark:
            continue
        d, t = distPointSeg(px, py, b['x1'], b['y1'], b['x2'], b['y2'])
        if d < bd:
            best, bd, bt = b, d, t
    return best, bd, bt

# split points registered on beams by the members that frame into them
splitsOnBeam = {}
warn = []

def key(x, y):
    return (round(x, 3), round(y, 3))

supportsOf = {}   # mark -> list of dicts along the member: s, x, y, kind, holds
checks = []       # every column support, with the face check that allowed it
unresolved = []   # supports the drawing names but no column face holds
for mark, rows in supportRows.items():
    b = beamByMark[mark]
    ux, uy, L = beamDir(b)
    pts = []
    for r in rows:
        s = r['station']
        x, y = b['x1'] + ux * s, b['y1'] + uy * s
        kind = r['support']
        holds = ''
        if kind == 'column':
            # A support point is a column support only if a column's FACE holds
            # it. Snapping to the nearest centre regardless of distance put load
            # into columns that are not there: on plan3 nine points landed 0.97
            # to 1.96 m from the centre of a column whose face reaches 0.6 to
            # 0.7 m, and the run carried them anyway. A point outside every face
            # is unresolved: it is named here and the run stops.
            holder, hd, hout = None, 1e9, 1e9
            for c in cols:
                dx, dy = x - c['cx'], y - c['cy']
                hb, ht = c['b'] / 2000.0, c['t'] / 2000.0
                if int(c.get('rot', 0)) % 180 == 90:
                    hb, ht = ht, hb
                d = math.hypot(dx, dy)
                out = max(abs(dx) - hb, abs(dy) - ht)
                if d < hd:
                    holder, hd, hout = c, d, out
                if out <= 0.005:                     # inside the face, 5 mm slack
                    holder, hd, hout = c, d, out
                    break
            checks.append(dict(mark=mark, station=round(s, 3),
                               column=holder['mark'], distance=round(hd, 3),
                               outsideFace=round(max(hout, 0.0), 3),
                               inside=bool(hout <= 0.005)))
            if hout > 0.005:
                unresolved.append(
                    f'{mark} at {s:.3f} m: column support named, but the nearest '
                    f'column {holder["mark"]} is {hd:.2f} m from its centre and '
                    f'its face is {hout:.2f} m short of the point')
            holds = holder['mark']
        elif kind == 'beam':
            sb, sd, st = supportingBeam(mark, x, y)
            holds = sb['mark']
            if sd > 0.30:
                warn.append(f'{mark} s={s:.3f}: beam support {sd:.2f} m from '
                            f'{sb["mark"]} axis')
            # the supporting beam is split here so the two share one node
            sux, suy, sL = beamDir(sb)
            px, py = sb['x1'] + sux * st * sL, sb['y1'] + suy * st * sL
            splitsOnBeam.setdefault(sb['mark'], []).append((st * sL, px, py, mark))
        elif kind == 'wall':
            holds = 'wall'
        pts.append(dict(s=s, x=x, y=y, kind=kind, holds=holds))
    supportsOf[mark] = pts

# a member with no support at an end would float; the list has none, but check
for mark, pts in supportsOf.items():
    b = beamByMark[mark]
    _, _, L = beamDir(b)
    if not pts or pts[0]['s'] > 0.02 or pts[-1]['s'] < L - 0.02:
        warn.append(f'{mark}: support list does not reach both ends ({pts[0]["s"]:.2f}, {pts[-1]["s"]:.2f} of {L:.2f})')

# Nothing is solved while a support the drawing names has no column under it.
# A frame that carries a point at a column two metres away is worse than a run
# that refuses, because the sheet cannot show what the model did.
# PLAN_DROP_UNRESOLVED=1 is the one way past the stop, and it is not a fix: the
# members with an unresolved support are dropped from the frame and named in
# frame3d.json and on every sheet that carries their numbers. Nothing is invented
# and nothing is snapped; the member simply is not in the model, and says so.
dropped = []
if unresolved:
    if os.environ.get('PLAN_DROP_UNRESOLVED') == '1':
        for u in unresolved:
            m = u.split(' ')[0]
            if m not in dropped:
                dropped.append(m)
        for m in dropped:
            supportsOf.pop(m, None)
            beamByMark.pop(m, None)
        beams = [b for b in beams if b['mark'] not in dropped]
        for m in dropped:
            splitsOnBeam.pop(m, None)
        for k in list(splitsOnBeam):
            splitsOnBeam[k] = [t for t in splitsOnBeam[k] if t[3] not in dropped]
        print('DROPPED, unresolved support: ' + ', '.join(dropped), file=sys.stderr)
    else:
        print('UNRESOLVED SUPPORTS - no column face holds these points:', file=sys.stderr)
        for u in unresolved:
            print('  ' + u, file=sys.stderr)
        print('The drawing names a column support where no column is. Nothing is '
              'solved. Answer the drawing question, then run again.', file=sys.stderr)
        sys.exit(2)

if __name__ == '__main__':
    from collections import Counter
    print('members with supports:', len(supportsOf))
    print('support kinds:', Counter(p['kind'] for pts in supportsOf.values() for p in pts))
    print('beam splits registered:', sum(len(v) for v in splitsOnBeam.values()))
    for w in warn:
        print('WARN', w)

# ------------------------------------------------- tributary width per beam
# Half the clear gap to the nearest parallel member on each side, added. A side
# with nothing parallel takes the same half gap as the other side (the edge of
# the plan), which is what the column tributary does after the reconciliation.
def parallelGap(b, side):
    ux, uy, L = beamDir(b)
    nx, ny = -uy, ux          # left normal when side = +1
    best = None
    for o in beams:
        if o['mark'] == b['mark']:
            continue
        oux, ouy, oL = beamDir(o)
        if abs(ux * ouy - uy * oux) > math.sin(math.radians(15)):
            continue          # not parallel
        # perpendicular offset of the other member from this member's line
        ox = 0.5 * (o['x1'] + o['x2']) - b['x1']
        oy = 0.5 * (o['y1'] + o['y2']) - b['y1']
        d = (ox * nx + oy * ny) * side
        if d <= 0.05:
            continue          # on the other side, or on the same line
        # they must overlap along the axis to share a slab strip
        if best is None or d < best:
            best = d
    return best

trib = {}
for b in beams:
    l = parallelGap(b, +1)
    r = parallelGap(b, -1)
    if l is None and r is None:
        t = 1.0
        note = 'no parallel member either side; 1.00 m taken'
    elif l is None:
        t = r
        note = 'edge on one side'
    elif r is None:
        t = l
        note = 'edge on one side'
    else:
        t = 0.5 * (l + r)
        note = ''
    trib[b['mark']] = dict(t=t, left=l, right=r, note=note)

# ------------------------------------------------------- slab thickness per beam
def slabThickFor(b):
    best, ba = 0.12, -1.0
    for s in slabs:
        pts = s['pts']
        # closest approach of the beam axis to this panel's rectangle
        d = min(distPointSeg(px, py, b['x1'], b['y1'], b['x2'], b['y2'])[0]
                for px, py in pts)
        d2 = min(distPointSeg(b['x1'], b['y1'], pts[i][0], pts[i][1],
                              pts[(i + 1) % len(pts)][0], pts[(i + 1) % len(pts)][1])[0]
                 for i in range(len(pts)))
        d3 = min(distPointSeg(b['x2'], b['y2'], pts[i][0], pts[i][1],
                              pts[(i + 1) % len(pts)][0], pts[(i + 1) % len(pts)][1])[0]
                 for i in range(len(pts)))
        dd = min(d, d2, d3)
        if dd <= 0.40:
            xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
            a = (max(xs) - min(xs)) * (max(ys) - min(ys))
            if a > ba:
                best, ba = s['thickness'], a
    return best

C = CHOICES
qOfT = lambda t: C['gammaG'] * (C['concreteUnit'] * t + C['slabFinishes'] + C['slabPartitions']) + C['gammaQ'] * C['live']

loads = {}
for b in beams:
    t = slabThickFor(b)
    q = qOfT(t)
    width = b.get('designedWidth', b['drawnWidth'])
    h = design[b['mark']]['hFinal']
    selfW = C['gammaG'] * C['concreteUnit'] * width * h
    loads[b['mark']] = dict(t=t, qSlab=q, trib=trib[b['mark']]['t'],
                            wSlab=q * trib[b['mark']]['t'], h=h, width=width,
                            wSelf=selfW, wTotal=q * trib[b['mark']]['t'] + selfW)

if __name__ == '__main__':
    tot = sum(loads[m]['wTotal'] * beamDir(beamByMark[m])[2] for m in loads)
    area = sum(loads[m]['trib'] * beamDir(beamByMark[m])[2] for m in loads)
    print(f'beam line load total {tot:9.1f} kN  (factored, per floor)')
    def _shoelace(pts):
        a = 0.0
        for i in range(len(pts)):
            x1, y1 = pts[i]; x2, y2 = pts[(i + 1) % len(pts)]
            a += x1 * y2 - x2 * y1
        return abs(a) / 2
    _seen, _tot = set(), 0.0
    for _p in slabs:
        _k = tuple(sorted((round(px, 3), round(py, 3)) for px, py in _p['pts']))
        if _k in _seen:
            continue
        _seen.add(_k)
        _tot += _shoelace(_p['pts'])
    print(f'beam line load built on the old strip tributary of {area:7.1f} m2 - kept only to '
          f'compare with the sampled split printed below, not used for any load')
    print('thicknesses used:', sorted({loads[m]['t'] for m in loads}))
    for m in sorted(beamByMark)[:5]:
        print(m, {k: (round(v,2) if isinstance(v,float) else v) for k,v in loads[m].items()})
    print('tributary oddities:', {m:trib[m] for m in trib if trib[m]['note']})

# ------------------------------------------------------------- area loads
# The slab load goes to the nearest member: every square metre of the floor is
# given to the beam it is closest to, which is what a slab does between beams.
# Sampling the floor this way keeps the total: the sampled area IS the floor.
# The sampling box is the floor he drew, not the ring of column centres: a box
# between the outer columns cuts the perimeter strip of every slab panel, and
# that strip is floor that carries load. 26 m2 per floor went missing that way.
FOOT = dict(x0=min(p[0] for s in slabs for p in s['pts']),
            x1=max(p[0] for s in slabs for p in s['pts']),
            y0=min(p[1] for s in slabs for p in s['pts']),
            y1=max(p[1] for s in slabs for p in s['pts']))
VOID = dict(x0=31.171, x1=33.475, y0=15.821, y1=18.411)   # the stair well

def panelThickAt(x, y):
    """The most specific drawn panel covering the point: smallest area wins, so a
    small panel inside the big 0s20 rectangle keeps its own thickness."""
    best, ba = 0.12, 1e9
    for s in slabs:
        xs = [p[0] for p in s['pts']]; ys = [p[1] for p in s['pts']]
        if min(xs) - 0.02 <= x <= max(xs) + 0.02 and min(ys) - 0.02 <= y <= max(ys) + 0.02:
            a = (max(xs) - min(xs)) * (max(ys) - min(ys))
            if 0 < a < ba:
                best, ba = s['thickness'], a
    return best

def inAnySlab(x, y):
    """Is this point on a slab panel he drew? The floor is the panels, not the
    rectangle around the columns: the two blocks are 14 m apart, and a footprint
    box spanning both would load 320 m2 of nothing as if it were floor."""
    for s in slabs:
        if inPoly(x, y, s['pts']):
            return True
    return False


def build_cells(step=0.10):
    cells = []
    y = FOOT['y0'] + step / 2
    while y < FOOT['y1']:
        x = FOOT['x0'] + step / 2
        while x < FOOT['x1']:
            if not (VOID['x0'] <= x <= VOID['x1'] and VOID['y0'] <= y <= VOID['y1']) \
                    and inAnySlab(x, y):
                cells.append((x, y, step * step))
            x += step
        y += step
    return cells

def inPoly(x, y, poly):
    inside = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            xin = x1 + (y - y1) * (x2 - x1) / (y2 - y1)
            if x < xin:
                inside = not inside
    return inside

# The flat plate: a 0s20 panel carries to its columns directly and never to a
# beam. 0s20 is his 200 mm layer, and he draws the left block's whole floor on it
# as well as the right block's plate, so the layer alone does not say which is
# the plate. The plate is the 0s20 panel with no beam inside it; the left block
# is a beam-and-slab floor at 200 mm and its load goes to its beams.
def _flat_polys():
    """Which 0s20 panel is the plate.

    0s20 is his 200 mm layer and he draws the left block's lower floor on it as
    well as the right block's plate, so the layer alone does not say. The plate
    is the panel whose block has no beam anywhere except on its own edges: a
    beam floor always has at least one beam crossing the middle of a panel, and
    the right block now has three edge beams and nothing else. A beam lying on
    the panel's own edge (within 0.5 m of it) is an edge beam, not evidence of a
    beam floor.
    """
    def near_edge(b, pts):
        mx, my = (b['x1'] + b['x2']) / 2, (b['y1'] + b['y2']) / 2
        return min(distPointSeg(mx, my, pts[i][0], pts[i][1],
                                pts[(i + 1) % len(pts)][0],
                                pts[(i + 1) % len(pts)][1])[0]
                   for i in range(len(pts))) <= 0.5
    out = []
    for q in [r for r in slabs if r['layer'] == '0s20']:
        pts = q['pts']
        x0, x1 = min(p[0] for p in pts) - 1.0, max(p[0] for p in pts) + 1.0
        inblock = [b for b in beams if x0 <= (b['x1'] + b['x2']) / 2 <= x1]
        if inblock and all(near_edge(b, pts) for b in inblock):
            out.append(pts)
    return out

FLAT_POLY = _flat_polys()
print(f'0s20 panels {len([q for q in slabs if q["layer"] == "0s20"])}, '
      f'of which the plate (no beam inside) {len(FLAT_POLY)}')

def inFlat(x, y):
    return any(inPoly(x, y, p) for p in FLAT_POLY)

def nearestCol(x, y):
    return min(cols, key=lambda c: (c['cx'] - x) ** 2 + (c['cy'] - y) ** 2)

def nearestBeam(x, y):
    best, bd = None, 1e9
    for b in beams:
        d, t = distPointSeg(x, y, b['x1'], b['y1'], b['x2'], b['y2'])
        if d < bd:
            best, bd = b, d
    return best, bd

def slab_load(step=0.10):
    cells = build_cells(step)
    area = {b['mark']: 0.0 for b in beams}
    wsum = {b['mark']: 0.0 for b in beams}     # kN (service)
    wsumF = {b['mark']: 0.0 for b in beams}    # kN (factored)
    cArea = {c['mark']: 0.0 for c in cols}
    cSum = {c['mark']: 0.0 for c in cols}
    cSumF = {c['mark']: 0.0 for c in cols}
    flatArea = 0.0
    byT = {}
    for (x, y, a) in cells:
        t = panelThickAt(x, y)
        g = C['concreteUnit'] * t + C['slabFinishes'] + C['slabPartitions']
        s = g + C['live']
        f = C['gammaG'] * g + C['gammaQ'] * C['live']
        byT[t] = byT.get(t, 0.0) + a
        if inFlat(x, y):
            # a flat slab carries to the columns; the only load a beam takes is
            # the slab edge strip that frames into it, taken here as 0.5 m
            eb, ed = nearestBeam(x, y)
            if ed <= 0.5:
                area[eb['mark']] += a
                wsum[eb['mark']] += s * a
                wsumF[eb['mark']] += f * a
            else:
                c = nearestCol(x, y)
                cArea[c['mark']] += a
                cSum[c['mark']] += s * a
                cSumF[c['mark']] += f * a
                flatArea += a
        else:
            b, _ = nearestBeam(x, y)
            area[b['mark']] += a
            wsum[b['mark']] += s * a
            wsumF[b['mark']] += f * a
    # flatArea is the area that reaches a column with no beam on the way; the
    # plate's edge strip goes into a beam and is counted there, not twice.
    return dict(area=area, service=wsum, factored=wsumF, totalArea=sum(area.values()) + flatArea,
                beamArea=sum(area.values()), flatArea=flatArea,
                colArea=cArea, colService=cSum, colFactored=cSumF,
                byThickness=byT, step=step)

if __name__ == '__main__':
    sl = slab_load(0.10)
    print(f'sampled floor area {sl["totalArea"]:.1f} m2   by slab thickness ' +
          ', '.join(f'{t*1000:.0f} mm {a:.1f} m2' for t, a in sorted(sl['byThickness'].items())))
    print(f'slab + live, service   {sum(sl["service"].values()):9.1f} kN/floor')
    print(f'slab + live, 1.4G+1.6Q {sum(sl["factored"].values()):9.1f} kN/floor')
    bw = sum(C['concreteUnit'] * b.get('designedWidth', b['drawnWidth']) * design[b['mark']]['hGiven'] * beamDir(b)[2] for b in beams)
    cw = sum(C['concreteUnit'] * c['w'] * c['h'] * C['storeyHeight'] for c in cols)
    print(f'beam self weight (service) {bw:8.1f} kN/floor    column self weight {cw:8.1f} kN/floor')
    print(f'floor total (service)      {sum(sl["service"].values()) + bw + cw:8.1f} kN   against 3,592 quoted')
    print(f'per m2 of the sampled floor {(sum(sl["service"].values()) + bw + cw)/sl["totalArea"]:6.2f} kN/m2')

# ================================================================ the model
sys.path.insert(0, HERE)
from frame3d_solver import Member, solve, axes

C = CHOICES
E = C['E'] * 1000.0            # kN/m2 (E is N/mm2)
G = 0.4 * E

def rectJ(a, b):
    lo, hi = min(a, b), max(a, b)
    return (1.0 / 3.0) * lo**3 * hi * (1 - 0.63 * lo / hi)

def beamSection(b):
    w = b.get('designedWidth', b['drawnWidth']); h = design[b['mark']]['hGiven']
    # the solver wants EI, not I: E times the section property
    return dict(w=w, h=h, iy=E * w * h**3 / 12, iz=E * h * w**3 / 12, j=rectJ(w, h),
                ea=E * w * h)

def colSection(c):
    wx, wy = c['w'], c['h']
    return dict(wx=wx, wy=wy, iy=E * wy * wx**3 / 12, iz=E * wx * wy**3 / 12,
                j=rectJ(wx, wy), ea=E * wx * wy)

# ---- stations along each beam: its own supports plus the beams framing into it
stationList = {}
for b in beams:
    m = b['mark']
    pts = [dict(s=p['s'], x=p['x'], y=p['y'], kind=p['kind'], holds=p['holds'])
           for p in supportsOf[m]]
    for (s, px, py, other) in splitsOnBeam.get(m, []):
        pts.append(dict(s=s, x=px, y=py, kind='junction', holds=other))
    pts.sort(key=lambda p: p['s'])
    clean = []
    for p in pts:
        if clean and abs(p['s'] - clean[-1]['s']) < 0.05:
            continue
        clean.append(p)
    stationList[m] = clean

# a beam-supported end takes the projection point on the supporting beam, so the
# two members share one node
projOf = {}
for smark, lst in splitsOnBeam.items():
    for (s, px, py, other) in lst:
        projOf[(other, round(s, 3))] = (px, py)
for m, pts in stationList.items():
    for p in pts:
        if p['kind'] == 'beam':
            # the split this end registered on the beam it names, found by
            # DISTANCE to the end it belongs to. Matching on the station number
            # alone compared stations measured along two different beams: B14's
            # start (station 0) matched the split it had put 3.51 m along B10
            # because its own end sat at 3.986, and both ends collapsed onto one
            # node, so a 3.99 m secondary beam vanished from the frame.
            hit = None
            for (s, px, py, other) in splitsOnBeam.get(p['holds'], []):
                if other == m and math.hypot(px - p['x'], py - p['y']) < 0.05:
                    hit = (px, py)
            if hit:
                p['x'], p['y'] = hit

SLAB = slab_load(0.10)
SERVICE = bool(os.environ.get('FRAME_SERVICE'))
if __name__ == '__main__':
    _b, _p = SLAB['beamArea'], SLAB['flatArea']
    print(f'the floor, sampled: {SLAB["totalArea"]:7.1f} m2 = through the beam grid {_b:7.1f} m2 '
          f'({100*_b/SLAB["totalArea"]:.0f}%) + straight to columns, no beam path {_p:7.1f} m2 '
          f'({100*_p/SLAB["totalArea"]:.0f}%)')
    print(f'  per floor: beams {sum(SLAB["service"].values()):7.1f} kN service, '
          f'{sum(SLAB["factored"].values()):7.1f} kN factored; plate '
          f'{sum(SLAB["colService"].values()):7.1f} kN service, '
          f'{sum(SLAB["colFactored"].values()):7.1f} kN factored')

LEVELS = C['storeys']
H = C['storeyHeight']
nodes = []
nodeKey = {}
def nodeAt(x, y, z):
    k = (round(x, 2), round(y, 2), round(z, 2))
    if k not in nodeKey:
        nodeKey[k] = len(nodes)
        nodes.append((x, y, z))
    return nodeKey[k]

members = []
nodalLoads = {}
warnModel = []

# The stair well. Its four 0wall lines are the only thing the beams landing on
# them can stand on, so the shaft is modelled as one vertical element with the
# section of the four 200 mm walls together, fixed at its base, and every beam
# end that lands on a wall line goes to the shaft at that level. The shaft is
# 2.304 x 2.590 m outside, 200 mm walls, so 2.304 x 2.590 outside and
# 1.904 x 2.190 inside.
SHAFT = dict(x=0.5 * (31.171 + 33.475), y=0.5 * (15.821 + 18.411),
             bx=2.304, by=2.590, t=0.20)
_ix = (SHAFT['bx'] * SHAFT['by']**3 - (SHAFT['bx'] - 2 * SHAFT['t']) * (SHAFT['by'] - 2 * SHAFT['t'])**3) / 12
_iy = (SHAFT['by'] * SHAFT['bx']**3 - (SHAFT['by'] - 2 * SHAFT['t']) * (SHAFT['bx'] - 2 * SHAFT['t'])**3) / 12
SHAFT.update(ix=_ix, iy=_iy, area=SHAFT['bx'] * SHAFT['by'] - (SHAFT['bx'] - 2 * SHAFT['t']) * (SHAFT['by'] - 2 * SHAFT['t']))
wallPts = [('shaft',)]
wallNodes = set()
colNodes = {}

for lv in range(LEVELS + 1):
    z = lv * H
    # every column exists at every level
    for c in cols:
        n = nodeAt(c['cx'], c['cy'], z)
        colNodes[(c['mark'], lv)] = n
    nodeAt(SHAFT['x'], SHAFT['y'], z)
    if lv == 0:
        continue
    for b in beams:
        pts = stationList[b['mark']]
        idx = []
        for p in pts:
            if p['kind'] == 'column':
                c = colByMark[p['holds']]
                idx.append(nodeAt(c['cx'], c['cy'], z))
            elif p['kind'] == 'wall':
                n = nodeAt(SHAFT['x'], SHAFT['y'], z)
                wallNodes.add(n)
                idx.append(n)
            else:
                idx.append(nodeAt(p['x'], p['y'], z))
        sec = beamSection(b)
        # the beam's share of the floor: the sampled cells nearest to it, plus
        # its own weight, over the length he drew. The member runs centre to
        # centre, which is longer than the drawn beam, so each segment takes its
        # share of the beam's own total and no more.
        _, _, Lb = beamDir(b)
        if SERVICE:
            W = SLAB['service'][b['mark']] + C['concreteUnit'] * sec['w'] * sec['h'] * Lb
        else:
            W = SLAB['factored'][b['mark']] + C['gammaG'] * C['concreteUnit'] * sec['w'] * sec['h'] * Lb
        for k, (a, bb) in enumerate(zip(idx[:-1], idx[1:])):
            drawn = pts[k + 1]['s'] - pts[k]['s']
            if a == bb:
                # both ends land on the same column: the load that segment
                # carries goes in as a point load on that node, never dropped
                nodalLoads[a] = nodalLoads.get(a, 0.0) + W * (drawn / Lb)
                continue
            Ln = math.dist(nodes[a], nodes[bb])
            q = W * (drawn / Lb) / Ln if Ln > 1e-9 else 0.0
            members.append(Member(a, bb, sec['ea'], G * sec['j'], sec['iy'], sec['iz'],
                                  w=(0, 0, -q), name=f"{b['mark']}@{lv}#{k}"))

# columns, storey by storey
for lv in range(LEVELS):
    for c in cols:
        sec = colSection(c)
        qz = C['gammaG'] * C['concreteUnit'] * sec['wx'] * sec['wy']
        if SERVICE:
            qz = C['concreteUnit'] * sec['wx'] * sec['wy']
        members.append(Member(colNodes[(c['mark'], lv)], colNodes[(c['mark'], lv + 1)],
                              sec['ea'], G * sec['j'], sec['iy'], sec['iz'],
                              w=(0, 0, -qz), name=f"{c['mark']}@{lv}->{lv+1}"))

# the flat slab's share lands on the columns, at every floor
for lv in range(1, LEVELS + 1):
    for c in cols:
        wgt = SLAB['colFactored'].get(c['mark'], 0.0)
        if SERVICE:
            wgt = SLAB['colService'].get(c['mark'], 0.0)
        if wgt:
            n = colNodes[(c['mark'], lv)]
            nodalLoads[n] = nodalLoads.get(n, 0.0) + wgt

shaftNodes = [nodeAt(SHAFT['x'], SHAFT['y'], lv * H) for lv in range(LEVELS + 1)]
for lv in range(LEVELS):
    qz = C['gammaG'] * C['concreteUnit'] * SHAFT['area']
    if SERVICE:
        qz = C['concreteUnit'] * SHAFT['area']
    members.append(Member(shaftNodes[lv], shaftNodes[lv + 1],
                          E * SHAFT['area'], G * rectJ(SHAFT['bx'], SHAFT['by']),
                          E * SHAFT['iy'], E * SHAFT['ix'],
                          w=(0, 0, -qz), name=f"SHAFT@{lv}->{lv+1}"))

fixed = {}
for c in cols:
    fixed[colNodes[(c['mark'], 0)]] = None
fixed[shaftNodes[0]] = None


if __name__ == '__main__':
    print(f'nodes {len(nodes)}  members {len(members)}  dof {6*len(nodes)}')
    print(f'wall support nodes {len(wallNodes)}  base fixed nodes {len(cols)}')
    applied = sum(-m.w[2] * (math.dist(nodes[m.ni], nodes[m.nj])) for m in members)
    print(f'total applied vertical load {applied:9.1f} kN  (factored)')

# ================================================================= the solve
def run():
    return solve(nodes, members, fixed, nodal=nodalLoads)

def globalEnd(memberName, end, f):
    """End forces in global coordinates for one member end."""
    idx = [m for m in members if m.name == memberName][0]
    p, q = nodes[idx.ni], nodes[idx.nj]
    e1, e2, e3, L = axes(p, q)
    R = np.array([e1, e2, e3])
    loc = f[0:6] if end == 'i' else f[6:12]
    return R.T @ loc[0:3], R.T @ loc[3:6]

# ---- equilibrium: the reactions must carry exactly what was applied
appliedTotal = sum(-m.w[2] * math.dist(nodes[m.ni], nodes[m.nj]) for m in members) \
    + sum(nodalLoads.values())

if __name__ == '__main__':
    d, ends, K, F = run()
    baseReaction = np.zeros(3)
    wallReaction = np.zeros(3)
    for (m, res) in zip(members, ends):
        if m.name.endswith('->1'):
            g, _ = globalEnd(m.name, 'i', res['f'])
            baseReaction += g
    # every held node, including the wall line, from the members that reach it
    reactions = {}
    for (m, res) in zip(members, ends):
        p_, q_ = nodes[m.ni], nodes[m.nj]
        e1, e2, e3, L = axes(p_, q_)
        R = np.array([e1, e2, e3])
        for node, loc in ((m.ni, res['f'][0:3]), (m.nj, res['f'][6:9])):
            if node in fixed:
                reactions[node] = reactions.get(node, np.zeros(3)) + R.T @ loc
    wallReaction = sum((v for k, v in reactions.items() if k in wallNodes), np.zeros(3))
    # the same reactions the direct way: the residual at every held dof
    resid = K @ d + F
    held = set()
    for nidx, dofs in fixed.items():
        for kk in (range(6) if dofs is None else dofs):
            held.add(6 * nidx + kk)
    rz_col = sum(resid[6 * n + 2] for (c_mark, lv), n in colNodes.items() if lv == 0)
    rz_wall = sum(resid[n + 2] for n in wallNodes)

    print(f'\napplied {appliedTotal:10.1f} kN')
    print(f'column base reactions {baseReaction[2]:10.1f} kN   '
          f'horizontal {baseReaction[0]:8.1f} / {baseReaction[1]:8.1f}')
    print(f'all reactions         {baseReaction[2] + wallReaction[2]:10.1f} kN')
    print(f'out of balance        {appliedTotal - (baseReaction[2] + wallReaction[2]):.4f} kN')

# ============================================================ what came out
def memberEndGlobal(res, end):
    m = [x for x in members if x.name == res['name']][0]
    p_, q_ = nodes[m.ni], nodes[m.nj]
    e1, e2, e3, L = axes(p_, q_)
    R = np.array([e1, e2, e3])
    loc = res['f'][0:6] if end == 'i' else res['f'][6:12]
    return R.T @ loc[0:3], R.T @ loc[3:6]

def columnForces(d, ends):
    """Per column and storey: axial (compression positive) and the two bending
    moments at each end, in global axes."""
    out = []
    for res in ends:
        nm = res['name']
        if '->' not in nm or nm.startswith('SHAFT'):
            continue
        mark = nm.split('@')[0]
        lv = int(nm.split('@')[1].split('->')[0])
        Fi, Mi = memberEndGlobal(res, 'i')
        Fj, Mj = memberEndGlobal(res, 'j')
        out.append(dict(mark=mark, level=lv,
                        # compression positive: the sign of the local x end
                        # force flips between the two ends of a member
                        ni=abs(Fi[2]), nj=abs(Fj[2]),
                        mxi=Mi[0], myi=Mi[1], mxj=Mj[0], myj=Mj[1]))
    return out

def beamForces(ends):
    """Per beam member end: the two end moments about the member's own bending
    axis, sagging-positive, and the shear."""
    out = []
    for res in ends:
        nm = res['name']
        if '->' in nm or nm.startswith('SHAFT'):
            continue
        mark, lv = nm.split('@')[0], int(nm.split('@')[1].split('#')[0])
        f = res['f']
        out.append(dict(mark=mark, level=lv, name=nm, L=res['L'],
                        x1=float(nodes[res['ni']][0]), y1=float(nodes[res['ni']][1]),
                        x2=float(nodes[res['nj']][0]), y2=float(nodes[res['nj']][1]),
                        mi=f[4], mj=f[10], vi=f[2], vj=f[8], n=f[0]))
    return out

if __name__ == '__main__':
    cf = columnForces(d, ends)
    bf = beamForces(ends)
    import statistics
    bycol = {}
    for r in cf:
        k = r['mark']
        a = bycol.setdefault(k, dict(maxN=0, maxMx=0, maxMy=0, worst=None))
        N = max(r['ni'], r['nj'])
        Mx = max(abs(r['mxi']), abs(r['mxj']))
        My = max(abs(r['myi']), abs(r['myj']))
        if N > a['maxN']:
            a['maxN'] = N
        if Mx > a['maxMx']:
            a['maxMx'] = Mx
        if My > a['maxMy']:
            a['maxMy'] = My
    print('\ncolumn           max N kN   max Mx kNm   max My kNm   (whole height)')
    for k, a in sorted(bycol.items(), key=lambda kv: -kv[1]['maxN'])[:8]:
        print(f'{k:6s} {a["maxN"]:10.1f} {a["maxMx"]:11.1f} {a["maxMy"]:11.1f}')
    bmax = max(bf, key=lambda r: max(abs(r['mi']), abs(r['mj'])))
    print(f'\nworst beam end moment {max(abs(bmax["mi"]), abs(bmax["mj"])):.1f} kNm '
          f'on {bmax["name"]} (L {bmax["L"]:.2f} m)')
    print('beam end moments, largest 8:')
    for r in sorted(bf, key=lambda r: -max(abs(r['mi']), abs(r['mj'])))[:8]:
        print(f'  {r["name"]:10s} L {r["L"]:5.2f}  Mi {r["mi"]:8.1f}  Mj {r["mj"]:8.1f}  '
              f'V {r["vi"]:7.1f}')

# ====================================================== the columns, checked
import column_check as CC
_bt = D('column_bars_table.json')
barTable = {g['section']: g for g in (_bt['groups'] if isinstance(_bt, dict) else _bt)}

def checkColumns(cf):
    rows = []
    for c in cols:
        g = barTable.get(c['section'])
        if not g:
            continue
        recs = [r for r in cf if r['mark'] == c['mark']]
        worst = None
        for r in recs:
            for (N, Mx, My) in ((r['ni'], r['mxi'], r['myi']), (r['nj'], r['mxj'], r['myj'])):
                res = CC.check(c['b'], c['t'], g['final'], g['dia'], N, abs(Mx), abs(My), rot=c['rot'])
                res.update(mark=c['mark'], level=r['level'], section=c['section'],
                           rot=c['rot'], n=g['final'], dia=g['dia'])
                if worst is None or res['contour'] > worst['contour']:
                    worst = res
        if worst:
            rows.append(worst)
    rows.sort(key=lambda r: -r['contour'])
    return rows

if __name__ == '__main__':
    rows = checkColumns(cf)
    print('\nBIAXIAL CHECK at the frame\'s moments (load contour, a from N/Nu)')
    print('mark  section      N kN   Mx     My    Mux    Muy    a    contour  linear')
    for r in rows[:10]:
        print(f'{r["mark"]:5s} {r["section"]:10s} {r["N"]:7.0f} {r["Mx"]:6.1f} {r["My"]:6.1f} '
              f'{r["Mux"]:6.1f} {r["Muy"]:6.1f} {r["alpha"]:4.2f} {r["contour"]:8.2f} {r["linear"]:6.2f}')
    over = [r for r in rows if r['contour'] > 1.0]
    print(f'\ncolumns over 1.0 on the contour: {len(over)} of {len(rows)}')
    for r in over:
        print(f'  {r["mark"]} {r["section"]} level {r["level"]}: contour {r["contour"]:.2f}, '
              f'N {r["N"]:.0f}, Mx {r["Mx"]:.1f}, My {r["My"]:.1f}')
    baseN = sum(r['ni'] for r in cf if r['level'] == 0)
    print(f'\nsum of the base column axials {baseN:.1f} kN against the applied {appliedTotal:.1f}')

# ================================================================== output
def writeJson(cf, bf, rows):
    out = dict(
        choices=CHOICES,
        model=dict(nodes=len(nodes), members=len(members), dof=6 * len(nodes),
                   storeys=LEVELS, height=H,
                   columns=len(cols), beams=len(beams),
                   droppedMembers=dropped,
                   supportChecks=dict(column=len(checks),
                                      outsideFace=sum(1 for c in checks if not c['inside']),
                                      list=checks),
                   shaft=dict(x=SHAFT['x'], y=SHAFT['y'], bx=SHAFT['bx'], by=SHAFT['by'],
                              t=SHAFT['t'], area=SHAFT['area'], ix=SHAFT['ix'], iy=SHAFT['iy'])),
        baseReactions={r['mark']: float(r['ni']) for r in cf if r['level'] == 0},
        equilibrium=dict(applied=appliedTotal, reactions=float(baseReaction[2] + wallReaction[2]),
                         outOfBalance=float(appliedTotal - (baseReaction[2] + wallReaction[2]))),
        floor=dict(area=SLAB['totalArea'], flatArea=SLAB['flatArea'],
                   beamArea=SLAB['beamArea'], colFactored=SLAB['colFactored'],
                   slabFactored=sum(SLAB['factored'].values()),
                   slabService=sum(SLAB['service'].values()),
                   byThickness=SLAB['byThickness']),
        columns=[dict(mark=r['mark'], section=r['section'], rot=r['rot'], level=r['level'],
                      N=r['N'], Mx=r['Mx'], My=r['My'], Mux=r['Mux'], Muy=r['Muy'],
                      alpha=r['alpha'], contour=r['contour'], linear=r['linear'],
                      n=r['n'], dia=r['dia'], Nu=r['Nu'], passes=r['passes'])
                 for r in rows],
        columnForces=cf,
        beams=bf,
    )
    p = os.path.join(DOCS, _FRAME_OUT)
    def conv(o):
        if isinstance(o, (np.bool_,)):
            return bool(o)
        if isinstance(o, (np.floating,)):
            return float(o)
        if isinstance(o, (np.integer,)):
            return int(o)
        raise TypeError(str(type(o)))
    json.dump(out, open(p, 'w'), indent=1, default=conv)
    # keep the solve for the next pass over the same inputs
    try:
        os.makedirs(_CACHE, exist_ok=True)
        shutil.copy2(p, _CACHED)
    except Exception:
        pass
    return p

if __name__ == '__main__':
    p = writeJson(cf, bf, rows)
    print(f'\nwritten {p}')
    print(f'shaft base reaction {sum(r["f"][0] for r in ends if r["name"].startswith("SHAFT") and r["name"].endswith("->1")):.1f} kN axial')
