# -*- coding: utf-8 -*-
"""Read the drawn DXF back and check it against the schedule, member by member.

Not by eye and not against the program that wrote it: every bar in the file carries
its own record, and this compares that record with the row the sheet prints. A
mismatch between the drawing and the table is worse than either one alone.
"""
import json, math, os, sys
import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))
COVER, LINK = 0.025, 0.008


def parse(label):
    n, dia = label.split('T')
    return int(n), int(float(dia))


def curtailment(L, dia):
    return 0.10 * L, max(12 * dia / 1000.0, 0.25)


def main():
    path = os.path.join(OUT, 'beam_rebar.dxf')
    doc = ezdxf.readfile(path)
    msp = doc.modelspace()
    rows = D('beam_rebar.json')
    rows = rows if isinstance(rows, list) else rows['rows']
    sched = {r['mark']: r for r in rows}
    geo = {b['mark']: b for b in D('plan_geometry.json')['beams']}

    drawn = {}
    for e in msp:
        if e.dxftype() != 'LINE' or not e.has_xdata('INFINITY'):
            continue
        d = e.get_xdata('INFINITY')
        vals = [v.value for v in d]
        mark, role = vals[0], vals[1]
        if role == 'link':
            drawn.setdefault(mark, dict(links=0, top={}, bottom=[], dia={}))['links'] += 1
            continue
        rec = drawn.setdefault(mark, dict(links=0, top={}, bottom=[], dia={}))
        if role == 'top':
            dia, length, side = vals[2], vals[3], vals[4]
            rec['top'].setdefault(side, []).append((dia, round(length, 3)))
        elif role == 'bottom':
            dia, length = vals[2], vals[3]
            rec['bottom'].append((dia, round(length, 3)))

    problems = []
    for m, r in sorted(sched.items(), key=lambda kv: int(kv[0][1:])):
        g = geo[m]
        L = math.hypot(g['x2'] - g['x1'], g['y2'] - g['y1'])
        rec = drawn.get(m)
        if rec is None:
            problems.append(f'{m}: nothing drawn for this member')
            continue
        for side, label in (('left', r['topI']), ('right', r['topJ'])):
            n, dia = parse(label)
            got = rec['top'].get(side, [])
            dcur = round(curtailment(L, dia)[0], 3)
            if len(got) != n:
                problems.append(f'{m} {side}: schedule says {n}xT{dia}, drawing has {len(got)} bars')
            for gd, gl in got:
                if int(gd) != dia:
                    problems.append(f'{m} {side}: schedule says T{dia}, drawn bar is T{int(gd)}')
                if abs(gl - dcur) > 0.002:
                    problems.append(f'{m} {side}: curtailment drawn {gl} m, schedule {dcur} m')
        n, dia = parse(r['bot'])
        _, e = curtailment(L, dia)
        want = round(L + 2 * e, 3)
        if len(rec['bottom']) != n:
            problems.append(f'{m} bottom: schedule says {n}xT{dia}, drawing has {len(rec["bottom"])} bars')
        for gd, gl in rec['bottom']:
            if int(gd) != dia:
                problems.append(f'{m} bottom: schedule says T{dia}, drawn bar is T{int(gd)}')
            if abs(gl - want) > 0.002:
                problems.append(f'{m} bottom: length drawn {gl} m, schedule {want} m')
        s = float(r['links']) / 1000.0
        want_links = int(math.ceil((L - s / 2.0) / s))
        if abs(rec['links'] - want_links) > 1:
            problems.append(f'{m} links: drawn {rec["links"]}, expected about {want_links} at {r["links"]} mm over {L:.2f} m')

    # the schedule as a design, not just as a table the drawing agrees with: every
    # face carries steel, every face is at or above the minimum, and nothing is zero
    design = []
    for m, r in sorted(sched.items(), key=lambda kv: int(kv[0][1:])):
        g = geo[m]
        b = float(r.get('width') or 0)
        d = float(r['d'])
        mn = 0.0025 * b * d
        for side, label, prov in (('top left', r['topI'], r['asTopI']),
                                  ('top right', r['topJ'], r['asTopJ']),
                                  ('bottom', r['bot'], r['asBot'])):
            n, dia = parse(label) if 'T' in label and not label.startswith('0T') else (0, 0)
            if n == 0:
                design.append(f'{m} {side}: NO BARS ({label})')
            elif prov < mn - 1:
                design.append(f'{m} {side}: {label} = {prov:.0f} mm2 below the minimum {mn:.0f} mm2')
        if r.get('overK'):
            design.append(f'{m}: over K on {", ".join(r["overK"])} - minimum steel placed, section needs more depth or compression steel')
    print('design problems:', len(design))
    for x in design[:12]:
        print('  ', x)

    # the file itself: what a CAD program would refuse
    types = {}
    for e in msp:
        types[e.dxftype()] = types.get(e.dxftype(), 0) + 1
    bad = [t for t in types if t not in ('LINE', 'TEXT', 'CIRCLE', 'LWPOLYLINE', 'POINT')]
    fonts = sorted({e.dxf.style for e in msp if e.dxftype() == 'TEXT'})
    print('entities:', types)
    print('layers:', sorted(l.dxf.name for l in doc.layers))
    print('text styles used:', fonts, '(STYLE table has', len(list(doc.styles)), ')')
    if bad:
        print('UNSUPPORTED ENTITY TYPES:', bad)
    print('members drawn:', len(drawn), 'of', len(sched))
    print('problems:', len(problems))
    for p in problems[:20]:
        print('  ', p)
    json.dump(dict(problems=problems, design=design, entities=types, members=len(drawn)),
              open(os.path.join(OUT, 'dxf_check.json'), 'w'), indent=1)
    return 1 if problems or bad or design else 0


if __name__ == '__main__':
    sys.exit(main())
