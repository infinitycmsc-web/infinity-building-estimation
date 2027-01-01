# -*- coding: utf-8 -*-
"""Beam depths and shear from the frame's own moments, all at 250 mm wide.

Pass 1: the frame as drawn. From its moments, the depth each member needs at
250 mm wide for a singly reinforced section. The depth taken is that rounded up
to 50 mm.
Pass 2: the frame re-run with those depths, because a deeper beam is stiffer and
the moments move. The table is built from pass 2.
Deflection: the frame re-run again with service loads at the pass-2 depths.
"""
import json, math, os, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
TOOL = os.path.join(ROOT, 'tool')
D = lambda f: json.load(open(os.path.join(DOCS, f)))

FCU, FY, B = 25.0, 350.0, 250.0     # N/mm2, N/mm2, mm
COVER, LINK, BAR = 40.0, 8.0, 10.0
DEDUCT = COVER + LINK + BAR         # d = h - 58
KLIM = 0.156
GAMMA_G, GAMMA_Q = 1.4, 1.6
E = 22000.0                          # N/mm2
FLOOR2FLOOR = 2.80
MIN_CLEAR = 2.20
from ecp203 import shear_stress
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


def dRequired(M):
    """The effective depth a singly reinforced 250 mm section needs for M kNm."""
    return math.sqrt(M * 1e6 / (KLIM * 0.67 * FCU * B))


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
    depths = dict(floor_h)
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
            need = max(dRequired(b2[m]['M']) + DEDUCT, floor_h.get(m, 300))
            new[m] = int(math.ceil(need / 50.0) * 50)
        hist.append(dict(iter=iters, moved=sum(1 for m in new if new[m] != depths.get(m)),
                         maxK=round(max(b2[m]['M'] * 1e6 / (0.67 * FCU * B * (depths[m] - DEDUCT) ** 2)
                                        for m in b2), 3)))
        if new == depths:
            converged = 'fixed point'
            break
        if new in seen:
            # the depth map can oscillate between two sets when a beam's moment
            # rises and falls with its own depth; take the deeper of the pair so
            # the answer is on the safe side and run once more at that
            depths = {m: max(depths.get(m, 300), new[m]) for m in new}
            override = {m: v / 1000.0 for m, v in depths.items()}
            json.dump(override, open(os.path.join(DOCS, 'beam_depths.json'), 'w'), indent=1)
            p2 = run({'FRAME_OUT': 'frame3d_pass2.json'}, 'frame3d_pass2.json')
            b2 = perBeam(p2)
            iters += 1
            converged = 'cycle, deeper set taken'
            break
        seen.append(dict(depths))
        depths = new
    if not converged:
        converged = f'stopped after {iters} iterations without settling'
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
        d = h - DEDUCT
        K = a['M'] * 1e6 / (0.67 * FCU * B * d * d)
        # deflection from the service end moments and the service load
        mem = [r for r in sv['beams'] if r['mark'] == m]
        ig = B * h ** 3 / 12 / 1e12                              # m4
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
        v = a['V'] * 1000 / (B * d)                              # N/mm2
        clear = FLOOR2FLOOR - h / 1000.0
        # links: 2 legs T8
        asv = 2 * math.pi * 8 ** 2 / 4
        if v <= VC:
            s_req = 200.0
            note = 'concrete alone'
        else:
            asv_s = (v - VC) * B / (0.87 * FY)                   # mm2/mm
            s_req = asv / asv_s
            note = 'links carry the rest'
        s_take = min(200.0, math.floor(s_req / 25.0) * 25.0)
        rows.append(dict(mark=m, level=a['level'], L=round(L, 2), M=round(a['M'], 1),
                         V=round(a['V'], 1), h=depths[m], d=round(d, 0),
                         hDrawn=round(D('loads_design.json') and [r for r in D('loads_design.json') if r['mark']==m][0]['hGiven']*1000, 0),
                         hRequired=round(dRequired(a['M']) + DEDUCT, 0),
                         K=round(K, 3), delta_mm=round(delta * 1000, 1),
                         deltaGross_mm=round(delta_gross * 1000, 1),
                         spanOver=(round(L / delta, 0) if delta > 5e-5 else None),
                         clear=round(clear, 2), v=round(v, 2), links=int(s_take),
                         shearNote=note, Mpass1=round(b1[m]['M'], 1),
                         hPass1=depths[m]))
    out = dict(iterations=iters, converged=converged, start='drawn: 300 mm and span/12, every run',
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

    print(f'{"beam":5s} {"L":>5s} {"M":>7s} {"h req":>6s} {"h":>5s} {"K":>6s} '
          f'{"def":>7s} {"L/n":>6s} {"clear":>6s} {"v":>5s} {"links":>6s}')
    for r in rows:
        so = f'{r["spanOver"]:.0f}' if r['spanOver'] else 'none'
        print(f'{r["mark"]:5s} {r["L"]:5.2f} {r["M"]:7.1f} {r["hRequired"]:6.0f} {r["h"]:5d} '
              f'{r["K"]:6.3f} {r["delta_mm"]:7.1f} {so:>6s} {r["clear"]:6.2f} '
              f'{r["v"]:5.2f} {r["links"]:6d}')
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
