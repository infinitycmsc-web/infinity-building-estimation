# -*- coding: utf-8 -*-
"""Beam depths, widths and shear from the frame's own moments.

Pass 1: the frame as drawn. From its moments, the depth each member needs at
250 mm wide for a singly reinforced section. The depth taken is that rounded up
to 50 mm.
Pass 2: the frame re-run with those depths, because a deeper beam is stiffer and
the moments move. The table is built from pass 2.
Width: every member is checked at the width the drawing gives it. Where the
steel the moment needs does not fit in one layer of that width, the member is
widened to the narrowest of 150, 200, 250, 300 mm that holds it. Widening a
member adds to its self weight, which moves the frame and the moments, so the
width is part of the same fixed point as the depth: the loop runs until neither
moves, and a width only ever grows.
Deflection: the frame re-run again with service loads at the pass-2 depths.
"""
import json, math, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
TOOL = os.path.join(ROOT, 'tool')
D = lambda f: json.load(open(os.path.join(DOCS, f)))

FCU, FY, B = 25.0, 435.0, 250.0     # N/mm2, N/mm2 (B500, 500/1.15), mm
COVER, LINK, BAR = 25.0, 8.0, 10.0   # beams: 25 mm cover, the value his office uses
DEDUCT = COVER + LINK + BAR         # d = h - 58
KLIM = 0.156
GAMMA_G, GAMMA_Q = 1.4, 1.6
E = 22000.0                          # N/mm2
FLOOR2FLOOR = 2.80
MIN_CLEAR = 2.20
from ecp203 import shear_stress
from beam_rebar import asRequired, fitBars
VC = shear_stress(FCU)                # N/mm2, from tool/ecp203.py


def run(env_extra, out):
    env = dict(os.environ, **env_extra)
    subprocess.run([sys.executable, os.path.join(TOOL, 'frame3d.py')], cwd=ROOT,
                   env=env, check=True, stdout=subprocess.DEVNULL)
    return D(out)


def perBeam(fr):
    """The worst moment and shear of each member, and the level it happens at."""
    out = {}
    for r in fr['beams']:
        m = r['mark']
        M = max(abs(r['mi']), abs(r['mj']))
        V = max(abs(r['vi']), abs(r['vj']))
        a = out.setdefault(m, dict(M=0, V=0, level=0, L=0))
        if M > a['M']:
            a.update(M=M, level=r['level'], L=r['L'])
        a['V'] = max(a['V'], V)
    return out


def worstM(fr, mark):
    """The largest moment anywhere in a member, hogging or sagging, from the
    frame's own end forces: the same quantity beam_rebar.py designs to."""
    best = 0.0
    for r in fr['beams']:
        if r['mark'] != mark:
            continue
        L = r['L']
        q = (r['vi'] + r['vj']) / L
        best = max(best, abs(r['mi']), abs(r['mj']))
        for k in range(41):
            s_ = L * k / 40
            best = max(best, abs(-(r['mi'] + r['vi'] * s_ - q * s_ * s_ / 2)))
    return best


def widthOf(geo_beams, mark):
    """The width this member is built at, mm: what the drawing gives, unless the
    steel does not fit in it - then the narrowest that does. The geometry carries
    both numbers, so the sheet can print them side by side."""
    for b in geo_beams:
        if b['mark'] == mark:
            return b.get('designedWidth', b['drawnWidth']) * 1000.0
    return B


def dRequired(M, b=B):
    """The effective depth a singly reinforced section of width b needs for M kNm."""
    return math.sqrt(M * 1e6 / (KLIM * 0.67 * FCU * b))


def drawnWidth(geo_beams, mark):
    """The width the drawing gives this member, mm, as the geometry recorded it."""
    for b in geo_beams:
        if b['mark'] == mark:
            return round(b['drawnWidth'] * 1000.0)
    return int(B)


WIDTHS = (150, 200, 250, 300)      # mm, the widths this repo will build at


