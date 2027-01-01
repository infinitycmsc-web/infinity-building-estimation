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
    import hashlib
    sha = hashlib.sha256(open(path, 'rb').read()).hexdigest()
    prov = []
    printed = json.load(open(os.path.join(OUT, 'beam_rebar_printed.json')))
    if printed.get('sha256') != sha:
        prov.append(f'the build record is for a different file: it says {printed.get("sha256")[:12]}, '
                    f'this file is {sha[:12]}')
    rside = os.path.join(OUT, 'dxf_p2.png.json')
    if os.path.exists(rside):
        r = json.load(open(rside))
        if r.get('sha256') != sha:
            prov.append(f'the render is of a different file: it says {r.get("sha256","")[:12]}, '
                        f'this file is {sha[:12]}')
    else:
        prov.append('no render record beside dxf_p2.png: the render has not been checked against this file')
    doc = ezdxf.readfile(path)
    msp = doc.modelspace()
    rows = D('beam_rebar.json')
    rows = rows if isinstance(rows, list) else rows['rows']
    sched = {r['mark']: r for r in rows}
    # the schedule the design settled on, kept as its own file: the row this sheet
    # prints has to agree with it on the width, or two files are carrying two widths
    schedfile = {r['mark']: r for r in D('beam_schedule.json')['rows']}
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

    # the width, read back from the drawing three ways, and a fit test on every row.
    # The table and the plan are two different drawings of the same number, and the
    # build that produced the 6:40 file printed one member's width in every row: a
    # check that never looks at the width cannot see that.
    width = []
    linkspan = {}
    for e in msp:
        if e.dxftype() != 'LINE' or not e.has_xdata('INFINITY'):
            continue
        vals = [v.value for v in e.get_xdata('INFINITY')]
        if vals[1] != 'link':
            continue
        a, b = e.dxf.start, e.dxf.end
        linkspan.setdefault(vals[0], []).append(math.hypot(b.x - a.x, b.y - a.y) + 2 * COVER)
    for m, r in sorted(sched.items(), key=lambda kv: int(kv[0][1:])):
        want = float(r['b']) / 1000.0
        if abs(float(schedfile[m]['width']) - float(r['b'])) > 1:
            width.append(f'{m}: the sheet row says b = {r["b"]} mm, beam_schedule.json says '
                         f'{schedfile[m]["width"]:.0f} mm')
        spans = linkspan.get(m, [])
        if not spans:
            width.append(f'{m}: no link drawn across the width, cannot measure it')
            continue
        for s in spans:
            if abs(s - want) > 0.001:
                width.append(f'{m}: drawn {s*1000:.0f} mm across, schedule says {want*1000:.0f} mm')
                break

    # the table's own b column, out of the DXF text, not out of the program that wrote it
    tab = []
    for e in msp:
        if e.dxftype() == 'TEXT' and e.dxf.layer == 'INF-SCHEDULE':
            p = e.dxf.insert
            tab.append((round(p.y, 3), round(p.x, 3), e.dxf.text.strip()))
    head = [t for t in tab if t[2] == 'b mm']
    if not head:
        width.append('the schedule table has no b mm column header')
    else:
        bx = head[0][1]
        rowsy = sorted({y for y, x, t in tab if t.startswith('B') and t[1:].isdigit()}, reverse=True)
        seen = 0
        for y in rowsy:
            mark = [t for yy, x, t in tab if yy == y and t.startswith('B') and t[1:].isdigit()][0]
            cell = [t for yy, x, t in tab if yy == y and abs(x - bx) < 0.05]
            if not cell:
                width.append(f'{mark}: the table row has no value in the b mm column')
                continue
            seen += 1
            want = int(round(float(sched[mark]['b'])))
            if cell[0] != str(want):
                width.append(f'{mark}: the table prints b = {cell[0]} mm, the schedule says {want} mm')
        if seen != len(sched):
            width.append(f'the table has {seen} rows, the schedule has {len(sched)}')

    # the sections: their labels, and the width of the concrete actually drawn
    seclab = []
    for e in msp:
        if e.dxftype() != 'TEXT' or e.dxf.layer != 'INF-BEAM-TEXT':
            continue
        t = e.dxf.text.strip()
        if 'x' in t and t.split()[0].startswith('B'):
            mk = t.split()[0]
            try:
                wlab = int(t.split()[1].split('x')[0])
            except (IndexError, ValueError):
                continue
            if mk in sched:
                seclab.append((mk, wlab))
    for mk, wlab in seclab:
        want = int(round(float(sched[mk]['b'])))
        if wlab != want:
            width.append(f'{mk}: the section label says {wlab} mm, the schedule says {want} mm')
    seclines = []
    for e in msp:
        if e.dxftype() == 'LINE' and e.dxf.layer == 'INF-SECTION':
            a, b = e.dxf.start, e.dxf.end
            if abs(a.y - b.y) < 1e-9:
                seclines.append(round(math.hypot(b.x - a.x, b.y - a.y) * 1000))
    print('width problems:', len(width))
    for x in width[:12]:
        print('  ', x)

    fit = []
    for m, r in sorted(sched.items(), key=lambda kv: int(kv[0][1:])):
        b = float(r['b'])
        clear = b - 2 * (COVER + LINK) * 1000
        for face in ('topI', 'topJ', 'bot'):
            n, dia = parse(r[face])
            need = n * dia + (n - 1) * max(25.0, float(dia))
            if n < 2:
                fit.append(f'{m} {face}: {r[face]} is one bar - every face carries two')
            if need > clear + 1e-6:
                fit.append(f'{m} {face}: {r[face]} needs {need:.0f} mm of clear width, '
                           f'b = {b:.0f} mm leaves {clear:.0f} mm')
    print('fit problems:', len(fit))
    for x in fit[:12]:
        print('  ', x)

    # the schedule as a design, not just as a table the drawing agrees with: every
    # face carries steel, every face is at or above the minimum, and nothing is zero
    design = []
    for m, r in sorted(sched.items(), key=lambda kv: int(kv[0][1:])):
        g = geo[m]
        b = float(r.get('b') or 0)
        d = float(r['d'])
        mn = 0.0025 * b * d
        for side, label, provided in (('top left', r['topI'], r['asTopI']),
                                  ('top right', r['topJ'], r['asTopJ']),
                                  ('bottom', r['bot'], r['asBot'])):
            n, dia = parse(label) if 'T' in label and not label.startswith('0T') else (0, 0)
            if n == 0:
                design.append(f'{m} {side}: NO BARS ({label})')
            elif provided < mn - 1:
                design.append(f'{m} {side}: {label} = {provided:.0f} mm2 below the minimum {mn:.0f} mm2')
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
    print('provenance problems:', len(prov))
    for x in prov:
        print('  ', x)
    problems = problems + width + fit + prov
    json.dump(dict(problems=problems, width=width, fit=fit, design=design, entities=types,
                   members=len(drawn), sectionWidths=seclines),
              open(os.path.join(OUT, 'dxf_check.json'), 'w'), indent=1)
    return 1 if problems or bad or design or width or fit or prov else 0


if __name__ == '__main__':
    sys.exit(main())
