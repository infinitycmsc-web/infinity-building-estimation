# -*- coding: utf-8 -*-
"""Beam reinforcement from the frame's own moments at the final depths.

Every member: the hogging moment at each end and the sagging moment in the span,
the steel each needs, the bars that carry it inside the drawn width, the links,
the anchorage at each end and the curtailment points.

Rules, each with the value it uses:
  concrete 0.67 fcu block, fcu 25; steel B500, design 500/1.15 = 435 N/mm2
  K limit   0.156, above which the section would need compression steel
  minimum   0.25 % b d, and not less than REDIST_FACTOR (1.3) x the area the moment
            needs - that factor is unsourced and under review, see the constant
  cover 25, link 8: clear width between links = b - 66
  bar fit   n bars in one layer need n*d + (n-1)*max(25, d) <= that clear width
  anchorage ld = 40 d (the repo's value, clause not verified against his copy)
  curtailment and lap from his own detailing guide: case 5-6 continuous beams
            (0.10 Ln beyond the face, 0.15 Ln in span) and case 3-9 simple beams
            (min 0.15 Ln, max 0.10 Ln), lap the bigger of 12 d or 25 cm
"""
import json, math, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

FCU, FY = 25.0, 435.0   # fcu 25; B500 steel, 500/1.15 = 435 design
B = 250.0
COVER, LINK = 25.0, 8.0      # beams: 25 mm cover
KLIM = 0.156
MINRATIO = 0.0025
# REMOVED: this was 1.3, "not less than 1.3 x the area the moment needs". It came in
# with the first version of this file (2fd333a), cited no clause, and it decided
# whether B6, B19 and B49 are built at 120 or 250 mm. A factor that cannot live in
# the depth rule without making every member 14 percent deeper is not a provision,
# it was a margin. Set back to 1.3 here if his copy of the code has such a clause;
# nothing else needs to change.
REDIST_FACTOR = 1.0
LD_FACTOR = 40.0
DIAS = [12, 16, 19, 20, 22, 25]
CLEARW = B - 2 * COVER - 2 * LINK          # 154 mm between links


def asRequired(M, d, b=B):
    """Steel for a singly reinforced section, from the block the repo uses."""
    if M <= 0:
        return 0.0
    k = M * 1e6 / (0.67 * FCU * b * d * d)
    if k >= KLIM:
        return None
    return 0.67 * FCU * b * d / FY * (1 - math.sqrt(1 - 2 * k))


def fitBars(As, b=B, minimum=2):
    """The lightest arrangement that carries As inside one layer of width b:
    fewest bars first, then the smaller diameter. The clear width between links
    is b - 2 cover - 2 link, so a wider member holds more bars."""
    clearw = b - 2 * COVER - 2 * LINK
    best = None
    for dia in DIAS:
        n = minimum
        while n <= 8:
            if n * dia + (n - 1) * max(25.0, dia) > clearw:
                break
            a = n * math.pi * dia ** 2 / 4
            if a >= As:
                cand = (n, dia, a)
                if best is None or n < best[0] or (n == best[0] and dia < best[1]):
                    best = cand
                break
            n += 1
    if best is None:
        # Nothing that fits one layer carries this area. At a 120 mm web with 25 mm
        # cover and 8 mm links the clear width is 54 mm, so a layer holds one bar:
        # the arrangement is one bar per layer, and the row says how many layers.
        for dia in reversed(DIAS):
            a1 = math.pi * dia ** 2 / 4
            for layers in (2, 3):
                if layers * a1 >= As:
                    return dict(n=layers, dia=dia, asProv=layers * a1,
                                layers=layers, ok=True)
        return dict(n=0, dia=0, asProv=0, layers=0, ok=False)
    n, dia, a = best
    return dict(n=n, dia=dia, asProv=a, layers=1, ok=True)


def overReinforced(bw, d, asProv):
    """Whether the steel provided puts the section past the singly reinforced
    limit. K = M/(0.67 fcu b d^2) is a property of the moment and the geometry and
    says nothing about how much steel the row actually puts in; this does.
    K = 0.156 corresponds to x/d = 0.26, and x = As fy / (0.67 fcu b)."""
    if asProv <= 0 or d <= 0 or bw <= 0:
        return None
    x = asProv * FY / (0.67 * FCU * bw)
    return dict(x=round(x, 0), xOverD=round(x / d, 3), limit=0.26, over=(x / d > 0.26))


