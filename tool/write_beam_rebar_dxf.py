# -*- coding: utf-8 -*-
"""The beam reinforcement as geometry in a DXF: every member's top bars at their
curtailment extents, its bottom bars full length with their anchorage, its links at
their spacing, a section for each beam type, and the schedule as a table in the same
file - on layers that can be turned on and off.

Nothing here decides anything. Every count, diameter, spacing and length is read
from beam_rebar.json, which is the row the sheet prints, so the drawing and the
table cannot disagree unless this file is wrong about which number is which.
"""
import json, math, os
import ezdxf
from ezdxf.enums import TextEntityAlignment

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

COVER, LINK = 0.025, 0.008          # m, the same 25 and 8 the bar fit uses
TOP, BOT, LINKS = 'INF-BEAM-TOP', 'INF-BEAM-BOTTOM', 'INF-BEAM-LINKS'
OUTLINE, TEXT = 'INF-BEAM-OUTLINE', 'INF-BEAM-TEXT'
SEC, SCHED, NOTE = 'INF-SECTION', 'INF-SCHEDULE', 'INF-NOTES'
SLAB, FLOOR, COL = 'INF-SLAB', 'INF-OUTLINE', 'INF-COLUMN'

# the context layers come first in the list and are drawn before the beams, so the
# steel reads as the subject and the floor reads as the setting
LAYERS = [(SLAB, 9), (FLOOR, 9), (COL, 9), (TOP, 1), (BOT, 3), (LINKS, 2),
          (OUTLINE, 8), (TEXT, 7), (SEC, 4), (SCHED, 7), (NOTE, 7)]


def source_dxf():
    """His drawing, for the two layers plan_geometry.json does not carry: the
    openings and the walls. Read only, nothing is regenerated from it."""
    p = os.environ.get('PLAN_SRC') or ''
    if p and os.path.exists(p):
        return p
    for cand in (os.path.join(ROOT, 'fixtures'), '/workspace/fixtures',
                 os.path.join(os.path.dirname(ROOT), 'fixtures')):
        if os.path.isdir(cand):
            fs = sorted(f for f in os.listdir(cand) if f.lower().endswith('.dxf'))
            if fs:
                return os.path.join(cand, fs[0])
    return None


def read_context():
    """The openings and the walls, as he drew them."""
    voids, walls = [], []
    p = source_dxf()
    if not p:
        return voids, walls, None
    import ezdxf as _ez
    d = _ez.readfile(p)
    for e in d.modelspace():
        lay = e.dxf.layer
        if lay == '0voids' and e.dxftype() == 'LWPOLYLINE':
            pts = [(q[0], q[1]) for q in e.get_points()]
            if len(pts) >= 3:
                voids.append(pts)
        elif lay == '0wall' and e.dxftype() == 'LINE':
            walls.append(((e.dxf.start.x, e.dxf.start.y), (e.dxf.end.x, e.dxf.end.y)))
    return voids, walls, p


def outer_chains(polys):
    """The boundary of the union of the slab panels, by cancelling shared edges: an
    edge two panels share is interior, an edge only one panel has is boundary. His
    drawing has no floor outline layer, so the outline is derived this way and the
    sheet says so."""
    count = {}
    for pts in polys:
        n = len(pts)
        for i in range(n):
            a = (round(pts[i][0], 3), round(pts[i][1], 3))
            b = (round(pts[(i + 1) % n][0], 3), round(pts[(i + 1) % n][1], 3))
            if a == b:
                continue
            k = (a, b) if a < b else (b, a)
            count[k] = count.get(k, 0) + 1
    bnd = [k for k, v in count.items() if v == 1]
    adj = {}
    for a, b in bnd:
        adj.setdefault(a, []).append(b)
        adj.setdefault(b, []).append(a)
    used = set()
    chains = []
    for a, b in bnd:
        if (a, b) in used:
            continue
        used.add((a, b))
        chain = [a, b]
        prev, cur = a, b
        while True:
            nxt = [x for x in adj.get(cur, []) if x != prev and ((cur, x) not in used and (x, cur) not in used)]
            if not nxt:
                break
            nx = nxt[0]
            used.add((cur, nx))
            chain.append(nx)
            prev, cur = cur, nx
            if cur == a:
                break
        chains.append(chain)
    return chains


def parse(label):
    """'2T22' -> (2, 22). A row that names layers is refused here: a two-layer
    arrangement is not buildable at the drawn width and must not reach a drawing."""
    if 'L)' in label or '(' in label:
        raise SystemExit(f'row prints {label!r}: a two-layer arrangement is not '
                         'drawable at its width, fix the design before drawing it')
    n, dia = label.split('T')
    return int(n), int(float(dia))