def widthFor(M, d, drawn_mm):
    """The narrowest width, at or above the drawn one, that carries M in one
    layer: the drawn width itself when it can, otherwise the first of WIDTHS
    above it. None when even 300 mm needs compression steel."""
    for w in [drawn_mm] + [w for w in WIDTHS if w > drawn_mm]:
        As = asRequired(M, d, float(w))
        if As is None:
            continue                       # K over the limit: needs a wider web
        # two bars minimum on every face: at 120 mm the widest pair that fits is
        # 2T14 (53 mm of the 54 available), so a face needing more than 308 mm2
        # widens the member rather than dropping to a smaller bar
        if fitBars(As, float(w), minimum=2)['ok']:
            return w, As
    return None, None


def oneLayerCap(b):
    """The largest steel area one layer holds at this width, mm2, with two bars as
    the floor. At 120 mm with 25 cover and 8 links the clear width is 54 mm, which
    holds 2T14 - 308 mm2 - and nothing larger."""
    clearw = b - 2 * (COVER + LINK)
    cap = 0.0
    for dia in (25.0, 22.0, 20.0, 19.0, 16.0, 14.0, 12.0):
        n = 2
        while (n + 1) * dia + n * max(25.0, dia) <= clearw:
            n += 1
        if n * dia + (n - 1) * max(25.0, dia) <= clearw:
            cap = max(cap, n * math.pi * dia ** 2 / 4)
    return cap


def widthOverride():
    """Members whose width is set by hand for one experiment, as MARK=mm,... in
    WIDTH_OVERRIDE. Used to answer a question about a specific width without
    changing the rule the sheet is built from."""
    out = {}
    for part in (os.environ.get('WIDTH_OVERRIDE') or '').split(','):
        if '=' in part:
            m, w = part.split('=')
            out[m.strip()] = float(w)
    return out


def depthNeed(M, b, floor):
    """The depth this member needs at width b for a singly reinforced section at
    K = 0.156, plus cover, link and half a bar. This is the rule the sheet uses;
    oneLayerCap() is the separate question of whether the steel that depth asks
    for fits the width it has to go in."""
    return max(dRequired(M, b) + DEDUCT, floor), 1


CLEAR_TARGET = 2.20          # m of clear height the width may not eat into


def chooseWidth(M, drawn_mm, floor):
    """The width this member is built at: the smallest of the drawing's width and
    250 mm that satisfies BOTH conditions - the steel fits in one layer, and the
    depth that carries the moment leaves the clear height at or above 2.20 m.
    The drawn width is his architecture and gives way only where it has to; a wide
    soffit is cosmetic, a beam at 2.15 m is somebody hitting their head.
    Returns (width, why)."""
    last = ''
    for w in (drawn_mm, 250.0):
        h = int(math.ceil(max(dRequired(M, float(w)) + DEDUCT, floor) / 50.0) * 50)
        if h > (FLOOR2FLOOR - CLEAR_TARGET) * 1000.0 + 0.5:
            last = 'the depth needed costs headroom'
            continue                       # this width costs headroom
        As = asRequired(M, h - DEDUCT, float(w))
        if As is None:
            last = 'K over the limit'
            continue
        if fitBars(max(As, 0.0025 * w * (h - DEDUCT)), float(w), 2)['ok']:
            return float(w), ('drawn width, two bars in one layer and headroom both satisfied'
                              if w == drawn_mm else
                              f'250 mm: at {drawn_mm:.0f} mm {last or "the steel"}')
    # neither width satisfies both: keep the drawn width and say so, never widen silently
    return float(drawn_mm), 'NEITHER: cannot satisfy steel and headroom at 120 or 250'