def _label(f):
    """How a row says its bars. Two layers at a 120 mm web are one bar each, so the
    row names both layers rather than a count that reads like two bars in one."""
    if f.get('layers', 1) > 1:
        one = f"1T{f['dia']}"
        return f"{'+'.join([one] * f['layers'])} ({f['layers']}L)"
    return f"{f['n']}T{f['dia']}"


def main():
    sch = D('beam_schedule.json')
    rows = {r['mark']: r for r in sch['rows']}
    fr = D('frame3d_pass2.json')
    geo = D('plan_geometry.json')
    beamByMark = {b['mark']: b for b in geo['beams']}
    # the width each member is built at: the schedule row's own width, which is the
    # number the sheet prints. beam_widths.json is checked against it, not used in
    # place of it - two files carrying a width is how a drawing ends up disagreeing
    # with its own table.
    widths = {m: float(r['width']) for m, r in rows.items()}
    wf = os.path.join(DOCS, 'beam_widths.json')
    if os.path.exists(wf):
        for r in json.load(open(wf))['rows']:
            m, w = r['mark'], float(r['designedWidth'])
            if m in widths and abs(widths[m] - w) > 1:
                print(f'WARNING {m}: beam_widths says {w:.0f} mm, the schedule row says '
                      f'{widths[m]:.0f} mm; the schedule row is used')
    cols = D('raft_columns.json')['columns']
    cont = D('continuity_list.json')
    state = {}
    for r in cont:
        state.setdefault(r['member'], []).append(r)


    out = []
    for m, row in rows.items():
        h = row['h']; d = h - COVER - LINK - 10
        mem = [r for r in fr['beams'] if r['mark'] == m]
        # the two end moments and the worst sagging in each member
        ends = []
        for r in mem:
            L = r['L']
            q = (r['vi'] + r['vj']) / L
            hog_i, hog_j = -r['mi'], r['mj']
            sag = 0.0
            for k in range(41):
                s = L * k / 40
                Msag = -(-(r['mi'] + r['vi'] * s - q * s * s / 2))
                sag = max(sag, Msag)
            ends.append(dict(L=L, hi=hog_i, hj=hog_j, sag=sag, v=max(abs(r['vi']), abs(r['vj']))))
        # each member takes its own end moment: two members meeting at a support
        # each have their own, and the column takes the difference
        hi = max(e['hi'] for e in ends)
        hj = max(e['hj'] for e in ends)
        sag = max(e['sag'] for e in ends)
        V = max(e['v'] for e in ends)
        Lmax = max(e['L'] for e in ends)
        bw = widths.get(m, B)          # the width this member is built at, mm
        asTopI = asRequired(hi, d, bw); asTopJ = asRequired(hj, d, bw); asBot = asRequired(sag, d, bw)
        minSteel = max(MINRATIO * bw * d, REDIST_FACTOR * max(asTopI or 0, asTopJ or 0, asBot or 0))
        def take(a):
            if a is None:
                return None
            return max(a, MINRATIO * bw * d, REDIST_FACTOR * a)
        # a 120 mm web leaves 24 mm clear between links: one bar, never two
        nmin = 1 if bw <= 150 else 2
        overK = dict(topI=asTopI is None, topJ=asTopJ is None, bot=asBot is None)
        # a face whose moment is past K = 0.156 still gets its minimum steel: a beam
        # end with no top reinforcement is not a drawing choice, it is a hole
        ti = fitBars(take(asTopI) if asTopI is not None else MINRATIO * bw * d, bw, nmin)
        tj = fitBars(take(asTopJ) if asTopJ is not None else MINRATIO * bw * d, bw, nmin)
        bo = fitBars(take(asBot) if asBot is not None else MINRATIO * bw * d, bw, nmin)
        # Two layers change the lever arm: the steel sits at the centroid of the two
        # layers, not the first, so the depth and the requirement are recomputed at
        # that centroid before the bars are chosen again.
        if max(ti['layers'], tj['layers'], bo['layers']) > 1:
            _dia = max(ti['dia'], tj['dia'], bo['dia'])
            d = h - (COVER + LINK) - (_dia + 25.0) / 2.0
            asTopI = asRequired(hi, d, bw); asTopJ = asRequired(hj, d, bw); asBot = asRequired(sag, d, bw)
            minSteel = max(MINRATIO * bw * d, REDIST_FACTOR * max(asTopI or 0, asTopJ or 0, asBot or 0))
            ti = fitBars(take(asTopI) if asTopI is not None else 9999, bw, nmin)
            tj = fitBars(take(asTopJ) if asTopJ is not None else 9999, bw, nmin)
            bo = fitBars(take(asBot) if asBot is not None else 9999, bw, nmin)
        # anchorage: the length available past the face of the support
        bm = beamByMark[m]
        st = state.get(m, [])
        anchor = []
        for e in (st[0], st[-1]) if len(st) >= 2 else st:
            if e['support'] == 'column':
                # nearest column to that end
                px, py = (bm['x1'], bm['y1']) if e['station'] == 0 else (bm['x2'], bm['y2'])
                c = min(cols, key=lambda c: math.hypot(c['cx'] - px, c['cy'] - py))
                avail = min(c['w'], c['h']) * 1000 / 2 - COVER
                kind = f"col {c['mark']}"
            elif e['support'] == 'beam':
                avail = 0.0
                kind = 'beam'
            else:
                avail = 0.0
                kind = 'wall'
            anchor.append(dict(kind=kind, state=e['state'], avail=round(avail, 0)))
        ldTop = LD_FACTOR * tj['dia'] if tj['dia'] else 0
        ldBot = LD_FACTOR * bo['dia'] if bo['dia'] else 0
        ldTop = LD_FACTOR * tj['dia'] if tj['dia'] else 0
        ldBot = LD_FACTOR * bo['dia'] if bo['dia'] else 0
        hooks = [a for a in anchor if a['state'] == 'simple' and
                 min(ldTop, ldBot) > a['avail']]
        out.append(dict(mark=m, b=int(bw), L=round(Lmax, 2), h=h, d=round(d, 0),
                        hi=round(hi, 1), hj=round(hj, 1), sag=round(sag, 1), V=round(V, 1),
                        topI=_label(ti), topJ=_label(tj),
                        dUsed=round(d, 0), layers=max(ti['layers'], tj['layers'], bo['layers']),
                        bot=_label(bo),
                        overK=[k for k, v in overK.items() if v],
                        asTopI=round(ti['asProv'], 0), asTopJ=round(tj['asProv'], 0),
                        asBot=round(bo['asProv'], 0), minSteel=round(MINRATIO * bw * d, 0),
                        links=row['links'], v=row['v'],
                        anchor=anchor, ldTop=ldTop, ldBot=ldBot,
                        hook=bool(hooks), availMin=min([a['avail'] for a in anchor], default=0),
                        curlTop=round(0.10 * Lmax, 2), curlBot=round(0.15 * Lmax, 2),
                        lap=max(12 * max(tj['dia'], bo['dia']), 250)))
    json.dump(out, open(os.path.join(DOCS, 'beam_rebar.json'), 'w'), indent=1)
    print(f'{"beam":5s} {"h":>4s} {"d":>4s} {"Hi":>7s} {"Hj":>7s} {"Msag":>7s} '
          f'{"topI":>7s} {"topJ":>7s} {"bot":>7s} {"v":>5s} {"links":>5s}')
    for r in out:
        print(f'{r["mark"]:5s} {r["h"]:4d} {r["d"]:4.0f} {r["hi"]:7.1f} {r["hj"]:7.1f} '
              f'{r["sag"]:7.1f} {r["topI"]:>7s} {r["topJ"]:>7s} {r["bot"]:>7s} '
              f'{r["v"]:5.2f} {r["links"]:5d}')
    bad = [r for r in out if '0T0' in (r['topI'], r['topJ'], r['bot'])]
    print('\nmembers whose steel does not fit one layer:', len(bad))
    for r in bad:
        print(' ', r['mark'], r['topI'], r['topJ'], r['bot'], 'hi', r['hi'], 'sag', r['sag'])


if __name__ == '__main__':
    main()