def curtailment(L, dia):
    """The guide's case 5-6: top bars run d = 0.10 Ln past the face each side, the
    bottom bars e = the bigger of 12 diameters or 25 cm into the support. The same
    two numbers the sheet prints, from the same formula."""
    return 0.10 * L, max(12 * dia / 1000.0, 0.25)


def offsets(w, n, dia):
    """Where n bars sit across the width, m from the centreline."""
    a = w / 2.0 - COVER - LINK - dia / 2000.0
    if n == 1:
        return [0.0]
    return [-a + 2 * a * i / (n - 1) for i in range(n)]


def main():
    geo = D('plan_geometry.json')
    sched = {r['mark']: r for r in D('beam_schedule.json')['rows']}
    rb = D('beam_rebar.json')
    rows = rb if isinstance(rb, list) else rb['rows']
    beams = {b['mark']: b for b in geo['beams']}

    doc = ezdxf.new('R2010', setup=True)
    # every bar carries its own record in the file, so the drawing can be checked
    # against the schedule without trusting the program that wrote it
    doc.appids.add('INFINITY')
    for name, colour in LAYERS:
        doc.layers.add(name, color=colour)
    msp = doc.modelspace()

    # ---------------------------------------------------------------- context
    # the floor his beams sit in: slab panels, openings and walls from his drawing,
    # the outline derived from the panels, and the columns at their real size
    geo_all = D('plan_geometry.json')
    slabs = [s for s in geo_all.get('slabs', []) if len(s.get('pts', [])) >= 3]
    for sl in slabs:
        msp.add_lwpolyline([(q[0], q[1]) for q in sl['pts']], close=True,
                           dxfattribs={'layer': SLAB})
    voids, walls, src = read_context()
    for v in voids:
        msp.add_lwpolyline(v, close=True, dxfattribs={'layer': SLAB})
    for a, b in walls:
        msp.add_line(a, b, dxfattribs={'layer': FLOOR})
    chains = outer_chains([[(q[0], q[1]) for q in sl['pts']] for sl in slabs])
    for ch in chains:
        if len(ch) >= 3:
            msp.add_lwpolyline(ch, close=(ch[0] == ch[-1]), dxfattribs={'layer': FLOOR})
    for c in geo_all.get('columns', []):
        w, h = max(c['w'], 0.05), max(c['h'], 0.05)
        msp.add_lwpolyline([(c['cx'] - w / 2, c['cy'] - h / 2), (c['cx'] + w / 2, c['cy'] - h / 2),
                            (c['cx'] + w / 2, c['cy'] + h / 2), (c['cx'] - w / 2, c['cy'] + h / 2)],
                           close=True, dxfattribs={'layer': COL})

    built = []

    for r in sorted(rows, key=lambda r: int(r['mark'][1:])):
        m = r['mark']
        g = beams.get(m)
        if g is None:
            continue
        x1, y1, x2, y2 = g['x1'], g['y1'], g['x2'], g['y2']
        L = math.hypot(x2 - x1, y2 - y1)
        if L <= 0:
            continue
        ux, uy = (x2 - x1) / L, (y2 - y1) / L      # along the member
        vx, vy = -uy, ux                            # across it
        # the width the design settled on, from the schedule row - never the
        # geometry file's designedWidth, which is a leftover from an earlier run
        w = float(r['b']) / 1000.0
        if int(round(w * 1000)) != int(round(float(sched[m]['width']))):
            raise SystemExit(f'{m}: the row this sheet prints says {w*1000:.0f} mm, '
                             f'the schedule says {sched[m]["width"]:.0f} mm')
        h = float(r['h']) / 1000.0

        def pt(s, t):
            """s metres along the axis from (x1,y1), t metres across it."""
            return (x1 + ux * s + vx * t, y1 + uy * s + vy * t)

        # the member as built, at its width
        for t in (-w / 2, w / 2):
            msp.add_line(pt(0, t), pt(L, t), dxfattribs={'layer': OUTLINE})

        made = dict(mark=m, w=w, h=h, top=[], bottom=[], links=0, dia={})

        # top bars: n at each end, from the face inward by d
        for side, label, face in (('left', r['topI'], 0.0), ('right', r['topJ'], L)):
            n, dia = parse(label)
            dcur, _ = curtailment(L, dia)
            dia_m = dia / 1000.0
            for t in offsets(w, n, dia):
                a = pt(face, t)
                b = pt(face + dcur if side == 'left' else face - dcur, t)
                ln = msp.add_line(a, b, dxfattribs={'layer': TOP})
                ln.set_xdata('INFINITY', [(1000, m), (1000, 'top'), (1070, dia),
                                          (1040, round(dcur, 4)), (1000, side)])
                made['top'].append(dict(side=side, n=n, dia=dia, length=round(dcur, 3)))
            made['dia'][f'top{side}'] = dia

        # bottom bars: full length plus e into each support
        n, dia = parse(r['bot'])
        _, e = curtailment(L, dia)
        dia_m = dia / 1000.0
        for t in offsets(w, n, dia):
            ln = msp.add_line(pt(-e, t), pt(L + e, t), dxfattribs={'layer': BOT})
            ln.set_xdata('INFINITY', [(1000, m), (1000, 'bottom'), (1070, dia),
                                      (1040, round(L + 2 * e, 4))])
            made['bottom'].append(dict(n=n, dia=dia, length=round(L + 2 * e, 3)))
        made['dia']['bot'] = dia

        # links at their spacing, one line across the width each
        s = float(r['links']) / 1000.0
        x = s / 2.0
        while x < L:
            lk = msp.add_line(pt(x, -w / 2 + COVER), pt(x, w / 2 - COVER),
                              dxfattribs={'layer': LINKS})
            lk.set_xdata('INFINITY', [(1000, m), (1000, 'link'), (1070, 8),
                                      (1070, int(r['links']))])
            made['links'] += 1
            x += s
        made['linkSpacing'] = r['links']

        # the mark and the steel, at the member's middle
        mx, my = pt(L / 2.0, w / 2 + 0.10)
        # the mark and its size in plan; the steel is in the schedule, which is
        # where a detailer reads it - repeating four labels on every member is what
        # makes a plan unreadable
        msp.add_text(f"{m} {w*1000:.0f}x{h*1000:.0f}", height=0.12,
                     dxfattribs={'layer': TEXT}).set_placement((mx, my))
        built.append(made)

    # ---------------------------------------------------------------- sections
    # one section for each distinct beam type, drawn under the plan, so the bars
    # are there in section as well as in plan. The width is part of the type: two
    # members with the same bars and depth but different widths are two sections.
    types = {}
    for r in rows:
        key = (r['topI'], r['topJ'], r['bot'], r['links'], r['h'],
               int(float(sched[r['mark']]['width'])))
        types.setdefault(key, []).append(r['mark'])
    plan_y = min(b['y1'] for b in geo['beams']) - 2.0
    plan_x = min(b['x1'] for b in geo['beams'])
    printed = {}          # what each member's width was actually written as
    for made in built:
        printed[made['mark']] = dict(plan=round(made['w'] * 1000))
    byMark = {r['mark']: r for r in rows}
    sx, sy = plan_x, plan_y
    for i, (key, marks) in enumerate(sorted(types.items(), key=lambda kv: -len(kv[1]))):
        topI, topJ, bot, links, h, bw = key
        g = beams[marks[0]]
        # the width the design settled on, from this type's own row - never the
        # geometry file's designedWidth, which is a leftover from an earlier run,
        # and never a variable left over from the loop above
        w = float(byMark[marks[0]]['b']) / 1000.0
        if int(w * 1000) != bw:
            raise SystemExit(f'section {marks[0]}: type says {bw} mm, row says {w*1000:.0f} mm')
        for mk in marks:
            printed[mk]['section'] = int(w * 1000)
        cx = sx + (i % 5) * 2.2
        cy = sy - (i // 5) * 2.4
        hh = h / 1000.0
        # the concrete section
        for (a, b) in (((-w/2, 0), (w/2, 0)), ((w/2, 0), (w/2, hh)),
                       ((w/2, hh), (-w/2, hh)), ((-w/2, hh), (-w/2, 0))):
            msp.add_line((cx + a[0], cy + a[1]), (cx + b[0], cy + b[1]),
                         dxfattribs={'layer': SEC})
        # the link
        msp.add_lwpolyline([(cx - w/2 + COVER, cy + COVER), (cx + w/2 - COVER, cy + COVER),
                            (cx + w/2 - COVER, cy + hh - COVER), (cx - w/2 + COVER, cy + hh - COVER)],
                           close=True, dxfattribs={'layer': LINKS})
        # bars as circles at the same across-width positions the plan uses
        for label, level in ((topI, hh - COVER - LINK - parse(topI)[1] / 2000.0),
                             (topJ, hh - COVER - LINK - parse(topJ)[1] / 2000.0),
                             (bot, COVER + LINK + parse(bot)[1] / 2000.0)):
            n, dia = parse(label)
            for t in offsets(w, n, dia):
                msp.add_circle((cx + t, cy + level), dia / 2000.0,
                               dxfattribs={'layer': TOP if level > hh / 2 else BOT})
        msp.add_text(f"{marks[0]} {' '.join(marks[1:])}".strip(), height=0.2,
                     dxfattribs={'layer': TEXT}).set_placement((cx - w/2, cy - 0.45))
        msp.add_text(f"{w*1000:.0f}x{h}", height=0.2,
                     dxfattribs={'layer': TEXT}).set_placement((cx - w/2, cy - 0.75))

    # ---------------------------------------------------------------- schedule
    # the table, in the same file, on its own layer
    cols = ['beam', 'b mm', 'h mm', 'top left', 'top right', 'bottom', 'links', 'd m', 'e m']
    xs = [0.0, 1.3, 2.6, 4.4, 6.2, 8.0, 10.4, 12.4, 14.0]
    tx = max(b['x2'] for b in geo['beams']) + 6.0
    ty = max(b['y2'] for b in geo['beams'])
    rh = 0.42
    msp.add_text('BEAM REINFORCEMENT SCHEDULE', height=0.34,
                 dxfattribs={'layer': SCHED}).set_placement((tx, ty + rh))
    for x, c in zip(xs, cols):
        msp.add_text(c, height=0.18, dxfattribs={'layer': SCHED}).set_placement((tx + x, ty))
    msp.add_line((tx - 0.1, ty - 0.12), (tx + xs[-1] + 1.2, ty - 0.12), dxfattribs={'layer': SCHED})
    y = ty - rh
    for r in sorted(rows, key=lambda r: int(r['mark'][1:])):
        g = beams[r['mark']]
        # the width the design settled on, from THIS row - the bug this replaces
        # read the width of whichever member the previous loop had left behind,
        # so every row of the table printed that member's width
        w = float(r['b']) / 1000.0
        printed[r['mark']]['table'] = int(round(w * 1000))
        _, e = curtailment(r['L'], parse(r['bot'])[1])
        dcur, _ = curtailment(r['L'], parse(r['topI'])[1])
        vals = [r['mark'], f"{w*1000:.0f}", f"{r['h']}", r['topI'], r['topJ'], r['bot'],
                f"T8@{r['links']}", f'{dcur:.2f}', f'{e:.2f}']
        for x, v in zip(xs, vals):
            msp.add_text(v, height=0.18, dxfattribs={'layer': SCHED}).set_placement((tx + x, y))
        y -= rh
    msp.add_line((tx - 0.1, y + rh - 0.12), (tx + xs[-1] + 1.2, y + rh - 0.12), dxfattribs={'layer': SCHED})

    # ---------------------------------------------------------------- notes
    # which members are at 250 and why, counted from the rows themselves
    drawn250 = [r['mark'] for r in rows if int(round(float(beams[r['mark']]['drawnWidth']) * 1000)) == 250]
    moved = [r['mark'] for r in rows if r['b'] == 250 and r['mark'] not in drawn250]
    # why each one moved, from the width rule's own record, not guessed from the areas
    why = {}
    wpath = os.path.join(DOCS, 'beam_widen_reason.json')
    if os.path.exists(wpath):
        why = json.load(open(wpath))
    steel = [m for m in moved if why.get(m) == 'steel']
    head = [m for m in moved if why.get(m) == 'headroom']
    if len(steel) + len(head) != len(moved):
        raise SystemExit('the width reasons do not cover every member moved to 250: '
                         f'{len(steel)} steel + {len(head)} headroom of {len(moved)}')
    def _lst(v):
        # every name, never "and N more": he counts, and a drawing that stops counting
        # for him is a drawing he stops trusting
        return ', '.join(sorted(v, key=lambda s: int(s[1:])))
    import textwrap
    WIDEN_NOTE = textwrap.wrap(
        f"{len(drawn250)} members are at 250 mm because he drew them at 250 on layer 0b25. "
        f"{len(steel)} because two bars will not fit at 120 mm: {_lst(steel)}. "
        f"{len(head)} because the depth needed at 120 mm costs clear height: {_lst(head)}.",
        width=88)
    ny = y - 0.6
    for line in [
        'Beam reinforcement. Bars are drawn at their real positions across the width,',
        'at their curtailment extents from the frame\'s moments: top bars d = 0.10 Ln past',
        'the face each side (his detailing guide, case 5-6), bottom bars full length plus',
        'e = the bigger of 12 diameters or 25 cm into each support.',
        'fcu 25 N/mm2, steel B500 with design strength 500/1.15 = 435 N/mm2, cover 25 mm,',
        'links T8, K limit 0.156 (x/d 0.26). The K limit is not verified against his copy',
        'of the code for B500; it is the conservative direction and it is the limit used.',
        'Every face of every member carries two bars minimum: top left, top right and bottom.',
        'Clear spacing between bars is the greater of the bar diameter and 25 mm, so at 120 mm',
        'the clear width of 54 mm holds 2T14 and no larger pair; a face needing more than that',
        'widens the member rather than dropping to a smaller bar.',
        'The width of every member was fixed BEFORE the depth was walked: the depth walk at',
        'his drawn widths gave the clear heights, every member under 2.20 m clear moved to',
        '250 mm, the width was then frozen, and the depth was walked again at those widths.',
        'A member at 250 mm is at 250 for one of two reasons: two bars will not fit at 120,',
        'or the depth needed at 120 costs clear height. Never because of one bar.',
        '2.20 m clear height is the constraint those widths were widened to hold. It is a',
        'chosen constraint, not a result from his code, and the only number here that is an',
        'assumption rather than a computed value.', *WIDEN_NOTE,
        'Two beams on his plan are not in this file: B30, whose south end lands 0.252 m',
        'outside C14 and is dropped from the frame, and B39, whose two ends both stop on the',
        'stair wall. Both are on the questions sheet. 48 of his 50 drawn beams are here.',
        'The width is frozen, not converged: an earlier rule that let width and depth settle',
        'together had no answer - two runs of it disagreed with each other - so it was dropped.',
        'The floor is his: slab panels from layers 0s12, 0s14 and 0s20, the openings from',
        '0voids, the walls from 0wall, and the columns at their drawn size from 0cols.',
        f'The floor outline is DERIVED, not drawn by him: it is the outer boundary of the',
        f'{len(slabs)} slab panels, {len(chains)} closed chains, where a shared edge is',
        'interior and an unshared edge is boundary. He has no outline layer.',
        'Layers: INF-BEAM-TOP, INF-BEAM-BOTTOM, INF-BEAM-LINKS, INF-BEAM-OUTLINE,',
        'INF-SLAB, INF-OUTLINE, INF-COLUMN,',
        'INF-SECTION, INF-SCHEDULE, INF-NOTES, INF-BEAM-TEXT.',
    ]:
        msp.add_text(line, height=0.17, dxfattribs={'layer': NOTE}).set_placement((tx, ny))
        ny -= 0.34

    # ---------------------------------------------------------------- build checks
    # A plan and a table in the same file can disagree - this build fails instead of
    # drawing it: every member's width, in plan, in the table and in its section, has
    # to be the width the schedule row gives, and the bars the row names have to fit
    # the width the row names.
    problems = []
    for r in rows:
        mk = r['mark']
        want = int(round(float(sched[mk]['width'])))
        got = printed.get(mk, {})
        if int(round(float(r['b']))) != want:
            problems.append(f'{mk}: the rebar row carries b = {r["b"]} mm, the schedule says {want} mm')
        for where in ('plan', 'table', 'section'):
            if got.get(where) != want:
                problems.append(f'{mk}: {where} prints {got.get(where)} mm, the schedule row says {want} mm')
        clear = want - 2 * (COVER + LINK) * 1000
        for face in ('topI', 'topJ', 'bot'):
            n, dia = parse(r[face])
            need = n * dia + (n - 1) * max(25.0, float(dia))
            if need > clear + 1e-6:
                problems.append(f'{mk} {face}: {r[face]} needs {need:.0f} mm of clear width, '
                                f'{want} mm leaves {clear:.0f} mm')
    if problems:
        print('BUILD REFUSED: the drawing and the schedule disagree, or a row does not fit its own width')
        for p in problems:
            print('  ' + p)
        raise SystemExit(1)
    print(f'build checks: {len(rows)} members, plan = table = section = schedule on width, '
          f'and every row\'s bars fit its own b')

    out = os.path.join(OUT, 'beam_rebar.dxf')
    doc.saveas(out)
    import hashlib
    h = hashlib.sha256(open(out, 'rb').read()).hexdigest()
    json.dump(dict(dxf=out, sha256=h, printed=printed),
              open(os.path.join(OUT, 'beam_rebar_printed.json'), 'w'), indent=1)
    json.dump(built, open(os.path.join(OUT, 'beam_rebar_drawn.json'), 'w'), indent=1)
    print(f'saved {out}: {len(built)} members drawn, {len(types)} section types')


if __name__ == '__main__':
    main()
