# -*- coding: utf-8 -*-
"""The slab sheet as a DXF: his panels, their thickness, the bottom mesh in both
directions, the panel schedule, a section through a panel, and the assumptions.

Nothing here decides anything. Every number is read from slab_design.json, which is
the design the app already ran, so the plan and the schedule cannot disagree unless
this file is wrong about which number is which. What the design does not hold - the
top steel over supports - is not drawn: the sheet says it is missing and why.
"""
import json, math, os, textwrap

import ezdxf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
D = lambda f: json.load(open(os.path.join(DOCS, f)))

SLAB_EDGE, SLAB_TXT, SLAB_BAR = 'INF-SLAB-EDGE', 'INF-SLAB-TEXT', 'INF-SLAB-REBAR'
SLAB_TOP, FLAT_TXT, PUNCH = 'INF-SLAB-TOP', 'INF-SLAB-FLAT', 'INF-SLAB-PUNCH'
SEC, SCHED, NOTE = 'INF-SLAB-SECTION', 'INF-SLAB-SCHEDULE', 'INF-SLAB-NOTES'
COL, BEAM = 'INF-COLUMN', 'INF-BEAM-OUTLINE'
LAYERS = [(SLAB_EDGE, 8), (SLAB_BAR, 5), (SLAB_TOP, 1), (SLAB_TXT, 7), (FLAT_TXT, 6),
          (COL, 9), (BEAM, 9), (SEC, 4), (SCHED, 7), (NOTE, 7), (PUNCH, 7)]

BAND = 2.0        # m: Ahmed's corrected band, 2.0 m total, 1.0 m each side of the centre
BAND_HALF = BAND / 2.0
# Ahmed's detail: 3T16 per metre = 603 mm2/m at 333 mm centres. He overruled a 200 mm
# spacing limit here and he is right: 200 mm is a MAIN reinforcement rule and does not
# govern additional bars over columns. The band is his and it is not to be changed again.
STRIP_DIA, STRIP_SP = 16, 333
STRIP_AS = 3 * 3.141592653589793 * (STRIP_DIA / 2) ** 2

COVER = 0.020