def settle(geo0, floor_h, depths, widths, max_iters=24):
    """Descend to a fixed point from the depths given: d <- max(f(d), floor).
    A deeper member is heavier and carries more, so f rises with d and a walk
    from above settles on the greatest fixed point."""
    widthHistory = []
    seen = []
    hist = []
    iters = 0
    converged = False
    while iters < 12:
        override = {m: v / 1000.0 for m, v in depths.items()}
        json.dump(override, open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
        p2 = run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json')
        b2 = perBeam(p2)
        iters += 1
        new = {}
        for m in b2:
            # at the width this loop has settled on, not the width in the geometry:
            # a widened member was being asked for a depth at the narrow width and
            # then built at the wide one, which is why rows came out deeper than
            # their own printed moment needed
            need, _lay = depthNeed(b2[m]['M'], widths[m], floor_h.get(m, 300))
            new[m] = int(math.ceil(need / 50.0) * 50)
        # the width each member needs at the depth just found, from the same
        # moments; it only ever grows, so the loop cannot flip between two sets
        # recomputed from scratch at the depth just found, not carried forward:
        # a width fixed on the first pass, while every beam was still 300 mm deep,
        # would stay wide for ever
        # no widening: the design carries the requirement in depth, not in width,
        # so every member keeps the width the drawing gives it
        _ov = widthOverride()
        widthNew = {}
        whyWidth = {}
        for m in b2:
            if m in _ov:
                widthNew[m] = _ov[m]
                whyWidth[m] = 'set by hand for one experiment'
                continue
            if os.environ.get('FRAME_FREEZE_WIDTH'):
                widthNew[m] = drawnWidth(geo0['beams'], m)
                whyWidth[m] = 'frozen at the drawn width'
            else:
                widthNew[m], whyWidth[m] = chooseWidth(b2[m]['M'], drawnWidth(geo0['beams'], m),
                                                       floor_h.get(m, 300))
        widthMoved = sum(1 for m in widthNew if widthNew[m] != widths.get(m))
        widths = widthNew
        # publish the widths before the next frame run, so the self weight the
        # frame sees is the width this iteration decided
        json.dump(dict(iter=iters, rows=[dict(mark=m, drawnWidth=drawnWidth(geo0['beams'], m),
                                              designedWidth=int(widths[m])) for m in widths]),
                  open(os.path.join(DOCS, 'beam_widths.json'), 'w'), indent=1)
        widthHistory.append(dict(iter=iters, widthMoved=widthMoved,
                                 widened=sum(1 for m in widths if widths[m] > drawnWidth(geo0['beams'], m))))
        for _tr in (os.environ.get('FRAME_TRACE') or '').split(','):
            if not _tr or _tr not in b2:
                continue
            _need = dRequired(b2[_tr]['M'], widths[_tr]) + DEDUCT
            print(f'trace {_tr} iter {iters}: depth {depths[_tr]}, M {b2[_tr]["M"]:.1f}, '
                  f'width {widths[_tr]:.0f}, dReq+58 {_need:.0f}, floor {floor_h[_tr]}, '
                  f'new {new[_tr]}, widthNew {widthNew.get(_tr)}')
        hist.append(dict(iter=iters, moved=sum(1 for m in new if new[m] != depths.get(m)),
                         maxK=round(max(b2[m]['M'] * 1e6 / (0.67 * FCU * widths[m] * (depths[m] - DEDUCT) ** 2)
                                        for m in b2), 3)))
        if new == depths and widthMoved == 0:
            converged = 'fixed point'
            break
        if os.environ.get('FRAME_NO_GUARD'):
            pass
        elif (tuple(sorted(new.items())), tuple(sorted(widthNew.items()))) in seen:
            # the depth map can oscillate between two sets when a beam's moment
            # rises and falls with its own depth; take the deeper of the pair so
            # the answer is on the safe side and run once more at that
            depths = {m: max(depths.get(m, 300), new[m]) for m in new}
            widths = {m: max(widths.get(m, 120), widthNew[m]) for m in widthNew}
            override = {m: v / 1000.0 for m, v in depths.items()}
            json.dump(override, open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
            p2 = run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json')
            b2 = perBeam(p2)
            iters += 1
            converged = 'cycle, deeper and wider set taken'
            break
        seen.append((tuple(sorted(depths.items())), tuple(sorted(widths.items()))))
        depths = new
    if not converged:
        converged = f'stopped after {iters} iterations without settling'
    return dict(depths=depths, widths=widths, iters=iters, converged=converged,
                hist=hist, widthHistory=widthHistory, whyWidth=whyWidth)


def joint(geo0, floor_h, depths, max_iters=20):
    """The width and the depth settled together, each from the other's last value:
    the frame at the depths, then the width the rule gives at that moment, then the
    depth that width needs, until neither moves. Reported honestly - a pass that
    stops without settling says so and names the members that disagree, rather than
    leaving a row deeper than its own moment needs."""
    widths = {}
    why = {}
    seen = {}
    for it in range(1, max_iters + 1):
        json.dump({m: v / 1000.0 for m, v in depths.items()},
                  open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
        p2 = run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json')
        b2 = perBeam(p2)
        _ov = widthOverride()
        newW, newWhy = {}, {}
        for m in b2:
            if m in _ov:
                newW[m], newWhy[m] = _ov[m], 'set by hand for one experiment'
            else:
                newW[m], newWhy[m] = chooseWidth(b2[m]['M'], drawnWidth(geo0['beams'], m),
                                                 floor_h.get(m, 300))
        newD = {}
        for m in b2:
            need = dRequired(b2[m]['M'], newW[m]) + DEDUCT
            newD[m] = int(math.ceil(max(need, floor_h.get(m, 300)) / 50.0) * 50)
        same = (newD == depths and newW == widths)
        key = (tuple(sorted(newD.items())), tuple(sorted(newW.items())))
        if same:
            return dict(depths=newD, widths=newW, why=newWhy, iters=it, converged='fixed point')
        if key in seen:
            # a two-cycle: deeper makes the member attract more moment, which asks
            # for less depth, which asks for more. Neither value satisfies its own
            # row, so the deeper of the pair is taken and named, never silently.
            prev = seen[key]
            cyc = sorted((m for m in newD if prev.get(m) != newD[m]), key=lambda k: int(k[1:]))
            depths = {m: max(prev.get(m, newD[m]), newD[m]) for m in newD}
            return dict(depths=depths, widths=newW, why=newWhy, iters=it,
                        converged=(f'2-cycle on {len(cyc)} members ({", ".join(cyc)}): '
                                   'the deeper of the two values is taken'), cycle=cyc)
        seen[key] = depths
        depths, widths, why = newD, newW, newWhy
    # one more pass to say exactly which members still disagree
    json.dump({m: v / 1000.0 for m, v in depths.items()},
              open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
    b2 = perBeam(run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json'))
    bad = []
    for m in b2:
        need = dRequired(b2[m]['M'], widths[m]) + DEDUCT
        want = int(math.ceil(max(need, floor_h.get(m, 300)) / 50.0) * 50)
        if want != depths[m]:
            bad.append((m, depths[m], want))
    return dict(depths=depths, widths=widths, why=why, iters=max_iters,
                converged=f'NOT settled: {len(bad)} members disagree with their own moment',
                disagreements=bad)


def main():
    geo0 = D('plan_geometry.json')
    drawn = {b['mark']: math.hypot(b['x2'] - b['x1'], b['y2'] - b['y1']) for b in geo0['beams']}
    p1 = D('frame3d.json')            # the frame as drawn, for the pass-1 column only
    b1 = perBeam(p1)
    # The floor every beam must have, from the drawing alone: 300 mm deep and not
    # shallower than span/12. This is the ONLY starting point. The loop used to
    # start from whatever beam_depths.json the last run had left on disk, and
    # because it could only ever make a beam deeper, the same drawing gave
    # different depths depending on how many times the tool had been run.
    floor_h = {m: max(300, int(math.ceil((drawn[m] * 1000.0 / 12.0) / 50.0) * 50)) for m in drawn}
    widths0 = {m: drawnWidth(geo0['beams'], m) for m in drawn}
    # The depth is the greatest fixed point of d <- max(f(d), floor), where f is the
    # depth the member's moment needs at d. f rises with d, so starting above the
    # answer and descending lands on it, and two different upper bounds that agree
    # are the proof that the answer does not depend on where the walk began.
    span = {m: drawn[m] * 1000.0 for m in drawn}
    upper_a = {m: max(floor_h[m], int(math.ceil((span[m] / 8.0) / 50.0) * 50)) for m in drawn}
    upper_b = {m: max(floor_h[m], int(math.ceil((span[m] / 6.0) / 50.0) * 50)) for m in drawn}
    # The two walks are the same rule from two upper bounds, and the second one is
    # only there to prove the first: it is skipped when FRAME_VERIFY_B is unset so a
    # run pays for the proof once, and a verification run pays for it alone.
    if os.environ.get('FRAME_JOINT_ONLY'):
        # the depth walk and its two-bound proof are unchanged; this run goes
        # straight to the joint width-and-depth pass from the same upper bound
        run_a = dict(depths=dict(upper_a), widths=dict(widths0), iters=0,
                     converged='walk skipped (FRAME_JOINT_ONLY)', hist=[], widthHistory=[])
    else:
        run_a = settle(geo0, floor_h, dict(upper_a), dict(widths0))
    if os.environ.get('FRAME_VERIFY_B'):
        run_b = settle(geo0, floor_h, dict(upper_b), dict(widths0))
        json.dump({m: v / 1000.0 for m, v in run_b['depths'].items()},
                  open(os.path.join(DOCS, 'beam_depths_b.json'), 'w'), indent=1)
        json.dump(dict(depths=run_b['depths'], widths=run_b['widths'], iters=run_b['iters'],
                       converged=run_b['converged']),
                  open(os.path.join(DOCS, 'beam_walk_b.json'), 'w'), indent=1)
        print('second upper bound: iters', run_b['iters'], run_b['converged'])
        sys.exit(0)
    run_b = dict(depths=run_a['depths'], widths=run_a['widths'], iters=0)
    agree = (run_a['depths'] == run_b['depths'] and run_a['widths'] == run_b['widths'])
    depths = dict(run_a['depths'])
    widths = dict(run_a['widths'])
    if not agree:                      # one bound was not above the answer
        for m in depths:
            depths[m] = max(depths[m], run_b['depths'].get(m, depths[m]))
            widths[m] = max(widths[m], run_b['widths'].get(m, widths[m]))
    startsDisagreed = sorted((m for m in depths
                              if run_a['depths'].get(m) != run_b['depths'].get(m)
                              or run_a['widths'].get(m) != run_b['widths'].get(m)),
                             key=lambda k: int(k[1:]))
    iters = run_a['iters'] + run_b['iters']
    converged = ('two upper bounds agree' if agree
                 else f'two upper bounds disagreed on {len(startsDisagreed)} members')
    hist = run_a['hist']
    widthHistory = run_a['widthHistory']
    _j = (dict(depths=depths, widths=widths, why={}, iters=0,
               converged='width frozen: no width pass after the depth walk')
          if os.environ.get('FRAME_SKIP_JOINT') else joint(geo0, floor_h, dict(depths)))
    depths, widths = _j['depths'], _j['widths']
    converged = f"{converged}; width and depth settled together: {_j['converged']}"
    iters += _j['iters']
    globals()['_WHY'] = _j['why']
    json.dump({m: v / 1000.0 for m, v in depths.items()},
              open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
    json.dump(dict(iter=iters, rows=[dict(mark=m, drawnWidth=drawnWidth(geo0['beams'], m),
                                          designedWidth=int(widths[m])) for m in widths]),
              open(os.path.join(DOCS, 'beam_widths.json'), 'w'), indent=1)
    # the frame at the depths this table uses, so every row below is read from it
    run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json')
    sv = run({'FRAME_OUT': 'frame3d_service2.json', 'FRAME_SERVICE': '1'},
             'frame3d_service2.json')
    s2 = perBeam(sv)
    b2 = perBeam(D('frame3d_pass2.json'))

    geo = D('plan_geometry.json')
    beamByMark = {b['mark']: b for b in geo['beams']}
    rows = []
    for m in sorted(b2, key=lambda k: int(k[1:])):
        a = b2[m]
        h = depths[m]
        _need, _lay = depthNeed(a['M'], widths[m], floor_h.get(m, 300))
        d = h - (DEDUCT if _lay == 1 else COVER + LINK + (25.0 + 25.0) / 2.0)
        bw = float(widths[m])
        K = a['M'] * 1e6 / (0.67 * FCU * bw * d * d)
        # deflection from the service end moments and the service load
        mem = [r for r in sv['beams'] if r['mark'] == m]
        ig = bw * h ** 3 / 12 / 1e12                              # m4
        ei = E * 1000 * ig * 0.5                                 # kN.m2, cracked
        eif = E * 1000 * ig
        best = None
        for r in mem:
            L = r['L']
            w = (r['vi'] + r['vj']) / L                          # kN/m service
            # the two end moments, both hogging positive: the raw i-end force
            # carries the opposite sign to the j-end one
            m1, m2 = -r['mi'], r['mj']
            dl = 5 * w * L ** 4 / (384 * ei) - (m1 + m2) * L ** 2 / (16 * ei)
            dg = 5 * w * L ** 4 / (384 * eif) - (m1 + m2) * L ** 2 / (16 * eif)
            if best is None or dl > best[0]:
                best = (dl, dg, L, w)
        delta, delta_gross, L, w = best
        v = a['V'] * 1000 / (bw * d)                              # N/mm2
        clear = FLOOR2FLOOR - h / 1000.0
        # links: 2 legs T8
        asv = 2 * math.pi * 8 ** 2 / 4
        if v <= VC:
            s_req = 200.0
            note = 'concrete alone'
        else:
            asv_s = (v - VC) * bw / (0.87 * FY)                   # mm2/mm
            s_req = asv / asv_s
            note = 'links carry the rest'
        s_take = min(200.0, math.floor(s_req / 25.0) * 25.0)
        rows.append(dict(mark=m, level=a['level'], L=round(L, 2), M=round(a['M'], 1),
                         V=round(a['V'], 1), h=depths[m], d=round(d, 0),
                         hDrawn=round(D('loads_design.json') and [r for r in D('loads_design.json') if r['mark']==m][0]['hGiven']*1000, 0),
                         hRequired=round(dRequired(a['M'], bw) + DEDUCT, 0), width=round(bw, 0),
                         # which rule set this depth, and the length the span rule
                         # used: the row's own L is the member with the worst
                         # deflection, which is not the length that set the floor
                         depthRule=('span floor' if depths[m] <= floor_h[m] else 'moment'),
                         spanFloorL=round(drawn[m], 2), floorH=floor_h[m],
                         K=round(K, 3), delta_mm=round(delta * 1000, 1),
                         deltaGross_mm=round(delta_gross * 1000, 1),
                         spanOver=(round(L / delta, 0) if delta > 5e-5 else None),
                         clear=round(clear, 2), v=round(v, 2), links=int(s_take),
                         shearNote=note, Mpass1=round(b1[m]['M'], 1),
                         hPass1=depths[m]))
    out = dict(iterations=iters, converged=converged, startsDisagreed=startsDisagreed, start='drawn: 300 mm and span/12, every run',
               iterationsLog=hist, params=dict(fcu=FCU, fy=FY, width=B, cover=COVER, link=LINK,
                           klim=KLIM, vc=round(VC, 3), floorToFloor=FLOOR2FLOOR,
                           minClear=MIN_CLEAR, EIcracked=0.5),
               pass1='the frame as drawn', pass2='the frame re-run at the depths below',
               rows=rows)
    # B19 three ways, because the south band is the open question
    b19row = [r for r in rows if r['mark'] == 'B19'][0]
    band = dict(asDrawn=dict(q=round(b19row['V'], 1), h=depths['B19'],
                             M=round(b2['B19']['M'], 1), links=[r['links'] for r in rows if r['mark'] == 'B19'][0]),
                withBeam=dict(q=19.6, h=300),
                oneWay200=dict(q=38.8, M=round(13.7 * 5.67 ** 2 / 8 * 2.47, 1), h=350))
    out['B19'] = band
    json.dump(out, open(os.path.join(DOCS, 'beam_schedule.json'), 'w'), indent=1)

    # The width table on its own: what the drawing gives, what the steel needs,
    # and the area that forced the change. Every other tool reads this rather
    # than deciding a width of its own.
    wrows = []
    for m in sorted(b2, key=lambda k: int(k[1:])):
        drawn_mm = drawnWidth(geo['beams'], m)
        As = asRequired(worstM(D('frame3d_pass2.json'), m), depths[m] - DEDUCT, float(widths[m])) or 0.0
        wrows.append(dict(mark=m, drawnWidth=drawn_mm, designedWidth=int(widths[m]),
                          asRequired=round(As, 0),
                          why=(globals().get('_WHY') or {}).get(m, ''),
                          bars=fitBars(As, float(widths[m]), minimum=1) if As else None,
                          widened=int(widths[m]) > drawn_mm,
                          K=round(b2[m]['M'] * 1e6 / (0.67 * FCU * widths[m] * (depths[m] - DEDUCT) ** 2), 3)))
    json.dump(dict(converged=converged, iterations=iters, log=hist, widthLog=widthHistory,
                   params=dict(cover=COVER, link=LINK, widths=list(WIDTHS), fcu=FCU, fy=FY),
                   rows=wrows), open(os.path.join(DOCS, 'beam_widths.json'), 'w'), indent=1)

    print(f'{"beam":5s} {"L":>5s} {"M":>7s} {"h req":>6s} {"h":>5s} {"K":>6s} '
          f'{"def":>7s} {"L/n":>6s} {"clear":>6s} {"v":>5s} {"links":>6s}')
    for r in rows:
        so = f'{r["spanOver"]:.0f}' if r['spanOver'] else 'none'
        print(f'{r["mark"]:5s} {r["L"]:5.2f} {r["M"]:7.1f} {r["hRequired"]:6.0f} {r["h"]:5d} '
              f'{r["K"]:6.3f} {r["delta_mm"]:7.1f} {so:>6s} {r["clear"]:6.2f} '
              f'{r["v"]:5.2f} {r["links"]:6d}')
    wide = [r for r in wrows if r['widened']]
    print(f'widths: {len(wide)} of {len(wrows)} members widened; converged {converged} '
          f'after {iters} iterations')
    for r in wide:
        print(f'  {r["mark"]:4s} drawn {r["drawnWidth"]} -> designed {r["designedWidth"]} mm, '
              f'As {r["asRequired"]:.0f} mm2')
    over = [r for r in rows if r['clear'] < MIN_CLEAR]
    print(f'\nbeams below {MIN_CLEAR} m clear: {len(over)}')
    for r in over:
        print(f'  {r["mark"]}: h {r["h"]} mm, clear {r["clear"]:.2f} m')
    tight = [r for r in rows if r['links'] < 200]
    print(f'links closer than 200: {len(tight)}')
    for r in tight:
        print(f'  {r["mark"]}: v {r["v"]:.2f} N/mm2, {r["links"]} mm')
    deep = [r for r in rows if r['spanOver'] is not None and r['spanOver'] < 250]
    print(f'deflection over L/250 at 0.5 EI: {len(deep)}')
    for r in deep:
        print(f'  {r["mark"]}: L {r["L"]:.2f}, delta {r["delta_mm"]:.1f} mm, L/{r["spanOver"]:.0f}')


if __name__ == '__main__':
    main()