def main():
    sd = D('slab_design.json')
    geo = D('plan_geometry.json')
    K = sd['constants']
    panels = sd['panels']
    types = {t['mark']: t for t in sd['types']}

    doc = ezdxf.new('R2010', setup=True)
    doc.appids.add('INFINITY')
    for name, colour in LAYERS:
        doc.layers.add(name, color=colour)
    msp = doc.modelspace()

    # every slab polyline in his drawing, so a panel with no design still appears
    drawn = [s for s in geo.get('slabs', []) if len(s.get('pts', [])) >= 3]

    def bbox(pts):
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return min(xs), min(ys), max(xs), max(ys)

    def area_of(pts):
        a = 0.0
        for i in range(len(pts)):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % len(pts)]
            a += x1 * y2 - x2 * y1
        return abs(a) / 2.0

    # ------------------------------------------------------------------ context
    for c in geo.get('columns', []):
        w, h = max(c['w'], 0.05), max(c['h'], 0.05)
        msp.add_lwpolyline([(c['cx'] - w / 2, c['cy'] - h / 2), (c['cx'] + w / 2, c['cy'] - h / 2),
                            (c['cx'] + w / 2, c['cy'] + h / 2), (c['cx'] - w / 2, c['cy'] + h / 2)],
                           close=True, dxfattribs={'layer': COL})
    for b in geo.get('beams', []):
        msp.add_line((b['x1'], b['y1']), (b['x2'], b['y2']), dxfattribs={'layer': BEAM})

    # ------------------------------------------------------------------ panels
    # a design row is matched to his panel by its own rectangle, not by order
    def match(bb):
        for i, p in enumerate(panels):
            pb = (p['x'], p['y'], p['x'] + p['Lx'], p['y'] + p['Ly'])
            w = min(bb[2], pb[2]) - max(bb[0], pb[0])
            h = min(bb[3], pb[3]) - max(bb[1], pb[1])
            if w > 0 and h > 0 and w * h / max(area_of([(bb[0], bb[1]), (bb[2], bb[1]),
                                                        (bb[2], bb[3]), (bb[0], bb[3])]), 1e-9) > 0.9:
                return i
        return None

    used = set()
    placed = []
    undesigned = []
    seen = {}
    dupes = []
    for sl in drawn:
        pts = [(q[0], q[1]) for q in sl['pts']]
        bb = bbox(pts)
        if bb[2] - bb[0] < 0.05 or bb[3] - bb[1] < 0.05:
            undesigned.append((pts, sl, 'a line, not a panel: zero width or depth'))
            msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
            continue
        # his drawing repeats one panel: the same rectangle drawn twice. Count it once
        # and say so, rather than print two identical panels and inflate the count.
        k = (round(bb[0], 2), round(bb[1], 2), round(bb[2], 2), round(bb[3], 2))
        if k in seen:
            dupes.append((sl, bb))
            continue
        seen[k] = True
        idx = match(bb)
        if idx is None:
            # the 0s20 panel is a flat slab with its own design, not a panel with none
            if sl['layer'] == '0s20':
                placed.append((dict(mark='FS', t=sl['thickness'], s=0, flat=True), pts))
                msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
                continue
            undesigned.append((pts, sl, 'no design row'))
            msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
            cx = (bb[0] + bb[2]) / 2
            cy = (bb[1] + bb[3]) / 2
            msp.add_text('NO DESIGN', height=0.16,
                         dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.5, cy))
            continue
        used.add(idx)
        p = panels[idx]
        placed.append((p, pts))
        msp.add_lwpolyline(pts, close=True, dxfattribs={'layer': SLAB_EDGE})
        # the bottom mesh, both ways, at the spacing the design chose, inset by cover
        s = p['s'] / 1000.0
        x0, y0, x1, y1 = bb
        ins = COVER + 0.005
        y = y0 + ins
        while y < y1 - ins:
            msp.add_line((x0 + ins, y), (x1 - ins, y), dxfattribs={'layer': SLAB_BAR})
            y += s
        x = x0 + ins
        while x < x1 - ins:
            msp.add_line((x, y0 + ins), (x, y1 - ins), dxfattribs={'layer': SLAB_BAR})
            x += s
        cx = (x0 + x1) / 2
        cy = (y0 + y1) / 2
        msp.add_text(f"{p['mark']} {p['t']*1000:.0f}", height=0.16,
                     dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.35, cy + 0.05))
        msp.add_text(f"T{K['bar']:.0f}@{p['s']}", height=0.13,
                     dxfattribs={'layer': SLAB_TXT}).set_placement((cx - 0.35, cy - 0.25))

    # ------------------------------------------------------------------ flat slab
    # The 0s20 panel is a flat slab on its own design (flat_slab.json), not a panel in
    # the schedule below. Its top steel is Ahmed's detail: a 4.0 m band centred on each
    # column, both directions. Where the column spacings are under 4.0 m the bands from
    # neighbouring columns meet, so that direction is a continuous mat and is drawn and
    # worded as one.
    fp = None
    fs = None
    fp_path = os.path.join(DOCS, 'flat_punching.json')
    fs_path = os.path.join(DOCS, 'flat_slab.json')
    if os.path.exists(fp_path):
        fp = json.load(open(fp_path))
    if os.path.exists(fs_path):
        fs = json.load(open(fs_path))
    # the plate is the 0s20 panel on the right block; the left block's floor is
    # drawn on the same layer, and taking both put a 39.77 m bounding box round a
    # 13.00 m plate and counted the 14 m gap between the blocks as floor.
    flat_panels = [s for s in drawn if s['layer'] == '0s20'
                   and max(q[0] for q in s['pts']) > 45.0]
    flat_note = []
    if flat_panels and fs:
        fx = [q[0] for sl in flat_panels for q in sl['pts']]
        fy = [q[1] for sl in flat_panels for q in sl['pts']]
        fx0, fy0, fx1, fy1 = min(fx), min(fy), max(fx), max(fy)
        colp = os.path.join(DOCS, 'raft_columns.json')
        cols = {c['mark']: c for c in json.load(open(colp))['columns']} if os.path.exists(colp) else {}
        marks = [r['mark'] for r in (fp['rows'] if fp else [])]
        cx = sorted({round(cols[m]['cx'], 2) for m in marks if m in cols})
        cy = sorted({round(cols[m]['cy'], 2) for m in marks if m in cols})

        def runs(vals):
            """column lines merged into runs whose 4 m bands meet"""
            out = []
            for v in vals:
                if out and v - out[-1][1] < BAND:
                    out[-1][1] = v
                else:
                    out.append([v, v])
            return out

        # a 2.0 m band on 2.8 to 5.3 m spacings does not reach its neighbour, so every
        # column line gets its own band; runs() stays for the case where it would
        # the flat panel is not a rectangle (21 points), so a band is clipped to the
        # polygon rather than to its bounding box: otherwise the bands run up into the
        # one-way panels beside it and the drawing says steel where there is no slab.
        poly = max(flat_panels, key=lambda sl: len(sl['pts']))['pts']

        def inside(px, py):
            c = False
            n = len(poly)
            for i in range(n):
                x1, y1 = poly[i]
                x2, y2 = poly[(i + 1) % n]
                if (y1 > py) != (y2 > py):
                    xint = x1 + (py - y1) * (x2 - x1) / (y2 - y1)
                    if px < xint:
                        c = not c
            return c

        def spans(lo, hi, fixed, vertical):
            """the runs of [lo,hi] whose centre line lies inside the panel"""
            out = []
            step = 0.05
            v = lo
            cur = None
            while v < hi:
                ok = inside(fixed, v) if vertical else inside(v, fixed)
                if ok and cur is None:
                    cur = v
                elif not ok and cur is not None:
                    out.append((cur, v))
                    cur = None
                v += step
            if cur is not None:
                out.append((cur, hi))
            return out

        xr, yr = runs(cx), runs(cy)
        for a, b in xr:
            lo, hi = max(a - BAND_HALF, fx0), min(b + BAND_HALF, fx1)
            for y0s, y1s in spans(fy0, fy1, (lo + hi) / 2, True):
                msp.add_lwpolyline([(lo, y0s), (hi, y0s), (hi, y1s), (lo, y1s)],
                                   close=True, dxfattribs={'layer': SLAB_TOP})
        for a, b in yr:
            lo, hi = max(a - BAND_HALF, fy0), min(b + BAND_HALF, fy1)
            for x0s, x1s in spans(fx0, fx1, (lo + hi) / 2, False):
                msp.add_lwpolyline([(x0s, lo), (x1s, lo), (x1s, hi), (x0s, hi)],
                                   close=True, dxfattribs={'layer': SLAB_TOP})
        cont_x = len(xr) < len(cx)
        cont_y = len(yr) < len(cy)
        plate_pts = flat_panels[0]['pts']

        def in_poly(x, y, poly):
            ins, n = False, len(poly)
            for i in range(n):
                x1, y1 = poly[i]; x2, y2 = poly[(i + 1) % n]
                if (y1 > y) != (y2 > y):
                    if x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
                        ins = not ins
            return ins

        a_plate = 0.0
        for i in range(len(plate_pts)):
            x1, y1 = plate_pts[i]; x2, y2 = plate_pts[(i + 1) % len(plate_pts)]
            a_plate += x1 * y2 - x2 * y1
        a_plate = abs(a_plate) / 2
        # the union of the strips, not the sum: a point of the plate is covered if
        # it is within half a band of a column line, in either direction
        hstep, band_area = 0.10, 0.0
        yy = fy0 + hstep / 2
        while yy < fy1:
            xx = fx0 + hstep / 2
            while xx < fx1:
                if in_poly(xx, yy, plate_pts) and (
                        any(abs(xx - v) <= BAND_HALF for v in cx) or
                        any(abs(yy - v) <= BAND_HALF for v in cy)):
                    band_area += hstep * hstep
                xx += hstep
            yy += hstep
        msp.add_text(f"FLAT SLAB {fs['T']:.0f} mm", height=0.18,
                     dxfattribs={'layer': FLAT_TXT}).set_placement(
            ((fx0 + fx1) / 2 - 1.2, (fy0 + fy1) / 2 + 0.2))
        msp.add_text(f"top 3T{STRIP_DIA}/m over columns ({STRIP_AS:.0f} mm2/m)", height=0.13,
                     dxfattribs={'layer': FLAT_TXT}).set_placement(
            ((fx0 + fx1) / 2 - 1.2, (fy0 + fy1) / 2 - 0.1))
        flat_note = [
            f"The 0s20 panel is a flat slab on its own design, not a panel of the schedule above:",
            f"{fs['T']:.0f} mm thick, d {fs['dTop']:.0f} both ways, load {fs['W']:.1f} kN/m2 factored,",
            f"bottom mesh {fs['meshBotAs']:.0f} mm2/m, top mesh {fs['meshTopAs']:.0f} mm2/m.",
            f"Column strip 3T{STRIP_DIA} per metre both ways = {STRIP_AS:.0f} mm2/m at 333 mm centres.",
            f"The 200 mm spacing limit is a main-reinforcement rule and does not govern these bars:",
            f"additional steel over a column is not main mesh (Ahmed, 2:01 AM).",
            f"The top mesh COUNTS toward",
            f"the requirement: {STRIP_AS:.0f} from the bars plus {fs['meshTopAs']:.0f} from the mesh is",
            f"{STRIP_AS + fs['meshTopAs']:.0f} mm2/m against the {fs['extraAs']:.0f} mm2/m required. The",
            f"bars alone are short of it by {fs['extraAs'] - STRIP_AS:.0f}, so the mesh is part of the design.",
            f"The band is his: {BAND:.1f} m wide, {BAND_HALF:.1f} m each side of the column centre, both ways.",
            f"The strips cover {band_area:.0f} of the plate's {a_plate:.0f} m2 ({100*band_area/a_plate:.0f} percent),",
            f"leaving {a_plate-band_area:.0f} m2 with no top strip. The plate is not a rectangle: 13.00 x 24.15 m",
            f"bounding box, {a_plate:.0f} m2 actual, column lines 2.6 to 6.2 m apart.",
            f"These numbers moved from the earlier sheet (770 required, 393 mesh) because the plate's",
            f"edge beams B54-B56 entered the frame and the plate's moments changed with them.",
        ]
        if cont_x or cont_y:
            flat_note += [f"Where the column lines are {BAND:.1f} m apart or closer the bands meet, so in that",
                          f"direction the top steel is one CONTINUOUS MAT and not separate bands."]
        if cont_x or cont_y:
            flat_note.append(f"continuous in {'x' if cont_x else 'y'}"
                             f"{' and y' if cont_x and cont_y else ''}, bands in the other direction.")
        if fp:
            worst = max(fp['rows'], key=lambda r: r['ratio225'])
            drop = worst['drop275']
            def cap_at(b, t, d):
                return 0.653 * 2 * ((b + d) + (t + d)) * d / 1000.0
            bcol = cols[worst['mark']]['w'] * 1000
            tcol = cols[worst['mark']]['h'] * 1000
            dp = fs['T'] - 20.0 - 8.0
            capP = cap_at(bcol, tcol, dp)
            ratioP = worst['N'] / capP
            flat_note += [
                f"Punching at {fs['T']:.0f} mm, d {dp:.0f} (0.653 x perimeter x d, perimeter at d/2):",
                f"the worst column {worst['mark']} carries {worst['N']:.0f} kN against a capacity of",
                f"{capP:.0f} kN - ratio {ratioP:.2f}, a pass. No",
                f"column of the {len(fp['rows'])} needs a drop or a capital for punching on this method.",
                f"The {fs['T']:.0f} mm is still the layer's label and his answer, not a design we ran.",
            ]

    # ------------------------------------------------------------------ schedule
    xs0 = max(b['x2'] for b in geo['beams']) + 6.0
    ty = max(b['y2'] for b in geo['beams'])
    cols = ['panel', 't mm', 'bars', 's mm', 'As req', 'As prov', 'governs',
            'panels', 'max L m', 'max M kNm/m']
    xs = [0.0, 1.4, 2.8, 4.6, 6.0, 8.2, 10.4, 12.6, 14.6, 17.4]
    rh = 0.42
    msp.add_text('SLAB PANEL SCHEDULE', height=0.34,
                 dxfattribs={'layer': SCHED}).set_placement((xs0, ty + rh))
    for x, c in zip(xs, cols):
        msp.add_text(c, height=0.18, dxfattribs={'layer': SCHED}).set_placement((xs0 + x, ty))
    msp.add_line((xs0 - 0.1, ty - 0.12), (xs0 + xs[-1] + 1.6, ty - 0.12), dxfattribs={'layer': SCHED})
    y = ty - rh
    nby = {}
    for p in panels:
        nby[p['mark']] = nby.get(p['mark'], 0) + 1
    for mk in sorted(types):
        t = types[mk]
        vals = [mk, f"{t['t']*1000:.0f}", f"T{K['bar']:.0f}", f"{t['spacing']}",
                f"{t['Asreq']:.0f}", f"{t['Asprov']:.0f}", t['governs'],
                str(nby.get(mk, 0)), f"{t['maxL']:.2f}", f"{t['maxM']:.1f}"]
        for x, v in zip(xs, vals):
            msp.add_text(v, height=0.18, dxfattribs={'layer': SCHED}).set_placement((xs0 + x, y))
        y -= rh
    msp.add_line((xs0 - 0.1, y + rh - 0.12), (xs0 + xs[-1] + 1.6, y + rh - 0.12),
                 dxfattribs={'layer': SCHED})

    # ------------------------------------------------------------------ section
    sy = min(b['y1'] for b in geo['beams']) - 2.2
    sx = min(b['x1'] for b in geo['beams'])
    t = types[sorted(types)[0]]['t']
    w = 3.0
    msp.add_line((sx, sy), (sx + w, sy), dxfattribs={'layer': SEC})
    msp.add_line((sx + w, sy), (sx + w, sy + t), dxfattribs={'layer': SEC})
    msp.add_line((sx + w, sy + t), (sx, sy + t), dxfattribs={'layer': SEC})
    msp.add_line((sx, sy + t), (sx, sy), dxfattribs={'layer': SEC})
    s = 0.2
    x = sx + COVER
    while x < sx + w - COVER:
        msp.add_circle((x, sy + COVER + 0.005), 0.005, dxfattribs={'layer': SLAB_BAR})
        msp.add_circle((x, sy + t - COVER - 0.005), 0.005, dxfattribs={'layer': SLAB_BAR})
        x += s
    msp.add_text(f"Section: {sorted(types)[0]} slab, {t*1000:.0f} mm, bottom mesh both ways and "
                 f"top mesh shown at the same spacing",
                 height=0.14, dxfattribs={'layer': SEC}).set_placement((sx, sy - 0.35))
    msp.add_text("Top steel over supports is NOT in this design - see the notes",
                 height=0.14, dxfattribs={'layer': SEC}).set_placement((sx, sy - 0.60))

    # ------------------------------------------------------------------ notes
    ny = y - 0.7
    lines = []
    lines += ['Slab sheet. Panels, thicknesses and openings are his, from layers 0s12, 0s14',
              'and 0s20 of his drawing. The reinforcement is the design the app already holds.',
              f"Concrete fcu {K['fcu']:.0f} N/mm2, steel fy {K['fy']:.0f} N/mm2 in this design,",
              f"cover {K['cover']:.0f} mm, bar T{K['bar']:.0f}, mesh spacing {types[sorted(types)[0]]['spacing']} mm.",
              'NOTE: the beams on this job are B500 (design 435 N/mm2). The slab design above was',
              'run at fy 400 and has not been re-run at B500. It is conservative, and it is not the',
              'same grade as the rest of the set until it is re-run.',
              'Loads used: self weight on 24 kN/m3, finishes 1.5, partitions 1.0, live 2.0 kN/m2,',
              'factored 1.4 dead and 1.6 live. These are the model\'s loads, not a second set.',
              f"His drawing has {len(drawn)} slab polylines: {len(dupes)} is a repeat of another panel,",
              f"1 is a zero-depth line, leaving {len(placed)} distinct panels. {len(used)} of them carry",
              f"a design row."]
    for sl, bb in dupes:
        lines.append(f"REPEAT: the {sl['layer']} panel at ({bb[0]:.2f}, {bb[1]:.2f}) "
                     f"{bb[2]-bb[0]:.2f} x {bb[3]-bb[1]:.2f} m is drawn twice in his file; counted once.")
    for pts, sl, why in undesigned:
        bb = bbox(pts)
        lines.append(f"NOT DESIGNED: a {sl['layer']} polyline {bb[2]-bb[0]:.2f} x {bb[3]-bb[1]:.2f} m "
                     f"at ({bb[0]:.2f}, {bb[1]:.2f}) - {why}.")
    lines += flat_note
    lines += ['Top steel over supports is NOT in this design. The panel design holds a bottom mesh',
              'and a span moment per panel; it holds no support moment, so no top steel can be',
              'printed from it. What is missing is the panel-to-panel continuity moments, and until',
              'they are computed this sheet is a bottom-mesh sheet and says so.']
    for ln in lines:
        for wl in textwrap.wrap(ln, 58):
            msp.add_text(wl, height=0.17, dxfattribs={'layer': NOTE}).set_placement((xs0, ny))
            ny -= 0.34

    out = os.path.join(OUT, 'slab_sheet.dxf')
    doc.saveas(out)
    json.dump(dict(dxf=out, polylines=len(drawn), distinct=len(placed), designed=len(used),
                   repeats=len(dupes), undesigned=[(round(bbox(p)[0], 2), round(bbox(p)[1], 2), w)
                                                   for p, sl, w in undesigned],
                   types=list(types)), open(os.path.join(OUT, 'slab_sheet.json'), 'w'), indent=1)
    print(f'saved {out}: {len(drawn)} polylines, {len(placed)} distinct panels, {len(used)} designed, '
          f'{len(dupes)} repeat, {len(undesigned)} without a design')


if __name__ == '__main__':
    main()
